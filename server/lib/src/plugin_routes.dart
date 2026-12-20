// Plugin hosting for the browser client.
//
// On the desktop build each plugin ran in an isolate inside the app and the UI
// read the plugin folder directly. There is no app on a server, so this is the
// other half: the plugins are started here (one isolate each, see
// plugin_source.dart), and the browser talks to them through these routes.
//
// Plugin code is installed server-wide, but each authenticated account gets
// its own runtime, storage, settings and event stream.
//
// Staging: fetching a plugin copies it to `plugins/.staging-<micros>` and parks
// the package here until the user confirms. The token handed to the browser is
// that absolute path; every use of it is checked to be inside `plugins/` and to
// still look like a staging directory, so a forged token can't delete anything
// else.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../plugin/installer.dart';
import '../library/local_source.dart';
import '../services/plugin_local_library.dart';
import '../plugin/locale.dart';
import '../plugin/manifest.dart';
import '../plugin/plugin_source.dart';
import '../services/plugin_catalog_service.dart';
import '../services/plugin_interaction_service.dart';
import '../services/plugin_invocation_service.dart';
import '../services/plugin_runtime_registry.dart';
import '../services/plugin_store_service.dart';

import 'package:ypm_core/ypm_core.dart' show Op, SourceError;

import 'api.dart';
import 'config.dart';
import 'db.dart';
import 'media.dart' show MediaRoutes;
import '../services/media_service.dart' show Origin;
import '../services/plugin_stream_service.dart';

class PluginRoutes {
  PluginRoutes({
    required this.config,
    required this.db,
    LocalSource? localSource,
  }) {
    if (localSource != null) {
      const key = 'pluginLocalLibraryOpaqueIdKey';
      final saved = db.readMeta(key);
      final random = Random.secure();
      final bytes = saved == null
          ? List<int>.generate(32, (_) => random.nextInt(256))
          : base64Url.decode(saved);
      if (saved == null) db.writeMeta(key, base64Url.encode(bytes));
      _localLibrary = PluginLocalLibrary(localSource, config, bytes);
    }
    PluginSource.onAsk = _onPluginAsk;
    // Restore the server-wide UI language before any per-user runtime starts.
    final savedLanguage = db.readMeta(_pluginLanguageKey);
    if (savedLanguage != null && _validLanguage(savedLanguage)) {
      PluginSource.language = savedLanguage;
    }
  }

  final ServerConfig config;
  final Db db;
  static const _processPermissionKey = 'pluginProcessPermissions';
  static const _pluginLanguageKey = 'pluginLanguage';
  static const _localLibraryKey = 'pluginLocalLibraryPermissions';
  PluginLocalLibrary? _localLibrary;
  final _libraryGrantGeneration = <String, int>{};
  final _libraryRuntimeGeneration = Expando<int>();
  int _nextLibraryRuntime = 0;
  final PluginInteractionService interactions = PluginInteractionService();
  // Runtime state is keyed by plugin ID + account ID. Installation and
  // permission changes still coordinate all instances of a plugin.
  final PluginRuntimeRegistry runtimes = PluginRuntimeRegistry();
  late final PluginCatalogService catalogService = PluginCatalogService(
    pluginDirectory: config.pluginDir,
  );
  late final PluginStreamService streams = PluginStreamService(
    runtimes: runtimes,
    findPlugin: _find,
    resolveLocal: (plugin, id) async =>
        _libraryAllowed(plugin) ? _localLibrary!.resolve(id) : null,
    resolveFile: (plugin, path) async {
      // host.files is a per-user capability and does not require the
      // administrator's NAS-library grant. Keep its data root separate from
      // musicDirs so a plugin cannot use this path to bypass that grant.
      if (_localLibrary != null &&
          runtimes.isCurrent(plugin) &&
          plugin.stopped == null) {
        final owned = await _localLibrary!.resolveFilePath(
          path,
          extraRoots: [plugin.dataDir],
          includeMusicRoots: false,
        );
        if (owned != null) return owned;
      }
      // Reading the shared NAS music roots still requires the explicit
      // localLibrary permission and administrator grant.
      return _libraryAllowed(plugin)
          ? _localLibrary!.resolveFilePath(path)
          : null;
    },
  );
  late final PluginInvocationService invocations = PluginInvocationService(
    interactions: interactions,
    streams: streams,
    withPluginLock: (id, action) => _withPluginLock<Object?>(id, action),
  );

  Future<T> _withPluginLock<T>(String id, Future<T> Function() action) =>
      runtimes.protect(id, action);

