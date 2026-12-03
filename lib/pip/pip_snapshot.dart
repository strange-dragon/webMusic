import 'dart:convert';

// What the mini window is told, as plain values.
//
// Deliberately free of AppState: the controller fills one of these in, the
// bridge turns it into JSON, and a test can assert the shape without starting
// an audio engine (or the browser APIs AppState depends on).

/// One lyric line, as the window shows it.
class PipLine {
  const PipLine(this.text, this.sub, this.start);

  /// The line itself (the translation when the user asked for translations only).
  final String text;

  /// Second line under [text]: the translation in "original + translation" mode.
  final String sub;

  /// Seconds into the song, or -1 when the line has no timestamp (can't seek).
  final int start;

  Map<String, Object?> toJson() => {'t': text, 's': sub, 'start': start};
}

/// Stable fingerprint of the three lyric lines currently visible in the mini window.
/// Lyrics can arrive asynchronously without changing the current lyric index.
String pipLinesSignature(PipLine? prev, PipLine? cur, PipLine? next) =>
    jsonEncode([prev?.toJson(), cur?.toJson(), next?.toJson()]);

/// A snapshot of the player at one instant.
class PipSnapshot {
  const PipSnapshot({
    required this.title,
    required this.artist,
    required this.album,
    required this.cover,
    required this.playing,
    required this.muted,
    required this.liked,
    required this.empty,
    required this.position,
    required this.duration,
    required this.volume,
    required this.elapsed,
    required this.total,
    required this.index,
    required this.count,
    required this.theme,
    required this.dark,
    this.prev,
    this.cur,
    this.next,
  });

  final String title, artist, album;

  /// Absolute URL: the window is a different document, so a relative
  /// `/api/library/cover?...` would resolve against the wrong base.
  final String cover;

  final bool playing, muted, liked;

  /// No queue at all: the window greys out instead of closing.
  final bool empty;

  /// Seconds.
  final double position, duration;

  /// 0–1.
  final double volume;

  /// Pre-formatted "1:01"; formatting lives here so both sides agree.
  final String elapsed, total;

  /// Position in the queue, for "3 / 12"-style captions (not shown yet, kept
  /// because the window needs it to disable prev/next at the ends).
  final int index, count;

  final PipLine? prev, cur, next;

  /// CSS colour strings keyed by palette field, plus the accent.
  final Map<String, String> theme;

  /// Drives `color-scheme` and the hairline the light palette needs.
  final bool dark;

  Map<String, Object?> toJson() => {
    'v': 1,
    'empty': empty,
    'title': title,
    'artist': artist,
    'album': album,
    'cover': cover,
    'playing': playing,
    'muted': muted,
    'liked': liked,
    'position': position,
    'duration': duration,
    'volume': volume,
    'elapsed': elapsed,
    'total': total,
    'index': index,
    'count': count,
    'lyrics': {
      'prev': prev?.toJson(),
      'cur': cur?.toJson(),
      'next': next?.toJson(),
    },
    'theme': {...theme, 'dark': dark},
  };
}
