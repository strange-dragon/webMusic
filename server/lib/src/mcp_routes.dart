// MCP Streamable HTTP gateway for the NAS server.
//
// The protocol endpoint and credentials live on the server. Tool execution is
// delegated to the authenticated browser that owns the user's AppState; this
// keeps playback and source operations in the correct account/session.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'auth.dart';
import 'db.dart';

const _protocolVersion = '2025-03-26';
const _supportedVersions = ['2025-03-26', '2024-11-05'];
const _requestTimeout = Duration(seconds: 90);
const _sessionIdle = Duration(minutes: 30);
const _maxPendingPerUser = 32;

class _McpPending {
  _McpPending(this.id, this.userId, this.payload);
  final String id;
  final int userId;
  final Map<String, Object?> payload;
  final Completer<Map<String, Object?>> result = Completer();
  DateTime createdAt = DateTime.now();
}

class _McpSession {
  _McpSession(this.id);
  final String id;
  DateTime lastSeen = DateTime.now();
  bool initialized = false;
  String protocolVersion = _protocolVersion;
  final Set<StreamController<List<int>>> streams = {};
  final Set<Timer> heartbeats = {};
  void close() {
    for (final timer in heartbeats) { timer.cancel(); }
    heartbeats.clear();
    for (final stream in streams) { stream.close(); }
    streams.clear();
  }
  void notify(String method, [Map<String, Object?>? params]) {
    final payload = 'event: message\ndata: ${jsonEncode({
      'jsonrpc': '2.0', 'method': method, if (params != null) 'params': params,
    })}\n\n';
    for (final stream in streams.toList()) {
      stream.add(utf8.encode(payload));
    }
  }
}

class _BridgeLease {
  _BridgeLease(this.id);
  final String id;
  DateTime lastSeen = DateTime.now();
}

class McpRoutes {
  McpRoutes(this.db, {this.publicUrl = ''});

  final String publicUrl;

  final Db db;
  final _random = Random.secure();
  final Map<int, List<_McpPending>> _pending = {};
  final Map<int, Map<String, _McpSession>> _sessions = {};
  final Map<int, _BridgeLease> _bridgeLeases = {};

