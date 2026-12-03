// The local library, as the server sees it.
//
// Scanning, tag reading, cover extraction and .lrc lookup all happen here: the
// server has the filesystem and the metadata parser. The browser gets the
// resulting index as JSON and keeps only the querying half (albums, artists,
// search) — see lib/music/local/local_source.dart on the client.
//
// The index is a plain JSON file next to the database, written atomically, so a
// restart shows the library immediately and an incremental scan only re-reads
// files whose size or mtime changed.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shelf_router/shelf_router.dart';
import 'package:ypm_core/ypm_core.dart';

import '../library/local_index.dart';
import '../library/local_source.dart';
import 'api.dart';
import 'config.dart';
import 'db.dart';
import 'media.dart';

class LibraryRoutes {
  LibraryRoutes({required this.config, required this.source, required this.db}) {
    // Folders the user added from the UI win over the ones baked into the
    // container, so a mounted share can be added without editing compose.
    final stored = _readStoredFolders();
    final folders = stored ?? config.musicDirs;
    source.folders = folders;
    config.musicDirs = folders;
  }

  final ServerConfig config;
  final LocalSource source;
  final Db db;

  bool _scanning = false;
  int _parsed = 0;
  DateTime? _scannedAt;
  DateTime? _lastScanRequestAt;
  List<String> _unreadable = const [];
  static const _scanRequestCooldown = Duration(seconds: 30);

  static const _foldersKey = 'musicFolders';

  List<String>? _readStoredFolders() {
    try {
      final raw = db.readMeta(_foldersKey);
      if (raw == null) return null;
      final j = jsonDecode(raw);
      if (j is! List) return null;
      return [
        for (final x in j)
          if (x is String && x.trim().isNotEmpty) p.normalize(x),
      ];
    } catch (_) {
      return null;
    }
  }

  void _saveFolders() =>
      db.writeMeta(_foldersKey, jsonEncode(config.musicDirs));

  /// Loads the persisted index so a restart has the library without touching
  /// the disk. Returns the number of tracks it recovered.
  int hydrate() {
    final cached = loadLocalIndex(config.indexPath);
    if (cached.isEmpty) return 0;
    source.hydrate(cached);
    try {
      _scannedAt = File(config.indexPath).lastModifiedSync();
    } catch (_) {}
    return source.trackCount;
  }

  void install(Router router, ApiRouter api, MediaRoutes media) {
    router.get(
      '/api/library',
      api.authed((req, user) async => json(_payload())),
    );

    router.get(
      '/api/library/scan',
      api.authed(
        (req, user) async => json({
          'scanning': _scanning,
          'parsed': _parsed,
          'tracks': source.trackCount,
          'unreadable': _unreadable,
          'scannedAt': _scannedAt?.toIso8601String() ?? '',
        }),
      ),
    );

    router.post(
      '/api/library/scan',
      api.admin((req, user) async {
        final full = req.url.queryParameters['full'] == '1';
        if (_scanning) return json(_payload()..['skipped'] = 'scan_in_progress');
        final now = DateTime.now();
        final last = _lastScanRequestAt;
        if (last != null && now.difference(last) < _scanRequestCooldown) {
          // Startup scans are opportunistic. Another tab may have just scanned
          // the same empty library, so return the current index instead of
          // surfacing a rate-limit error as an uncaught browser exception.
          if (!full) return json(_payload()..['skipped'] = 'cooldown');
          return jsonError(429, '扫描请求过于频繁，请稍后再试');
        }
        _lastScanRequestAt = now;
        try {
          return json(await scan(full: full));
        } on ScanCancelled {
          return json(_payload()..['cancelled'] = true);
        }
      }),
    );

    router.post(
      '/api/library/scan/cancel',
      api.admin((req, user) async {
        if (_scanning) source.cancelScan();
        return json({'ok': true, 'scanning': _scanning});
      }),
    );

    // Adding a folder takes a path *on the server*: the browser can't browse
    // the NAS, but the admin knows what they mounted.
    router.post(
      '/api/library/folders',
      api.authed((req, user) async {
        if (!user.isAdmin) return jsonError(403, '需要管理员权限');
        final body = await readJson(req);
        final raw = '${body['path'] ?? ''}'.trim();
        if (raw.isEmpty) return jsonError(400, '请填写服务端目录');
        final path = p.normalize(p.absolute(raw));
        final remove = body['remove'] == true;
        if (remove) {
          config.musicDirs = [
            for (final f in config.musicDirs)
              if (f != path) f,
          ];
        } else {
          if (!Directory(path).existsSync()) {
            return jsonError(400, '服务端没有这个目录：$path');
          }
          if (!config.musicDirs.contains(path)) {
            // A new folder that contains an existing one replaces it.
            config.musicDirs = [
              for (final f in config.musicDirs)
                if (!p.isWithin(path, f)) f,
              path,
            ];
          }
        }
        source.folders = config.musicDirs;
        _saveFolders();
        try {
          return json(await scan(full: true));
        } on ScanCancelled {
          return json(_payload()..['cancelled'] = true);
        }
      }),
    );

    // A cover: either an image file found next to the tracks, or the one the
    // scanner extracted from the tags into the cover cache.
    router.get(
      '/api/library/cover',
      api.authed((req, user) async {
        final path = req.url.queryParameters['p'] ?? '';
        if (path.isEmpty) return jsonError(400, '缺少封面路径');
        if (!await config.allowsPath(path)) return jsonError(403, '路径不在音乐目录内');
        final file = File(path);
        if (!await file.exists()) return jsonError(404, '封面不存在');
        final type = _imageType(file.path);
        if (type == null) return jsonError(415, '不是图片文件');
        return media.serveFile(req, file, contentType: type);
      }),
    );

    // Search over the scanned index. The browser also filters its copy locally
    // (it's instant), but a big library is cheaper to search here, and other
    // clients only have this.
    router.get(
      '/api/library/search',
      api.authed((req, user) async {
        final q = req.url.queryParameters['q'] ?? '';
        final kind = SearchKind.values.firstWhere(
          (k) => k.name == (req.url.queryParameters['kind'] ?? 'tracks'),
          orElse: () => SearchKind.tracks,
        );
        final offset =
            int.tryParse(req.url.queryParameters['offset'] ?? '') ?? 0;
        final r = await source.search(q, kind, offset: offset);
        return json({
          'tracks': [for (final t in r.tracks) t.toJson()],
          'albums': [for (final a in r.albums) a.toJson()],
          'artists': [for (final a in r.artists) a.toJson()],
          'more': r.more,
          'total': r.total,
        });
      }),
    );

    router.get(
      '/api/library/lyrics',
      api.authed((req, user) async {
        final path = req.url.queryParameters['p'] ?? '';
        if (path.isEmpty) return jsonError(400, '缺少曲目路径');
        if (!await config.allowsPath(path)) return jsonError(403, '路径不在音乐目录内');
        final lyrics = await source.lyrics(path);
        return json(_lyricsJson(lyrics));
      }),
    );
  }

