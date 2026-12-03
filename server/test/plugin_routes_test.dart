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
    PluginRoutes(config: config, db: db).install(router, api);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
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
}
