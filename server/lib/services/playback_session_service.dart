import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ypm_core/ypm_core.dart';

import '../src/db.dart';

part 'playback_control_v1.dart';
part 'playback_authority_service.dart';

class PlaybackSessionError implements Exception {
  const PlaybackSessionError(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

class PlaybackDevice {
  const PlaybackDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.createdAt,
    required this.lastSeenAt,
  });

  final String id;
  final String name;
  final String platform;
  final int createdAt;
  final int lastSeenAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'platform': platform,
    'createdAt': createdAt,
    'lastSeenAt': lastSeenAt,
  };

  factory PlaybackDevice.fromRow(dynamic row) => PlaybackDevice(
    id: row['id'] as String,
    name: row['name'] as String,
    platform: row['platform'] as String,
    createdAt: row['created_at'] as int,
    lastSeenAt: row['last_seen_at'] as int,
  );
}

class PlaybackSessionState {
  const PlaybackSessionState({
    required this.activeDeviceId,
    required this.leaseExpiresAt,
    required this.revision,
    required this.updatedAt,
    required this.snapshot,
    this.authorityVersion = 1,
    this.observedPlaying,
  });

  final String? activeDeviceId;
  final int leaseExpiresAt;
  final int revision;
  final int updatedAt;
  final PlaybackQueueSnapshot snapshot;
  final int authorityVersion;
  final bool? observedPlaying;

  Map<String, Object?> toJson() => {
    'activeDeviceId': activeDeviceId,
    'leaseExpiresAt': leaseExpiresAt,
    'revision': revision,
    'updatedAt': updatedAt,
    'snapshot': snapshot.toJson(),
    'authorityVersion': authorityVersion,
    if (authorityVersion == 2) 'supportsSourceUnavailable': true,
    if (authorityVersion == 2)
      'nextIndex':
          snapshot.repeat == PlaybackRepeatMode.one ||
              snapshot.tracks.length < 2
          ? null
          : snapshot.index + 1 < snapshot.tracks.length
          ? snapshot.index + 1
          : snapshot.repeat == PlaybackRepeatMode.all
          ? 0
          : null,
    if (observedPlaying != null) 'observedPlaying': observedPlaying,
  };
}

class PlaybackCommand {
  const PlaybackCommand({
    required this.id,
    required this.command,
    required this.payload,
    required this.createdAt,
    required this.expiresAt,
  });

  final String id;
  final String command;
  final Map<String, Object?> payload;
  final int createdAt;
  final int expiresAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'command': command,
    'payload': payload,
    'createdAt': createdAt,
    'expiresAt': expiresAt,
  };
}

/// Server-side device ownership, playback lease, snapshot revision and command
/// queue. It does not execute audio; the active device applies commands through
/// its existing AppState / PlaybackEngine adapter.
class PlaybackSessionService {
  PlaybackSessionService(
    this.db, {
    this.leaseDuration = const Duration(seconds: 30),
    this.commandTtl = const Duration(seconds: 30),
  });

  final Db db;
  final Duration leaseDuration;
  final Duration commandTtl;
  final Random _random = Random.secure();

  static const supportedCommands = {
    'play',
    'pause',
    'togglePlay',
    'next',
    'prev',
    'seekTo',
    'playTrack',
    'playQueueAt',
    'addNext',
    'addToQueue',
    'removeQueueAt',
    'clearQueue',
    'setShuffle',
    'setRepeat',
  };

  int _now() => DateTime.now().millisecondsSinceEpoch;

  static bool validInstance(String id) =>
      RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(id);