  Future<Object?> _onPluginAsk(
    PluginSource plugin,
    String op,
    Map<String, Object?> args,
  ) async {
    if (op.startsWith('localLibrary.')) {
      final allowed = _libraryAllowed(plugin);
      if (op == 'localLibrary.available') return allowed;
      if (!allowed) throw StateError('请让管理员为此插件开启 NAS 本地曲库读取权限');
      final library = _localLibrary!;
      final id = args['itemId'] as String? ?? '';
      switch (op) {
        case 'localLibrary.page':
          return library.page(args, plugin.manifest.id);
        case 'localLibrary.album':
          return library.album(
            id,
            plugin.manifest.id,
            args,
            _detailScope(plugin),
          );
        case 'localLibrary.artist':
          return library.artist(
            id,
            plugin.manifest.id,
            args,
            _detailScope(plugin),
          );
        case 'localLibrary.stream':
          final stream = await library.stream(id);
          return {
            'url': stream.url,
            'type': stream.type,
            'quality': stream.quality,
            'size': stream.size,
          };
      }
      throw StateError('不支持的曲库操作');
    }
    if (op == 'player.current' || op == 'player.lyrics') {
      final permission = op == 'player.current' ? 'state' : 'lyrics';
      if (!plugin.manifest.player.contains(permission)) {
        throw StateError('missing player permission "$permission"');
      }
      final userId = plugin.invokingUserId;
      final sessionId = plugin.invokingUiSession;
      if (userId == null || sessionId == null || sessionId.isEmpty) {
        throw StateError('host.player: no active browser invocation');
      }
      return plugin.requestPlayerSnapshot(userId, sessionId, permission);
    }
    if (op == 'openURL') {
      final url = args['url'];
      if (url is! String || plugin.invokingUserId == null) {
        throw StateError('host.openURL: no active browser invocation');
      }
      plugin.queueOpenUrl(url);
      return null;
    }
    if (op == 'ui.toast') {
      final text = args['text'];
      if (text is! String || plugin.invokingUserId == null) {
        throw StateError('ui.toast: no active browser invocation');
      }
      plugin.queueUiToast(text);
      return null;
    }
    if (op == 'ui.dialog') {
      final userId = plugin.invokingUserId;
      final sessionId = plugin.invokingUiSession;
      if (userId == null || sessionId == null || sessionId.isEmpty) {
        throw StateError('ui.dialog: no active browser invocation');
      }
      return plugin.requestUiDialog(userId, sessionId, args);
    }
    if (op == 'cache.invalidate') {
      final raw = args['paths'];
      if (raw == null) {
        plugin.queueCacheInvalidation(null);
        _invalidateStreamCache();
      } else if (raw is List && raw.every((x) => x is String)) {
        final paths = raw.cast<String>();
        plugin.queueCacheInvalidation(paths);
        if (paths.any(
          (path) => path == 'stream' || path.startsWith('stream/'),
        )) {
          _invalidateStreamCache();
        }
      } else {
        throw StateError('cache.invalidate: invalid paths payload');
      }
      return null;
    }
    if (op != 'signInPrompt') {
      throw StateError('$op is not available in the NAS web edition');
    }
    interactions.publishSignInPrompt(plugin.manifest.id, plugin.userId, args);
    return null;
  }

  void _invalidateStreamCache() => streams.invalidate();

  String _detailScope(PluginSource plugin) => jsonEncode([
    plugin.userId,
    _libraryGrantGeneration[plugin.manifest.id] ?? 0,
    _libraryRuntimeGeneration[plugin] ??= ++_nextLibraryRuntime,
  ]);

  bool _libraryAllowed(PluginSource plugin) =>
      _localLibrary != null &&
      plugin.manifest.localLibrary &&
      runtimes.isCurrent(plugin) &&
      plugin.stopped == null &&
      _permissions(_localLibraryKey).contains(plugin.manifest.id);

  Future<NasScrapeTarget?> resolveNasScrapeTarget(
    int userId,
    String source,
    String kind,
    String id,
    String? revision,
  ) async {
    final plugin = _find(source, userId);
    if (plugin == null || !_libraryAllowed(plugin)) return null;
    final scope = _detailScope(plugin);
    final target = await _localLibrary!.scrapeTarget(
      kind,
      id,
      source,
      scope,
      revision: revision,
    );
    bool stillCurrent() =>
        _libraryAllowed(plugin) &&
        _detailScope(plugin) == scope &&
        (target?.stillCurrent() ?? false);
    if (target == null || !stillCurrent()) return null;
    return (
      value: target.value,
      title: target.title,
      artist: target.artist,
      revision: target.revision,
      stillCurrent: stillCurrent,
    );
  }

  Set<String> _programPermissions() => _permissions(_processPermissionKey);

