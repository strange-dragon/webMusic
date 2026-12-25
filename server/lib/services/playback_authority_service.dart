part of 'playback_session_service.dart';

const _authorityConflict = PlaybackSessionError(
  'revision_conflict',
  'Playback state changed; read the current session',
);
const _invalidAuthority = PlaybackSessionError(
  'invalid_intent',
  'Invalid playback intent or snapshot',
);
const _authorityRequired = PlaybackSessionError(
  'authority_required',
  'The active renderer has not negotiated authority v2',
);
const _authorityBodyLimit = 4 * 1024 * 1024;

/// All mutations are synchronous in a single SQLite transaction. No plugin
////network call is made while the canonical queue is locked.
extension PlaybackAuthorityService on PlaybackSessionService {
  static final _intentId = RegExp(r'^[a-zA-Z0-9_-]{16,128}$');

  void _invalidateAuthorityCommands(int uid) {
    // V2 native deliveries have no public receipt lookup. Discard expired
    // native rows, including completed/rejected projections; retain MCP rows
    // under the existing grant-scoped receipt policy.
    db.run(
      'DELETE FROM playback_commands WHERE user_id=? AND control_intent IS NULL AND expires_at<=? AND (authority_result_revision IS NOT NULL OR authority_base_revision IS NOT NULL)',
      [uid, _now()],
    );

    db.run(
      """UPDATE playback_commands SET status=CASE WHEN status='claimed' THEN 'unknown' ELSE 'rejected' END
       WHERE user_id=? AND status IN ('pending','claimed') AND
       (authority_result_revision IS NOT NULL OR authority_base_revision IS NOT NULL)""",
      [uid],
    );
  }

  bool _authorityInFlight(int uid, int now) => db
      .query(
        """
    SELECT 1 FROM playback_commands WHERE user_id=? AND authority_result_revision IS NOT NULL
    AND status='claimed' AND expires_at>? LIMIT 1""",
        [uid, now],
      )
      .isNotEmpty;

  PlaybackSessionState _activeAuthority(
    int uid,
    String? deviceId,
    String instance,
  ) {
    final s = readSession(uid);
    if (s.activeDeviceId == null || s.leaseExpiresAt <= _now()) {
      throw const PlaybackSessionError(
        'no_active_device',
        'No active playback device',
      );
    }
    if (deviceId != null) {
      if (!PlaybackSessionService.validInstance(instance))
        throw const PlaybackSessionError(
          'invalid_instance',
          'A renderer instance is required',
        );
      _requireDevice(uid, deviceId);
      _requireLease(uid, deviceId, instance);
    }
    if (s.authorityVersion != 2) throw _authorityRequired;
    return s;
  }

  /// Reject invalid V2 seeds instead of silently coercing an unknown shape.
  PlaybackQueueSnapshot _readSeed(Map<String, Object?> seed) {
    if (seed.keys.any(
      (k) => !{
        'tracks',
        'index',
        'positionMs',
        'playing',
        'shuffle',
        'repeat',
        'from',
        'name',
        'unshuffled',
        'volumePercent',
        'muted',
        'stationStalled',
      }.contains(k),
    ))
      throw _invalidAuthority;
    final tracks = seed['tracks'] ?? const [];
    if (tracks is! List || tracks.length > authorityMaxTracks)
      throw _invalidAuthority;
    final order = seed['unshuffled'];
    final index = seed['index'];
    if (index != null &&
        (index is! int ||
            index < 0 ||
            (tracks.isEmpty ? index != 0 : index >= tracks.length)))
      throw _invalidAuthority;
    if (order != null &&
        (order is! List ||
            order.length > tracks.length ||
            order.toSet().length != order.length ||
            order.any((v) => v is! int || v < 0 || v >= tracks.length)))
      throw _invalidAuthority;
    if (seed['positionMs'] != null &&
        (seed['positionMs'] is! int ||
            (seed['positionMs'] as int) < 0 ||
            (seed['positionMs'] as int) > 2147483647))
      throw _invalidAuthority;
    if (seed['repeat'] != null &&
        !{'one', 'all', 'off'}.contains(seed['repeat']))
      throw _invalidAuthority;
    for (final k in ['playing', 'shuffle', 'muted', 'stationStalled']) {
      if (seed[k] != null && seed[k] is! bool) throw _invalidAuthority;
    }
    for (final k in ['name', 'from']) {
      if (seed[k] != null &&
          (seed[k] is! String || (seed[k] as String).length > 4096))
        throw _invalidAuthority;
    }
    if (seed['volumePercent'] != null &&
        (seed['volumePercent'] is! int ||
            (seed['volumePercent'] as int) < 0 ||
            (seed['volumePercent'] as int) > 100))
      throw _invalidAuthority;
    try {
      for (final t in tracks) {
        authorityTrack(t);
      }
    } on FormatException {
      throw _invalidAuthority;
    }
    return PlaybackQueueSnapshot.fromJson(seed);
  }

