// Lyrics fetched by a scrape source, as LRC text.

class ScrapedLyrics {
  const ScrapedLyrics({this.lrc = '', this.translation = ''});

  /// Time-stamped lines, `[mm:ss.xx]text`.
  final String lrc;

  /// Translation in the same format; empty when the source has none.
  final String translation;

  bool get isEmpty => lrc.trim().isEmpty;

  /// True when the text has at least one `[mm:ss...]` time stamp, so it can be
  /// shown line by line (plain text lyrics cannot).
  bool get isTimed => RegExp(r'\[\d+:\d+').hasMatch(lrc);

  /// Builds LRC text from (seconds, text) pairs.
  static String fromTimedLines(Iterable<(double, String)> lines) {
    final b = StringBuffer();
    for (final (t, text) in lines) {
      final total = (t * 100).round();
      final cs = total % 100;
      final s = (total ~/ 100) % 60;
      final m = total ~/ 6000;
      b.writeln(
        '[${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
        '.${cs.toString().padLeft(2, '0')}]$text',
      );
    }
    return b.toString();
  }
}