  Set<String> _permissions(String key) {
    try {
      final raw = db.readMeta(key);
      final value = raw == null ? null : jsonDecode(raw);
      return {
        for (final id in (value is List ? value : const []))
          if (id is String && id.isNotEmpty) id,
      };
    } catch (_) {
      return {};
    }
  }

  /// Fetched but not installed packages by staging directory.
  final _staged = <String, PluginPackage>{};

  /// What can be installed (official plugins and the `yesplaymusic-plugin`
  /// topic on GitHub). Anyone signed in may look; installing is admin only.
  final PluginStoreService store = PluginStoreService();

  void install(
    Router router,
    ApiRouter api, {
    MediaRoutes? media,
    Future<(File, String)> Function(String)? localCover,
  }) {
    if (media != null && localCover != null) {
      router.get(
        '/api/plugins/<id>/local-cover/<coverId>',
        api.authed((req, user) async {
          final plugin = _find(req.params['id']!, user.id);
          if (plugin == null || !_libraryAllowed(plugin)) {
            return jsonError(404, '找不到本地封面');
          }
          try {
            final id = Uri.decodeComponent(req.params['coverId'] ?? '');
            final path = _localLibrary?.coverPath(id);
            if (path == null) return jsonError(404, '找不到本地封面');
            final (file, _) = await localCover(path);
            final type = await PluginLocalLibrary.coverContentType(file);
            if (type == null) return jsonError(404, '找不到本地封面');
            // The user may revoke a capability while the filesystem check is
            // pending. Recheck before beginning a response.
            if (!_libraryAllowed(plugin)) return jsonError(404, '找不到本地封面');
            final response = await media.serveFile(
              req,
              file,
              contentType: type,
            );
            return response.change(
              headers: {
                'cache-control': 'private, no-store',
                'x-content-type-options': 'nosniff',
              },
            );
          } catch (_) {
            // A missing/invalid cover is an ordinary placeholder, not a
            // filesystem error or path to expose in the plugin-facing route.
            return jsonError(404, '找不到本地封面');
          }
        }),
      );
    }
    router.get(
      '/api/plugins/store',
      api.authed((req, user) async {
        // Only an admin may force a refresh; the service still rate-limits it.
        final refresh =
            user.isAdmin && req.url.queryParameters['refresh'] == '1';
        return json((await store.load(refresh: refresh)).toJson());
      }),
    );

    router.post(
      '/api/plugins/list',
      api.authed((req, user) async => json(await _list(user.id, user.isAdmin))),
    );

    router.post(
      '/api/plugins/reload',
      api.admin((req, user) async {
        final body = await readJson(req);
        final dir = _insidePlugins('${body['dir'] ?? ''}');
        if (dir == null) return jsonError(400, '插件目录不在 plugins/ 下');
        if (!File(p.join(dir, 'plugin.json')).existsSync()) {
          return jsonError(404, '这个目录里没有 plugin.json');
        }
        final id = pluginIdIn(dir);
        return _withPluginLock(id, () async {
          final currentDir = _insidePlugins(dir);
          if (currentDir == null ||
              !File(p.join(currentDir, 'plugin.json')).existsSync()) {
            return jsonError(404, '插件目录已不存在');
          }
          final current = _find(id, user.id);
          if (current != null && current.stopped == null) {
            return json({'plugin': _json(current)});
          }
          await _closePluginInstances(id);
          _invalidateStreamCache();
          final allowPrograms = _programPermissions().contains(id);
          try {
            final source = await PluginSource.start(
              currentDir,
              dataRoot: await _prepareUserData(user.id, user.isAdmin, id),
              userId: user.id,
              allowPrograms: allowPrograms,
              onLog: _logger(id),
            );
            source.setLanguage(PluginSource.language);
            _putRunning(id, user.id, source, allowPrograms);
            return json({'plugin': _json(source)});
          } on SourceError catch (e) {
            return jsonError(500, e.reason);
          } catch (e) {
            return jsonError(500, '$e');
          }
        });
      }),
    );

    router.post(
      '/api/plugins/<id>/invoke',
      api.authed((req, user) async {
        final s = _find(req.params['id']!, user.id);
        if (s == null) return jsonError(404, '插件未运行');
        final body = await readJson(req);
        final op = '${body['op'] ?? ''}';
        if (op.isEmpty) return jsonError(400, '缺少 op');
        if (op == Op.lyricsChanged && !s.manifest.player.contains('lyrics')) {
          return jsonError(403, '缺少播放器歌词权限');
        }
        final params = body['params'];
        final typedParams = params is Map
            ? params.cast<String, Object?>()
            : null;
        final rawUiSession = body['uiSession'];
        final uiSession =
            rawUiSession is String &&
                rawUiSession.length >= 16 &&
                rawUiSession.length <= 128
            ? rawUiSession
            : '';
        if (op == Op.stream && '${typedParams?['id'] ?? ''}'.isEmpty) {
          return jsonError(400, '缺少歌曲 ID');
        }
        final result = await invocations.invoke(
          source: s,
          userId: user.id,
          op: op,
          params: typedParams,
          uiSession: uiSession,
        );
        if (result.signInConflict) {
          return jsonError(409, '这个音乐源正在另一个登录流程中');
        }
        return json(result.toJson());
      }),
    );

    router.get(
      '/api/plugins/<id>/ui-dialog',
      api.authed((req, user) async {
        final source = _find(req.params['id']!, user.id);
        if (source == null) return jsonError(404, '插件未运行');
        final session = req.url.queryParameters['session'] ?? '';
        if (session.length < 16 || session.length > 128) {
          return jsonError(400, '无效的 UI 会话标识');
        }
        return json(interactions.pollUiRequests(source, user.id, session));
      }),
    );

    router.post(
      '/api/plugins/<id>/ui-dialog/answer',
      api.authed((req, user) async {
        final source = _find(req.params['id']!, user.id);
        if (source == null) return jsonError(404, '插件未运行');
        final body = await readJson(req);
        final session = body['session'];
        final id = body['id'];
        if (session is! String ||
            session.length < 16 ||
            session.length > 128 ||
            id is! String ||
            id.isEmpty ||
            id.length > 32) {
          return jsonError(400, '无效的 UI 对话请求');
        }
        final kind = body['kind'] ?? 'dialog';
        if (kind != 'dialog' && kind != 'player') {
          return jsonError(400, '未知的插件 UI 请求类型');
        }
        final accepted = interactions.answerUiRequest(
          source: source,
          userId: user.id,
          session: session,
          id: id,
          kind: kind as String,
          snapshot: body['snapshot'],
          confirmed: body['confirmed'] == true,
        );
        return json({'ok': accepted});
      }),
    );

    router.get(
      '/api/plugins/<id>/sign-in-prompt',
      api.authed((req, user) async {
        return json(interactions.signInPrompt(req.params['id']!, user.id));
      }),
    );

    router.get(
      '/api/plugins/<id>/settings',
      api.authed((req, user) async {
        final source = _find(req.params['id']!, user.id);
        if (source == null) return jsonError(404, '插件未运行');
        return json({'settings': source.settings});
      }),
    );

    router.post(
      '/api/plugins/<id>/settings',
      api.authed((req, user) async {
        final s = _find(req.params['id']!, user.id);
        if (s == null) return jsonError(404, '插件未运行');
        final body = await readJson(req);
        final key = '${body['key'] ?? ''}';
        if (key.isEmpty) return jsonError(400, '缺少 key');
        return _withPluginLock(s.manifest.id, () async {
          await s.setSetting(key, '${body['value'] ?? ''}');
          _invalidateStreamCache();
          return json({'ok': true, 'settings': s.settings});
        });
      }),
    );

    router.get(
      '/api/plugins/<id>/local-library-permission',
      api.admin((req, user) async {
        final id = req.params['id']!;
        if (_dirForId(id) == null) return jsonError(404, '插件不存在');
        return json({'enabled': _permissions(_localLibraryKey).contains(id)});
      }),
    );
    router.post(
      '/api/plugins/<id>/local-library-permission',
      api.admin((req, user) async {
        final id = req.params['id']!;
        final rawEnabled = (await readJson(req))['enabled'];
        if (rawEnabled is! bool) return jsonError(400, 'enabled 必须是布尔值');
        final enabled = rawEnabled;
        return _withPluginLock(id, () async {
          final dir = _dirForId(id);
          if (dir == null) return jsonError(404, '插件不存在');
          final mf = parseManifest(
            await File(p.join(dir, 'plugin.json')).readAsString(),
          );
          if (!mf.localLibrary || _localLibrary == null) {
            return jsonError(400, '该插件没有声明 NAS 本地曲库权限');
          }
          final grants = _permissions(_localLibraryKey);
          final changed = enabled ? grants.add(id) : grants.remove(id);
          db.writeMeta(_localLibraryKey, jsonEncode(grants.toList()..sort()));
          if (changed)
            _libraryGrantGeneration.update(id, (n) => n + 1, ifAbsent: () => 1);
          _invalidateStreamCache();
          return json({'enabled': enabled});
        });
      }),
    );

    router.get(
      '/api/plugins/<id>/process-permission',
      api.admin((req, user) async {
        final id = req.params['id']!;
        if (_dirForId(id) == null) return jsonError(404, '插件不存在');
        return json({'enabled': _programPermissions().contains(id)});
      }),
    );

    router.post(
      '/api/plugins/<id>/process-permission',
      api.admin((req, user) async {
        final id = req.params['id']!;
        final body = await readJson(req);
        final enabled = body['enabled'] == true;
        return _withPluginLock(id, () async {
          final dir = _dirForId(id);
          if (dir == null) return jsonError(404, '插件不存在');
          final manifest = parseManifest(
            await File(p.join(dir, 'plugin.json')).readAsString(),
          );
          if (manifest.process.isEmpty) {
            return jsonError(400, '这个插件没有声明本地程序权限');
          }
          final grants = _programPermissions();
          enabled ? grants.add(id) : grants.remove(id);
          db.writeMeta(
            _processPermissionKey,
            jsonEncode(grants.toList()..sort()),
          );
          await _closePluginInstances(id);
          _invalidateStreamCache();
          try {
            final source = await PluginSource.start(
              dir,
              dataRoot: await _prepareUserData(user.id, true, id),
              userId: user.id,
              allowPrograms: enabled,
              onLog: _logger(id),
            );
            source.setLanguage(PluginSource.language);
            _putRunning(id, user.id, source, enabled);
            return json({'plugin': _json(source)});
          } on SourceError catch (e) {
            return jsonError(500, e.reason);
          } catch (e) {
            return jsonError(500, '$e');
          }
        });
      }),
    );

    router.post(
      '/api/plugins/language/initialize',
      api.admin((req, user) => _initializeRuntimeLanguage(req)),
    );

    router.post(
      '/api/plugins/language',
      api.admin((req, user) => _setRuntimeLanguage(req)),
    );

    // Compatibility alias for previous browser clients. The preference is
    // NAS-wide, so this route also broadcasts to every running plugin isolate.
    router.post(
      '/api/plugins/<id>/language',
      api.admin(
        (req, user) => _setRuntimeLanguage(
          req,
          pluginId: req.params['id'],
          userId: user.id,
        ),
      ),
    );

    router.get(
      '/api/plugins/<id>/locale',
      api.authed((req, user) async {
        final s = _find(req.params['id']!, user.id);
        if (s == null) return jsonError(404, '插件未运行');
        final lang = req.url.queryParameters['lang'] ?? 'zh-CN';
        return json({'table': loadPluginLocale(s.dir, lang)});
      }),
    );

    // Covers for the plugin list: the browser shows them with <img>, so this
    // one has to stay a plain file response through the session cookie.
    router.get(
      '/api/plugins/<id>/icon',
      api.authed((req, user) async {
        final s = _find(req.params['id']!, user.id);
        if (s == null) return jsonError(404, '插件未运行');
        final rel = s.manifest.icon;
        if (rel.isEmpty) return jsonError(404, '这个插件没有图标');
        final file = File(p.normalize(p.join(s.dir, rel)));
        if (!p.isWithin(s.dir, file.path) || !file.existsSync()) {
          return jsonError(404, '图标文件不存在');
        }
        try {
          if (!p.isWithin(
            Directory(s.dir).resolveSymbolicLinksSync(),
            file.resolveSymbolicLinksSync(),
          ))
            return jsonError(404, '图标文件不存在');
        } on FileSystemException {
          return jsonError(404, '图标文件不存在');
        }
        return Response.ok(
          file.openRead(),
          headers: {
            'content-type': _iconType(file.path),
            'content-length': '${await file.length()}',
            // Plugin folders change only when the plugin is reinstalled.
            'cache-control': 'public, max-age=86400',
          },
        );
      }),
    );

    // ── installing ──

    router.post(
      '/api/plugins/fetch',
      api.admin((req, user) async {
        final body = await readJson(req);
        final link = '${body['link'] ?? ''}'.trim();
        final folder = '${body['folder'] ?? ''}'.trim();
        if (link.isEmpty && folder.isEmpty) {
          return jsonError(400, '请提供插件链接或服务端目录');
        }
        try {
          final pkg = folder.isNotEmpty
              ? await fetchPluginFromFolder(
                  p.normalize(p.absolute(folder)),
                  pluginsRoot: config.pluginDir,
                )
              : await fetchPlugin(link, pluginsRoot: config.pluginDir);
          _staged[pkg.stage] = pkg;
          return json({'package': _packageJson(pkg)});
        } on InstallError catch (e) {
          return jsonError(400, e.message);
        } catch (e) {
          return jsonError(500, '$e');
        }
      }),
    );

    router.post(
      '/api/plugins/install',
      api.admin((req, user) async {
        final body = await readJson(req);
        final token = '${body['token'] ?? ''}';
        final pkg = _staged[token];
        if (pkg == null) return jsonError(404, '安装包已失效，请重新获取');
        final replace = '${body['replace'] ?? ''}';
        if (replace.isNotEmpty && _insidePlugins(replace) == null) {
          return jsonError(400, '要替换的目录不在 plugins/ 下');
        }
        return _withPluginLock(pkg.manifest.id, () async {
          // Install and discard can arrive from different browser tabs. Claim
          // the staged package only after acquiring the same plugin lock.
          if (!identical(_staged[token], pkg)) {
            return jsonError(404, '安装包已失效，请重新获取');
          }
          if (replace.isNotEmpty && _insidePlugins(replace) == null) {
            return jsonError(400, '要替换的目录不在 plugins/ 下');
          }
          _staged.remove(token);
          final previousDir = _dirForId(pkg.manifest.id);
          PluginManifest? oldManifest;
          if (previousDir != null) {
            try {
              oldManifest = parseManifest(
                await File(p.join(previousDir, 'plugin.json')).readAsString(),
              );
            } catch (_) {}
          }
          await _closePluginInstances(pkg.manifest.id);
          try {
            final dir = await installPlugin(
              pkg,
              pluginsRoot: config.pluginDir,
              replace: replace.isEmpty ? null : replace,
            );
            final grants = _programPermissions()..remove(pkg.manifest.id);
            db.writeMeta(
              _processPermissionKey,
              jsonEncode(grants.toList()..sort()),
            );
            if (oldManifest == null ||
                !oldManifest.localLibrary ||
                !pkg.manifest.localLibrary ||
                pkg.origin.isEmpty ||
                oldManifest.repository.isEmpty ||
                oldManifest.repository != pkg.manifest.repository ||
                !sameOrigin(pkg.origin, oldManifest.repository)) {
              final libraryGrants = _permissions(_localLibraryKey)
                ..remove(pkg.manifest.id);
              db.writeMeta(
                _localLibraryKey,
                jsonEncode(libraryGrants.toList()..sort()),
              );
            }
            _invalidateStreamCache();
            return json({'id': pkg.manifest.id, 'dir': dir});
          } on InstallError catch (e) {
            await pkg.discard();
            return jsonError(400, e.message);
          } catch (e) {
            await pkg.discard();
            return jsonError(500, '$e');
          }
        });
      }),
    );

    router.post(
      '/api/plugins/discard',
      api.admin((req, user) async {
        final body = await readJson(req);
        final token = '${body['token'] ?? ''}';
        final pkg = _staged[token];
        if (pkg == null) return jsonError(404, '安装包已失效，请重新获取');
        if (_insidePlugins(token, stagingOnly: true) == null) {
          return jsonError(400, '无效的安装包');
        }
        return _withPluginLock(pkg.manifest.id, () async {
          if (!identical(_staged[token], pkg)) {
            return jsonError(404, '安装包已失效，请重新获取');
          }
          final dir = _insidePlugins(token, stagingOnly: true);
          if (dir == null) return jsonError(400, '无效的安装包');
          _staged.remove(token);
          try {
            await Directory(dir).delete(recursive: true);
          } catch (_) {
            // Already gone.
          }
          return json({'ok': true});
        });
      }),
    );

    router.post(
      '/api/plugins/uninstall',
      api.admin((req, user) async {
        final body = await readJson(req);
        final id = '${body['id'] ?? ''}';
        final dir = _insidePlugins('${body['dir'] ?? ''}');
        if (id.isEmpty || dir == null || !Directory(dir).existsSync()) {
          return jsonError(400, '无效的插件目录');
        }
        if (pluginIdIn(dir) != id) return jsonError(400, '插件 ID 不匹配');
        return _withPluginLock(id, () async {
          final currentDir = _insidePlugins(dir);
          if (currentDir == null || !Directory(currentDir).existsSync()) {
            return jsonError(404, '插件目录已不存在');
          }
          if (pluginIdIn(currentDir) != id) {
            return jsonError(400, '插件 ID 不匹配');
          }
          await _closePluginInstances(id);
          final grants = _programPermissions()..remove(id);
          db.writeMeta(
            _processPermissionKey,
            jsonEncode(grants.toList()..sort()),
          );
          final libraryGrants = _permissions(_localLibraryKey)..remove(id);
          db.writeMeta(
            _localLibraryKey,
            jsonEncode(libraryGrants.toList()..sort()),
          );
          _invalidateStreamCache();
          try {
            await Directory(currentDir).delete(recursive: true);
            final legacyData = Directory(p.join(config.pluginDataDir, id));
            if (await legacyData.exists()) {
              await legacyData.delete(recursive: true);
            }
            // Plugin data is isolated by NAS account; uninstall must remove
            // every account's copy, not just the pre-isolation legacy path.
            final usersRoot = Directory(p.join(config.pluginDataDir, 'users'));
            if (await usersRoot.exists()) {
              for (final entry in usersRoot.listSync(followLinks: false)) {
                if (entry is! Directory ||
                    FileSystemEntity.isLinkSync(entry.path)) {
                  continue;
                }
                final userData = Directory(p.join(entry.path, id));
                if (await userData.exists()) {
                  await userData.delete(recursive: true);
                }
              }
            }
            return json({'ok': true});
          } on FileSystemException catch (e) {
            return jsonError(500, '卸载插件失败：${e.message}');
          }
        });
      }),
    );

    router.post(
      '/api/plugins/latest-version',
      api.authed((req, user) async {
        final body = await readJson(req);
        final owner = '${body['owner'] ?? ''}';
        final repo = '${body['repo'] ?? ''}';
        if (owner.isEmpty || repo.isEmpty) return jsonError(400, '缺少仓库');
        final tag = '${body['tag'] ?? ''}';
        try {
          final v = await latestGitHubVersion(
            GitHubRef(owner, repo, tag: tag.isEmpty ? null : tag),
            strict: body['strict'] == true,
          );
          return json({'version': v ?? ''});
        } on InstallError catch (e) {
          return jsonError(400, e.message);
        }
      }),
    );
  }

