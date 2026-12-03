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

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../plugin/installer.dart';
import '../plugin/locale.dart';
import '../plugin/manifest.dart';
import '../plugin/plugin_source.dart';
import 'package:ypm_core/ypm_core.dart' show AudioStream, Op, SourceError;
import 'api.dart';
import 'config.dart';
import 'db.dart';
import 'media.dart';
import '../util/keyed_mutex.dart';

class _PreparedPluginStream {
  const _PreparedPluginStream(this.stream, this.origin, this.expiresAt);
  final AudioStream stream;
  final Origin origin;
  final DateTime expiresAt;
}

class _PluginSignInSession {
  _PluginSignInSession(this.userId);

  final int userId;
  int revision = 0;
  Map<String, Object?>? prompt;
}

class PluginRoutes {
  PluginRoutes({required this.config, required this.db}) {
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
  static const _streamCacheTtl = Duration(minutes: 1);
  static const _maxCachedStreams = 512;
  final _streamCache = <String, _PreparedPluginStream>{};
  final _streamPending = <String, Future<_PreparedPluginStream>>{};
  final _signInSessions = <String, _PluginSignInSession>{};
  // Runtime state is keyed by plugin ID + account ID. Installation and
  // permission changes still coordinate all instances of a plugin.
  final _pluginLocks = KeyedMutex();
  int _streamGeneration = 0;

  Future<T> _withPluginLock<T>(String id, Future<T> Function() action) =>
      _pluginLocks.protect(id, action);

  Future<Object?> _onPluginAsk(
    PluginSource plugin,
    String op,
    Map<String, Object?> args,
  ) async {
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
        if (paths.any((path) => path == 'stream' || path.startsWith('stream/'))) {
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
    final session = _signInSessions[_instanceKey(plugin.manifest.id, plugin.userId)];
    if (session == null) return null;
    session.prompt = {
      'qr': args['qr']?.toString() ?? '',
      'text': args['text']?.toString() ?? '',
    };
    session.revision++;
    return null;
  }

  void _invalidateStreamCache() {
    _streamGeneration++;
    _streamCache.clear();
    _streamPending.clear();
  }

  Set<String> _programPermissions() {
    try {
      final raw = db.readMeta(_processPermissionKey);
      final value = raw == null ? null : jsonDecode(raw);
      return {
        for (final id in (value is List ? value : const []))
          if (id is String && id.isNotEmpty) id,
      };
    } catch (_) {
      return {};
    }
  }


  /// Running plugin instances, keyed by plugin ID and authenticated user ID.
  final _running = <String, PluginSource>{};

  /// Requested process grant for each user-scoped runtime instance. A global
  /// grant change closes all instances; each user's next list request restarts it.
  final _allowRequested = <String, bool>{};

  /// Fetched but not installed packages by staging directory.
  final _staged = <String, PluginPackage>{};

  void install(Router router, ApiRouter api) {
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
            return json({'error': e.reason}, status: 500);
          } catch (e) {
            return json({'error': '$e'}, status: 500);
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
        final uiSession = rawUiSession is String &&
                rawUiSession.length >= 16 &&
                rawUiSession.length <= 128
            ? rawUiSession
            : '';
        _PluginSignInSession? signInSession;
        final signInKey = _instanceKey(s.manifest.id, user.id);
        Map<String, Object?>? cacheInvalidations;
        List<String> uiToasts = const [];
        if (op == Op.signIn) {
          if (_signInSessions.containsKey(signInKey)) {
            return jsonError(409, '这个音乐源正在另一个登录流程中');
          }
          signInSession = _PluginSignInSession(user.id);
          _signInSessions[signInKey] = signInSession;
        }
        if (op == Op.stream && '${typedParams?['id'] ?? ''}'.isEmpty) {
          return jsonError(400, '缺少歌曲 ID');
        }
        try {
          final Object? data;
          data = await _withPluginLock(s.manifest.id, () async {
            s
              ..invokingUserId = user.id.toString()
              ..invokingUiSession = uiSession;
            try {
              if (op == Op.stream) {
                final trackId = '${typedParams?['id'] ?? ''}';
                final quality = '${typedParams?['quality'] ?? 'high'}';
                final prepared = await _preparedStream(s, trackId, quality);
                return _streamJson(s.manifest.id, trackId, quality, prepared.stream);
              }
              return await s.invoke(op, typedParams);
            } finally {
              await s.waitForUiRequests(user.id.toString(), uiSession);
              cacheInvalidations = s.takeCacheInvalidations();
              uiToasts = s.takeUiToasts();
              s
                ..invokingUserId = null
                ..invokingUiSession = null;
            }
          });
          return json({
            'data': data,
            if (cacheInvalidations != null) 'cacheInvalidations': cacheInvalidations,
            if (uiToasts.isNotEmpty) 'uiToasts': uiToasts,
            if (s.stopped != null) 'stopped': s.stopped,
          });
        } on SourceError catch (e) {
          return json({
            'error': e.reason,
            if (cacheInvalidations != null) 'cacheInvalidations': cacheInvalidations,
            if (uiToasts.isNotEmpty) 'uiToasts': uiToasts,
            if (s.stopped != null) 'stopped': s.stopped,
          });
        } catch (e) {
          return json({
            'error': '$e',
            if (cacheInvalidations != null) 'cacheInvalidations': cacheInvalidations,
            if (uiToasts.isNotEmpty) 'uiToasts': uiToasts,
            if (s.stopped != null) 'stopped': s.stopped,
          });
        } finally {
          if (signInSession != null &&
              identical(_signInSessions[signInKey], signInSession)) {
            _signInSessions.remove(signInKey);
          }
        }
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
        return json({
          'dialog': source.pollUiDialog(user.id.toString(), session),
          'playerRequest': source.pollPlayerRequest(user.id.toString(), session),
        });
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
        if (session is! String || session.length < 16 || session.length > 128 ||
            id is! String || id.isEmpty || id.length > 32) {
          return jsonError(400, '无效的 UI 对话请求');
        }
        final kind = body['kind'] ?? 'dialog';
        if (kind != 'dialog' && kind != 'player') {
          return jsonError(400, '未知的插件 UI 请求类型');
        }
        final accepted = kind == 'player'
            ? source.completePlayerRequest(user.id.toString(), session, id, body['snapshot'])
            : source.completeUiDialog(
                user.id.toString(), session, id, body['confirmed'] == true,
              );
        return json({'ok': accepted});
      }),
    );

