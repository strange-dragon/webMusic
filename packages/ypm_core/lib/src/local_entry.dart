// One scanned audio file. Shared because the server produces these (it has the
// filesystem and the tag reader) and the browser consumes them (it renders the
// local library), so the same shape has to cross the wire.

/// Folding for search and grouping: lowercase, trim, collapse whitespace.
String fold(String s) => s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

/// A song in the scan results. Only primitive types, so it survives JSON.
class LocalEntry {
  LocalEntry({
    required this.path,
    required this.title,
    required this.artists,
    required this.album,
    required this.albumArtist,
    required this.year,
    required this.disc,
    required this.number,
    required this.durationMs,
    required this.cover,
    required this.modified,
    this.size = 0,
    String? tagAlbumArtist,
  }) : tagAlbumArtist = tagAlbumArtist ?? albumArtist;

  final String path, title, album, cover;

  /// Raw album artist from the file's tags (empty when absent). Kept separate from
  /// [albumArtist] so the scanner can recompute fallbacks after incremental scans.
  final String tagAlbumArtist;

  /// Filled in after the scan when the tags don't have it.
  String albumArtist;

  final List<String> artists;
  final int year, disc, number, durationMs, size;
  final DateTime modified;

  Map<String, Object?> toJson() => {
    'path': path,
    'title': title,
    'artists': artists,
    'album': album,
    'albumArtist': albumArtist,
    'tagAlbumArtist': tagAlbumArtist,
    'year': year,
    'disc': disc,
    'number': number,
    'durationMs': durationMs,
    'cover': cover,
    'modified': modified.millisecondsSinceEpoch,
    'size': size,
  };

  factory LocalEntry.fromJson(Map<String, Object?> j) => LocalEntry(
    path: '${j['path'] ?? ''}',
    title: '${j['title'] ?? ''}',
    artists: [
      for (final a in (j['artists'] as List? ?? const [])) '$a',
    ],
    album: '${j['album'] ?? ''}',
    albumArtist: '${j['albumArtist'] ?? ''}',
    tagAlbumArtist: '${j['tagAlbumArtist'] ?? j['albumArtist'] ?? ''}',
    year: (j['year'] as num?)?.toInt() ?? 0,
    disc: (j['disc'] as num?)?.toInt() ?? 0,
    number: (j['number'] as num?)?.toInt() ?? 0,
    durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
    cover: '${j['cover'] ?? ''}',
    modified: DateTime.fromMillisecondsSinceEpoch(
      (j['modified'] as num?)?.toInt() ?? 0,
    ),
    size: (j['size'] as num?)?.toInt() ?? 0,
  );

  /// A copy with the path replaced (used when normalising index entries).
  LocalEntry withPath(String path) => LocalEntry(
    path: path,
    title: title,
    artists: artists,
    album: album,
    albumArtist: albumArtist,
    tagAlbumArtist: tagAlbumArtist,
    year: year,
    disc: disc,
    number: number,
    durationMs: durationMs,
    cover: cover,
    modified: modified,
    size: size,
  );
}

/// True when two entry lists describe the same files with the same metadata —
/// i.e. an incremental scan found nothing to update, so the shelf can stay as
/// it is instead of being rebuilt.
bool sameLocalEntries(List<LocalEntry> a, List<LocalEntry> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i];
    final y = b[i];
    if (x.path != y.path ||
        x.title != y.title ||
        x.album != y.album ||
        x.albumArtist != y.albumArtist ||
        x.tagAlbumArtist != y.tagAlbumArtist ||
        x.cover != y.cover ||
        x.year != y.year ||
        x.disc != y.disc ||
        x.number != y.number ||
        x.durationMs != y.durationMs ||
        x.size != y.size ||
        x.modified.millisecondsSinceEpoch !=
            y.modified.millisecondsSinceEpoch ||
        x.artists.length != y.artists.length) {
      return false;
    }
    for (var j = 0; j < x.artists.length; j++) {
      if (x.artists[j] != y.artists[j]) return false;
    }
  }
  return true;
}
