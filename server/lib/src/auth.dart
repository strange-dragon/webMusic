// Accounts and sessions.
//
// Jellyfin-style: the server owns the accounts, each member of the household has
// their own favourites, playlists, settings and playback position, and the music
// library is shared. A session is an opaque random token in an HttpOnly cookie,
// stored hashed so a database leak doesn't hand out live sessions.
//
// The first launch creates an `admin` account with a random password printed to
// the container log — that line is the only way in until it's changed.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart'
    show HMac, PBKDF2KeyDerivator, Pbkdf2Parameters, SHA256Digest;
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart' show Row;

import 'db.dart';

const _cookieName = 'ypm_session';
const _iterations = 120000;
const _sessionDays = 90;

class User {
  const User({
    required this.id,
    required this.name,
    required this.displayName,
    required this.isAdmin,
  });

  final int id;
  final String name;
  final String displayName;
  final bool isAdmin;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'displayName': displayName,
    'isAdmin': isAdmin,
  };

  factory User.fromRow(Row row) => User(
    id: row['id'] as int,
    name: row['name'] as String,
    displayName: row['display_name'] as String,
    isAdmin: (row['is_admin'] as int) == 1,
  );
}

class Auth {
  Auth(this.db);

  final Db db;
  final _random = Random.secure();

  /// Creates the admin account when the database has no users, and returns the
  /// generated password so the caller can print it once.
  String? ensureFirstAdmin() {
    final count = db.query('SELECT COUNT(*) AS n FROM users').first['n'] as int;
    if (count > 0) return null;
    final password = _readablePassword();
    createUser('admin', password, admin: true);
    return password;
  }

  String _readablePassword() {
    const alphabet = 'abcdefghjkmnpqrstuvwxyz23456789';
    return [
      for (var i = 0; i < 12; i++) alphabet[_random.nextInt(alphabet.length)],
    ].join();
  }

