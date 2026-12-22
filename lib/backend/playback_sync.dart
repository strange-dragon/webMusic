import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:path/path.dart' as p;

import 'api.dart';
import 'store.dart';
import 'vfs.dart';

import 'package:ypm_core/ypm_core.dart';

/// Background adapter between the original Web AppState and the shared
/// device/session API. It never owns audio playback or UI state.
class PlaybackSyncService {
  PlaybackSyncService({
    required this.snapshot,
    required this.onCommand,
    Api? api,
    Store? store,
  }) : api = api ?? Api.instance,
       store = store ?? Store.instance {
    _account = this.store.userId;
    _sessionVersion = this.api.sessionVersion;
  }

  final Api api;
  final Store store;
  final PlaybackQueueSnapshot Function() snapshot;
  final Future<void> Function(Map<String, Object?> command) onCommand;

  static const _heartbeatInterval = Duration(seconds: 10);
  static const _pollInterval = Duration(seconds: 2);
  static const _snapshotDebounce = Duration(seconds: 2);

  late final int _account;
  late final int _sessionVersion;
  String _instance = _randomId();

  static String _randomId() {
    final random = Random.secure();
    return base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
  }

  String get _devicePath =>
      p.join(supportRoot, '.local', 'playback-device-$_account.txt');

  bool get _sameAccount =>
      api.user?.id == _account &&
      api.sessionVersion == _sessionVersion &&
      store.userId == _account;
  bool get _alive => !_disposed && _sameAccount;

