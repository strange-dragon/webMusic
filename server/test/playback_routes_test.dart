import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';

import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/playback_routes.dart';

void main() {
  late Directory temp;
  late Db db;
  late Auth auth;
  late ApiRouter api;
  late Router router;
  late String userToken;
  late String otherToken;
  late int userId;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic_playback_routes_');
    final config = ServerConfig(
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
    auth = Auth(db);
    userId = auth
        .createUser('playback-route-user', 'playback-route-password')
        .id;
    final otherId = auth
        .createUser('playback-route-other', 'playback-route-password')
        .id;
    userToken = auth.createApiToken(userId, 'Native client')['token'] as String;
    otherToken =
        auth.createApiToken(otherId, 'Other client')['token'] as String;
    api = ApiRouter(auth, db);
    router = Router();
    api.install(router);
    PlaybackRoutes(PlaybackSessionService(db)).install(router, api);
  });

  tearDown(() async {
    db.close();
    await temp.delete(recursive: true);
  });

  Future<Response> call(
    String method,
    String path, {
    Map<String, Object?> body = const {},
    String? token,
    Map<String, String> extraHeaders = const {},
  }) => router.call(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        if (token != null) 'authorization': 'Bearer $token',
        if (method == 'POST' || method == 'PUT')
          'content-type': 'application/json',
        ...extraHeaders,
      },
      body: jsonEncode(body),
    ),
  );

  test(
    'native client registers, claims and synchronizes the original queue model',
    () async {
      final registered = await call(
        'POST',
        '/api/v1/playback/devices',
        body: {'name': 'Android phone', 'platform': 'android'},
        token: userToken,
      );
      expect(registered.statusCode, 201);
      final device = jsonDecode(await registered.readAsString())['device'];
      final id = device['id'] as String;

      final claimed = await call(
        'POST',
        '/api/v1/playback/devices/$id/claim',
        token: userToken,
      );
      expect(claimed.statusCode, 200);

      final saved = await call(
        'PUT',
        '/api/v1/playback/session',
        token: userToken,
        body: {
          'deviceId': id,
          'expectedRevision': 0,
          'snapshot': const PlaybackQueueSnapshot(
            tracks: [Track(id: 'track-1', source: 'source-a', name: 'Track')],
            positionMs: 12000,
            playing: true,
          ).toJson(),
        },
      );
      expect(saved.statusCode, 200);
      final session = jsonDecode(await saved.readAsString())['session'];
      expect(session['revision'], 1);
      expect(session['snapshot']['positionMs'], 12000);
      expect(session['snapshot']['playing'], isTrue);
    },
  );

  test(
    'remote commands are queued for the active device and acknowledged',
    () async {
      final registered = await call(
        'POST',
        '/api/playback/devices',
        body: {'name': 'Web player', 'platform': 'web'},
        token: userToken,
      );
      final id =
          jsonDecode(await registered.readAsString())['device']['id'] as String;
      await call('POST', '/api/playback/devices/$id/claim', token: userToken);

      final enqueued = await call(
        'POST',
        '/api/v1/playback/commands',
        body: {
          'command': 'seekTo',
          'payload': {'positionMs': 30000},
        },
        token: userToken,
      );
      expect(enqueued.statusCode, 202);
      final commandId =
          jsonDecode(await enqueued.readAsString())['command']['id'] as String;

      final polled = await call(
        'GET',
        '/api/v1/playback/devices/$id/commands',
        token: userToken,
      );
      final commands = jsonDecode(await polled.readAsString())['commands'];
      expect(commands, hasLength(1));
      expect(commands.single['id'], commandId);
      expect(commands.single['payload']['positionMs'], 30000);

      final ack = await call(
        'POST',
        '/api/v1/playback/devices/$id/commands/$commandId/complete',
        token: userToken,
        body: {
          'result': {'ok': true},
        },
      );
      expect(ack.statusCode, 200);
    },
  );

  test(
    'another account cannot inspect or control a registered device',
    () async {
      final registered = await call(
        'POST',
        '/api/playback/devices',
        body: {'name': 'Web player', 'platform': 'web'},
        token: userToken,
      );
      final id =
          jsonDecode(await registered.readAsString())['device']['id'] as String;

      final response = await call(
        'POST',
        '/api/v1/playback/devices/$id/claim',
        token: otherToken,
      );
      expect(response.statusCode, 404);
      expect(
        jsonDecode(await response.readAsString())['code'],
        'device_not_found',
      );
    },
  );

  test(
    'one registered device keeps two pages and their command leases distinct',
    () async {
      const a = 'first-page-instance-1234';
      const b = 'other-page-instance-1234';
      Future<Response> page(
        String method,
        String path,
        String? owner, {
        Map<String, Object?> body = const {},
      }) => call(
        method,
        path,
        body: body,
        token: userToken,
        extraHeaders: {
          'x-ypm-account': '$userId',
          if (owner != null) 'x-ypm-playback-instance': owner,
        },
      );
      Future<Map<String, Object?>> decode(Response r) async =>
          (jsonDecode(await r.readAsString()) as Map).cast<String, Object?>();
      const devices = '/api/v1/playback/devices';
      const session = '/api/v1/playback/session';
      const commands = '/api/v1/playback/commands';
      const registration = {
        'name': 'Browser',
        'platform': 'web',
        'registrationKey': 'this-browser-abc-12345',
      };
      final first = await decode(
        await page('POST', devices, a, body: registration),
      );
      final second = await decode(
        await page('POST', devices, b, body: registration),
      );
      expect(first['device'], second['device']);
      final id = (first['device'] as Map)['id'];
      final path = '$devices/$id';

      expect((await page('POST', '$path/claim', a)).statusCode, 200);
      expect((await page('POST', '$path/claim', b)).statusCode, 409);
      final passive = await decode(await page('POST', '$path/heartbeat', b));
      expect((passive['session'] as Map)['ownsLease'], isFalse);
      final aSnapshot = {
        'deviceId': id,
        'expectedRevision': 0,
        'snapshot': const PlaybackQueueSnapshot(positionMs: 1234).toJson(),
      };
      expect((await page('PUT', session, a, body: aSnapshot)).statusCode, 200);
      expect(
        (await page(
          'PUT',
          session,
          b,
          body: {...aSnapshot, 'expectedRevision': 1},
        )).statusCode,
        409,
      );

      final enqueued = await decode(
        await page('POST', commands, null, body: {'command': 'next'}),
      );
      final oldId = (enqueued['command'] as Map)['id'];
      expect((await page('GET', '$path/commands', b)).statusCode, 409);
      expect(
        (await decode(await page('GET', '$path/commands', a)))['commands'],
        hasLength(1),
      );
      expect(
        (await page(
          'POST',
          '$path/claim',
          b,
          body: {'takeover': true},
        )).statusCode,
        200,
      );

      for (final stale in [a, null]) {
        expect(
          (await page(
            'POST',
            '$path/commands/$oldId/complete',
            stale,
          )).statusCode,
          409,
        );
        expect((await page('POST', '$path/release', stale)).statusCode, 200);
      }
      expect(
        (await page('POST', '$path/commands/$oldId/complete', b)).statusCode,
        404,
      );
      final active = await decode(await page('POST', '$path/heartbeat', b));
      expect((active['session'] as Map)['ownsLease'], isTrue);
      expect(
        (await decode(await page('GET', '$path/commands', b)))['commands'],
        isEmpty,
      );

      expect(
        (await page(
          'POST',
          commands,
          null,
          body: {'command': 'prev'},
        )).statusCode,
        202,
      );
      Future<Response> saveResumeDoc(String owner, int version) => call(
        'PUT',
        '/api/state/doc%3Aplayer.json?versioned=1',
        token: userToken,
        body: {
          'value': {'owner': owner},
        },
        extraHeaders: {
          'x-ypm-account': '$userId',
          'x-ypm-state-revision': '$version',
          'x-ypm-playback-device': '$id',
          'x-ypm-playback-instance': owner,
        },
      );
      expect((await saveResumeDoc(a, 0)).statusCode, 409);
      expect((await saveResumeDoc(b, 0)).statusCode, 200);
      expect((await saveResumeDoc(a, 1)).statusCode, 409);

      final newCommands = await decode(await page('GET', '$path/commands', b));
      expect((newCommands['commands'] as List).map((x) => x['command']), [
        'prev',
      ]);
      expect(
        (await call(
          'POST',
          '$path/heartbeat',
          token: otherToken,
          extraHeaders: {
            'x-ypm-account': '$userId',
            'x-ypm-playback-instance': b,
          },
        )).statusCode,
        409,
      );
    },
  );
}
