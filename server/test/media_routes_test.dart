import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/media.dart';

void main() {
  late Directory temp;
  late ServerConfig config;
  late Db db;
  late HttpServer server;
  late http.Client client;
  late Uri base;
  late String cookie;
  late File track;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic-media-routes-');
    config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: temp.path,
      musicDir: temp.path,
      musicDirs: [temp.path],
      webDir: temp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    final auth = Auth(db);
    final user = auth.createUser('media-user', 'media-user-password');
    cookie = auth.cookieFor(auth.createSession(user.id));
    track = File('${temp.path}/track.mp3');
    await track.writeAsString('0123456789');

    final router = Router();
    final api = ApiRouter(auth, db)..install(router);
    MediaRoutes(
      config: config,
      resolve: (userId, source, id, quality) async {
        expect(userId, user.id);
        expect(source, 'local');
        expect(id, track.path);
        return FileOrigin(track, 'mp3');
      },
    ).install(router, api);

    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    db.close();
    await temp.delete(recursive: true);
  });

  Uri streamUri() => base.replace(
    pathSegments: ['api', 'stream', 'local', track.path],
  );

  test('authenticated media endpoint streams a partial byte range', () async {
    final response = await client.get(
      streamUri(),
      headers: {'cookie': cookie, 'range': 'bytes=2-5'},
    );

    expect(response.statusCode, 206);
    expect(response.headers['content-range'], 'bytes 2-5/10');
    expect(response.headers['content-length'], '4');
    expect(response.headers['accept-ranges'], 'bytes');
    expect(response.body, '2345');
  });

  test('unsatisfiable byte ranges return 416', () async {
    final response = await client.get(
      streamUri(),
      headers: {'cookie': cookie, 'range': 'bytes=20-30'},
    );

    expect(response.statusCode, 416);
    expect(response.headers['content-range'], 'bytes */10');
  });

  test('media endpoint rejects unauthenticated clients', () async {
    final response = await client.get(streamUri());
    expect(response.statusCode, 401);
  });
}