  String get _devicePlatform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'unknown',
    };
  }

  String get _deviceName => switch (_devicePlatform) {
    'web' => 'Web player',
    'android' => 'Android player',
    'ios' => 'iPhone / iPad player',
    'macos' => 'macOS player',
    'windows' => 'Windows player',
    'linux' => 'Linux player',
    _ => 'Music player',
  };

  String? _deviceId;
  int _revision = 0;
  bool _active = false;
  bool _mayPersistQueue = false;
  int _leaseGeneration = 0;
  bool _disposed = false;
  bool _refreshing = false;
  bool _polling = false;
  bool _writing = false;
  bool _snapshotDirty = false;
  String? _lastSnapshot;
  Timer? _heartbeatTimer;
  Timer? _pollTimer;
  Timer? _snapshotTimer;

  bool get active => _active && _alive;
  bool get mayPersistQueue => _mayPersistQueue && store.userId == _account;
  String? get deviceId => _deviceId;
  ({String device, String instance})? get stateAuthority =>
      active && _deviceId != null
      ? (device: _deviceId!, instance: _instance)
      : null;

  Future<void> start() async {
    if (!_alive) return;
    await _refreshLease();
    if (!_alive) return;
    _heartbeatTimer = Timer.periodic(
      _heartbeatInterval,
      (_) => _refreshLease(),
    );
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollCommands());
  }

  String _registrationKey() {
    const key = 'playback-registration';
    final existing = store.readLocal(key);
    if (existing != null) return existing;
    final created = _randomId();
    store.writeLocal(key, created);
    return store.readLocal(key) ?? created;
  }

  Future<void> _ensureDevice() async {
    if (_deviceId != null || !_alive) return;
    final saved = readLocalDoc(_devicePath);
    if (saved.isNotEmpty) {
      final devices = await api.playbackDevices(account: _account);
      if (!_alive) return;
      if (devices.any((d) => d['id'] == saved)) {
        _deviceId = saved;
        return;
      }
      if (readLocalDoc(_devicePath) == saved) deleteLocalDoc(_devicePath);
    }
    final device = await api.registerPlaybackDevice(
      name: _deviceName,
      platform: _devicePlatform,
      registrationKey: _registrationKey(),
      account: _account,
    );
    if (!_alive) return;
    final id = device['id'];
    if (id is! String || id.isEmpty) {
      throw ApiException(0, '注册播放设备失败：响应缺少设备 ID');
    }
    _deviceId = id;
    writeLocalDoc(_devicePath, id);
  }

  void _setActive(bool owns, {bool offline = false}) {
    if (owns != _active) _leaseGeneration++;
    _active = owns;
    // A previously active offline page can keep its queue locally. A confirmed
    // passive page cannot mirror its competing queue to the shared account.
    if (!offline) _mayPersistQueue = owns;
    if (owns) unawaited(store.flush());
  }

  void _readLease(Map<String, Object?> session) {
    final owns = session['ownsLease'] == true;
    final wasActive = _active;
    _setActive(owns);
    final revision = (session['revision'] as num?)?.toInt() ?? 0;
    _revision = wasActive && owns ? max(revision, _revision) : revision;
    if (!owns) {
      _snapshotDirty = false;
    } else if (!wasActive) {
      // Acquiring an existing lease must not publish a passive page's queue
      // merely because it appeared in the background. Wait for a new change.
      _lastSnapshot = revision == 0 ? null : jsonEncode(snapshot().toJson());
      if (revision == 0) scheduleSnapshot();
    } else if (_snapshotDirty) {
      scheduleSnapshot();
    }
  }

  Future<void> _refreshLease() async {
    if (!_alive || _refreshing) return;
    _refreshing = true;
    try {
      await _ensureDevice();
      final id = _deviceId;
      if (!_alive || id == null) return;
      final session = await api.heartbeatPlaybackDevice(
        id,
        instance: _instance,
        account: _account,
      );
      if (!_alive) return;
      final expiry = (session['leaseExpiresAt'] as num?)?.toInt() ?? 0;
      if (session['activeDeviceId'] == null ||
          expiry <= DateTime.now().millisecondsSinceEpoch) {
        _setActive(false, offline: true);
        // New lease generation, even when this very page reacquires later.
        _instance = _randomId();
        final claim = await api.claimPlaybackDevice(
          id,
          instance: _instance,
          account: _account,
        );
        if (_alive) _readLease(claim);
      } else {
        _readLease(session);
      }
    } on ApiException catch (error) {
      if (!_alive) return;
      if (error.status == 404) {
        final id = _deviceId;
        _deviceId = null;
        if (readLocalDoc(_devicePath) == id) deleteLocalDoc(_devicePath);
      }
      _setActive(false, offline: error.status == 0);
    } catch (_) {
      if (_alive) _setActive(false, offline: true);
    } finally {
      _refreshing = false;
    }
  }

  void scheduleSnapshot() {
    if (!active) return;
    _snapshotDirty = true;
    if (_snapshotTimer?.isActive ?? false) return;
    _snapshotTimer = Timer(_snapshotDebounce, _writeSnapshot);
  }

  Future<void> _writeSnapshot() async {
    final id = _deviceId;
    if (!active || _writing || id == null) return;
    _writing = true;
    _snapshotDirty = false;
    final generation = _leaseGeneration;
    final value = snapshot();
    final encoded = jsonEncode(value.toJson());
    try {
      if (encoded == _lastSnapshot) return;
      final session = await api.updatePlaybackSession(
        deviceId: id,
        expectedRevision: _revision,
        snapshot: value,
        instance: _instance,
        account: _account,
      );
      if (!active || generation != _leaseGeneration) return;
      _revision = max(_revision, (session['revision'] as num?)?.toInt() ?? 0);
      _lastSnapshot = encoded;
    } on ApiException catch (error) {
      if (!_alive || generation != _leaseGeneration) return;
      if (error.status == 409 && error.code == 'revision_conflict') {
        // The next heartbeat learns the revision; do not retry this stale value.
        _lastSnapshot = encoded;
      } else if (error.status == 409 || error.status == 404) {
        _setActive(false);
      } else if (error.status == 0) {
        _snapshotDirty = true;
      }
    } finally {
      _writing = false;
      if (_snapshotDirty && active) scheduleSnapshot();
    }
  }

  Future<void> _pollCommands() async {
    final device = _deviceId;
    if (!active || _polling || device == null) return;
    _polling = true;
    final generation = _leaseGeneration;
    try {
      final commands = await api.pollPlaybackCommands(
        device,
        instance: _instance,
        account: _account,
      );
      for (final command in commands) {
        if (!active || generation != _leaseGeneration) break;
        final id = command['id'];
        if (id is! String || id.isEmpty) continue;
        final payload = command['payload'];
        final v1 = payload is Map && {1, 2, 3}.contains(payload['controlVersion']);
        Map<String, Object?> result;
        try {
          await onCommand(command);
          result = v1
              ? const {'controlOutcome': 'accepted_by_player'}
              : const {'ok': true};
          scheduleSnapshot();
        } catch (e) {
          result = v1
              ? {
                  'controlOutcome': e is PlaybackControlRejected
                      ? 'rejected'
                      : 'unknown',
                }
              : {'ok': false, 'error': '$e'};
        }
        if (!active || generation != _leaseGeneration) break;
        await api.completePlaybackCommand(
          device,
          id,
          result: result,
          instance: _instance,
          account: _account,
        );
      }
    } catch (e) {
      if (_alive &&
          generation == _leaseGeneration &&
          e is ApiException &&
          e.status == 409) {
        _setActive(false);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _heartbeatTimer?.cancel();
    _pollTimer?.cancel();
    _snapshotTimer?.cancel();
    final id = _deviceId;
    if (_active && id != null && _sameAccount) {
      try {
        await api.releasePlaybackDevice(
          id,
          instance: _instance,
          account: _account,
        );
      } catch (_) {}
    }
    _setActive(false);
  }
}
