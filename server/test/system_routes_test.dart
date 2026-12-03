import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/system_routes.dart';

void main() {
  late Directory temp;
  late HttpServer server;
  late http.Client client;
  late Uri base;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('webmusic_system_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: temp.path,
      musicDir: temp.path,
      musicDirs: [temp.path],
      webDir: temp.path,
      publicUrl: '',
      cacheMaxBytes: 1024 * 1024,
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    final router = Router();
    SystemRoutes(config).install(router);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  test('health and version endpoints are registered outside server composition', () async {
    final health = await client.get(base.resolve('/api/health'));
    expect(health.statusCode, 200);
    expect(jsonDecode(health.body)['ok'], isTrue);

    final version = await client.get(base.resolve('/api/version'));
    expect(version.statusCode, 200);
    final body = jsonDecode(version.body) as Map;
    expect(body['version'], '3.1.1-web');
    expect(body['repo'], 'https://github.com/strange-dragon/webMusic');
    expect(body['web'], 'none');
  });

  test('client diagnostics endpoint accepts buffered log lines', () async {
    final response = await client.post(
      base.resolve('/api/log'),
      body: 'browser diagnostic',
    );
    expect(response.statusCode, 204);
  });
}
