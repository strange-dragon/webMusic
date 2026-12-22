import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/plugin/plugin_source.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/services/playback_station_service.dart';
import 'package:ypm_server/services/plugin_interaction_service.dart';
import 'package:ypm_server/services/plugin_invocation_service.dart';
import 'package:ypm_server/services/plugin_runtime_registry.dart';
import 'package:ypm_server/services/plugin_stream_service.dart';

import 'plugin/fixture.dart';

const _tracks = [
  Track(id: '1', name: 'one', source: 'fixture'),
  Track(id: '2', name: 'two', source: 'fixture'),
  Track(id: '3', name: 'three', source: 'fixture'),
];
PlaybackSessionState _snapshot({
  int revision = 3,
  int index = 1,
  String from = 'station:fixture/fm/radio',
  String device = 'd',
  List<Track> tracks = _tracks,
}) => PlaybackSessionState(
  activeDeviceId: device,
  leaseExpiresAt: 12345,
  revision: revision,
  updatedAt: 0,
  snapshot: PlaybackQueueSnapshot(tracks: tracks, index: index, from: from),
);

class _Sessions implements PlaybackSessionService {
  var state = _snapshot();
  var users = {10};
  @override
  PlaybackSessionState readSession(int userId) => state;
  @override
  bool ownsLease(int userId, String device, String instance) =>
      users.contains(userId) && device == 'd' && instance == 'tab';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Sessions sessions;
  setUp(() => sessions = _Sessions());
  PlaybackStationService service(PlaybackStationFetch f, {int ms = 2000}) =>
      PlaybackStationService(
        readSession: sessions.readSession,
        ownsLease: sessions.ownsLease,
        fetch: f,
        timeout: Duration(milliseconds: ms),
      );
  Future<PlaybackStationUpdate?> go(
    PlaybackStationService s, {
    int u = 10,
    int rev = 3,
  }) => s.prepare(
    userId: u,
    deviceId: 'd',
    instance: 'tab',
    expectedRevision: rev,
  );

  test('uses queue station, tail and account; returns only scoped, distinct playable additions', () async {
    final s = service((u, source, st, seed) async {
      expect([u, source, st, seed], [10, 'fixture', 'fm/radio', '3']);
      return {
        'tracks': [
          {'id': '1', 'name': 'old'},
          {'id': '4', 'name': 'new', 'source': 'elsewhere'},
          {'id': '4', 'name': 'duplicate'},
          {'id': '5', 'unavailable': true},
          {'id': '', 'name': 'blank'},
          {
            'id': '6',
            'name': 'two',
            'artists': [
              {'name': 'artist'},
            ],
          },
        ],
      };
    });
    final x = (await go(s))!;
    expect(x.expectedRevision, 3);
    expect(x.action, 'appendStationBatch');
    expect(x.payload.keys, unorderedEquals(['from', 'seed', 'tracks']));
    expect(x.tracks!.map((t) => t.key), ['fixture:4', 'fixture:6']);
    expect(x.tracks!.last.artistNames, 'artist');
    expect(sessions.state.snapshot.tracks.length, 3);
  });

  test(
    'suppresses early refill, non-station, bad revision and foreign account',
    () async {
      var called = 0;
      final s = service((u, a, b, c) async {
        called++;
        return null;
      });
      sessions.state = _snapshot(index: 0);
      expect(await go(s), null);
      sessions.state = _snapshot(from: 'album:fixture/a');
      expect(await go(s), null);
      sessions.state = _snapshot();
      expect(await go(s, rev: 1), null);
      expect(await go(s, u: 99), null);
      expect(called, 0);
    },
  );

  test('late failure or success after reset, tail edit or takeover cannot change that queue', () async {
    for (final change in ['revision', 'tail', 'lease', 'origin', 'index']) {
      final gate = Completer<Object?>();
      sessions.state = _snapshot();
      sessions.users = {10};
      final s = service((u, a, b, c) => gate.future);
      final r = go(s);
      expect(await go(s), null, reason: 'one call per account');
      switch (change) {
        case 'revision':
          sessions.state = _snapshot(revision: 4);
        case 'tail':
          sessions.state = _snapshot(
            tracks: [
              ..._tracks.take(2),
              const Track(id: '9', name: 'tail', source: 'fixture'),
            ],
          );
        case 'lease':
          sessions.users = {};
        case 'origin':
          sessions.state = _snapshot(from: 'station:fixture/new');
        case 'index':
          sessions.state = _snapshot(index: 0);
      }
      if (change == 'revision') {
        gate.completeError(StateError('provider secret'));
      } else {
        gate.complete({
          'tracks': [
            {'id': 'new'},
          ],
        });
      }
      expect(await r, null, reason: change);
    }
  });

  test('bounds station row data and batch; distinguishes empty result from a private source failure', () async {
    final rows = <Object?>[
      {'id': '0', 'description': 'x' * 100000},
      {
        'id': '7',
        'artists': List.filled(10000, {'name': 'too many'}),
      },
      for (var i = 0; i < 200; i++) {'id': 'new$i', 'name': 'sound'},
    ];
    final x = (await go(service((u, a, b, c) async => {'tracks': rows})))!;
    expect(x.tracks!.length, 64);
    expect(x.tracks!.first.id, 'new0');
    final empty = (await go(service((u, a, b, c) async => {'tracks': []})))!;
    expect(empty.action, 'appendStationBatch');
    expect(empty.tracks, isEmpty);
    final failed = (await go(
      service((u, a, b, c) async => throw StateError('secret')),
    ))!;
    expect(failed.action, 'stationFailed');
    expect(failed.payload, {'from': 'station:fixture/fm/radio', 'seed': '3'});
  });

