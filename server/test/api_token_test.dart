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
  late int userId;
  late String cookie;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_api_token_');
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
    final user = auth.createUser('token-user', 'token-user-password');
    userId = user.id;
    cookie = auth.cookieFor(auth.createSession(user.id));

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
  });

  test('versioned API routes preserve bearer authentication', () async {
    final token = auth.createApiToken(userId, 'versioned client')['token'] as String;
    final response = await client.get(
      base.resolve('/api/v1/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(response.statusCode, 200);
    expect((jsonDecode(response.body) as Map)['user']['id'], userId);
  });

  test('API errors expose stable machine-readable codes', () async {
    final response = await client.get(base.resolve('/api/v1/me'));
    expect(response.statusCode, 401);
    expect(jsonDecode(response.body), containsPair('code', 'unauthorized'));
    expect(jsonDecode(response.body), containsPair('error', isA<String>()));
  });

  test('cookie session can create a bearer token for native clients', () async {
    final created = await client.post(
      base.resolve('/api/tokens'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'name': 'Android phone', 'expiresInDays': 30}),
    );
    expect(created.statusCode, 201);
    final payload = jsonDecode(created.body) as Map<String, dynamic>;
    final token = payload['token'] as String;
    final tokenId = payload['id'] as int;
    expect(token, startsWith('ypm_api_'));
    expect(payload['name'], 'Android phone');
    expect(payload['expiresAt'], isA<int>());

    final stored = db.query(
      'SELECT token_hash FROM api_tokens WHERE id = ?',
      [tokenId],
    ).first['token_hash'] as String;
    expect(stored, isNot(token));

    final me = await client.get(
      base.resolve('/api/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(me.statusCode, 200);
    expect((jsonDecode(me.body) as Map)['user']['id'], userId);

    final listed = await client.get(
      base.resolve('/api/tokens'),
      headers: {'cookie': cookie},
    );
    expect(listed.statusCode, 200);
    final listedTokens = (jsonDecode(listed.body) as Map)['tokens'] as List;
    expect(listedTokens, hasLength(1));
    expect(listedTokens.first, isNot(containsPair('token', anything)));
    expect(listedTokens.first['name'], 'Android phone');
  });

  test('bearer token cannot manage or mint other API tokens', () async {
    final secret = auth.createApiToken(userId, 'test device')['token'] as String;

    final list = await client.get(
      base.resolve('/api/tokens'),
      headers: {'authorization': 'Bearer $secret'},
    );
    expect(list.statusCode, 401);

    final create = await client.post(
      base.resolve('/api/tokens'),
      headers: {
        'authorization': 'Bearer $secret',
        'content-type': 'application/json',
      },
      body: jsonEncode({'name': 'token from token'}),
    );
    expect(create.statusCode, 401);

    final revoke = await client.delete(
      base.resolve('/api/tokens?id=1'),
      headers: {'authorization': 'Bearer $secret'},
    );
    expect(revoke.statusCode, 401);
  });

  test('invalid bearer credentials do not fall back to a valid cookie', () async {
    final response = await client.get(
      base.resolve('/api/me'),
      headers: {
        'cookie': cookie,
        'authorization': 'Bearer invalid-token',
      },
    );
    expect(response.statusCode, 401);
  });

  test('revocation and password changes invalidate bearer tokens', () async {
    final created = auth.createApiToken(userId, 'revocable device');
    final token = created['token'] as String;
    final id = created['id'] as int;

    final before = await client.get(
      base.resolve('/api/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(before.statusCode, 200);

    final revoked = await client.delete(
      base.resolve('/api/tokens?id=$id'),
      headers: {'cookie': cookie},
    );
    expect(revoked.statusCode, 200);

    final afterRevoke = await client.get(
      base.resolve('/api/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(afterRevoke.statusCode, 401);

    final another = auth.createApiToken(userId, 'password-change device');
    final anotherToken = another['token'] as String;
    await auth.setPassword(userId, 'token-user-new-password');
    final afterPasswordChange = await client.get(
      base.resolve('/api/me'),
      headers: {'authorization': 'Bearer $anotherToken'},
    );
    expect(afterPasswordChange.statusCode, 401);
  });

  test('expired bearer tokens are rejected and purged', () async {
    final created = auth.createApiToken(userId, 'expired device');
    final token = created['token'] as String;
    final id = created['id'] as int;
    db.run(
      'UPDATE api_tokens SET expires_at = ? WHERE id = ?',
      [DateTime.now().millisecondsSinceEpoch - 1000, id],
    );

    final response = await client.get(
      base.resolve('/api/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(response.statusCode, 401);
    expect(
      db.query('SELECT id FROM api_tokens WHERE id = ?', [id]),
      isEmpty,
    );
  });

  test('token creation validates name and expiry', () async {
    final emptyName = await client.post(
      base.resolve('/api/tokens'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'name': ' '}),
    );
    expect(emptyName.statusCode, 400);

    final excessiveExpiry = await client.post(
      base.resolve('/api/tokens'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'name': 'test', 'expiresInDays': 366}),
    );
    expect(excessiveExpiry.statusCode, 400);
  });
}
