import 'models.dart';

/// Repeat behavior shared by browser and native playback clients.
enum PlaybackRepeatMode { off, all, one }

/// Device-independent queue and playback state.
///
/// The browser's existing `player.json` document is intentionally preserved
/// by [fromPlayerDocument] and [toPlayerDocument]. The versioned API uses
/// millisecond precision and includes [playing], which the local document
/// historically omitted so restored playback always starts paused.
class PlaybackQueueSnapshot {
  const PlaybackQueueSnapshot({
    this.tracks = const [],
    this.index = 0,
    this.positionMs = 0,
    this.playing = false,
    this.from = '',
    this.name = '',
    this.shuffle = false,
    this.repeat = PlaybackRepeatMode.all,
    this.unshuffled,
    this.volumePercent,
    this.muted,
    this.stationStalled = false,
    this.unavailableRemaining,
  });

  final List<Track> tracks;
  final int index;
  final int positionMs;
  final bool playing;
  final String from;
  final String name;
  final bool shuffle;
  final PlaybackRepeatMode repeat;

  /// Original queue order as indices into [tracks], when shuffle is enabled.
  final List<int>? unshuffled;
  final int? volumePercent;
  final bool? muted;
  final bool stationStalled;

  /// Remaining successors in this failed-source traversal. Null starts a new
  /// traversal; a queue edit or a fresh play request may start another.
  final int? unavailableRemaining;

  bool get hasQueue => tracks.isNotEmpty;
  Track? get currentTrack =>
      tracks.isEmpty ? null : tracks[index.clamp(0, tracks.length - 1).toInt()];

  factory PlaybackQueueSnapshot.fromJson(Json json) {
    final tracks = [
      if (json['tracks'] is List)
        for (final value in json['tracks'] as List)
          if (value is Map) Track.fromJson(value.cast<String, dynamic>()),
    ];
    final rawIndex = json['index'] is num ? (json['index'] as num).toInt() : 0;
    final rawPosition = json['positionMs'] is num
        ? (json['positionMs'] as num).toInt()
        : 0;
    final repeat = switch (json['repeat']) {
      'off' => PlaybackRepeatMode.off,
      'one' => PlaybackRepeatMode.one,
      _ => PlaybackRepeatMode.all,
    };
    final rawOrder = json['unshuffled'];
    List<int>? order;
    if (rawOrder is List) {
      final candidate = [
        for (final value in rawOrder)
          if (value is num) value.toInt() else -1,
      ];
      if (candidate.every((i) => i >= 0 && i < tracks.length) &&
          candidate.toSet().length == candidate.length) {
        order = candidate;
      }
    }
    return PlaybackQueueSnapshot(
      tracks: tracks,
      index: tracks.isEmpty ? 0 : rawIndex.clamp(0, tracks.length - 1).toInt(),
      positionMs: rawPosition < 0 ? 0 : rawPosition,
      playing: json['playing'] == true,
      from: json['from'] is String ? json['from'] as String : '',
      name: json['name'] is String ? json['name'] as String : '',
      shuffle: json['shuffle'] == true,
      repeat: repeat,
      unshuffled: order,
      volumePercent: json["volumePercent"] is int
          ? (json["volumePercent"] as int).clamp(0, 100)
          : null,
      muted: json["muted"] is bool ? json["muted"] as bool : null,
      stationStalled: json["stationStalled"] == true,
      unavailableRemaining: json['unavailableRemaining'] is int
          ? (json['unavailableRemaining'] as int).clamp(0, tracks.length)
          : null,
    );
  }

  Json toJson() => {
    'tracks': [for (final track in tracks) track.toJson()],
    'index': index,
    'positionMs': positionMs,
    'playing': playing,
    if (volumePercent != null) 'volumePercent': volumePercent,
    if (muted != null) 'muted': muted,
    if (stationStalled) 'stationStalled': true,
    if (unavailableRemaining != null)
      'unavailableRemaining': unavailableRemaining,
    if (from.isNotEmpty) 'from': from,
    if (name.isNotEmpty) 'name': name,
    'shuffle': shuffle,
    'repeat': repeat.name,
    if (shuffle && unshuffled != null) 'unshuffled': unshuffled,
  };

