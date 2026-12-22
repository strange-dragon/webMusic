import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/services/playback_station_service.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/playback_routes.dart';

void main() {
  test(
    'station intents and refills only commit trusted backend plugin results',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'authority-station-routes',
      );
      final config = ServerConfig(
        host: '127.0.0.1',
        port: 0,
        dataDir: temp.path,
        musicDir: temp.path,
        musicDirs: [temp.path],
        webDir: temp.path,
        publicUrl: '',
        repoUrl: '',
      );
      await config.prepare();
      final db = Db.open(config);
      addTearDown(() async {
        db.close();
        await temp.delete(recursive: true);
      });
      final auth = Auth(db);
      final uid = auth.createUser('station-user', 'station-password').id;
      final token = auth.createApiToken(uid, 'station-test')['token'] as String;
      final sessions = PlaybackSessionService(db);
      const instance = 'station_renderer_instance';
      final device = sessions
          .registerDevice(uid, name: 'Test', platform: 'web')
          .id;
      final first = sessions.claimPlayback(uid, device, instance: instance);
      final active = sessions.activateAuthority(
        uid,
        device,
        expectedRevision: first.revision,
        seed: const {'tracks': []},
        instance: instance,
      );
      var fetches = 0;
      final stations = PlaybackStationService(
        readSession: sessions.readSession,
        ownsLease: sessions.ownsLease,
        fetch: (user, source, station, seed) async {
          expect(user, uid);
          expect(source, 'fixture');
          expect(station, 'radio');
          fetches++;
          return {
            'tracks': [
              {
                'id': fetches == 1 ? 'a' : 'b',
                'name': 'Fixture',
                'duration': 60000,
              },
            ],
          };
        },
      );
      final api = ApiRouter(auth, db);
      final router = Router();
      api.install(router);
      PlaybackRoutes(sessions, stations: stations).install(router, api);
      Future<Response> post(
        String operation,
        Map<String, Object?> body, {
        String page = instance,
      }) => router.call(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/playback/authority/$operation'),
          headers: {
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
            'x-ypm-account': '$uid',
            'x-ypm-playback-instance': page,
          },
          body: jsonEncode({'deviceId': device, ...body}),
        ),
      );
      final start = {
        'expectedRevision': active.revision,
        'intentId': 'station_start_intent_1',
        'action': 'startStation',
        'payload': {'source': 'fixture', 'station': 'radio', 'name': 'Radio'},
      };
      expect(
        (await post(
          'intent',
          start,
          page: 'different_station_instance',
        )).statusCode,
        409,
      );
      expect(fetches, 0);
      final started = await post('intent', start);
      expect(started.statusCode, 200, reason: await started.readAsString());
      expect(sessions.readSession(uid).snapshot.tracks.single.id, 'a');
      expect((await post('intent', start)).statusCode, 200);
      expect(fetches, 1, reason: 'retry cannot invoke plugin');
      var current = sessions.readSession(uid);
      expect(
        (await post('intent', {
          'expectedRevision': current.revision,
          'intentId': 'forged_refill_intent_1',
          'action': 'appendStationBatch',
          'payload': {
            'from': 'station:fixture/radio',
            'seed': 'a',
            'tracks': [
              {'id': 'evil', 'source': 'fixture', 'name': 'wrong'},
            ],
          },
        })).statusCode,
        400,
      );
      expect(
        (await post('station', {
          'expectedRevision': current.revision,
          'source': 'unauthorized',
        })).statusCode,
        400,
      );
      expect(fetches, 1);
      final filled = await post('station', {
        'expectedRevision': current.revision,
      });
      expect(filled.statusCode, 200, reason: await filled.readAsString());
      expect(sessions.readSession(uid).snapshot.tracks.map((t) => t.id), [
        'a',
        'b',
      ]);
      expect(fetches, 2);
      expect(
        (await post('station', {
          'expectedRevision': current.revision,
        })).statusCode,
        409,
      );
      expect(fetches, 2);
    },
  );
}
