import 'dart:math';

import 'models.dart';
import 'playback_session.dart';

/// Only the backend evaluates intents. Renderers consume the resulting state
/// and instructions without choosing a queue index or applying shuffle again.
class PlaybackProjection {
  const PlaybackProjection(
    this.snapshot, {
    this.seek = false,
    this.restart = false,
    this.engineAlreadyAdvanced = false,
    this.needsStationBatch = false,
  });
  final PlaybackQueueSnapshot snapshot;
  final bool seek, restart, engineAlreadyAdvanced, needsStationBatch;
  Map<String, bool> get transition => {
    'seek': seek,
    'restart': restart,
    'engineAlreadyAdvanced': engineAlreadyAdvanced,
    'needsStationBatch': needsStationBatch,
  };
}

Never _bad() => throw const FormatException('Invalid playback intent');

/// Only bounded metadata in the existing Track schema is allowed. No extra
/// headers, credentials, stream commands, or arbitrary extension objects.
Track authorityTrack(Object? raw) {
  if (raw is! Map ||
      raw['id'] is! String ||
      (raw['id'] as String).trim().isEmpty ||
      (raw['id'] as String).length > 4096 ||
      raw['source'] is! String ||
      (raw['source'] as String).trim().isEmpty ||
      (raw['source'] as String).length > 120)
    _bad();
  void verify(Map value, String schema) {
    const strings = {
      'track': {
        'id',
        'name',
        'source',
        'url',
        'showId',
        'description',
        'published',
        'added',
      },
      'artist': {'id', 'name', 'imageUrl', 'description'},
      'album': {
        'id',
        'name',
        'imageUrl',
        'released',
        'added',
        'kind',
        'copyright',
        'description',
      },
    };
    const bools = {
      'track': 'unavailable',
      'artist': 'following',
      'album': 'saved',
    };
    for (final e in value.entries) {
      final v = e.value, k = e.key;
      if (strings[schema]!.contains(k)) {
        if (v is! String || v.length > 32768) _bad();
      } else if (k == bools[schema]) {
        if (v is! bool) _bad();
      } else if ((schema == 'track' && k == 'duration') ||
          (schema == 'album' && k == 'trackCount')) {
        if (v is! int || v < 0 || v > 2147483647) _bad();
      } else if (schema == 'track' && k == 'album' && v is Map) {
        verify(v, 'album');
      } else if (schema != 'artist' &&
          k == 'artists' &&
          v is List &&
          v.length <= 128) {
        for (final artist in v) {
          if (artist is! Map) _bad();
          verify(artist, 'artist');
        }
      } else {
        _bad();
      }
    }
  }

  verify(raw, 'track');
  return Track.fromJson(raw.cast<String, dynamic>());
}

const authorityMaxTracks = 10000;

/// Current order is already shuffled if necessary. An unavailable entry
/// cannot be repeated even in repeat-one. Bound a failure chain by its
/// original queue length, including when a station appends songs meanwhile.
({int? index, int remaining}) unavailableSuccessor({
  required int index,
  required int length,
  required bool wrap,
  required int? remaining,
}) {
  final budget = min(remaining ?? length - 1, length - 1);
  if (budget <= 0 || (index + 1 >= length && !wrap)) {
    return (index: null, remaining: 0);
  }
  return (index: (index + 1) % length, remaining: budget - 1);
}

