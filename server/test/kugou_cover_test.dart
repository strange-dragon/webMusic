import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/library_service.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/services/musicbrainz_service.dart';
import 'package:ypm_server/services/scrape/kugou_provider.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

const art = 'https://imge.kugou.com/stdmusic/400/20241205/123456.jpg';
const upstream = 'http://imge.kugou.com/stdmusic/{size}/20241205/123456.jpg';

void main() {
  test('search does not fetch an album or guess a cover', () async {
    final calls = <Uri>[];
    final service = KugouProvider(
      client: MockClient((r) async {
        calls.add(r.url);
        return http.Response(
          jsonEncode({
            'data': {
              'info': [
                {'hash': 'fixture', 'songname': 'Fixture', 'album_id': '77'},
                {'hash': 'single', 'songname': 'Single', 'album_id': '0'},
              ],
            },
          }),
          200,
        );
      }),
    );
    addTearDown(service.dispose);
    final rows = await service.searchTracks('', 'Fixture');
    expect(rows.map((row) => row.coverUrl), [null, null]);
    expect(rows.map((row) => row.albumId), ['77', null]);
    expect(calls.single.path, '/api/v3/search/song');
  });
  group('applying a chosen Kugou library entry', () {
    late Directory temp;
    late Db db;
    late LocalSource source;
    late LibraryService service;
    late String path;
    late String oldCover;
    late String cached;
    late List<Uri> requests;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('webmusic_kugou_cover_');
      final config = ServerConfig(
        host: '127.0.0.1',
        port: 0,
        dataDir: temp.path,
        musicDir: temp.path,
        musicDirs: [temp.path],
        webDir: temp.path,
        publicUrl: '',
        repoUrl: '',
      );
      await config.prepare();
      path = '${temp.path}/fixture.flac';
      await File(path).writeAsBytes([0]);
      oldCover = '${temp.path}/existing.png';
      await File(oldCover).writeAsBytes([0]);
      cached =
          '${config.coverCacheDir}/scraped-${sha1.convert(utf8.encode(art))}.jpg';
      await File(cached).writeAsBytes([0xff, 0xd8, 0xff, 0xe0]);
      source = LocalSource(
        folders: config.musicDirs,
        cacheDir: config.coverCacheDir,
      );
      await source.hydrate([
        LocalEntry(
          path: path,
          title: 'Original',
          artists: ['Fixture'],
          album: 'Fixture album',
          albumArtist: 'Fixture',
          tagAlbumArtist: 'Fixture',
          year: 0,
          disc: 0,
          number: 1,
          durationMs: 1000,
          cover: oldCover,
          modified: DateTime.fromMillisecondsSinceEpoch(0),
          size: 1,
        ),
      ]);
      db = Db.open(config);
      service = LibraryService(config: config, source: source, db: db);
      requests = [];
    });

    tearDown(() async {
      await service.stopScan();
      db.close();
      await temp.delete(recursive: true);
    });

    Future<void> apply({
      String? replyId = '77',
      String? img = upstream,
      String? requestId = '77',
    }) async {
      await http.runWithClient(
        () => service.applyScrapedTrack(
          path,
          ScrapedTrack(
            id: 'fixture',
            title: 'Updated',
            artist: '',
            album: 'Fixture album',
            albumId: requestId,
            source: 'kugou',
          ),
        ),
        () => MockClient((r) async {
          requests.add(r.url);
          expect(r.url.host, 'mobilecdn.kugou.com');
          expect(r.url.queryParameters['albumid'], '77');
          if (r.url.path == '/api/v3/album/info') {
            return http.Response(
              jsonEncode({
                'data': {'albumid': replyId, 'imgurl': img},
              }),
              200,
            );
          }
          if (r.url.path == '/api/v3/album/song') {
            return http.Response('{"data":{"info":[]}}', 200);
          }
          fail('Unexpected request: ${r.url}');
        }),
      );
    }

    test(
      'the exact album supplies art, reusing its metadata requests',
      () async {
        await apply();
        expect(requests.map((r) => r.path), [
          '/api/v3/album/info',
          '/api/v3/album/song',
        ]);
        expect(source.entries.single.cover, cached);
        expect(service.meta.entries[path]?['cover'], cached);
      },
    );

    test(
      'missing or mismatched album, invalid images or IDs keep existing art',
      () async {
        for (final args in [
          ('78', upstream, '77'),
          ('77', null, '77'),
          (
            '77',
            'https://imge.kugou.com.example/stdmusic/400/20241205/123456.jpg',
            '77',
          ),
          (
            '77',
            'https://imge.kugou.com:444/stdmusic/400/20241205/123456.jpg',
            '77',
          ),
          ('77', 'https://imge.kugou.com/artist/portrait.jpg', '77'),
          ('77', upstream, '0'),
          ('77', upstream, 'abc'),
        ]) {
          requests.clear();
          await apply(replyId: args.$1, img: args.$2, requestId: args.$3);
          expect(source.entries.single.cover, oldCover);
          expect(requests.length, args.$3 == '77' ? 2 : 0);
        }
      },
    );
  });
}