  test('timeout holds the slot until original call settles and releases it for subsequent requests', () async {
    final gate = Completer<Object?>();
    var calls = 0;
    final s = service((u, a, b, c) async {
      if (++calls == 1) return await gate.future;
      return {'tracks': []};
    }, ms: 10);
    expect((await go(s))!.action, 'stationFailed');
    expect(await go(s), null);
    expect(calls, 1);
    gate.complete({
      'tracks': [
        {'id': 'too-late'},
      ],
    });
    await Future<void>.delayed(Duration.zero);
    expect((await go(s))!.tracks, isEmpty);
    expect(calls, 2);
  });

  test('explicit station starts from matching source, keeps initial duplicates and honors explicit seed', () async {
    final seen = <List<Object>>[];
    final s = service((u, source, id, seed) async {
      seen.add([u, source, id, seed]);
      return {
        'tracks': [
          {'id': 'intro'},
          {'id': 'intro'},
          {'id': 'off', 'unavailable': true},
        ],
      };
    });
    Future<PlaybackStationUpdate?> start(String source, {String? seed}) =>
        s.prepareStart(
          userId: 10,
          deviceId: 'd',
          instance: 'tab',
          expectedRevision: 3,
          payload: {
            'source': source,
            'station': 'fm',
            'name': 'Radio',
            if (seed != null) 'seed': seed,
          },
        );
    final x = (await start('fixture'))!;
    expect(x.action, 'replaceQueue');
    expect(x.payload.keys, unorderedEquals(['from', 'name', 'tracks']));
    expect(x.payload['from'], 'station:fixture/fm');
    expect(x.tracks!.map((t) => t.key), ['fixture:intro', 'fixture:intro']);
    await start('new-source');
    await start('new-source', seed: 'manual');
    expect(seen, [
      [10, 'fixture', 'fm', '2'],
      [10, 'new-source', 'fm', ''],
      [10, 'new-source', 'fm', 'manual'],
    ]);
  });

  test('empty, failed, invalid and stale station starts never overwrite the previous station', () async {
    Future<PlaybackStationUpdate?> start(
      PlaybackStationService s, {
      Map<String, Object?> extra = const {},
    }) => s.prepareStart(
      userId: 10,
      deviceId: 'd',
      instance: 'tab',
      expectedRevision: 3,
      payload: {
        'source': 'fixture',
        'station': 'fm',
        'name': 'Radio',
        ...extra,
      },
    );
    final no = service((u, a, b, c) async => {'tracks': []});
    final denied = service((u, a, b, c) async => throw StateError('secret'));
    final e = isA<PlaybackSessionError>();
    await expectLater(
      start(no),
      throwsA(e.having((x) => x.code, 'code', 'station_empty')),
    );
    await expectLater(
      start(denied),
      throwsA(e.having((x) => x.code, 'code', 'station_unavailable')),
    );
    await expectLater(
      start(no, extra: {'tracks': []}),
      throwsA(e.having((x) => x.code, 'code', 'invalid_station')),
    );
    final gate = Completer<Object?>();
    final r = start(service((u, a, b, c) => gate.future));
    sessions.state = _snapshot(revision: 4);
    gate.complete({
      'tracks': [
        {'id': 'late'},
      ],
    });
    expect(await r, null);
  });

  test('EOF during prefetch re-fetches for latest revision; stale/duplicate results cannot strand the queue', () async {
    final gate = Completer<Object?>();
    var calls = 0;
    final s = service((u, a, b, c) async {
      if (++calls == 1) return await gate.future;
      return {
        'tracks': [
          {'id': 'fresh'},
        ],
      };
    });
    final old = go(s);
    sessions.state = _snapshot(revision: 4, index: 2);
    final waiting = go(s, rev: 4);
    sessions.state = _snapshot(revision: 5, index: 2);
    final latest = go(s, rev: 5);
    expect(await go(s, rev: 5), null);
    expect(await waiting, null);
    gate.complete({
      'tracks': [
        {'id': 'stale'},
      ],
    });
    expect(await old, null);
    expect((await latest)!.tracks!.single.id, 'fresh');
    expect(calls, 2);
  });

  test('real station operation executes the signed-in account plugin isolate, not another account or raw runner', () async {
    final tmp = await Directory.systemTemp.createTemp('ypm_station_');
    final registry = PluginRuntimeRegistry();
    addTearDown(() async {
      await registry.stopAll();
      await tmp.delete(recursive: true);
    });
    final directory = writeFixture(tmp.path, network: []);
    File(p.join(directory, 'index.js')).writeAsStringSync(
      'export function station({id,seed}) { return {tracks:[{id: host.setting("server")+":"+id+":"+seed, name:"per account"}]}; }',
    );
    for (final u in [10, 11]) {
      final plugin = await PluginSource.start(
        directory,
        dataRoot: p.join(tmp.path, 'user$u'),
        userId: u,
      );
      registry.register('fixture', u, plugin, false, onStopped: (_) {});
      await plugin.setSetting('server', 'account$u');
    }
    var lockedCalls = 0;
    final invocations = PluginInvocationService(
      interactions: PluginInteractionService(),
      streams: PluginStreamService(
        runtimes: registry,
        findPlugin: registry.find,
      ),
      withPluginLock: (id, action) {
        lockedCalls++;
        return registry.protect(id, action);
      },
    );
    final s = PlaybackStationService.forPlugins(
      sessions: sessions,
      runtimes: registry,
      invocations: invocations,
    );
    sessions.users = {10, 11, 12};
    for (final u in [10, 11]) {
      final x = await go(s, u: u);
      expect(x!.tracks!.single.id, 'account$u:fm/radio:3');
      expect(registry.find('fixture', u)!.invokingUserId, isNull);
    }
    expect((await go(s, u: 12))!.action, 'stationFailed');
    expect(lockedCalls, 2);
  });
}