  void install(Router router, ApiRouter api) {
    router.post('/api/mcp/config', api.authed((req, user) async {
      final body = await readJson(req);
      final enabled = body['enabled'] == true;
      final port = body['port'] is num ? (body['port'] as num).toInt() : 18888;
      if (port < 1024 || port > 65535) {
        return jsonError(400, 'MCP 端口必须介于 1024–65535');
      }
      final requireAuth = true; // NAS MCP always requires a per-user bearer token.
      var token = body['token'] is String ? (body['token'] as String).trim() : '';
      if (token.length < 32) token = _token();
      if (token.length > 256) return jsonError(400, 'MCP Token 长度无效');
      final config = <String, Object?>{
        'enabled': enabled,
        'port': port,
        'lazyLoading': body['lazyLoading'] != false,
        'readOnly': body['readOnly'] == true,
        'requireAuth': requireAuth,
        'token': token,
      };
      db.writeState(user.id, 'mcpConfig', config);
      if (!enabled) _closeUser(user.id);
      return json({
        'status': enabled ? 'running' : 'stopped',
        'endpoint': enabled ? _endpoint(req) : '',
        'tools': 0,
        'sessions': _sessions[user.id]?.length ?? 0,
        'error': null,
        'config': config,
      });
    }));

    router.get('/api/mcp/bridge/poll', api.authed((req, user) async {
      final bridgeId = req.url.queryParameters['bridgeId'] ?? '';
      if (bridgeId.length < 16 || bridgeId.length > 128) {
        return jsonError(400, 'Invalid browser bridge ID');
      }
      final now = DateTime.now();
      final lease = _bridgeLeases[user.id];
      if (lease != null && lease.id != bridgeId &&
          now.difference(lease.lastSeen) < const Duration(seconds: 15)) {
        return json({'request': null, 'owner': false, 'sessions': _sessions[user.id]?.length ?? 0});
      }
      final active = _bridgeLeases[user.id] = _BridgeLease(bridgeId)
        ..lastSeen = now;
      final queue = _pending.putIfAbsent(user.id, () => <_McpPending>[]);
      if (queue.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      if (_bridgeLeases[user.id]?.id != bridgeId) {
        return json({'request': null, 'owner': false, 'sessions': _sessions[user.id]?.length ?? 0});
      }
      active.lastSeen = DateTime.now();
      if (queue.isEmpty) return json({'request': null, 'owner': true, 'sessions': _sessions[user.id]?.length ?? 0});
      final item = queue.removeAt(0);
      return json({'request': {'id': item.id, ...item.payload}, 'owner': true, 'sessions': _sessions[user.id]?.length ?? 0});
    }));

    router.post('/api/mcp/bridge/notify', api.authed((req, user) async {
      final body = await readJson(req);
      final sid = body['sessionId'];
      final method = body['method'];
      final params = body['params'];
      if (sid is! String || method is! String || method.isEmpty || params is! Map) {
        return jsonError(400, '无效的 MCP 通知');
      }
      final session = _sessions[user.id]?[sid];
      if (session == null) return jsonError(404, 'MCP session not found');
      session.lastSeen = DateTime.now();
      session.notify(method, params.cast<String, Object?>());
      return json({'ok': true});
    }));

    router.post('/api/mcp/bridge/answer', api.authed((req, user) async {
      final body = await readJson(req);
      final id = body['id'];
      final response = body['response'];
      if (id is! String || response is! Map) {
        return jsonError(400, '无效的 MCP 桥接响应');
      }
      final queue = _pending[user.id];
      _McpPending? item;
      if (queue != null) {
        for (final candidate in queue) {
          if (candidate.id == id) { item = candidate; break; }
        }
      }
      // A request is removed from the pending queue when claimed by the
      // browser, so also search the in-flight map.
      item ??= _inFlight[user.id]?[id];
      if (item == null || item.result.isCompleted) {
        return jsonError(404, 'MCP 请求已过期');
      }
      item.result.complete(response.cast<String, Object?>());
      _inFlight[user.id]?.remove(id);
      return json({'ok': true});
    }));

    router.get('/mcp/health', (req) => json({
      'ok': true,
      'protocolVersion': _protocolVersion,
      'server': 'webMusic',
    }));
    router.get('/health', (req) => json({
      'ok': true,
      'protocolVersion': _protocolVersion,
      'server': 'webMusic',
    }));

    router.add('OPTIONS', '/mcp', (req) {
      final invalid = _originError(req);
      if (invalid != null) return invalid;
      final origin = req.headers['origin'];
      return Response(204, headers: {
        if (origin != null) 'access-control-allow-origin': origin,
        if (origin != null) 'vary': 'Origin',
        'access-control-allow-methods': 'GET, POST, DELETE, OPTIONS',
        'access-control-allow-headers': 'Authorization, Content-Type, Mcp-Session-Id, MCP-Protocol-Version, Last-Event-ID',
        'access-control-expose-headers': 'Mcp-Session-Id, MCP-Protocol-Version',
        'access-control-max-age': '600',
      });
    });

    router.post('/mcp', (req) async {
      final invalid = _originError(req);
      if (invalid != null) return invalid;
      return _cors(req, await _handlePost(req));
    });
    router.delete('/mcp', (req) async {
      final invalid = _originError(req);
      if (invalid != null) return invalid;
      return _cors(req, await _handleDelete(req));
    });
    router.get('/mcp', (req) async {
      final invalid = _originError(req);
      if (invalid != null) return invalid;
      return _cors(req, await _handleGet(req));
    });
  }

  Response _cors(Request req, Response response) {
    final origin = req.headers['origin'];
    if (origin == null) return response;
    return response.change(headers: {
      ...response.headers,
      'access-control-allow-origin': origin,
      'access-control-expose-headers': 'Mcp-Session-Id, MCP-Protocol-Version',
      'vary': 'Origin',
    });
  }

  Response? _originError(Request req) {
    final configured = Uri.tryParse(publicUrl);
    final requestHost = req.headers['host'];
    if (publicUrl.isNotEmpty) {
      final hostUri = requestHost == null || configured == null
          ? null
          : Uri.tryParse('${configured.scheme}://$requestHost');
      if (hostUri == null ||
          hostUri.host != configured.host ||
          hostUri.port != configured.port) {
        return Response(403, body: 'Forbidden: invalid Host header');
      }
    }
    final rawOrigin = req.headers['origin'];
    // Native MCP clients commonly omit Origin; browser clients must be same-origin.
    if (rawOrigin == null) return null;
    final origin = Uri.tryParse(rawOrigin);
    if (configured == null ||
        origin == null ||
        (origin.scheme != 'http' && origin.scheme != 'https') ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        origin.path.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        origin.origin != configured.origin) {
      return Response(403, body: 'Forbidden: Origin is not allowed');
    }
    return null;
  }

  final Map<int, Map<String, _McpPending>> _inFlight = {};

  Future<Response> _handlePost(Request req) async {
    final user = _userForToken(req);
    if (user == null) return jsonError(401, 'Invalid MCP Bearer token');
    if (req.headers['content-type']?.split(';').first.trim() != 'application/json') {
      return jsonError(415, 'Content-Type must be application/json');
    }
    final accept = req.headers['accept'] ?? '';
    final acceptedTypes = accept.split(',').map((value) => value.split(';').first.trim().toLowerCase()).toSet();
    if (!acceptedTypes.contains('application/json') ||
        !acceptedTypes.contains('text/event-stream')) {
      return Response(406, body: 'Accept must include application/json and text/event-stream');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(await req.readAsString());
    } on FormatException {
      return json({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32700, 'message': 'Parse error'}}, status: 400);
    }
    if (decoded is! Map<String, Object?>) {
      return json({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32600, 'message': 'Invalid request'}}, status: 400);
    }
    final method = decoded['method'];
    final id = decoded['id'];
    final params = decoded['params'] is Map
        ? (decoded['params'] as Map).cast<String, Object?>()
        : <String, Object?>{};
    if (method is! String || method.isEmpty || decoded['jsonrpc'] != '2.0') {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'Invalid request'}}, status: 400);
    }
    final requestedHeaderVersion = req.headers['mcp-protocol-version'];
    if (requestedHeaderVersion != null &&
        !_supportedVersions.contains(requestedHeaderVersion)) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'Unsupported MCP-Protocol-Version'}}, status: 400);
    }

    _expireSessions(user.id);
    final sessions = _sessions.putIfAbsent(user.id, () => <String, _McpSession>{});
    final sid = req.headers['mcp-session-id'];
    _McpSession session;
    if (method == 'initialize') {
      if (id == null) {
        return json({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32600, 'message': 'initialize must be a request'}}, status: 400);
      }
      session = _McpSession(_id());
      sessions[session.id] = session;
    } else if (sid != null && sessions.containsKey(sid)) {
      session = sessions[sid]!..lastSeen = DateTime.now();
    } else if (sid != null) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'Session not found'}}, status: 404);
    } else {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'Mcp-Session-Id is required after initialization'}}, status: 400);
    }

    if (method != 'initialize' &&
        (requestedHeaderVersion == null ||
            requestedHeaderVersion != session.protocolVersion)) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'MCP-Protocol-Version is required and must match the negotiated version'}}, status: 400);
    }

    if (method == 'notifications/initialized') {
      if (id != null) {
        return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'notifications/initialized must not include an id'}}, status: 400);
      }
      session.initialized = true;
      return Response(202, headers: {'mcp-session-id': session.id});
    }
    // Other notifications are accepted without a response, but must not
    // accidentally mark the session initialized.
    if (id == null) return Response(202);
    if (!session.initialized) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32002, 'message': 'Send notifications/initialized before making requests'}}, status: 400);
    }

    final cfg = db.readState(user.id, 'mcpConfig');
    final config = cfg is Map ? cfg.cast<String, Object?>() : const <String, Object?>{};
    if (method == 'initialize') {
      final requested = params['protocolVersion'];
      final version = requested is String && _supportedVersions.contains(requested)
          ? requested : _protocolVersion;
      session.protocolVersion = version;
      // The browser is not needed to negotiate protocol capabilities.
      return json({
        'jsonrpc': '2.0',
        'id': id,
        'result': {
          'protocolVersion': version,
          'capabilities': {'tools': {'listChanged': true}, 'resources': {}},
          'serverInfo': {'name': 'yesplaymusic', 'version': '3.0.0-web'},
          'instructions': config['lazyLoading'] == false
              ? 'webMusic MCP server. All supported tools are exposed directly.'
              : 'webMusic MCP server. Use ypm_discover_tools to discover and unlock extended tools.',
        },
      }, headers: {'mcp-session-id': session.id, 'mcp-protocol-version': version});
    }

    final active = _pending.putIfAbsent(user.id, () => <_McpPending>[]);
    final inFlight = _inFlight.putIfAbsent(user.id, () => <String, _McpPending>{});
    if (inFlight.length >= _maxPendingPerUser) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32000, 'message': 'Browser bridge is busy'}}, status: 503);
    }
    final request = _McpPending(_id(), user.id, {
      'message': decoded,
      'sessionId': session.id,
      'config': config,
    });
    active.add(request);
    inFlight[request.id] = request;
    try {
      final reply = await request.result.future.timeout(_requestTimeout);
      return json(reply, headers: {'mcp-session-id': sessions.containsKey(session.id) ? session.id : ''});
    } on TimeoutException {
      inFlight.remove(request.id);
      active.remove(request);
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32001, 'message': 'No active browser session; bridge request timed out'}}, status: 504);
    }
  }

  Future<Response> _handleGet(Request req) async {
    final user = _userForToken(req);
    if (user == null) return jsonError(401, 'Invalid MCP Bearer token');
    final sid = req.headers['mcp-session-id'];
    final session = sid == null ? null : _sessions[user.id]?[sid];
    if (session == null) return jsonError(404, 'MCP session not found');
    if (!session.initialized) return Response(409, body: 'MCP session is not initialized');
    final protocolVersion = req.headers['mcp-protocol-version'];
    if (protocolVersion == null || protocolVersion != session.protocolVersion) {
      return Response(400, body: 'MCP-Protocol-Version is required and must match the negotiated version');
    }
    final accept = req.headers['accept'] ?? '';
    if (!accept.split(',').any((value) => value.split(';').first.trim().toLowerCase() == 'text/event-stream')) {
      return Response(406, body: 'Accept must include text/event-stream');
    }
    session.lastSeen = DateTime.now();
    final controller = StreamController<List<int>>();
    session.streams.add(controller);
    controller.add(utf8.encode(': connected\n\n'));
    final heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!controller.isClosed) controller.add(utf8.encode(': ping\n\n'));
    });
    session.heartbeats.add(heartbeat);
    controller.onCancel = () {
      heartbeat.cancel();
      session.heartbeats.remove(heartbeat);
      session.streams.remove(controller);
    };
    return Response.ok(controller.stream, headers: {
      'content-type': 'text/event-stream; charset=utf-8',
      'cache-control': 'no-cache, no-transform',
      'connection': 'keep-alive',
      'mcp-session-id': session.id,
    });
  }

  Future<Response> _handleDelete(Request req) async {
    final user = _userForToken(req);
    if (user == null) return jsonError(401, 'Invalid MCP Bearer token');
    final sid = req.headers['mcp-session-id'];
    if (sid == null) return Response(400, body: 'Mcp-Session-Id is required');
    final session = _sessions[user.id]?[sid];
    if (session == null) return Response(404, body: 'MCP session not found');
    final protocolVersion = req.headers['mcp-protocol-version'];
    if (protocolVersion == null || protocolVersion != session.protocolVersion) {
      return Response(400, body: 'MCP-Protocol-Version is required and must match the negotiated version');
    }
    _sessions[user.id]?.remove(sid)?.close();
    return Response(200);
  }

  User? _userForToken(Request req) {
    final header = req.headers['authorization'] ?? '';
    if (!header.startsWith('Bearer ')) return null;
    final token = header.substring(7);
    if (token.isEmpty) return null;
    for (final user in _users()) {
      final raw = db.readState(user.id, 'mcpConfig');
      if (raw is! Map) continue;
      final cfg = raw.cast<String, Object?>();
      if (cfg['enabled'] != true || cfg['requireAuth'] != true) continue;
      final expected = cfg['token'];
      if (expected is String && _constantTimeEquals(token, expected)) return user;
    }
    return null;
  }

  Iterable<User> _users() {
    // Auth exposes only account lookups, so enumerate the compact users table.
    return [for (final row in db.query('SELECT * FROM users WHERE disabled = 0 ORDER BY id')) User.fromRow(row)];
  }

  void _expireSessions(int userId) {
    final sessions = _sessions[userId];
    if (sessions == null) return;
    final now = DateTime.now();
    final expired = [
      for (final entry in sessions.entries)
        if (entry.value.streams.isEmpty &&
            now.difference(entry.value.lastSeen) > _sessionIdle) entry.key,
    ];
    for (final id in expired) { sessions.remove(id)?.close(); }
  }

  void _closeUser(int userId) {
    _bridgeLeases.remove(userId);
    final sessions = _sessions.remove(userId);
    for (final session in sessions?.values ?? const <_McpSession>[]) { session.close(); }
    final pending = _inFlight.remove(userId)?.values.toList() ?? const <_McpPending>[];
    for (final item in pending) {
      if (!item.result.isCompleted) {
        item.result.complete({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32000, 'message': 'MCP server disabled'}});
      }
    }
    _pending.remove(userId);
  }

  String _endpoint(Request req) {
    if (publicUrl.isNotEmpty) return '$publicUrl/mcp';
    final prefix = req.headers['x-forwarded-prefix']
            ?.replaceAll(RegExp(r'/+$'), '') ??
        '';
    final proto = req.headers['x-forwarded-proto']?.split(',').first.trim() ??
        (req.url.scheme.isEmpty ? 'http' : req.url.scheme);
    final host = req.headers['x-forwarded-host']?.split(',').first.trim() ??
        req.headers['host'] ??
        'localhost';
    return '$proto://$host$prefix/mcp';
  }

  String _id() =>
      'ypm_${List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  String _token() =>
      List.generate(32, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  static bool _constantTimeEquals(String a, String b) {
    final x = utf8.encode(a), y = utf8.encode(b);
    var diff = x.length ^ y.length;
    for (var i = 0; i < y.length; i++) {
      diff |= (i < x.length ? x[i] : 0) ^ y[i];
    }
    return diff == 0;
  }
}
