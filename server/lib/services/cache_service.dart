// Cache and storage domain operations for the NAS server.
//
// Filesystem traversal and cache invalidation are kept out of Shelf handlers so
// another transport can reuse the same operations.

import 'dart:io';

import '../src/config.dart';
import '../src/disk.dart';

class CacheServiceException implements Exception {
  const CacheServiceException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}

class CacheService {
  CacheService({required this.config, this.libraryStats});

  final ServerConfig config;
  final Map<String, int> Function()? libraryStats;

  Future<Map<String, Object?>> stats() async {
    final image = await _size(config.imageCacheDir);
    final cover = await _size(config.coverCacheDir);
    // Keep visibility and clearing for audio cache files left by older builds.
    final audio = await _size(config.audioCacheDir);
    final disk = await diskSpace(config.dataDir);
    final library = libraryStats?.call() ?? const {'tracks': 0, 'bytes': 0};
    return {
      'audio': audio,
      'image': image,
      'cover': cover,
      'disk': disk == null
          ? null
          : {
              'path': config.dataDir,
              'total': disk.total,
              'free': disk.free,
              'used': disk.total - disk.free,
            },
      'library': library,
    };
  }

  Future<Map<String, Object?>> clear(String which) async {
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
    if (targets.isEmpty) {
      throw CacheServiceException(400, '未知的缓存类型：$which');
    }
    for (final directory in targets) {
      await _empty(directory);
    }
    forgetDiskSpace();
    return stats();
  }

  /// Bytes used by everything under [directory]; a missing directory is empty.
  static Future<int> _size(String directory) async {
    var total = 0;
    try {
      await for (final entity in Directory(directory).list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          try {
            total += await entity.length();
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

  /// Removes directory contents but retains the directory itself.
  static Future<void> _empty(String directory) async {
    final dir = Directory(directory);
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      try {
        await entity.delete(recursive: true);
      } on FileSystemException {
        // Already gone, or held open by a stream that's still running.
      }
    }
  }
}