  /// Runs a scan and persists the index. [full] ignores the cached metadata and
  /// re-reads every tag.
  Future<Map<String, Object?>> scan({bool full = false}) async {
    if (_scanning) return _payload()..['skipped'] = 'scan_in_progress';
    _scanning = true;
    _parsed = 0;
    try {
      await source.scan(
        cached: loadLocalIndex(config.indexPath),
        forceFull: full,
        onProgress: (n) => _parsed = n,
      );
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {
        // A read-only data dir shouldn't lose the scan; the library still works
        // until the next restart, it just has to be walked again.
      }
      _unreadable = source.unreadable;
      _scannedAt = DateTime.now();
      return _payload();
    } finally {
      _scanning = false;
    }
  }

  Map<String, Object?> _payload() => {
    'tracks': [for (final e in source.entries) e.toJson()],
    'folders': source.folders,
    'count': source.trackCount,
    'parsed': _parsed,
    'unreadable': _unreadable,
    'scannedAt': _scannedAt?.toIso8601String() ?? '',
    'scanning': _scanning,
  };

  /// Tracks and total bytes of the library, for the storage panel. Summed from
  /// the in-memory index, so asking for it costs nothing on a big collection.
  Map<String, int> stats() {
    var bytes = 0;
    for (final e in source.entries) {
      bytes += e.size;
    }
    return {'tracks': source.trackCount, 'bytes': bytes};
  }

  /// Resolver for [MediaRoutes]: `local` ids are absolute paths on this box.
  Future<Origin?> resolve(String name, String id, String quality) async {
    if (name != 'local') return null;
    if (!await config.allowsPath(id)) return null;
    final file = File(id);
    if (!await file.exists()) return null;
    final ext = p.extension(id).toLowerCase();
    return FileOrigin(file, audioTypes[ext] ?? 'mp3');
  }

  static String? _imageType(String path) => switch (p.extension(path).toLowerCase()) {
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.bmp' => 'image/bmp',
    _ => null,
  };

  static Map<String, Object?> _lyricsJson(Lyrics l) => {
    'lrc': l.lrc,
    'translation': l.translation,
    'lines': [
      for (final line in l.lines)
        {
          'start': line.start,
          'end': line.end,
          'text': line.text,
          'translation': line.translation,
          'words': [
            for (final w in line.words)
              {'start': w.start, 'end': w.end, 'text': w.text},
          ],
        },
    ],
  };
}
