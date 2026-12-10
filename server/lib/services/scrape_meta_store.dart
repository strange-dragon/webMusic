// Scraped extras that must survive a rescan.
//
// The scanner rebuilds LocalEntry objects from the tags on disk, so anything a
// scrape changes (titles, album names, covers) or adds (descriptions, artist
// pictures, the full track list of an album) is kept here, in its own JSON
// file, and re-applied after every scan.

import 'dart:convert';
import 'dart:io';

class ScrapeMetaStore {
  ScrapeMetaStore(this.path) {
    _load();
  }

  final String path;

  /// albumId -> {mbid, description, tracks: [{disc, number, title, durationMs}]}
  final Map<String, Map<String, Object?>> albums = {};

  /// artistId -> {mbid, image (cached file path), description}
  final Map<String, Map<String, Object?>> artists = {};

  /// file path -> fields the scrape set on that track.
  final Map<String, Map<String, Object?>> entries = {};

  /// When the automatic runs last tried an album / a song's lyrics (epoch ms),
  /// so a run does not repeat lookups that found nothing.
  final Map<String, int> albumsTried = {};
  final Map<String, int> lyricsTried = {};

  void _load() {
    try {
      final file = File(path);
      if (!file.existsSync()) return;
      final j = jsonDecode(file.readAsStringSync());
      if (j is! Map) return;
      void into(String key, Map<String, Map<String, Object?>> out) {
        final m = j[key];
        if (m is! Map) return;
        m.forEach((k, v) {
          if (v is Map) out['$k'] = v.cast<String, Object?>();
        });
      }

      into('albums', albums);
      into('artists', artists);
      into('entries', entries);
      void ints(String key, Map<String, int> out) {
        final m = j['tried'] is Map ? (j['tried'] as Map)[key] : null;
        if (m is! Map) return;
        m.forEach((k, v) {
          if (v is num) out['$k'] = v.toInt();
        });
      }

      ints('albums', albumsTried);
      ints('lyrics', lyricsTried);
    } catch (_) {
      // A damaged file just means no extras until the next scrape.
    }
  }

  void save() {
    try {
      final tmp = File('$path.tmp');
      tmp.writeAsStringSync(
        jsonEncode({
          'albums': albums,
          'artists': artists,
          'entries': entries,
          'tried': {'albums': albumsTried, 'lyrics': lyricsTried},
        }),
        flush: true,
      );
      tmp.renameSync(path);
    } catch (_) {
      // Read-only data dir: keep the in-memory copy.
    }
  }

  /// Merges [values] into [target], ignoring null and empty values so a failed
  /// lookup never wipes data from an earlier scrape.
  static void merge(Map<String, Object?> target, Map<String, Object?> values) {
    values.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.isEmpty) return;
      if (v is List && v.isEmpty) return;
      target[k] = v;
    });
  }

  /// What the browser needs to draw album and artist pages.
  Map<String, Object?> clientJson() => {
    'albums': {
      for (final e in albums.entries)
        e.key: {
          'description': e.value['description'] ?? '',
          'tracks': e.value['tracks'] ?? const [],
        },
    },
    'artists': {
      for (final e in artists.entries)
        e.key: {
          'image': e.value['image'] ?? '',
          'description': e.value['description'] ?? '',
        },
    },
  };
}
