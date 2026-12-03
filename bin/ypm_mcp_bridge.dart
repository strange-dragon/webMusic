// YesPlayMusic MCP stdio-to-Streamable-HTTP 桥接脚本。
//
// 用于只支持 stdio 传输的 MCP 客户端：
//   dart run bin/ypm_mcp_bridge.dart [--url https://nas.example/mcp] [--token <token>]
//     [--port 18888] [--auto-launch | --no-auto-launch]
//
// 收到第一个请求时探测 MCP health endpoint；
// 本地 macOS 默认可尝试唤醒 App，连接远端 --url 时默认不启动本地 App。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  var port = int.tryParse(Platform.environment['YPM_MCP_PORT'] ?? '') ?? 18888;
  var token = Platform.environment['YPM_MCP_TOKEN'] ?? '';
  var autoLaunch = true;
  var autoLaunchSpecified = false;
  var endpointArg = Platform.environment['YPM_MCP_URL'] ?? '';

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--port':
        if (i + 1 < args.length) {
          port = int.tryParse(args[++i]) ?? port;
        }
      case '--url':
        if (i + 1 < args.length) endpointArg = args[++i];
      case '--token':
        if (i + 1 < args.length) token = args[++i];
      case '--no-auto-launch':
        autoLaunch = false;
        autoLaunchSpecified = true;
      case '--auto-launch':
        autoLaunch = true;
        autoLaunchSpecified = true;
    }
  }

  if (endpointArg.isNotEmpty && !autoLaunchSpecified) autoLaunch = false;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  final endpoint = endpointArg.isNotEmpty
      ? Uri.parse(endpointArg)
      : Uri.parse('http://127.0.0.1:$port/mcp');
  if (!(endpoint.isScheme('http') || endpoint.isScheme('https')) ||
      endpoint.host.isEmpty ||
      endpoint.userInfo.isNotEmpty ||
      endpoint.hasQuery ||
      endpoint.hasFragment) {
    throw ArgumentError.value(endpointArg, '--url', 'Must be an HTTP(S) MCP endpoint URL');
  }
  final endpointPath = endpoint.path.replaceFirst(RegExp(r'/+$'), '');
  final healthUrl = endpoint.replace(
    path: endpointPath.endsWith('/mcp')
        ? '$endpointPath/health'
        : '$endpointPath/mcp/health',
    query: null,
    fragment: null,
  );
  String? sessionId;
  String? lastEventId;
  var sseExpired = false;
  var disposed = false;
  Future<void>? sseTask;
  var ensured = false;
  var protocolVersion = '2025-03-26';

  Future<bool> isHealthy() async {
    try {
      final req = await client.getUrl(healthUrl);
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> ensureAppRunning() async {
    if (ensured) return;
    if (await isHealthy()) {
      ensured = true;
      return;
    }
    if (!autoLaunch || !Platform.isMacOS) return;
    try {
      await Process.run('open', ['-g', '-a', 'YesPlayMusic']);
    } catch (_) {
      return;
    }
    for (var attempt = 0; attempt < 24; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (await isHealthy()) {
        ensured = true;
        return;
      }
    }
  }

  Future<void> deleteCurrentSession() async {
    final sid = sessionId;
    if (sid == null) return;
    try {
      final req = await client.deleteUrl(endpoint);
      if (token.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      req.headers.set('Mcp-Session-Id', sid);
      req.headers.set('MCP-Protocol-Version', protocolVersion);
      final res = await req.close().timeout(const Duration(seconds: 10));
      await res.drain<void>();
    } catch (_) {}
    sessionId = null;
    lastEventId = null;
    sseExpired = false;
  }

  Future<void> listenSse(String sid) async {
    while (!disposed && sessionId == sid && !sseExpired) {
      try {
        final req = await client.getUrl(endpoint).timeout(
          const Duration(seconds: 10),
        );
        req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
        if (token.isNotEmpty) {
          req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        }
        req.headers.set('Mcp-Session-Id', sid);
        req.headers.set('MCP-Protocol-Version', protocolVersion);
        req.headers.set('Last-Event-ID', lastEventId ?? '0');
        final res = await req.close().timeout(const Duration(seconds: 30));
        if (res.statusCode == HttpStatus.notFound) {
          sseExpired = true;
          await res.drain<void>();
          return;
        }
        if (res.statusCode == HttpStatus.unauthorized ||
            res.statusCode == HttpStatus.badRequest) {
          await res.drain<void>();
          return;
        }
        if (res.statusCode != HttpStatus.ok) {
          await res.drain<void>();
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }

        String? eventId;
        final data = <String>[];
        await for (final line in utf8.decoder
            .bind(res)
            .transform(const LineSplitter())
            .timeout(const Duration(seconds: 60))) {
          if (disposed || sessionId != sid) break;
          if (line.isEmpty) {
            if (data.isNotEmpty) {
              if (eventId != null) lastEventId = eventId;
              stdout.writeln(data.join('\n'));
              data.clear();
            }
            eventId = null;
          } else if (line.startsWith(':')) {
            continue;
          } else if (line.startsWith('id:')) {
            eventId = line.substring(3).trim();
          } else if (line.startsWith('data:')) {
            data.add(line.substring(5).replaceFirst(RegExp(r'^ '), ''));
          }
        }
      } catch (_) {
        // Reconnect with the last event ID after a transient transport failure.
      }
      if (!disposed && sessionId == sid && !sseExpired) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  void startSse() {
    final sid = sessionId;
    if (disposed || sid == null || sseExpired || sseTask != null) return;
    final task = listenSse(sid);
    sseTask = task;
    unawaited(task.whenComplete(() {
      if (identical(sseTask, task)) sseTask = null;
      if (!disposed && sessionId != null && sessionId != sid) startSse();
    }));
  }

  // 最近一次 initialize 请求原文：App 重启后旧会话失效（404），用它重新建会话
  String? lastInitialize;

  Future<(int, String)> post(String requestBody) async {
    final req = await client.postUrl(endpoint);
    req.headers.contentType = ContentType.json;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json, text/event-stream');
    if (token.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (sessionId != null) {
      req.headers.set('Mcp-Session-Id', sessionId!);
      req.headers.set('MCP-Protocol-Version', protocolVersion);
    }
    req.write(requestBody);
    final res = await req.close().timeout(const Duration(seconds: 100));
    final nextSid = res.headers.value('mcp-session-id');
    if (nextSid != null && nextSid.isNotEmpty && nextSid != sessionId) {
      sessionId = nextSid;
      lastEventId = null;
      sseExpired = false;
    }
    final body = await utf8.decoder
        .bind(res)
        .join()
        .timeout(const Duration(seconds: 100));
    if (body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        final result = decoded is Map ? decoded['result'] : null;
        final version = result is Map ? result['protocolVersion'] : null;
        if (version is String && version.isNotEmpty) protocolVersion = version;
      } catch (_) {}
    }
    return (res.statusCode, body);
  }

  Future<void> forwardLine(String line) async {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;

    Object? parsedId;
    Object? parsedMethod;
    var initializeRequest = false;
    try {
      final obj = jsonDecode(trimmed);
      if (obj is Map && obj.containsKey('id')) parsedId = obj['id'];
      if (obj is Map) parsedMethod = obj['method'];
      if (parsedMethod == 'initialize') {
        lastInitialize = trimmed;
        initializeRequest = true;
      }
    } catch (_) {}

    await ensureAppRunning();

    try {
      if (initializeRequest && sessionId != null) {
        await deleteCurrentSession();
      }
      var (status, body) = await post(trimmed);
      final init = lastInitialize;
      if (status == HttpStatus.notFound &&
          sessionId != null &&
          init != null &&
          init != trimmed) {
        // 会话没了（App 重启或空闲被清理）：重新 initialize 再重试一次
        sessionId = null;
        lastEventId = null;
        sseExpired = false;
        await post(init);
        if (sessionId != null) {
          await post(
            jsonEncode({
              'jsonrpc': '2.0',
              'method': 'notifications/initialized',
            }),
          );
          startSse();
        }
        (status, body) = await post(trimmed);
      }
      if (status == HttpStatus.accepted || body.trim().isEmpty) {
        if (parsedMethod == 'notifications/initialized') startSse();
        return;
      }
      if (status >= 400 && parsedId != null) {
        stdout.writeln(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': parsedId,
            'error': {'code': -32000, 'message': 'HTTP $status: $body'},
          }),
        );
        return;
      }
      stdout.writeln(body.trim());
    } catch (e) {
      if (parsedId != null) {
        stdout.writeln(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': parsedId,
            'error': {
              'code': -32001,
              'message':
                  'Cannot connect to webMusic MCP endpoint $endpoint ($e). '
                  'Check the NAS endpoint and ensure MCP is enabled in webMusic Settings.',
            },
          }),
        );
      }
    }
  }

  final pending = <Future<void>>{};
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    if (pending.length >= 32) {
      Object? id;
      try {
        final request = jsonDecode(line);
        if (request is Map) id = request['id'];
      } catch (_) {}
      if (id != null) {
        stdout.writeln(jsonEncode({
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': -32000, 'message': 'MCP bridge is busy'},
        }));
      }
      continue;
    }
    final task = forwardLine(line);
    pending.add(task);
    unawaited(task.whenComplete(() => pending.remove(task)));
  }
  disposed = true;
  client.close(force: true);
  await Future.wait(pending.toList());
  await sseTask;
}
