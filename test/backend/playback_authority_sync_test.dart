import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/backend/playback_sync.dart';
import 'package:yesplaymusic/backend/store.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  for (final mode in ['v2', 'old', 'ambiguous', 'account-switch']) {
    test(
      'renderer negotiation, serialized intents and recovery: $mode',
      () async {
        var revision = 1, legacy = 0, errors = 0, active = false;
        var observations = 0;
        final commands = <String>[], reported = <int>[], ids = <String>{};
        final first = Completer<void>(), resume = Completer<void>();
        final observed = Completer<void>();
        const uid = 7453;
        Map<String, Object?> session() => {
          'revision': revision,
          'activeDeviceId': active ? 'dev' : null,
          'ownsLease': active,
          'authorityVersion': 2,
          'leaseExpiresAt': DateTime.now()
              .add(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
          'snapshot': {
            'tracks': [
              const Track(id: '1', source: 'local', name: '1').toJson(),
            ],
            'positionMs': revision * 100,
            'playing': false,
          },
        };
        http.Response json(Object? value, [int status = 200]) =>
            http.Response(jsonEncode(value), status);
        final client = MockClient((r) async {
          final path = r.url.path;
          if (path.endsWith('/devices')) {
            return json(
              r.method == 'GET'
                  ? {
                      'devices': [
                        {'id': 'dev'},
                      ],
                    }
                  : {
                      'device': {'id': 'dev'},
                    },
            );
          }
          if (path.endsWith('/heartbeat')) return json({'session': session()});
          if (path.endsWith('/claim')) {
            active = true;
            return json({'session': session()});
          }
          if (path.endsWith('/release')) {
            active = false;
            return json({'session': session()});
          }
          if (path.endsWith('/commands')) {
            return json({
              'commands': [],
              'serverTimeMs': DateTime.now().millisecondsSinceEpoch,
            });
          }
          expect(r.headers['x-ypm-account'], '$uid');
          expect(r.headers['x-ypm-playback-instance'], isNotEmpty);
          final b = jsonDecode(r.body) as Map;
          expect(b['deviceId'], 'dev');
          if (path.endsWith('/activate')) {
            expect(b['snapshot']['playing'], false);
            expect((b['snapshot'] as Map).containsKey('tracks'), false);
            if (mode == 'old') return json({'code': 'not_found'}, 404);
            return json({'session': session()});
          }
          if (path.endsWith('/observe')) {
            expect(b['positionMs'], 3900);
            expect(b['playing'], false);
            expect(b['expectedRevision'], revision);
            observations++;
            if (!observed.isCompleted) observed.complete();
            return json({
              'session': {
                'revision': revision,
                'authorityVersion': 2,
                'activeDeviceId': 'dev',
                'ownsLease': true,
                'positionMs': 3900,
                'observedPlaying': false,
              },
            });
          }
          expect(path, endsWith('/authority/intent'));
          expect(b['expectedRevision'], revision);
          expect(ids.add(b['intentId'] as String), isTrue);
          commands.add(b['action'] as String);
          if (commands.length == 1) {
            first.complete();
            await resume.future;
          }
          revision++;
          if (mode == 'ambiguous' && commands.length == 1) {
            throw Exception('response lost');
          }
          return json({
            'session': session(),
            'transition': {'restart': false, 'seek': false},
          });
        });
        await http.runWithClient(() async {
          final api = Api.withClient(client)
            ..user = const ApiUser(id: uid, name: 'test', isAdmin: false);
          final store = Store(api: api);
          expect(await store.restoreDocuments(uid, const []), true);
          final sync = PlaybackSyncService(
            api: api,
            store: store,
            snapshot: () => const PlaybackQueueSnapshot(playing: true),
            outputSettings: () => {'volumePercent': 34, 'muted': false},
            observation: () => (positionMs: 3900, playing: false),
            onCommand: (_) async {
              fail('unexpected legacy remote command');
            },
            onProjection: (s, _, _) => reported.add(s.positionMs),
            onLeaseLost: () {},
            onUnavailable: () {
              errors++;
            },
          );
          try {
            final started = sync.start();
            expect(
              sync.submit(
                'next',
                const {},
                legacy: () {
                  legacy++;
                },
              ),
              true,
            );
            await started;
            if (mode == 'old') {
              await Future<void>.delayed(Duration.zero);
              expect(legacy, 1);
              expect(commands, isEmpty);
              expect(sync.authoritative, false);
              expect(
                sync.submit(
                  'next',
                  const {},
                  legacy: () {
                    legacy++;
                  },
                ),
                false,
              );
              return;
            }
            await first.future.timeout(const Duration(seconds: 3));
            expect(reported, [100]);
            if (mode == 'account-switch') {
              api.user = const ApiUser(id: 2, name: 'other', isAdmin: false);
            } else {
              expect(
                sync.submit(
                  'next',
                  const {},
                  legacy: () {
                    legacy++;
                  },
                ),
                true,
              );
            }
            resume.complete();
            final until = DateTime.now().add(const Duration(seconds: 3));
            do {
              await Future<void>.delayed(const Duration(milliseconds: 10));
            } while (mode != 'account-switch' &&
                !reported.contains(300) &&
                DateTime.now().isBefore(until));
            if (mode == 'account-switch') {
              expect(reported, [100]);
              expect(commands, ['next']);
              expect(sync.active, false);
            } else {
              expect(commands, ['next', 'next']);
              expect(reported, [100, 200, 300]);
              expect(errors, mode == 'ambiguous' ? 1 : 0);
              if (mode == 'v2') {
                sync.scheduleSnapshot();
                await observed.future.timeout(const Duration(seconds: 5));
                expect(reported, [100, 200, 300]);
                expect(observations, 1);
              }
            }
            expect(legacy, 0);
          } finally {
            if (!resume.isCompleted) resume.complete();
            await sync.dispose();
            store.deactivate();
            client.close();
          }
        }, () => client);
      },
    );
  }
}