  /// Reads the legacy Web `player.json` shape without changing its semantics.
  factory PlaybackQueueSnapshot.fromPlayerDocument(Json json) {
    final apiJson = <String, Object?>{
      ...json,
      if (json['repeat'] is bool)
        'repeat': json['repeat'] == false ? 'off' : 'all',
      'positionMs': json['position'] is num
          ? ((json['position'] as num) * 1000).round()
          : 0,
      // A restored browser player has always started paused.
      'playing': false,
    };
    return PlaybackQueueSnapshot.fromJson(apiJson);
  }

  /// Writes the legacy Web `player.json` shape. Playing state is deliberately
  /// omitted so the existing browser continues to restore paused.
  Json toPlayerDocument() => {
    'tracks': [for (final track in tracks) track.toJson()],
    if (shuffle && unshuffled != null) 'unshuffled': unshuffled,
    'index': index,
    'position': (positionMs ~/ 1000).toDouble(),
    'from': from,
    'name': name,
    'shuffle': shuffle,
    'repeat': repeat.name,
  };
}

class PlaybackControlRejected implements Exception {
  const PlaybackControlRejected();
}

/// Only call after the authenticated server has claimed the intent for the
/// active device. Completion means accepted by AppState, not audible output.
void dispatchAbsolutePlayback({
  required Map<String, Object?> command,
  required bool active,
  required int clockTick,
  required String? source,
  required String? trackId,
  required int index,
  required double durationSeconds,
  required bool playing,
  required void Function() play,
  required void Function() pause,
  required void Function(double) seek,
  void Function(double)? volume,
  void Function(String)? repeat,
  List<Track>? queue,
  void Function(int)? selectQueue,
}) {
  final raw = command['payload'], deadline = command['_controlDeadlineTick'];
  final ref = raw is Map ? raw['track'] : null;
  if (!active ||
      raw is! Map ||
      !{1, 2, 3}.contains(raw['controlVersion']) ||
      deadline is! int ||
      clockTick >= deadline ||
      source == null ||
      trackId == null ||
      ref is! List ||
      ref.length != 3 ||
      ref[0] != source ||
      ref[1] != trackId ||
      ref[2] != index) {
    throw const PlaybackControlRejected();
  }
  switch (command['command']) {
    case 'play':
      if (!playing) play();
    case 'pause':
      if (playing) pause();
    case 'seekTo':
      final ms = raw['positionMs'];
      if (ms is! int ||
          ms < 0 ||
          !durationSeconds.isFinite ||
          durationSeconds <= 0 ||
          ms > durationSeconds * 1000) {
        throw const PlaybackControlRejected();
      }
      seek(ms / 1000);
    case 'setVolume':
      final value = raw['volumePercent'];
      if (raw['controlVersion'] != 2 ||
          volume == null ||
          value is! int ||
          value < 0 ||
          value > 100)
        throw const PlaybackControlRejected();
      volume(value / 100);
    case 'setRepeat':
      final value = raw['repeatMode'];
      if (raw['controlVersion'] != 2 ||
          repeat == null ||
          value is! String ||
          !{'off', 'one', 'all'}.contains(value))
        throw const PlaybackControlRejected();
      repeat(value);
    case 'selectPrevious':
    case 'selectNext':
      final dest = raw['destination'];
      final i = index + (command['command'] == 'selectPrevious' ? -1 : 1);
      if (raw['controlVersion'] != 3 ||
          queue == null ||
          selectQueue == null ||
          dest is! List ||
          dest.length != 3 ||
          dest[2] != i ||
          i < 0 ||
          i >= queue.length ||
          dest[0] != queue[i].source ||
          dest[1] != queue[i].id) {
        throw const PlaybackControlRejected();
      }
      selectQueue(i);
    default:
      throw const PlaybackControlRejected();
  }
}
