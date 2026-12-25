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

/// Orders every lease, intent, poll and observation from this renderer. Only
/// explicit protocol negotiation enables the legacy browser-side queue. Once
/// V2 is in use an ambiguous response never retries as a legacy mutation.
class PlaybackSyncService {
  PlaybackSyncService({
    required this.snapshot,
    required this.onCommand,
    required this.onProjection,
    required this.onLeaseLost,
    required this.onUnavailable,
    required this.observation,
    required this.outputSettings,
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

  final void Function(
    PlaybackQueueSnapshot value,
    Map<String, Object?> raw,
    Map<String, Object?> transition,
  )
  onProjection;
  final void Function() onLeaseLost;
  final void Function() onUnavailable;
  final ({int positionMs, bool playing})? Function() observation;
  final Map<String, Object?> Function() outputSettings;

  bool _legacy = false, _knownV2 = false, _negotiated = false;
  bool _needsRead = false;
  int? _rendered;
  Map<String, Object?>? _queuedVolume;
  bool _pollQueued = false, _heartbeatQueued = false;
  Timer? _expiry;
  int _expiresAt = 0;
  Future<void> _tail = Future<void>.value();
  ({int positionMs, bool playing})? _lastObserved;

  bool get authoritative => _knownV2;
  bool supportsSourceUnavailable = false;
  int? get renderedRevision => _rendered;
  int get generation => _leaseGeneration;
  Future<void> _serial(Future<void> Function() run) {
    final result = _tail.then((_) async {
      if (_alive) await run();
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  bool _leaseMatches(int generation) =>
      active &&
      generation == _leaseGeneration &&
      _expiresAt > DateTime.now().millisecondsSinceEpoch;

  void _accept(
    Object? value,
    Map<String, Object?> transition, {
    required int generation,
    bool activate = false,
    bool observe = false,
  }) {
    if (!_leaseMatches(generation) ||
        value is! Map ||
        value['activeDeviceId'] != _deviceId ||
        value['authorityVersion'] != 2 ||
        value['revision'] is! int) {
      throw const PlaybackControlRejected();
    }
    final revision = value['revision'] as int;
    if (revision < _revision) throw const PlaybackControlRejected();
    if (observe) {
      // Observation is not a decision. Compact acknowledgements must not
      // advance the renderer or allow a delayed observation to switch tracks.
      if (revision != _revision || value['ownsLease'] != true) {
        throw const PlaybackControlRejected();
      }
      return;
    }
    if (value['snapshot'] is! Map) throw const PlaybackControlRejected();
    final raw = (value['snapshot'] as Map).cast<String, Object?>();
    _revision = revision;
    supportsSourceUnavailable = value['supportsSourceUnavailable'] == true;
    _knownV2 = _negotiated = true;
    _needsRead = false;
    if (!activate && _rendered == revision && transition['recover'] != true) {
      return;
    }
    final state = PlaybackQueueSnapshot.fromJson(raw);
    _lastObserved = null;
    store.adoptPlaybackProjection(_account, state.toPlayerDocument());
    onProjection(state, raw, {
      ...transition,
      'nextIndex': value['nextIndex'],
      if (activate) 'activate': true,
    });
    _rendered = revision;
  }

  /// False means the caller can use its pre-V2 implementation immediately.
  /// During first contact we wait for negotiation; the only deferred local
  /// fallback is a positively identified older server, before sending intent.
  bool submit(
    String action,
    Map<String, Object?> payload, {
    required void Function() legacy,
    bool Function()? stillValid,
    bool station = false,
    void Function()? onSettled,
    Map<String, Object?> Function()? buildPayload,
  }) {
    if (_legacy && active && _alive) return false;
    final enteredGeneration = active ? _leaseGeneration : null;
    // Keep slider drag traffic bounded without crossing another semantic
    // action (relative volume buttons in particular must not coalesce).
    Map<String, Object?>? slider;
    if (action == 'setVolume' && buildPayload == null && active && _knownV2) {
      final pending = _queuedVolume;
      if (pending != null) {
        pending.addAll(payload);
        return true;
      }
      slider = _queuedVolume = Map.of(payload);
    } else {
      _queuedVolume = null;
    }
    final intentId = _randomId();
    unawaited(
      _serial(() async {
        if (slider != null && identical(slider, _queuedVolume)) {
          _queuedVolume = null;
        }
        if (_needsRead) await _refreshLease();
        if (!active ||
            !_negotiated ||
            (enteredGeneration != null &&
                enteredGeneration != _leaseGeneration) ||
            !_leaseMatches(_leaseGeneration)) {
          onUnavailable();
          return;
        }
        if (stillValid != null && !stillValid()) return;
        if (_legacy) {
          legacy();
          return;
        }
        final generation = _leaseGeneration;
        try {
          final reply = await api.playbackAuthority(
            station ? 'station' : 'intent',
            deviceId: _deviceId!,
            instance: _instance,
            account: _account,
            expectedRevision: _revision,
            body: station
                ? payload
                : {
                    'intentId': intentId,
                    'action': action,
                    'payload': buildPayload?.call() ?? slider ?? payload,
                  },
          );
          final transition = reply['transition'];
          _accept(reply['session'], {
            'action': action,
            if (transition is Map) ...transition.cast<String, Object?>(),
          }, generation: generation);
        } catch (_) {
          if (!_alive || generation != _leaseGeneration) return;
          _needsRead = true;
          onUnavailable();
          // Re-read server state instead of executing/replaying the request.
          await _refreshLease();
        }
      }).whenComplete(() => onSettled?.call()),
    );
    return true;
  }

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
  bool get mayPersistQueue => _legacy && _mayPersistQueue && _sameAccount;
  String? get deviceId => _deviceId;
  ({String device, String instance})? get stateAuthority =>
      _legacy && active && _deviceId != null
      ? (device: _deviceId!, instance: _instance)
      : null;

  Future<void> start() async {
    if (!_alive) return;
    await _serial(_refreshLease);
    if (!_alive) return;
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (!_heartbeatQueued) {
        _heartbeatQueued = true;
        unawaited(
          _serial(_refreshLease).whenComplete(() => _heartbeatQueued = false),
        );
      }
    });
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (!_pollQueued && active) {
        _pollQueued = true;
        unawaited(
          _serial(_pollCommands).whenComplete(() => _pollQueued = false),
        );
      }
    });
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
    if (owns != _active) {
      _rendered = null;
      _queuedVolume = null;
      _leaseGeneration++;
      _negotiated = false;
      _lastObserved = null;
      if (!owns && _knownV2 && _alive) onLeaseLost();
    }
    if (!owns) _expiry?.cancel();
    _active = owns;
    // A previously active offline page can keep its queue locally. A confirmed
    // passive page cannot mirror its competing queue to the shared account.
    if (!offline) _mayPersistQueue = owns;
    if (owns && _legacy) unawaited(store.flush());
  }

  Future<void> _readLease(Map<String, Object?> session) async {
    final owns =
        session['ownsLease'] == true && session['activeDeviceId'] == _deviceId;
    final wasActive = _active;
    _setActive(owns);
    if (!owns) {
      _snapshotDirty = false;
      return;
    }
    _expiresAt = (session['leaseExpiresAt'] as num?)?.toInt() ?? 0;
    _expiry?.cancel();
    _expiry = Timer(
      Duration(
        milliseconds: max(
          0,
          _expiresAt - DateTime.now().millisecondsSinceEpoch,
        ),
      ),
      () => _setActive(false),
    );
    final revision = (session['revision'] as num?)?.toInt() ?? 0;
    final generation = _leaseGeneration;
    if (!_legacy && !_negotiated) {
      _revision = revision;
      try {
        final reply = await api.playbackAuthority(
          'activate',
          deviceId: _deviceId!,
          instance: _instance,
          account: _account,
          expectedRevision: revision,
          body: {
            'snapshot': {
              if (revision == 0) ...snapshot().toJson(),
              ...outputSettings(),
              'playing': false,
            },
          },
        );
        _accept(
          reply['session'],
          const {},
          generation: generation,
          activate: true,
        );
        final restored = reply['session'];
        if (restored is Map &&
            restored['snapshot'] is Map &&
            (restored['snapshot'] as Map)['playing'] == true) {
          // If this page briefly lost the connection, it intentionally stopped
          // audio. Reconcile desired state too before accepting a new gesture.
          final paused = await api.playbackAuthority(
            'intent',
            deviceId: _deviceId!,
            instance: _instance,
            account: _account,
            expectedRevision: _revision,
            body: {
              'intentId': _randomId(),
              'action': 'pause',
              'payload': const {},
            },
          );
          _accept(
            paused['session'],
            const {},
            generation: generation,
            activate: true,
          );
        }
        return;
      } on ApiException catch (e) {
        if (!_leaseMatches(generation)) return;
        if (_knownV2 ||
            !(e.status == 405 ||
                (e.status == 404 &&
                    (e.code == null || e.code == 'not_found')))) {
          rethrow;
        }
        _legacy = true;
      }
    } else if (_knownV2) {
      if (_needsRead) {
        _accept(session, const {'recover': true}, generation: generation);
      }
      return;
    }
    _negotiated = true;
    _revision = wasActive ? max(revision, _revision) : revision;
    if (!wasActive) {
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
        knownRevision: _knownV2 && _negotiated && !_needsRead
            ? _revision
            : null,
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
        if (_alive) await _readLease(claim);
      } else {
        await _readLease(session);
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
    if (!active || !_negotiated) return;
    _snapshotDirty = true;
    if (_snapshotTimer?.isActive ?? false) return;
    _snapshotTimer = Timer(
      _snapshotDebounce,
      () => unawaited(_serial(_writeSnapshot)),
    );
  }

  Future<void> _writeSnapshot() async {
    final id = _deviceId;
    if (!active || _writing || id == null) return;
    _writing = true;
    _snapshotDirty = false;
    final generation = _leaseGeneration;
    if (_knownV2) {
      try {
        final observed = observation();
        if (observed == null ||
            observed == _lastObserved ||
            _needsRead ||
            !_leaseMatches(generation)) {
          return;
        }
        final reply = await api.playbackAuthority(
          'observe',
          deviceId: id,
          instance: _instance,
          account: _account,
          expectedRevision: _revision,
          body: {
            'positionMs': observed.positionMs,
            'playing': observed.playing,
          },
        );
        _accept(
          reply['session'],
          const {},
          generation: generation,
          observe: true,
        );
        _lastObserved = observed;
      } catch (_) {
        // A remote command may have advanced the revision: poll it rather
        // than applying a heartbeat snapshot without its delivery semantics.
        _lastObserved = null;
      } finally {
        _writing = false;
        if (_snapshotDirty && active) scheduleSnapshot();
      }
      return;
    }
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
    if (!active || !_negotiated || _needsRead || _polling || device == null) {
      return;
    }
    _polling = true;
    final generation = _leaseGeneration;
    try {
      final commands = await api.pollPlaybackCommands(
        device,
        authority: _knownV2,
        instance: _instance,
        account: _account,
      );
      for (final command in commands) {
        if (!active || generation != _leaseGeneration) break;
        final id = command['id'];
        if (id is! String || id.isEmpty) continue;
        final payload = command['payload'];
        final v1 =
            payload is Map && {1, 2, 3}.contains(payload['controlVersion']);
        Map<String, Object?> result;
        try {
          if (_knownV2) {
            if (payload is! Map ||
                payload['authorityVersion'] != 2 ||
                payload['transition'] is! Map) {
              throw const PlaybackControlRejected();
            }
            final deadline = command['_controlDeadlineTick'];
            if (deadline is! int || Api.controlTick >= deadline) {
              throw const PlaybackControlRejected();
            }
            _accept(payload['session'], {
              'action': command['command'],
              ...(payload['transition'] as Map).cast<String, Object?>(),
            }, generation: generation);
          } else {
            await onCommand(command);
          }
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
    _expiry?.cancel();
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
