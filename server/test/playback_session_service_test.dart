import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  late Directory temp;
  late Db db;
  late PlaybackSessionService playback;
  late int userId;
  late int otherUserId;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic_playback_session_');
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
    final auth = Auth(db);
    userId = auth.createUser('playback-user', 'playback-user-password').id;
    otherUserId = auth.createUser('playback-other', 'playback-other-password').id;
    playback = PlaybackSessionService(db);
  });

  tearDown(() async {
    db.close();
    await temp.delete(recursive: true);
  });

  test('devices and playback leases are isolated by account', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    expect(playback.listDevices(userId), hasLength(1));
    expect(playback.listDevices(otherUserId), isEmpty);

    final session = playback.claimPlayback(userId, device.id);
    expect(session.activeDeviceId, device.id);
    expect(session.leaseExpiresAt, greaterThan(0));

    expect(
      () => playback.heartbeat(otherUserId, device.id),
      throwsA(isA<PlaybackSessionError>()),
    );
  });

  test('active device lease prevents silent takeover and supports explicit handoff', () {
    final first = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    final second = playback.registerDevice(
      userId,
      name: 'Phone',
      platform: 'android',
    );
    playback.claimPlayback(userId, first.id);

    expect(
      () => playback.claimPlayback(userId, second.id),
      throwsA(
        isA<PlaybackSessionError>().having(
          (e) => e.code,
          'code',
          'device_in_use',
        ),
      ),
    );

    final taken = playback.claimPlayback(userId, second.id, takeover: true);
    expect(taken.activeDeviceId, second.id);
  });

  test('snapshot writes require the active device and optimistic revision', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    playback.claimPlayback(userId, device.id);
    const snapshot = PlaybackQueueSnapshot(
      tracks: [Track(id: 'track-1', source: 'source-a', name: 'Track')],
      positionMs: 12345,
      playing: true,
    );

    final saved = playback.writeSnapshot(
      userId,
      device.id,
      snapshot,
      expectedRevision: 0,
    );
    expect(saved.revision, 1);
    expect(saved.snapshot.positionMs, 12345);
    expect(saved.snapshot.playing, isTrue);

    expect(
      () => playback.writeSnapshot(
        userId,
        device.id,
        snapshot,
        expectedRevision: 0,
      ),
      throwsA(
        isA<PlaybackSessionError>().having(
          (e) => e.code,
          'code',
          'revision_conflict',
        ),
      ),
    );
  });

  test('remote commands are delivered only to the active device and acknowledged', () {
    final first = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    final second = playback.registerDevice(
      userId,
      name: 'Phone',
      platform: 'android',
    );
    playback.claimPlayback(userId, first.id);
    final command = playback.enqueueCommand(
      userId,
      'seekTo',
      payload: {'positionMs': 90000},
    );

    expect(
      () => playback.claimCommands(userId, second.id),
      throwsA(isA<PlaybackSessionError>()),
    );
    final received = playback.claimCommands(userId, first.id);
    expect(received, hasLength(1));
    expect(received.single.id, command.id);
    expect(received.single.payload['positionMs'], 90000);
    expect(
      () => playback.completeCommand(userId, second.id, command.id),
      throwsA(isA<PlaybackSessionError>()),
    );
    expect(
      playback.completeCommand(userId, first.id, command.id),
      isTrue,
    );
  });

  test('revoking an active device clears its lease and queued commands', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    playback.claimPlayback(userId, device.id);
    playback.enqueueCommand(userId, 'pause');

    expect(playback.revokeDevice(userId, device.id), isTrue);
    expect(playback.readSession(userId).activeDeviceId, isNull);
    expect(playback.listDevices(userId), isEmpty);
  });

  test(
    'legacy stored state and a tokenless playback lease survive migration',
    () {
      const key = 'doc:prefs.json';
      db.writeState(userId, key, {'volume': 17});
      final old = playback.registerDevice(
        userId,
        name: 'Old client',
        platform: 'android',
      );
      playback.claimPlayback(userId, old.id);
      final command = playback.enqueueCommand(userId, 'next');
      expect(playback.claimCommands(userId, old.id).single.id, command.id);

      // Recreate the exact earlier column layout around existing real records.
      db.run('DROP INDEX playback_devices_registration');
      db.run('ALTER TABLE playback_devices DROP COLUMN registration_key');
      db.run('ALTER TABLE playback_sessions DROP COLUMN lease_instance');
      db.run('ALTER TABLE playback_commands DROP COLUMN target_instance');
      db.run('ALTER TABLE state DROP COLUMN deleted');
      db.run('ALTER TABLE state DROP COLUMN revision');
      final config = db.config;
      db.close();
      db = Db.open(config);
      playback = PlaybackSessionService(db);

      final restored = db.readStateVersion(userId, key);
      expect(restored.present, isTrue);
      expect(restored.revision, 1);
      expect(restored.value, {'volume': 17});
      expect(playback.ownsLease(userId, old.id, ''), isTrue);
      expect(playback.completeCommand(userId, old.id, command.id), isTrue);
    },
  );
}
