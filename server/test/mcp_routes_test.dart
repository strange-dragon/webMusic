import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/api.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_server/src/mcp_routes.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_core/ypm_core.dart' show Track, PlaybackQueueSnapshot;

void main() {
  late Directory tmp;
  late Db db;
  late Auth auth;
  late McpRoutes mcp;
  late HttpServer server;
  late http.Client client;
  late String cookie;
  late String bearer;
  late Uri base;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('webmusic_mcp_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    db = Db.open(config);
    auth = Auth(db);
    final user = auth.createUser('alice', 'test-password-123', admin: true);
    cookie = auth.cookieFor(auth.createSession(user.id));
    final router = Router();
    final api = ApiRouter(auth, db);
    mcp = McpRoutes(db);
    mcp.install(router, api);
    server = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    client = http.Client();
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
    mcp.close();
    db.close();
    await tmp.delete(recursive: true);
  });

  test('control requires explicit current per-user grant, verified target, and an active capable player',() async {
    Future<http.Response> cfg(bool allow,{bool readOnly=false,Map<String,String>? h})=>client.post(base.resolve('/api/mcp/config'),
      headers:h??{'cookie':cookie,'content-type':'application/json'},body:jsonEncode({'enabled':true,'readOnly':readOnly,
        'allowPanelPlayback':allow,'panelControlConsent':allow,'token':'synthetic-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'}));
    final target=base.resolve('/api/mcp/playback/v1/target');
    const bh={'authorization':'Bearer synthetic-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'};
    expect((await cfg(false)).statusCode,200);
    expect((await client.get(target,headers:{'cookie':cookie})).statusCode,401);
    expect((await client.get(target,headers:bh)).statusCode,403);
    expect((await cfg(true,h:{'cookie':cookie,'content-type':'application/json','origin':'https://example.invalid'})).statusCode,403);
    expect((await cfg(true)).statusCode,200);
    final result=await client.get(target,headers:bh);
    expect(result.statusCode,200);expect(jsonDecode(result.body)['actions'],isEmpty);
    expect(result.headers['cache-control'],'no-store');
    final url=base.resolve('/api/mcp/playback/v1/commands');
    final response=await client.post(url,headers:{...bh,'content-type':'application/json'},
      body:jsonEncode({'action':'next','intentId':'invalid'}));
    expect(response.statusCode,400);
    final svc=PlaybackSessionService(db), uid=db.query('SELECT id FROM users').single['id'] as int;
    final d=svc.registerDevice(uid,name:'Simulated player',platform:'web');
    const page='synthetic_page_00001';
    svc.claimPlayback(uid,d.id,instance:page);
    svc.writeSnapshot(uid,d.id,const PlaybackQueueSnapshot(tracks:[Track(id:'one',source:'local',name:'Demo',duration:10000)]),
      expectedRevision:0,instance:page,controlV1:true);
    final ready=jsonDecode((await client.get(target,headers:bh)).body);
    final id=ready['serverTimeMs'].toString()+'-000000000000000000000000000000ab';
    final body=jsonEncode({'intentId':id,'action':'pause','target':ready['target']});
    final replies=await Future.wait(List.generate(2,(_)=>client.post(url,headers:{...bh,'content-type':'application/json'},body:body)));
    for(final submitted in replies){
      expect(submitted.statusCode,202);expect(jsonDecode(submitted.body)['intentId'],id);
    }
    expect(db.query('SELECT count(*) AS n FROM playback_commands').single['n'],1);
    final read=await client.get(base.resolve('/api/mcp/playback/v1/commands/'+id),headers:bh);
    expect(jsonDecode(read.body)['status'],'pending');
    // Startup with stale cached preferences cannot reinstate an explicit revoke.
    expect((await cfg(false)).statusCode,200);
    final stale=await client.post(base.resolve('/api/mcp/config'),
        headers:{'cookie':cookie,'content-type':'application/json'},body:jsonEncode({
          'enabled':true,'allowPanelPlayback':true,'readOnly':false,'token':'synthetic-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'}));
    expect(stale.statusCode,200);expect(jsonDecode(stale.body)['config']['allowPanelPlayback'],false);
    expect((await client.get(target,headers:bh)).statusCode,403);
    expect((await cfg(true,readOnly:true)).statusCode,200);
    expect((await client.get(target,headers:bh)).statusCode,403);
  });

  test('MCP config ignores the retired local listener port', () async {
    final response = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'enabled': true,
        'port': 18888,
        'requireAuth': false,
        'token': '',
      }),
    );
    expect(response.statusCode, 200);
    final body = jsonDecode(response.body) as Map;
    final config = body['config'] as Map;
    expect(config.containsKey('port'), isFalse);
    expect(config['requireAuth'], isTrue);
    expect(body['endpoint'], startsWith('${base.origin}/mcp'));
  });

  test('MCP endpoint requires a user-scoped bearer token', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'enabled': true,
        'lazyLoading': true,
        'readOnly': false,
        'requireAuth': false,
        'token': '',
      }),
    );
    expect(configured.statusCode, 200);
    final config = jsonDecode(configured.body) as Map;
    bearer = (config['config'] as Map)['token'] as String;
    expect(bearer.length, greaterThanOrEqualTo(32));

    final denied = await client.post(
      base.resolve('/mcp'),
      headers: {'content-type': 'application/json', 'accept': 'application/json, text/event-stream'},
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    expect(denied.statusCode, 401);

    final rejectedOrigin = await client.post(
      base.resolve('/mcp'),
      headers: {
        'origin': 'https://attacker.example',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 8, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    expect(rejectedOrigin.statusCode, 403);

    final accepted = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $bearer',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': {},
          'clientInfo': {'name': 'test-client', 'version': '1.0.0'},
        },
      }),
    );
    expect(accepted.statusCode, 200);
    expect(accepted.headers['mcp-session-id'], isNotEmpty);
    expect(jsonDecode(accepted.body)['result']['serverInfo']['name'], 'yesplaymusic');
  });

  test('MCP allows only the explicitly configured public browser origin', () async {
    final router = Router();
    final configuredMcp = McpRoutes(db, publicUrl: 'https://nas.example');
    configuredMcp.install(router, ApiRouter(auth, db));
    addTearDown(configuredMcp.close);
    final configuredServer = await shelf_io.serve(router, InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await configuredServer.close(force: true);
    });
    final allowed = await client.send(http.Request(
      'OPTIONS', Uri.parse('http://127.0.0.1:${configuredServer.port}/mcp'),
    )..headers.addAll({
      'origin': 'https://nas.example',
      'host': 'nas.example',
      'access-control-request-method': 'POST',
      'access-control-request-headers': 'authorization,content-type',
    }));
    expect(allowed.statusCode, 204);
    expect(allowed.headers['access-control-allow-origin'], 'https://nas.example');
    expect(allowed.headers['access-control-allow-origin'], isNot('*'));
    expect(allowed.headers['vary'], contains('Origin'));

    final nativePreflight = await client.send(http.Request(
      'OPTIONS',
      Uri.parse('http://127.0.0.1:${configuredServer.port}/mcp'),
    )..headers['host'] = 'nas.example');
    expect(nativePreflight.statusCode, 204);
    expect(nativePreflight.headers['access-control-allow-origin'], isNull);

    final allowedPost = await client.post(
      Uri.parse('http://127.0.0.1:${configuredServer.port}/mcp'),
      headers: {
        'origin': 'https://nas.example',
        'host': 'nas.example',
        'authorization': 'Bearer invalid-but-origin-is-checked-first',
      },
    );
    expect(allowedPost.statusCode, 401);
    expect(
      allowedPost.headers['access-control-allow-origin'],
      'https://nas.example',
    );
    final wrongPort = await client.send(http.Request(
      'OPTIONS', Uri.parse('http://127.0.0.1:${configuredServer.port}/mcp'),
    )..headers.addAll({
      'origin': 'https://nas.example:444',
      'host': 'nas.example',
    }));
    expect(wrongPort.statusCode, 403);

    final wrongHostPort = await client.post(
      Uri.parse('http://127.0.0.1:${configuredServer.port}/mcp'),
      headers: {
        'origin': 'https://nas.example',
        'host': 'nas.example:444',
        'authorization': 'Bearer invalid',
      },
    );
    expect(wrongHostPort.statusCode, 403);
  });

  test('MCP rejects requests until the initialized notification arrives', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'] as String;
    final init = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sid = init.headers['mcp-session-id']!;
    final premature = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
    );
    expect(premature.statusCode, 400);
    final notification = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    expect(notification.statusCode, 202);
  });

  test('POST requires both MCP response media types and a valid session', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final missingAccept = await client.post(
      base.resolve('/mcp'),
      headers: {'authorization': 'Bearer $token', 'content-type': 'application/json'},
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    expect(missingAccept.statusCode, 406);
    final missingSession = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
    );
    expect(missingSession.statusCode, 400);

    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 3, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sid = initialized.headers['mcp-session-id']!;
    final missingVersion = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 4, 'method': 'tools/list'}),
    );
    expect(missingVersion.statusCode, 400);
  });

  test('JSON-RPC rejects invalid IDs and non-object MCP params', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final invalidId = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': true, 'method': 'initialize'}),
    );
    expect(invalidId.statusCode, 400);
    final invalidParams = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'initialize',
        'params': ['not', 'an', 'object'],
      }),
    );
    expect(invalidParams.statusCode, 400);
  });

  test('SSE idle connection starts with a valid connected comment', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': {},
          'clientInfo': {'name': 'test-client', 'version': '1.0.0'},
        },
      }),
    );
    final sid = initialized.headers['mcp-session-id']!;
    await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'method': 'notifications/initialized',
      }),
    );

    final response = await client.send(
      http.Request('GET', base.resolve('/mcp'))
        ..headers.addAll({
          'authorization': 'Bearer $token',
          'mcp-session-id': sid,
          'mcp-protocol-version': '2025-03-26',
          'accept': 'text/event-stream',
        }),
    );
    expect(response.statusCode, 200);
    expect(
      utf8.decode(await response.stream.first),
      ': connected\n\n',
    );
  });

  test('SSE reconnect replays notifications after Last-Event-ID', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sid = initialized.headers['mcp-session-id']!;
    await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    await client.post(
      base.resolve('/api/mcp/bridge/notify'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'sessionId': sid,
        'method': 'notifications/tools/list_changed',
        'params': {},
      }),
    );

    Future<String> reconnect([String? lastId]) async {
      final request = http.Request('GET', base.resolve('/mcp'))
        ..headers.addAll({
          'authorization': 'Bearer $token',
          'mcp-session-id': sid,
          'mcp-protocol-version': '2025-03-26',
          'accept': 'text/event-stream',
          if (lastId != null) 'last-event-id': lastId,
        });
      final response = await client.send(request);
      expect(response.statusCode, 200);
      return utf8.decode(await response.stream.first);
    }

    final first = await reconnect();
    expect(first, contains('id: 1'));
    expect(first, contains('notifications/tools/list_changed'));
    await client.post(
      base.resolve('/api/mcp/bridge/notify'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'sessionId': sid,
        'method': 'notifications/tools/list_changed',
        'params': {},
      }),
    );
    final second = await reconnect('1');
    expect(second, contains('id: 2'));
    expect(second, contains('notifications/tools/list_changed'));
    final futureId = await client.send(
      http.Request('GET', base.resolve('/mcp'))
        ..headers.addAll({
          'authorization': 'Bearer $token',
          'mcp-session-id': sid,
          'mcp-protocol-version': '2025-03-26',
          'accept': 'text/event-stream',
          'last-event-id': '99',
        }),
    );
    expect(futureId.statusCode, 400);
  });

  test('notifications/cancelled removes the matching pending request', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sid = initialized.headers['mcp-session-id']!;
    await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    final pending = client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 8, 'method': 'tools/list'}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'method': 'notifications/cancelled',
        'params': {'requestId': 8},
      }),
    );
    final response = jsonDecode((await pending).body);
    expect(response['id'], 8);
    expect(response['error']['code'], -32800);
  });

  test('deleting a session cancels its pending browser requests', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final token = (jsonDecode(configured.body)['config'] as Map)['token'];
    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sid = initialized.headers['mcp-session-id']!;
    await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    final pending = client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 7, 'method': 'tools/list'}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final deleted = await client.delete(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $token',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
    );
    expect(deleted.statusCode, 200);
    final response = jsonDecode((await pending).body);
    expect(response['id'], 7);
    expect(response['error']['message'], 'MCP session closed');
  });

  test('tool requests are executed by the authenticated browser bridge', () async {
    final configured = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    bearer = (jsonDecode(configured.body)['config'] as Map)['token'] as String;

    final initialized = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $bearer',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
      },
      body: jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': {},
          'clientInfo': {'name': 'test-client', 'version': '1.0.0'},
        },
      }),
    );
    final sid = initialized.headers['mcp-session-id']!;

    final initializedNotification = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $bearer',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    expect(initializedNotification.statusCode, 202);

    final toolFuture = client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $bearer',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sid,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'}),
    );

    final polled = await client.get(
      base.resolve('/api/mcp/bridge/poll?bridgeId=integration-test-browser-001'),
      headers: {'cookie': cookie},
    );
    expect(polled.statusCode, 200);
    final request = jsonDecode(polled.body)['request'] as Map;
    expect(request['message']['method'], 'tools/list');

    final invalidAnswer = await client.post(
      base.resolve('/api/mcp/bridge/answer'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'id': request['id'],
        'response': {
          'jsonrpc': '2.0',
          'id': 999,
          'result': {'tools': []},
        },
      }),
    );
    expect(invalidAnswer.statusCode, 400);

    final answered = await client.post(
      base.resolve('/api/mcp/bridge/answer'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({
        'id': request['id'],
        'response': {
          'jsonrpc': '2.0',
          'id': 2,
          'result': {'tools': []},
        },
      }),
    );
    expect(answered.statusCode, 200);
    final toolResponse = await toolFuture;
    expect(toolResponse.statusCode, 200);
    expect(jsonDecode(toolResponse.body)['result']['tools'], isEmpty);
  });

  test('MCP sessions are isolated between user credentials', () async {
    final first = auth.createUser('bob', 'test-password-456');
    final secondToken = auth.createSession(first.id);
    final secondCookie = auth.cookieFor(secondToken);
    final configA = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': cookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final configB = await client.post(
      base.resolve('/api/mcp/config'),
      headers: {'cookie': secondCookie, 'content-type': 'application/json'},
      body: jsonEncode({'enabled': true, 'token': ''}),
    );
    final tokenA = (jsonDecode(configA.body)['config'] as Map)['token'];
    final tokenB = (jsonDecode(configB.body)['config'] as Map)['token'];
    expect(tokenA, isNot(tokenB));

    final initA = await client.post(
      base.resolve('/mcp'),
      headers: {'authorization': 'Bearer $tokenA', 'content-type': 'application/json', 'accept': 'application/json, text/event-stream'},
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'initialize', 'params': {'protocolVersion': '2025-03-26', 'capabilities': {}, 'clientInfo': {'name': 'test-client', 'version': '1.0.0'}}}),
    );
    final sidA = initA.headers['mcp-session-id'];
    final crossUser = await client.delete(
      base.resolve('/mcp'),
      headers: {'authorization': 'Bearer $tokenB', 'mcp-session-id': sidA!, 'mcp-protocol-version': '2025-03-26'},
    );
    expect(crossUser.statusCode, 404);
    final initializedA = await client.post(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $tokenA',
        'content-type': 'application/json',
        'accept': 'application/json, text/event-stream',
        'mcp-session-id': sidA,
        'mcp-protocol-version': '2025-03-26',
      },
      body: jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    expect(initializedA.statusCode, 202);
    final sseRequest = http.Request('GET', base.resolve('/mcp'))
      ..headers.addAll({
        'authorization': 'Bearer $tokenA',
        'mcp-session-id': sidA,
        'mcp-protocol-version': '2025-03-26',
        'accept': 'text/event-stream',
      });
    final stillExists = await client.send(sseRequest);
    expect(stillExists.statusCode, 200);
    await stillExists.stream.listen((_) {}).cancel();
    final missingVersionDelete = await client.delete(
      base.resolve('/mcp'),
      headers: {'authorization': 'Bearer $tokenA', 'mcp-session-id': sidA},
    );
    expect(missingVersionDelete.statusCode, 400);
    final closed = await client.delete(
      base.resolve('/mcp'),
      headers: {
        'authorization': 'Bearer $tokenA',
        'mcp-session-id': sidA,
        'mcp-protocol-version': '2025-03-26',
      },
    );
    expect(closed.statusCode, 200);
  });
}
