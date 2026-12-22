part of 'playback_session_service.dart';

/// Fixed, user-scoped absolute commands. No fallback to the MCP browser bridge.
/// Receipt "accepted_by_player" describes AppState acceptance, NOT audible output.
extension PlaybackControlV1 on PlaybackSessionService {
  static final _intent = RegExp(r'^[0-9]{13}-[0-9a-f]{32}$');

  void setControlGrant(int userId, int? revision) {
    db.run('DELETE FROM playback_control_grants WHERE user_id=?', [userId]);
    db.run(
      "UPDATE playback_commands SET status='unknown' WHERE user_id=? AND control_intent IS NOT NULL AND status='claimed' AND command IN ('selectPrevious','selectNext')",
      [userId],
    );
    if (revision != null) {
      db.run(
        'INSERT INTO playback_control_grants(user_id,config_revision) VALUES(?,?)',
        [userId, revision],
      );
    }
    db.run(
      "UPDATE playback_commands SET status='rejected' WHERE user_id=? AND control_intent IS NOT NULL AND status='pending'",
      [userId],
    );
  }

  int? _grant(int userId) {
    final config = db.readStateVersion(userId, 'mcpConfig');
    final cfg = config.value;
    if (cfg is! Map ||
        cfg['enabled'] != true ||
        cfg['requireAuth'] != true ||
        cfg['readOnly'] != false)
      return null;
    final grant = db.query(
      'SELECT config_revision FROM playback_control_grants WHERE user_id=? AND config_revision=?',
      [userId, config.revision],
    );
    return grant.isNotEmpty ? config.revision : null;
  }

  void _setControlTrack(
    int userId,
    PlaybackQueueSnapshot s,
    bool supported, {
    bool extended = false,
    bool adjacent = false,
  }) {
    final t = s.currentTrack;
    final track =
        !supported ||
            t == null ||
            t.source.trim().isEmpty ||
            t.id.trim().isEmpty ||
            t.id.length > 256 ||
            t.source.length > 120
        ? null
        : jsonEncode([
            t.source,
            t.id,
            s.index,
            if (adjacent) 3 else if (extended) 2,
            if (adjacent) _neighbor(s, -1),
            if (adjacent) _neighbor(s, 1),
          ]);
    final previous = db.query(
      'SELECT control_track FROM playback_sessions WHERE user_id=?',
      [userId],
    ).single;
    if (track == previous['control_track']) return;
    db.run(
      'UPDATE playback_sessions SET control_track=?,control_context=? WHERE user_id=?',
      [track, track == null ? null : _id(), userId],
    );
  }

  List<Object?>? _neighbor(PlaybackQueueSnapshot s, int offset) {
    final i = s.index + offset;
    if (i < 0 || i >= s.tracks.length) return null;
    final t = s.tracks[i];
    if (t.source.trim().isEmpty ||
        t.id.trim().isEmpty ||
        t.source.length > 120 ||
        t.id.length > 256)
      return null;
    return [t.source, t.id, i];
  }

  bool _adjacent(dynamic target) {
    final ref = jsonDecode(target['control_track'] as String);
    return ref is List && ref.length == 6 && ref[3] == 3;
  }

  dynamic _neighborRef(dynamic target, String action) {
    if (!_adjacent(target)) return null;
    final ref = jsonDecode(target['control_track'] as String) as List;
    return ref[action == 'selectPrevious' ? 4 : 5];
  }

  dynamic _targetRow(int uid) {
    final rows = db.query(
      'SELECT s.*,d.name AS device_name FROM playback_sessions s JOIN playback_devices d ON '
      'd.id=s.active_device_id AND d.user_id=s.user_id WHERE s.user_id=? AND s.control_context IS NOT NULL AND s.lease_expires_at>?',
      [uid, _now()],
    );
    return rows.isEmpty ? null : rows.single;
  }

  bool _extended(dynamic target) {
    final ref = jsonDecode(target['control_track'] as String);
    return _adjacent(target) || (ref is List && ref.length == 4 && ref[3] == 2);
  }