  PlaybackSessionState activateAuthority(
    int uid,
    String deviceId, {
    required int expectedRevision,
    required Map<String, Object?> seed,
    required String instance,
  }) {
    if (!PlaybackSessionService.validInstance(instance))
      throw const PlaybackSessionError(
        'invalid_instance',
        'A renderer instance is required',
      );
    db.tx(() {
      _requireDevice(uid, deviceId);
      _requireLease(uid, deviceId, instance);
      final s = readSession(uid);
      if (s.revision != expectedRevision) throw _authorityConflict;
      if (s.authorityVersion == 2) return;
      // The old renderer may have a stale or malformed queue draft. Once a
      // server document exists, only the new renderer's output controls apply.
      final output = _readSeed({
        'volumePercent': seed['volumePercent'],
        'muted': seed['muted'],
      });
      var canonical = s.snapshot;
      if (s.revision == 0) {
        // Older Shelf handlers keyed state by the raw path capture while some
        // clients used the literal colon. These are two spellings of one
        // logical document. The latest edit wins; a tied tombstone must not
        // resurrect a queue an older browser already removed.
        final legacyKeys = db.query(
          "SELECT key FROM state WHERE user_id=? AND key IN ('doc%3Aplayer.json','doc%3aplayer.json','doc:player.json') "
          "ORDER BY updated_at DESC,deleted DESC,(key='doc%3Aplayer.json') DESC,key ASC LIMIT 1",
          [uid],
        );
        final key = legacyKeys.isEmpty
            ? 'doc:player.json'
            : legacyKeys.single['key'] as String;
        final legacy = db.readStateVersion(uid, key);
        if (legacy.revision == 0) {
          canonical = _readSeed(seed);
        } else if (legacy.present) {
          try {
            final stored = legacy.value is String
                ? jsonDecode(legacy.value as String)
                : legacy.value;
            if (stored is! Map ||
                (stored['tracks'] != null && stored['tracks'] is! List))
              throw const FormatException();
            canonical = PlaybackQueueSnapshot.fromPlayerDocument(
              stored.cast<String, dynamic>(),
            );
          } on FormatException {
            throw const PlaybackSessionError(
              'invalid_stored_queue',
              'Stored player document is invalid; it was not overwritten',
            );
          } on TypeError {
            throw const PlaybackSessionError(
              'invalid_stored_queue',
              'Stored player document is invalid; it was not overwritten',
            );
          }
        }
      }
      // Handover never starts audio or inherits the old speaker's output gain.
      final cleaned = PlaybackQueueSnapshot.fromJson({
        ...canonical.toJson(),
        'playing': false,
        'stationStalled': false,
        'volumePercent': output.volumePercent,
        'muted': output.muted,
      });
      _invalidateAuthorityCommands(uid);
      // Commands issued before the renderer negotiated V2 have no decision
      // revision. Do not replay them against a migrated queue/lease.
      db.run(
        "UPDATE playback_commands SET status=CASE WHEN status='claimed' THEN 'unknown' ELSE 'rejected' END WHERE user_id=? AND status IN ('claimed','pending')",
        [uid],
      );
      db.run(
        'UPDATE playback_sessions SET authority_version=2,canonical_player=1 WHERE user_id=?',
        [uid],
      );
      _saveAuthority(uid, s, cleaned);
    });
    return readSession(uid);
  }

