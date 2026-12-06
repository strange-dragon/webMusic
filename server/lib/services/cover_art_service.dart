// Online album cover lookup and caching.
//
// Uses MusicBrainz + CoverArt Archive to find album artwork by (artist, album).
// Results are cached on disk so repeated scans don't hammer the public APIs.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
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
  static const _caaGroupBase = 'https://coverartarchive.org/release-group';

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

    // 2. CoverArt Archive resolves a release-group to a release that really
    // has artwork, so a release-group URL works where a guessed release id
    // often 404s.
    final url = '$_caaGroupBase/$releaseGroupId/front';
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
    return (groups.first as Map<String, dynamic>)['id'] as String?;
  }

  /// Fetches and caches the cover image, returns the local file path.
  Future<String?> fetchAndCacheCover(String artist, String album) async {
    final url = await lookupCoverUrl(artist, album);
    if (url == null) return null;
    return fetchAndCacheFromUrl(url);
  }

  /// Downloads [url] (redirects are followed; CoverArt Archive redirects to
  /// archive.org) and stores it as `<cacheDirectory>/<sha1>.<ext>`.
  ///
  /// The file keeps a real image extension and lives inside [cacheDirectory],
  /// which must be the server's cover cache: `/api/library/cover` only serves
  /// files from music roots and that directory, and decides the content type
  /// from the extension.
  Future<String?> fetchAndCacheFromUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    final key = sha1.convert(utf8.encode(uri.toString())).toString();
    for (final ext in _extensions.values.toSet()) {
      final hit = File('$cacheDirectory/scraped-$key.$ext');
      if (await hit.exists()) return hit.path;
    }

    final res = await _get(uri);
    if (res == null || res.bodyBytes.isEmpty) {
      _log.warning('Failed to fetch cover from $url');
      return null;
    }
    final mime = (res.headers['content-type'] ?? '').split(';').first.trim();
    final ext = _extensions[mime] ?? _sniff(res.bodyBytes);
    if (ext == null) {
      _log.warning('Not an image ($mime) from $url');
      return null;
    }
    await Directory(cacheDirectory).create(recursive: true);
    final file = File('$cacheDirectory/scraped-$key.$ext');
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(res.bodyBytes, flush: true);
    await tmp.rename(file.path);
    _log.fine('Cover cached: ${file.path}');
    return file.path;
  }

  static const _extensions = {
    'image/jpeg': 'jpg',
    'image/jpg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'image/bmp': 'bmp',
  };

  /// Falls back to magic bytes when the server sends a generic content type.
  static String? _sniff(List<int> b) {
    if (b.length > 3 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) {
      return 'jpg';
    }
    if (b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e) {
      return 'png';
    }
    if (b.length > 12 &&
        b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 &&
        b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
      return 'webp';
    }
    return null;
  }

  Future<http.Response?> _get(Uri uri) async {
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        _log.fine('GET $uri (attempt $attempt/3)');
        final res = await _client
            .get(uri, headers: {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          return res;
        }
        if (res.statusCode == 503) {
          _log.warning('CoverArt rate limited (503), retrying in ${attempt}s...');
          await Future.delayed(Duration(seconds: attempt));
          continue;
        }
        _log.warning('CoverArt request failed with status ${res.statusCode}: $uri');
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
