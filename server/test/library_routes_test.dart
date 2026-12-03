import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/library_routes.dart';
import 'package:ypm_server/src/media.dart';

void main() {
  late Directory tmp;
  late ServerConfig config;
  late Db db;
  late HttpServer server;
  late http.Client client;
  late Uri base;
  late String adminCookie;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_library_routes_');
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
    final auth = Auth(db);
    final admin = auth.createUser(
      'library-admin',
      'library-admin-password',
      admin: true,
    );
    adminCookie = auth.cookieFor(auth.createSession(admin.id));

    final source = LocalSource(
      folders: [tmp.path],
      cacheDir: config.coverCacheDir,
    );
    final library = LibraryRoutes(config: config, source: source, db: db);
    final media = MediaRoutes(
      config: config,
      resolve: (_, _, _, _) async => null,
    );
    final router = Router();
    library.install(router, ApiRouter(auth, db), media);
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

  test(
    'repeated automatic scans return the current index during cooldown',
    () async {
      final headers = {'cookie': adminCookie};
      final first = await client.post(
        base.resolve('/api/library/scan'),
        headers: headers,
      );
      expect(first.statusCode, 200);
      expect((jsonDecode(first.body) as Map)['count'], 0);

      final repeated = await client.post(
        base.resolve('/api/library/scan'),
        headers: headers,
      );
      expect(repeated.statusCode, 200);
      final payload = jsonDecode(repeated.body) as Map;
      expect(payload['skipped'], 'cooldown');
      expect(payload['count'], 0);

      final manual = await client.post(
        base.resolve('/api/library/scan?full=1'),
        headers: headers,
      );
      expect(manual.statusCode, 429);
    },
  );
}
