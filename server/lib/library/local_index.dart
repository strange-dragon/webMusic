// Persistent index for LocalSource: caches scanned track metadata so startup can
// show the local library immediately and subsequent scans only re-read changed files.

import 'dart:convert';
import 'dart:io';

import 'package:ypm_core/ypm_core.dart';

/// Current on-disk schema version for local_index.json.
const int localIndexVersion = 1;

/// Loads cached entries from [path]. Returns an empty list if the file is missing,
/// corrupted, or has an incompatible schema version (caller falls back to a full scan).
List<LocalEntry> loadLocalIndex(String path) {
  final f = File(path);
  if (!f.existsSync()) return const [];
  try {
    final decoded = jsonDecode(f.readAsStringSync());
    if (decoded is! Map) return const [];
    if (decoded['version'] != localIndexVersion) return const [];
    final raw = decoded['entries'];
    if (raw is! List) return const [];
    final out = <LocalEntry>[];
    for (final item in raw) {
      final entry = _entryFromJson(item);
      if (entry == null) return const [];
      out.add(entry);
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// Atomically writes [entries] to [path] using a temporary sibling file and rename.
void saveLocalIndex(String path, List<LocalEntry> entries) {
  final text = jsonEncode({
    'version': localIndexVersion,
    'entries': [for (final e in entries) _entryToJson(e)],
  });
  final f = File(path);
  f.parent.createSync(recursive: true);
  final tmp = File('$path.tmp')..writeAsStringSync(text, flush: true);
  tmp.renameSync(path);
}

Map<String, Object?> _entryToJson(LocalEntry e) => {
  'path': e.path,
  'mtimeMs': e.modified.millisecondsSinceEpoch,
  'size': e.size,
  'title': e.title,
  'artists': e.artists,
  'album': e.album,
  // Persist the raw tag value so _fillAlbumArtists can recompute fallbacks cleanly.
  'albumArtist': e.tagAlbumArtist,
  'year': e.year,
  'disc': e.disc,
  'number': e.number,
  'durationMs': e.durationMs,
  'cover': e.cover,
};

LocalEntry? _entryFromJson(Object? raw) {
  if (raw is! Map) return null;
  final path = raw['path'];
  final mtimeMs = raw['mtimeMs'];
  final size = raw['size'];
  final title = raw['title'];
  final artistsRaw = raw['artists'];
  final album = raw['album'];
  final albumArtist = raw['albumArtist'];
  final year = raw['year'];
  final disc = raw['disc'];
  final number = raw['number'];
  final durationMs = raw['durationMs'];
  final cover = raw['cover'];

  if (path is! String ||
      path.isEmpty ||
      mtimeMs is! int ||
      size is! int ||
      size < 0 ||
      title is! String ||
      artistsRaw is! List ||
      album is! String ||
      albumArtist is! String ||
      year is! int ||
      disc is! int ||
      number is! int ||
      durationMs is! int ||
      cover is! String) {
    return null;
  }

  final artists = <String>[];
  for (final a in artistsRaw) {
    if (a is! String) return null;
    artists.add(a);
  }

  return LocalEntry(
    path: path,
    title: title,
    artists: artists,
    album: album,
    albumArtist: albumArtist,
    tagAlbumArtist: albumArtist,
    year: year,
    disc: disc,
    number: number,
    durationMs: durationMs,
    cover: cover,
    modified: DateTime.fromMillisecondsSinceEpoch(mtimeMs),
    size: size,
  );
}
