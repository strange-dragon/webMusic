// Synchronous browser documents plus a per-account, durable sync journal.
// The draft and its base revision live in one localStorage entry, so an
// interrupted request, tab reload, or sign-out cannot drop a pending mutation.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'local_storage_stub.dart'
    if (dart.library.js_interop) 'local_storage_web.dart';

import 'api.dart';

class Store {
  Store({Api? api, LocalStorage? storage})
    : _api = api ?? Api.instance,
      _disk = storage ?? LocalStorage();

  static final Store instance = Store();
  static const documentKeys = [
    'doc:prefs.json',
    'doc:player.json',
    'doc:search_history.json',
  ];
  static const playerKey = 'doc:player.json';

  final Api _api;
  final LocalStorage _disk;
  final _memory = <String, String>{};
  final _writeFailures = <String>{};
  late final _writer = _randomId();
  final _changes = StreamController<void>.broadcast();
  final _random = Random.secure();
  Timer? _timer;
  int _generation = 0;
  int? _flushing;
  int _retrySeconds = 2;
  int _sessionVersion = -1;
  int _userId = 0;
  int get userId => _userId;
  bool _enabled = false;
  bool _canonicalPlayer = false;

  /// Cache only the verified, paused-resume representation for this account.
  /// After activation no sync journal may upload a second player document.
  void adoptPlaybackProjection(
    int account,
    Map<String, Object?> playerDocument,
  ) {
    if (!_enabled || !_current(account, _generation)) return;
    _cachePlaybackProjection(account, playerDocument);
  }

  String _projectionKey(int account) => _key(account, 'playback-resume-v2');

  void _cachePlaybackProjection(int account, Map<String, Object?> doc) {
    // A tab running an older client can still edit its own legacy localStorage
    // key. Keep the verified projection in a separate account-scoped slot.
    final key = _projectionKey(account);
    final encoded = jsonEncode(doc);
    if (_raw(key) != encoded) _save(key, encoded);
    final pending = _draft(account, playerKey);
    _canonicalPlayer = true;
    if (pending != null) {
      _saveDraft(account, playerKey, null);
      if (pending.conflict != null) _changes.add(null);
    }
  }

  ({String device, String instance})? Function()? playerAuthority;

  Stream<void> get changes => _changes.stream;

  String _key(int account, String key) => 'ypm:$account:$key';
  String _draftKey(int account, String key) => _key(account, 'sync-draft:$key');
  String _revisionKey(int account, String key) =>
      _key(account, 'sync-revision:$key');

  String? _raw(String key) {
    if (_disk.available && !_writeFailures.contains(key)) {
      try {
        return _disk.getItem(key);
      } catch (_) {}
    }
    return _memory[key];
  }

  void _save(String key, String? value) {
    if (value == null) {
      _memory.remove(key);
      if (_disk.available) {
        try {
          _disk.removeItem(key);
          _writeFailures.remove(key);
        } catch (_) {
          _writeFailures.add(key);
        }
      }
      return;
    }
    _memory[key] = value;
    if (!_disk.available) return;
    try {
      _disk.setItem(key, value);
      _writeFailures.remove(key);
    } catch (_) {
      try {
        for (var i = 0; i < _disk.length; i++) {
          final cached = _disk.key(i);
          if (cached != null && cached != key && cached.contains(':cache:')) {
            _disk.removeItem(cached);
            break;
          }
        }
        _disk.setItem(key, value);
        _writeFailures.remove(key);
      } catch (_) {
        _writeFailures.add(key);
      }
    }
  }

  _Draft? _draft(int account, String key) {
    final raw = _raw(_draftKey(account, key));
    if (raw == null) return null;
    try {
      return _Draft.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return null;
    }
  }

  void _saveDraft(int account, String key, _Draft? draft) => _save(
    _draftKey(account, key),
    draft == null ? null : jsonEncode(draft.toJson()),
  );

  String? read(String key) {
    if (key == playerKey && _canonicalPlayer) {
      return _raw(_projectionKey(userId));
    }
    final pending = _draft(userId, key);
    return pending == null ? readLocal(key) : pending.value;
  }

  String? readLocal(String key) => _raw(_key(userId, key));
  void writeLocal(String key, String value) => _save(_key(userId, key), value);
  void removeLocal(String key) => _save(_key(userId, key), null);

  void write(String key, String value) => _edit(key, value);
  void remove(String key) => _edit(key, null);

