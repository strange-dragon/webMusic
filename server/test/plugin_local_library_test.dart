import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/library/library_service.dart';
import 'package:ypm_server/services/plugin_local_library.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/media.dart';
import 'package:ypm_server/src/library_routes.dart';
import 'package:ypm_server/src/plugin_routes.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

List<int> _number(int value, [Endian endian = Endian.big]) =>
    (ByteData(4)..setUint32(0, value, endian)).buffer.asUint8List();

List<int> _embeddedTaggedFlac() {
  final info = ByteData(34)
    ..setUint16(0, 4096)
    ..setUint16(2, 4096)
    ..setUint64(10, (44100 << 44) | (1 << 41) | (15 << 36) | (269 * 44100));
  final tags = [
    for (final text in [
      'TITLE=晴天',
      'ARTIST=周杰伦',
      'ALBUM=叶惠美',
      'ALBUMARTIST=周杰伦',
      'DATE=2003',
    ])
      utf8.encode(text),
  ];
  final comment = [
    ..._number(0, Endian.little),
    ..._number(tags.length, Endian.little),
    for (final tag in tags) ...[..._number(tag.length, Endian.little), ...tag],
  ];
  final picture = [
    ..._number(3),
    ..._number(9),
    ...ascii.encode('image/png'),
    ..._number(0),
    ..._number(1),
    ..._number(1),
    ..._number(8),
    ..._number(0),
    ..._number(_png.length),
    ..._png,
  ];
  List<int> block(int type, List<int> content) => [
    type,
    ..._number(content.length).skip(1),
    ...content,
  ];
  return [
    ...ascii.encode('fLaC'),
    ...block(0, info.buffer.asUint8List()),
    ...block(4, comment),
    ...block(0x80 | 6, picture),
  ];
}