  /// Stops every plugin isolate (server shutdown).
  Future<void> stop() async {
    // The HTTP listener is stopped before this method; wait for any lifecycle
    // operation already in progress before closing the remaining isolates.
    await runtimes.stopAll();
    _invalidateStreamCache();
  }

  /// Resolves an online track through the server-side plugin host.
  Future<Origin?> resolve(
    int userId,
    String source,
    String id,
    String quality,
  ) => streams.resolve(userId, source, id, quality);

  // ── helpers ──

  static bool _validLanguage(String tag) =>
      tag.length <= 64 &&
      RegExp(r'^[A-Za-z]{2,8}(?:-[A-Za-z0-9]{1,8})*$').hasMatch(tag);

  Future<Response> _initializeRuntimeLanguage(Request req) async {
    final body = await readJson(req);
    final saved = db.readMeta(_pluginLanguageKey);
    if (saved != null && _validLanguage(saved)) {
      return json({'ok': true, 'configured': true, 'language': saved});
    }
    final tag = '${body['language'] ?? ''}'.trim();
    if (!_validLanguage(tag)) return jsonError(400, 'language 格式无效');
    _applyRuntimeLanguage(tag);
    return json({'ok': true, 'configured': true, 'language': tag});
  }

  Future<Response> _setRuntimeLanguage(
    Request req, {
    String? pluginId,
    int? userId,
  }) async {
    if (pluginId != null &&
        (userId == null || _find(pluginId, userId) == null)) {
      return jsonError(404, '插件未运行');
    }
    final body = await readJson(req);
    final tag = '${body['language'] ?? ''}'.trim();
    if (!_validLanguage(tag)) return jsonError(400, 'language 格式无效');
    _applyRuntimeLanguage(tag);
    return json({'ok': true, 'language': tag});
  }

