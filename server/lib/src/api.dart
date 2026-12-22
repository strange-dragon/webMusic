// Shared HTTP plumbing for the /api routes: JSON in/out, the session guard and
// the small helpers every area needs.

import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'auth.dart';
import 'db.dart';
import '../services/user_state_service.dart';

Response json(Object? body, {int status = 200, Map<String, String>? headers}) =>
    Response(
      status,
      body: jsonEncode(body),
      headers: {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
        ...?headers,
      },
    );

String _errorCode(int status) => switch (status) {
  400 => 'bad_request',
  401 => 'unauthorized',
  403 => 'forbidden',
  404 => 'not_found',
  409 => 'conflict',
  413 => 'payload_too_large',
  422 => 'validation_error',
  429 => 'rate_limited',
  502 => 'upstream_error',
  503 => 'unavailable',
  504 => 'timeout',
  _ when status >= 500 => 'internal_error',
  _ => 'request_error',
};

Response jsonError(int status, String message, {String? code}) => json({
  'error': message,
  'code': code ?? _errorCode(status),
}, status: status);

Future<Map<String, Object?>> readJson(Request req) async {
  final raw = await req.readAsString();
  if (raw.trim().isEmpty) return const {};
  try {
    final j = jsonDecode(raw);
    return j is Map<String, Object?> ? j : const {};
  } on FormatException {
    return const {};
  }
}

/// Registers the routes that need no session, plus a wrapper that enforces one
/// for everything else.
class ApiRouter {
  ApiRouter(this.auth, this.db) : state = UserStateService(db);

  final Auth auth;
  final Db db;
  final UserStateService state;

  /// Upper bound for a single document stored under /api/state, so a
  /// signed-in user cannot grow the SQLite file without limit.
  static const maxStateBytes = 256 * 1024;

  /// Login throttling: after this many consecutive failures for one account,
  /// further attempts are refused for a while — even with correct credentials —
  /// so online password guessing cannot run at full speed.
  static const loginMaxAttempts = 5;
  static const loginLockoutSeconds = 60;

  /// Millisecond timestamp of the most recent failure, keyed by account name.
  /// Static so tests can reset it; in-memory only, which is fine: a restart
  /// simply clears the lockout.
  static final Map<String, ({int count, int lastAt})> _loginFailures = {};

  /// Clears the login lockout state (used by tests and by restarts).
  static void resetLoginLockout() {
    _loginFailures.clear();
  }

  /// Millisecond timestamp of the last failed login, applied to every locked
  /// account — a test hook for simulating time passing.
  static set lastLoginFailureAt(int value) {
    for (final name in _loginFailures.keys.toList()) {
      _loginFailures[name] = (
        count: _loginFailures[name]!.count,
        lastAt: value,
      );
    }
  }

  bool _loginLocked(String name) {
    final failure = _loginFailures[name];
    if (failure == null) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final windowMs = loginLockoutSeconds * 1000;
    if (now - failure.lastAt > windowMs || failure.count < loginMaxAttempts) {
      return false;
    }
    return true;
  }

  int _loginRetryAfterSeconds(String name) {
    final failure = _loginFailures[name];
    if (failure == null) return loginLockoutSeconds;
    final elapsed =
        (DateTime.now().millisecondsSinceEpoch - failure.lastAt) / 1000;
    final remain = loginLockoutSeconds - elapsed.ceil();
    return remain < 1 ? 1 : remain;
  }

