import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';

import 'package:yesplaymusic/backend/api.dart';

void main() {
  late HttpServer server;
  late List<Map<String, Object?>> requests;

  setUp(() async {
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      requests.add({
        'method': request.method,
        'path': request.uri.path,
        'authorization': request.headers.value('authorization') ?? '',
        'body': raw.isEmpty ? <String, Object?>{} : jsonDecode(raw),
      });
      final response = request.response;
      response.headers.contentType = ContentType.json;
      switch ('${request.method} ${request.uri.path}') {
        case 'POST /api/v1/playback/devices':
          response.statusCode = HttpStatus.created;
          response.write(jsonEncode({
            'device': {'id': 'device-1', 'name': 'Phone', 'platform': 'android'},
          }));
        case 'PUT /api/v1/playback/session':
          response.write(jsonEncode({
            'session': {'revision': 1, 'activeDeviceId': 'device-1'},
          }));
        case 'POST /api/v1/playback/commands':
          response.statusCode = HttpStatus.accepted;
          response.write(jsonEncode({
            'command': {'id': 'command-1', 'command': 'pause'},
          }));
        default:
          response.statusCode = HttpStatus.notFound;
          response.write(jsonEncode({'error': 'not found'}));
      }
      await response.close();
    });
    Api.instance.base = 'http://127.0.0.1:${server.port}';
    Api.instance.bearerToken = 'native-test-token';
  });

  tearDown(() async {
    Api.instance.base = '';
    Api.instance.bearerToken = null;
    await server.close(force: true);
  });

  test('native playback methods send Bearer auth and shared queue snapshots', () async {
    final device = await Api.instance.registerPlaybackDevice(
      name: 'Phone',
      platform: 'android',
    );
    expect(device['id'], 'device-1');

    const snapshot = PlaybackQueueSnapshot(
      tracks: [Track(id: 'track-1', source: 'source-a', name: 'Track')],
      positionMs: 12345,
      playing: true,
    );
    final session = await Api.instance.updatePlaybackSession(
      deviceId: 'device-1',
      expectedRevision: 0,
      snapshot: snapshot,
    );
    expect(session['revision'], 1);

    final command = await Api.instance.enqueuePlaybackCommand('pause');
    expect(command['id'], 'command-1');

    expect(requests.map((r) => r['method']).toList(), [
      'POST',
      'PUT',
      'POST',
    ]);
    expect(
      requests.every((r) => r['authorization'] == 'Bearer native-test-token'),
      isTrue,
    );
    final update = requests[1]['body'] as Map<String, Object?>;
    expect(update['expectedRevision'], 0);
    expect(
      (update['snapshot'] as Map<String, Object?>)['positionMs'],
      12345,
    );
  });
}
