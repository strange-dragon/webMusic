// Settings → Storage, against the caches the server actually keeps on disk.
//
// The desktop build showed three numbers (API, audio, images) that described
// caches living next to the app. On a server those caches are either gone (the
// browser owns the page cache) or moved to the data directory, so the panel now
// reports the bytes this process writes: proxied cover images and the album art
// the scanner extracts from tags.
//
// The panel's headline number is the volume the data directory sits on, not a
// cache limit: on a NAS that's the space the share was actually given, and the
// caches above are only a slice of it.

import 'dart:io';

import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'config.dart';
import 'disk.dart';

class CacheRoutes {
  CacheRoutes({required this.config, this.libraryStats});

  final ServerConfig config;

  /// Tracks and bytes of the music library, summed from the in-memory index.
  /// Supplied by [LibraryRoutes]; null before the library is wired.
  final Map<String, int> Function()? libraryStats;

  void install(Router router, ApiRouter api) {
    router.get(
      '/api/cache/stats',
      api.authed((req, user) async => json(await _stats())),
    );

    router.post(
      '/api/cache/clear',
      api.authed((req, user) async {
        final body = await readJson(req);
        final which = '${body['which'] ?? 'all'}';
        final targets = switch (which) {
          'image' => [config.imageCacheDir],
          'cover' => [config.coverCacheDir],
          'audio' => [config.audioCacheDir],
          'all' => [
            config.imageCacheDir,
            config.coverCacheDir,
            config.audioCacheDir,
          ],
          _ => const <String>[],
        };
        if (targets.isEmpty) return jsonError(400, '未知的缓存类型：$which');
        for (final dir in targets) {
          await _empty(dir);
        }
        forgetDiskSpace();
        return json(await _stats());
      }),
    );
  }

  Future<Map<String, Object?>> _stats() async {
    final image = await _size(config.imageCacheDir);
    final cover = await _size(config.coverCacheDir);
    final audio = await _size(config.audioCacheDir);
    final disk = await diskSpace(config.dataDir);
    final library = libraryStats?.call() ?? const {'tracks': 0, 'bytes': 0};
    return {
      'audio': audio,
      'image': image,
      'cover': cover,
      // Null when the OS can't report free space; the panel then shows the
      // cache numbers alone rather than a made-up capacity.
      'disk': disk == null
          ? null
          : {
              'path': config.dataDir,
              'total': disk.total,
              'free': disk.free,
              'used': disk.total - disk.free,
            },
      'library': library,
      // Kept for the server-side trimmer; the panel no longer presents it as a
      // capacity.
      'limit': config.cacheMaxBytes,
    };
  }

  /// Bytes used by everything under [dir]; a missing directory is empty.
  static Future<int> _size(String dir) async {
    var total = 0;
    try {
      await for (final e in Directory(dir).list(
        recursive: true,
        followLinks: false,
      )) {
        if (e is File) {
          try {
            total += await e.length();
          } on FileSystemException {
            // Deleted while we walked it.
          }
        }
      }
    } on FileSystemException {
      return 0;
    }
    return total;
  }

  /// Removes the contents of [dir] but keeps the directory itself, so the next
  /// write doesn't have to recreate it.
  static Future<void> _empty(String dir) async {
    final d = Directory(dir);
    if (!await d.exists()) return;
    await for (final e in d.list(followLinks: false)) {
      try {
        await e.delete(recursive: true);
      } on FileSystemException {
        // Already gone, or held open by a stream that's still running.
      }
    }
  }
}
