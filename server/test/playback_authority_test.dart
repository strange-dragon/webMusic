import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

Track t(String id) => Track(source: 'local', id: id, name: id, duration: 90000);
void main() {
  test('selection, sleep, repeat, gapless and prior-track threshold', () {
    var s = PlaybackQueueSnapshot(tracks: [t('a'), t('b')]);
    PlaybackProjection go(String a, [Map<String, Object?> p = const {}]) {
      final d = reducePlaybackIntent(s, a, p);
      s = d.snapshot;
      return d;
    }

    expect(go('play').snapshot.playing, true);
    expect(go('advanced', {'key': 'local:b'}).engineAlreadyAdvanced, true);
    expect(s.index, 1);
    expect(go('prev', {'positionMs': 4000}).seek, true);
    expect(s.index, 1);
    expect(go('prev', {'positionMs': 3000}).snapshot.index, 0);
    go('setRepeat', {'mode': 'one'});
    expect(go('completed').restart, true);
    expect(s.index, 0);
    go('completed', {'play': false});
    expect(s.index, 1);
    expect(s.playing, false);
    go('setRepeat', {'mode': 'off'});
    go('next');
    expect(s.index, 1);
    expect(s.playing, false);
    expect(() => go('advanced', {'key': 'local:a'}), throwsFormatException);
    expect(go('seekTo', {'positionMs': 99999}).snapshot.positionMs, 90000);
  });

  test('one-shot artist shuffle preserves global mode and restore order', () {
    final ids = ['a', 'b', 'c', 'd', 'e', 'f'];
    final ts = [for (final id in ids) t(id).toJson()];
    final once = [...ids]..shuffle(Random(19));
    PlaybackQueueSnapshot replace(bool global, Map<String, Object?> flags) =>
        reducePlaybackIntent(
          PlaybackQueueSnapshot(shuffle: global),
          'replaceQueue',
          {'tracks': ts, ...flags},
          random: Random(19),
        ).snapshot;
    final off = replace(false, {'shuffleOnce': true});
    expect(off.shuffle, false);
    expect(off.tracks.map((v) => v.id), once);
    expect(off.unshuffled, isNull);
    final on = replace(true, {'shuffleOnce': true});
    expect(on.shuffle, true);
    expect(on.currentTrack!.id, once.first);
    final restored = reducePlaybackIntent(on, 'setShuffle', {'enabled': false});
    expect(restored.snapshot.tracks.map((v) => v.id), once);
    expect(replace(false, {'shuffleOnce': false}).tracks.map((v) => v.id), ids);
    expect(ts.map((v) => v['id']), ids);
    for (final flags in [
      {'shuffleOnce': null},
      {'shuffleOnce': 1},
      {'shuffleOnce': true, 'shuffled': false},
    ]) {
      expect(() => replace(false, flags), throwsFormatException);
    }
  });

  test('shuffle round trip tracks queue entries, not just song IDs', () {
    var s = const PlaybackQueueSnapshot();
    void go(String a, Map<String, Object?> p) {
      s = reducePlaybackIntent(s, a, p, random: Random(13)).snapshot;
    }

    go('replaceQueue', {
      'tracks': [
        for (final id in ['A', 'B', 'B', 'C', 'D']) t(id).toJson(),
      ],
      'start': 1,
    });
    go('setShuffle', {'enabled': true});
    final removed = s.tracks.indexWhere((v) => v.id == 'C');
    go('removeQueueAt', {'index': removed});
    go('addNext', {'track': t('E').toJson()});
    go('setShuffle', {'enabled': false});
    expect(s.tracks.map((v) => v.id), ['A', 'B', 'B', 'D', 'E']);
    expect(s.index, 1);
    go('setVolume', {'volumePercent': 0});
    expect(s.muted, true);
    go('setVolume', {'volumePercent': 32});
    expect(s.muted, false);
    go('setMuted', {'muted': true});
    expect(s.volumePercent, 32);
    go('dislikeQueued', {'key': 'local:B'});
    expect(s.tracks.map((v) => v.id), ['A', 'B', 'D', 'E']);
    expect(s.index, 1);
    go('clearQueue', {});
    expect(s.hasQueue, false);
  });

  test('station stall, retained seed, dedup, empty/error and cross-station refusal', () {
    final s = PlaybackQueueSnapshot(
      tracks: [t('a')],
      from: 'station:local/abc',
      repeat: PlaybackRepeatMode.off,
      playing: true,
    );
    final waiting = reducePlaybackIntent(s, 'completed', {});
    expect(waiting.needsStationBatch, true);
    expect(waiting.snapshot.stationStalled, true);
    final payload = {
      'from': s.from,
      'seed': 'a',
      'tracks': [t('a').toJson(), t('b').toJson(), t('b').toJson()],
    };
    final next = reducePlaybackIntent(
      waiting.snapshot,
      'appendStationBatch',
      payload,
    ).snapshot;
    expect(next.currentTrack!.id, 'b');
    expect(next.tracks.length, 2);
    expect(next.playing, true);
    expect(next.stationStalled, false);
    expect(
      () => reducePlaybackIntent(s, 'appendStationBatch', {
        ...payload,
        'seed': 'wrong',
      }),
      throwsFormatException,
    );
    final empty = reducePlaybackIntent(waiting.snapshot, 'appendStationBatch', {
      ...payload,
      'tracks': [],
    }).snapshot;
    expect(empty.playing, false);
    expect(
      reducePlaybackIntent(waiting.snapshot, 'stationFailed', {
        'from': s.from,
        'seed': 'a',
      }).snapshot.stationStalled,
      false,
    );
  });

  for (final mode in PlaybackRepeatMode.values) {
    test(
      'unavailable pass uses the existing order exactly once: ${mode.name}',
      () {
        var s = PlaybackQueueSnapshot(
          tracks: [t('a'), t('b'), t('b'), t('c')],
          index: 2,
          playing: true,
          shuffle: true,
          repeat: mode,
          from: 'station:local/fixture',
        );
        final visited = <int>[];
        while (s.playing && visited.length < 12) {
          visited.add(s.index);
          final r = reducePlaybackIntent(s, 'sourceUnavailable', {
            'index': s.index,
            'key': s.currentTrack!.key,
          });
          expect(r.needsStationBatch, false);
          s = PlaybackQueueSnapshot.fromJson(r.snapshot.toJson());
          s = reducePlaybackIntent(s, 'setMuted', {'muted': true}).snapshot;
        }
        expect(visited, mode == PlaybackRepeatMode.off ? [2, 3] : [2, 3, 0, 1]);
        expect(s.playing, false);
        expect(s.tracks.map((e) => e.id), ['a', 'b', 'b', 'c']);
        expect(
          reducePlaybackIntent(s, 'play', {}).snapshot.unavailableRemaining,
          isNull,
        );
      },
    );
  }
  test('in-flight station append cannot extend a no-source pass', () {
    var s = PlaybackQueueSnapshot(
      tracks: [t('a'), t('b')],
      playing: true,
      from: 'station:local/mock',
    );
    s = reducePlaybackIntent(s, 'sourceUnavailable', {
      'index': 0,
      'key': t('a').key,
    }).snapshot;
    s = reducePlaybackIntent(s, 'appendStationBatch', {
      'from': s.from,
      'seed': 'b',
      'tracks': [t('c').toJson()],
    }).snapshot;
    expect(
      reducePlaybackIntent(s, 'sourceUnavailable', {
        'index': 1,
        'key': t('b').key,
      }).snapshot.playing,
      false,
    );
  });

  late Directory dir;
  late Db db;
  late PlaybackSessionService p;
  late String device;
  var serial = 0;
  const user = 1,
      instance = 'test_renderer_instance1',
      other = 'test_renderer_instance2';
  late PlaybackSessionState state;
  String id() => 'authority-test-event-${++serial}';
  Matcher err(String code) =>
      throwsA(isA<PlaybackSessionError>().having((e) => e.code, 'code', code));
  PlaybackSessionState activate([String page = instance]) =>
      p.activateAuthority(
        user,
        device,
        expectedRevision: p.readSession(user).revision,
        seed: {
          'tracks': [t('x').toJson(), t('y').toJson()],
          'volumePercent': 42,
          'muted': false,
        },
        instance: page,
      );
  Map<String, Object?> send(
    String a,
    Map<String, Object?> payload, {
    String? via = instance,
    String? token,
    int? rev,
  }) => p.authorityIntent(
    user,
    deviceId: via == null ? null : device,
    instance: via ?? '',
    expectedRevision: rev ?? p.readSession(user).revision,
    intentId: token ?? id(),
    action: a,
    payload: payload,
  );
  List<PlaybackCommand> poll() => p.claimCommands(
    user,
    device,
    instance: instance,
    authorityVersion: 2,
    controlV1: true,
    controlExtended: true,
    controlAdjacent: true,
  );
  group('authority persistence and delivery', () {
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('webmusic-authority-');
      final cfg = ServerConfig(
        host: '127.0.0.1',
        port: 0,
        dataDir: dir.path,
        musicDir: dir.path,
        musicDirs: [dir.path],
        webDir: dir.path,
        publicUrl: '',
        repoUrl: '',
      );
      await cfg.prepare();
      db = Db.open(cfg);
      db.run(
        "INSERT INTO users(id,name,pw_hash,created_at) VALUES(1,'owner','fixture',0),(2,'other','fixture',0)",
      );
      p = PlaybackSessionService(db);
      device = p.registerDevice(user, name: 'Renderer', platform: 'test').id;
      p.claimPlayback(user, device, instance: instance);
    });
    tearDown(() async {
      db.close();
      await dir.delete(recursive: true);
    });
    test('only active renderer can skip the exact failed selection; duplicates do not skip twice', () {
      expect(activate().toJson()['supportsSourceUnavailable'], true);
      send('play', {});
      final revision = p.readSession(user).revision;
      final failure = {'index': 0, 'key': t('x').key};
      expect(
        () => send('sourceUnavailable', failure, via: null),
        throwsA(isA<PlaybackSessionError>()),
      );
      expect(
        () => send('sourceUnavailable', failure, via: other),
        throwsA(isA<PlaybackSessionError>()),
      );
      expect(
        () => send('sourceUnavailable', {'index': 1, 'key': t('y').key}),
        err('invalid_intent'),
      );
      final event = id();
      send('sourceUnavailable', failure, token: event, rev: revision);
      expect(
        send(
          'sourceUnavailable',
          failure,
          token: event,
          rev: revision,
        )['duplicate'],
        true,
      );
      expect(
        () => send('sourceUnavailable', failure, rev: revision),
        err('revision_conflict'),
      );
      expect(p.readSession(user).snapshot.index, 1);
      send('sourceUnavailable', {'index': 1, 'key': t('y').key});
      expect(p.readSession(user).snapshot.playing, false);
      expect(
        () => send('sourceUnavailable', {'index': 1, 'key': t('y').key}),
        err('invalid_intent'),
      );
    });
    test('legacy encoded resume document beats stale raw spelling', () {
      db.writeState(user, 'doc:player.json', {
        'tracks': [t('old').toJson()],
      });
      db.writeState(user, 'doc%3Aplayer.json', {
        'tracks': [t('recent').toJson()],
      });
      db.run("UPDATE state SET updated_at=1 WHERE key='doc:player.json'");
      expect(activate().snapshot.currentTrack!.id, 'recent');
    });
    test('when resume spellings tie, a tombstone beats either stale queue or the renderer seed', () {
      db.writeState(user, 'doc%3Aplayer.json', {
        'tracks': [t('old').toJson()],
      });
      db.writeState(user, 'doc:player.json', {
        'tracks': [t('removed').toJson()],
      });
      db.deleteState(user, 'doc:player.json');
      db.run('UPDATE state SET updated_at=123 WHERE user_id=?', [user]);
      expect(activate().snapshot.hasQueue, false);
    });
    test('native commands remain FIFO but a direct gesture cancels older pending work', () {
      activate();
      p.enqueueCommand(user, 'next');
      p.enqueueCommand(user, 'prev');
      final first = poll().single;
      expect(first.command, 'next');
      expect(p.readSession(user).snapshot.index, 1);
      expect(
        p.completeCommand(user, device, first.id, instance: instance),
        true,
      );
      final second = poll().single;
      expect(second.command, 'prev');
      expect(p.readSession(user).snapshot.index, 0);
      expect(
        p.completeCommand(user, device, second.id, instance: instance),
        true,
      );
      p.enqueueCommand(user, 'next');
      send('pause', {});
      expect(poll(), isEmpty);
    });

    test('existing V1 queue beats local seed; handover pauses, retains clock and rejects legacy writers', () {
      p.writeSnapshot(
        user,
        device,
        PlaybackQueueSnapshot(tracks: [t('prior')], playing: true),
        expectedRevision: 0,
        instance: instance,
      );
      state = activate();
      expect(state.snapshot.currentTrack!.id, 'prior');
      expect(state.snapshot.playing, false);
      expect(state.authorityVersion, 2);
      send('play', {});
      final rev = p.readSession(user).revision;
      final ack = p.observeAuthority(
        user,
        device,
        instance: instance,
        expectedRevision: rev,
        positionMs: 4100,
        playing: true,
      );
      final beat = p.negotiatedHeartbeat(
        user,
        device,
        instance: instance,
        knownRevision: rev,
      );
      expect(beat['unchanged'], true);
      expect(beat['ownsLease'], true);
      expect(beat.containsKey('snapshot'), false);
      expect(
        p
            .negotiatedHeartbeat(
              user,
              device,
              instance: instance,
              knownRevision: 0,
            )
            .containsKey('snapshot'),
        true,
      );
      expect(ack.containsKey('snapshot'), false);
      p.observeAuthority(
        user,
        device,
        instance: instance,
        expectedRevision: rev,
        positionMs: 3900,
        playing: true,
      );
      expect(p.readSession(user).snapshot.positionMs, 4100);
      expect(p.readSession(user).revision, rev);
      p.releasePlayback(user, device, instance: instance);
      p.claimPlayback(user, device, instance: other);
      expect(
        () => p.writeSnapshot(
          user,
          device,
          const PlaybackQueueSnapshot(),
          instance: other,
          expectedRevision: rev,
        ),
        err('authority_required'),
      );
      final restored = activate(other);
      expect(restored.snapshot.playing, false);
      expect(restored.snapshot.positionMs, 4100);
      expect(() => send('play', {}, via: instance), err('device_not_active'));
    });
    test('duplicate IDs, changed parameters, dropped receipts and stale queued commands cannot replay', () {
      state = activate();
      final token = id();
      final rev = state.revision;
      send('next', {}, token: token, rev: rev);
      expect(p.readSession(user).snapshot.index, 1);
      expect(send('next', {}, token: token, rev: rev)['duplicate'], true);
      expect(
        () => send('prev', {}, token: token, rev: rev),
        err('intent_conflict'),
      );
      p.enqueueCommand(user, 'prev');
      send('pause', {});
      expect(poll(), isEmpty);
      expect(
        () => send('next', {}, token: token, rev: rev),
        err('revision_conflict'),
      );
      expect(() => send('completed', {}, via: null), err('invalid_intent'));
      expect(
        () => send('appendStationBatch', {
          'from': 'station:x/s',
          'seed': 'x',
          'tracks': [],
        }),
        err('invalid_intent'),
      );
    });
    test('same-account remote intent yields one projection, no second reducer or stale receipt', () {
      state = activate();
      final receipt = send('next', {}, via: null);
      final rev = (receipt['session'] as Map)['revision'] as int;
      expect(() => send('play', {}, via: null), err('projection_pending'));
      final command = poll().single;
      expect(command.payload['authorityVersion'], 2);
      expect((command.payload['session'] as Map)['revision'], rev);
      expect(p.readSession(user).snapshot.index, 1);
      expect(poll(), isEmpty);
      send('pause', {});
      expect(
        p.completeCommand(user, device, command.id, instance: instance),
        false,
      );
      expect(
        () => p.authorityIntent(
          2,
          expectedRevision: 0,
          intentId: id(),
          action: 'play',
          payload: {},
        ),
        err('no_active_device'),
      );
    });
    test('MCP granted exact adjacent selection uses reducer and preserves original receipt', () {
      state = activate();
      db.writeState(user, 'mcpConfig', {
        'enabled': true,
        'requireAuth': true,
        'readOnly': false,
      });
      p.setControlGrant(user, db.readStateVersion(user, 'mcpConfig').revision);
      final dest = p.controlTarget(user, extended: true, adjacent: true);
      final token = '${DateTime.now().millisecondsSinceEpoch}-${'a' * 32}';
      p.submitControl(user, {
        'intentId': token,
        'target': dest['target'],
        'action': 'selectNext',
      });
      final c = poll().single;
      expect(c.payload['controlVersion'], 3);
      expect(c.payload['destination'], ['local', 'y', 1]);
      expect(((c.payload['session'] as Map)['snapshot'] as Map)['index'], 1);
      expect(
        p.completeCommand(
          user,
          device,
          c.id,
          instance: instance,
          result: {'controlOutcome': 'accepted_by_player'},
        ),
        true,
      );
      expect(p.controlReceipt(user, token)?['status'], 'accepted_by_player');
      p.setControlGrant(user, null);
      expect(() => p.controlTarget(user), err('control_disabled'));
    });
    test('async station uses one plugin call, original parameters, and CAS after await', () async {
      state = activate();
      final start = id(), blocked = Completer<Map<String, Object?>>();
      final req = {'source': 'local', 'station': 's', 'name': 'Radio'};
      var calls = 0;
      Future<Map<String, Object?>> request(
        String token,
        int rev, [
        Map<String, Object?>? payload,
      ]) => p.startAuthorityStation(
        user,
        deviceId: device,
        instance: instance,
        expectedRevision: rev,
        intentId: token,
        payload: payload ?? req,
        prepareQueue: () {
          calls++;
          return blocked.future;
        },
      );
      final r = state.revision, first = request(start, r);
      await expectLater(request(start, r), err('intent_uncertain'));
      await expectLater(
        request(start, r, {...req, 'station': 't'}),
        err('intent_conflict'),
      );
      blocked.complete({
        'from': 'station:local/s',
        'name': 'Radio',
        'tracks': [t('new').toJson()],
      });
      await first;
      expect((await request(start, r))['duplicate'], true);
      expect(calls, 1);
      final fresh = p.readSession(user).revision;
      final second = request(id(), fresh);
      send('pause', {});
      await expectLater(second, err('revision_conflict'));
      expect(calls, 2);
    });
  });
}
