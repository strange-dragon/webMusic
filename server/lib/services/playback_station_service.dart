import 'dart:async';
import 'dart:convert';

import 'package:ypm_core/ypm_core.dart';

import 'playback_session_service.dart';
import 'plugin_invocation_service.dart';
import 'plugin_runtime_registry.dart';

/// An internal (never client-supplied) input to the playback reducer. Apply
/// with the same device, instance and expectedRevision; commit still uses CAS.
class PlaybackStationUpdate {
  const PlaybackStationUpdate(
    this.expectedRevision,
    this.from,
    this.tracks, {
    this.startName,
    this.seed,
  });
  final String? startName, seed;
  final int expectedRevision;
  final String from;
  // null = plugin failed; empty = success, but no new playable tracks.
  final List<Track>? tracks;
  String get action => startName != null
      ? 'replaceQueue'
      : tracks == null
      ? 'stationFailed'
      : 'appendStationBatch';
  Map<String, Object?> get payload => {
    'from': from,
    if (seed != null) 'seed': seed,
    if (startName != null) 'name': startName,
    if (tracks != null) 'tracks': [for (final t in tracks!) t.toJson()],
  };
}

typedef PlaybackStationFetch = Future<Object?> Function(
  int userId,
  String source,
  String station,
  String seed,
);

/// Fetches station pages; never changes playback, the lease or the queue.
/// For automatic refills, all parameters come from the authenticated queue.
class PlaybackStationService {
  PlaybackStationService({
    required this.readSession,
    required this.ownsLease,
    required this.fetch,
    this.timeout = const Duration(seconds: 8),
  });

  factory PlaybackStationService.forPlugins({
    required PlaybackSessionService sessions,
    required PluginRuntimeRegistry runtimes,
    required PluginInvocationService invocations,
  }) => PlaybackStationService(
    readSession: sessions.readSession,
    ownsLease: sessions.ownsLease,
    fetch: (userId, source, station, seed) async {
      final plugin = runtimes.find(source, userId);
      if (plugin == null ||
          plugin.userId != userId ||
          plugin.stopped != null ||
          !plugin.can(Op.station)) {
        throw StateError('Station unavailable');
      }
      // Same locked per-user invocation path as /api/plugins/<id>/invoke.
      // Background refills deliberately have no browser UI session.
      final result = await invocations.invoke(
        source: plugin,
        op: Op.station,
        userId: userId,
        params: {'id': station, 'seed': seed},
      );
      if (!runtimes.isCurrent(plugin) ||
          plugin.stopped != null ||
          result.error != null ||
          result.stopped != null ||
          result.signInConflict) {
        throw StateError('Station unavailable');
      }
      return result.data;
    },
  );

  final PlaybackSessionState Function(int) readSession;
  final bool Function(int, String, String) ownsLease;
  final PlaybackStationFetch fetch;
  final Duration timeout;
  final _busy = <int, int>{};
  final _pending = <int, ({int revision, Completer<bool> ready})>{};

  static const int _maxCalls = 16, _maxProbe = 256, _maxAdd = 64;
  static const int _queueLimit = 10000;
  static const int _maxTrackBytes = 32 * 1024, _maxBatchBytes = 192 * 1024;

  Future<PlaybackStationUpdate?> prepare({
    required int userId,
    required String deviceId,
    required String instance,
    required int expectedRevision,
  }) async {
    if (!ownsLease(userId, deviceId, instance)) return null;
    final before = readSession(userId);
    final q = before.snapshot, from = q.from;
    if (before.activeDeviceId != deviceId ||
        before.revision != expectedRevision ||
        !from.startsWith('station:') ||
        from.length > 4096 ||
        q.tracks.isEmpty ||
        q.index < q.tracks.length - 2) {
      return null;
    }
    final sep = from.indexOf('/', 8);
    if (sep <= 8 || sep >= from.length - 1) return null;
    final source = from.substring(8, sep), station = from.substring(sep + 1);
    final tail = q.tracks.last;
    final seed = tail.id;
    if (source.length > 120 || seed.isEmpty || seed.length > 4096) return null;

    // A duplicate request cannot generate two refills. A timeout is not a
    // cancellation of the plugin's future: retain its slot until it settles.
    final runningRevision = _busy[userId];
    if (runningRevision != null) {
      if (runningRevision == expectedRevision ||
          _pending[userId]?.revision == expectedRevision)
        return null;
      // A preload at the penultimate track can still be running when EOF
      // creates a newer (stalled) decision revision. Do not lose that refill,
      // nor reuse a stale page for a newly opened instance of the same station.
      // Only the latest waiter survives; wake it when the original call settles.
      final previous = _pending.remove(userId);
      previous?.ready.complete(false);
      final waiter = (revision: expectedRevision, ready: Completer<bool>());
      _pending[userId] = waiter;
      bool? released;
      try {
        released = await waiter.ready.future.timeout(timeout);
      } on TimeoutException {
        /* original plugin invocation still occupies its slot */
      }
      if (identical(_pending[userId]?.ready, waiter.ready))
        _pending.remove(userId);
      if (released == false) return null;
      if (released == true) {
        return prepare(
          userId: userId,
          deviceId: deviceId,
          instance: instance,
          expectedRevision: expectedRevision,
        );
      }
      if (!ownsLease(userId, deviceId, instance) ||
          readSession(userId).revision != expectedRevision)
        return null;
      return PlaybackStationUpdate(expectedRevision, from, null, seed: seed);
    }
    if (_busy.length >= _maxCalls) {
      return PlaybackStationUpdate(expectedRevision, from, null, seed: seed);
    }
    if (q.tracks.length >= _queueLimit) {
      return PlaybackStationUpdate(
        expectedRevision,
        from,
        const [],
        seed: seed,
      );
    }
    final additions = await _fetchRows(
      userId,
      source,
      station,
      seed,
      existing: q.tracks,
      revision: expectedRevision,
    );
    if (!ownsLease(userId, deviceId, instance)) return null;
    final after = readSession(userId);
    final now = after.snapshot;
    if (after.activeDeviceId != deviceId ||
        after.revision != expectedRevision ||
        now.from != from ||
        now.index != q.index ||
        now.tracks.length != q.tracks.length ||
        now.tracks.last.key != tail.key) {
      return null; // replaced queue (including the same station), seek, handoff…
    }
    return PlaybackStationUpdate(expectedRevision, from, additions, seed: seed);
  }