  void _saveAuthority(
    int uid,
    PlaybackSessionState s,
    PlaybackQueueSnapshot snap,
  ) {
    final encoded = jsonEncode(snap.toJson());
    if (snap.tracks.length > authorityMaxTracks ||
        utf8.encode(encoded).length > _authorityBodyLimit) {
      throw const PlaybackSessionError(
        'queue_too_large',
        'Playback queue exceeds limit',
      );
    }
    db.run(
      'UPDATE playback_sessions SET snapshot_json=?,revision=?,updated_at=? WHERE user_id=?',
      [encoded, s.revision + 1, _now(), uid],
    );
    db.run(
      """INSERT INTO playback_authority_clock(user_id,revision,position_ms,desired_playing,duration_ms,has_queue,observed_playing)
      VALUES(?,?,?,?,?,?,NULL) ON CONFLICT(user_id) DO UPDATE SET revision=excluded.revision,
      position_ms=excluded.position_ms,desired_playing=excluded.desired_playing,duration_ms=excluded.duration_ms,has_queue=excluded.has_queue,observed_playing=NULL""",
      [
        uid,
        s.revision + 1,
        snap.positionMs,
        snap.playing ? 1 : 0,
        snap.currentTrack?.duration ?? 0,
        snap.hasQueue ? 1 : 0,
      ],
    );
    _setControlTrack(uid, snap, true, extended: true, adjacent: true);
  }

  PlaybackProjection _reduce(
    PlaybackQueueSnapshot s,
    String action,
    Map<String, Object?> p,
  ) {
    try {
      return reducePlaybackIntent(s, action, p);
    } on FormatException {
      throw _invalidAuthority;
    }
  }

  Map<String, Object?> authorityIntent(
    int uid, {
    String? deviceId,
    String instance = '',
    required int expectedRevision,
    required String intentId,
    required String action,
    required Map<String, Object?> payload,
    bool trustedStationUpdate = false,
  }) {
    if (!_intentId.hasMatch(intentId) ||
        expectedRevision < 0 ||
        action.length > 40)
      throw _invalidAuthority;
    final internal = {'stationFailed', 'appendStationBatch'}.contains(action);
    if ((internal &&
            (!trustedStationUpdate ||
                deviceId == null ||
                payload['seed'] is! String)) ||
        (deviceId == null &&
            ({'advanced', 'completed', 'sourceUnavailable'}.contains(action) ||
                action == 'prev' && payload.containsKey('positionMs'))))
      throw _invalidAuthority;
    late Map<String, Object?> out;
    db.tx(() {
      final s = _activeAuthority(uid, deviceId, instance);
      final fingerprint = sha256
          .convert(
            utf8.encode(
              jsonEncode([
                deviceId,
                instance,
                expectedRevision,
                action,
                payload,
              ]),
            ),
          )
          .toString();
      final previous = db.query(
        'SELECT * FROM playback_authority_intents WHERE user_id=? AND intent_id=?',
        [uid, intentId],
      );
      if (previous.isNotEmpty) {
        final r = previous.single;
        if (r['fingerprint'] != fingerprint)
          throw const PlaybackSessionError(
            'intent_conflict',
            'Intent ID was already used with different parameters',
          );
        if (r['result_revision'] != s.revision) throw _authorityConflict;
        out = {
          'session': s.toJson(),
          'transition': jsonDecode(r['transition'] as String),
          'duplicate': true,
        };
        return;
      }
      if (expectedRevision != s.revision) throw _authorityConflict;
      final now = _now();
      // Only the active renderer can supersede something it has claimed; an
      // external controller must not race an already delivered engine effect.
      if (deviceId == null &&
          (_authorityInFlight(uid, now) ||
              db.query(
                "SELECT 1 FROM playback_commands WHERE user_id=? AND status='pending' AND authority_result_revision=? AND expires_at>? LIMIT 1",
                [uid, s.revision, now],
              ).isNotEmpty)) {
        throw const PlaybackSessionError(
          'projection_pending',
          'The renderer has an outstanding command',
        );
      }
      final projection = _reduce(s.snapshot, action, payload);
      _saveAuthority(uid, s, projection.snapshot);
      final fresh = readSession(uid);
      final transition = jsonEncode(projection.transition);
      db.run(
        "DELETE FROM playback_authority_intents WHERE result_revision>=0 AND created_at<?",
        [now - 86400000],
      );
      // Keep hashes/transition flags only, never duplicate the queue in receipts.
      db.run(
        'DELETE FROM playback_authority_intents WHERE user_id=? AND result_revision>=0 AND rowid NOT IN (SELECT rowid FROM playback_authority_intents WHERE user_id=? AND result_revision>=0 ORDER BY rowid DESC LIMIT 2047)',
        [uid, uid],
      );
      db.run(
        'INSERT INTO playback_authority_intents(user_id,intent_id,fingerprint,result_revision,transition,created_at) VALUES(?,?,?,?,?,?)',
        [uid, intentId, fingerprint, fresh.revision, transition, now],
      );
      // Mark a superseded renderer delivery unknown, never successful. The
      // browser serializes its operations and checks revisions before rendering.
      _invalidateAuthorityCommands(uid);
      if (deviceId == null) {
        final owner = db.query(
          'SELECT lease_instance FROM playback_sessions WHERE user_id=?',
          [uid],
        ).single['lease_instance'];
        db.run(
          """INSERT INTO playback_commands(id,user_id,target_device_id,target_instance,command,payload_json,status,created_at,expires_at,authority_result_revision,authority_transition)
          VALUES(?,?,?,?,?,'{}','pending',?,?,?,?)""",
          [
            _id(),
            uid,
            s.activeDeviceId,
            owner,
            action,
            now,
            min(s.leaseExpiresAt, now + commandTtl.inMilliseconds),
            fresh.revision,
            transition,
          ],
        );
      }
      out = {'session': fresh.toJson(), 'transition': projection.transition};
    });
    return out;
  }