    router.get(
      '/api/plugins/<id>/sign-in-prompt',
      api.authed((req, user) async {
        final session = _signInSessions[_instanceKey(req.params['id']!, user.id)];
        if (session == null || session.userId != user.id) {
          return json({'revision': 0, 'prompt': null});
        }
        return json({
          'revision': session.revision,
          'prompt': session.prompt,
        });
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
          db.writeMeta(_processPermissionKey, jsonEncode(grants.toList()..sort()));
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
      api.admin((req, user) =>
          _setRuntimeLanguage(req, pluginId: req.params['id'], userId: user.id)),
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
          )) return jsonError(404, '图标文件不存在');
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
          await _closePluginInstances(pkg.manifest.id);
          try {
            final dir = await installPlugin(
              pkg,
              pluginsRoot: config.pluginDir,
              replace: replace.isEmpty ? null : replace,
            );
            final grants = _programPermissions()..remove(pkg.manifest.id);
            db.writeMeta(_processPermissionKey, jsonEncode(grants.toList()..sort()));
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
          db.writeMeta(_processPermissionKey, jsonEncode(grants.toList()..sort()));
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
                if (entry is! Directory || FileSystemEntity.isLinkSync(entry.path)) {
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
    await _pluginLocks.waitForIdle();
    for (final s in _running.values) {
      await s.close();
    }
    _running.clear();
    _allowRequested.clear();
    _invalidateStreamCache();
  }

  /// Resolves an online track through the server-side plugin host.
  Future<Origin?> resolve(int userId, String source, String id, String quality) async {
    final plugin = _find(source, userId);
    if (plugin == null || plugin.stopped != null || !plugin.can(Op.stream)) {
      return null;
    }
    return (await _preparedStream(plugin, id, quality)).origin;
  }

  Future<_PreparedPluginStream> _preparedStream(
    PluginSource plugin, String id, String quality,
  ) async {
    final key = jsonEncode([plugin.manifest.id, plugin.userId, id, quality]);
    final now = DateTime.now();
    final cached = _streamCache[key];
    if (cached != null && cached.expiresAt.isAfter(now)) return cached;
    if (cached != null) _streamCache.remove(key);
    final generation = _streamGeneration;
    final pending = _streamPending.putIfAbsent(
      key, () => _createPreparedStream(plugin, id, quality, generation),
    );
    try {
      final result = await pending;
      if (generation != _streamGeneration ||
          !identical(_running[_instanceKey(plugin.manifest.id, plugin.userId)], plugin) ||
          plugin.stopped != null) {
        _streamCache.remove(key);
        throw StateError('插件已重启，请重新获取音源');
      }
      return result;
    } finally {
      if (identical(_streamPending[key], pending)) _streamPending.remove(key);
    }
  }

  Future<_PreparedPluginStream> _createPreparedStream(
    PluginSource plugin, String id, String quality, int generation,
  ) async {
    final stream = await plugin.stream(id, quality: quality);
    final uri = Uri.tryParse(stream.url);
    if (uri == null) throw StateError('插件返回了无效音源地址');
    final Origin origin;
    if (uri.scheme == 'file') {
      final file = File(uri.toFilePath());
      if (!await file.exists()) throw StateError('插件音源文件不存在');
      origin = FileOrigin(file, stream.type);
    } else {
      if (!plugin.allowsStreamTarget(uri)) {
        throw StateError('插件音源地址不在声明的网络权限内');
      }
      origin = UrlOrigin(
        uri, stream.type, headers: stream.headers,
        allowRedirect: plugin.allowsStreamTarget,
      );
    }
    if (generation != _streamGeneration ||
        !identical(_running[_instanceKey(plugin.manifest.id, plugin.userId)], plugin) ||
        plugin.stopped != null) {
      throw StateError('插件已重启，请重新获取音源');
    }
    final prepared = _PreparedPluginStream(
      stream, origin, DateTime.now().add(_streamCacheTtl),
    );
    _streamCache.removeWhere((_, item) => !item.expiresAt.isAfter(DateTime.now()));
    if (_streamCache.length >= _maxCachedStreams) {
      _streamCache.remove(_streamCache.keys.first);
    }
    _streamCache[jsonEncode([plugin.manifest.id, plugin.userId, id, quality])] = prepared;
    return prepared;
  }

  Map<String, Object?> _streamJson(
    String source, String id, String quality, AudioStream stream,
  ) => {
    // Never expose the upstream signed URL or its authorization headers.
    'url': '/api/stream/${Uri.encodeComponent(source)}/${Uri.encodeComponent(id)}?${Uri(queryParameters: {'q': quality}).query}',
    'type': stream.type,
    'quality': stream.quality,
    'bitRate': stream.bitRate,
    'size': stream.size,
    'peak': stream.peak,
    'gain': stream.gain,
    'albumPeak': stream.albumPeak,
    'albumGain': stream.albumGain,
  };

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
    if (pluginId != null && (userId == null || _find(pluginId, userId) == null)) {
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
    for (final source in _running.values.toList()) {
      if (source.stopped == null) source.setLanguage(tag);
    }
  }

  String? _dirForId(String id) {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$').hasMatch(id)) return null;
    final root = Directory(config.pluginDir);
    if (!root.existsSync()) return null;
    for (final entry in root.listSync(followLinks: false)) {
      if (entry is! Directory || FileSystemEntity.isLinkSync(entry.path)) continue;
      try { if (pluginIdIn(entry.path) == id) return entry.path; } catch (_) {}
    }
    return null;
  }

  String _instanceKey(String id, int userId) => '$id::$userId';

  String _userDataRoot(int userId) => p.join(config.pluginDataDir, 'users', '$userId');

  Future<String> _prepareUserData(int userId, bool isAdmin, String pluginId) async {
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

  PluginSource? _find(String id, int userId) => _running[_instanceKey(id, userId)];

  void _putRunning(String id, int userId, PluginSource source, bool allowPrograms) {
    final key = _instanceKey(id, userId);
    _running[key] = source..onStopped = _onStopped;
    _allowRequested[key] = allowPrograms;
  }

  Future<void> _closePluginInstances(String id) async {
    final prefix = '$id::';
    final keys = _running.keys.where((key) => key.startsWith(prefix)).toList();
    for (final key in keys) {
      final source = _running.remove(key);
      _allowRequested.remove(key);
      if (source != null) await source.close();
    }
    _signInSessions.removeWhere((key, _) => key.startsWith(prefix));
    _invalidateStreamCache();
  }

  void _onStopped(PluginSource s) {
    final entry = _running.entries.where((e) => identical(e.value, s)).firstOrNull;
    if (entry == null) return;
    _invalidateStreamCache();
    _running[entry.key] = s;
  }

  void Function(String level, String message) _logger(String id) =>
      (level, message) => stdout.writeln('[plugin $id] $level: $message');

  Future<Map<String, Object?>> _list(int userId, bool isAdmin) async {
    final root = config.pluginDir;
    await Directory(root).create(recursive: true);
    final dirs = [
      for (final e in Directory(root).listSync())
        if (e is Directory && !p.basename(e.path).startsWith('.')) e.path,
    ]..sort();

    final failed = <String, String>{};
    final skipped = <String, Object?>{};
    final plugins = <Map<String, Object?>>[];
    final present = <String>{};

    for (final dir in dirs) {
      if (!File(p.join(dir, 'plugin.json')).existsSync()) continue;
      final id = pluginIdIn(dir);

      if (!present.add(id)) {
        failed[dir] = '与另一个插件的 id 重复：$id';
        continue;
      }

      final instanceKey = _instanceKey(id, userId);
      final pluginJson = await _withPluginLock(id, () async {
        if (!Directory(dir).existsSync() ||
            !File(p.join(dir, 'plugin.json')).existsSync()) {
          return null;
        }
        var source = _running[instanceKey];
        // Read the grant only after the lock: a permission update may have
        // completed while this list request waited behind it.
        final wantPrograms = _programPermissions().contains(id);
        if (source != null &&
            (source.dir != dir ||
                _allowRequested[instanceKey] != wantPrograms ||
                source.stopped != null)) {
          await source.close();
          source = null;
          _running.remove(instanceKey);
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
    for (final key in _running.keys.where((key) => key.endsWith('::$userId')).toList()) {
      final id = key.substring(0, key.lastIndexOf('::'));
      await _withPluginLock(id, () async {
        if (present.contains(id)) return;
        final source = _running.remove(key);
        _allowRequested.remove(key);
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
        if (setting.type == 'boolean')
          setting.key: s.setting(setting.key),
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

  static String _iconType(String path) => switch (p.extension(path).toLowerCase()) {
    '.png' => 'image/png',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.svg' => 'image/svg+xml',
    _ => 'application/octet-stream',
  };
}