  void _applyRuntimeLanguage(String tag) {
    PluginSource.language = tag;
    db.writeMeta(_pluginLanguageKey, tag);
    for (final source in runtimes.activeSources) {
      if (source.stopped == null) source.setLanguage(tag);
    }
  }

  String? _dirForId(String id) {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$').hasMatch(id)) return null;
    final root = Directory(config.pluginDir);
    if (!root.existsSync()) return null;
    for (final entry in root.listSync(followLinks: false)) {
      if (entry is! Directory || FileSystemEntity.isLinkSync(entry.path))
        continue;
      try {
        if (pluginIdIn(entry.path) == id) return entry.path;
      } catch (_) {}
    }
    return null;
  }

  String _userDataRoot(int userId) =>
      p.join(config.pluginDataDir, 'users', '$userId');

  Future<String> _prepareUserData(
    int userId,
    bool isAdmin,
    String pluginId,
  ) async {
    final root = _userDataRoot(userId);
    if (isAdmin) {
      final legacy = Directory(p.join(config.pluginDataDir, pluginId));
      final target = Directory(p.join(root, pluginId));
      if (await legacy.exists() && !await target.exists()) {
        await target.parent.create(recursive: true);
        await legacy.rename(target.path);
      }
    }
    return root;
  }

  PluginSource? _find(String id, int userId) => runtimes.find(id, userId);

