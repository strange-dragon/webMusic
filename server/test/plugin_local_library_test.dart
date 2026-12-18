import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/media.dart';
import 'package:ypm_server/src/plugin_routes.dart';

void main() {
  test('QuickJS local library: explicit admin grant, sanitized metadata and authenticated byte-range playback', () async {
    final tmp = await Directory.systemTemp.createTemp('webmusic_nas_bridge_');
    addTearDown(() async => tmp.delete(recursive: true));
    final root = p.join(tmp.path, 'separate-nas-root');
    final file = File(p.join(root, 'private-file-name.flac'));
    await file.parent.create();
    await file.writeAsBytes(utf8.encode('fLaC123456789'));
    final cover = File(p.join(root, 'cover.png'));
    await cover.writeAsBytes([1, 2, 3]);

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
    await source.hydrate([
      LocalEntry(
        path: file.path,
        title: '晴天',
        artists: ['周杰伦'],
        album: '叶惠美',
        albumArtist: '周杰伦',
        year: 2003,
        disc: 1,
        number: 3,
        durationMs: 269000,
        cover: cover.path,
        modified: DateTime.utc(2026),
        size: await file.length(),
      ),
    ]);

    const ops = '''
      export async function library(args) {
        return (await host.localLibrary.available()) ? host.localLibrary.page(args) : {tracks: []};
      }
      export async function search(args) { return host.localLibrary.page(args); }
      export async function album({id}) { return host.localLibrary.album(id); }
      export async function artist({id}) { return host.localLibrary.artist(id); }
      export async function stream({id}) {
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
    plugins.install(router, api);
    MediaRoutes(config: config, resolve: plugins.resolve).install(router, api);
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
    final grant = '/api/plugins/$pluginId/local-library-permission';
    expect((await post(grant, userCookie, {'enabled': true})).statusCode, 403);
    expect((await post(grant, adminCookie, {'enabled': true})).statusCode, 200);
    expect(
      (await post(grant, adminCookie, {'enabled': 'false'})).statusCode,
      400,
    );

    final listed = await ask(userCookie, 'library', {'kind': 'tracks'});
    expect(listed.body, isNot(contains(file.path)));
    expect(listed.body, isNot(contains(cover.path)));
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
    // The repo-independent fixture verifies search without calling any music provider.
    if (actual == null) {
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
    expect(range.body, 'LaC1');
    final compressed = File(p.join(root, 'compressed-fixture.mp3'));
    await compressed.writeAsBytes([0x49, 0x44, 0x33, 0x00]);
    await source.hydrate([
      ...source.entries,
      LocalEntry.fromJson({
        ...source.entries.single.toJson(),
        'path': compressed.path,
        'title': 'Compressed fixture',
        'size': await compressed.length(),
      }),
    ]);
    final tracks =
        datum(await ask(userCookie, 'library', {'kind': 'tracks'}))['tracks']
            as List;
    final mp3Id = tracks.singleWhere(
      (entry) => entry['name'] == 'Compressed fixture',
    )['id'];
    final mp3Stream = datum(
      await ask(userCookie, 'stream', {'id': mp3Id, 'quality': 'high'}),
    );
    expect(mp3Stream['type'], 'mp3');
    expect(mp3Stream['quality'], 'original');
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
      datum(await ask(adminCookie, 'library', {'kind': 'tracks'}))['tracks'],
      isEmpty,
    );
  });
}