  Map<String, Object?> controlTarget(
    int uid, {
    bool extended = false,
    bool adjacent = false,
  }) {
    if (_grant(uid) == null)
      throw const PlaybackSessionError(
        'control_disabled',
        'Panel control is not authorized',
      );
    final target = _targetRow(uid);
    if (target == null)
      return {
        'version': 1,
        'state': 'no_capable_active_player',
        'actions': <String>[],
      };
    final duration = readSession(uid).snapshot.currentTrack?.duration ?? 0;
    return {
      'version': 1,
      'state': 'ready',
      'target': target['control_context'],
      'player': target['device_name'],
      'serverTimeMs': _now(),
      'actions': [
        'play',
        'pause',
        if (duration > 0) 'seekTo',
        if (extended && _extended(target)) ...['setVolume', 'setRepeat'],
        if (adjacent && _neighborRef(target, 'selectPrevious') != null)
          'selectPrevious',
        if (adjacent && _neighborRef(target, 'selectNext') != null)
          'selectNext',
      ],
      if (duration > 0) 'durationMs': duration,
    };
  }

  Map<String, Object?> submitControl(int uid, Map<String, Object?> body) {
    final grant = _grant(uid);
    if (grant == null)
      throw const PlaybackSessionError(
        'control_disabled',
        'Panel control is not authorized',
      );
    final id = body['intentId'],
        ctx = body['target'],
        act = body['action'],
        pos = body['positionMs'],
        volume = body['volumePercent'],
        repeat = body['repeatMode'];
    if (id is! String ||
        !_intent.hasMatch(id) ||
        ctx is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(ctx) ||
        !{
          'play',
          'pause',
          'seekTo',
          'setVolume',
          'setRepeat',
          'selectPrevious',
          'selectNext',
        }.contains(act) ||
        (act == 'seekTo' && (pos is! int || pos < 0 || pos > 604800000)) ||
        (act == 'setVolume' &&
            (volume is! int || volume < 0 || volume > 100)) ||
        (act == 'setRepeat' && !{'off', 'one', 'all'}.contains(repeat)) ||
        body.keys.any(
          (k) => !{
            'intentId',
            'target',
            'action',
            if (act == 'seekTo') 'positionMs',
            if (act == 'setVolume') 'volumePercent',
            if (act == 'setRepeat') 'repeatMode',
          }.contains(k),
        )) {
      throw const PlaybackSessionError(
        'invalid_control',
        'Invalid absolute playback command',
      );
    }
    late Map<String, Object?> receipt;
    db.tx(() {
      final now = _now();
      // An expired id cannot become eligible for first submission after GC.
      db.run(
        'DELETE FROM playback_commands WHERE control_intent IS NOT NULL AND created_at<?',
        [now - 86400000],
      );
      final existing = db.query(
        'SELECT * FROM playback_commands WHERE user_id=? AND control_intent=?',
        [uid, id],
      );
      if (existing.isNotEmpty) {
        final prev = existing.single;
        final payload = jsonDecode(prev['payload_json'] as String) as Map;
        if (prev['control_grant'] != grant ||
            prev['control_context'] != ctx ||
            prev['command'] != act ||
            payload['positionMs'] != pos ||
            payload['volumePercent'] != volume ||
            payload['repeatMode'] != repeat) {
          throw const PlaybackSessionError(
            'intent_conflict',
            'Intent already used',
          );
        }
        receipt = _receipt(prev, now);
        return;
      }
      final minted = int.parse(id.substring(0, 13));
      if (minted < now - 30000 || minted > now + 5000)
        throw const PlaybackSessionError(
          'intent_expired',
          'Use a fresh user intent',
        );
      final target = _targetRow(uid);
      if (target == null || target['control_context'] != ctx)
        throw const PlaybackSessionError(
          'target_changed',
          'Player or current track changed',
        );
      final extendedAction = act == 'setVolume' || act == 'setRepeat';
      final adjacentAction = act == 'selectPrevious' || act == 'selectNext';
      final destination = adjacentAction
          ? _neighborRef(target, act as String)
          : null;
      if (adjacentAction && destination == null) {
        throw const PlaybackSessionError(
          'invalid_control',
          'Adjacent queue target unavailable',
        );
      }
      if (extendedAction && !_extended(target)) {
        throw const PlaybackSessionError(
          'invalid_control',
          'Active player does not support this action',
        );
      }
      final duration = readSession(uid).snapshot.currentTrack?.duration ?? 0;
      if (act == 'seekTo' && (duration <= 0 || (pos as int) > duration))
        throw const PlaybackSessionError(
          'invalid_control',
          'Seek outside known duration',
        );
      if (db.query(
                    'SELECT count(*) AS n FROM playback_commands WHERE control_intent IS NOT NULL AND user_id=?',
                    [uid],
                  ).single['n']
                  as int >=
              4096 ||
          (db
                      .query(
                        'SELECT count(*) AS n FROM playback_commands WHERE control_intent IS NOT NULL',
                      )
                      .single['n']
                  as int) >=
              65536) {
        throw const PlaybackSessionError(
          'control_busy',
          'Control receipt budget exhausted',
        );
      }
      final deadline = min(now + 10000, target['lease_expires_at'] as int);
      final payload = <String, Object?>{
        'controlVersion': adjacentAction
            ? 3
            : extendedAction
            ? 2
            : 1,
        if (adjacentAction) 'destination': destination,
        'track': (jsonDecode(target['control_track'] as String) as List)
            .take(3)
            .toList(),
        'deadlineMs': deadline,
        if (act == 'seekTo') 'positionMs': pos,
        if (act == 'setVolume') 'volumePercent': volume,
        if (act == 'setRepeat') 'repeatMode': repeat,
      };
      db.run(
        'INSERT INTO playback_commands(id,user_id,target_device_id,target_instance,command,payload_json,status,created_at,expires_at,control_intent,control_context,control_grant) '
        "VALUES(?,?,?,?,?,?,'pending',?,?,?,?,?)",
        [
          _id(),
          uid,
          target['active_device_id'],
          target['lease_instance'],
          act,
          jsonEncode(payload),
          now,
          deadline,
          id,
          ctx,
          grant,
        ],
      );
      if (target['authority_version'] == 2) {
        db.run(
          'UPDATE playback_commands SET authority_base_revision=? WHERE user_id=? AND control_intent=?',
          [target['revision'], uid, id],
        );
      }
      receipt = {'version': 1, 'intentId': id, 'status': 'pending'};
    });
    return receipt;
  }

