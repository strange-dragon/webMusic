import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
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
       store = store ?? Store.instance;

  final Api api;
  final Store store;
  final PlaybackQueueSnapshot Function() snapshot;
  final Future<void> Function(Map<String, Object?> command) onCommand;

  static const _heartbeatInterval = Duration(seconds: 10);
  static const _pollInterval = Duration(seconds: 2);
  static const _snapshotDebounce = Duration(seconds: 2);

  String get _devicePath =>
      p.join(supportRoot, '.local', 'playback-device-${store.userId}.txt');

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
  bool _disposed = false;
  bool _refreshing = false;
  bool _polling = false;
  bool _writing = false;
  bool _snapshotDirty = false;
  String? _lastSnapshot;
  Timer? _heartbeatTimer;
  Timer? _pollTimer;
  Timer? _snapshotTimer;

  bool get active => _active;
  String? get deviceId => _deviceId;

  Future<void> start() async {
    if (_disposed || !api.signedIn || store.userId <= 0) return;
    await _refreshLease();
    _heartbeatTimer = Timer.periodic(
      _heartbeatInterval,
      (_) => _refreshLease(),
    );
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollCommands());
    if (_active) scheduleSnapshot();
  }

  Future<void> _ensureDevice() async {
    if (_deviceId != null) return;
    final saved = readLocalDoc(_devicePath);
    if (saved.isNotEmpty) {
      final devices = await api.playbackDevices();
      if (devices.any((d) => d['id'] == saved)) {
        _deviceId = saved;
        return;
      }
      deleteLocalDoc(_devicePath);
    }
    final device = await api.registerPlaybackDevice(
      name: _deviceName,
      platform: _devicePlatform,
    );
    final id = device['id'];
    if (id is! String || id.isEmpty) {
      throw ApiException(0, '注册播放设备失败：响应缺少设备 ID');
    }
    _deviceId = id;
    writeLocalDoc(_devicePath, id);
  }

  Future<void> _refreshLease() async {
    if (_disposed || _refreshing || !api.signedIn) return;
    _refreshing = true;
    try {
      await _ensureDevice();
      final id = _deviceId!;
      final session = await api.heartbeatPlaybackDevice(id);
      final activeId = session['activeDeviceId'];
      final lease = (session['leaseExpiresAt'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (activeId == id && lease > now) {
        final wasActive = _active;
        _active = true;
        _revision = (session['revision'] as num?)?.toInt() ?? _revision;
        if (!wasActive) {
          _lastSnapshot = null;
          scheduleSnapshot();
        }
        return;
      }

      _active = false;
      if (activeId == null || lease <= now) {
        final claimed = await api.claimPlaybackDevice(id);
        _active = claimed['activeDeviceId'] == id;
        _revision = (claimed['revision'] as num?)?.toInt() ?? _revision;
        if (_active) {
          _lastSnapshot = null;
          scheduleSnapshot();
        }
      }
    } on ApiException catch (e) {
      if (e.status == 404) {
        _deviceId = null;
        deleteLocalDoc(_devicePath);
      }
      // Playback sync is best-effort. It must never block local playback.
      _active = false;
    } catch (_) {
      _active = false;
    } finally {
      _refreshing = false;
    }
  }

  void scheduleSnapshot() {
    _snapshotDirty = true;
    if (_disposed || !_active || (_snapshotTimer?.isActive ?? false)) return;
    _snapshotTimer = Timer(_snapshotDebounce, _writeSnapshot);
  }

  Future<void> _writeSnapshot() async {
    if (_disposed || !_active || _writing || _deviceId == null) return;
    _writing = true;
    _snapshotDirty = false;
    try {
      final value = snapshot();
      final encoded = jsonEncode(value.toJson());
      if (encoded == _lastSnapshot) return;
      try {
        final session = await api.updatePlaybackSession(
          deviceId: _deviceId!,
          expectedRevision: _revision,
          snapshot: value,
        );
        _revision = (session['revision'] as num?)?.toInt() ?? _revision + 1;
        _lastSnapshot = encoded;
      } on ApiException catch (e) {
        if (e.status != 409) rethrow;
        final latest = await api.playbackSession();
        if (latest['activeDeviceId'] != _deviceId) {
          _active = false;
          return;
        }
        _revision = (latest['revision'] as num?)?.toInt() ?? _revision;
        final retry = await api.updatePlaybackSession(
          deviceId: _deviceId!,
          expectedRevision: _revision,
          snapshot: value,
        );
        _revision = (retry['revision'] as num?)?.toInt() ?? _revision + 1;
        _lastSnapshot = encoded;
      }
    } catch (_) {
      // The next state change / heartbeat retries the snapshot.
    } finally {
      _writing = false;
      if (_snapshotDirty) scheduleSnapshot();
    }
  }

  Future<void> _pollCommands() async {
    if (_disposed || !_active || _polling || _deviceId == null) return;
    _polling = true;
    try {
      final commands = await api.pollPlaybackCommands(_deviceId!);
      for (final command in commands) {
        if (_disposed || !_active) break;
        final id = command['id'];
        if (id is! String || id.isEmpty) continue;
        Map<String, Object?> result;
        try {
          await onCommand(command);
          result = const {'ok': true};
          scheduleSnapshot();
        } catch (e) {
          result = {'ok': false, 'error': '$e'};
        }
        try {
          await api.completePlaybackCommand(
            _deviceId!,
            id,
            result: result,
          );
        } on ApiException catch (e) {
          if (e.status == 409) _active = false;
        }
      }
    } catch (e) {
      if (e is ApiException && e.status == 409) _active = false;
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
    if (_active && id != null && api.signedIn) {
      try {
        await api.releasePlaybackDevice(id);
      } catch (_) {}
    }
    _active = false;
  }
}
