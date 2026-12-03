import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

import 'config.dart';
import 'api.dart';
import 'auth.dart';
import 'cache_routes.dart';
import 'db.dart';
import 'favorites_routes.dart';
import 'library_routes.dart';
import 'media.dart';
import 'plugin_routes.dart';
import 'playback_routes.dart';
import '../services/playback_session_service.dart';
import 'mcp_routes.dart';
import 'web_static.dart';
import '../library/local_source.dart';

/// The running server. Routes are wired here; each area (library, plugins,
/// media) registers its own handler from src/<area>/.
class YpmServer {
  YpmServer._(
    this._http,
    this.config,
    this.db,
    this.auth,
    this.library,
    this.plugins,
    this.mcp,
  );

  final HttpServer _http;
  final ServerConfig config;
  final Db db;
  final Auth auth;
  final LibraryRoutes library;
  final PluginRoutes plugins;
  final McpRoutes mcp;

  static final _log = Logger('server');

  /// Password generated for the `admin` account on first boot, so the caller
  /// can print it. Null on every later start.
  String? firstPassword;

  static Future<YpmServer> start(ServerConfig config) async {
    final db = Db.open(config);
    final auth = Auth(db);
    final api = ApiRouter(auth, db);

    final local = LocalSource(
      folders: config.musicDirs,
      cacheDir: config.coverCacheDir,
    );
    final library = LibraryRoutes(config: config, source: local, db: db);
    final recovered = library.hydrate();
    final plugins = PluginRoutes(config: config, db: db);
    final media = MediaRoutes(
      config: config,
      resolve: (userId, source, id, quality) async =>
          await library.resolve(source, id, quality) ??
          await plugins.resolve(userId, source, id, quality),
    );

    final router = Router(notFoundHandler: (req) => _notFound(req, config));

    router.get('/api/health', (Request req) {
      return _json({'ok': true, 'version': _serverVersion});
    });

    router.get('/api/version', (Request req) {
      return _json({
        'version': _serverVersion,
        'server': _serverVersion,
        // Bumped whenever the web bundle changes, so the client can notice a
        // new build without reloading the whole page.
        'web': _webBuildId(config.webDir),
        // Filled in by the update check once it can reach GitHub; an empty
        // string means "this is the newest build we know of".
        'latest': '',
        'repo': config.repoUrl,
        'releasePage': '${config.repoUrl}/releases',
        'updateAvailable': false,
      });
    });

    // The browser client buffers its log lines and posts them here so the
    // container log is the only place you have to look when something breaks.
    router.post('/api/log', (Request req) async {
      try {
        final body = await req.readAsString();
        if (body.isNotEmpty) _log.info('client: $body');
      } catch (_) {}
      return Response(204);
    });

    api.install(router);
    library.install(router, api, media);
    media.install(router, api);
    CacheRoutes(
      config: config,
      libraryStats: library.stats,
    ).install(router, api);
    plugins.install(router, api);
    PlaybackRoutes(PlaybackSessionService(db)).install(router, api);
    final mcp = McpRoutes(db, publicUrl: config.publicUrl);
    mcp.install(router, api);
    FavoriteRoutes(db: db).install(router, api);

    // Create the admin account before the socket opens, so the first request
    // can't land on a server with no users.
    final firstPassword = auth.ensureFirstAdmin();

    final handler = const Pipeline()
        .addMiddleware(_logging())
        .addHandler(router.call);

    final http = await shelf_io.serve(
      handler,
      config.host,
      config.port,
      poweredByHeader: null,
    );
    _log.info('listening on ${config.host}:${config.port}');
    final self = YpmServer._(http, config, db, auth, library, plugins, mcp);
    self.firstPassword = firstPassword;

    // Nothing in the index yet: walk the folders in the background so a fresh
    // container has something to show without anyone pressing "rescan".
    if (recovered == 0) {
      _log.info('曲库索引为空，开始首次扫描 ${config.musicDirs.join(', ')}');
      unawaited(
        library
            .scan()
            .then(
              (r) => _log.info(
                '首次扫描完成：${r['count']} 首'
                '${(r['unreadable'] as List).isEmpty ? '' : '，跳过 ${(r['unreadable'] as List).length} 个无法读取的目录'}',
              ),
            )
            .catchError((Object e) => _log.warning('首次扫描失败：$e')),
      );
    } else {
      _log.info('曲库索引已加载：$recovered 首');
    }
    return self;
  }

  Future<void> stop() async {
    await _http.close(force: true);
    mcp.close();
    await plugins.stop();
    db.close();
  }

  static const _serverVersion = '3.1.1-web';

  /// Identifies the built web bundle (Flutter writes a fresh main.dart.js per
  /// build; mtime is enough to tell two builds apart).
  static String _webBuildId(String webDir) {
    final main = File(p.join(webDir, 'main.dart.js'));
    if (!main.existsSync()) return 'none';
    return main.lastModifiedSync().millisecondsSinceEpoch.toRadixString(36);
  }

  static Middleware _logging() {
    return (inner) {
      return (req) async {
        final watch = Stopwatch()..start();
        final res = await inner(req);
        _log.fine(
          '${req.method} /${req.url.path} -> ${res.statusCode} '
          '(${watch.elapsedMilliseconds}ms)',
        );
        return res;
      };
    };
  }

  static Response _json(Object body, {int status = 200}) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  static Future<Response> _notFound(Request req, ServerConfig config) async {
    final path = req.url.path;
    if (path.startsWith('api/')) {
      return _json({'error': 'not_found'}, status: 404);
    }
    return _serveStatic(req, config);
  }

  /// Serves the Flutter Web build; unknown paths fall back to index.html so the
  /// client's own router handles deep links.
  static Future<Response> _serveStatic(Request req, ServerConfig config) =>
      serveWebAsset(req, config.webDir);
}
