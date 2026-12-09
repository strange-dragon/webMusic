// HTTP routes for server-owned metadata and client diagnostics.
// Kept separate from the application composition root so server lifecycle
// wiring does not also own endpoint-specific response logic.

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'config.dart';

class SystemRoutes {
  SystemRoutes(this.config);

  final ServerConfig config;
  static final _log = Logger('server');
  static const _serverVersion = '3.1.1-web';

  void install(Router router) {
    router.get('/api/health', (Request req) => json({
      'ok': true,
      'version': _serverVersion,
    }));

    router.get('/api/version', (Request req) => json({
      'version': _serverVersion,
      'server': _serverVersion,
      'web': _webBuildId(config.webDir),
      'latest': '',
      'repo': config.repoUrl,
      'releasePage': '${config.repoUrl}/releases',
      'updateAvailable': false,
    }));

    router.post('/api/log', (Request req) async {
      try {
        final body = await req.readAsString();
        if (body.isNotEmpty) _log.info('client: $body');
      } catch (_) {}
      return Response(204);
    });
  }

  static String _webBuildId(String webDir) {
    final main = File(p.join(webDir, 'main.dart.js'));
    if (!main.existsSync()) return 'none';
    return main.lastModifiedSync().millisecondsSinceEpoch.toRadixString(36);
  }
}