void main() {
  test(
    'large detail pages preserve legacy limits, totals, order and roots',
    () async {
      final tmp = await Directory.systemTemp.createTemp('webmusic_detail_');
      addTearDown(() => tmp.delete(recursive: true));
      final root = p.join(tmp.path, 'music');
      final config = ServerConfig(
        host: '127.0.0.1',
        port: 0,
        dataDir: tmp.path,
        musicDir: root,
        musicDirs: [root],
        webDir: tmp.path,
        publicUrl: '',
        repoUrl: '',
      );
      final source = LocalSource(folders: [root], cacheDir: tmp.path);
      LocalEntry entry(String folder, int i, String album) => LocalEntry(
        path: p.join(folder, '$i.flac'),
        title: 'Track $i',
        artists: ['Singer'],
        album: album,
        albumArtist: 'Singer',
        year: 2000,
        disc: 1,
        number: i,
        durationMs: 1000,
        cover: p.join(root, 'cover.png'),
        modified: DateTime.utc(2026),
      );
      await source.hydrate([
        for (var i = 0; i < 501; i++) entry(root, i, 'Longest'),
        for (var i = 501; i < 702; i++) entry(root, i, 'Album $i'),
        entry(tmp.path, 3000, 'Outside'),
      ]);
      final library = PluginLocalLibrary(source, config, List.filled(32, 1));
      const plugin = 'test';
      final albumMatch = library.page({
        'kind': 'albums',
        'query': 'longest',
      }, plugin);
      expect(albumMatch['total'], 1);
      final albumId =
          ((albumMatch['albums'] as List).single as Map)['id'] as String;
      final first = library.album(albumId, plugin);
      expect(first['tracks'], hasLength(500));
      expect(first['trackTotal'], 501);
      expect(first['trackMore'], true);
      final tail = library.album(albumId, plugin, {
        'trackOffset': 500,
        'trackLimit': 10,
        'detailRevision': first['detailRevision'],
      });
      expect((tail['tracks'] as List).single['name'], 'Track 500');
      expect(tail['trackMore'], false);
      expect(tail['detailRevision'], first['detailRevision']);
      expect(
        library.album(albumId, plugin, {'trackOffset': 500})['tracks'],
        hasLength(1),
        reason: 'the published offset-only API remains supported',
      );
      expect(
        () => library.album(albumId, plugin, {
          'trackOffset': 500,
          'detailRevision': first['detailRevision'],
        }, 'other account or grant'),
        throwsStateError,
      );
      expect(
        () => library.album(albumId, plugin, {'trackLimit': 501}),
        throwsStateError,
      );
      expect(
        () => library.album(albumId, plugin, {'trackOffset': -1}),
        throwsStateError,
      );
      final artistMatch = library.page({'kind': 'artists'}, plugin);
      final artistId =
          ((artistMatch['artists'] as List).single as Map)['id'] as String;
      final artist = library.artist(artistId, plugin);
      expect(artist['tracks'], hasLength(500));
      expect(artist['trackTotal'], 702);
      expect(artist['albums'], hasLength(200));
      expect(artist['albumTotal'], 202);
      expect(artist['albumMore'], true);
      final last = library.artist(artistId, plugin, {
        'trackOffset': 702,
        'albumOffset': 200,
        'detailRevision': artist['detailRevision'],
      });
      expect(last['albums'], hasLength(2));
      expect(last['albumMore'], false);
      expect(last['tracks'], isEmpty);
      final browse = library.page({
        'kind': 'tracks',
        'offset': 700,
        'limit': 2,
      }, plugin);
      expect(browse['total'], 702);
      expect(browse['tracks'], hasLength(2));
      expect(browse['more'], false);
      expect(
        library.page({'kind': 'albums', 'query': 'Outside'}, plugin)['total'],
        0,
      );
      expect(DetailWindow.read(first, 'track'), isNull);
      final window = DetailWindow.read({
        ...first,
        'detailPaging': true,
      }, 'track')!;
      final next = DetailWindow.read({...tail, 'detailPaging': true}, 'track');
      expect(window.accepts(next, 500, 1, 10), true);
      expect(window.accepts(next, 499, 1, 10), false);
      expect(window.accepts(null, 500, 1, 10), false);
      expect(
        DetailWindow.read({'trackMore': true, 'trackTotal': 501}, 'track'),
        isNull,
      );
      await source.hydrate([entry(root, 0, 'Longest')]);
      expect(
        () => library.album(albumId, plugin, {
          'trackOffset': 500,
          'detailRevision': first['detailRevision'],
        }),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('local-detail-stale'),
          ),
        ),
      );
      expect(
        library.album(albumId, plugin)['detailRevision'],
        isNot(first['detailRevision']),
      );
    },
  );

  test('QuickJS local library: explicit admin grant, sanitized metadata and authenticated byte-range playback', () async {
    final tmp = await Directory.systemTemp.createTemp('webmusic_nas_bridge_');
    addTearDown(() async => tmp.delete(recursive: true));
    final root = p.join(tmp.path, 'separate-nas-root');
    final file = File(p.join(root, 'private-file-name.flac'));
    await file.parent.create();
    final audio = _embeddedTaggedFlac();
    await file.writeAsBytes(audio);

    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: p.join(tmp.path, 'data'),
      musicDir: root,
      musicDirs: [root],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    final source = LocalSource(folders: [root], cacheDir: config.coverCacheDir);
    await source.scan();
    final scanned = source.entries.single;
    expect(scanned.title, '晴天');
    expect(
      scanned.cover,
      isNotEmpty,
      reason: 'the native NAS scanner extracted the embedded image',
    );
    expect(await File(scanned.cover).readAsBytes(), _png);

    const ops = '''
      export async function library(args) {
        return (await host.localLibrary.available()) ? host.localLibrary.page(args) : {tracks: []};
      }
      export async function search(args) { return host.localLibrary.page(args); }
      export async function album({id, ...options}) { return host.localLibrary.album(id, options); }
      export async function artist({id}) { return host.localLibrary.artist(id); }
      export async function stream({id}) {
        if (id === 'own') {
          return {
            url: host.files.write(
              'stream.mp3',
              new Uint8Array([0, 1, 2]),
            ),
          };
        }
        return host.localLibrary.stream(id);
      }
    ''';
    const id = 'fixture-nas';
    final actual = Platform.environment['YPM_TEST_CLOUD_BRIDGE'];
    final pluginId = actual == null ? id : 'purewhite.unlock';
    if (actual == null) {
      final folder = Directory(p.join(config.pluginDir, id))..createSync();
      File(p.join(folder.path, 'plugin.json')).writeAsStringSync(
        jsonEncode({
          'id': id,
          'name': 'Synthetic NAS plugin',
          'permissions': {'localLibrary': true},
        }),
      );
      File(p.join(folder.path, 'index.js')).writeAsStringSync(ops);
    } else {
      // Optional local integration with the exact 云音桥 checkout; default tests are offline and self-contained.
      final dst = p.join(config.pluginDir, pluginId);
      for (final entity in Directory(
        actual,
      ).listSync(recursive: true, followLinks: false)) {
        final path = p.relative(entity.path, from: actual);
        if (entity is! File ||
            path.startsWith('.') ||
            (!path.endsWith('.js') && path != 'plugin.json'))
          continue;
        final target = File(p.join(dst, path));
        target.parent.createSync(recursive: true);
        entity.copySync(target.path);
      }
    }
    final other = Directory(p.join(config.pluginDir, 'fixture-ungranted'))
      ..createSync();
    File(p.join(other.path, 'plugin.json')).writeAsStringSync(
      jsonEncode({
        'id': 'fixture-ungranted',
        'name': 'No grant',
        'permissions': {'localLibrary': true},
      }),
    );
    File(p.join(other.path, 'index.js')).writeAsStringSync(ops);

    final db = Db.open(config);
    addTearDown(db.close);
    final auth = Auth(db);
    final admin = auth.createUser(
      'bridge-admin',
      'admin-password-123',
      admin: true,
    );
    final user = auth.createUser('bridge-user', 'user-password-123');
    final adminCookie = auth.cookieFor(auth.createSession(admin.id));
    final userCookie = auth.cookieFor(auth.createSession(user.id));
    final api = ApiRouter(auth, db);
    final router = Router();
    api.install(router);
    final plugins = PluginRoutes(config: config, db: db, localSource: source);
    addTearDown(plugins.stop);
    final media = MediaRoutes(config: config, resolve: plugins.resolve);
    final library = LibraryService(config: config, source: source, db: db);
    plugins.install(router, api, media: media, localCover: library.cover);
    LibraryRoutes(
      config: config,
      source: source,
      db: db,
    ).install(router, api, media, nasScrape: plugins.resolveNasScrapeTarget);
    media.install(router, api);
    final server = await shelf_io.serve(
      router,
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(() => server.close(force: true));
    final base = Uri.parse('http://127.0.0.1:${server.port}');
    final client = http.Client();
    addTearDown(client.close);

    Future<http.Response> post(
      String url,
      String cookie, [
      Map<String, Object?>? body,
    ]) => client.post(
      base.resolve(url),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode(body ?? {}),
    );
    Future<http.Response> ask(
      String cookie,
      String op,
      Map<String, Object?> params, {
      String? plugin,
    }) => post('/api/plugins/${plugin ?? pluginId}/invoke', cookie, {
      'op': op,
      'params': params,
    });
    Map<String, dynamic> datum(http.Response response) {
      expect(response.statusCode, 200, reason: response.body);
      final data = (jsonDecode(response.body) as Map)['data'];
      expect(data, isA<Map<String, dynamic>>(), reason: response.body);
      return data as Map<String, dynamic>;
    }

    expect((await post('/api/plugins/list', adminCookie)).statusCode, 200);
    expect((await post('/api/plugins/list', userCookie)).statusCode, 200);
    expect(
      datum(await ask(userCookie, 'library', {'kind': 'tracks'}))['tracks'],
      isEmpty,
    );
    // host.files is the plugin's own per-user capability and must work before
    // the administrator grants access to the shared NAS music roots.
    final ownBeforeGrant = datum(
      await ask(userCookie, 'stream', {'id': 'own'}),
    );
    expect(ownBeforeGrant['url'], startsWith('/api/stream/$pluginId/'));
    final grant = '/api/plugins/$pluginId/local-library-permission';
    expect((await post(grant, userCookie, {'enabled': true})).statusCode, 403);
    expect((await post(grant, adminCookie, {'enabled': true})).statusCode, 200);
    expect(
      (await post(grant, adminCookie, {'enabled': 'false'})).statusCode,
      400,
    );

    final listed = await ask(userCookie, 'library', {'kind': 'tracks'});
    expect(listed.body, isNot(contains(file.path)));
    expect(listed.body, isNot(contains(scanned.cover)));
    expect(listed.body, isNot(contains('file:')));
    final row = (datum(listed)['tracks'] as List).single as Map;
    expect(row['id'], matches(r'^local:nas:[0-9a-f]{64}$'));
    expect(row['name'], '晴天');
    expect(row['duration'], 269000);
    final album =
        (datum(await ask(userCookie, 'library', {'kind': 'albums'}))['albums']
                    as List)
                .single
            as Map;
    expect(album['name'], '叶惠美');
    expect(album['id'], row['album']['id']);
    final coverUrl = album['imageUrl'] as String;
    expect(row['album']['imageUrl'], coverUrl);
    expect(coverUrl, startsWith('/api/plugins/$pluginId/local-cover/'));
    expect(Uri.parse(coverUrl).hasAuthority, isFalse);
    expect(coverUrl, isNot(contains(root)));
    expect((await client.get(base.resolve(coverUrl))).statusCode, 401);
    expect(
      (await client.get(
        base.resolve(
          coverUrl.replaceFirst('/$pluginId/', '/fixture-ungranted/'),
        ),
        headers: {'cookie': userCookie},
      )).statusCode,
      404,
    );
    final coverResponse = await client.get(
      base.resolve(coverUrl),
      headers: {'cookie': userCookie},
    );
    expect(coverResponse.statusCode, 200, reason: coverResponse.body);
    expect(coverResponse.headers['content-type'], 'image/png');
    expect(coverResponse.headers['cache-control'], 'private, no-store');
    expect(coverResponse.bodyBytes, _png);
    final cacheFile = File(scanned.cover);
    await cacheFile.writeAsString('<svg xmlns="http://www.w3.org/2000/svg"/>');
    expect(
      (await client.get(
        base.resolve(coverUrl),
        headers: {'cookie': userCookie},
      )).statusCode,
      404,
    );
    await cacheFile.writeAsBytes(_png);

    expect(
      datum(
        await ask(userCookie, 'album', {'id': album['id']}),
      )['tracks'].single['id'],
      row['id'],
    );
    final artist =
        (datum(await ask(userCookie, 'library', {'kind': 'artists'}))['artists']
                    as List)
                .single
            as Map;
    expect(
      datum(
        await ask(userCookie, 'artist', {'id': artist['id']}),
      )['tracks'].single['id'],
      row['id'],
    );
    if (actual != null &&
        Platform.environment['YPM_TEST_DETAIL_CONTINUATION'] == '1') {
      final firstPage = datum(
        await ask(userCookie, 'album', {'id': album['id']}),
      );
      expect(DetailWindow.read(firstPage, 'track'), isNotNull);
      final next = datum(
        await ask(userCookie, 'album', {
          'id': album['id'],
          'trackOffset': 1,
          'trackLimit': 1,
          'detailRevision': firstPage['detailRevision'],
        }),
      );
      expect(next['tracks'], isEmpty);
      expect(next['trackMore'], false);
      expect(next['detailRevision'], firstPage['detailRevision']);
      expect(next['detailPaging'], true);
    }
    // The repo-independent fixture verifies paging and search without any provider.
    if (actual == null) {
      final firstPage = datum(
        await ask(userCookie, 'album', {'id': album['id']}),
      );
      final end = datum(
        await ask(userCookie, 'album', {
          'id': album['id'],
          'trackOffset': 1,
          'trackLimit': 1,
          'detailRevision': firstPage['detailRevision'],
        }),
      );
      expect(end['trackTotal'], 1);
      expect(end['trackMore'], false);
      expect(end['tracks'], isEmpty);
      expect(
        datum(
          await ask(userCookie, 'search', {'query': '叶惠美', 'kind': 'tracks'}),
        )['tracks'].single['id'],
        row['id'],
      );
      expect(
        datum(
          await ask(userCookie, 'library', {'kind': 'tracks', 'offset': 1}),
        )['tracks'],
        isEmpty,
      );
    }
    expect(
      datum(
        await ask(userCookie, 'library', {
          'kind': 'tracks',
        }, plugin: 'fixture-ungranted'),
      )['tracks'],
      isEmpty,
    );

    final resolved = datum(
      await ask(userCookie, 'stream', {'id': row['id'], 'quality': 'high'}),
    );
    expect(resolved['quality'], 'lossless');
    final url = resolved['url'] as String;
    expect(url, startsWith('/api/stream/$pluginId/'));
    expect(url, isNot(contains(root)));
    expect((await client.get(base.resolve(url))).statusCode, 401);
    final range = await client.get(
      base.resolve(url),
      headers: {'cookie': userCookie, 'range': 'bytes=1-4'},
    );
    expect(range.statusCode, 206, reason: range.body);
    expect(range.headers['content-type'], 'audio/flac');
    expect(range.bodyBytes, audio.sublist(1, 5));
    final compressed = File(p.join(root, 'compressed-fixture.mp3'));
    await compressed.writeAsBytes([0x49, 0x44, 0x33, 0x00]);
    await source.hydrate([
      ...source.entries,
      LocalEntry.fromJson({
        ...source.entries.single.toJson(),
        'path': compressed.path,
        'title': 'Compressed fixture',
        'album': '',
        'albumArtist': '',
        'tagAlbumArtist': '',
        'cover': '',
        'size': await compressed.length(),
      }),
    ]);
    final tracks =
        datum(await ask(userCookie, 'library', {'kind': 'tracks'}))['tracks']
            as List;
    final missingCover = tracks.singleWhere(
      (entry) => entry['name'] == 'Compressed fixture',
    );
    expect(missingCover['album']['imageUrl'], isNull);
    final mp3Id = missingCover['id'];
    final mp3Stream = datum(
      await ask(userCookie, 'stream', {'id': mp3Id, 'quality': 'high'}),
    );
    expect(mp3Stream['type'], 'mp3');
    expect(mp3Stream['quality'], 'original');
    Future<http.Response> scrapeTarget(
      String? cookie,
      String sourceId,
      String kind,
      Object? id,
    ) => client.get(
      base
          .resolve('/api/library/scrape/nas-target')
          .replace(
            queryParameters: {'source': sourceId, 'kind': kind, 'id': '$id'},
          ),
      headers: {if (cookie != null) 'cookie': cookie},
    );
    final trackTarget = await scrapeTarget(
      userCookie,
      pluginId,
      'track',
      row['id'],
    );
    expect(trackTarget.statusCode, 200, reason: trackTarget.body);
    expect(trackTarget.headers['cache-control'], 'private, no-store');
    final target = jsonDecode(trackTarget.body) as Map;
    expect(target.keys, unorderedEquals(['title', 'artist', 'revision']));
    expect(target['title'], '晴天');
    expect(trackTarget.body, isNot(contains(root)));
    final albumTarget = await scrapeTarget(
      userCookie,
      pluginId,
      'album',
      album['id'],
    );
    expect(albumTarget.statusCode, 200, reason: albumTarget.body);
    expect((jsonDecode(albumTarget.body) as Map)['title'], '叶惠美');
    expect(
      (await scrapeTarget(null, pluginId, 'track', row['id'])).statusCode,
      401,
    );
    expect(
      (await scrapeTarget(userCookie, pluginId, 'track', file.path)).statusCode,
      404,
    );
    expect(
      (await scrapeTarget(
        userCookie,
        pluginId,
        'track',
        'net-song-123',
      )).statusCode,
      404,
    );
    expect(
      (await scrapeTarget(
        userCookie,
        'fixture-ungranted',
        'track',
        row['id'],
      )).statusCode,
      404,
    );
    expect(
      (await scrapeTarget(
        userCookie,
        pluginId,
        'album',
        missingCover['album']['id'],
      )).statusCode,
      404,
    );

    const apply = '/api/library/scrape/apply-track';
    final payload = {
      'nasTarget': {
        'source': pluginId,
        'id': row['id'],
        'revision': target['revision'],
      },
      'metadata': {'title': 'Must not be applied', 'artist': 'Fixture'},
    };
    expect((await post(apply, adminCookie, payload)).statusCode, 404);
    expect(
      (await post(apply, userCookie, {
        ...payload,
        'nasTarget': {...(payload['nasTarget'] as Map), 'id': file.path},
      })).statusCode,
      404,
    );
    expect(source.entries.first.title, '晴天');
    // Explicit application exercises the same service used by the native
    // library. The synthetic provider and blank artist require no network.
    final applied = await post(apply, userCookie, {
      ...payload,
      'metadata': {
        'id': 'fixture-track',
        'source': 'fixture-provider',
        'title': 'Locally enriched',
        'artist': '',
      },
    });
    expect(applied.statusCode, 200, reason: applied.body);
    expect(jsonDecode(applied.body), {'ok': true});
    expect(source.entries.first.title, 'Locally enriched');
    // Applying the same preflight token after rebuilding the index is stale.
    expect((await post(apply, userCookie, payload)).statusCode, 404);
    final refreshedAlbum = await scrapeTarget(
      userCookie,
      pluginId,
      'album',
      album['id'],
    );
    expect(refreshedAlbum.statusCode, 200, reason: refreshedAlbum.body);
    final albumApplied = await post(
      '/api/library/scrape/apply-album',
      userCookie,
      {
        'nasTarget': {
          'source': pluginId,
          'id': album['id'],
          'revision': (jsonDecode(refreshedAlbum.body) as Map)['revision'],
        },
        'metadata': {'title': 'Enriched album', 'artist': ''},
      },
    );
    expect(albumApplied.statusCode, 200, reason: albumApplied.body);
    expect(jsonDecode(albumApplied.body), {'ok': true, 'updated': 1});
    expect(source.entries.first.album, 'Enriched album');
    expect(source.entries.last.album, isEmpty);

    expect(
      (await post(grant, adminCookie, {'enabled': false})).statusCode,
      200,
    );
    expect(
      (await client.get(
        base.resolve(url),
        headers: {'cookie': userCookie},
      )).statusCode,
      isNot(200),
    );
    expect(
      (await client.get(
        base.resolve(coverUrl),
        headers: {'cookie': userCookie},
      )).statusCode,
      404,
    );
    expect(
      datum(await ask(adminCookie, 'library', {'kind': 'tracks'}))['tracks'],
      isEmpty,
    );
    expect((await post(apply, userCookie, payload)).statusCode, 404);
    expect(
      (await scrapeTarget(userCookie, pluginId, 'track', row['id'])).statusCode,
      404,
    );
    expect(source.entries.first.title, 'Locally enriched');
  });
}