  /// Resolves an explicit "play this station" intent; keeps the old queue on
  /// error/empty and leaves ordering (including current shuffle mode) to reducer.
  /// An initial page is an ordered playlist; duplicate occurrences must survive.
  Future<PlaybackStationUpdate?> prepareStart({
    required int userId,
    required String deviceId,
    required String instance,
    required int expectedRevision,
    required Map<String, Object?> payload,
  }) async {
    if (!ownsLease(userId, deviceId, instance)) return null;
    final before = readSession(userId);
    if (before.revision != expectedRevision ||
        before.activeDeviceId != deviceId)
      return null;
    final source = payload['source'],
        station = payload['station'],
        name = payload['name'],
        explicit = payload['seed'];
    if (payload.keys.any(
          (k) => !{'source', 'station', 'name', 'seed'}.contains(k),
        ) ||
        source is! String ||
        source.trim().isEmpty ||
        source.length > 120 ||
        source.contains('/') ||
        station is! String ||
        station.trim().isEmpty ||
        9 + source.length + station.length > 4096 ||
        name is! String ||
        name.length > 4096 ||
        (payload.containsKey('seed') &&
            (explicit is! String || explicit.length > 4096))) {
      throw const PlaybackSessionError('invalid_station', '无效的电台参数');
    }
    if (_busy.containsKey(userId) || _busy.length >= _maxCalls) {
      throw const PlaybackSessionError('station_busy', '电台正在加载，请稍后再试');
    }
    final current = before.snapshot.currentTrack;
    final seed = explicit is String
        ? explicit
        : current?.source == source
        ? current!.id
        : '';
    final rows = await _fetchRows(
      userId,
      source,
      station,
      seed,
      revision: expectedRevision,
    );
    if (!ownsLease(userId, deviceId, instance)) return null;
    final after = readSession(userId);
    if (after.revision != expectedRevision || after.activeDeviceId != deviceId)
      return null;
    if (rows == null)
      throw const PlaybackSessionError('station_unavailable', '电台暂时不可用');
    if (rows.isEmpty)
      throw const PlaybackSessionError('station_empty', '电台中没有可播放的歌曲');
    return PlaybackStationUpdate(
      expectedRevision,
      'station:$source/$station',
      rows,
      startName: name,
    );
  }

  Future<List<Track>?> _fetchRows(
    int userId,
    String source,
    String station,
    String seed, {
    List<Track>? existing,
    required int revision,
  }) async {
    _busy[userId] = revision;
    final operation = Future.sync(() => fetch(userId, source, station, seed))
        .whenComplete(() {
          _busy.remove(userId);
          _pending.remove(userId)?.ready.complete(true);
        });
    try {
      final raw = await operation.timeout(timeout);
      if (raw is! Map || raw['tracks'] is! List) return null;
      // An initial page can repeat tracks. A refill deduplicates both against
      // the official queue and against other results in the incoming batch.
      final known = existing == null ? null : {for (final t in existing) t.key};
      final result = <Track>[];
      var bytesLeft = _maxBatchBytes;
      for (final row in (raw['tracks'] as List).take(_maxProbe)) {
        if (result.length >= _maxAdd ||
            result.length + (existing?.length ?? 0) >= _queueLimit)
          break;
        if (row is! Map || !_boundedRow(row)) continue;
        final track = Track.fromJson(row.cast<String, dynamic>())
            .withSource(source);
        if (track.unavailable ||
            track.id.trim().isEmpty ||
            track.id.length > 4096 ||
            track.duration < 0 ||
            track.duration > 0x7fffffff ||
            (known?.contains(track.key) ?? false))
          continue;
        final bytes = utf8.encode(jsonEncode(track.toJson())).length;
        if (bytes > _maxTrackBytes || bytes > bytesLeft) continue;
        known?.add(track.key);
        bytesLeft -= bytes;
        result.add(track);
      }
      return List.unmodifiable(result);
    } catch (_) {
      // Never expose provider error details, which may contain private URLs.
      return null;
    }
  }

  // Check size/shape before traversing arbitrary plugin objects in Track.fromJson.
  static bool _boundedRow(Map row) {
    var chars = 0, nodes = 0;
    bool visit(Object? v, int depth) {
      if (++nodes > 320 || depth > 6) return false;
      if (v is String) return (chars += v.length) <= _maxTrackBytes;
      if (v is Map) {
        if (v.length > 64) return false;
        for (final e in v.entries) {
          if (e.key is! String ||
              !visit(e.key, depth + 1) ||
              !visit(e.value, depth + 1))
            return false;
        }
      } else if (v is List) {
        if (v.length > 64) return false;
        for (final e in v) {
          if (!visit(e, depth + 1)) return false;
        }
      } else if (v != null && v is! bool && v is! num) {
        return false;
      }
      return true;
    }

    return visit(row, 0);
  }
}
