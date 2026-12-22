// MCP Streamable HTTP gateway for the NAS server.
//
// The protocol endpoint and credentials live on the server. Tool execution is
// delegated to the authenticated browser that owns the user's AppState; this
// keeps playback and source operations in the correct account/session.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../services/playback_session_service.dart';
import 'api.dart';
import 'auth.dart';
import 'db.dart';

const _protocolVersion = '2025-03-26';
const _supportedVersions = ['2025-03-26', '2024-11-05'];
const _requestTimeout = Duration(seconds: 90);
const _sessionIdle = Duration(minutes: 30);
const _maxPendingPerUser = 32;
const _maxSessionsPerUser = 32;
const _maxSseStreamsPerSession = 4;
const _maxReplayEvents = 100;
const _maxMcpBodyBytes = 8 * 1024 * 1024;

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
  final List<(int, String)> _events = [];
  int _eventId = 0;

  int get latestEventId => _eventId;

  void close() {
    for (final timer in heartbeats) {
      timer.cancel();
    }
    heartbeats.clear();
    for (final stream in streams) {
      if (!stream.isClosed) unawaited(stream.close());
    }
    streams.clear();
    _events.clear();
  }

  String _encodeEvent(String method, [Map<String, Object?>? params]) {
    final id = ++_eventId;
    final data = jsonEncode({
      'jsonrpc': '2.0',
      'method': method,
      if (params != null) 'params': params,
    });
    final event = 'id: $id\nevent: message\ndata: $data\n\n';
    _events.add((id, event));
    if (_events.length > _maxReplayEvents) _events.removeAt(0);
    return event;
  }

  void notify(String method, [Map<String, Object?>? params]) {
    final event = _encodeEvent(method, params);
    final bytes = utf8.encode(event);
    for (final stream in streams.toList()) {
      if (!stream.isClosed) {
        try {
          stream.add(bytes);
        } on StateError {
          // A disconnect can race a notification.
        }
      }
    }
  }

  List<String> eventsAfter(int lastEventId) {
    if (lastEventId > _eventId) {
      throw const FormatException('Last-Event-ID is ahead of this session');
    }
    if (_events.isNotEmpty && lastEventId < _events.first.$1 - 1) {
      // The replay window rolled over; force clients to refresh tools/list.
      return [_encodeEvent('notifications/tools/list_changed')];
    }
    return [
      for (final event in _events)
        if (event.$1 > lastEventId) event.$2,
    ];
  }
}

class _McpBodyTooLarge implements Exception {}

Future<String> _readMcpBody(Request req, {int limit=_maxMcpBodyBytes}) async {
  final declaredLength = int.tryParse(req.headers['content-length'] ?? '');
  if (declaredLength != null && declaredLength > limit) {
    throw _McpBodyTooLarge();
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in req.read()) {
    if (bytes.length + chunk.length > limit) {
      throw _McpBodyTooLarge();
    }
    bytes.add(chunk);
  }
  return utf8.decode(bytes.takeBytes());
}

Future<Map<String, Object?>> _readMcpJson(Request req, {int limit=_maxMcpBodyBytes}) async {
  final raw = await _readMcpBody(req,limit:limit);
  if (raw.trim().isEmpty) return const {};
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, Object?>) {
    throw const FormatException('Expected a JSON object');
  }
  return decoded;
}

class _BridgeLease {
  _BridgeLease(this.id);
  final String id;
  DateTime lastSeen = DateTime.now();
}

