// NetEase Cloud Music (网易云音乐) metadata for the scrape feature.
//
// Only metadata is read here (titles, artists, albums, years, covers, album
// track lists and introductions); nothing is downloaded from the music
// catalogue. The endpoints are the plain web ones that need no login.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'lyrics.dart';

class NeteaseProvider {
  NeteaseProvider({http.Client? client}) : _client = client ?? http.Client();

  static const sourceId = 'netease';
  static const _base = 'https://music.163.com';
  static final _log = Logger('NeteaseProvider');

  final http.Client _client;

  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
    'Referer': 'https://music.163.com/',
    'Cookie': 'appver=2.0.2; os=pc',
  };

  Future<Map<String, dynamic>?> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, String>? form,
  }) async {
    try {
      final uri = Uri.parse('$_base$path').replace(queryParameters: query);
      final res = await (method == 'POST'
              ? _client.post(uri, headers: _headers, body: form)
              : _client.get(uri, headers: _headers))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        _log.fine('$method $uri -> ${res.statusCode}');
        return null;
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return j is Map<String, dynamic> ? j : null;
    } on Exception catch (e) {
      _log.warning('NetEase request $path failed: $e');
      return null;
    }
  }

  /// A cover address at a useful size.
  static String _pic(Object? url) {
    final u = '${url ?? ''}';
    if (u.isEmpty) return '';
    final https = u.replaceFirst('http://', 'https://');
    return https.contains('?') ? https : '$https?param=800y800';
  }

  static int? _year(Object? ms) {
    final v = (ms is num) ? ms.toInt() : int.tryParse('${ms ?? ''}') ?? 0;
    if (v <= 0) return null;
    final y = DateTime.fromMillisecondsSinceEpoch(v, isUtc: true).year;
    return y >= 1900 && y <= 2100 ? y : null;
  }

  static String _names(Object? list) => [
    for (final a in (list as List? ?? const []))
      if (a is Map && '${a['name'] ?? ''}'.isNotEmpty) '${a['name']}',
  ].join(' / ');

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final j = await _request(
      'POST',
      '/api/cloudsearch/pc',
      form: {
        's': '$artist $title'.trim(),
        'type': '1',
        'limit': '30',
        'offset': '0',
        'total': 'true',
      },
    );
    final songs = ((j?['result'] as Map?)?['songs'] as List?) ?? const [];
    final out = <ScrapedTrack>[];
    for (final s in songs) {
      if (s is! Map) continue;
      final al = s['al'] is Map ? s['al'] as Map : const {};
      final ar = (s['ar'] as List?) ?? const [];
      final firstArtist = ar.isNotEmpty && ar.first is Map ? ar.first as Map : const {};
      out.add(
        ScrapedTrack(
          id: '${s['id']}',
          title: '${s['name'] ?? ''}',
          artist: _names(ar),
          artistId: firstArtist['id'] == null ? null : '${firstArtist['id']}',
          album: '${al['name'] ?? ''}'.isEmpty ? null : '${al['name']}',
          albumId: al['id'] == null || '${al['id']}' == '0' ? null : '${al['id']}',
          year: _year(s['publishTime']),
          trackNumber: (s['no'] as num?)?.toInt(),
          discNumber: int.tryParse('${s['cd'] ?? ''}'),
          coverUrl: _pic(al['picUrl']).isEmpty ? null : _pic(al['picUrl']),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final j = await _request(
      'POST',
      '/api/cloudsearch/pc',
      form: {
        's': '$artist $album'.trim(),
        'type': '10',
        'limit': '10',
        'offset': '0',
        'total': 'true',
      },
    );
    final albums = ((j?['result'] as Map?)?['albums'] as List?) ?? const [];
    final out = <ScrapedAlbum>[];
    for (final a in albums) {
      if (a is! Map) continue;
      final ar = a['artist'] is Map ? a['artist'] as Map : const {};
      out.add(
        ScrapedAlbum(
          id: '${a['id']}',
          title: '${a['name'] ?? ''}',
          artist: '${ar['name'] ?? _names(a['artists'])}',
          artistId: ar['id'] == null ? null : '${ar['id']}',
          year: _year(a['publishTime']),
          coverUrl: _pic(a['picUrl']).isEmpty ? null : _pic(a['picUrl']),
          trackCount: (a['size'] as num?)?.toInt(),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  /// Track list and introduction of an album.
  Future<AlbumInfo> albumInfo(String albumId) async {
    // Without ext=true the introduction text comes back empty.
    final j = await _request(
      'GET',
      '/api/album/$albumId',
      query: {'ext': 'true'},
    );
    final album = j?['album'];
    if (album is! Map) return const AlbumInfo();
    final description = '${album['description'] ?? ''}'.trim().isNotEmpty
        ? '${album['description']}'.trim()
        : '${album['briefDesc'] ?? ''}'.trim();
    final tracks = <Map<String, Object?>>[];
    final songs = (album['songs'] as List?) ?? const [];
    for (var i = 0; i < songs.length; i++) {
      final s = songs[i];
      if (s is! Map) continue;
      final title = '${s['name'] ?? ''}'.trim();
      if (title.isEmpty) continue;
      tracks.add({
        'disc': int.tryParse('${s['cd'] ?? s['disc'] ?? ''}') ?? 1,
        'number': (s['no'] as num?)?.toInt() ?? (s['position'] as num?)?.toInt() ?? i + 1,
        'title': title,
        'durationMs': (s['duration'] as num?)?.toInt() ?? (s['dt'] as num?)?.toInt() ?? 0,
      });
    }
    return AlbumInfo(description: description, tracks: tracks);
  }

  /// Picture and biography of an artist, by NetEase artist id.
  Future<ArtistInfo> artistInfo(String artistId) async {
    final j = await _request('GET', '/api/artist/$artistId');
    final artist = j?['artist'];
    if (artist is! Map) return const ArtistInfo();
    var description = '${artist['briefDesc'] ?? ''}'.trim();
    if (description.isEmpty) {
      final intro = await _request(
        'GET',
        '/api/artist/introduction',
        query: {'id': artistId},
      );
      description = '${intro?['briefDesc'] ?? ''}'.trim();
    }
    final pic = '${artist['picUrl'] ?? artist['img1v1Url'] ?? ''}';
    return ArtistInfo(
      description: description,
      // NetEase's generic placeholder avatar is not a picture of the artist.
      imageUrl: pic.contains('5639395138885805') ? '' : _pic(pic),
    );
  }

  /// Time-stamped lyrics (and the translation, when there is one).
  Future<ScrapedLyrics> lyrics(String songId) async {
    final j = await _request(
      'GET',
      '/api/song/lyric',
      query: {'id': songId, 'lv': '-1', 'tv': '-1'},
    );
    String of(String key) {
      final m = j?[key];
      return m is Map ? '${m['lyric'] ?? ''}'.trim() : '';
    }

    return ScrapedLyrics(lrc: of('lrc'), translation: of('tlyric'));
  }

  /// Looks an artist up by name (used when the song came from another source).
  Future<ArtistInfo> artistInfoByName(String name) async {
    final j = await _request(
      'POST',
      '/api/cloudsearch/pc',
      form: {'s': name, 'type': '100', 'limit': '3', 'offset': '0', 'total': 'true'},
    );
    final artists = ((j?['result'] as Map?)?['artists'] as List?) ?? const [];
    final want = name.trim().toLowerCase();
    for (final a in artists) {
      if (a is! Map || a['id'] == null) continue;
      if ('${a['name'] ?? ''}'.trim().toLowerCase() == want) {
        return artistInfo('${a['id']}');
      }
    }
    return const ArtistInfo();
  }

  void dispose() => _client.close();
}
