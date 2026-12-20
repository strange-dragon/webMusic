// Plugin-backed media resolution and short-lived stream URL caching.
//
// This service owns the plugin-to-media boundary. It does not know about
// Shelf requests or responses; HTTP routes only adapt the returned Origin.

import 'dart:convert';

import 'package:ypm_core/ypm_core.dart' show AudioStream, Op;

import '../plugin/plugin_source.dart';
import 'media_service.dart';
import 'plugin_runtime_registry.dart';
import 'plugin_local_library.dart';

class PreparedPluginStream {
  const PreparedPluginStream(this.stream, this.origin, this.expiresAt);

  final AudioStream stream;
  final Origin origin;
  final DateTime expiresAt;
}

typedef PluginLookup = PluginSource? Function(String id, int userId);

class PluginStreamService {
  PluginStreamService({
    required this.runtimes,
    required this.findPlugin,
    this.resolveLocal,
    this.resolveFile,
    this.cacheTtl = const Duration(minutes: 1),
    this.maxCachedStreams = 512,
  });

  final PluginRuntimeRegistry runtimes;
  final PluginLookup findPlugin;
  final Future<FileOrigin?> Function(PluginSource, String)? resolveLocal;
  /// Resolves a plugin-provided file URL under the caller's granted roots.
  final Future<FileOrigin?> Function(PluginSource, String)? resolveFile;
  final Duration cacheTtl;
  final int maxCachedStreams;

  final _cache = <String, PreparedPluginStream>{};
  final _pending = <String, Future<PreparedPluginStream>>{};
  int _generation = 0;

  void invalidate() {
    _generation++;
    _cache.clear();
    _pending.clear();
  }

  Future<Origin?> resolve(
    int userId,
    String source,
    String id,
    String quality,
  ) async {
    final plugin = findPlugin(source, userId);
    if (plugin == null || plugin.stopped != null || !plugin.can(Op.stream)) {
      return null;
    }
    return (await prepare(plugin, id, quality)).origin;
  }

  Future<PreparedPluginStream> prepare(
    PluginSource plugin,
    String id,
    String quality,
  ) async {
    final key = jsonEncode([plugin.manifest.id, plugin.userId, id, quality]);
    final now = DateTime.now();
    final cached = _cache[key];
    if (cached != null && cached.expiresAt.isAfter(now)) return cached;
    if (cached != null) _cache.remove(key);

    final generation = _generation;
    final pending = _pending.putIfAbsent(
      key,
      () => _create(plugin, id, quality, generation),
    );
    try {
      final result = await pending;
      if (generation != _generation ||
          !runtimes.isCurrent(plugin) ||
          plugin.stopped != null) {
        _cache.remove(key);
        throw StateError('插件已重启，请重新获取音源');
      }
      return result;
    } finally {
      if (identical(_pending[key], pending)) _pending.remove(key);
    }
  }

  Future<PreparedPluginStream> _create(
    PluginSource plugin,
    String id,
    String quality,
    int generation,
  ) async {
    final stream = await plugin.stream(id, quality: quality);
    final uri = Uri.tryParse(stream.url);
    if (uri == null) throw StateError('插件返回了无效音源地址');

    final Origin origin;
    if (uri.scheme == PluginLocalLibrary.streamScheme) {
      // An internal reference is not a URL to fetch. Resolve it against the
      // index under the current runtime's grant, never against an arbitrary path.
      final file = await resolveLocal?.call(plugin, uri.path);
      if (file == null) throw StateError('本地曲目不可用或插件没有曲库权限');
      origin = file;
    } else if (uri.scheme == 'file') {
      // Never trust a file URL from a plugin. The resolver re-checks the
      // symbolic-link target against configured music roots and the plugin's
      // NAS-library grant before returning a FileOrigin.
      final file = await resolveFile?.call(plugin, uri.toFilePath());
      if (file == null) {
        throw StateError('插件音源文件不存在或没有曲库权限');
      }
      origin = file;
    } else {
      if (!plugin.allowsStreamTarget(uri)) {
        throw StateError('插件音源地址不在声明的网络权限内');
      }
      origin = UrlOrigin(
        uri,
        stream.type,
        headers: stream.headers,
        allowRedirect: plugin.allowsStreamTarget,
      );
    }

    if (generation != _generation ||
        !runtimes.isCurrent(plugin) ||
        plugin.stopped != null) {
      throw StateError('插件已重启，请重新获取音源');
    }

    final prepared = PreparedPluginStream(
      stream,
      origin,
      DateTime.now().add(cacheTtl),
    );
    // Check current grants, configured roots and file existence on every local
    // media request; only upstream URLs are allowed to reuse cached origins.
    // Both local schemes must re-check the current grant/root and file
    // existence on every request. Cache only remote signed URLs.
    if (uri.scheme == PluginLocalLibrary.streamScheme || uri.scheme == 'file') {
      return prepared;
    }
    _cache.removeWhere((_, item) => !item.expiresAt.isAfter(DateTime.now()));
    if (_cache.length >= maxCachedStreams) {
      _cache.remove(_cache.keys.first);
    }
    _cache[jsonEncode([plugin.manifest.id, plugin.userId, id, quality])] =
        prepared;
    return prepared;
  }

  /// Never exposes the upstream signed URL or its authorization headers.
  Map<String, Object?> toJson(
    String source,
    String id,
    String quality,
    AudioStream stream,
  ) => {
    'url':
        '/api/stream/${Uri.encodeComponent(source)}/'
        '${Uri.encodeComponent(id)}?'
        '${Uri(queryParameters: {'q': quality}).query}',
    'type': stream.type,
    'quality': stream.quality,
    'bitRate': stream.bitRate,
    'size': stream.size,
    'peak': stream.peak,
    'gain': stream.gain,
    'albumPeak': stream.albumPeak,
    'albumGain': stream.albumGain,
  };
}
