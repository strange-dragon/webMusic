// QQ Music (QQ音乐) metadata for the scrape feature: songs and albums with
// cover art. Only metadata is read.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../musicbrainz_service.dart';

class QqMusicProvider {
  QqMusicProvider({http.Client? client}) : _client = client ?? http.Client();

  static const sourceId = 'qqmusic';
  static final _log = Logger('QqMusicProvider');

  final http.Client _client;

  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
    'Referer': 'https://y.qq.com/',
    'Origin': 'https://y.qq.com',
    'Content-Type': 'application/json',
  };

  static String albumCover(String mid) =>
      'https://y.gtimg.cn/music/photo_new/T002R800x800M000$mid.jpg';

  Future<Map<String, dynamic>?> _call(
    String module,
    String method,
    Map<String, Object?> param,
  ) async {
    try {
      final res = await _client
          .post(
            Uri.parse('https://u.y.qq.com/cgi-bin/musicu.fcg'),
            headers: _headers,
            body: jsonEncode({
              'comm': {'ct': '19', 'cv': '1859', 'uin': '0'},
              'req': {'module': module, 'method': method, 'param': param},
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        _log.fine('QQ $module.$method -> ${res.statusCode}');
        return null;
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      final req = j is Map ? j['req'] : null;
      final data = req is Map ? req['data'] : null;
      return data is Map<String, dynamic> ? data : null;
    } on Exception catch (e) {
      _log.warning('QQ request $module.$method failed: $e');
      return null;
    }
  }

  static int? _year(Object? date) {
    final m = RegExp(r'^(\d{4})').firstMatch('${date ?? ''}');
    final y = m == null ? null : int.tryParse(m.group(1)!);
    return y != null && y >= 1900 && y <= 2100 ? y : null;
  }

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final data = await _call(
      'music.search.SearchCgiService',
      'DoSearchForQQMusicDesktop',
      {
        'grp': 1,
        'num_per_page': 10,
        'page_num': 1,
        'query': '$artist $title'.trim(),
        'search_type': 0,
      },
    );
    final list = (((data?['body'] as Map?)?['song'] as Map?)?['list'] as List?) ?? const [];
    final out = <ScrapedTrack>[];
    for (final s in list) {
      if (s is! Map) continue;
      final singers = (s['singer'] as List?) ?? const [];
      final al = s['album'] is Map ? s['album'] as Map : const {};
      final mid = '${al['mid'] ?? ''}';
      out.add(
        ScrapedTrack(
          id: '${s['mid'] ?? s['id']}',
          title: '${s['name'] ?? s['title'] ?? ''}',
          artist: [
            for (final x in singers)
              if (x is Map && '${x['name'] ?? ''}'.isNotEmpty) '${x['name']}',
          ].join(' / '),
          artistId: singers.isNotEmpty && singers.first is Map
              ? '${(singers.first as Map)['mid'] ?? ''}'
              : null,
          album: '${al['name'] ?? al['title'] ?? ''}'.isEmpty
              ? null
              : '${al['name'] ?? al['title']}',
          albumId: mid.isEmpty ? null : mid,
          year: _year(s['time_public']),
          trackNumber: (s['index_album'] as num?)?.toInt(),
          discNumber: (s['index_cd'] as num?)?.toInt(),
          coverUrl: mid.isEmpty ? null : albumCover(mid),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final data = await _call(
      'music.search.SearchCgiService',
      'DoSearchForQQMusicDesktop',
      {
        'grp': 1,
        'num_per_page': 10,
        'page_num': 1,
        'query': '$artist $album'.trim(),
        'search_type': 2,
      },
    );
    final list = (((data?['body'] as Map?)?['album'] as Map?)?['list'] as List?) ?? const [];
    final out = <ScrapedAlbum>[];
    for (final a in list) {
      if (a is! Map) continue;
      final mid = '${a['albumMID'] ?? a['albumMid'] ?? ''}';
      if (mid.isEmpty) continue;
      final pic = '${a['albumPic'] ?? ''}';
      out.add(
        ScrapedAlbum(
          id: mid,
          title: '${a['albumName'] ?? ''}',
          artist: '${a['singerName'] ?? ''}',
          artistId: '${a['singerMID'] ?? a['singerMid'] ?? ''}'.isEmpty
              ? null
              : '${a['singerMID'] ?? a['singerMid']}',
          year: _year(a['publicTime']),
          coverUrl: pic.startsWith('http') ? pic.replaceFirst('http://', 'https://') : albumCover(mid),
          trackCount: (a['song_count'] as num?)?.toInt(),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  /// Artist picture from the singer's mid (QQ serves it at a fixed address).
  static String artistImage(String singerMid) => singerMid.isEmpty
      ? ''
      : 'https://y.gtimg.cn/music/photo_new/T001R800x800M000$singerMid.jpg';

  void dispose() => _client.close();
}
