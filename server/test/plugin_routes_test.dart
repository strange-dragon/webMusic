import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/plugin_routes.dart';
import 'package:ypm_server/services/media_service.dart' show UrlOrigin;

import 'plugin/fixture.dart';

void main() {
  late Directory tmp;
  late ServerConfig config;
  late Db db;
  late Auth auth;
  late HttpServer server;
  late http.Client client;
  late Uri base;
  late String adminCookie;
  late String userCookie;
  late int adminId;
  late int userId;
  late String pluginDir;
  late PluginRoutes pluginRoutes;
  HttpServer? upstream;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('webmusic_plugin_routes_');
    config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    auth = Auth(db);
    final admin = auth.createUser('plugin-admin', 'admin-password-123', admin: true);
    final user = auth.createUser('plugin-user', 'user-password-123');
    adminId = admin.id;
    userId = user.id;
    adminCookie = auth.cookieFor(auth.createSession(admin.id));
    userCookie = auth.cookieFor(auth.createSession(user.id));
    pluginDir = writeFixture(config.pluginDir);
    final router = Router();
    final api = ApiRouter(auth, db);
    api.install(router);
    pluginRoutes = PluginRoutes(config: config, db: db);
    pluginRoutes.install(router, api);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await upstream?.close(force: true);
    await server.close(force: true);
    await pluginRoutes.stop();
    db.close();
    await tmp.delete(recursive: true);
  });

  Future<Map<String, dynamic>> listPlugins(String cookie) async {
    final response = await client.post(
      base.resolve('/api/plugins/list'),
      headers: {'cookie': cookie},
    );
    expect(response.statusCode, 200);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<http.Response> invoke(String cookie, String value) => client.post(
    base.resolve('/api/plugins/fixture/invoke'),
    headers: {'cookie': cookie, 'content-type': 'application/json'},
    body: jsonEncode({'op': 'store', 'params': {'v': value}}),
  );


  test('plugin stream resolution stays behind the media service boundary', () async {
    await listPlugins(adminCookie);
    upstream = await fixtureServer();
    final configured = await client.post(
      base.resolve('/api/plugins/fixture/settings'),
      headers: {
        'cookie': adminCookie,
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'key': 'server',
        'value': 'http://127.0.0.1:${upstream!.port}',
      }),
    );
    expect(configured.statusCode, 200);

    final origin = await pluginRoutes.resolve(
      adminId, 'fixture', 'track-1', 'high',
    );
    expect(origin, isA<UrlOrigin>());
    final remote = origin! as UrlOrigin;
    expect(remote.url.path, '/bin');
    expect(remote.url.queryParameters['q'], 'high');

    final response = await client.post(
      base.resolve('/api/plugins/fixture/invoke'),
      headers: {
        'cookie': adminCookie,
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'op': 'stream',
        'params': {'id': 'track-1', 'quality': 'high'},
      }),
    );
    expect(response.statusCode, 200);
    final data = (jsonDecode(response.body) as Map)['data'] as Map;
    expect(data['url'], '/api/stream/fixture/track-1?q=high');
    expect(data['url'], isNot(contains('127.0.0.1')));
  });

  test('browser UI bridge completes a plugin confirmation request', () async {
    await listPlugins(adminCookie);
    const uiSession = 'browser-session-123456';

    final invocation = client.post(
      base.resolve('/api/plugins/fixture/invoke'),
      headers: {'cookie': adminCookie, 'content-type': 'application/json'},
      body: jsonEncode({'op': 'ui', 'uiSession': uiSession}),
    );

    Map<String, dynamic>? pending;
    for (var attempt = 0; attempt < 100; attempt++) {
      final response = await client.get(
        base.resolve(
          '/api/plugins/fixture/ui-dialog?session=$uiSession',
        ),
        headers: {'cookie': adminCookie},
      );
      expect(response.statusCode, 200);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['dialog'] != null) {
        pending = body;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect(pending, isNotNull);
    final dialog = pending!['dialog'] as Map<String, dynamic>;
    expect(dialog['title'], 'Confirm');

    final answer = await client.post(
      base.resolve('/api/plugins/fixture/ui-dialog/answer'),
      headers: {'cookie': adminCookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'session': uiSession,
        'id': dialog['id'],
        'kind': 'dialog',
        'confirmed': true,
      }),
    );
    expect(answer.statusCode, 200);
    expect(jsonDecode(answer.body)['ok'], isTrue);

    final result = await invocation;
    expect(result.statusCode, 200);
    final body = jsonDecode(result.body) as Map<String, dynamic>;
    expect(body['data'], isTrue);
    expect(body['uiToasts'], ['plugin toast']);
  });

  test('plugin runtime and storage are isolated per NAS account', () async {
    await listPlugins(adminCookie);

    final userBeforeStart = await invoke(userCookie, 'unauthorized');
    expect(userBeforeStart.statusCode, 404);

    await listPlugins(userCookie);
    expect((await invoke(adminCookie, 'admin-value')).statusCode, 200);
    expect((await invoke(userCookie, 'user-value')).statusCode, 200);

    final adminRead = await invoke(adminCookie, '');
    final userRead = await invoke(userCookie, '');
    expect(jsonDecode(adminRead.body)['data'], 'admin-value');
    expect(jsonDecode(userRead.body)['data'], 'user-value');

    expect(
      File(p.join(config.pluginDataDir, 'users', '$adminId', 'fixture', 'storage.json')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(config.pluginDataDir, 'users', '$userId', 'fixture', 'storage.json')).existsSync(),
      isTrue,
    );

    final removed = await client.post(
      base.resolve('/api/plugins/uninstall'),
      headers: {'cookie': adminCookie, 'content-type': 'application/json'},
      body: jsonEncode({'id': 'fixture', 'dir': pluginDir}),
    );
    expect(removed.statusCode, 200);
    expect(Directory(pluginDir).existsSync(), isFalse);
    expect(Directory(p.join(config.pluginDataDir, 'users', '$adminId', 'fixture')).existsSync(), isFalse);
    expect(Directory(p.join(config.pluginDataDir, 'users', '$userId', 'fixture')).existsSync(), isFalse);
  });


  test('versioned source discovery, search and playlist Ops preserve original payloads', () async {
    await listPlugins(adminCookie);
    upstream = await fixtureServer();

    final configured = await client.post(
      base.resolve('/api/plugins/fixture/settings'),
      headers: {
        'cookie': adminCookie,
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'key': 'server',
        'value': 'http://127.0.0.1:${upstream!.port}',
      }),
    );
    expect(configured.statusCode, 200);

    Future<http.Response> sourceOp(String op, [Map<String, Object?> params = const {}]) =>
        client.post(
          base.resolve('/api/v1/plugins/fixture/invoke'),
          headers: {
            'cookie': adminCookie,
            'content-type': 'application/json',
          },
          body: jsonEncode({'op': op, 'params': params}),
        );

    final settingsBefore = await client.get(
      base.resolve('/api/v1/plugins/fixture/settings'),
      headers: {'cookie': adminCookie},
    );
    expect(settingsBefore.statusCode, 200);
    expect(jsonDecode(settingsBefore.body)['settings']['server'], isEmpty);

    final settingsAfter = await client.post(
      base.resolve('/api/v1/plugins/fixture/settings'),
      headers: {
        'cookie': adminCookie,
        'content-type': 'application/json',
      },
      body: jsonEncode({
        'key': 'server',
        'value': 'http://127.0.0.1:${upstream!.port}',
      }),
    );
    expect(settingsAfter.statusCode, 200);

    final account = await sourceOp('account');
    expect(jsonDecode(account.body)['data']['name'], 'Fixture account');

    final testConnection = await sourceOp('testConnection', {
      'settings': {'server': 'http://127.0.0.1:${upstream!.port}'},
    });
    expect(jsonDecode(testConnection.body)['data']['message'], 'ok 3');

    final home = await sourceOp('home');
    expect(home.statusCode, 200);
    expect(jsonDecode(home.body)['data']['title'], 'Home');

    final browse = await sourceOp('browse', {'page': 'charts'});
    expect(jsonDecode(browse.body)['data']['title'], 'charts');

    final search = await sourceOp('search', {
      'query': 'test song',
      'kind': 'tracks',
      'offset': 0,
    });
    final searchData = jsonDecode(search.body)['data'];
    expect(searchData['tracks'][0]['name'], 'test song|1');

    final playlists = await sourceOp('playlists');
    expect(jsonDecode(playlists.body)['data'][0]['id'], 'mine-1');

    final playlist = await sourceOp('playlist', {'id': 'mine-1'});
    expect(jsonDecode(playlist.body)['data']['tracks'][0]['id'], 'track-1');
  });

  test('versioned source invocation keeps the original plugin Op contract', () async {
    await listPlugins(adminCookie);
    final response = await client.post(
      base.resolve('/api/v1/plugins/fixture/invoke'),
      headers: {
        'cookie': adminCookie,
        'content-type': 'application/json',
      },
      body: jsonEncode({'op': 'store', 'params': {'v': 'v1-value'}}),
    );
    expect(response.statusCode, 200);
    expect(jsonDecode(response.body)['data'], 'v1-value');
  });

}