  User createUser(
    String name,
    String password, {
    bool admin = false,
    String displayName = '',
  }) {
    final id = db.insert(
      'INSERT INTO users(name, display_name, pw_hash, is_admin, created_at) '
      'VALUES(?,?,?,?,?)',
      [
        name.trim(),
        displayName,
        _hash(password),
        admin ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
    return User(
      id: id,
      name: name.trim(),
      displayName: displayName,
      isAdmin: admin,
    );
  }

  /// Verifies credentials and returns the account, or null.
  User? verify(String name, String password) {
    final rows = db.query(
      'SELECT * FROM users WHERE name = ? AND disabled = 0',
      [name.trim()],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (!_check(password, row['pw_hash'] as String)) return null;
    return User.fromRow(row);
  }

  User? byId(int id) {
    final rows = db.query('SELECT * FROM users WHERE id = ?', [id]);
    return rows.isEmpty ? null : User.fromRow(rows.first);
  }

  List<User> all() => [
    for (final r in db.query('SELECT * FROM users ORDER BY id')) User.fromRow(r),
  ];

  Future<void> setPassword(int userId, String password) async {
    db.run('UPDATE users SET pw_hash = ? WHERE id = ?', [
      _hash(password),
      userId,
    ]);
    db.run('DELETE FROM sessions WHERE user_id = ?', [userId]);
    db.run('DELETE FROM api_tokens WHERE user_id = ?', [userId]);
  }

  // ── native API tokens ──

  Map<String, Object?> createApiToken(int userId, String name, {int expiresInDays = 90}) {
    final token = 'ypm_api_' + _token();
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + Duration(days: expiresInDays).inMilliseconds;
    final id = db.insert(
      'INSERT INTO api_tokens(user_id, name, token_hash, created_at, expires_at) VALUES(?,?,?,?,?)',
      [userId, name, _digest(token), now, expiresAt],
    );
    return {'id': id, 'name': name, 'createdAt': now, 'lastUsedAt': null, 'expiresAt': expiresAt, 'token': token};
  }

  List<Map<String, Object?>> apiTokens(int userId) => [
    for (final row in db.query('SELECT id, name, created_at, last_used, expires_at FROM api_tokens WHERE user_id = ? ORDER BY created_at DESC', [userId]))
      {'id': row['id'], 'name': row['name'], 'createdAt': row['created_at'], 'lastUsedAt': (row['last_used'] as int) == 0 ? null : row['last_used'], 'expiresAt': row['expires_at']},
  ];

  bool revokeApiToken(int userId, int tokenId) {
    db.run('DELETE FROM api_tokens WHERE id = ? AND user_id = ?', [tokenId, userId]);
    return db.query('SELECT changes() AS n').first['n'] == 1;
  }

  User? _userForApiToken(String token) {
    final rows = db.query(
      'SELECT u.*, t.id AS api_token_id, t.last_used AS api_token_last_used, t.expires_at AS api_token_expires_at FROM api_tokens t JOIN users u ON u.id = t.user_id WHERE t.token_hash = ? AND u.disabled = 0',
      [_digest(token)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = row['api_token_expires_at'] as int?;
    if (expiresAt != null && now >= expiresAt) {
      db.run('DELETE FROM api_tokens WHERE id = ?', [row['api_token_id']]);
      return null;
    }
    if (now - (row['api_token_last_used'] as int) > 300000) {
      db.run('UPDATE api_tokens SET last_used = ? WHERE id = ?', [now, row['api_token_id']]);
    }
    return User.fromRow(row);
  }

  // ── sessions ──

  String createSession(int userId, {String device = ''}) {
    final token = _token();
    final now = DateTime.now().millisecondsSinceEpoch;
    db.run(
      'INSERT INTO sessions(token, user_id, created_at, last_seen, device) '
      'VALUES(?,?,?,?,?)',
      [_digest(token), userId, now, now, device],
    );
    return token;
  }

  void destroySession(String token) {
    db.run('DELETE FROM sessions WHERE token = ?', [_digest(token)]);
  }

  /// Authenticates a request with a native Bearer token or browser cookie.
  /// An explicitly supplied but invalid Authorization header never falls back
  /// to a cookie, avoiding ambiguous credential precedence.
  User? userFor(Request req) {
    final authorization = req.headers['authorization'];
    if (authorization != null) {
      final value = authorization.trim();
      if (!value.toLowerCase().startsWith('bearer ')) return null;
      final token = value.substring(7).trim();
      if (token.isEmpty || token.contains(' ')) return null;
      return _userForApiToken(token);
    }
    return cookieUserFor(req);
  }

  /// Cookie-only authentication for browser-session management operations.
  User? cookieUserFor(Request req) {
    final token = _cookie(req, _cookieName);
    if (token == null || token.isEmpty) return null;
    final rows = db.query(
      'SELECT u.*, s.last_seen AS last_seen, '
      's.created_at AS session_created_at FROM sessions s '
      'JOIN users u ON u.id = s.user_id '
      'WHERE s.token = ? AND u.disabled = 0',
      [_digest(token)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final createdAt = row['session_created_at'] as int;
    if (now - createdAt >= const Duration(days: _sessionDays).inMilliseconds) {
      destroySession(token);
      return null;
    }
    // Touch at most every few minutes: one write per request would be wasteful.
    if (now - (row['last_seen'] as int) > 300000) {
      db.run('UPDATE sessions SET last_seen = ? WHERE token = ?', [
        now,
        _digest(token),
      ]);
    }
    return User.fromRow(row);
  }

  /// Set-Cookie value for a new session.
  String cookieFor(String token, {bool secure = false}) =>
      '$_cookieName=$token; Path=/; HttpOnly; SameSite=Lax; '
      'Max-Age=${_sessionDays * 86400}${secure ? '; Secure' : ''}';

  String clearCookieFor({bool secure = false}) =>
      '$_cookieName=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      '${secure ? '; Secure' : ''}';

  // ── password hashing ──

  String _hash(String password) {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final key = _pbkdf2(password, salt, _iterations);
    return 'pbkdf2\$$_iterations\$${base64Encode(salt)}\$${base64Encode(key)}';
  }

  bool _check(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts.first != 'pbkdf2') return false;
    final iterations = int.tryParse(parts[1]) ?? 0;
    if (iterations <= 0) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final got = _pbkdf2(password, salt, iterations);
    if (got.length != expected.length) return false;
    // Constant-time compare.
    var diff = 0;
    for (var i = 0; i < got.length; i++) {
      diff |= got[i] ^ expected[i];
    }
    return diff == 0;
  }

  static List<int> _pbkdf2(String password, List<int> salt, int iterations) {
    final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(salt), iterations, 32));
    return d.process(Uint8List.fromList(utf8.encode(password)));
  }

  static String _token() {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Session tokens are stored hashed: a database dump doesn't yield live cookies.
  static String _digest(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String? _cookie(Request req, String name) {
    final raw = req.headers['cookie'];
    if (raw == null) return null;
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      if (part.substring(0, i).trim() == name) {
        return part.substring(i + 1).trim();
      }
    }
    return null;
  }
}
, caseSensitive: false)
          .firstMatch(authorization.trim());
      if (match == null) return null;
      return _userForApiToken(match.group(1)!.trim());
    }
    return cookieUserFor(req);
  }

  /// Cookie-only authentication for browser-session management operations.
  User? cookieUserFor(Request req) {
    final token = _cookie(req, _cookieName);
    if (token == null || token.isEmpty) return null;
    final rows = db.query(
      'SELECT u.*, s.last_seen AS last_seen, '
      's.created_at AS session_created_at FROM sessions s '
      'JOIN users u ON u.id = s.user_id '
      'WHERE s.token = ? AND u.disabled = 0',
      [_digest(token)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final createdAt = row['session_created_at'] as int;
    if (now - createdAt >= const Duration(days: _sessionDays).inMilliseconds) {
      destroySession(token);
      return null;
    }
    // Touch at most every few minutes: one write per request would be wasteful.
    if (now - (row['last_seen'] as int) > 300000) {
      db.run('UPDATE sessions SET last_seen = ? WHERE token = ?', [
        now,
        _digest(token),
      ]);
    }
    return User.fromRow(row);
  }

  /// Set-Cookie value for a new session.
  String cookieFor(String token, {bool secure = false}) =>
      '$_cookieName=$token; Path=/; HttpOnly; SameSite=Lax; '
      'Max-Age=${_sessionDays * 86400}${secure ? '; Secure' : ''}';

  String clearCookieFor({bool secure = false}) =>
      '$_cookieName=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      '${secure ? '; Secure' : ''}';

  // ── password hashing ──

  String _hash(String password) {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final key = _pbkdf2(password, salt, _iterations);
    return 'pbkdf2\$$_iterations\$${base64Encode(salt)}\$${base64Encode(key)}';
  }

  bool _check(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts.first != 'pbkdf2') return false;
    final iterations = int.tryParse(parts[1]) ?? 0;
    if (iterations <= 0) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final got = _pbkdf2(password, salt, iterations);
    if (got.length != expected.length) return false;
    // Constant-time compare.
    var diff = 0;
    for (var i = 0; i < got.length; i++) {
      diff |= got[i] ^ expected[i];
    }
    return diff == 0;
  }

  static List<int> _pbkdf2(String password, List<int> salt, int iterations) {
    final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(salt), iterations, 32));
    return d.process(Uint8List.fromList(utf8.encode(password)));
  }

