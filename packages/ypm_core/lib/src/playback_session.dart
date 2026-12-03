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

  bool get hasQueue => tracks.isNotEmpty;
  Track? get currentTrack =>
      tracks.isEmpty ? null : tracks[index.clamp(0, tracks.length - 1).toInt()];

  factory PlaybackQueueSnapshot.fromJson(Json json) {
    final tracks = [
      if (json['tracks'] is List)
        for (final value in json['tracks'] as List)
          if (value is Map) Track.fromJson(value.cast<String, dynamic>()),
    ];
    final rawIndex = json['index'] is num
        ? (json['index'] as num).toInt()
        : 0;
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
      index: tracks.isEmpty
          ? 0
          : rawIndex.clamp(0, tracks.length - 1).toInt(),
      positionMs: rawPosition < 0 ? 0 : rawPosition,
      playing: json['playing'] == true,
      from: json['from'] is String ? json['from'] as String : '',
      name: json['name'] is String ? json['name'] as String : '',
      shuffle: json['shuffle'] == true,
      repeat: repeat,
      unshuffled: order,
    );
  }

  Json toJson() => {
    'tracks': [for (final track in tracks) track.toJson()],
    'index': index,
    'positionMs': positionMs,
    'playing': playing,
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
