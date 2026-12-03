// SWR cache: serve what's cached (even stale), refetch in the background when
// stale, swap in the new data.
//
// Same contract and the same call sites as the desktop build, but the store is
// memory-only: in a browser every reload starts a new process anyway, and the
// plugin data is cheap to refetch over a LAN. If a deployment wants persistence
// later, the obvious place is the server (it already owns per-user storage).

import 'dart:async';

/// Freshness for one kind of data.
class CachePolicy {
  const CachePolicy({
    required this.fresh,
    required this.maxAge,
    this.persist = true,
  });

  /// Used as-is within this long after fetching, no refetch.
  final Duration fresh;

  /// Anything older is not served at all.
  final Duration maxAge;

  /// Kept for API compatibility with the desktop store; irrelevant in memory.
  final bool persist;
}

/// A cached value plus when it was fetched.
class CacheEntry {
  CacheEntry(this.data, this.at);

  final Object? data;
  final DateTime at;

  /// Decodes on demand; the same raw JSON is decoded once and then reused.
  Object? _decoded;
  bool _didDecode = false;

  T value<T>(T Function(Object? raw) decode) {
    if (!_didDecode) {
      _decoded = decode(data);
      _didDecode = true;
    }
    return _decoded as T;
  }
}

class SwrStore {
  SwrStore({
    this.dir = '',
    this.maxBytes = 200 << 20,
    this.version = 1,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Unused on the web; kept so call sites can pass a path unchanged.
  final String dir;
  final int maxBytes;
  final int version;
  final DateTime Function() _now;

  final Map<String, CacheEntry> _mem = {};
  final Map<String, Future<Object?>> _inflight = {};
  final Map<String, (DateTime, int)> _backoff = {};

  final _changes = StreamController<String>.broadcast(sync: true);
  Stream<String> get changes => _changes.stream;

  // ── Read ──

  CacheEntry? peek(String key, CachePolicy policy) {
    final e = _mem[key];
    if (e == null) return null;
    if (_now().difference(e.at) > policy.maxAge) return null;
    return e;
  }

  Future<CacheEntry?> read(String key, CachePolicy policy) async =>
      peek(key, policy);

  /// [key] is not fresh (missing, or past fresh).
  bool isStale(String key, CachePolicy policy) {
    final e = peek(key, policy);
    return e == null || _now().difference(e.at) >= policy.fresh;
  }

  // ── Fetch ──

  /// Fetches new data: if the same key is already being fetched, waits for that one.
  Future<Object?> fetch(
    String key,
    CachePolicy policy,
    Future<Object?> Function() load,
  ) {
    final going = _inflight[key];
    if (going != null) return going;
    late final Future<Object?> f;
    bool current() => identical(_inflight[key], f);
    f = () async {
      await null; // register first, then start
      try {
        final data = await load();
        if (current()) {
          _backoff.remove(key);
          _put(key, data, policy);
        }
        return data;
      } catch (_) {
        if (current()) {
          final n = (_backoff[key]?.$2 ?? 0) + 1;
          final wait = Duration(seconds: 5 << (n - 1).clamp(0, 6));
          _backoff[key] = (
            _now().add(wait > _maxBackoff ? _maxBackoff : wait),
            n,
          );
        }
        rethrow;
      } finally {
        if (current()) _inflight.remove(key);
      }
    }();
    _inflight[key] = f;
    return f;
  }

  static const _maxBackoff = Duration(minutes: 5);

  /// Refetches in the background when stale. Returns whether a request was sent.
  bool revalidate(
    String key,
    CachePolicy policy,
    Future<Object?> Function() load,
  ) {
    if (_inflight.containsKey(key)) return true;
    if (!isStale(key, policy)) return false;
    final b = _backoff[key];
    if (b != null && _now().isBefore(b.$1)) return false;
    fetch(key, policy, load).ignore();
    return true;
  }

  // ── Write ──

  void _put(String key, Object? data, CachePolicy policy) {
    _mem[key] = CacheEntry(data, _now());
    _changes.add(key);
  }

  void put(String key, CachePolicy policy, Object? data) {
    _inflight.remove(key);
    _backoff.remove(key);
    _put(key, data, policy);
  }

  /// Optimistic update of cached content. Returns the previous value for [restore].
  Object? mutate(
    String key,
    CachePolicy policy,
    Object? Function(Object? raw) update,
  ) {
    final old = peek(key, policy);
    if (old == null) return null;
    _mem[key] = CacheEntry(update(old.data), old.at);
    _changes.add(key);
    return old.data;
  }

  void restore(String key, CachePolicy policy, Object? raw) =>
      mutate(key, policy, (_) => raw);

  void invalidate(String prefix) {
    _inflight.removeWhere((k, _) => k.startsWith(prefix));
    _backoff.removeWhere((k, _) => k.startsWith(prefix));
    final gone = _mem.keys.where((k) => k.startsWith(prefix)).toList();
    for (final k in gone) {
      _mem.remove(k);
    }
    for (final k in gone) {
      _changes.add(k);
    }
  }

  /// Invalidates every key accepted by [matches], including pending requests and retry backoff.
  void invalidateWhere(bool Function(String key) matches) {
    _inflight.removeWhere((key, _) => matches(key));
    _backoff.removeWhere((key, _) => matches(key));
    final gone = _mem.keys.where(matches).toList();
    for (final key in gone) {
      _mem.remove(key);
    }
    for (final key in gone) {
      _changes.add(key);
    }
  }

  Future<void> clear() async {
    _inflight.clear();
    _backoff.clear();
    final keys = _mem.keys.toList();
    _mem.clear();
    for (final k in keys) {
      _changes.add(k);
    }
  }

  Future<int> size() async => _mem.length;

  Future<void> trim() async {}

  Future<void> flush() async {}

  void dropMemory() => _mem.clear();

  void dispose() {
    _changes.close();
  }
}
