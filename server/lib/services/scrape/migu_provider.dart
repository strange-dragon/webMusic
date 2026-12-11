// Migu Music (咪咕音乐) metadata for the scrape feature: songs and albums with
// covers, and time-stamped lyrics. Only metadata is read.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'lyrics.dart';

class MiguProvider {
  MiguProvider({http.Client? client}) : _client = client ?? http.Client();

  static const sourceId = 'migu';
  static final _log = Logger('MiguProvider');

  final http.Client _client;

  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
    'Referer': 'https://music.migu.cn/',
  };

  Future<Map<String, dynamic>?> _search(String text, String kind, int count) async {
    try {
      final res = await _client
          .get(
            Uri.https('c.musicapp.migu.cn', '/v1.0/content/search_all.do', {
              'text': text,
              'pageNo': '1',
              'pageSize': '$count',
              'searchSwitch': jsonEncode({kind: 1}),
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return j is Map<String, dynamic> ? j : null;
    } on Exception catch (e) {
      _log.warning('Migu search failed: $e');
      return null;
    }
  }

  /// The largest cover in an `imgItems` list.
  static String? _cover(Object? items) {
    if (items is! List) return null;
    String? best;
    for (final i in items) {
      if (i is! Map) continue;
      final img = '${i['img'] ?? ''}';
      if (img.isEmpty) continue;
      // Sizes are "01" (small) … "03" (large); later entries win.
      best = img;
    }
    return best?.replaceFirst('http://', 'https://');
  }

  static String _names(Object? list) => [
    for (final x in (list as List? ?? const []))
      if (x is Map && '${x['name'] ?? ''}'.isNotEmpty) '${x['name']}',
  ].join(' / ');

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final j = await _search('$artist $title'.trim(), 'song', 20);
    final list = ((j?['songResultData'] as Map?)?['result'] as List?) ?? const [];
    final out = <ScrapedTrack>[];
    for (final s in list) {
      if (s is! Map) continue;
      final singers = (s['singers'] as List?) ?? const [];
      final albums = (s['albums'] as List?) ?? const [];
      final al = albums.isNotEmpty && albums.first is Map ? albums.first as Map : const {};
      final lyricUrl = '${s['lyricUrl'] ?? ''}';
      out.add(
        ScrapedTrack(
          // The id carries the lyric address, so lyrics need no second search.
          id: lyricUrl.isEmpty ? '${s['id']}' : lyricUrl,
          title: '${s['name'] ?? ''}',
          artist: _names(singers),
          artistId: singers.isNotEmpty && singers.first is Map
              ? '${(singers.first as Map)['id']}'
              : null,
          album: '${al['name'] ?? ''}'.isEmpty ? null : '${al['name']}',
          albumId: al['id'] == null ? null : '${al['id']}',
          coverUrl: _cover(s['imgItems']),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final j = await _search('$artist $album'.trim(), 'album', 20);
    final list = ((j?['albumResultData'] as Map?)?['result'] as List?) ?? const [];
    final out = <ScrapedAlbum>[];
    for (final a in list) {
      if (a is! Map) continue;
      final singers = (a['singers'] as List?) ?? const [];
      // Albums name the artist in a plain `singer` string.
      final singer = '${a['singer'] ?? ''}'.trim();
      final date = RegExp(r'^(\d{4})').firstMatch('${a['publishDate'] ?? ''}');
      out.add(
        ScrapedAlbum(
          id: '${a['id']}',
          title: '${a['name'] ?? ''}',
          artist: singer.isNotEmpty ? singer : _names(singers),
          artistId: singers.isNotEmpty && singers.first is Map
              ? '${(singers.first as Map)['id']}'
              : null,
          year: date == null ? null : int.tryParse(date.group(1)!),
          coverUrl: _cover(a['imgItems']),
          source: sourceId,
        ),
      );
    }
    return out.where((a) => a.title.isNotEmpty).toList();
  }

  /// Introduction of an album (resource type 2003).
  Future<AlbumInfo> albumInfo(String albumId) async {
    try {
      final res = await _client
          .get(
            Uri.https('c.musicapp.migu.cn', '/v1.0/content/resourceinfo.do', {
              'resourceId': albumId,
              'resourceType': '2003',
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const AlbumInfo();
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      final list = j is Map ? j['resource'] as List? : null;
      final first = list != null && list.isNotEmpty && list.first is Map
          ? list.first as Map
          : null;
      final summary = '${first?['summary'] ?? ''}';
      // Paragraphs are indented with full-width spaces.
      final text = summary
          .split('\n')
          .map((l) => l.replaceFirst(RegExp(r'^[\s\u3000]+'), '').trimRight())
          .join('\n')
          .trim();
      return AlbumInfo(description: text);
    } on Exception catch (e) {
      _log.warning('Migu album info failed: $e');
      return const AlbumInfo();
    }
  }

  /// Lyrics from the address stored in the track id by [searchTracks].
  Future<ScrapedLyrics> lyrics(String idOrUrl) async {
    final uri = Uri.tryParse(idOrUrl);
    // The address arrives from the browser: only Migu's own hosts qualify
    // ("evilmigu.cn" must not pass a plain suffix test).
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        !(uri.host == 'migu.cn' || uri.host.endsWith('.migu.cn'))) {
      return const ScrapedLyrics();
    }
    try {
      final res = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const ScrapedLyrics();
      return ScrapedLyrics(lrc: utf8.decode(res.bodyBytes, allowMalformed: true).trim());
    } on Exception catch (e) {
      _log.warning('Migu lyrics failed: $e');
      return const ScrapedLyrics();
    }
  }

  void dispose() => _client.close();
}
