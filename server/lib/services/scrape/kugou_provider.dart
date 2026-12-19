// Kugou Music (酷狗音乐) metadata for the scrape feature: songs and albums
// with covers and introductions. Only metadata is read.
//
// mobilecdn.kugou.com serves a certificate for another host name, so HTTPS
// cannot be verified; the plain-HTTP endpoint is used. Only public catalogue
// metadata crosses it, nothing about the user.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';

class KugouProvider {
  KugouProvider({http.Client? client}) : _client = client ?? http.Client();

  static const sourceId = 'kugou';
  static final _log = Logger('KugouProvider');

  final http.Client _client;

  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
  };

  Future<Map<String, dynamic>?> _json(
    String path,
    Map<String, String> query, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final res = await _client
          .get(Uri.http('mobilecdn.kugou.com', path, query), headers: _headers)
          .timeout(timeout);
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return j is Map<String, dynamic> ? j : null;
    } on Exception catch (e) {
      _log.warning('Kugou request $path failed: $e');
      return null;
    }
  }

  static int? _year(Object? date) {
    final m = RegExp(r'^(\d{4})').firstMatch('${date ?? ''}');
    final y = m == null ? null : int.tryParse(m.group(1)!);
    return y != null && y >= 1900 && y <= 2100 ? y : null;
  }

  static String? _img(Object? url, {int size = 400}) {
    final u = '${url ?? ''}';
    if (u.isEmpty) return null;
    return u.replaceAll('{size}', '$size').replaceFirst('http://', 'https://');
  }

  static bool isAlbumId(Object? value) =>
      value != null && RegExp(r'^[1-9][0-9]{0,18}$').hasMatch('$value');

  static final _placeholderImage = RegExp(
    r'^(?:(?:default|placeholder|no|missing)[_-]?(?:album|cover|image|pic)?|(?:album|cover|image|pic)[_-]?(?:default|placeholder|empty))$',
    caseSensitive: false,
  );

  /// Album metadata is served over HTTP. Only use an official album image
  /// from the observed CDN path, and always fetch the image over HTTPS.
  static String? albumCoverUrl(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value.trim().replaceAll('{size}', '400'));
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host != 'imge.kugou.com' ||
        uri.userInfo.isNotEmpty || uri.hasPort || uri.hasQuery || uri.hasFragment ||
        !RegExp(r'^/stdmusic/[0-9]+/[0-9]{8}/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$',
            caseSensitive: false).hasMatch(uri.path)) return null;
    if (_placeholderImage.hasMatch(uri.pathSegments.last.split('.').first)) {
      return null;
    }
    return uri.replace(scheme: 'https').toString();
  }

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final j = await _json('/api/v3/search/song', {
      'format': 'json',
      'keyword': '$artist $title'.trim(),
      'page': '1',
      'pagesize': '20',
    });
    final list = ((j?['data'] as Map?)?['info'] as List?) ?? const [];
    final out = <ScrapedTrack>[];
    for (final s in list) {
      if (s is! Map) continue;
      final albumId = '${s['album_id'] ?? ''}';
      out.add(
        ScrapedTrack(
          id: '${s['hash'] ?? ''}',
          title: '${s['songname'] ?? ''}',
          artist: '${s['singername'] ?? ''}',
          album: '${s['album_name'] ?? ''}'.isEmpty ? null : '${s['album_name']}',
          albumId: isAlbumId(albumId) ? albumId : null,
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final j = await _json('/api/v3/search/album', {
      'format': 'json',
      'keyword': '$artist $album'.trim(),
      'page': '1',
      'pagesize': '20',
    });
    final list = ((j?['data'] as Map?)?['info'] as List?) ?? const [];
    final out = <ScrapedAlbum>[];
    for (final a in list) {
      if (a is! Map) continue;
      out.add(
        ScrapedAlbum(
          id: '${a['albumid'] ?? ''}',
          title: '${a['albumname'] ?? ''}',
          artist: '${a['singername'] ?? ''}',
          artistId: a['singerid'] == null ? null : '${a['singerid']}',
          year: _year(a['publishtime']),
          coverUrl: _img(a['imgurl']),
          trackCount: (a['songcount'] as num?)?.toInt(),
          source: sourceId,
        ),
      );
    }
    return out.where((a) => a.id.isNotEmpty && a.title.isNotEmpty).toList();
  }

  Future<Map<String, dynamic>?> _albumMetadata(
    String albumId, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (!isAlbumId(albumId)) return null;
    final info = await _json(
      '/api/v3/album/info',
      {'albumid': albumId},
      timeout: timeout,
    );
    final data = info?['data'];
    return data is Map<String, dynamic> ? data : null;
  }

  static String? _exactAlbumCover(Map<String, dynamic>? data, String albumId) =>
      '${data?['albumid']}' == albumId ? albumCoverUrl(data?['imgurl']) : null;

  /// Preview only: no retries, catalog guesses or album track-list request.
  Future<String?> albumArtwork(
    String albumId, {
    required Duration timeout,
  }) async => _exactAlbumCover(
    await _albumMetadata(albumId, timeout: timeout),
    albumId,
  );

  /// Introduction and track list of an album.
  Future<AlbumInfo> albumInfo(String albumId) async {
    if (!isAlbumId(albumId)) return const AlbumInfo();
    final data = await _albumMetadata(albumId);
    final description = '${data?['intro'] ?? ''}'.trim();
    final songs = await _json('/api/v3/album/song', {
      'albumid': albumId,
      'page': '1',
      'pagesize': '200',
    });
    final list = ((songs?['data'] as Map?)?['info'] as List?) ?? const [];
    final tracks = <Map<String, Object?>>[];
    for (var i = 0; i < list.length; i++) {
      final s = list[i];
      if (s is! Map) continue;
      // The name field differs between endpoints; as a last resort take it
      // from "Artist - Title".
      var name = '${s['songname'] ?? s['name'] ?? s['audio_name'] ?? ''}'.trim();
      if (name.isEmpty) {
        final file = '${s['filename'] ?? ''}';
        final cut = file.indexOf(' - ');
        name = (cut >= 0 ? file.substring(cut + 3) : file).trim();
      }
      if (name.isEmpty) continue;
      tracks.add({
        'disc': 1,
        'number': i + 1,
        'title': name,
        'durationMs':
            (((s['duration'] ?? s['timelength']) as num?)?.toInt() ?? 0) * 1000,
      });
    }
    return AlbumInfo(
      description: description, tracks: tracks,
      coverUrl: _exactAlbumCover(data, albumId),
    );
  }

  void dispose() => _client.close();
}
