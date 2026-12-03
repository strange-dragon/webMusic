/// Cache invalidation contract shared by the desktop, web client and NAS server.
class PluginCachePathException implements Exception {
  const PluginCachePathException(this.message);
  final String message;
  @override
  String toString() => message;
}

const pluginCacheRoots = {
  'home', 'browse', 'profile', 'hotSearches', 'library', 'album',
  'artist', 'playlist', 'lyrics', 'similar', 'stream',
};

String? pluginCacheLogicalPath(String key) {
  final first = key.indexOf('/');
  if (first < 0 || first == key.length - 1) return null;
  final rest = key.substring(first + 1);
  if (rest.startsWith('library/')) return rest;
  final second = rest.indexOf('/');
  if (second < 0 || second == rest.length - 1) return null;
  return rest.substring(second + 1);
}

bool pluginCacheApiMatches(String source, String? path, String key) {
  if (!key.startsWith('$source@')) return false;
  if (path == null) return true;
  if (path == 'stream' || path.startsWith('stream/')) return false;
  final logical = pluginCacheLogicalPath(key);
  return logical == path || (logical != null && logical.startsWith('$path/'));
}

bool pluginCacheAudioMatches(String source, String? path, String key) {
  if (!key.startsWith('$source@')) return false;
  if (path == null || path == 'stream') return true;
  if (!path.startsWith('stream/')) return false;
  final first = key.indexOf('/');
  if (first < 0) return false;
  return key.substring(first + 1) == path.substring('stream/'.length);
}

String _validatePluginCachePath(String path) {
  if (path.isEmpty || path.length > 512 || path.startsWith('/') ||
      path.endsWith('/') || path.contains('//') || path.contains('\\') ||
      path.split('/').any((s) => s == '.' || s == '..')) {
    throw PluginCachePathException('cache.invalidate: invalid cache path "$path"');
  }
  final root = path.split('/').first;
  if (!pluginCacheRoots.contains(root)) {
    throw PluginCachePathException('cache.invalidate: unsupported cache root "$root"');
  }
  final tail = path.substring(root.length);
  if (const {'home', 'profile', 'hotSearches'}.contains(root) && tail.isNotEmpty) {
    throw PluginCachePathException('cache.invalidate: "$root" does not have subpaths');
  }
  if (root == 'library' && tail.isNotEmpty &&
      !const {'/tracks', '/albums', '/artists', '/playlists'}.contains(tail)) {
    throw PluginCachePathException('cache.invalidate: unsupported library cache path "$path"');
  }
  return path;
}

List<String>? normalizePluginCachePaths(Object? raw) {
  if (raw == null) return null;
  if (raw is! List) {
    throw const PluginCachePathException('cache.invalidate: expected no argument, a string, or an array of strings');
  }
  if (raw.length > 32) {
    throw const PluginCachePathException('cache.invalidate: at most 32 paths per call');
  }
  return [
    for (final x in raw)
      if (x is String) _validatePluginCachePath(x)
      else throw const PluginCachePathException('cache.invalidate: paths must be strings'),
  ];
}
