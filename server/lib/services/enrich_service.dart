// Online enrichment for the scrape feature: album track lists from
// MusicBrainz, and artist / album introductions and pictures from Wikipedia
// (found through the Wikidata link MusicBrainz stores), with Deezer as a
// fallback for artist pictures.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

class AlbumInfo {
  const AlbumInfo({
    this.description = '',
    this.tracks = const [],
    this.coverUrl,
  });

  final String description;
  final String? coverUrl;

  /// [{disc, number, title, durationMs}] in album order.
  final List<Map<String, Object?>> tracks;
}

class ArtistInfo {
  const ArtistInfo({this.description = '', this.imageUrl = ''});

  final String description, imageUrl;
}

class EnrichService {
  EnrichService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static final _log = Logger('EnrichService');

  static const _userAgent =
      'webMusic/3.1 (https://github.com/strange-dragon/webMusic)';
  static const _mb = 'https://musicbrainz.org/ws/2';

  /// MusicBrainz allows about one request per second.
  DateTime _lastMb = DateTime.fromMillisecondsSinceEpoch(0);

  Future<Object?> _getJson(Uri uri, {bool musicBrainz = false}) async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        if (musicBrainz) {
          final wait =
              const Duration(milliseconds: 1100) -
              DateTime.now().difference(_lastMb);
          if (!wait.isNegative) await Future.delayed(wait);
          _lastMb = DateTime.now();
        }
        final res = await _client
            .get(
              uri,
              headers: {'User-Agent': _userAgent, 'Accept': 'application/json'},
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200)
          return jsonDecode(utf8.decode(res.bodyBytes));
        if (res.statusCode == 503 || res.statusCode == 429) {
          await Future.delayed(Duration(seconds: attempt * 2));
          continue;
        }
        _log.fine('GET $uri -> ${res.statusCode}');
        return null;
      } on Exception catch (e) {
        _log.warning('GET $uri failed (attempt $attempt): $e');
        if (attempt == 3) return null;
        await Future.delayed(Duration(seconds: attempt));
      }
    }
    return null;
  }

  // ── Albums ──

  /// Track list and introduction for a MusicBrainz release group.
  Future<AlbumInfo> albumInfo(String releaseGroupId) async {
    final rg = await _getJson(
      Uri.parse(
        '$_mb/release-group/$releaseGroupId',
      ).replace(queryParameters: {'inc': 'releases+url-rels', 'fmt': 'json'}),
      musicBrainz: true,
    );
    if (rg is! Map) return const AlbumInfo();

    final description = (await _wikipedia(_relations(rg['relations'])))
        .description;

    final releases = [
      for (final r in (rg['releases'] as List? ?? const []))
        if (r is Map && r['id'] is String) r,
    ];
    if (releases.isEmpty) return AlbumInfo(description: description);

    // Official releases first, then the earliest date; undated ones last.
    int score(Map r) => r['status'] == 'Official' ? 0 : 1;
    String date(Map r) {
      final d = '${r['date'] ?? ''}';
      return d.isEmpty ? '9999' : d;
    }

    releases.sort((a, b) {
      final s = score(a).compareTo(score(b));
      return s != 0 ? s : date(a).compareTo(date(b));
    });

    final release = await _getJson(
      Uri.parse('$_mb/release/${releases.first['id']}')
          .replace(queryParameters: {'inc': 'recordings', 'fmt': 'json'}),
      musicBrainz: true,
    );
    final tracks = <Map<String, Object?>>[];
    if (release is Map) {
      final media = release['media'] as List? ?? const [];
      for (var i = 0; i < media.length; i++) {
        final medium = media[i];
        if (medium is! Map) continue;
        final disc = (medium['position'] as num?)?.toInt() ?? i + 1;
        for (final t in (medium['tracks'] as List? ?? const [])) {
          if (t is! Map) continue;
          final title = '${t['title'] ?? ''}'.trim();
          if (title.isEmpty) continue;
          tracks.add({
            'disc': disc,
            'number': (t['position'] as num?)?.toInt() ?? tracks.length + 1,
            'title': title,
            'durationMs': (t['length'] as num?)?.toInt() ?? 0,
          });
        }
      }
    }
    return AlbumInfo(description: description, tracks: tracks);
  }

  // ── Artists ──

  /// Introduction and picture for an artist. [mbid] may be empty, in which
  /// case only the name-based picture fallback is tried.
  Future<ArtistInfo> artistInfo(String mbid, String name) async {
    var description = '';
    var image = '';
    if (mbid.isNotEmpty) {
      final a = await _getJson(
        Uri.parse('$_mb/artist/$mbid')
            .replace(queryParameters: {'inc': 'url-rels', 'fmt': 'json'}),
        musicBrainz: true,
      );
      if (a is Map) {
        final wiki = await _wikipedia(_relations(a['relations']));
        description = wiki.description;
        image = wiki.imageUrl;
      }
    }
    if (image.isEmpty && name.isNotEmpty) image = await _deezerPicture(name);
    return ArtistInfo(description: description, imageUrl: image);
  }

  Future<String> _deezerPicture(String name) async {
    final j = await _getJson(
      Uri.https('api.deezer.com', '/search/artist', {'q': name, 'limit': '5'}),
    );
    if (j is! Map) return '';
    final want = name.trim().toLowerCase();
    for (final a in (j['data'] as List? ?? const [])) {
      if (a is! Map) continue;
      if ('${a['name'] ?? ''}'.trim().toLowerCase() != want) continue;
      for (final key in ['picture_xl', 'picture_big', 'picture_medium']) {
        final url = '${a[key] ?? ''}';
        // Deezer returns a generic placeholder (empty hash) for unknown artists.
        if (url.startsWith('http') && !url.contains('/images/artist//')) {
          return url;
        }
      }
    }
    return '';
  }

  // ── Wikipedia via Wikidata ──

  static List<Map> _relations(Object? raw) => [
    for (final r in (raw as List? ?? const []))
      if (r is Map) r,
  ];

  Future<({String description, String imageUrl})> _wikipedia(
    List<Map> relations,
  ) async {
    const none = (description: '', imageUrl: '');
    String? qid;
    for (final r in relations) {
      if (r['type'] != 'wikidata') continue;
      final url = r['url'];
      final resource = url is Map ? '${url['resource'] ?? ''}' : '';
      final m = RegExp(r'/(Q\d+)$').firstMatch(resource);
      if (m != null) {
        qid = m.group(1);
        break;
      }
    }
    if (qid == null) return none;

    final wd = await _getJson(
      Uri.parse('https://www.wikidata.org/wiki/Special:EntityData/$qid.json'),
    );
    if (wd is! Map) return none;
    final entity = (wd['entities'] as Map?)?[qid];
    final links = entity is Map ? entity['sitelinks'] : null;
    if (links is! Map) return none;

    var description = '';
    var imageUrl = '';
    // Chinese first, then English, then Japanese.
    for (final (site, lang) in const [
      ('zhwiki', 'zh'),
      ('enwiki', 'en'),
      ('jawiki', 'ja'),
    ]) {
      final title = (links[site] as Map?)?['title'];
      if (title is! String || title.isEmpty) continue;
      final s = await _getJson(
        Uri.https(
          '$lang.wikipedia.org',
          '/api/rest_v1/page/summary/${title.replaceAll(' ', '_')}',
        ),
      );
      if (s is! Map) continue;
      if (description.isEmpty) {
        description = '${s['extract'] ?? ''}'.trim();
      }
      if (imageUrl.isEmpty) {
        final thumb = (s['thumbnail'] as Map?)?['source'];
        if (thumb is String && thumb.isNotEmpty) {
          // Wikimedia thumbnails can be resized by editing the width segment.
          imageUrl = thumb.replaceFirst(RegExp(r'/\d+px-'), '/600px-');
        }
      }
      if (description.isNotEmpty && imageUrl.isNotEmpty) break;
    }
    return (description: description, imageUrl: imageUrl);
  }

  void dispose() => _client.close();
}