  void _putRunning(
    String id,
    int userId,
    PluginSource source,
    bool allowPrograms,
  ) {
    runtimes.register(id, userId, source, allowPrograms, onStopped: _onStopped);
  }

  Future<void> _closePluginInstances(String id) async {
    await runtimes.closePlugin(id);
    interactions.closePlugin(id);
    _invalidateStreamCache();
  }

  void _onStopped(PluginSource s) {
    if (!runtimes.containsSource(s)) return;
    _invalidateStreamCache();
  }

  void Function(String level, String message) _logger(String id) =>
      (level, message) => stdout.writeln('[plugin $id] $level: $message');

  Future<Map<String, Object?>> _list(int userId, bool isAdmin) async {
    final catalog = await catalogService.discover();
    final failed = Map<String, String>.of(catalog.failed);
    final skipped = <String, Object?>{};
    final plugins = <Map<String, Object?>>[];
    final present = catalog.presentIds;

    for (final entry in catalog.entries) {
      final dir = entry.directory;
      final id = entry.id;
      final pluginJson = await _withPluginLock(id, () async {
        if (!Directory(dir).existsSync() ||
            !File(p.join(dir, 'plugin.json')).existsSync()) {
          return null;
        }
        var source = runtimes.find(id, userId);
        // Read the grant only after the lock: a permission update may have
        // completed while this list request waited behind it.
        final wantPrograms = _programPermissions().contains(id);
        if (source != null &&
            (source.dir != dir ||
                runtimes.requestedProgramPermission(id, userId) !=
                    wantPrograms ||
                source.stopped != null)) {
          await source.close();
          source = null;
          runtimes.remove(id, userId);
          _invalidateStreamCache();
        }
        if (source == null) {
          try {
            source = await PluginSource.start(
              dir,
              dataRoot: await _prepareUserData(userId, isAdmin, id),
              userId: userId,
              allowPrograms: wantPrograms,
              onLog: _logger(id),
            );
          } on SourceError catch (e) {
            failed[dir] = e.reason;
            return null;
          } catch (e) {
            failed[dir] = '$e';
            return null;
          }
          source.setLanguage(PluginSource.language);
          _putRunning(id, userId, source, wantPrograms);
        }
        return _json(source);
      });
      if (pluginJson != null) plugins.add(pluginJson);
    }

    // Folders that vanished or were disabled: release their isolates. Disabled
    // ones never reached [present], so one loop covers both cases.
    for (final key in runtimes.keysForUser(userId)) {
      final id = key.substring(0, key.lastIndexOf('::'));
      await _withPluginLock(id, () async {
        if (present.contains(id)) return;
        final source = runtimes.removeKey(key);
        if (source != null) {
          await source.close();
          _invalidateStreamCache();
        }
      });
    }

    return {
      'plugins': plugins,
      'failed': failed,
      'disabled': skipped,
      'pluginDir': config.pluginDir,
    };
  }