  static String _token() {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Session tokens are stored hashed: a database dump doesn't yield live cookies.
  static String _digest(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String? _cookie(Request req, String name) {
    final raw = req.headers['cookie'];
    if (raw == null) return null;
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      if (part.substring(0, i).trim() == name) {
        return part.substring(i + 1).trim();
      }
    }
    return null;
  }
}
, caseSensitive: false)
          .firstMatch(authorization.trim());
      if (match == null) return null;
      return _userForApiToken(match.group(1)!.trim());
    }
    return cookieUserFor(req);
  }

  /// Cookie-only authentication for browser-session management operations.
  User? cookieUserFor(Request req) {
    final token = _cookie(req, _cookieName);
    if (token == null || token.isEmpty) return null;
    final rows = db.query(
      'SELECT u.*, s.last_seen AS last_seen, '
      's.created_at AS session_created_at FROM sessions s '
      'JOIN users u ON u.id = s.user_id '
      'WHERE s.token = ? AND u.disabled = 0',
      [_digest(token)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final createdAt = row['session_created_at'] as int;
    if (now - createdAt >= const Duration(days: _sessionDays).inMilliseconds) {
      destroySession(token);
      return null;
    }
    // Touch at most every few minutes: one write per request would be wasteful.
    if (now - (row['last_seen'] as int) > 300000) {
      db.run('UPDATE sessions SET last_seen = ? WHERE token = ?', [
        now,
        _digest(token),
      ]);
    }
    return User.fromRow(row);
  }

  /// Set-Cookie value for a new session.
  String cookieFor(String token, {bool secure = false}) =>
      '$_cookieName=$token; Path=/; HttpOnly; SameSite=Lax; '
      'Max-Age=${_sessionDays * 86400}${secure ? '; Secure' : ''}';

  String clearCookieFor({bool secure = false}) =>
      '$_cookieName=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      '${secure ? '; Secure' : ''}';

  // ── password hashing ──

  String _hash(String password) {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final key = _pbkdf2(password, salt, _iterations);
    return 'pbkdf2\$$_iterations\$${base64Encode(salt)}\$${base64Encode(key)}';
  }

  bool _check(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts.first != 'pbkdf2') return false;
    final iterations = int.tryParse(parts[1]) ?? 0;
    if (iterations <= 0) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final got = _pbkdf2(password, salt, iterations);
    if (got.length != expected.length) return false;
    // Constant-time compare.
    var diff = 0;
    for (var i = 0; i < got.length; i++) {
      diff |= got[i] ^ expected[i];
    }
    return diff == 0;
  }

  static List<int> _pbkdf2(String password, List<int> salt, int iterations) {
    final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(salt), iterations, 32));
    return d.process(Uint8List.fromList(utf8.encode(password)));
  }

  static String _token() {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Session tokens are stored hashed: a database dump doesn't yield live cookies.
  static String _digest(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String? _cookie(Request req, String name) {
    final raw = req.headers['cookie'];
    if (raw == null) return null;
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      if (part.substring(0, i).trim() == name) {
        return part.substring(i + 1).trim();
      }
    }
    return null;
  }
}
, caseSensitive: false)
          .firstMatch(authorization.trim());
      if (match == null) return null;
      return _userForApiToken(match.group(1)!.trim());
    }
    return cookieUserFor(req);
  }

  /// Cookie-only authentication for browser-session management operations.
  User? cookieUserFor(Request req) {
    final token = _cookie(req, _cookieName);
    if (token == null || token.isEmpty) return null;
    final rows = db.query(
      'SELECT u.*, s.last_seen AS last_seen, '
      's.created_at AS session_created_at FROM sessions s '
      'JOIN users u ON u.id = s.user_id '
      'WHERE s.token = ? AND u.disabled = 0',
      [_digest(token)],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final createdAt = row['session_created_at'] as int;
    if (now - createdAt >= const Duration(days: _sessionDays).inMilliseconds) {
      destroySession(token);
      return null;
    }
    // Touch at most every few minutes: one write per request would be wasteful.
    if (now - (row['last_seen'] as int) > 300000) {
      db.run('UPDATE sessions SET last_seen = ? WHERE token = ?', [
        now,
        _digest(token),
      ]);
    }
    return User.fromRow(row);
  }

  /// Set-Cookie value for a new session.
  String cookieFor(String token, {bool secure = false}) =>
      '$_cookieName=$token; Path=/; HttpOnly; SameSite=Lax; '
      'Max-Age=${_sessionDays * 86400}${secure ? '; Secure' : ''}';

  String clearCookieFor({bool secure = false}) =>
      '$_cookieName=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0'
      '${secure ? '; Secure' : ''}';

  // ── password hashing ──

  String _hash(String password) {
    final salt = List<int>.generate(16, (_) => _random.nextInt(256));
    final key = _pbkdf2(password, salt, _iterations);
    return 'pbkdf2\$$_iterations\$${base64Encode(salt)}\$${base64Encode(key)}';
  }

  bool _check(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts.first != 'pbkdf2') return false;
    final iterations = int.tryParse(parts[1]) ?? 0;
    if (iterations <= 0) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final got = _pbkdf2(password, salt, iterations);
    if (got.length != expected.length) return false;
    // Constant-time compare.
    var diff = 0;
    for (var i = 0; i < got.length; i++) {
      diff |= got[i] ^ expected[i];
    }
    return diff == 0;
  }

  static List<int> _pbkdf2(String password, List<int> salt, int iterations) {
    final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(salt), iterations, 32));
    return d.process(Uint8List.fromList(utf8.encode(password)));
  }

  static String _token() {
    final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Session tokens are stored hashed: a database dump doesn't yield live cookies.
  static String _digest(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String? _cookie(Request req, String name) {
    final raw = req.headers['cookie'];
    if (raw == null) return null;
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      if (part.substring(0, i).trim() == name) {
        return part.substring(i + 1).trim();
      }
    }
    return null;
  }
}