PlaybackProjection reducePlaybackIntent(
  PlaybackQueueSnapshot s,
  String action,
  Map<String, Object?> p, {
  Random? random,
}) {
  var q = [...s.tracks],
      i = s.index,
      pos = s.positionMs,
      playing = s.playing,
      shuffle = s.shuffle,
      repeat = s.repeat,
      from = s.from,
      name = s.name,
      volume = s.volumePercent,
      muted = s.muted,
      stalled = s.stationStalled;
  List<Track>? original = s.unshuffled?.map((n) => q[n]).toList();
  var seek = false, restart = false, advanced = false, checkStation = false;
  // Unrelated output controls and an asynchronous station append are not
  // proof that an entry played. Keep the original traversal budget.
  int? remaining =
      const {
        'sourceUnavailable',
        'setVolume',
        'setMuted',
        'stationFailed',
        'appendStationBatch',
        'addNext',
        'addToQueue',
      }.contains(action)
      ? s.unavailableRemaining
      : null;
  final rng = random ?? Random();
  void keys(Set<String> allowed) {
    if (p.keys.any((k) => !allowed.contains(k))) _bad();
  }

  int integer(String k, {int? max}) {
    final v = p[k];
    if (v is! int || v < 0 || (max != null && v > max)) _bad();
    return v;
  }

  bool boolean(String k, {bool? fallback}) {
    final v = p[k];
    if (v == null && fallback != null) return fallback;
    if (v is! bool) _bad();
    return v;
  }

  String string(String k, {String? fallback}) {
    final v = p[k];
    if (v == null && fallback != null) return fallback;
    if (v is! String || v.length > 4096) _bad();
    return v;
  }

  List<Track> tracks() {
    final t = p['tracks'];
    if (t is! List || t.length > authorityMaxTracks) _bad();
    return t.map(authorityTrack).toList();
  }

  bool isStation() => from.startsWith('station:') && from.indexOf('/', 8) > 8;
  void clear() {
    q = [];
    i = 0;
    pos = 0;
    playing = false;
    from = '';
    name = '';
    original = null;
    stalled = false;
  }

  void jump(int index, {bool play = true}) {
    i = index;
    pos = 0;
    playing = play;
    restart = true;
    stalled = false;
    checkStation = true;
  }

  void shuffleRest() {
    original ??= [...q];
    if (q.isNotEmpty) {
      final rest = q.sublist(i + 1)..shuffle(rng);
      q = [...q.take(i + 1), ...rest];
    }
  }

  switch (action) {
    case 'play':
    case 'pause':
    case 'togglePlay':
      keys({});
      playing =
          q.isNotEmpty &&
          (action == 'play' || (action == 'togglePlay' && !playing));
      if (!playing) stalled = false;
      break;
    case 'sourceUnavailable':
      keys({'index', 'key'});
      if (!playing ||
          q.isEmpty ||
          integer('index') != i ||
          p['key'] != q[i].key) {
        _bad();
      }
      final successor = unavailableSuccessor(
        index: i,
        length: q.length,
        wrap: repeat != PlaybackRepeatMode.off,
        remaining: remaining,
      );
      remaining = successor.remaining;
      if (successor.index case final int next) {
        jump(next);
        // Do not turn a failed batch into an endless stream of station refills.
        checkStation = false;
      } else {
        playing = false;
        pos = 0;
        stalled = false;
      }
      break;
    case 'next':
    case 'completed':
      keys({'play'});
      final play = boolean('play', fallback: true);
      if (q.isEmpty) break;
      if (action == 'completed' && repeat == PlaybackRepeatMode.one && play) {
        jump(i);
        break;
      }
      if (i + 1 < q.length) {
        jump(i + 1, play: play);
      } else if (isStation() && repeat == PlaybackRepeatMode.off && play) {
        stalled = true;
        checkStation = true;
      } else if (repeat != PlaybackRepeatMode.off) {
        jump(0, play: play);
      } else {
        playing = false;
        pos = 0;
        seek = true;
        stalled = false;
      }
      break;
    case 'prev':
      keys({'positionMs'});
      if (q.isEmpty) break;
      if (p.containsKey('positionMs'))
        pos = integer('positionMs', max: 2147483647);
      if (pos > 3000 || i == 0) {
        pos = 0;
        playing = true;
        seek = true;
        stalled = false;
      } else {
        jump(i - 1);
      }
      break;
    case 'advanced':
      keys({'key'});
      final key = string('key');
      if (q.isEmpty) _bad();
      final next = i + 1 < q.length
          ? i + 1
          : repeat != PlaybackRepeatMode.off
          ? 0
          : -1;
      // Reject a stale engine advance rather than moving to an unrelated
      // duplicate entry or undoing a later user selection.
      if (!playing ||
          repeat == PlaybackRepeatMode.one ||
          next < 0 ||
          q[next].key != key)
        _bad();
      i = next;
      pos = 0;
      advanced = true;
      stalled = false;
      checkStation = true;
      break;
    case 'seekTo':
      keys({'positionMs'});
      final ms = integer('positionMs', max: 2147483647);
      if (q.isNotEmpty) {
        pos = q[i].duration > 0 ? min(ms, q[i].duration) : ms;
        seek = true;
      }
      break;
    case 'playTrack':
      keys({'track'});
      final t = authorityTrack(p['track']);
      var at = q.indexWhere((v) => v.key == t.key);
      if (at < 0) {
        at = q.isEmpty ? 0 : i + 1;
        q.insert(at, t);
      }
      jump(at);
      break;
    case 'replaceQueue':
      keys({'tracks', 'start', 'from', 'name', 'shuffled', 'shuffleOnce'});
      final once = p['shuffleOnce'];
      if (p.containsKey('shuffleOnce') &&
          (once is! bool || p.containsKey('shuffled'))) {
        _bad();
      }
      final ts = tracks();
      // Artist shuffle randomizes this list without changing the user's
      // global shuffle setting or its subsequent restore semantics.
      if (once == true) ts.shuffle(rng);
      if (ts.isEmpty) break;
      q = ts;
      original = null;
      from = string('from', fallback: '');
      name = string('name', fallback: '');
      i = p.containsKey('start') ? integer('start').clamp(0, q.length - 1) : 0;
      final sh = p['shuffled'];
      if (sh != null && sh is! bool) _bad();
      if (sh is bool) shuffle = sh;
      if (sh == true) {
        original = [...q];
        q.shuffle(rng);
        i = 0;
      } else if (shuffle) {
        shuffleRest();
      }
      jump(i);
      break;
    case 'playQueueAt':
      keys({'index'});
      final at = integer('index');
      if (at >= q.length) _bad();
      jump(at);
      break;
    case 'addNext':
    case 'addToQueue':
      keys({'track'});
      final t = authorityTrack(p['track']);
      q.insert(action == 'addNext' && q.isNotEmpty ? i + 1 : q.length, t);
      break;
    case 'removeQueueAt':
      keys({'index'});
      final at = integer('index');
      if (at >= q.length) _bad();
      if (q.length == 1) {
        clear();
        break;
      }
      final cur = i;
      final removed = q.removeAt(at);
      original?.remove(removed);
      i = at < cur ? cur - 1 : min(cur, q.length - 1);
      if (at == cur) {
        jump(i, play: playing);
      }
      break;
    case 'dislikeQueued':
      keys({'key'});
      final key = string('key');
      final at = q.indexWhere((t) => t.key == key);
      if (at < 0) break;
      if (at == i) {
        if (i + 1 < q.length) {
          jump(i + 1);
          original?.remove(q[at]);
          q.removeAt(at);
          i--;
        } else if (isStation() && repeat == PlaybackRepeatMode.off) {
          stalled = true;
          checkStation = true;
        } else if (repeat != PlaybackRepeatMode.off) {
          jump(0);
        } else {
          playing = false;
          pos = 0;
          seek = true;
        }
      } else {
        final removed = q.removeAt(at);
        original?.remove(removed);
        if (at < i) i--;
      }
      break;
    case 'clearQueue':
      keys({});
      clear();
      break;
    case 'setShuffle':
      keys({'enabled'});
      final enabled = boolean('enabled');
      if (enabled == shuffle) break;
      shuffle = enabled;
      if (enabled) {
        shuffleRest();
      } else if (original != null) {
        final cur = q.isEmpty ? null : q[i], had = original!.toSet();
        q = [...original!, ...q.where((v) => !had.contains(v))];
        i = cur == null ? 0 : q.indexOf(cur);
        original = null;
      }
      break;
    case 'setRepeat':
      keys({'mode'});
      final mode = string('mode');
      repeat = PlaybackRepeatMode.values.firstWhere(
        (v) => v.name == mode,
        orElse: _bad,
      );
      break;
    case 'setVolume':
      keys({'volumePercent'});
      volume = integer('volumePercent', max: 100);
      muted = volume == 0;
      break;
    case 'setMuted':
      keys({'muted'});
      muted = boolean('muted');
      break;
    case 'appendStationBatch':
      keys({'from', 'seed', 'tracks'});
      if (p.containsKey('seed') && (q.isEmpty || p['seed'] != q.last.id))
        _bad();
      if (!isStation() || from != string('from')) _bad();
      final known = {for (final t in q) t.key},
          add = tracks().where((t) => known.add(t.key)).toList();
      q.addAll(add);
      if (stalled) {
        stalled = false;
        if (add.isEmpty) {
          playing = false;
        } else {
          jump(i + 1);
          checkStation = false;
        }
      }
      break;
    case 'stationFailed':
      keys({'from', 'seed'});
      if (p.containsKey('seed') && (q.isEmpty || p['seed'] != q.last.id))
        _bad();
      if (!isStation() || from != string('from', fallback: from)) _bad();
      if (stalled) {
        stalled = false;
        playing = false;
      }
      break;
    default:
      _bad();
  }
  if (q.length > authorityMaxTracks) _bad();
  final positions = <Track, int>{for (var n = 0; n < q.length; n++) q[n]: n};
  final snap = PlaybackQueueSnapshot(
    tracks: q,
    index: i,
    positionMs: pos,
    playing: playing,
    from: from,
    name: name,
    shuffle: shuffle,
    repeat: repeat,
    unshuffled: shuffle && original != null
        ? [
            for (final t in original!)
              if (positions[t] != null) positions[t]!,
          ]
        : null,
    volumePercent: volume,
    muted: muted,
    stationStalled: stalled,
    unavailableRemaining: remaining,
  );
  return PlaybackProjection(
    snap,
    seek: seek,
    restart: restart,
    engineAlreadyAdvanced: advanced,
    needsStationBatch: checkStation && isStation() && i >= q.length - 2,
  );
}
