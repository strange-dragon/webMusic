// SQLite storage.
//
// One file under the data dir holds everything the server has to remember:
// accounts, sessions, per-user key/value state (the documents the desktop build
// kept in prefs.json / player.json), the local library index and plugin settings.
//
// WAL mode plus a single writer connection is plenty for a household server: the
// queries are tiny and the audio streaming never touches the database.

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'config.dart';

class Db {
  Db._(this._db, this.config);

  final Database _db;
  final ServerConfig config;

  static Db open(ServerConfig config) {
    final db = sqlite3.open(config.dbPath);
    // WAL keeps reads fast while the scanner writes; NORMAL sync is safe enough
    // for a media index and avoids an fsync per insert.
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA synchronous = NORMAL');
    db.execute('PRAGMA foreign_keys = ON');
    final self = Db._(db, config);
    self._migrate();
    return self;
  }

  void _migrate() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        display_name TEXT NOT NULL DEFAULT '',
        pw_hash TEXT NOT NULL,
        is_admin INTEGER NOT NULL DEFAULT 0,
        disabled INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS sessions (
        token TEXT PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        created_at INTEGER NOT NULL,
        last_seen INTEGER NOT NULL,
        device TEXT NOT NULL DEFAULT ''
      );
    ''');
    // Native clients use revocable API tokens instead of browser cookies.
    // Only a SHA-256 digest is persisted; the plaintext is returned once.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS api_tokens (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        token_hash TEXT NOT NULL UNIQUE,
        created_at INTEGER NOT NULL,
        last_used INTEGER NOT NULL DEFAULT 0,
        expires_at INTEGER
      );
    ''');
    _db.execute(
      'CREATE INDEX IF NOT EXISTS api_tokens_user ON api_tokens(user_id)',
    );
    _db.execute('''
      CREATE TABLE IF NOT EXISTS state (
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        key TEXT NOT NULL,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (user_id, key)
      );
    ''');
    _ensureColumn('state', 'revision', 'INTEGER NOT NULL DEFAULT 1');
    _ensureColumn('state', 'deleted', 'INTEGER NOT NULL DEFAULT 0');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS library (
        path TEXT PRIMARY KEY,
        root TEXT NOT NULL,
        json TEXT NOT NULL,
        modified INTEGER NOT NULL,
        size INTEGER NOT NULL
      );
    ''');
    _db.execute('CREATE INDEX IF NOT EXISTS library_root ON library(root)');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
    ''');
    // Liked songs, per user. The desktop build kept these in memory for the
    // local library, so a restart lost them; the JSON is the whole track as the
    // browser sent it, which keeps the favourites page working without the
    // library having been scanned yet.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS favorites (
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        key TEXT NOT NULL,
        json TEXT NOT NULL,
        added_at INTEGER NOT NULL,
        PRIMARY KEY (user_id, key)
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS favorites_user_time
      ON favorites(user_id, added_at DESC)
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS playback_devices (
        id TEXT PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        platform TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        last_seen_at INTEGER NOT NULL
      );
    ''');
    _db.execute(
      'CREATE INDEX IF NOT EXISTS playback_devices_user ON playback_devices(user_id, last_seen_at DESC)',
    );
    _db.execute('''
      CREATE TABLE IF NOT EXISTS playback_sessions (
        user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        active_device_id TEXT REFERENCES playback_devices(id) ON DELETE SET NULL,
        lease_expires_at INTEGER NOT NULL DEFAULT 0,
        revision INTEGER NOT NULL DEFAULT 0,
        snapshot_json TEXT NOT NULL DEFAULT '{}',
        updated_at INTEGER NOT NULL
      );
    ''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS playback_commands (
        id TEXT PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        target_device_id TEXT NOT NULL REFERENCES playback_devices(id) ON DELETE CASCADE,
        command TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL,
        claimed_at INTEGER,
        completed_at INTEGER,
        result_json TEXT
      );
    ''');
    _ensureColumn(
      'playback_sessions',
      'lease_instance',
      "TEXT NOT NULL DEFAULT ''",
    );
    _ensureColumn(
      'playback_commands',
      'target_instance',
      "TEXT NOT NULL DEFAULT ''",
    );
    _ensureColumn(
      'playback_sessions',
      'authority_version',
      'INTEGER NOT NULL DEFAULT 1',
    );
    _ensureColumn(
      'playback_sessions',
      'canonical_player',
      'INTEGER NOT NULL DEFAULT 0',
    );
    _db.execute("""
      CREATE TABLE IF NOT EXISTS playback_authority_clock(
        user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        revision INTEGER NOT NULL, position_ms INTEGER NOT NULL, observed_playing INTEGER,
        desired_playing INTEGER NOT NULL, duration_ms INTEGER NOT NULL, has_queue INTEGER NOT NULL)
    """);
    _ensureColumn('playback_commands', 'authority_base_revision', 'INTEGER');
    _ensureColumn('playback_commands', 'authority_result_revision', 'INTEGER');
    _ensureColumn('playback_commands', 'authority_transition', 'TEXT');
    _db.execute("""
      CREATE TABLE IF NOT EXISTS playback_authority_intents(
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        intent_id TEXT NOT NULL, fingerprint TEXT NOT NULL, result_revision INTEGER NOT NULL,
        transition TEXT NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY(user_id,intent_id))
    """);
    _db.execute(
      'CREATE INDEX IF NOT EXISTS playback_authority_intents_age ON playback_authority_intents(created_at)',
    );
    // V1 commands reuse the native queue; old clients may never claim them.
    _ensureColumn('playback_sessions', 'control_context', 'TEXT');
    _ensureColumn('playback_sessions', 'control_track', 'TEXT');
    _ensureColumn('playback_commands', 'control_intent', 'TEXT');
    _ensureColumn('playback_commands', 'control_context', 'TEXT');
    _ensureColumn('playback_commands', 'control_grant', 'INTEGER');
    _db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS control_intent_user ON playback_commands(user_id,control_intent) WHERE control_intent IS NOT NULL',
    );
    _db.execute(
      'CREATE TABLE IF NOT EXISTS playback_control_grants(user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE, config_revision INTEGER NOT NULL)',
    );
    _ensureColumn('playback_devices', 'registration_key', 'TEXT');
    _db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS playback_devices_registration '
      'ON playback_devices(user_id, registration_key) WHERE registration_key IS NOT NULL',
    );
    _db.execute(
      'CREATE INDEX IF NOT EXISTS playback_commands_target '
      'ON playback_commands(target_device_id, status, created_at)',
    );
  }

  void _ensureColumn(String table, String column, String definition) {
    if (!_db
        .select('PRAGMA table_info($table)')
        .any((row) => row['name'] == column)) {
      _db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  // ── users ──

  ResultSet query(String sql, [List<Object?> params = const []]) =>
      _db.select(sql, params);

  void run(String sql, [List<Object?> params = const []]) =>
      _db.execute(sql, params);

  int insert(String sql, [List<Object?> params = const []]) {
    _db.execute(sql, params);
    return _db.lastInsertRowId;
  }

  void tx(void Function() body) {
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // ── user state (JSON documents) ──

  Object? readState(int userId, String key) =>
      readStateVersion(userId, key).value;

  ({Object? value, int revision, bool present}) readStateVersion(
    int userId,
    String key,
  ) {
    final rows = query(
      'SELECT value, revision, deleted FROM state WHERE user_id = ? AND key = ?',
      [userId, key],
    );
    if (rows.isEmpty) return (value: null, revision: 0, present: false);
    final row = rows.first;
    final revision = row['revision'] as int;
    if (row['deleted'] == 1)
      return (value: null, revision: revision, present: false);
    try {
      return (
        value: jsonDecode(row['value'] as String),
        revision: revision,
        present: true,
      );
    } on FormatException {
      return (value: null, revision: revision, present: false);
    }
  }

  void writeState(int userId, String key, Object? value) {
    _saveState(userId, key, value, deleted: false);
  }

  void deleteState(int userId, String key) {
    if (!readStateVersion(userId, key).present) return;
    _saveState(userId, key, null, deleted: true);
  }

  void _saveState(
    int userId,
    String key,
    Object? value, {
    required bool deleted,
  }) {
    run(
      'INSERT INTO state(user_id, key, value, updated_at, deleted) VALUES(?,?,?,?,?) '
      'ON CONFLICT(user_id, key) DO UPDATE SET value = excluded.value, '
      'updated_at = excluded.updated_at, deleted = excluded.deleted, revision = state.revision + 1',
      [
        userId,
        key,
        jsonEncode(value),
        DateTime.now().millisecondsSinceEpoch,
        deleted ? 1 : 0,
      ],
    );
  }

  // ── favourites (liked songs) ──

  /// Liked songs, newest first. [limit] 0 returns all of them.
  List<Map<String, Object?>> favorites(int userId, {int limit = 0}) {
    final rows = query(
      'SELECT json FROM favorites WHERE user_id = ? ORDER BY added_at DESC'
      '${limit > 0 ? ' LIMIT $limit' : ''}',
      [userId],
    );
    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      try {
        final j = jsonDecode(r['json'] as String);
        if (j is Map) out.add(j.cast<String, Object?>());
      } catch (_) {
        // A row written by an older build; skip it rather than fail the page.
      }
    }
    return out;
  }

  /// Adds ([on] true) or removes one song. [track] is stored on add so the
  /// favourites page still works before the library has been scanned.
  void setFavorite(
    int userId,
    String key,
    bool on, [
    Map<String, Object?>? track,
  ]) {
    if (!on) {
      run('DELETE FROM favorites WHERE user_id = ? AND key = ?', [userId, key]);
      return;
    }
    run(
      'INSERT INTO favorites(user_id, key, json, added_at) VALUES(?,?,?,?) '
      'ON CONFLICT(user_id, key) DO UPDATE SET json = excluded.json',
      [
        userId,
        key,
        jsonEncode(track ?? const <String, Object?>{}),
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  /// Which of [keys] this user has liked. Chunked: SQLite caps variables per
  /// statement, and a scrolled list can ask about a lot of songs at once.
  Set<String> favoriteKeys(int userId, List<String> keys) {
    if (keys.isEmpty) return const {};
    final out = <String>{};
    for (var i = 0; i < keys.length; i += 400) {
      final end = i + 400 > keys.length ? keys.length : i + 400;
      final chunk = keys.sublist(i, end);
      final marks = List.filled(chunk.length, '?').join(',');
      for (final r in query(
        'SELECT key FROM favorites WHERE user_id = ? AND key IN ($marks)',
        [userId, ...chunk],
      )) {
        out.add(r['key'] as String);
      }
    }
    return out;
  }

  int favoriteCount(int userId) =>
      query('SELECT COUNT(*) AS c FROM favorites WHERE user_id = ?', [
            userId,
          ]).first['c']
          as int;

  String? readMeta(String key) {
    final rows = query('SELECT value FROM meta WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void writeMeta(String key, String value) {
    run(
      'INSERT INTO meta(key, value) VALUES(?,?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  void close() => _db.dispose();
}