  bool _claimableV1(int uid, dynamic row) {
    final target = _targetRow(uid);
    return target != null &&
        _grant(uid) == row['control_grant'] &&
        target['control_context'] == row['control_context'];
  }

  bool _completeV1(
    int uid,
    String device,
    String instance,
    dynamic row,
    Map<String, Object?> result,
  ) {
    if (row['target_device_id'] != device ||
        row['target_instance'] != instance ||
        row['control_grant'] != _grant(uid) ||
        (!(row['command'] == 'selectPrevious' ||
                row['command'] == 'selectNext') &&
            !_claimableV1(uid, row)))
      return false;
    final outcome = result['controlOutcome'];
    if (!{'accepted_by_player', 'rejected', 'unknown'}.contains(outcome))
      return false;
    if (row['status'] == outcome) return true;
    if ((row['command'] == 'selectPrevious' ||
            row['command'] == 'selectNext') &&
        outcome == 'accepted_by_player' &&
        !_claimableV1(uid, row)) {
      final target = _targetRow(uid);
      if (target == null || !_adjacent(target)) return false;
      final actual = (jsonDecode(target['control_track'] as String) as List)
          .take(3)
          .toList();
      final destination =
          (jsonDecode(row['payload_json'] as String) as Map)['destination'];
      if (jsonEncode(actual) != jsonEncode(destination)) return false;
    }
    if (row['status'] != 'claimed' ||
        _now() > (row['expires_at'] as int) + 30000)
      return false;
    db.run(
      "UPDATE playback_commands SET status=?,completed_at=? WHERE id=? AND user_id=? AND target_instance=? AND status='claimed'",
      [outcome, _now(), row['id'], uid, instance],
    );
    return true;
  }

  Map<String, Object?> _receipt(dynamic row, int now) {
    var status = row['status'] as String;
    if (status == 'pending' && now >= (row['expires_at'] as int))
      status = 'expired_before_claim';
    if (status == 'claimed' && now >= (row['expires_at'] as int))
      status = 'unknown';
    return {'version': 1, 'intentId': row['control_intent'], 'status': status};
  }

  Map<String, Object?>? controlReceipt(int uid, String id) {
    final grant = _grant(uid);
    if (grant == null)
      throw const PlaybackSessionError(
        'control_disabled',
        'Panel control is not authorized',
      );
    if (!_intent.hasMatch(id)) return null;
    final rows = db.query(
      'SELECT * FROM playback_commands WHERE user_id=? AND control_intent=? AND control_grant=? AND created_at>=?',
      [uid, id, grant, _now() - 86400000],
    );
    return rows.isEmpty ? null : _receipt(rows.single, _now());
  }
}
