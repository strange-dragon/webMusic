import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/services/scrape/kugou_provider.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/library_routes.dart';
import 'package:ypm_server/src/media.dart';

const _kugouArt =
    'http://imge.kugou.com/stdmusic/{size}/20250125/20250125000000000001.jpg';
const _expectedKugou =
    'https://imge.kugou.com/stdmusic/400/20250125/20250125000000000001.jpg';
const _kuwoArt = 'https://img4.kuwo.cn/star/albumcover/120/s3s1/9/fixture.png';
const _mbid = 'f40829c2-0132-4d53-9bc2-1d6ac69fa3ea';

http.Response _reply(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> _song(
  String hash,
  String albumId, {
  String title = 'Fixture Song',
}) => {
  'hash': hash,
  'songname': title,
  'singername': 'Fixture Artist',
  'album_id': albumId,
  'album_name': 'Fixture Album',
};

http.Response _album(String id, Object? image) => _reply({
  'data': {'albumid': id, 'imgurl': image},
});

void main() {
  test('artists, third-party images and generated placeholder artwork are not accepted', () {
    for (final url in [
      'https://imge.kugou.com/artist/400/20250125/image.jpg',
      'https://cover.example/stdmusic/400/20250125/image.jpg',
      'https://imge.kugou.com/stdmusic/400/20250125/DEFAULT_album.jpg',
      'https://imge.kugou.com/stdmusic/400/20250125/no-cover.png',
      'https://imge.kugou.com/stdmusic/400/20250125/placeholder.webp',
    ]) {
      expect(KugouProvider.albumCoverUrl(url), isNull, reason: url);
    }
    expect(KugouProvider.albumCoverUrl(_kugouArt), _expectedKugou);
  });

  group('authenticated scrape preview endpoint', () {
    late Directory temp;
    late Db db;
    late LibraryRoutes library;
    late HttpServer server;
    late http.Client browser;
    late Uri route;
    late String cookie;
    late List<Uri> upstream;
    late List<Map<String, Object?>> tracks;
    late Future<http.Response> Function(String) albumResponse;

    setUp(() async {
      upstream = [];
      tracks = [];
      albumResponse = (album) async => _album(album, _kugouArt);
      temp = await Directory.systemTemp.createTemp('webmusic_preview_test_');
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
      db = Db.open(config);
      final auth = Auth(db);
      final user = auth.createUser('preview-fixture', 'only-used-in-this-test');
      cookie = auth.cookieFor(auth.createSession(user.id));
      final source = LocalSource(
        folders: config.musicDirs,
        cacheDir: config.coverCacheDir,
      );
      library = LibraryRoutes(config: config, source: source, db: db);
      final router = Router();
      final api = ApiRouter(auth, db);
      final media = MediaRoutes(
        config: config,
        resolve: (_, _, _, _) async => null,
      );
      library.install(router, api, media);
      media.install(router, api);
      server = await shelf_io.serve(
        (req) => http.runWithClient(
          () => router.call(req),
          () => MockClient((request) async {
            final uri = request.url;
            upstream.add(uri);
            if (uri.host == 'mobilecdn.kugou.com') {
              if (uri.path == '/api/v3/search/song') {
                return _reply({
                  'data': {'info': tracks},
                });
              }
              if (uri.path == '/api/v3/album/info') {
                return albumResponse(uri.queryParameters['albumid']!);
              }
              fail('Unexpected Kugou endpoint: ${uri.path}');
            }
            if (uri.host == 'search.kuwo.cn') {
              expect(uri.queryParameters['ft'], 'music');
              return http.Response(
                "{'abslist':[{'SONGNAME':'Fixture Song',"
                "'ARTIST':'Fixture Artist','MUSICRID':'MUSIC_501','ALBUMID':'701',"
                "'web_albumpic_short':'120/s3s1/9/fixture.png'}]}",
                200,
              );
            }
            if (uri.host == 'musicbrainz.org') {
              return _reply({
                'recordings': [
                  {
                    'id': 'fixture-mb',
                    'title': 'Fixture Song',
                    'artist-credit': [
                      {
                        'artist': {'name': 'Fixture Artist'},
                      },
                    ],
                    'releases': [
                      {
                        'release-group': {
                          'id': _mbid,
                          'title': 'Fixture Album',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response(
              '',
              404,
            ); // No external calls from this fixture.
          }),
        ),
        InternetAddress.loopbackIPv4,
        0,
      );
      route = Uri.http(
        '127.0.0.1:${server.port}',
        '/api/library/scrape/search-track',
        {'artist': 'Fixture Artist', 'title': 'Fixture Song'},
      );
      browser = http.Client();
    });

    tearDown(() async {
      browser.close();
      await server.close(force: true);
      await library.service.stopScan();
      db.close();
      await temp.delete(recursive: true);
    });

    List<String?> albumCalls() => upstream
        .where(
          (u) =>
              u.host == 'mobilecdn.kugou.com' && u.path == '/api/v3/album/info',
        )
        .map((u) => u.queryParameters['albumid'])
        .toList();

    Future<List<Map<String, dynamic>>> results() async {
      final response = await browser.post(route, headers: {'cookie': cookie});
      expect(response.statusCode, 200, reason: response.body);
      return (jsonDecode(response.body)['results'] as List)
          .cast<Map<String, dynamic>>();
    }

    test(
      'requires a session before search or preview reaches any provider',
      () async {
        final response = await browser.post(route);
        expect(response.statusCode, 401);
        expect(upstream, isEmpty);
      },
    );

    test(
      'ranked exact album lookups are deduplicated and capped at two',
      () async {
        tracks = [
          _song('lower', '999', title: 'Other song'),
          _song('first', '701'),
          _song('same-album', '701'),
          _song('second', '702'),
          _song('third', '703'),
          _song('no-album', '0'),
          _song('bad-album', 'unknown'),
        ];
        albumResponse = (id) async => id == '702'
            ? _album(
                '703',
                _kugouArt,
              ) // Wrong response ID cannot supply artwork.
            : _album(id, _kugouArt);

        final indexed = {for (final row in await results()) row['id']: row};
        expect(albumCalls(), ['701', '702']);
        expect(indexed['first']?['coverUrl'], _expectedKugou);
        expect(indexed['same-album']?['coverUrl'], _expectedKugou);
        expect(indexed['second']?['coverUrl'], isNull);
        expect(indexed['third']?['coverUrl'], isNull);
        expect(indexed['lower']?['coverUrl'], isNull);
        expect(indexed['no-album']?['coverUrl'], isNull);
        expect(indexed['bad-album']?['coverUrl'], isNull);
        expect(indexed['501']?['coverUrl'], _kuwoArt);
        expect(
          indexed['fixture-mb']?['coverUrl'],
          'https://coverartarchive.org/release-group/$_mbid/front',
        );
        expect(
          upstream
              .where((u) => u.host == 'mobilecdn.kugou.com')
              .map((u) => u.path),
          ['/api/v3/search/song', '/api/v3/album/info', '/api/v3/album/info'],
        );
      },
    );

    test(
      'a slow album does not lose a healthy cover or other sources',
      () async {
        tracks = [_song('slow', '701'), _song('fast', '702')];
        final pending = Completer<http.Response>();
        addTearDown(() => pending.complete(http.Response('', 503)));
        albumResponse = (id) =>
            id == '701' ? pending.future : Future.value(_album(id, _kugouArt));
        final timer = Stopwatch()..start();
        final indexed = {for (final row in await results()) row['id']: row};
        expect(timer.elapsed, lessThan(const Duration(seconds: 4)));
        expect(albumCalls(), ['701', '702']);
        expect(indexed['slow']?['coverUrl'], isNull);
        expect(indexed['fast']?['coverUrl'], _expectedKugou);
        expect(indexed['501']?['coverUrl'], _kuwoArt);
        expect(indexed.containsKey('fixture-mb'), isTrue);
      },
    );

    test(
      'a provider outage or generated placeholder keeps both candidates',
      () async {
        tracks = [_song('unavailable', '701'), _song('placeholder', '702')];
        albumResponse = (id) async => id == '701'
            ? http.Response('temporary upstream outage', 503)
            : _album(
                id,
                'https://imge.kugou.com/stdmusic/400/20250125/default.jpg',
              );
        final indexed = {for (final row in await results()) row['id']: row};
        expect(albumCalls(), ['701', '702']);
        expect(indexed['unavailable']?['coverUrl'], isNull);
        expect(indexed['placeholder']?['coverUrl'], isNull);
        expect(indexed['fixture-mb']?['coverUrl'], isNotNull);
      },
    );

    test('zero or invalid album IDs cause no preview fetches', () async {
      tracks = [_song('single', '0'), _song('unknown', 'invalid')];
      final indexed = {for (final row in await results()) row['id']: row};
      expect(albumCalls(), isEmpty);
      expect(indexed['single']?['coverUrl'], isNull);
      expect(indexed['unknown']?['coverUrl'], isNull);
    });
  });
}
