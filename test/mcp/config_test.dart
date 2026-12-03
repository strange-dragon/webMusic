import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  test('legacy local port and optional-auth settings are ignored', () {
    final config = McpConfig.fromJson({
      'enabled': true,
      'port': 18888,
      'requireAuth': false,
      'lazyLoading': false,
      'readOnly': true,
      'token': List.filled(32, 't').join(),
    });

    expect(config.enabled, isTrue);
    expect(config.lazyLoading, isFalse);
    expect(config.readOnly, isTrue);
    expect(config.toJson().containsKey('port'), isFalse);
    expect(config.toJson().containsKey('requireAuth'), isFalse);
  });

  test('HTTP and stdio client snippets always use the NAS endpoint and token', () {
    final token = List.filled(32, 't').join();
    final config = McpConfig(token: token);
    final http = jsonDecode(config.httpClientConfigJson(
      endpointUrl: 'https://nas.example/mcp',
    )) as Map;
    final server = (http['mcpServers'] as Map)['yesplaymusic'] as Map;
    expect(server['url'], 'https://nas.example/mcp');
    expect((server['headers'] as Map)['Authorization'], 'Bearer $token');

    final stdio = jsonDecode(config.stdioBridgeConfigJson(
      endpointUrl: 'https://nas.example/mcp',
    )) as Map;
    final args = (((stdio['mcpServers'] as Map)['yesplaymusic'] as Map)['args'] as List);
    expect(args, contains('--url'));
    expect(args, contains('https://nas.example/mcp'));
    expect(args, contains('--token'));
    expect(args, isNot(contains('--port')));
  });
}