  String _id() {
    final bytes = List<int>.generate(24, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  PlaybackDevice registerDevice(
    int userId, {
    required String name,
    required String platform,
    String? registrationKey,
  }) {
    final cleanName = name.trim();
    final cleanPlatform = platform.trim();
    if (cleanName.isEmpty || cleanName.length > 64) {
      throw const PlaybackSessionError(
        'invalid_device_name',
        '设备名称长度必须为 1–64 个字符',
      );
    }
    if (cleanPlatform.isEmpty || cleanPlatform.length > 32) {
      throw const PlaybackSessionError(
        'invalid_platform',
        '设备平台标识长度必须为 1–32 个字符',
      );
    }
    if (registrationKey != null) {
      if (!validInstance(registrationKey)) {
        throw const PlaybackSessionError(
          'invalid_registration_key',
          '无效的设备注册标识',
        );
      }
      final existing = db.query(
        'SELECT * FROM playback_devices WHERE user_id = ? AND registration_key = ?',
        [userId, registrationKey],
      );
      if (existing.isNotEmpty) return PlaybackDevice.fromRow(existing.first);
    }
    final now = _now();
    final device = PlaybackDevice(
      id: _id(),
      name: cleanName,
      platform: cleanPlatform,
      createdAt: now,
      lastSeenAt: now,
    );
    db.run(
      'INSERT INTO playback_devices(id,user_id,name,platform,created_at,last_seen_at,registration_key) '
      'VALUES(?,?,?,?,?,?,?)',
      [
        device.id,
        userId,
        device.name,
        device.platform,
        now,
        now,
        registrationKey,
      ],
    );
    return device;
  }

  List<PlaybackDevice> listDevices(int userId) => [
    for (final row in db.query(
      'SELECT * FROM playback_devices WHERE user_id = ? ORDER BY last_seen_at DESC',
      [userId],
    ))
      PlaybackDevice.fromRow(row),
  ];

  bool revokeDevice(int userId, String deviceId) {
    final rows = db.query(
      'SELECT id FROM playback_devices WHERE id = ? AND user_id = ?',
      [deviceId, userId],
    );
    if (rows.isEmpty) return false;
    db.run('DELETE FROM playback_devices WHERE id = ? AND user_id = ?', [
      deviceId,
      userId,
    ]);
    return true;
  }

  void _requireDevice(int userId, String deviceId) {
    if (db.query(
      'SELECT id FROM playback_devices WHERE id = ? AND user_id = ?',
      [deviceId, userId],
    ).isEmpty) {
      throw const PlaybackSessionError('device_not_found', '设备不存在或已撤销');
    }
  }

  PlaybackSessionState readSession(int userId) {
    final rows = db.query(
      'SELECT s.*,c.position_ms AS clock_position,c.observed_playing FROM playback_sessions s LEFT JOIN playback_authority_clock c ON c.user_id=s.user_id AND c.revision=s.revision WHERE s.user_id = ?',
      [userId],
    );
    if (rows.isEmpty) {
      return PlaybackSessionState(
        activeDeviceId: null,
        leaseExpiresAt: 0,
        revision: 0,
        updatedAt: 0,
        snapshot: const PlaybackQueueSnapshot(),
      );
    }
    final row = rows.first;
    PlaybackQueueSnapshot snapshot;
    try {
      final decoded = jsonDecode(row['snapshot_json'] as String);
      if (decoded is Map && row['clock_position'] != null)
        decoded['positionMs'] = row['clock_position'];
      snapshot = decoded is Map
          ? PlaybackQueueSnapshot.fromJson(decoded.cast<String, Object?>())
          : const PlaybackQueueSnapshot();
    } catch (_) {
      snapshot = const PlaybackQueueSnapshot();
    }
    return PlaybackSessionState(
      activeDeviceId: row['active_device_id'] as String?,
      leaseExpiresAt: row['lease_expires_at'] as int,
      revision: row['revision'] as int,
      updatedAt: row['updated_at'] as int,
      snapshot: snapshot,
      authorityVersion: row['authority_version'] as int,
      observedPlaying:
          row['authority_version'] != 2 || row['observed_playing'] == null
          ? null
          : row['observed_playing'] == 1,
    );
  }

  bool ownsLease(int userId, String deviceId, String instance) => db.query(
    'SELECT 1 FROM playback_sessions WHERE user_id = ? AND active_device_id = ? '
    'AND lease_instance = ? AND lease_expires_at > ?',
    [userId, deviceId, instance, _now()],
  ).isNotEmpty;

  void _requireLease(int userId, String deviceId, String instance) {
    if (!ownsLease(userId, deviceId, instance)) {
      throw const PlaybackSessionError('device_not_active', '当前页面没有有效的播放控制权');
    }
  }

  PlaybackSessionState claimPlayback(
    int userId,
    String deviceId, {
    bool takeover = false,
    String instance = '',
  }) {
    _requireDevice(userId, deviceId);
    final now = _now();
    db.tx(() {
      final rows = db.query(
        'SELECT active_device_id, lease_instance, lease_expires_at FROM playback_sessions WHERE user_id = ?',
        [userId],
      );
      final renew =
          rows.isNotEmpty &&
          rows.first['active_device_id'] == deviceId &&
          rows.first['lease_instance'] == instance &&
          (rows.first['lease_expires_at'] as int) > now;
      if (rows.isNotEmpty) {
        final active = rows.first['active_device_id'] as String?;
        final lease = rows.first['lease_expires_at'] as int;
        if (active != null &&
            (active != deviceId || rows.first['lease_instance'] != instance) &&
            lease > now &&
            !takeover) {
          throw const PlaybackSessionError(
            'device_in_use',
            '另一个设备正在播放；需要先释放或明确接管',
          );
        }
      }
      if (!renew) {
        this._invalidateAuthorityCommands(userId);
        // A claimed track-switch receipt cannot be completed after losing the lease,
        // even if the same page instance later reacquires it.
        db.run(
          "UPDATE playback_commands SET status='unknown' WHERE user_id=? AND control_intent IS NOT NULL AND status='claimed' AND command IN ('selectPrevious','selectNext')",
          [userId],
        );
        db.run(
          'UPDATE playback_sessions SET control_context=NULL,control_track=NULL,authority_version=1 WHERE user_id=?',
          [userId],
        );
      }
      db.run(
        'INSERT INTO playback_sessions(user_id,active_device_id,lease_instance,lease_expires_at,revision,snapshot_json,updated_at) '
        'VALUES(?,?,?,?,?,?,?) ON CONFLICT(user_id) DO UPDATE SET '
        'active_device_id=excluded.active_device_id, lease_instance=excluded.lease_instance, '
        'lease_expires_at=excluded.lease_expires_at, '
        'updated_at=excluded.updated_at',
        [
          userId,
          deviceId,
          instance,
          now + leaseDuration.inMilliseconds,
          0,
          jsonEncode(const PlaybackQueueSnapshot().toJson()),
          now,
        ],
      );
      db.run(
        'UPDATE playback_devices SET last_seen_at = ? WHERE id = ? AND user_id = ?',
        [now, deviceId, userId],
      );
    });
    return readSession(userId);
  }

  PlaybackSessionState heartbeat(
    int userId,
    String deviceId, {
    String instance = '',
  }) {
    _renewHeartbeat(userId, deviceId, instance);
    return readSession(userId);
  }

  Map<String, Object?> negotiatedHeartbeat(
    int userId,
    String deviceId, {
    required String instance,
    required int knownRevision,
  }) {
    _renewHeartbeat(userId, deviceId, instance);
    final rows = db.query(
      'SELECT authority_version,active_device_id,lease_instance,lease_expires_at,revision,updated_at FROM playback_sessions WHERE user_id=?',
      [userId],
    );
    if (rows.isNotEmpty &&
        rows.single['authority_version'] == 2 &&
        rows.single['revision'] == knownRevision) {
      final r = rows.single;
      return {
        'revision': knownRevision,
        'authorityVersion': 2,
        'unchanged': true,
        'activeDeviceId': r['active_device_id'],
        'leaseExpiresAt': r['lease_expires_at'],
        'updatedAt': r['updated_at'],
        'ownsLease':
            r['active_device_id'] == deviceId &&
            r['lease_instance'] == instance &&
            (r['lease_expires_at'] as int) > _now(),
      };
    }
    return {
      ...readSession(userId).toJson(),
      'ownsLease': ownsLease(userId, deviceId, instance),
    };
  }

  void _renewHeartbeat(int userId, String deviceId, String instance) {
    _requireDevice(userId, deviceId);
    final now = _now();
    db.run(
      'UPDATE playback_devices SET last_seen_at = ? WHERE id = ? AND user_id = ?',
      [now, deviceId, userId],
    );
    db.run(
      'UPDATE playback_sessions SET lease_expires_at = ?, updated_at = ? '
      'WHERE user_id = ? AND active_device_id = ? AND lease_instance = ? AND lease_expires_at > ?',
      [
        now + leaseDuration.inMilliseconds,
        now,
        userId,
        deviceId,
        instance,
        now,
      ],
    );
  }

  PlaybackSessionState releasePlayback(
    int userId,
    String deviceId, {
    String instance = '',
  }) {
    _requireDevice(userId, deviceId);
    final now = _now();
    if (ownsLease(userId, deviceId, instance))
      this._invalidateAuthorityCommands(userId);
    db.run(
      "UPDATE playback_sessions SET authority_version=1,active_device_id = NULL, lease_instance = '', lease_expires_at = 0, updated_at = ? "
      'WHERE user_id = ? AND active_device_id = ? AND lease_instance = ?',
      [now, userId, deviceId, instance],
    );
    return readSession(userId);
  }

  PlaybackSessionState writeSnapshot(
    int userId,
    String deviceId,
    PlaybackQueueSnapshot snapshot, {
    required int expectedRevision,
    String instance = '',
    bool controlV1 = false,
    bool controlExtended = false,
    bool controlAdjacent = false,
  }) {
    _requireDevice(userId, deviceId);
    final now = _now();
    db.tx(() {
      _requireLease(userId, deviceId, instance);
      if (db.query(
            'SELECT canonical_player FROM playback_sessions WHERE user_id=?',
            [userId],
          ).single['canonical_player'] ==
          1) {
        throw const PlaybackSessionError(
          'authority_required',
          'Use playback intents',
        );
      }
      final revision =
          db.query('SELECT revision FROM playback_sessions WHERE user_id = ?', [
                userId,
              ]).first['revision']
              as int;
      if (revision != expectedRevision) {
        throw const PlaybackSessionError(
          'revision_conflict',
          '播放状态已被其他请求更新，请先读取最新状态',
        );
      }
      this._setControlTrack(
        userId,
        snapshot,
        controlV1 && validInstance(instance),
        extended: controlExtended,
        adjacent: controlAdjacent,
      );
      db.run(
        'UPDATE playback_sessions SET snapshot_json = ?, revision = ?, updated_at = ?, '
        'lease_expires_at = ? WHERE user_id = ?',
        [
          jsonEncode(snapshot.toJson()),
          revision + 1,
          now,
          now + leaseDuration.inMilliseconds,
          userId,
        ],
      );
      db.run(
        'UPDATE playback_devices SET last_seen_at = ? WHERE id = ? AND user_id = ?',
        [now, deviceId, userId],
      );
    });
    return readSession(userId);
  }

  PlaybackCommand enqueueCommand(
    int userId,
    String command, {
    Map<String, Object?> payload = const {},
  }) {
    if (payload.keys.any(
      {
        'controlVersion',
        'authorityVersion',
        'transition',
        'session',
        'deadlineMs',
        '_authorityProjection',
      }.contains,
    )) {
      throw const PlaybackSessionError(
        'invalid_command',
        'Reserved playback metadata',
      );
    }
    if (!supportedCommands.contains(command)) {
      throw const PlaybackSessionError('unsupported_command', '不支持的播放命令');
    }
    final session = readSession(userId);
    final target = session.activeDeviceId;
    final now = _now();
    if (target == null || session.leaseExpiresAt <= now) {
      throw const PlaybackSessionError('no_active_device', '当前没有在线的播放设备');
    }
    final instance =
        db.query(
              'SELECT lease_instance FROM playback_sessions WHERE user_id = ?',
              [userId],
            ).first['lease_instance']
            as String;
    final item = PlaybackCommand(
      id: _id(),
      command: command,
      payload: Map.unmodifiable(payload),
      createdAt: now,
      expiresAt: now + commandTtl.inMilliseconds,
    );
    db.run(
      'INSERT INTO playback_commands(id,user_id,target_device_id,target_instance,command,payload_json,status,created_at,expires_at) '
      "VALUES(?,?,?,?,?,?,'pending',?,?)",
      [
        item.id,
        userId,
        target,
        instance,
        command,
        jsonEncode(payload),
        item.createdAt,
        item.expiresAt,
      ],
    );
    if (session.authorityVersion == 2) {
      db.run(
        'UPDATE playback_commands SET authority_base_revision=? WHERE id=?',
        [session.revision, item.id],
      );
    }
    return item;
  }

  List<PlaybackCommand> claimCommands(
    int userId,
    String deviceId, {
    int limit = 20,
    int authorityVersion = 1,
    String instance = '',
    bool controlV1 = false,
    bool controlExtended = false,
    bool controlAdjacent = false,
  }) {
    _requireDevice(userId, deviceId);
    final now = _now();
    final claimed = <PlaybackCommand>[];
    db.tx(() {
      _requireLease(userId, deviceId, instance);
      final protocol = db.query(
        'SELECT authority_version,canonical_player FROM playback_sessions WHERE user_id=?',
        [userId],
      ).single;
      final v2 = protocol['authority_version'] == 2;
      if (!v2 && protocol['canonical_player'] == 1)
        throw const PlaybackSessionError(
          'authority_required',
          'Activate a modern renderer',
        );
      if (v2 && authorityVersion != 2)
        throw const PlaybackSessionError(
          'authority_required',
          'Negotiate authorityVersion=2',
        );
      if (v2 && this._authorityInFlight(userId, now)) return;
      final rows = db.query(
        'SELECT * FROM playback_commands WHERE user_id = ? AND target_device_id = ? AND target_instance = ? '
        "AND status = 'pending' AND expires_at > ? AND (control_intent IS NULL OR ? = 1) ORDER BY created_at,rowid LIMIT ?",
        [
          userId,
          deviceId,
          instance,
          now,
          controlV1 ? 1 : 0,
          limit.clamp(1, 50).toInt(),
        ],
      );
      for (final row in rows) {
        if (row['control_intent'] != null &&
            (!this._claimableV1(userId, row) ||
                ((jsonDecode(row['payload_json'] as String)
                            as Map)['controlVersion'] ==
                        2 &&
                    !controlExtended) ||
                ((jsonDecode(row['payload_json'] as String)
                            as Map)['controlVersion'] ==
                        3 &&
                    !controlAdjacent))) {
          db.run("UPDATE playback_commands SET status='rejected' WHERE id=?", [
            row['id'],
          ]);
          continue;
        }
        if (v2) {
          final projection = this._claimAuthorityCommand(userId, row);
          if (projection != null) {
            claimed.add(projection);
            break;
          }
          continue;
        }
        db.run(
          "UPDATE playback_commands SET status = 'claimed', claimed_at = ? WHERE id = ? AND status = 'pending'",
          [now, row['id']],
        );
        final decoded = jsonDecode(row['payload_json'] as String);
        claimed.add(
          PlaybackCommand(
            id: row['id'] as String,
            command: row['command'] as String,
            payload: decoded is Map
                ? Map<String, Object?>.from(decoded)
                : const {},
            createdAt: row['created_at'] as int,
            expiresAt: row['expires_at'] as int,
          ),
        );
      }
      db.run(
        "DELETE FROM playback_commands WHERE control_intent IS NULL AND status = 'pending' AND expires_at <= ?",
        [now],
      );
    });
    return claimed;
  }

  bool completeCommand(
    int userId,
    String deviceId,
    String commandId, {
    Map<String, Object?> result = const {},
    String instance = '',
  }) {
    _requireDevice(userId, deviceId);
    final now = _now();
    _requireLease(userId, deviceId, instance);
    final projections = db.query(
      'SELECT authority_result_revision,status FROM playback_commands WHERE id=? AND user_id=? AND target_device_id=? AND target_instance=?',
      [commandId, userId, deviceId, instance],
    );
    if (projections.isNotEmpty &&
        projections.single['status'] == 'claimed' &&
        projections.single['authority_result_revision'] != null &&
        projections.single['authority_result_revision'] !=
            readSession(userId).revision) {
      db.run(
        "UPDATE playback_commands SET status='unknown' WHERE id=? AND status='claimed'",
        [commandId],
      );
      return false;
    }
    final v1 = db.query(
      'SELECT * FROM playback_commands WHERE user_id=? AND id=? AND control_intent IS NOT NULL',
      [userId, commandId],
    );
    if (v1.isNotEmpty)
      return this._completeV1(userId, deviceId, instance, v1.single, result);
    final changed = db.query(
      "SELECT id FROM playback_commands WHERE id = ? AND user_id = ? AND target_device_id = ? "
      "AND target_instance = ? AND status = 'claimed'",
      [commandId, userId, deviceId, instance],
    );
    if (changed.isEmpty) return false;
    db.run(
      "UPDATE playback_commands SET status = 'completed', completed_at = ?, result_json = ? "
      "WHERE id = ? AND user_id = ? AND target_device_id = ? AND status = 'claimed'",
      [now, jsonEncode(result), commandId, userId, deviceId],
    );
    return true;
  }
}
