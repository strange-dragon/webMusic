import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/services/plugin_store_service.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/plugin_routes.dart';

import 'plugin/fixture.dart';

/// The store list says which plugins are installed and where they came from,
/// because several community plugins share one manifest id.
void main() {
  late Directory tmp;
  late Db db;
  late HttpServer server;
  late http.Client client;
  late PluginRoutes routes;
  late String cookie;
  late Uri base;

  Map<String, Object?> manifest(String id, String name) => {
    'id': id,
    'name': name,
    'version': '1.0.0',
    'minAppVersion': '3.0.0',
  };

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('webmusic_store_routes_');
    final config = ServerConfig(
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
    final auth = Auth(db);
    final user = auth.createUser('someone', 'a-long-password-123');
    cookie = auth.cookieFor(auth.createSession(user.id));
    writeFixture(config.pluginDir); // installs the plugin with id "fixture"

    final store = PluginStoreService(
      client: MockClient((req) async {
        if (req.url.host == 'api.github.com') {
          return http.Response(
            jsonEncode({
              'items': [
                for (final r in ['alice/ypm-plugin-fixture', 'bob/ypm-plugin-fixture', 'carol/ypm-plugin-other'])
                  {'full_name': r, 'stargazers_count': 1, 'pushed_at': '2026-12-01T00:00:00Z', 'default_branch': 'main', 'archived': false},
              ],
            }),
            200,
          );
        }
        final repo = '${req.url.pathSegments[0]}/${req.url.pathSegments[1]}';
        // alice's and bob's plugins both declare the id "fixture".
        final id = repo.endsWith('other') ? 'other' : (repo.startsWith('alice') || repo.startsWith('bob') ? 'fixture' : null);
        if (id == null) return http.Response('not found', 404);
        return http.Response(jsonEncode(manifest(id, repo)), 200);
      }),
    );
    final router = Router();
    final api = ApiRouter(auth, db);
    api.install(router);
    routes = PluginRoutes(config: config, db: db, store: store);
    routes.install(router, api);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    await routes.stop();
    db.close();
    await tmp.delete(recursive: true);
  });

  Future<Map<String, Map<String, dynamic>>> storeByRepo() async {
    final res = await client.get(base.resolve('/api/plugins/store'), headers: {'cookie': cookie});
    expect(res.statusCode, 200, reason: res.body);
    final list = (jsonDecode(res.body) as Map)['plugins'] as List;
    return {for (final p in list) '${(p as Map)['repo']}': p.cast<String, dynamic>()};
  }

  test('signing in is required', () async {
    final res = await client.get(base.resolve('/api/plugins/store'));
    expect(res.statusCode, 401);
  });

  test('installed plugins carry where they came from; others do not', () async {
    var plugins = await storeByRepo();
    // The fixture is installed with no recorded origin: unknown, not absent.
    expect(plugins['alice/ypm-plugin-fixture']!['installedOrigin'], '');
    expect(plugins['bob/ypm-plugin-fixture']!['installedOrigin'], '');
    expect(plugins['carol/ypm-plugin-other']!.containsKey('installedOrigin'), isFalse);

    // Once the origin is known, only that repository counts as the installed one.
    db.writeMeta('pluginOrigin:fixture', 'alice/ypm-plugin-fixture');
    plugins = await storeByRepo();
    expect(plugins['alice/ypm-plugin-fixture']!['installedOrigin'], 'alice/ypm-plugin-fixture');
    expect(plugins['bob/ypm-plugin-fixture']!['installedOrigin'], 'alice/ypm-plugin-fixture');
  });
}
