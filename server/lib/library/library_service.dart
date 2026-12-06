// Domain service for the NAS music library.
//
// This class owns library rules and persistence. It has no Shelf Request,
// Response, Router or Flutter dependencies, so another transport (including a
// native-client API) can call the same operations without reimplementing them.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:ypm_core/ypm_core.dart';

import '../library/local_index.dart';
import '../library/local_source.dart';
import '../services/cover_art_service.dart';
import '../services/musicbrainz_service.dart';
import '../src/config.dart';
import '../src/db.dart';

class LibraryServiceException implements Exception {
  const LibraryServiceException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}

class LibraryService {
  LibraryService({
    required this.config,
    required this.source,
    required this.db,
  }) {
    // Folders added through the API take precedence over container defaults.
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

  static const _foldersKey = 'musicFolders';
  static const _scanRequestCooldown = Duration(seconds: 30);

  int get trackCount => source.trackCount;
  bool get scanning => _scanning;

  List<String>? _readStoredFolders() {
    try {
      final raw = db.readMeta(_foldersKey);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return [
        for (final item in decoded)
          if (item is String && item.trim().isNotEmpty) p.normalize(item),
      ];
    } catch (_) {
      return null;
    }
  }

  void _saveFolders() =>
      db.writeMeta(_foldersKey, jsonEncode(config.musicDirs));

  /// Restores the persisted index without touching the music folders.
  int hydrate() {
    final cached = loadLocalIndex(config.indexPath);
    if (cached.isEmpty) return 0;
    source.hydrate(cached);
    try {
      _scannedAt = File(config.indexPath).lastModifiedSync();
    } catch (_) {}
    return source.trackCount;
  }

  Map<String, Object?> libraryPayload() => {
    'tracks': [for (final entry in source.entries) entry.toJson()],
    'folders': source.folders,
    'count': source.trackCount,
    'parsed': _parsed,
    'unreadable': _unreadable,
    'scannedAt': _scannedAt?.toIso8601String() ?? '',
    'scanning': _scanning,
  };

  Map<String, Object?> scanStatus() => {
    'scanning': _scanning,
    'parsed': _parsed,
    'tracks': source.trackCount,
    'unreadable': _unreadable,
    'scannedAt': _scannedAt?.toIso8601String() ?? '',
  };

  /// Applies the API's opportunistic scan cooldown policy.
  ///
  /// Automatic scans inside the cooldown return the current index. An explicit
  /// full scan remains rate-limited and is reported to the transport adapter.
  Future<Map<String, Object?>> requestScan({bool full = false}) async {
    if (_scanning) {
      return libraryPayload()..['skipped'] = 'scan_in_progress';
    }
    final now = DateTime.now();
    final last = _lastScanRequestAt;
    if (last != null && now.difference(last) < _scanRequestCooldown) {
      if (!full) return libraryPayload()..['skipped'] = 'cooldown';
      throw const LibraryServiceException(429, '扫描请求过于频繁，请稍后再试');
    }
    _lastScanRequestAt = now;
    try {
      return await scan(full: full);
    } on ScanCancelled {
      return libraryPayload()..['cancelled'] = true;
    }
  }

  /// Scans and persists the index. [full] forces every tag to be re-read.
  Future<Map<String, Object?>> scan({bool full = false}) async {
    if (_scanning) {
      return libraryPayload()..['skipped'] = 'scan_in_progress';
    }
    _scanning = true;
    _parsed = 0;
    try {
      await source.scan(
        cached: loadLocalIndex(config.indexPath),
        forceFull: full,
        onProgress: (count) => _parsed = count,
      );
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {
        // A read-only data dir keeps the in-memory scan usable until restart.
      }
      _unreadable = source.unreadable;
      _scannedAt = DateTime.now();
      return libraryPayload();
    } finally {
      _scanning = false;
    }
  }

  Map<String, Object?> cancelScan() {
    if (_scanning) source.cancelScan();
    return {'ok': true, 'scanning': _scanning};
  }

  /// Adds or removes a server-side music folder and performs a full rescan.
  Future<Map<String, Object?>> updateFolder(
    String rawPath, {
    required bool remove,
  }) async {
    if (rawPath.trim().isEmpty) {
      throw const LibraryServiceException(400, '请填写服务端目录');
    }
    final path = p.normalize(p.absolute(rawPath.trim()));
    if (remove) {
      config.musicDirs = [
        for (final folder in config.musicDirs)
          if (folder != path) folder,
      ];
    } else {
      if (!Directory(path).existsSync()) {
        throw LibraryServiceException(400, '服务端没有这个目录：$path');
      }
      if (!config.musicDirs.contains(path)) {
        // A new parent folder replaces any existing folders nested inside it.
        config.musicDirs = [
          for (final folder in config.musicDirs)
            if (!p.isWithin(path, folder)) folder,
          path,
        ];
      }
    }
    source.folders = config.musicDirs;
    _saveFolders();
    try {
      return await scan(full: true);
    } on ScanCancelled {
      return libraryPayload()..['cancelled'] = true;
    }
  }

  /// Resolves a requested cover only when it belongs to a configured music root.
  Future<(File, String)> cover(String path) async {
    if (path.isEmpty) {
      throw const LibraryServiceException(400, '缺少封面路径');
    }
    if (!await config.allowsPath(path)) {
      throw const LibraryServiceException(403, '路径不在音乐目录内');
    }
    final file = File(path);
    if (!await file.exists()) {
      throw const LibraryServiceException(404, '封面不存在');
    }
    final type = _imageType(file.path);
    if (type == null) {
      throw const LibraryServiceException(415, '不是图片文件');
    }
    return (file, type);
  }

  /// Manually triggers online cover lookup for a specific album.
  /// [albumId] is the internal album ID (e.g., 'al:artist\x01album').
  /// Returns the local cover file path if found and cached, null otherwise.
  Future<String?> fetchAlbumCover(String albumId) async {
    return await source.fetchCoverForAlbum(albumId);
  }

  /// Manually sets a cover for an album from a local file path.
  /// [albumId] is the internal album ID. [coverPath] must be within allowed music roots.
  /// Returns true on success. Caller should persist the index if needed.
  Future<bool> setAlbumCover(String albumId, String coverPath) async {
    if (!await config.allowsPath(coverPath)) {
      throw const LibraryServiceException(403, '封面路径不在音乐目录内');
    }
    final ok = await source.setCoverForAlbum(albumId, coverPath);
    if (ok) {
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {
        // Index save failed but in-memory update succeeded
      }
    }
    return ok;
  }

  /// Searches MusicBrainz for tracks matching the given artist and title.
  Future<List<ScrapedTrack>> searchMusicBrainzTrack(String artist, String title) async {
    final service = MusicBrainzService();
    try {
      return await service.searchRecordings(artist, title);
    } finally {
      service.dispose();
    }
  }

  /// Searches MusicBrainz for release groups matching the given artist and album.
  Future<List<ScrapedAlbum>> searchMusicBrainzAlbum(String artist, String album) async {
    final service = MusicBrainzService();
    try {
      return await service.searchReleaseGroups(artist, album);
    } finally {
      service.dispose();
    }
  }

  /// Applies scraped track metadata to a local file.
  /// Updates the LocalEntry and persists the index.
  Future<bool> applyScrapedTrack(String filePath, ScrapedTrack metadata) async {
    if (!await config.allowsPath(filePath)) {
      throw const LibraryServiceException(403, '文件路径不在音乐目录内');
    }
    final entry = source.entries.where((e) => e.path == filePath).firstOrNull;
    if (entry == null) {
      throw const LibraryServiceException(404, '找不到对应的本地曲目');
    }
    // Download cover if available
    String? coverPath = entry.cover;
    final trackCoverUrl = metadata.coverUrl;
    if (trackCoverUrl != null && trackCoverUrl.isNotEmpty) {
      final coverService = CoverArtService(cacheDirectory: config.coverCacheDir);
      try {
        // Download the cover of the result the user picked, not a fresh search.
        coverPath = await coverService.fetchAndCacheFromUrl(trackCoverUrl);
        if (coverPath == null && (metadata.album ?? '').isNotEmpty) {
          coverPath = await coverService.fetchAndCacheCover(
            metadata.artist,
            metadata.album!,
          );
        }
      } finally {
        coverService.dispose();
      }
    }
    // Update entry with scraped metadata
    final updatedEntry = LocalEntry(
      path: entry.path,
      title: metadata.title,
      artists: metadata.artist.isNotEmpty ? [metadata.artist] : entry.artists,
      album: metadata.album ?? entry.album,
      // Keep the album artist so the album id (artist + album) stays stable
      // unless the scraped artist differs from the track artist.
      albumArtist: entry.albumArtist.isNotEmpty
          ? entry.albumArtist
          : (metadata.artist.isNotEmpty ? metadata.artist : entry.albumArtist),
      tagAlbumArtist: entry.tagAlbumArtist,
      year: metadata.year ?? entry.year,
      disc: metadata.discNumber ?? entry.disc,
      number: metadata.trackNumber ?? entry.number,
      durationMs: entry.durationMs,
      cover: coverPath ?? entry.cover,
      modified: entry.modified,
      size: entry.size,
    );
    final idx = source.entries.indexWhere((e) => e.path == filePath);
    if (idx >= 0) {
      source.entries[idx] = updatedEntry;
      source.rebuildIndexes();
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {}
      return true;
    }
    return false;
  }

  /// Applies scraped album metadata to all tracks in the album.
  Future<int> applyScrapedAlbum(String albumId, ScrapedAlbum metadata) async {
    final albumEntries = source.byAlbum[albumId];
    if (albumEntries == null || albumEntries.isEmpty) {
      throw const LibraryServiceException(404, '找不到对应的专辑');
    }
    // Download cover if available
    String? coverPath;
    final albumCoverUrl = metadata.coverUrl;
    if (albumCoverUrl != null && albumCoverUrl.isNotEmpty) {
      final coverService = CoverArtService(cacheDirectory: config.coverCacheDir);
      try {
        coverPath = await coverService.fetchAndCacheFromUrl(albumCoverUrl);
        coverPath ??= await coverService.fetchAndCacheCover(
          metadata.artist,
          metadata.title,
        );
      } finally {
        coverService.dispose();
      }
    }
    int updated = 0;
    for (final entry in albumEntries) {
      final updatedEntry = LocalEntry(
        path: entry.path,
        title: entry.title, // Keep original track title
        artists: entry.artists,
        album: metadata.title,
        albumArtist: metadata.artist,
        tagAlbumArtist: metadata.artist,
        year: metadata.year ?? entry.year,
        disc: entry.disc,
        number: entry.number,
        durationMs: entry.durationMs,
        cover: coverPath ?? entry.cover,
        modified: entry.modified,
        size: entry.size,
      );
      final idx = source.entries.indexWhere((e) => e.path == entry.path);
      if (idx >= 0) {
        source.entries[idx] = updatedEntry;
        updated++;
      }
    }
    if (updated > 0) {
      source.rebuildIndexes();
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {}
    }
    return updated;
  }

  /// Searches the server-side index and returns a transport-neutral JSON shape.
  Future<Map<String, Object?>> search(
    String query,
    SearchKind kind, {
    int offset = 0,
  }) async {
    final result = await source.search(query, kind, offset: offset);
    return {
      'tracks': [for (final track in result.tracks) track.toJson()],
      'albums': [for (final album in result.albums) album.toJson()],
      'artists': [for (final artist in result.artists) artist.toJson()],
      'more': result.more,
      'total': result.total,
    };
  }

  /// Loads sidecar or embedded lyrics after checking the server path boundary.
  Future<Map<String, Object?>> lyrics(String path) async {
    if (path.isEmpty) {
      throw const LibraryServiceException(400, '缺少曲目路径');
    }
    if (!await config.allowsPath(path)) {
      throw const LibraryServiceException(403, '路径不在音乐目录内');
    }
    return _lyricsJson(await source.lyrics(path));
  }

  /// Resolves a local track to a file. Media transport is responsible for
  /// converting this file into a Range-capable HTTP response.
  Future<File?> resolveFile(String sourceName, String id) async {
    if (sourceName != 'local' || !await config.allowsPath(id)) return null;
    final file = File(id);
    if (!await file.exists()) return null;
    return file;
  }

  /// Tracks and total bytes, calculated from the in-memory index.
  Map<String, int> stats() {
    var bytes = 0;
    for (final entry in source.entries) {
      bytes += entry.size;
    }
    return {'tracks': source.trackCount, 'bytes': bytes};
  }

  static String? _imageType(String path) =>
      switch (p.extension(path).toLowerCase()) {
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.png' => 'image/png',
        '.webp' => 'image/webp',
        '.gif' => 'image/gif',
        '.bmp' => 'image/bmp',
        _ => null,
      };

  static Map<String, Object?> _lyricsJson(Lyrics lyrics) => {
    'lrc': lyrics.lrc,
    'translation': lyrics.translation,
    'lines': [
      for (final line in lyrics.lines)
        {
          'start': line.start,
          'end': line.end,
          'text': line.text,
          'translation': line.translation,
          'words': [
            for (final word in line.words)
              {'start': word.start, 'end': word.end, 'text': word.text},
          ],
        },
    ],
  };
}
