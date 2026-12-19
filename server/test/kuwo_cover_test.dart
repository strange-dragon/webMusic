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
import 'package:ypm_server/services/scrape/kuwo_provider.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

const art = 'https://img4.kuwo.cn/star/albumcover/120/12/41/12345.jpg';
const otherArt = 'https://img4.kuwo.cn/star/albumcover/300/12/41/54321.jpg';
const missing =
    '\x7b'
    "'albumid':'77','hts_img':'','musiclist':["
    "{'name':'Track','img':'http://img1.sycdn.kuwo.cn/wmvpic/324/41/12345.jpg'}]}";

void main() {
  test(
    'Kuwo song search uses only supplied album art, without extra requests',
    () async {
      final calls = <Uri>[];
      final provider = KuwoProvider(
        client: MockClient((request) async {
          calls.add(request.url);
          return http.Response(
            "{'abslist':["
            "{'MUSICRID':'MUSIC_10','SONGNAME':'A','ALBUMID':'77',"
            "'web_albumpic_short':'120/12/41/12345.jpg'},"
            "{'MUSICRID':'MUSIC_11','SONGNAME':'B','ALBUMID':'0',"
            "'web_albumpic_short':'','web_artistpic_short':'120/1/2/123.jpg'},"
            "{'MUSICRID':'MUSIC_12','SONGNAME':'C','ALBUMID':'invalid',"
            "'web_albumpic_short':'https://img4.kuwo.cn.example/120/a/1.jpg'}"
            "]}",
            200,
          );
        }),
      );
      addTearDown(provider.dispose);
      final entries = await provider.searchTracks('Fixture', 'Fixture');
      expect(entries.map((e) => e.coverUrl), [art, null, null]);
      expect(entries.map((e) => e.albumId), ['77', null, null]);
      expect(calls.single.queryParameters['ft'], 'music');
    },
  );

  test(
    'Kuwo album search skips empty or invalid primary fields without lookups',
    () async {
      final calls = <Uri>[];
      final provider = KuwoProvider(
        client: MockClient((request) async {
          calls.add(request.url);
          return http.Response(
            "{'albumlist':["
            "{'albumid':'77','name':'A','hts_img':'$art',"
            "'pic':'300/12/41/54321.jpg'},"
            "{'albumid':'78','name':'B','hts_img':'','img':'',"
            "'pic':'300/12/41/54321.jpg'},"
            "{'albumid':'79','name':'C','hts_img':'https://invalid.example/cover.jpg',"
            "'img':'https://img4.kuwo.cn/wmvpic/324/41/12345.jpg'},"
            "{'albumid':'80','name':'D','hts_img':'','img':"
            "'http://img2.kuwo.cn/star/albumcover/120/12/41/12345.jpg'}"
            "]}",
            200,
          );
        }),
      );
      addTearDown(provider.dispose);
      final entries = await provider.searchAlbums('Fixture', 'Fixture');
      expect(entries.map((e) => e.coverUrl), [
        art,
        otherArt,
        null,
        'https://img2.kuwo.cn/star/albumcover/120/12/41/12345.jpg',
      ]);
      expect(calls.single.queryParameters['ft'], 'album');
    },
  );

  test('Kuwo cannot mistake artist, video, or invalid image strings for album covers', () {
    for (final candidate in [
      'https://img4.kuwo.cn/star/starheads/120/1/2/123.jpg',
      'https://img4.kuwo.cn/star/albumcover/120/1/%2e%2e/123.jpg',
      'https://img4.kuwo.cn:8081/star/albumcover/120/12/41/12345.jpg',
      'https://user@img4.kuwo.cn/star/albumcover/120/12/41/12345.jpg',
      'https://img4.kuwo.cn.example/star/albumcover/120/12/41/12345.jpg',
      'https://173.0.0.10/star/albumcover/120/12/41/12345.jpg',
      '$art?alternate=true',
    ]) {
      expect(KuwoProvider.albumCoverUrl(candidate), isNull, reason: candidate);
    }
  });

  group('applying a chosen Kuwo library entry', () {
    late Directory temp;
    late Db db;
    late LocalSource source;
    late LibraryService service;
    late String path;
    late String oldCover;
    late String cached;
    late List<Uri> requests;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('webmusic_kuwo_cover_');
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

    http.Client mock(String body, int status) => MockClient((request) async {
      requests.add(request.url);
      if (request.url.host == 'm.kuwo.cn') {
        return http.Response('{"data":{"lrclist":[]}}', 200);
      }
      if (request.url.host == 'search.kuwo.cn' &&
          request.url.queryParameters['stype'] == 'albuminfo') {
        return http.Response(body, status);
      }
      fail('unexpected provider request: ${request.url}');
    });

    Iterable<Uri> getAlbumRequests() =>
        requests.where((u) => u.queryParameters['stype'] == 'albuminfo');

    Future<bool> apply(
      String? id, {
      String? url,
      String? body,
      int status = 200,
    }) => http.runWithClient(
      () => service.applyScrapedTrack(
        path,
        ScrapedTrack(
          id: '10',
          title: 'Updated',
          artist: '',
          album: 'Fixture album',
          albumId: id,
          source: 'kuwo',
          coverUrl: url,
        ),
      ),
      () => mock(
        body ?? "{'albumid':'77','hts_img':'$art','musiclist':[]}",
        status,
      ),
    );

    test(
      'missing song image uses the exact album request once and reuses it',
      () async {
        expect(await apply('77'), isTrue);
        expect(getAlbumRequests().single.queryParameters['albumid'], '77');
        expect(source.entries.single.cover, cached);
        expect(service.meta.entries[path]?['cover'], cached);
        expect(source.entries.single.title, 'Updated');
      },
    );

    test(
      'missing art, unexpected album and upstream failure keep existing cover',
      () async {
        final cases = [
          (200, missing),
          (200, "{'albumid':'78','hts_img':'$art','musiclist':[]}"),
          (503, ''),
        ];
        for (final (status, body) in cases) {
          requests.clear();
          expect(await apply('77', body: body, status: status), isTrue);
          expect(getAlbumRequests().single.queryParameters['albumid'], '77');
          expect(source.entries.single.cover, oldCover);
        }
      },
    );

    test(
      'invalid IDs and invalid artwork do not start an album cover request',
      () async {
        for (final bad in ['0', '00', '77&xx=1', 'abc', null]) {
          requests.clear();
          expect(
            await apply(bad, url: 'https://invalid.example/unsafe.jpg'),
            isTrue,
          );
          expect(getAlbumRequests(), isEmpty);
          expect(source.entries.single.cover, oldCover);
        }
      },
    );

    test('applying an album keeps its picked official art and avoids search guesses', () async {
      final albumId = LocalSource.albumId(source.entries.single);
      expect(
        await http.runWithClient(
          () => service.applyScrapedAlbum(
            albumId,
            ScrapedAlbum(
              id: '77',
              title: 'Updated Album',
              artist: '',
              source: 'kuwo',
              coverUrl: art,
            ),
          ),
          () => mock(missing, 200),
        ),
        1,
      );
      expect(getAlbumRequests().single.queryParameters['albumid'], '77');
      expect(requests.length, 1);
      expect(source.entries.single.cover, cached);
    });
  });
}
