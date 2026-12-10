// QQ Music (QQ音乐) metadata for the scrape feature: songs and albums with
// cover art, album track lists and introductions, and artist pictures and
// biographies. Only metadata is read.
//
// The newer musicu.fcg search asks for a login and answers with an empty list,
// so the plain web endpoints on c.y.qq.com are used.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'lyrics.dart';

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
  };

  static String albumCover(String mid) =>
      'https://y.gtimg.cn/music/photo_new/T002R800x800M000$mid.jpg';

  /// Artist picture from the singer's mid (QQ serves it at a fixed address).
  static String artistImage(String singerMid) => singerMid.isEmpty
      ? ''
      : 'https://y.gtimg.cn/music/photo_new/T001R800x800M000$singerMid.jpg';

  Future<String?> _get(Uri uri) async {
    // The endpoint sometimes answers 5xx for a moment; ask once more.
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final res = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          return utf8.decode(res.bodyBytes, allowMalformed: true);
        }
        _log.fine('QQ $uri -> ${res.statusCode}');
        if (res.statusCode < 500) return null;
      } on Exception catch (e) {
        _log.warning('QQ request $uri failed: $e');
      }
      if (attempt == 1) await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    return null;
  }

  Future<Map<String, dynamic>?> _json(Uri uri) async {
    final body = await _get(uri);
    if (body == null) return null;
    try {
      final j = jsonDecode(body);
      return j is Map<String, dynamic> ? j : null;
    } on FormatException {
      return null;
    }
  }

  Uri _search(String query, int type, int count) => Uri.https(
    'c.y.qq.com',
    '/soso/fcgi-bin/client_search_cp',
    {
      'w': query,
      'format': 'json',
      'n': '$count',
      'p': '1',
      't': '$type',
    },
  );

  static int? _yearOfDate(Object? date) {
    final m = RegExp(r'^(\d{4})').firstMatch('${date ?? ''}');
    final y = m == null ? null : int.tryParse(m.group(1)!);
    return y != null && y >= 1900 && y <= 2100 ? y : null;
  }

  /// QQ reports 0 or nonsense (e.g. -31073) as the track number of songs that
  /// are not on an album; keep only plausible values.
  static int? _plausible(Object? n, {int max = 999}) {
    final v = n is num ? n.toInt() : int.tryParse('${n ?? ''}');
    return v != null && v >= 1 && v <= max ? v : null;
  }

  static int? _yearOfSeconds(Object? seconds) {
    final v = seconds is num ? seconds.toInt() : int.tryParse('${seconds ?? ''}') ?? 0;
    if (v <= 0) return null;
    final y = DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true).year;
    return y >= 1900 && y <= 2100 ? y : null;
  }

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final j = await _json(_search('$artist $title'.trim(), 0, 20));
    final list = (((j?['data'] as Map?)?['song'] as Map?)?['list'] as List?) ?? const [];
    final out = <ScrapedTrack>[];
    for (final s in list) {
      if (s is! Map) continue;
      final singers = (s['singer'] as List?) ?? const [];
      final albumMid = '${s['albummid'] ?? ''}';
      final albumName = '${s['albumname'] ?? ''}';
      out.add(
        ScrapedTrack(
          id: '${s['songmid'] ?? s['songid'] ?? ''}',
          title: '${s['songname'] ?? ''}',
          artist: [
            for (final x in singers)
              if (x is Map && '${x['name'] ?? ''}'.isNotEmpty) '${x['name']}',
          ].join(' / '),
          artistId: singers.isNotEmpty && singers.first is Map
              ? '${(singers.first as Map)['mid'] ?? ''}'
              : null,
          album: albumName.isEmpty ? null : albumName,
          albumId: albumMid.isEmpty ? null : albumMid,
          year: _yearOfSeconds(s['pubtime']),
          trackNumber: _plausible(s['cdIdx']),
          coverUrl: albumMid.isEmpty ? null : albumCover(albumMid),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final j = await _json(_search('$artist $album'.trim(), 8, 20));
    final list = (((j?['data'] as Map?)?['album'] as Map?)?['list'] as List?) ?? const [];
    final out = <ScrapedAlbum>[];
    for (final a in list) {
      if (a is! Map) continue;
      final mid = '${a['albumMID'] ?? ''}';
      if (mid.isEmpty) continue;
      final singerMid = '${a['singerMID'] ?? ''}';
      out.add(
        ScrapedAlbum(
          id: mid,
          title: '${a['albumName'] ?? ''}',
          artist: '${a['singerName'] ?? ''}',
          artistId: singerMid.isEmpty ? null : singerMid,
          year: _yearOfDate(a['publicTime']),
          coverUrl: albumCover(mid),
          trackCount: (a['song_count'] as num?)?.toInt(),
          source: sourceId,
        ),
      );
    }
    return out;
  }

  /// Introduction and track list of the album with this mid.
  Future<AlbumInfo> albumInfo(String albumMid) async {
    final j = await _json(
      Uri.https('c.y.qq.com', '/v8/fcg-bin/fcg_v8_album_info_cp.fcg', {
        'albummid': albumMid,
        'format': 'json',
        'newsong': '1',
      }),
    );
    final data = j?['data'];
    if (data is! Map) return const AlbumInfo();
    final tracks = <Map<String, Object?>>[];
    final songs = (data['list'] as List?) ?? const [];
    for (var i = 0; i < songs.length; i++) {
      final s = songs[i];
      if (s is! Map) continue;
      final name = '${s['songname'] ?? s['songName'] ?? s['name'] ?? ''}'.trim();
      if (name.isEmpty) continue;
      final interval = (s['interval'] as num?)?.toInt() ?? 0;
      tracks.add({
        'disc': _plausible(s['belongCD'], max: 99) ?? 1,
        // The list is in album order; cdIdx is often 0 here.
        'number': _plausible(s['cdIdx']) ?? i + 1,
        'title': name,
        'durationMs': interval * 1000,
      });
    }
    return AlbumInfo(
      description: '${data['desc'] ?? ''}'.trim(),
      tracks: tracks,
    );
  }

  /// Time-stamped lyrics of the song with this mid (and the translation).
  Future<ScrapedLyrics> lyrics(String songMid) async {
    final j = await _json(
      Uri.https('c.y.qq.com', '/lyric/fcgi-bin/fcg_query_lyric_new.fcg', {
        'songmid': songMid,
        'format': 'json',
        'nobase64': '1',
      }),
    );
    return ScrapedLyrics(
      lrc: '${j?['lyric'] ?? ''}'.trim(),
      translation: '${j?['trans'] ?? ''}'.trim(),
    );
  }

  /// Picture and biography of an artist, by QQ singer mid.
  Future<ArtistInfo> artistInfo(String singerMid) async {
    if (singerMid.isEmpty) return const ArtistInfo();
    final xml = await _get(
      Uri.https('c.y.qq.com', '/splcloud/fcgi-bin/fcg_get_singer_desc.fcg', {
        'singermid': singerMid,
        'utf8': '1',
        'outCharset': 'utf-8',
        'format': 'xml',
      }),
    );
    var description = '';
    if (xml != null) {
      final m = RegExp(r'<desc><!\[CDATA\[(.*?)\]\]></desc>', dotAll: true)
          .firstMatch(xml);
      description = m?.group(1)?.trim() ?? '';
    }
    return ArtistInfo(
      description: description,
      imageUrl: artistImage(singerMid),
    );
  }

  void dispose() => _client.close();
}