  void _recordLoginFailure(String name) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final previous = _loginFailures[name];
    final inWindow =
        previous != null && now - previous.lastAt <= loginLockoutSeconds * 1000;
    _loginFailures[name] = (
      count: inWindow ? previous.count + 1 : 1,
      lastAt: now,
    );
  }

  void _recordLoginSuccess(String name) {
    _loginFailures.remove(name);
  }

  /// Wraps a handler so it only runs for a signed-in user.
  Handler authed(Future<Response> Function(Request req, User user) handler) {
    return (Request req) async {
      final user = auth.userFor(req);
      if (user == null) return jsonError(401, '未登录或登录已过期');
      final account = req.headers['x-ypm-account'];
      if (account != null && account != user.id.toString()) {
        return jsonError(409, '登录账号已更改', code: 'account_changed');
      }
      return handler(req, user);
    };
  }

  /// Cookie-only guard for credential management. A bearer token must not be
  /// able to mint or revoke other long-lived credentials.
  Handler cookieAuthed(
    Future<Response> Function(Request req, User user) handler,
  ) {
    return (Request req) async {
      final user = auth.cookieUserFor(req);
      if (user == null) return jsonError(401, '需要浏览器登录会话');
      return handler(req, user);
    };
  }

  /// Wraps a handler so it only runs for an administrator.
  Handler admin(Future<Response> Function(Request req, User user) handler) {
    return authed((req, user) async {
      if (!user.isAdmin) return jsonError(403, '需要管理员权限');
      return handler(req, user);
    });
  }

  /// Registers every session-scoped route on the server's router. Called once,
  /// after the public routes, so `/api/health` &c. keep priority.
  void install(Router router) {
    // Keep the original /api/* endpoints stable while exposing the same
    // transport contract under /api/v1/* for native clients.
    router.all('/api/v1/<path|.*>', (req, path) {
      // A fresh Request clears Shelf Router's handlerPath metadata; change()
      // cannot rewrite a request outside the matched /api/v1/* prefix.
      return router.call(
        Request(
          req.method,
          req.requestedUri.replace(path: '/api/$path'),
          headers: req.headers,
          body: req.read(),
          protocolVersion: req.protocolVersion,
          context: req.context,
        ),
      );
    });
    // ── session ──
    router.post('/api/login', (Request req) async {
      final body = await readJson(req);
      final name = '${body['name'] ?? ''}';
      final password = '${body['password'] ?? ''}';
      if (name.isEmpty || password.isEmpty) {
        return jsonError(400, '请输入用户名和密码');
      }
      if (_loginLocked(name)) {
        return json({
          'error': '失败次数过多，请稍后再试',
          'code': 'rate_limited',
          'retryAfterSeconds': _loginRetryAfterSeconds(name),
        }, status: 429);
      }
      final user = auth.verify(name, password);
      if (user == null) {
        _recordLoginFailure(name);
        return jsonError(401, '用户名或密码不正确');
      }
      _recordLoginSuccess(name);
      final token = auth.createSession(
        user.id,
        device: req.headers['user-agent'] ?? '',
      );
      return json(
        {'user': user.toJson()},
        headers: {
          'set-cookie': auth.cookieFor(token, secure: _secureRequest(req)),
        },
      );
    });

    router.post('/api/logout', (Request req) async {
      final token = _sessionToken(req);
      if (token != null) auth.destroySession(token);
      return json(
        const {'ok': true},
        headers: {
          'set-cookie': auth.clearCookieFor(secure: _secureRequest(req)),
        },
      );
    });

    router.get(
      '/api/me',
      authed((req, user) async => json({'user': user.toJson()})),
    );

    // ── native API credentials (browser session only) ──
    router.get(
      '/api/tokens',
      cookieAuthed(
        (req, user) async => json({'tokens': auth.apiTokens(user.id)}),
      ),
    );

    router.post(
      '/api/tokens',
      cookieAuthed((req, user) async {
        final body = await readJson(req);
        final name = '${body['name'] ?? ''}'.trim();
        final days = body['expiresInDays'] is num
            ? (body['expiresInDays'] as num).toInt()
            : 90;
        if (name.isEmpty || name.length > 64) {
          return jsonError(400, '设备名称长度必须为 1–64 个字符');
        }
        if (days < 1 || days > 365) {
          return jsonError(400, 'Token 有效期必须为 1–365 天');
        }
        final token = auth.createApiToken(user.id, name, expiresInDays: days);
        return json(token, status: 201);
      }),
    );

    router.delete(
      '/api/tokens',
      cookieAuthed((req, user) async {
        final id = int.tryParse(req.url.queryParameters['id'] ?? '');
        if (id == null || id <= 0) {
          return jsonError(400, '缺少有效的 Token ID');
        }
        if (!auth.revokeApiToken(user.id, id)) {
          return jsonError(404, 'API Token 不存在');
        }
        return json({'ok': true});
      }),
    );

    // ── users (admin) ──
    router.get(
      '/api/users',
      admin((req, user) async {
        return json({
          'users': [for (final u in auth.all()) u.toJson()],
        });
      }),
    );

    router.post(
      '/api/users',
      admin((req, user) async {
        final body = await readJson(req);
        final name = '${body['name'] ?? ''}'.trim();
        final password = '${body['password'] ?? ''}';
        if (name.isEmpty || password.length < 12) {
          return jsonError(400, '用户名不能为空，密码至少 12 位');
        }
        try {
          final created = auth.createUser(
            name,
            password,
            admin: body['isAdmin'] == true,
          );
          return json({'user': created.toJson()}, status: 201);
        } catch (e) {
          return jsonError(409, '用户名已存在');
        }
      }),
    );

    router.post(
      '/api/users/<id|int>/password',
      admin((req, user) async {
        final id = int.parse(req.params['id']!);
        final body = await readJson(req);
        final password = '${body['password'] ?? ''}';
        if (password.length < 12) return jsonError(400, '密码至少 12 位');
        await auth.setPassword(id, password);
        return json(const {'ok': true});
      }),
    );

    // Self password change (any signed-in user)
    router.post(
      '/api/users/me/password',
      authed((req, user) async {
        final body = await readJson(req);
        final password = '${body['password'] ?? ''}';
        if (password.length < 12) return jsonError(400, '密码至少 12 位');
        await auth.setPassword(user.id, password);
        return json(const {'ok': true});
      }),
    );

    // ── per-user key/value state ──
    router.get(
      '/api/state/<key>',
      authed((req, user) async {
        final key = req.params['key']!;
        if (req.url.queryParameters['versioned'] == '1') {
          return json(_stateVersion(user.id, key));
        }
        final value = state.read(user.id, key);
        if (value == null) return Response(204);
        return json({'value': value});
      }),
    );

    router.put(
      '/api/state/<key>',
      authed((req, user) async {
        final body = await readJson(req);
        if (jsonEncode(body['value']).length > maxStateBytes) {
          return jsonError(413, '文档过大，超过 $maxStateBytes 字节上限');
        }
        return _writeState(req, user.id, body['value']);
      }),
    );

    router.delete(
      '/api/state/<key>',
      authed((req, user) async {
        return _writeState(req, user.id, null, deleted: true);
      }),
    );
  }

  Map<String, Object?> _stateVersion(int id, String key) {
    final doc = state.readVersion(id, key);
    return {
      'value': doc.value,
      'revision': doc.revision,
      'present': doc.present,
      if (doc.playbackManaged) 'playbackManaged': true,
    };
  }

  Response _writeState(
    Request req,
    int id,
    Object? value, {
    bool deleted = false,
  }) {
    final key = req.params['key']!;
    if (key.length > 128) return jsonError(400, '键名过长', code: 'bad_request');
    final versioned = req.url.queryParameters['versioned'] == '1';
    final expected = int.tryParse(req.headers['x-ypm-state-revision'] ?? '');
    if (versioned &&
        (expected == null ||
            expected < 0 ||
            req.headers['x-ypm-account'] == null)) {
      return jsonError(400, '需要账号和状态版本');
    }
    final device = req.headers['x-ypm-playback-device'];
    final instance = req.headers['x-ypm-playback-instance'];
    final result = deleted
        ? state.delete(
            id,
            key,
            expectedRevision: versioned ? expected : null,
            device: device,
            instance: instance,
          )
        : state.write(
            id,
            key,
            value,
            expectedRevision: versioned ? expected : null,
            device: device,
            instance: instance,
          );
    return switch (result) {
      StateWriteResult.saved => json(
        versioned ? _stateVersion(id, key) : const {'ok': true},
      ),
      StateWriteResult.conflict => jsonError(
        409,
        '该文档已在其他设备上更新',
        code: 'state_conflict',
      ),
      StateWriteResult.inactiveDevice => jsonError(
        409,
        '当前页面没有有效的播放控制权',
        code: 'device_not_active',
      ),
      StateWriteResult.canonicalPlayer => jsonError(
        409,
        '播放状态由服务器统一管理，请使用播放接口',
        code: 'player_state_managed',
      ),
    };
  }

  static bool _secureRequest(Request req) {
    if (req.url.scheme == 'https') return true;
    return req.headers['x-forwarded-proto']
            ?.split(',')
            .first
            .trim()
            .toLowerCase() ==
        'https';
  }

  static String? _sessionToken(Request req) {
    final raw = req.headers['cookie'];
    if (raw == null) return null;
    for (final part in raw.split(';')) {
      final i = part.indexOf('=');
      if (i <= 0) continue;
      if (part.substring(0, i).trim() == 'ypm_session') {
        return part.substring(i + 1).trim();
      }
    }
    return null;
  }

  static Future<Response> fileResponse(
    File file, {
    String? contentType,
    Map<String, String>? headers,
  }) async => Response.ok(
    file.openRead(),
    headers: {
      if (contentType != null) 'content-type': contentType,
      'content-length': '${await file.length()}',
      ...?headers,
    },
  );
}
