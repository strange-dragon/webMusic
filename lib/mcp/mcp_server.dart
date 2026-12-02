// MCP server, browser side.
//
// The desktop build ran the MCP endpoint inside the app on 127.0.0.1. In the web
// fork the endpoint belongs to the server process (it owns the library, the
// plugins and the playback state), so all this class does is forward the config
// the settings page edits. The UI keeps the same object and fields, including
// the status line, which the server reports.

import '../backend/api.dart';
import 'config.dart';

/// Applies MCP settings on the server and exposes its status.
class McpServer {
  McpServer(this.app, {this.onStatusChanged});

  /// The AppState that owns the config; kept for call-site compatibility.
  final Object app;

  /// Called when the status line should refresh.
  final void Function()? onStatusChanged;

  /// Last status reported by the server: '' | 'running' | 'error: …'.
  String status = '';

  /// Whether the server currently has the endpoint up.
  bool get running => status == 'running';

  /// Sessions served since the server started.
  int sessionCount = 0;

  /// How many tools the endpoint exposes, for the lazy-mode hint.
  ({int core, int lazy, int total}) get toolCounts =>
      (core: 0, lazy: 0, total: _tools);
  int _tools = 0;

  /// Stops the endpoint (no-op here: the server owns the lifecycle).
  void stop({bool notify = true}) {
    status = '';
    if (notify) onStatusChanged?.call();
  }
  String? error;
  String endpoint = '';

  /// Pushes [config] to the server and refreshes the status.
  Future<void> applyConfig(McpConfig config) async {
    try {
      final j = await Api.instance.postJson('/api/mcp/config', config.toJson());
      status = '${j['status'] ?? ''}';
      error = j['error'] is String ? j['error'] as String : null;
      endpoint = '${j['endpoint'] ?? ''}';
      _tools = (j['tools'] as num?)?.toInt() ?? 0;
      sessionCount = (j['sessions'] as num?)?.toInt() ?? 0;
    } catch (e) {
      status = 'error';
      error = '$e';
    }
    onStatusChanged?.call();
  }
}
