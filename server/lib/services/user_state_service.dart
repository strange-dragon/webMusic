// Per-user JSON document storage, independent of the HTTP transport.
import '../src/db.dart';
import 'playback_session_service.dart';

enum StateWriteResult { saved, conflict, inactiveDevice, canonicalPlayer }

class UserStateService {
  UserStateService(this.db) : _playback = PlaybackSessionService(db);

  static const playerKey = 'doc:player.json';
  // Shelf route parameters preserve percent encoding. Keep the original key
  // for pre-migration state/CAS, but classify both historical spellings alike.
  static bool _isPlayerKey(String key) =>
      key == playerKey ||
      key == 'doc%3Aplayer.json' ||
      key == 'doc%3aplayer.json';
  final Db db;
  final PlaybackSessionService _playback;

  // Unlike the per-lease protocol version this bit never reverts on release,
  // expiry, or takeover. An old player document must not become current again.
  bool _canonical(int userId) => db.query(
    'SELECT 1 FROM playback_sessions WHERE user_id=? AND canonical_player=1',
    [userId],
  ).isNotEmpty;

  ({Object? value, int revision, bool present, bool playbackManaged})
  readVersion(int userId, String key) {
    if (_isPlayerKey(key) && _canonical(userId)) {
      final session = _playback.readSession(userId);
      return (
        value: session.snapshot.toPlayerDocument(),
        revision: session.revision,
        present: true,
        playbackManaged: true,
      );
    }
    final doc = db.readStateVersion(userId, key);
    return (
      value: doc.value,
      revision: doc.revision,
      present: doc.present,
      playbackManaged: false,
    );
  }

  Object? read(int userId, String key) => readVersion(userId, key).value;

  StateWriteResult write(
    int userId,
    String key,
    Object? value, {
    int? expectedRevision,
    String? device,
    String? instance,
  }) => _edit(
    userId,
    key,
    value,
    deleted: false,
    expectedRevision: expectedRevision,
    device: device,
    instance: instance,
  );

  StateWriteResult delete(
    int userId,
    String key, {
    int? expectedRevision,
    String? device,
    String? instance,
  }) => _edit(
    userId,
    key,
    null,
    deleted: true,
    expectedRevision: expectedRevision,
    device: device,
    instance: instance,
  );

  StateWriteResult _edit(
    int userId,
    String key,
    Object? value, {
    required bool deleted,
    int? expectedRevision,
    String? device,
    String? instance,
  }) {
    var result = StateWriteResult.saved;
    db.tx(() {
      if (_isPlayerKey(key)) {
        if (_canonical(userId)) {
          result = StateWriteResult.canonicalPlayer;
          return;
        }
        if (expectedRevision != null &&
            (device == null ||
                instance == null ||
                !_playback.ownsLease(userId, device, instance))) {
          result = StateWriteResult.inactiveDevice;
          return;
        }
      }
      if (expectedRevision != null &&
          db.readStateVersion(userId, key).revision != expectedRevision) {
        result = StateWriteResult.conflict;
        return;
      }
      if (deleted) {
        db.deleteState(userId, key);
      } else {
        db.writeState(userId, key, value);
      }
    });
    return result;
  }
}
