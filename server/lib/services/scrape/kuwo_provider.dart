// Kuwo Music (酷我音乐) metadata for the scrape feature: songs, albums with
// covers, and time-stamped lyrics. Only metadata is read.
//
// The search endpoint answers with a JavaScript object literal (single
// quotes), not JSON, so it is read with a small tolerant parser.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../enrich_service.dart';
import '../musicbrainz_service.dart';
import 'lyrics.dart';

class KuwoProvider {
  KuwoProvider({http.Client? client}) : _client = client ?? http.Client();

  static const sourceId = 'kuwo';
  static final _log = Logger('KuwoProvider');

  final http.Client _client;

  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
  };

  Future<String?> _get(Uri uri) async {
    // Kuwo now and then drops or delays a request; ask once more.
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final res = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          return utf8.decode(res.bodyBytes, allowMalformed: true);
        }
        if (res.statusCode < 500) return null;
      } on Exception catch (e) {
        _log.warning('Kuwo request $uri failed: $e');
      }
      if (attempt == 1) {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
    }
    return null;
  }

  static final _field = RegExp(r"'([A-Za-z_0-9]+)':'((?:[^'\\]|\\.)*)'");

  /// The objects of the list named [key] in a Kuwo search answer, each as a
  /// map of its string fields. Songs carry nested objects (`'mvpayinfo':{...}`),
  /// so the list is cut at the top level by counting braces, outside strings.
  static List<Map<String, String>> parseObjects(String body, String key) {
    final marker = "'$key':[";
    final start = body.indexOf(marker);
    if (start < 0) return const [];
    final out = <Map<String, String>>[];
    var depth = 0;
    var inString = false;
    var objectStart = -1;
    for (var i = start + marker.length; i < body.length; i++) {
      final ch = body[i];
      if (inString) {
        if (ch == r'\') {
          i++; // skip the escaped character
        } else if (ch == "'") {
          inString = false;
        }
        continue;
      }
      if (ch == "'") {
        inString = true;
      } else if (ch == '{') {
        if (depth == 0) objectStart = i;
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0 && objectStart >= 0) {
          final fields = <String, String>{};
          for (final f in _field.allMatches(body.substring(objectStart, i + 1))) {
            fields[f.group(1)!] = _clean(f.group(2)!);
          }
          if (fields.isNotEmpty) out.add(fields);
          objectStart = -1;
        }
      } else if (ch == ']' && depth == 0) {
        break;
      }
    }
    return out;
  }

  static String _clean(String s) => s
      // Line breaks arrive as a backslash and "n" (sometimes doubled).
      .replaceAll(r'\\n', '\n')
      .replaceAll(r'\n', '\n')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(r"\'", "'")
      .replaceAll(r'\\', r'\')
      .trim();

  Uri _search(String query, String type, int count) => Uri.https(
    'search.kuwo.cn',
    '/r.s',
    {
      'all': query,
      'ft': type,
      'itemset': 'web_2013',
      'client': 'kt',
      'pn': '0',
      'rn': '$count',
      'rformat': 'json',
      'encoding': 'utf8',
    },
  );

  static int? _year(String? s) {
    final m = RegExp(r'^(\d{4})').firstMatch(s ?? '');
    final y = m == null ? null : int.tryParse(m.group(1)!);
    return y != null && y >= 1900 && y <= 2100 ? y : null;
  }

  Future<List<ScrapedTrack>> searchTracks(String artist, String title) async {
    final body = await _get(_search('$artist $title'.trim(), 'music', 20));
    if (body == null) return const [];
    final out = <ScrapedTrack>[];
    for (final s in parseObjects(body, 'abslist')) {
      final name = s['SONGNAME'] ?? s['NAME'] ?? '';
      final rid = (s['MUSICRID'] ?? '').replaceFirst('MUSIC_', '');
      if (name.isEmpty || rid.isEmpty) continue;
      out.add(
        ScrapedTrack(
          id: rid,
          title: name,
          artist: (s['ARTIST'] ?? '').replaceAll(';', ' / '),
          artistId: s['ARTISTID'],
          album: (s['ALBUM'] ?? '').isEmpty ? null : s['ALBUM'],
          albumId: (s['ALBUMID'] ?? '0') == '0' ? null : s['ALBUMID'],
          source: sourceId,
        ),
      );
    }
    return out;
  }

  Future<List<ScrapedAlbum>> searchAlbums(String artist, String album) async {
    final body = await _get(_search('$artist $album'.trim(), 'album', 20));
    if (body == null) return const [];
    final out = <ScrapedAlbum>[];
    for (final a in parseObjects(body, 'albumlist')) {
      final pic = a['hts_img'] ?? a['img'] ?? '';
      out.add(
        ScrapedAlbum(
          id: a['albumid'] ?? a['id'] ?? '',
          title: a['name'] ?? '',
          artist: a['artist'] ?? '',
          artistId: a['artistid'],
          year: _year(a['pub']),
          coverUrl: pic.isEmpty ? null : pic.replaceFirst('http://', 'https://'),
          trackCount: int.tryParse(a['musiccnt'] ?? ''),
          source: sourceId,
        ),
      );
    }
    return out.where((a) => a.id.isNotEmpty && a.title.isNotEmpty).toList();
  }

  /// Introduction (and, when the answer has one, the track list) of an album.
  Future<AlbumInfo> albumInfo(String albumId) async {
    final body = await _get(
      Uri.https('search.kuwo.cn', '/r.s', {
        'stype': 'albuminfo',
        'albumid': albumId,
        'rformat': 'json',
        'encoding': 'utf8',
      }),
    );
    if (body == null) return const AlbumInfo();
    // The album's own `info` comes first; songs carry their own fields later.
    final m = _field.allMatches(body).where((f) => f.group(1) == 'info').firstOrNull;
    final description = m == null ? '' : _clean(m.group(2)!);
    final tracks = <Map<String, Object?>>[];
    final songs = parseObjects(body, 'musiclist');
    for (var i = 0; i < songs.length; i++) {
      final s = songs[i];
      final name = (s['name'] ?? s['SONGNAME'] ?? s['NAME'] ?? '').trim();
      if (name.isEmpty) continue;
      tracks.add({
        'disc': 1,
        'number': int.tryParse(s['track'] ?? '') ?? i + 1,
        'title': name,
        'durationMs': (int.tryParse(s['duration'] ?? s['DURATION'] ?? '') ?? 0) * 1000,
      });
    }
    return AlbumInfo(description: description, tracks: tracks);
  }

  /// Time-stamped lyrics of the song with this Kuwo id.
  Future<ScrapedLyrics> lyrics(String songId) async {
    final body = await _get(
      Uri.http('m.kuwo.cn', '/newh5/singles/songinfoandlrc', {
        'musicId': songId,
      }),
    );
    if (body == null) return const ScrapedLyrics();
    try {
      final j = jsonDecode(body.trim());
      final list = (((j as Map)['data'] as Map?)?['lrclist'] as List?) ?? const [];
      final lines = <(double, String)>[];
      for (final l in list) {
        if (l is! Map) continue;
        final t = double.tryParse('${l['time'] ?? ''}');
        final text = '${l['lineLyric'] ?? ''}'.trim();
        if (t != null && text.isNotEmpty) lines.add((t, text));
      }
      return ScrapedLyrics(lrc: ScrapedLyrics.fromTimedLines(lines));
    } on FormatException {
      return const ScrapedLyrics();
    }
  }

  void dispose() => _client.close();
}