  Map<String, Object?> _json(PluginSource s) => {
    'id': s.manifest.id,
    'manifest': s.manifest.raw,
    'dir': s.dir,
    'exports': s.exports.toList()..sort(),
    // Only boolean settings are needed by the browser to compute operation
    // availability. Text/password settings stay server-side and are admin-only.
    'settings': {
      for (final setting in s.manifest.info.settings)
        if (setting.type == 'boolean') setting.key: s.setting(setting.key),
    },
    'allowPrograms': s.allowPrograms,
    if (s.stopped != null) 'stopped': s.stopped,
  };

  Map<String, Object?> _packageJson(PluginPackage pkg) => {
    'token': pkg.stage,
    'manifest': pkg.manifest.raw,
    'ops': pkg.ops.toList()..sort(),
    'origin': pkg.origin,
    'source': pkg.source,
    'release': pkg.release,
    'published': pkg.published?.toIso8601String() ?? '',
  };

  /// [path] if it is inside `plugins/` (and, with [stagingOnly], is a staging
  /// directory); null otherwise. Everything that takes a path from the browser
  /// goes through this.
  String? _insidePlugins(String path, {bool stagingOnly = false}) {
    if (path.trim().isEmpty) return null;
    final root = p.normalize(p.absolute(config.pluginDir));
    final target = p.normalize(p.absolute(path));
    if (!p.isWithin(root, target)) return null;
    if (stagingOnly && !p.basename(target).startsWith('.staging-')) return null;
    try {
      final realRoot = Directory(root).resolveSymbolicLinksSync();
      final realTarget = Directory(target).resolveSymbolicLinksSync();
      if (!p.isWithin(realRoot, realTarget)) return null;
      return realTarget;
    } on FileSystemException {
      return null;
    }
  }

  static String _iconType(String path) =>
      switch (p.extension(path).toLowerCase()) {
        '.png' => 'image/png',
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.webp' => 'image/webp',
        '.gif' => 'image/gif',
        '.svg' => 'image/svg+xml',
        _ => 'application/octet-stream',
      };
}
