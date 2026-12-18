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
    tmp = await Directory.systemTemp.createTemp('webmusic_state_limit_');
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
    final user = auth.createUser('state-user', 'state-user-password');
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

  Future<http.Response> putState(String key, Object? value) => client.put(
    base.resolve('/api/state/${Uri.encodeComponent(key)}'),
    headers: {'cookie': cookie, 'content-type': 'application/json'},
    body: jsonEncode({'value': value}),
  );

  test('a document below the limit round-trips', () async {
    final res = await putState('prefs.json', {'theme': 'dark'});
    expect(res.statusCode, 200);

    final got = await client.get(
      base.resolve('/api/state/prefs.json'),
      headers: {'cookie': cookie},
    );
    expect(got.statusCode, 200);
    expect((jsonDecode(got.body) as Map)['value'], {'theme': 'dark'});
  });

  test(
    'a document above the limit is rejected with 413 and not stored',
    () async {
      final huge = {'blob': 'x' * (ApiRouter.maxStateBytes + 1024)};
      final res = await putState('huge.json', huge);
      expect(res.statusCode, 413);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      expect(body['code'], 'payload_too_large');

      final got = await client.get(
        base.resolve('/api/state/huge.json'),
        headers: {'cookie': cookie},
      );
      expect(got.statusCode, 204);
    },
  );

  test(
    'the stored size after rejection is unaffected for other keys',
    () async {
      await putState('huge.json', {
        'blob': 'x' * (ApiRouter.maxStateBytes + 1024),
      });
      final res = await putState('small.json', {'ok': true});
      expect(res.statusCode, 200);
    },
  );

  test('another user is unaffected by size limits', () async {
    final other = auth.createUser('other-state-user', 'other-password-123');
    final otherCookie = auth.cookieFor(auth.createSession(other.id));
    final res = await client.put(
      base.resolve('/api/state/theirs.json'),
      headers: {'cookie': otherCookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'value': {'ok': 1},
      }),
    );
    expect(res.statusCode, 200);
    // And the first user's state is isolated.
    final got = await client.get(
      base.resolve('/api/state/theirs.json'),
      headers: {'cookie': cookie},
    );
    expect(got.statusCode, 204);
    expect(userId, greaterThan(0));
  });

  test(
    'state revisions preserve legacy writes and reject stale edits or deletes',
    () async {
      final url = base.resolve('/api/state/prefs.json?versioned=1');
      final headers = {'cookie': cookie, 'x-ypm-account': '$userId'};
      Future<Map> read() async {
        final r = await client.get(url, headers: headers);
        expect(r.statusCode, 200);
        return jsonDecode(r.body) as Map;
      }

      expect(await read(), {'value': null, 'revision': 0, 'present': false});
      expect((await putState('prefs.json', 'first')).statusCode, 200);
      expect(await read(), {'value': 'first', 'revision': 1, 'present': true});

      Future<http.Response> edit(int rev, String value, {int? account}) =>
          client.put(
            url,
            headers: {
              ...headers,
              'content-type': 'application/json',
              'x-ypm-state-revision': '$rev',
              if (account != null) 'x-ypm-account': '$account',
            },
            body: jsonEncode({'value': value}),
          );
      expect((await edit(1, 'second')).statusCode, 200);
      final stale = await edit(1, 'offline draft');
      expect(stale.statusCode, 409);
      expect(jsonDecode(stale.body)['code'], 'state_conflict');
      expect(
        (await edit(2, 'wrong account', account: userId + 1)).statusCode,
        409,
      );
      expect(await read(), {'value': 'second', 'revision': 2, 'present': true});

      expect(
        (await client.delete(
          url,
          headers: {...headers, 'x-ypm-state-revision': '1'},
        )).statusCode,
        409,
      );
      expect(
        (await client.delete(
          url,
          headers: {...headers, 'x-ypm-state-revision': '2'},
        )).statusCode,
        200,
      );
      expect(await read(), {'value': null, 'revision': 3, 'present': false});
      expect((await edit(2, 'stale resurrection')).statusCode, 409);
      expect(
        (await client.get(
          base.resolve('/api/state/prefs.json'),
          headers: {'cookie': cookie},
        )).statusCode,
        204,
      );
    },
  );
}
