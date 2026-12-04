// Tiny synchronous key/value store for the handful of small JSON documents the
// app persists on every change (prefs, player state, search history…).
//
// The desktop build wrote these as files under the support directory. In the
// browser localStorage is the natural equivalent: synchronous, so the existing
// call sites keep working unchanged, and scoped per user so two accounts in the
// same browser never see each other's data. Documents are namespaced by user id
// and mirrored to the server on a debounce so a second device picks them up.

import 'dart:async';
import 'dart:convert';

import 'local_storage_stub.dart'
    if (dart.library.js_interop) 'local_storage_web.dart';

import 'api.dart';

class Store {
  Store._();
  static final Store instance = Store._();

  /// Set on sign-in; documents are written under `ypm:<userId>:<key>`.
  int userId = 0;

  /// Optional server mirror. Off until the session is known.
  bool syncToServer = false;

  final _localStorage = LocalStorage();
  final _memory = <String, String>{};
  final _pending = <String>{};
  final _pendingDeletes = <String>{};
  Timer? _flushTimer;

  bool get _hasLocalStorage => _localStorage.available;

  String _k(String key) => 'ypm:$userId:$key';

  String? read(String key) {
    final k = _k(key);
    if (_hasLocalStorage) {
      try {
        return _localStorage.getItem(k);
      } catch (_) {}
    }
    return _memory[k];
  }

  /// Reads a browser-local value that must never be mirrored to another device.
  String? readLocal(String key) {
    final k = _k(key);
    if (_hasLocalStorage) {
      try {
        return _localStorage.getItem(k);
      } catch (_) {}
    }
    return _memory[k];
  }

  /// Writes a browser-local value without queuing a server state upload.
  void writeLocal(String key, String value) {
    final k = _k(key);
    _memory[k] = value;
    if (_hasLocalStorage) {
      try {
        _localStorage.setItem(k, value);
      } catch (_) {}
    }
  }

  void removeLocal(String key) {
    final k = _k(key);
    _memory.remove(k);
    if (_hasLocalStorage) {
      try {
        _localStorage.removeItem(k);
      } catch (_) {}
    }
  }

  void write(String key, String value) {
    final k = _k(key);
    _pendingDeletes.remove(key);
    _memory[k] = value;
    if (_hasLocalStorage) {
      try {
        _localStorage.setItem(k, value);
      } catch (_) {
        // Quota exceeded: drop the biggest removable document and retry once.
        _evictOne(k);
        try {
          _localStorage.setItem(k, value);
        } catch (_) {}
      }
    }
    if (syncToServer) _queueUpload(key, value);
  }

  void remove(String key) {
    final k = _k(key);
    _pending.remove(key);
    _memory.remove(k);
    if (_hasLocalStorage) {
      try {
        _localStorage.removeItem(k);
      } catch (_) {}
    }
    if (syncToServer) {
      _pendingDeletes.add(key);
      _flushTimer?.cancel();
      _flushTimer = Timer(const Duration(seconds: 2), () => flush());
    }
  }

  void _evictOne(String keep) {
    try {
      final s = _localStorage;
      for (var i = 0; i < s.length; i++) {
        final k = s.key(i);
        if (k == null || k == keep) continue;
        // Cover/audio caches are the only large entries; they rebuild themselves.
        if (k.contains(':cache:')) {
          s.removeItem(k);
          return;
        }
      }
    } catch (_) {}
  }

  void _queueUpload(String key, String value) {
    _pendingDeletes.remove(key);
    _pending.add(key);
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(seconds: 2), () => flush());
  }

  /// Pushes queued documents to the server. Safe to call on unload.
  Future<void> flush() async {
    _flushTimer?.cancel();
    if (!syncToServer || (_pending.isEmpty && _pendingDeletes.isEmpty)) return;
    final keys = _pending.toList();
    final deletes = _pendingDeletes.toList();
    _pending.clear();
    _pendingDeletes.clear();
    for (final key in deletes) {
      try {
        await Api.instance.deleteState(key);
      } catch (_) {
        _pendingDeletes.add(key);
      }
    }
    for (final key in keys) {
      final raw = read(key);
      if (raw == null) continue;
      Object? value;
      try {
        value = jsonDecode(raw);
      } catch (_) {
        continue;
      }
      try {
        await Api.instance.writeState(key, value);
      } catch (_) {
        // Offline or signed out: localStorage still has it, retry next change.
        _pending.add(key);
      }
    }
  }

  /// Restores the signed-in user's small documents before AppState reads them.
  /// If this browser has local data but the server does not, it is migrated up.
  Future<void> restoreDocuments(int id, Iterable<String> keys) async {
    _flushTimer?.cancel();
    _pending.clear();
    _pendingDeletes.clear();
    userId = id;
    syncToServer = false;
    await Future.wait([for (final key in keys) _restoreOne(key)]);
  }

  Future<void> _restoreOne(String key) async {
    try {
      final remote = await Api.instance.readState(key);
      if (remote != null) {
        _writeLocal(key, jsonEncode(remote));
        return;
      }
      final local = read(key);
      if (local != null) {
        await Api.instance.writeState(key, jsonDecode(local));
      }
    } catch (_) {
      // Keep local state on transient API failure; future edits are synced.
    }
  }

  void _writeLocal(String key, String value) {
    final k = _k(key);
    _memory[k] = value;
    if (_hasLocalStorage) {
      try {
        _localStorage.setItem(k, value);
      } catch (_) {
        _evictOne(k);
        try { _localStorage.setItem(k, value); } catch (_) {}
      }
    }
  }

}