  /// Durable async reservation: never invoke a source twice for a double-click,
  /// transport retry or interrupted response. A failed/in-progress reservation
  /// remains until its decision revision is obsolete. Only a new user gesture
  /// can request another batch; there is no implicit retry on uncertainty.
  Future<Map<String, Object?>> startAuthorityStation(
    int uid, {
    required String deviceId,
    required String instance,
    required int expectedRevision,
    required String intentId,
    required Map<String, Object?> payload,
    required Future<Map<String, Object?>> Function() prepareQueue,
  }) async {
    if (!_intentId.hasMatch(intentId) ||
        expectedRevision < 0 ||
        payload.keys.any(
          (k) => !{'source', 'station', 'name', 'seed'}.contains(k),
        ))
      throw _invalidAuthority;
    for (final k in ['source', 'station', 'name', 'seed']) {
      final v = payload[k];
      if (v == null && (k == 'name' || k == 'seed')) continue;
      if (v is! String ||
          v.length > (k == 'source' ? 120 : 4096) ||
          ((k == 'source' || k == 'station') && v.trim().isEmpty))
        throw _invalidAuthority;
    }
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              'startStation',
              deviceId,
              instance,
              expectedRevision,
              for (final k in ['source', 'station', 'name', 'seed']) payload[k],
            ]),
          ),
        )
        .toString();
    final inProgress = -expectedRevision - 1;
    Map<String, Object?>? duplicate;
    db.tx(() {
      final s = _activeAuthority(uid, deviceId, instance);
      final existing = db.query(
        'SELECT * FROM playback_authority_intents WHERE user_id=? AND intent_id=?',
        [uid, intentId],
      );
      if (existing.isNotEmpty) {
        final r = existing.single;
        if (r['fingerprint'] != fingerprint)
          throw const PlaybackSessionError(
            'intent_conflict',
            'Intent ID already used',
          );
        if (r['result_revision'] == s.revision) {
          duplicate = {
            'session': s.toJson(),
            'duplicate': true,
            'transition': jsonDecode(r['transition'] as String),
          };
          return;
        }
        if (s.revision != expectedRevision) throw _authorityConflict;
        throw const PlaybackSessionError(
          'intent_uncertain',
          'The station request was already started; it will not be replayed',
        );
      }
      if (s.revision != expectedRevision) throw _authorityConflict;
      db.run(
        'DELETE FROM playback_authority_intents WHERE user_id=? AND result_revision<0 AND result_revision!=?',
        [uid, inProgress],
      );
      if ((db.query(
                'SELECT count(*) AS n FROM playback_authority_intents WHERE user_id=? AND result_revision<0',
                [uid],
              ).single['n']
              as int) >=
          32)
        throw const PlaybackSessionError(
          'station_busy',
          'Station attempt budget exhausted',
        );
      db.run(
        'INSERT INTO playback_authority_intents(user_id,intent_id,fingerprint,result_revision,transition,created_at) VALUES(?,?,?,?,?,?)',
        [uid, intentId, fingerprint, inProgress, '{}', _now()],
      );
    });
    if (duplicate != null) return duplicate!;
    // Read only the plugin selected by this account. Its caller applies the
    // existing permissions, limits and timeout. Never hold a SQLite tx here.
    final queue = await prepareQueue();
    final stationFrom = 'station:${payload['source']}/${payload['station']}';
    if (queue['from'] != stationFrom ||
        queue['tracks'] is! List ||
        (queue['tracks'] as List).isEmpty)
      throw _invalidAuthority;
    late Map<String, Object?> out;
    db.tx(() {
      final s = _activeAuthority(uid, deviceId, instance);
      if (s.revision != expectedRevision) throw _authorityConflict;
      final reserved = db.query(
        'SELECT 1 FROM playback_authority_intents WHERE user_id=? AND intent_id=? AND fingerprint=? AND result_revision=?',
        [uid, intentId, fingerprint, inProgress],
      );
      if (reserved.isEmpty) throw _authorityConflict;
      final projection = _reduce(s.snapshot, 'replaceQueue', queue);
      _saveAuthority(uid, s, projection.snapshot);
      final fresh = readSession(uid);
      db.run(
        'UPDATE playback_authority_intents SET result_revision=?,transition=? WHERE user_id=? AND intent_id=?',
        [fresh.revision, jsonEncode(projection.transition), uid, intentId],
      );
      db.run(
        'DELETE FROM playback_authority_intents WHERE user_id=? AND rowid NOT IN (SELECT rowid FROM playback_authority_intents WHERE user_id=? ORDER BY rowid DESC LIMIT 2048)',
        [uid, uid],
      );
      _invalidateAuthorityCommands(uid);
      out = {'session': fresh.toJson(), 'transition': projection.transition};
    });
    return out;
  }

  /// Frequent renderer updates only read/write a tiny clock row. They never
  /// parse or copy the large queue, nor bump its decision revision.
  Map<String, Object?> observeAuthority(
    int uid,
    String deviceId, {
    required String instance,
    required int expectedRevision,
    required int positionMs,
    required bool playing,
  }) {
    if (positionMs < 0 || positionMs > 2147483647) throw _invalidAuthority;
    if (!PlaybackSessionService.validInstance(instance))
      throw const PlaybackSessionError(
        'invalid_instance',
        'A renderer instance is required',
      );
    late int pos;
    db.tx(() {
      _requireDevice(uid, deviceId);
      _requireLease(uid, deviceId, instance);
      final state = db.query(
        'SELECT revision,authority_version FROM playback_sessions WHERE user_id=?',
        [uid],
      ).single;
      if (state['authority_version'] != 2) throw _authorityRequired;
      if (state['revision'] != expectedRevision) throw _authorityConflict;
      final c = db.query(
        'SELECT * FROM playback_authority_clock WHERE user_id=? AND revision=?',
        [uid, expectedRevision],
      ).single;
      pos = c['position_ms'] as int;
      if (c['has_queue'] == 1 && (c['desired_playing'] == 1) == playing) {
        final duration = c['duration_ms'] as int;
        final clamped = duration > 0 ? min(duration, positionMs) : positionMs;
        // Within one decision revision position cannot rewind. An intentional
        // seek, restart or track change always starts a fresh revision/clock.
        pos = playing ? max(pos, clamped) : pos;
      }
      db.run(
        'UPDATE playback_authority_clock SET position_ms=?,observed_playing=? WHERE user_id=? AND revision=?',
        [pos, playing ? 1 : 0, uid, expectedRevision],
      );
    });
    return {
      'activeDeviceId': deviceId,
      'ownsLease': true,
      'revision': expectedRevision,
      'authorityVersion': 2,
      'positionMs': pos,
      'observedPlaying': playing,
    };
  }

  PlaybackCommand? _claimAuthorityCommand(int uid, dynamic row) {
    final id = row['id'] as String, act = row['command'] as String;
    final s = readSession(uid),
        raw = jsonDecode(row['payload_json'] as String) as Map;
    final isV1 = row['control_intent'] != null;
    void reject() {
      db.run(
        "UPDATE playback_commands SET status='rejected' WHERE id=? AND status='pending'",
        [id],
      );
    }

    late Map<String, dynamic> transition;
    late PlaybackSessionState fresh;
    if (row['authority_result_revision'] != null) {
      if (row['authority_result_revision'] != s.revision) {
        reject();
        return null;
      }
      transition = jsonDecode(
        row['authority_transition'] as String,
      ) as Map<String, dynamic>;
      fresh = s;
    } else {
      // Earlier queued commands may already have advanced this lease in FIFO
      // order. A direct gesture, takeover or fresh activation invalidates all
      // older pending rows in its transaction, so those cannot reach here.
      final baseRevision = row['authority_base_revision'];
      if (baseRevision is! int || baseRevision > s.revision) {
        reject();
        return null;
      }
      var action = act;
      Map<String, Object?> payload = Map<String, Object?>.from(raw);
      if (isV1) {
        // _claimableV1 also checks the current grant and opaque track context.
        final cur = s.snapshot.currentTrack;
        if (cur == null ||
            jsonEncode(raw['track']) !=
                jsonEncode([cur.source, cur.id, s.snapshot.index])) {
          reject();
          return null;
        }
        switch (act) {
          case 'play':
          case 'pause':
            payload = {};
            break;
          case 'setVolume':
            payload = {'volumePercent': raw['volumePercent']};
            break;
          case 'setRepeat':
            payload = {'mode': raw['repeatMode']};
            break;
          case 'seekTo':
            if (raw['positionMs'] is! int ||
                cur.duration <= 0 ||
                (raw['positionMs'] as int) > cur.duration) {
              reject();
              return null;
            }
            payload = {'positionMs': raw['positionMs']};
            break;
          case 'selectPrevious':
          case 'selectNext':
            final dest = _neighbor(s.snapshot, act == 'selectNext' ? 1 : -1);
            if (dest == null ||
                jsonEncode(raw['destination']) != jsonEncode(dest)) {
              reject();
              return null;
            }
            action = 'playQueueAt';
            payload = {'index': dest[2]};
            break;
          default:
            reject();
            return null;
        }
      }
      try {
        final projection = _reduce(s.snapshot, action, payload);
        _saveAuthority(uid, s, projection.snapshot);
        fresh = readSession(uid);
        transition = projection.transition;
      } on PlaybackSessionError {
        reject();
        return null;
      }
    }
    db.run(
      "UPDATE playback_commands SET status='claimed',claimed_at=?,authority_result_revision=?,authority_transition=? WHERE user_id=? AND id=? AND status='pending'",
      [_now(), fresh.revision, jsonEncode(transition), uid, id],
    );
    return PlaybackCommand(
      id: id,
      command: act,
      createdAt: row['created_at'] as int,
      expiresAt: row['expires_at'] as int,
      payload: {
        if (isV1) ...Map<String, Object?>.from(raw),
        'authorityVersion': 2,
        'session': fresh.toJson(),
        'transition': transition,
      },
    );
  }
}
