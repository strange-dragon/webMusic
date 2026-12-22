import 'dart:io';

import 'package:path/path.dart' as p;

/// Everything the server needs to know at boot, all from the environment so the
/// container can be configured by docker-compose without a config file.
class ServerConfig {
  ServerConfig({
    required this.host,
    required this.port,
    required this.dataDir,
    required this.musicDir,
    required this.musicDirs,
    required this.webDir,
    required this.publicUrl,
    required this.repoUrl,
    this.acoustIdKey = '',
  });

  factory ServerConfig.fromEnvironment() {
    final env = Platform.environment;
    String dir(String key, String fallback) =>
        p.normalize(p.absolute(env[key] ?? fallback));
    // One music dir is the usual case (a single bind mount); several can be
    // given at once, separated the same way PATH is.
    final musicDirs = [
      for (final part in (env['YPM_MUSIC_DIR'] ?? '/music').split(
        Platform.isWindows ? ';' : ':',
      ))
        if (part.trim().isNotEmpty) p.normalize(p.absolute(part.trim())),
    ];
    return ServerConfig(
      host: env['YPM_HOST'] ?? '0.0.0.0',
      port: int.tryParse(env['YPM_PORT'] ?? '') ?? 7654,
      dataDir: dir('YPM_DATA_DIR', 'data'),
      musicDir: musicDirs.isEmpty ? '/music' : musicDirs.first,
      musicDirs: musicDirs,
      webDir: dir('YPM_WEB_DIR', 'build/web'),
      // Used to build absolute URLs handed to plugins (host.files.url and the
      // signed media URLs), so it must match what the browser sees.
      publicUrl: (env['YPM_PUBLIC_URL'] ?? '').replaceAll(RegExp(r'/+$'), ''),
      // Where this build's source lives: the About page links here and the
      // update check finds releases under it. A fork can point it at itself
      // without rebuilding the web bundle.
      repoUrl: (env['YPM_REPO_URL'] ?? 'https://github.com/strange-dragon/webMusic')
          .replaceAll(RegExp(r'/+$'), ''),
      // Optional: an AcoustID application key (free at acoustid.org) turns on
      // identifying songs by their audio fingerprint.
      acoustIdKey: (env['YPM_ACOUSTID_KEY'] ?? '').trim(),
    );
  }

  final String host;
  final int port;
  final String dataDir;

  /// First of [musicDirs]; kept for the simple case.
  final String musicDir;

  /// Every folder the scanner walks. Mutable because the library can add or
  /// remove folders at runtime, and [allowsPath] has to agree with the scanner.
  List<String> musicDirs;
  final String webDir;
  final String publicUrl;

  /// Source repository, without a trailing slash.
  final String repoUrl;

  /// AcoustID application key; empty leaves fingerprint lookup off.
  final String acoustIdKey;

  String get dbPath => p.join(dataDir, 'app.db');
  String get indexPath => p.join(dataDir, 'local_index.json');
  String get pluginDir => p.join(dataDir, 'plugins');
  String get pluginDataDir => p.join(dataDir, 'plugin-data');
  String get cacheDir => p.join(dataDir, 'cache');
  // This reserved hidden directory contains per-account audio. Even a music
  // mount spanning the entire data directory must not expose it as a library.
  static const privatePlaybackCacheName = '.webmusic-lossless-v1';
  String get privatePlaybackCacheDir => p.join(dataDir, privatePlaybackCacheName);
  static bool isPrivatePlaybackPath(String path) =>
      p.split(p.normalize(path)).contains(privatePlaybackCacheName);
  /// Legacy folder retained so older audio-cache data can still be inspected
  /// or cleared.
  String get audioCacheDir => p.join(cacheDir, 'audio');
  String get imageCacheDir => p.join(cacheDir, 'image');
  String get coverCacheDir => p.join(cacheDir, 'cover');
  String get logDir => p.join(dataDir, 'logs');

  /// Lyrics fetched by the scrape feature. The music folders are usually
  /// mounted read-only, so they cannot be written next to the songs.
  String get lyricsDir => p.join(dataDir, 'lyrics');
  String get secretPath => p.join(dataDir, 'secret.key');

  /// True when [path] is inside one of the folders the server is allowed to
  /// read music from (or the cover cache it writes itself). Everything that
  /// takes a path from the browser goes through this.
  Future<bool> allowsPath(String path) async {
    try {
      if (await FileSystemEntity.type(path, followLinks: true) !=
          FileSystemEntityType.file) return false;
      final target = await File(path).resolveSymbolicLinks();
      if (isPrivatePlaybackPath(target)) return false;
      for (final root in [...musicDirs, coverCacheDir]) {
        if (await FileSystemEntity.type(root, followLinks: true) !=
            FileSystemEntityType.directory) continue;
        final realRoot = await Directory(root).resolveSymbolicLinks();
        if (target == realRoot || p.isWithin(realRoot, target)) return true;
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  Future<void> prepare() async {
    for (final dir in [
      dataDir,
      pluginDir,
      pluginDataDir,
      cacheDir,
      audioCacheDir,
      imageCacheDir,
      coverCacheDir,
      lyricsDir,
      logDir,
    ]) {
      await Directory(dir).create(recursive: true);
    }
  }
}
