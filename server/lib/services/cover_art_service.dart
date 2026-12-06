// Online album cover lookup and caching.
//
// Uses MusicBrainz + CoverArt Archive to find album artwork by (artist, album).
// Results are cached on disk so repeated scans don't hammer the public APIs.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'image_cache_service.dart';

class CoverArtService {
  CoverArtService({
    required this.cacheDirectory,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String cacheDirectory;
  final http.Client _client;
  static final _log = Logger('CoverArtService');

  static const _userAgent = 'webMusic/3.0 (https://github.com/strange-dragon/webMusic)';
  static const _mbBase = 'https://musicbrainz.org/ws/2';
  static const _caaBase = 'https://coverartarchive.org/release';

  /// Looks up the best cover URL for an album by artist and title.
  /// Returns the direct image URL (CoverArt Archive) or null if not found.
  Future<String?> lookupCoverUrl(String artist, String album) async {
    if (artist.isEmpty || album.isEmpty) return null;

    // 1. Search MusicBrainz for the release group
    _log.fine('Looking up cover: artist="$artist" album="$album"');
    final releaseGroupId = await _searchReleaseGroup(artist, album);
    if (releaseGroupId == null) {
      _log.fine('No release group found for artist="$artist" album="$album"');
      return null;
    }

    // 2. Find a release in that group with cover art
    final releaseId = await _findReleaseWithArt(releaseGroupId);
    if (releaseId == null) {
      _log.fine('No release with art found for release group $releaseGroupId');
      return null;
    }

    // 3. Get the front cover image URL from CoverArt Archive
    final url = '$_caaBase/$releaseId/front';
    _log.fine('Found cover URL: $url');
    return url;
  }

  /// Searches MusicBrainz for a release group matching artist + album.
  Future<String?> _searchReleaseGroup(String artist, String album) async {
    final query = Uri.parse('$_mbBase/release-group').replace(queryParameters: {
      'query': 'releasegroup:"${_escape(album)}" AND artist:"${_escape(artist)}"',
      'fmt': 'json',
      'limit': '5',
    });

    final res = await _get(query);
    if (res == null) return null;

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final groups = data['release-groups'] as List<dynamic>?;
    if (groups == null || groups.isEmpty) return null;

    // Prefer primary type "Album" or "Single"
    for (final g in groups) {
      final type = g['primary-type'] as String?;
      if (type == 'Album' || type == 'Single' || type == 'EP') {
        return g['id'] as String?;
      }
    }
    return groups.first['id'] as String?;
  }

  /// Finds a release in the release group that has cover art.
  Future<String?> _findReleaseWithArt(String releaseGroupId) async {
    final query = Uri.parse('$_mbBase/release').replace(queryParameters: {
      'release-group': releaseGroupId,
      'fmt': 'json',
      'limit': '25',
      'inc': 'release-groups',
    });

    final res = await _get(query);
    if (res == null) return null;

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final releases = data['releases'] as List<dynamic>?;
    if (releases == null || releases.isEmpty) return null;

    // Prefer releases with cover art flag
    for (final r in releases) {
      if (r['cover-art-archive']?['artwork'] == true) {
        return r['id'] as String?;
      }
    }
    // Fallback: first release
    return releases.first['id'] as String?;
  }

  /// Fetches and caches the cover image, returns the local file path.
  Future<String?> fetchAndCacheCover(String artist, String album) async {
    final url = await lookupCoverUrl(artist, album);
    if (url == null) return null;

    final uri = Uri.parse(url);
    final cache = ImageCacheService(cacheDirectory: cacheDirectory);
    final file = cache.fileFor(uri);

    if (await file.exists()) {
      _log.fine('Cover already cached: ${file.path}');
      return file.path;
    }

    final res = await _get(uri);
    if (res == null || res.statusCode != 200) {
      _log.warning('Failed to fetch cover from $url: ${res?.statusCode}');
      return null;
    }

    final contentType = res.headers['content-type'] ?? 'image/jpeg';
    await cache.store(file, res.bodyBytes, contentType);
    _log.fine('Cover cached: ${file.path}');
    return file.path;
  }

  Future<http.Response?> _get(Uri uri) async {
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        _log.fine('GET $uri (attempt $attempt/3)');
        final res = await _client
            .get(uri, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          return res;
        }
        if (res.statusCode == 503) {
          _log.warning('CoverArt rate limited (503), retrying in ${attempt}s...');
          await Future.delayed(Duration(seconds: attempt));
          continue;
        }
        _log.warning('CoverArt request failed with status ${res.statusCode}: ${res.body}');
        return null;
      } on Exception catch (e) {
        _log.warning('CoverArt request failed (attempt $attempt): $e');
        if (attempt == 3) return null;
        await Future.delayed(Duration(seconds: attempt));
      }
    }
    return null;
  }

  static String _escape(String s) => s.replaceAll('"', '\\"');

  void dispose() => _client.close();
}