  void _edit(String key, String? value) {
    final account = userId;
    if (key == playerKey && _canonicalPlayer) return;
    if (account <= 0 || !documentKeys.contains(key)) {
      _save(_key(account, key), value);
      return;
    }
    final old = _draft(account, key);
    if ((old == null ? _raw(_key(account, key)) : old.value) == value) return;
    final revision = int.tryParse(_raw(_revisionKey(account, key)) ?? '');
    final draft = _Draft(
      id: _randomId(),
      writer: _writer,
      value: value,
      base: old == null ? revision : old.base,
      conflict: old?.conflict,
    );
    _saveDraft(account, key, draft);
    _save(_key(account, key), value);
    _schedule();
  }

  String _randomId() =>
      base64Url.encode(List.generate(16, (_) => _random.nextInt(256)));

  bool _current(int owner, int generation) =>
      userId == owner &&
      _generation == generation &&
      _api.user?.id == owner &&
      _api.sessionVersion == _sessionVersion;

  void deactivate() {
    _enabled = false;
    _canonicalPlayer = false;
    _generation++;
    _timer?.cancel();
    playerAuthority = null;
  }

  /// Restores only the bound account. Pending edits are never replaced by a
  /// server read. Sign-out and subsequent sign-in invalidate all old I/O.
  Future<bool> restoreDocuments(int account, Iterable<String> keys) async {
    deactivate();
    final generation = _generation;
    _userId = account;
    _canonicalPlayer = _raw(_projectionKey(account)) != null;
    _sessionVersion = _api.sessionVersion;
    await Future.wait([
      for (final key in keys) _restoreOne(account, generation, key),
    ]);
    if (!_current(account, generation)) return false;
    _enabled = true;
    _retrySeconds = 2;
    _changes.add(null);
    _schedule();
    return true;
  }

  Future<void> _restoreOne(int account, int generation, String key) async {
    if (!_current(account, generation) ||
        (key != playerKey && _draft(account, key) != null)) {
      return;
    }
    try {
      final remote = await _api.readStateDocument(account, key);
      if (!_current(account, generation)) return;
      if (key == playerKey) {
        if (remote.playbackManaged) {
          final value = remote.value;
          if (value is Map<String, Object?>) {
            _cachePlaybackProjection(account, value);
          }
          return;
        }
        // The server may have rolled back to a pre-v2 database; in that case
        // resume its ordinary legacy journal, not a projection from newer data.
        if (_canonicalPlayer) {
          _canonicalPlayer = false;
          _save(_projectionKey(account), null);
        }
      }
      if (_draft(account, key) != null) return;
      final local = _raw(_key(account, key));
      if (!remote.present && remote.revision == 0 && local != null) {
        _saveDraft(
          account,
          key,
          _Draft(id: _randomId(), writer: _writer, value: local, base: 0),
        );
      } else {
        _save(
          _key(account, key),
          remote.present ? jsonEncode(remote.value) : null,
        );
      }
      _save(_revisionKey(account, key), '${remote.revision}');
    } catch (_) {
      // An unreachable server cannot invalidate this browser's saved documents.
    }
  }

  List<String> get conflicts => [
    for (final key in documentKeys)
      if (!(key == playerKey && _canonicalPlayer) &&
          _draft(userId, key)?.conflict != null)
        key,
  ];

  /// User explicitly chose to keep the browser's draft over the known server
  /// version. If the remote changes again, the conflict is surfaced again.
  Future<void> keepLocal(String key) async {
    if (key == playerKey && _canonicalPlayer) return;
    final account = userId;
    if (!_enabled || !_current(account, _generation)) return;
    final draft = _draft(account, key);
    if (draft == null || draft.conflict == null) return;
    _saveDraft(
      account,
      key,
      _Draft(
        id: _randomId(),
        writer: _writer,
        value: draft.value,
        base: draft.conflict,
      ),
    );
    _changes.add(null);
    await flush();
  }

  void _schedule({int seconds = 2}) {
    if (!_enabled) return;
    _timer?.cancel();
    _timer = Timer(Duration(seconds: seconds), flush);
  }

  bool _eligible(String key) =>
      key != playerKey ||
      (!_canonicalPlayer && playerAuthority?.call() != null);

