import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late Db db;
  late Auth auth;
  late HttpServer server;
  late http.Client client;
  late Uri base;
  late String password;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_login_guard_');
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
    auth = Auth(db);
    password = 'login-guard-password';
    auth.createUser('guard-user', password);

    final router = Router();
    ApiRouter(auth, db).install(router);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    db.close();
    await tmp.delete(recursive: true);
    // The lockout state is static; reset it between tests.
    ApiRouter.resetLoginLockout();
  });

  Future<http.Response> login(String name, String pwd) => client.post(
        base.resolve('/api/login'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'name': name, 'password': pwd}),
      );

  test('successful login still works before any failure', () async {
    final res = await login('guard-user', password);
    expect(res.statusCode, 200);
    expect(res.headers['set-cookie'], isNotNull);
  });

  test('wrong password returns 401 with a machine-readable code', () async {
    final res = await login('guard-user', 'definitely-wrong');
    expect(res.statusCode, 401);
    expect(jsonDecode(res.body), containsPair('code', 'unauthorized'));
  });

  test('repeated failures start returning 429 with retry info', () async {
    for (var i = 0; i < ApiRouter.loginMaxAttempts; i++) {
      final res = await login('guard-user', 'definitely-wrong');
      expect(res.statusCode, 401, reason: 'attempt ${i + 1}');
    }
    final limited = await login('guard-user', 'definitely-wrong');
    expect(limited.statusCode, 429);
    final body = jsonDecode(limited.body) as Map<String, dynamic>;
    expect(body['code'], 'rate_limited');
    expect(body['retryAfterSeconds'], isA<int>());
  });

  test('even correct credentials are refused while locked out', () async {
    for (var i = 0; i < ApiRouter.loginMaxAttempts; i++) {
      await login('guard-user', 'definitely-wrong');
    }
    final res = await login('guard-user', password);
    expect(res.statusCode, 429);
    expect(res.headers['set-cookie'], isNull);
  });

  test('successful login resets the failure counter', () async {
    for (var i = 0; i < ApiRouter.loginMaxAttempts - 1; i++) {
      await login('guard-user', 'definitely-wrong');
    }
    expect((await login('guard-user', password)).statusCode, 200);
    // Counter was reset: the next failure is tolerated again.
    expect((await login('guard-user', 'definitely-wrong')).statusCode, 401);
  });

  test('different accounts do not share a lockout', () async {
    auth.createUser('other-user', password);
    for (var i = 0; i < ApiRouter.loginMaxAttempts; i++) {
      await login('guard-user', 'definitely-wrong');
    }
    expect((await login('other-user', password)).statusCode, 200);
  });

  test('lockout expires after the window passes', () async {
    for (var i = 0; i < ApiRouter.loginMaxAttempts; i++) {
      await login('guard-user', 'definitely-wrong');
    }
    // Pretend the last failure happened before the lockout window.
    ApiRouter.lastLoginFailureAt =
        DateTime.now().millisecondsSinceEpoch -
            (ApiRouter.loginLockoutSeconds + 1) * 1000;
    expect((await login('guard-user', password)).statusCode, 200);
  });
}
