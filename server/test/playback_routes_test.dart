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
    userId = auth.createUser('playback-route-user', 'playback-route-password').id;
    final otherId = auth.createUser('playback-route-other', 'playback-route-password').id;
    userToken = auth.createApiToken(userId, 'Native client')['token'] as String;
    otherToken = auth.createApiToken(otherId, 'Other client')['token'] as String;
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
  }) => router.call(Request(
    method,
    Uri.parse('http://localhost$path'),
    headers: {
      if (token != null) 'authorization': 'Bearer $token',
      if (method == 'POST' || method == 'PUT') 'content-type': 'application/json',
    },
    body: jsonEncode(body),
  ));

  test('native client registers, claims and synchronizes the original queue model', () async {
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
  });

  test('remote commands are queued for the active device and acknowledged', () async {
    final registered = await call(
      'POST',
      '/api/playback/devices',
      body: {'name': 'Web player', 'platform': 'web'},
      token: userToken,
    );
    final id = jsonDecode(await registered.readAsString())['device']['id'] as String;
    await call('POST', '/api/playback/devices/$id/claim', token: userToken);

    final enqueued = await call(
      'POST',
      '/api/v1/playback/commands',
      body: {'command': 'seekTo', 'payload': {'positionMs': 30000}},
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
      body: {'result': {'ok': true}},
    );
    expect(ack.statusCode, 200);
  });

  test('another account cannot inspect or control a registered device', () async {
    final registered = await call(
      'POST',
      '/api/playback/devices',
      body: {'name': 'Web player', 'platform': 'web'},
      token: userToken,
    );
    final id = jsonDecode(await registered.readAsString())['device']['id'] as String;

    final response = await call(
      'POST',
      '/api/v1/playback/devices/$id/claim',
      token: otherToken,
    );
    expect(response.statusCode, 404);
    expect(jsonDecode(await response.readAsString())['code'], 'device_not_found');
  });
}