  Future<void> flush() async {
    final account = userId;
    final generation = _generation;
    if (!_enabled ||
        !_current(account, generation) ||
        _flushing == generation) {
      return;
    }
    _timer?.cancel();
    _flushing = generation;
    var failed = false;
    try {
      for (final key in documentKeys) {
        if (!_current(account, generation)) return;
        final draft = _draft(account, key);
        if (draft == null || draft.conflict != null || !_eligible(key)) {
          continue;
        }
        try {
          await _flushOne(account, generation, key, draft);
        } catch (_) {
          failed = true;
        }
      }
    } finally {
      if (_flushing == generation) _flushing = null;
      if (_current(account, generation) && _enabled) {
        _retrySeconds = failed ? min(_retrySeconds * 2, 30) : 2;
        if (documentKeys.any((key) {
          final draft = _draft(account, key);
          return _eligible(key) && draft != null && draft.conflict == null;
        })) {
          _schedule(seconds: _retrySeconds);
        }
      }
    }
  }

  Future<void> _flushOne(
    int account,
    int generation,
    String key,
    _Draft draft,
  ) async {
    bool current() => _current(account, generation);
    bool unchanged() => _draft(account, key)?.id == draft.id;
    var base = draft.base;
    if (base == null) {
      final fresh = await _api.readStateDocument(account, key);
      if (!current() || !unchanged() || !_eligible(key)) return;
      if (key == playerKey &&
          fresh.playbackManaged &&
          fresh.value is Map<String, Object?>) {
        _cachePlaybackProjection(account, fresh.value as Map<String, Object?>);
        return;
      }
      if (fresh.revision > 0) {
        _handleConflict(account, key, draft, fresh);
        return;
      }
      base = 0;
    }
    try {
      final playback = key == playerKey ? playerAuthority?.call() : null;
      if (key == playerKey && playback == null) return;
      final saved = await _api.saveStateDocument(
        account,
        key,
        base,
        draft: draft.value,
        playback: playback,
      );
      if (!current() || (key == playerKey && _canonicalPlayer)) return;
      final pending = _draft(account, key);
      if (pending == null) return;
      if (pending.id == draft.id) {
        _save(_revisionKey(account, key), '${saved.revision}');
        _saveDraft(account, key, null);
      } else if (pending.writer == draft.writer &&
          pending.base == draft.base &&
          pending.conflict == null) {
        // A newer edit became pending during this upload. Rebase that draft,
        // never acknowledge it as sent; it is the next value to upload.
        _save(_revisionKey(account, key), '${saved.revision}');
        _saveDraft(
          account,
          key,
          _Draft(
            id: pending.id,
            writer: pending.writer,
            value: pending.value,
            base: saved.revision,
          ),
        );
      }
    } on ApiException catch (error) {
      if (key == playerKey && error.code == 'player_state_managed') {
        final fresh = await _api.readStateDocument(account, key);
        if (current() &&
            !_canonicalPlayer &&
            fresh.playbackManaged &&
            fresh.value is Map<String, Object?>) {
          _cachePlaybackProjection(
            account,
            fresh.value as Map<String, Object?>,
          );
        }
        return;
      }
      if (error.code != 'state_conflict') rethrow;
      if (!current() || !unchanged()) return;
      final fresh = await _api.readStateDocument(account, key);
      if (current() && unchanged() && _eligible(key)) {
        _handleConflict(account, key, draft, fresh);
      }
    }
  }

  void _handleConflict(
    int account,
    String key,
    _Draft draft,
    StateDocument fresh,
  ) {
    final remoteValue = fresh.present ? jsonEncode(fresh.value) : null;
    if (remoteValue == draft.value) {
      // An identical value (e.g. our previous response was lost) needs no merge.
      _save(_revisionKey(account, key), '${fresh.revision}');
      _saveDraft(account, key, null);
      return;
    }
    _saveDraft(
      account,
      key,
      _Draft(
        id: draft.id,
        writer: draft.writer,
        value: draft.value,
        base: draft.base,
        conflict: fresh.revision,
      ),
    );
    _changes.add(null);
  }
}

class _Draft {
  const _Draft({
    required this.id,
    required this.writer,
    required this.value,
    this.base,
    this.conflict,
  });
  final String id;
  final String writer;
  final String? value;
  final int? base;
  final int? conflict;

  factory _Draft.fromJson(Map<String, Object?> json) => _Draft(
    id: json['id'] as String,
    writer: json['writer'] as String,
    value: json['value'] as String?,
    base: json['base'] as int?,
    conflict: json['conflict'] as int?,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'writer': writer,
    'value': value,
    'base': base,
    'conflict': conflict,
  };
}
