// MCP gateway settings persisted in the signed-in NAS user's state.

import 'dart:convert';
import 'dart:math';

class McpConfig {
  const McpConfig({
    this.enabled = false,
    this.lazyLoading = true,
    this.readOnly = false,
    this.allowPanelPlayback = false,
    this.token = '',
  });

  /// Whether the NAS-hosted MCP gateway is enabled.
  final bool enabled;

  /// Lazy mode: when on, tools/list exposes only core tools + the discover/call meta tools,
  /// and extended tools are discovered and unlocked on demand; when off, every tool the current source supports is exposed.
  final bool lazyLoading;

  /// Read-only safe mode: blocks tools that modify remote/user data (editing or deleting playlists, posting comments, like/dislike, etc.).
  final bool readOnly;
  final bool allowPanelPlayback;

  /// Per-user Bearer token issued by the NAS server.
  final String token;

  McpConfig copyWith({
    bool? enabled,
    bool? lazyLoading,
    bool? readOnly,
    bool? allowPanelPlayback,
    String? token,
  }) => McpConfig(
    enabled: enabled ?? this.enabled,
    lazyLoading: lazyLoading ?? this.lazyLoading,
    readOnly: readOnly ?? this.readOnly,
    allowPanelPlayback: allowPanelPlayback ?? this.allowPanelPlayback,
    token: token ?? this.token,
  );

  factory McpConfig.fromJson(Object? raw) {
    if (raw is! Map) return const McpConfig();
    return McpConfig(
      enabled: raw['enabled'] == true,
      lazyLoading: raw['lazyLoading'] != false,
      readOnly: raw['readOnly'] == true,
      allowPanelPlayback: raw['allowPanelPlayback'] == true && raw['readOnly']!=true,
      token: raw['token'] is String ? raw['token'] as String : '',
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'lazyLoading': lazyLoading,
    'readOnly': readOnly,
    'allowPanelPlayback': allowPanelPlayback && !readOnly,
    'token': token,
  };

  /// Generates a random 32-digit hex token.
  static String generateToken() {
    final rng = Random.secure();
    final sb = StringBuffer();
    for (var i = 0; i < 16; i++) {
      sb.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  /// Streamable HTTP client config snippet (works for Cursor / Antigravity / Claude, etc.).
  String httpClientConfigJson({required String endpointUrl}) {
    final server = <String, Object?>{
      'url': endpointUrl,
      if (token.isNotEmpty)
        'headers': {'Authorization': 'Bearer $token'},
    };
    return const JsonEncoder.withIndent('  ').convert({
      'mcpServers': {'yesplaymusic': server},
    });
  }

  /// stdio bridge config for clients that only support the stdio transport.
  String stdioBridgeConfigJson({
    String bridgeScript = 'bin/ypm_mcp_bridge.dart',
    required String endpointUrl,
  }) {
    final args = <String>[
      'run',
      bridgeScript,
      '--url',
      endpointUrl,
      if (token.isNotEmpty) ...['--token', token],
    ];
    return const JsonEncoder.withIndent('  ').convert({
      'mcpServers': {
        'yesplaymusic': {'command': 'dart', 'args': args},
      },
    });
  }

  @override
  bool operator ==(Object other) =>
      other is McpConfig &&
      other.enabled == enabled &&
      other.lazyLoading == lazyLoading &&
      other.readOnly == readOnly &&
      other.allowPanelPlayback == allowPanelPlayback &&
      other.token == token;

  @override
  int get hashCode =>
      Object.hash(enabled, lazyLoading, readOnly, allowPanelPlayback, token);
}