class McpRoutes {
  McpRoutes(this.db, {this.publicUrl = ''}) {
    _cleanupTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _expireAllSessions(),
    );
  }

  final String publicUrl;

  final Db db;
  late final PlaybackSessionService _playback = PlaybackSessionService(db);
  late final Timer _cleanupTimer;
  final _random = Random.secure();
  final Map<int, List<_McpPending>> _pending = {};
  final Map<int, Map<String, _McpSession>> _sessions = {};
  final Map<int, _BridgeLease> _bridgeLeases = {};

  void install(Router router, ApiRouter api) {
    router.post('/api/mcp/config', api.authed((req, user) async {
      final Map<String, Object?> body;
      try {
        body = await _readMcpJson(req);
      } on _McpBodyTooLarge {
        return jsonError(413, 'MCP request body is too large');
      } on FormatException {
        return jsonError(400, 'Invalid MCP configuration JSON');
      }
      final previousRaw = db.readState(user.id, 'mcpConfig');
      final previous = previousRaw is Map
          ? previousRaw.cast<String, Object?>()
          : const <String, Object?>{};
      final enabled = body['enabled'] == true;
      final requireAuth = true; // NAS MCP always requires a per-user bearer token.
      var token = body['token'] is String ? (body['token'] as String).trim() : '';
      if (token.length < 32) token = _token();
      if (token.length > 256) return jsonError(400, 'MCP Token 长度无效');
      final explicitly=body['panelControlConsent'];
      final priorGrant=db.query('SELECT config_revision FROM playback_control_grants WHERE user_id=?',[user.id]);
      final hadGrant=priorGrant.isNotEmpty && priorGrant.single['config_revision']==db.readStateVersion(user.id,'mcpConfig').revision;
      // Startup replays cached preferences; it is not a new grant. A changed MCP
      // credential always needs a new explicit grant before it can control audio.
      final control=enabled && body['readOnly']!=true && (explicitly is bool ? explicitly : hadGrant && previous['token']==token);
      if (explicitly is bool) {
        final origin=req.headers['origin'];
        if(api.auth.cookieUserFor(req)?.id!=user.id ||
            req.headers['content-type']?.split(';').first.trim().toLowerCase()!='application/json' ||
            (origin!=null && (publicUrl.isNotEmpty ? _originError(req)!=null :
               origin!=req.requestedUri.origin))) {
          return jsonError(403,'Same-origin browser consent required');
        }
      }
      final config = <String, Object?>{
        'enabled': enabled,
        'allowPanelPlayback': control,
        'lazyLoading': body['lazyLoading'] != false,
        'readOnly': body['readOnly'] == true,
        'requireAuth': requireAuth,
        'token': token,
      };
      // The browser applies its config at startup. An identical save must not
      // invalidate receipts (or cancel another open tab's in-flight request).
      final unchanged=config.length==previous.length && config.entries.every((e)=>previous[e.key]==e.value);
      db.tx(() {
        if(!unchanged) db.writeState(user.id, 'mcpConfig', config);
        final revision=db.readStateVersion(user.id,'mcpConfig').revision;
        final grant=db.query('SELECT config_revision FROM playback_control_grants WHERE user_id=?',[user.id]);
        if(!unchanged || (control && (grant.isEmpty || grant.single['config_revision']!=revision)) || (!control && grant.isNotEmpty)) {
          _playback.setControlGrant(user.id,control ? revision : null);
        }
      });
      if (!enabled ||
          (previous['token'] is String && previous['token'] != token) ||
          (previous['readOnly'] is bool &&
              previous['readOnly'] != config['readOnly'])) {
        _closeUser(user.id);
      } else if (previous['lazyLoading'] != config['lazyLoading']) {
        for (final session in _sessions[user.id]?.values ?? const <_McpSession>[]) {
          session.notify('notifications/tools/list_changed');
        }
      }
      return json({
        'status': enabled ? 'running' : 'stopped',
        'endpoint': enabled ? _endpoint(req) : '',
        'tools': 0,
        'sessions': _sessions[user.id]?.length ?? 0,
        'error': null,
        'config': config,
      });
    }));

    Future<Response> control(Request req,String op) async {
      final invalid = _originError(req);
      if (invalid != null) return invalid;
      try {
        final Map<String,Object?> body;
        if(op=='submit'){
          if(_userForToken(req, unique:true)==null) return jsonError(401,'Invalid MCP Bearer token');
          if(req.headers['content-type']?.split(';').first.trim().toLowerCase()!='application/json') return jsonError(415,'Expected JSON');
          body=await _readMcpJson(req,limit:2048);
        } else { body=const {}; }
        final user = _userForToken(req, unique: true);
        if (user==null) return jsonError(401,'Invalid MCP Bearer token');
        final Map<String,Object?>? data=switch(op){
          'target'=>_playback.controlTarget(user.id,extended:{'volume,repeat','volume,repeat,adjacent'}.contains(req.url.queryParameters['controlCapabilities']),adjacent:req.url.queryParameters['controlCapabilities']=='volume,repeat'&&req.url.queryParameters['controlAdjacent']=='1'),
          'submit'=>_playback.submitControl(user.id,body),
          _=>_playback.controlReceipt(user.id,req.params['intent']!),
        };
        if(data==null) return jsonError(404,'Receipt unavailable');
        return json(data,status:op=='submit' && data['status']=='pending'?202:200,headers:{'cache-control':'no-store'});
      } on _McpBodyTooLarge { return jsonError(413,'Body too large'); }
        on FormatException { return jsonError(400,'Invalid JSON'); }
        on PlaybackSessionError catch(e) {
          final status=switch(e.code){'control_disabled'=>403,'invalid_control'=>400,'control_busy'=>429,_=>409};
          return jsonError(status,e.message,code:e.code);
        }
    }
    router.get('/api/mcp/playback/v1/target',(Request req)=>control(req,'target'));
    router.post('/api/mcp/playback/v1/commands',(Request req)=>control(req,'submit'));
    router.get('/api/mcp/playback/v1/commands/<intent>',(Request req)=>control(req,'receipt'));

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
      final Map<String, Object?> body;
      try {
        body = await _readMcpJson(req);
      } on _McpBodyTooLarge {
        return jsonError(413, 'MCP request body is too large');
      } on FormatException {
        return jsonError(400, 'Invalid MCP notification JSON');
      }
      final sid = body['sessionId'];
      final method = body['method'];
      final params = body['params'];
      if (sid is! String ||
          method != 'notifications/tools/list_changed' ||
          (params != null && params is! Map)) {
        return jsonError(400, '无效的 MCP 通知');
      }
      final session = _sessions[user.id]?[sid];
      if (session == null) return jsonError(404, 'MCP session not found');
      if (!session.initialized) return jsonError(409, 'MCP session is not initialized');
      session.lastSeen = DateTime.now();
      session.notify(
        method as String,
        params is Map ? params.cast<String, Object?>() : null,
      );
      return json({'ok': true});
    }));

    router.post('/api/mcp/bridge/answer', api.authed((req, user) async {
      final Map<String, Object?> body;
      try {
        body = await _readMcpJson(req);
      } on _McpBodyTooLarge {
        return jsonError(413, 'MCP request body is too large');
      } on FormatException {
        return jsonError(400, 'Invalid MCP bridge response JSON');
      }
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
      final reply = response.cast<String, Object?>();
      final request = item.payload['message'];
      final expectedId = request is Map ? request['id'] : null;
      final hasResult = reply.containsKey('result');
      final hasError = reply.containsKey('error');
      final error = reply['error'];
      if (reply['jsonrpc'] != '2.0' ||
          !reply.containsKey('id') ||
          reply['id'] != expectedId ||
          hasResult == hasError ||
          (hasError &&
              (error is! Map ||
                  error['code'] is! num ||
                  error['message'] is! String)) ||
          reply.containsKey('method') ||
          reply.containsKey('params')) {
        return jsonError(400, 'MCP 桥接响应格式无效或请求 ID 不匹配');
      }
      _pending[user.id]?.remove(item);
      item.result.complete(reply);
      _inFlight[user.id]?.remove(id);
      if (_pending[user.id]?.isEmpty ?? false) _pending.remove(user.id);
      if (_inFlight[user.id]?.isEmpty ?? false) _inFlight.remove(user.id);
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
          configured == null ||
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
        (configured.scheme != 'http' && configured.scheme != 'https') ||
        configured.host.isEmpty ||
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
    if (req.headers['content-type']?.split(';').first.trim().toLowerCase() != 'application/json') {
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
      decoded = jsonDecode(await _readMcpBody(req));
    } on _McpBodyTooLarge {
      return Response(413, body: 'MCP request body is too large');
    } on FormatException {
      return json({
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32700, 'message': 'Parse error'},
      }, status: 400);
    }
    if (decoded is! Map<String, Object?>) {
      return json({
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32600, 'message': 'Invalid request'},
      }, status: 400);
    }
    final method = decoded['method'];
    final hasId = decoded.containsKey('id');
    final id = decoded['id'];
    final rawParams = decoded['params'];
    if (method is! String ||
        method.isEmpty ||
        decoded['jsonrpc'] != '2.0' ||
        (hasId && id is! String && id is! num) ||
        (decoded.containsKey('params') && rawParams is! Map)) {
      final errorId = hasId && (id is String || id is num) ? id : null;
      return json({
        'jsonrpc': '2.0',
        'id': errorId,
        'error': {'code': -32600, 'message': 'Invalid request'},
      }, status: 400);
    }
    final params = rawParams is Map
        ? rawParams.cast<String, Object?>()
        : <String, Object?>{};
    final requestedHeaderVersion = req.headers['mcp-protocol-version'];
    if (requestedHeaderVersion != null &&
        !_supportedVersions.contains(requestedHeaderVersion)) {
      return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'Unsupported MCP-Protocol-Version'}}, status: 400);
    }

    if (method == 'initialize') {
      final clientInfo = params['clientInfo'];
      if (!hasId ||
          params['protocolVersion'] is! String ||
          params['capabilities'] is! Map ||
          clientInfo is! Map ||
          clientInfo['name'] is! String ||
          clientInfo['version'] is! String) {
        return json({
          'jsonrpc': '2.0',
          'id': id,
          'error': {
            'code': -32602,
            'message': 'initialize requires protocolVersion, capabilities and clientInfo',
          },
        }, status: 400);
      }
    }

    _expireSessions(user.id);
    final sessions = _sessions.putIfAbsent(user.id, () => <String, _McpSession>{});
    final sid = req.headers['mcp-session-id'];
    _McpSession session;
    if (method == 'initialize') {
      if (!hasId) {
        return json({'jsonrpc': '2.0', 'id': null, 'error': {'code': -32600, 'message': 'initialize must be a request'}}, status: 400);
      }
      if (sessions.length >= _maxSessionsPerUser) {
        return jsonError(429, 'Too many active MCP sessions');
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
      if (hasId) {
        return json({'jsonrpc': '2.0', 'id': id, 'error': {'code': -32600, 'message': 'notifications/initialized must not include an id'}}, status: 400);
      }
      session.initialized = true;
      return Response(202, headers: {'mcp-session-id': session.id});
    }
    // Other notifications are accepted without a response, but only after
    // the initialize handshake has completed.
    if (!hasId) {
      if (!session.initialized) {
        return json({
          'jsonrpc': '2.0',
          'id': null,
          'error': {'code': -32002, 'message': 'Send notifications/initialized before making notifications'},
        }, status: 400);
      }
      if (method == 'notifications/cancelled') {
        final requestId = params['requestId'];
        if (requestId is String || requestId is num) {
          _cancelRequest(user.id, session.id, requestId as Object);
        }
      }
      return Response(202);
    }
    if (method != 'initialize' && !session.initialized) {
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
      return json(
        reply,
        headers: {
          if (sessions.containsKey(session.id)) 'mcp-session-id': session.id,
          if (sessions.containsKey(session.id))
            'mcp-protocol-version': session.protocolVersion,
        },
      );
    } on TimeoutException {
      inFlight.remove(request.id);
      active.remove(request);
      if (active.isEmpty) _pending.remove(user.id);
      if (inFlight.isEmpty) _inFlight.remove(user.id);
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
    if (session.streams.length >= _maxSseStreamsPerSession) {
      return Response(429, body: 'Too many SSE streams for this MCP session');
    }
    final lastEventHeader = req.headers['last-event-id'];
    int? lastEventId;
    if (lastEventHeader != null) {
      lastEventId = int.tryParse(lastEventHeader);
      if (lastEventId == null || lastEventId < 0) {
        return Response(400, body: 'Invalid Last-Event-ID');
      }
      if (lastEventId > session.latestEventId) {
        return Response(400, body: 'Last-Event-ID is ahead of this session');
      }
    }
    Stream<List<int>> eventStream() async* {
      final controller = StreamController<List<int>>();
      session.streams.add(controller);
      final replay = session.eventsAfter(lastEventId ?? 0);
      final heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!controller.isClosed) {
          try {
            controller.add(utf8.encode(': ping\n\n'));
          } on StateError {
            // A disconnect can race a heartbeat.
          }
        }
      });
      session.heartbeats.add(heartbeat);
      try {
        // Yield the replay directly so the HTTP response flushes immediately.
        // Events arriving after registration are buffered for the live stream.
        if (replay.isEmpty) {
          yield utf8.encode(': connected\n\n');
        } else {
          for (final event in replay) {
            yield utf8.encode(event);
          }
        }
        yield* controller.stream;
      } finally {
        heartbeat.cancel();
        session.heartbeats.remove(heartbeat);
        session.streams.remove(controller);
        if (!controller.isClosed) await controller.close();
      }
    }
    return Response.ok(
      eventStream(),
      context: const {'shelf.io.buffer_output': false},
      headers: {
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
    _closeSession(user.id, sid);
    return Response(200);
  }

  User? _userForToken(Request req, {bool unique = false}) {
    User? match;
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
      if (expected is String && _constantTimeEquals(token, expected)) {
        if (!unique) return user;
        if (match != null) return null;
        match=user;
      }
    }
    return match;
  }

  Iterable<User> _users() {
    // Auth exposes only account lookups, so enumerate the compact users table.
    return [for (final row in db.query('SELECT * FROM users WHERE disabled = 0 ORDER BY id')) User.fromRow(row)];
  }

  void _expireAllSessions() {
    for (final userId in _sessions.keys.toList()) {
      _expireSessions(userId);
    }
    final now = DateTime.now();
    _bridgeLeases.removeWhere(
      (_, lease) => now.difference(lease.lastSeen) > const Duration(seconds: 15),
    );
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
    for (final id in expired) {
      _closeSession(userId, id);
    }
  }

  void _cancelRequest(int userId, String sessionId, Object requestId) {
    final queue = _pending[userId];
    final candidates = _inFlight[userId]?.values.toList() ?? const <_McpPending>[];
    for (final item in candidates) {
      final message = item.payload['message'];
      if (item.payload['sessionId'] != sessionId ||
          message is! Map ||
          message['id'] != requestId) continue;
      queue?.remove(item);
      _inFlight[userId]?.remove(item.id);
      if (!item.result.isCompleted) {
        item.result.complete({
          'jsonrpc': '2.0',
          'id': requestId,
          'error': {'code': -32800, 'message': 'Request cancelled'},
        });
      }
    }
    if (_pending[userId]?.isEmpty ?? false) _pending.remove(userId);
    if (_inFlight[userId]?.isEmpty ?? false) _inFlight.remove(userId);
  }

  void _closeSession(int userId, String sessionId) {
    _sessions[userId]?.remove(sessionId)?.close();
    final queue = _pending[userId];
    final candidates = _inFlight[userId]?.values.toList() ?? const <_McpPending>[];
    for (final item in candidates) {
      if (item.payload['sessionId'] != sessionId) continue;
      queue?.remove(item);
      _inFlight[userId]?.remove(item.id);
      if (!item.result.isCompleted) {
        final message = item.payload['message'];
        item.result.complete({
          'jsonrpc': '2.0',
          'id': message is Map ? message['id'] : null,
          'error': {'code': -32000, 'message': 'MCP session closed'},
        });
      }
    }
    if (_sessions[userId]?.isEmpty ?? false) _sessions.remove(userId);
    if (_pending[userId]?.isEmpty ?? false) _pending.remove(userId);
    if (_inFlight[userId]?.isEmpty ?? false) _inFlight.remove(userId);
  }

  void _closeUser(int userId) {
    _bridgeLeases.remove(userId);
    for (final id in _sessions[userId]?.keys.toList() ?? const <String>[]) {
      _closeSession(userId, id);
    }
    _sessions.remove(userId);
    final pending = _inFlight.remove(userId)?.values.toList() ?? const <_McpPending>[];
    for (final item in pending) {
      if (!item.result.isCompleted) {
        final message = item.payload['message'];
        item.result.complete({
          'jsonrpc': '2.0',
          'id': message is Map ? message['id'] : null,
          'error': {'code': -32000, 'message': 'MCP server disabled'},
        });
      }
    }
    _pending.remove(userId);
  }

  void close() {
    _cleanupTimer.cancel();
    final userIds = <int>{
      ..._sessions.keys,
      ..._pending.keys,
      ..._inFlight.keys,
      ..._bridgeLeases.keys,
    };
    for (final userId in userIds) {
      _closeUser(userId);
    }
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
