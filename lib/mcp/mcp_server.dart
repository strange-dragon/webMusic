// MCP browser bridge. The NAS server owns HTTP transport and authentication;
// this side executes upstream tool handlers against the signed-in AppState.
import 'dart:async';
import 'dart:math';

import 'package:ypm_core/ypm_core.dart' show McpConfig;
import '../backend/api.dart';
import '../state.dart';
import 'json_rpc.dart';
import 'resources.dart';
import 'tool_registry.dart';
import 'tools_core.dart';
import 'tools_source.dart';

class McpServer {
  McpServer(this.app, {this.onStatusChanged})
    : registry = McpToolRegistry([...buildCoreTools(), ...buildLazyTools()]);

  final Object app;
  final void Function()? onStatusChanged;
  final McpToolRegistry registry;
  Timer? _pollTimer;
  bool _polling = false;
  bool _disposed = false;
  final String _bridgeId = List.generate(
    24,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final Map<String, McpSession> _sessions = {};
  String status = '';
  String? error;
  String endpoint = '';
  int sessionCount = 0;

  bool get running => status == 'running';

  ({int core, int lazy, int total}) get toolCounts =>
      registry.counts(app as AppState, McpConfig.fromJson(_lastConfig));

  Map<String, Object?> _lastConfig = const {};

  Future<bool?> applyConfig(McpConfig config,{bool? panelConsent}) async {
    final previousConfig = _lastConfig;
    final resetSessions =
        previousConfig['token'] != config.token ||
        previousConfig['readOnly'] != config.readOnly ||
        previousConfig['lazyLoading'] != config.lazyLoading;
    _lastConfig = config.toJson();
    if (resetSessions) _sessions.clear();
    _disposed = false;
    try {
      final j = await Api.instance.postJson('/api/mcp/config', {...config.toJson(),if(panelConsent != null) 'panelControlConsent':panelConsent});
      final saved=j['config'];
      if (saved is Map) _lastConfig={..._lastConfig,'allowPanelPlayback':saved['allowPanelPlayback']==true};
      status = '${j['status'] ?? ''}';
      error = j['error'] is String ? j['error'] as String : null;
      endpoint = '${j['endpoint'] ?? ''}';
      sessionCount = (j['sessions'] as num?)?.toInt() ?? 0;
      if (config.enabled && error == null) {
        _startPolling();
      } else {
        _stopPolling();
        _sessions.clear();
      }
    } catch (e) {
      status = 'error';
      error = '$e';
      _stopPolling();
    }
    onStatusChanged?.call();
    return error==null ? _lastConfig['allowPanelPlayback']==true : null;
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 450),
      (_) => _poll(),
    );
    _poll();
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _poll() async {
    if (_disposed || _polling || !Api.instance.signedIn) return;
    _polling = true;
    try {
      final response = await Api.instance.getJson(
        '/api/mcp/bridge/poll',
        query: {'bridgeId': _bridgeId},
      );
      final nextSessionCount = (response['sessions'] as num?)?.toInt() ?? sessionCount;
      if (nextSessionCount != sessionCount) {
        sessionCount = nextSessionCount;
        onStatusChanged?.call();
      }
      _sessions.removeWhere(
        (_, session) => DateTime.now().difference(session.lastSeen) > const Duration(minutes: 30),
      );
      if (response['owner'] == false) return;
      final raw = response['request'];
      if (raw is Map) {
        final request = raw.cast<String, Object?>();
        final id = request['id'];
        if (id is String) {
          final result = await _dispatchBridge(request);
          await Api.instance.postJson('/api/mcp/bridge/answer', {
            'id': id,
            'response': result,
          });
        }
      }
    } catch (e) {
      if (e is ApiException && e.unauthorized) _stopPolling();
    } finally {
      _polling = false;
    }
  }

  Future<Map<String, Object?>> _dispatchBridge(
    Map<String, Object?> bridge,
  ) async {
    final message = bridge['message'];
    final sid = bridge['sessionId'];
    final rawConfig = bridge['config'];
    if (message is! Map || sid is! String || rawConfig is! Map) {
      return _errorResponse(
        null,
        JsonRpcCode.invalidRequest,
        'Invalid browser bridge payload',
      );
    }
    final msg = message.cast<String, Object?>();
    final id = msg['id'];
    final method = msg['method'];
    final params = msg['params'] is Map
        ? (msg['params'] as Map).cast<String, Object?>()
        : <String, Object?>{};
    if (method is! String || method.isEmpty) {
      return _errorResponse(id, JsonRpcCode.invalidRequest, 'Missing method');
    }
    final session = _sessions.putIfAbsent(
      sid,
      () => McpSession(
        sid,
        onNotification: (method, [params]) {
          unawaited(
            Api.instance
                .postJson('/api/mcp/bridge/notify', {
                  'sessionId': sid,
                  'method': method,
                  'params': params ?? const <String, Object?>{},
                })
                .then<void>((_) {}, onError: (Object _) {}),
          );
        },
      ),
    );
    session.lastSeen = DateTime.now();
    final config = McpConfig.fromJson(rawConfig);
    try {
      final Object result = switch (method) {
        'ping' => const <String, Object?>{},
        'tools/list' => {
          'tools': registry.listTools(app as AppState, config, session),
        },
        'tools/call' => await _onToolsCall(params, session, config),
        'resources/list' => {'resources': mcpResourceDescriptors},
        'resources/read' => _onResourcesRead(params),
        _ => throw JsonRpcException(
          JsonRpcCode.methodNotFound,
          'Method not found: $method',
        ),
      };
      return jsonRpcResult(id, result);
    } on JsonRpcException catch (e) {
      return _errorResponse(id, e.code, e.message, e.data);
    } catch (e) {
      return _errorResponse(id, JsonRpcCode.internalError, '$e');
    }
  }

  Future<Map<String, Object?>> _onToolsCall(
    Map<String, Object?> params,
    McpSession session,
    McpConfig config,
  ) async {
    final name = params['name'];
    if (name is! String || name.isEmpty) {
      throw const JsonRpcException(
        JsonRpcCode.invalidParams,
        'Missing tool "name".',
      );
    }
    final args = params['arguments'] is Map
        ? (params['arguments'] as Map).cast<String, Object?>()
        : <String, Object?>{};
    final result = await registry.callTool(
      name,
      args,
      app as AppState,
      config,
      session,
    );
    // Analytics removed; no-op.
    return result;
  }

  Map<String, Object?> _onResourcesRead(Map<String, Object?> params) {
    final uri = params['uri'];
    if (uri is! String || uri.isEmpty) {
      throw const JsonRpcException(
        JsonRpcCode.invalidParams,
        'Missing resource "uri".',
      );
    }
    return readMcpResource(uri, app as AppState);
  }

  Map<String, Object?> _errorResponse(
    Object? id,
    int code,
    String message, [
    Object? data,
  ]) => jsonRpcError(id, code, message, data);

  void stop({bool notify = true}) {
    _disposed = true;
    _stopPolling();
    _sessions.clear();
    status = '';
    if (notify) onStatusChanged?.call();
  }
}
