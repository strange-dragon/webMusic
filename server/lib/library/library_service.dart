// Domain service for the NAS music library.
//
// This class owns library rules and persistence. It has no Shelf Request,
// Response, Router or Flutter dependencies, so another transport (including a
// native-client API) can call the same operations without reimplementing them.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import 'package:path/path.dart' as p;
import 'package:ypm_core/ypm_core.dart';

import '../library/local_index.dart';
import '../library/local_source.dart';
import '../services/cover_art_service.dart';
import '../services/enrich_service.dart' show AlbumInfo;
import '../services/scrape/kuwo_provider.dart';
import '../services/scrape/kugou_provider.dart';
import '../services/musicbrainz_service.dart';
import '../services/acoustid_service.dart';
import '../services/scrape/lyrics.dart';
import '../services/scrape/scrape_hub.dart';
import '../services/scrape_meta_store.dart';
import '../src/config.dart';
import '../src/db.dart';

class LibraryServiceException implements Exception {
  const LibraryServiceException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}

class _ScanJob {
  _ScanJob(this.id);

  final int id;
  final done = Completer<void>();
  bool full = false;
  bool repeatFull = false;
  String outcome = 'running';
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

  /// Scraped extras (introductions, artist pictures, album track lists and the
  /// per-track changes a scrape made), re-applied after every scan.
  late final ScrapeMetaStore meta = ScrapeMetaStore(
    p.join(config.dataDir, 'scrape_meta.json'),
  );

  _ScanJob? _job;
  Future<int>? _coverJob;
  bool _coverJobQueued = false;
  var _folderRevision = 0;
  var _scanId = 0;
  var _stopping = false;
  int _parsed = 0;
  DateTime? _scannedAt;
  DateTime? _lastScanRequestAt;
  List<String> _unreadable = const [];

  static final _log = Logger('LibraryService');
  static const _foldersKey = 'musicFolders';
  static const _indexedFoldersKey = 'musicIndexedFolders';
  static const _scanRequestCooldown = Duration(seconds: 30);

  int get trackCount => source.trackCount;
  bool get scanning => _job?.outcome == 'running' || _coverJob != null;

  /// Resume folder changes interrupted by a restart, even with a cached index.
  bool get foldersNeedScan =>
      db.readMeta(_foldersKey) != null &&
      db.readMeta(_indexedFoldersKey) != jsonEncode(config.musicDirs);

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

  /// Restores the persisted index without touching the music folders.
  int hydrate() {
    final cached = loadLocalIndex(config.indexPath);
    if (cached.isEmpty) return 0;
    source.hydrate(cached);
    _applyOverrides();
    try {
      _scannedAt = File(config.indexPath).lastModifiedSync();
    } catch (_) {}
    _startMissingCoverJob();
    return source.trackCount;
  }

  Map<String, Object?> libraryPayload() => {
    'tracks': [for (final entry in source.entries) entry.toJson()],
    'folders': source.folders,
    'count': source.trackCount,
    'parsed': _parsed,
    'unreadable': _unreadable,
    'scannedAt': _scannedAt?.toIso8601String() ?? '',
    'scanning': scanning,
    'coverPending': _coverJob != null,
    'scanId': _job?.id ?? 0,
    'outcome': _job?.outcome ?? 'idle',
    if (_job?.outcome == 'failed') 'error': '曲库扫描失败，请查看服务端日志',
    'meta': meta.clientJson(),
  };

  Map<String, Object?> scanStatus() => {
    'scanning': scanning,
    'coverPending': _coverJob != null,
    'scanId': _job?.id ?? 0,
    'outcome': _job?.outcome ?? 'idle',
    if (_job?.outcome == 'failed') 'error': '曲库扫描失败，请查看服务端日志',
    'parsed': _parsed,
    'tracks': source.trackCount,
    'unreadable': _unreadable,
    'scannedAt': _scannedAt?.toIso8601String() ?? '',
  };

  /// Starts a scan without holding the HTTP connection open until it finishes.
  Map<String, Object?> startScan({bool full = false}) {
    if (scanning) {
      _ensureScan(full: full);
      return scanStatus();
    }
    final now = DateTime.now();
    final last = _lastScanRequestAt;
    if (last != null && now.difference(last) < _scanRequestCooldown) {
      if (!full) return scanStatus()..['skipped'] = 'cooldown';
      throw const LibraryServiceException(429, '扫描请求过于频繁，请稍后再试');
    }
    _lastScanRequestAt = now;
    _ensureScan(full: full);
    return scanStatus();
  }

  /// Compatibility for clients that still request a synchronous response.
  Future<Map<String, Object?>> requestScan({bool full = false}) async {
    final status = startScan(full: full);
    if (status['skipped'] != null) {
      return libraryPayload()..['skipped'] = status['skipped'];
    }
    return _finished(_job!);
  }

  /// Internal scan used at startup; can join an already running task.
  Future<Map<String, Object?>> scan({bool full = false}) =>
      _finished(_ensureScan(full: full));

  _ScanJob _ensureScan({required bool full, bool foldersChanged = false}) {
    if (_stopping) {
      throw const LibraryServiceException(503, '服务正在停止');
    }
    final active = _job;
    if (active != null && active.outcome == 'running') {
      active.repeatFull |= foldersChanged || (full && !active.full);
      return active;
    }
    final job = _job = _ScanJob(++_scanId);
    unawaited(_runScan(job, full: full));
    return job;
  }

  Future<void> _runScan(_ScanJob job, {required bool full}) async {
    job.full = full;
    try {
      bool cancelled;
      do {
        final folderRevision = _folderRevision;
        _parsed = 0;
        job.repeatFull = false;
        cancelled = false;
        try {
          await source.scan(
            cached: loadLocalIndex(config.indexPath),
            forceFull: job.full,
            onProgress: (count) => _parsed = count,
          );
        } on ScanCancelled {
          cancelled = true;
        }
        if (!cancelled &&
            !job.repeatFull &&
            folderRevision == _folderRevision) {
          _applyOverrides();
          try {
            saveLocalIndex(config.indexPath, source.entries);
            db.writeMeta(_indexedFoldersKey, jsonEncode(config.musicDirs));
          } catch (_) {
            // A read-only data dir keeps the in-memory scan usable until restart.
          }
          _unreadable = source.unreadable;
          _scannedAt = DateTime.now();
          _startMissingCoverJob();
        }
        job.full = true;
      } while (job.repeatFull && !_stopping);
      job.outcome = cancelled ? 'cancelled' : 'complete';
    } catch (error, stackTrace) {
      _log.warning('Library scan failed', error, stackTrace);
      job.outcome = 'failed';
    } finally {
      job.done.complete();
    }
  }

  Future<Map<String, Object?>> _finished(_ScanJob job) async {
    await job.done.future;
    if (job.outcome == 'failed') {
      throw const LibraryServiceException(500, '曲库扫描失败，请查看服务端日志');
    }
    return libraryPayload()..['cancelled'] = job.outcome == 'cancelled';
  }

  void _startMissingCoverJob() {
    if (_stopping || !source.hasMissingCovers) return;
    if (_coverJob != null) {
      // A rescan may have replaced the index while the previous bounded job
      // was still downloading. Queue one follow-up, never two concurrent jobs.
      _coverJobQueued = true;
      return;
    }
    final job = source.startMissingCoverFetch();
    _coverJob = job;
    unawaited(_finishMissingCoverJob(job));
  }

  Future<void> _finishMissingCoverJob(Future<int> job) async {
    try {
      final updated = await job;
      if (updated > 0) {
        try {
          // Keep the downloaded artwork across restarts. The in-memory index
          // remains available even when the data directory is read-only.
          saveLocalIndex(config.indexPath, source.entries);
        } catch (_) {}
        _scannedAt = DateTime.now();
      }
    } catch (error, stackTrace) {
      _log.warning('Missing cover lookup failed', error, stackTrace);
    } finally {
      if (identical(_coverJob, job)) {
        _coverJob = null;
        if (_coverJobQueued && !_stopping) {
          _coverJobQueued = false;
          _startMissingCoverJob();
        }
      }
    }
  }

  Map<String, Object?> cancelScan({int? id}) {
    // A cover lookup keeps [scanning] true for readers, but it is not an
    // administrator-requested folder scan and has no scan id to cancel.
    final job = _job;
    if (job != null &&
        job.outcome == 'running' &&
        (id == null || job.id == id)) {
      // A pending folder edit must still be indexed, even when stopping this walk.
      if (foldersNeedScan) job.repeatFull = true;
      source.cancelScan();
    }
    return {'ok': true, ...scanStatus()};
  }

  Future<void> stopScan() async {
    _stopping = true;
    final job = _job;
    if (job != null && job.outcome == 'running') {
      source.cancelScan();
      await job.done.future;
    }
  }

  /// Applies the directory change and queues a scan with the latest folders.
  Map<String, Object?> changeFolder(String rawPath, {required bool remove}) {
    _changeFolder(rawPath, remove: remove);
    return scanStatus();
  }

  Future<Map<String, Object?>> updateFolder(
    String rawPath, {
    required bool remove,
  }) async {
    final job = _changeFolder(rawPath, remove: remove);
    return job == null ? libraryPayload() : _finished(job);
  }

  _ScanJob? _changeFolder(String rawPath, {required bool remove}) {
    if (rawPath.trim().isEmpty) {
      throw const LibraryServiceException(400, '请填写服务端目录');
    }
    final path = p.normalize(p.absolute(rawPath.trim()));
    final List<String> updated;
    if (remove) {
      if (!config.musicDirs.contains(path)) return scanning ? _job : null;
      updated = [
        for (final folder in config.musicDirs)
          if (folder != path) folder,
      ];
    } else {
      if (!Directory(path).existsSync()) {
        throw LibraryServiceException(400, '服务端没有这个目录：$path');
      }
      if (config.musicDirs.contains(path)) return scanning ? _job : null;
      // A new parent folder replaces any existing folders nested inside it.
      updated = [
        for (final folder in config.musicDirs)
          if (!p.isWithin(path, folder)) folder,
        path,
      ];
    }
    db.writeMeta(_foldersKey, jsonEncode(updated));
    config.musicDirs = source.folders = updated;
    _folderRevision++;
    return _ensureScan(full: true, foldersChanged: true);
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

  /// Searches every scrape source (NetEase, QQ Music, MusicBrainz) for tracks.
  Future<List<ScrapedTrack>> scrapeSearchTracks(
    String artist,
    String title,
  ) async {
    final hub = ScrapeHub();
    try {
      return await hub.searchTracks(artist, title);
    } finally {
      hub.dispose();
    }
  }

  /// Searches every scrape source for albums.
  Future<List<ScrapedAlbum>> scrapeSearchAlbums(
    String artist,
    String album,
  ) async {
    final hub = ScrapeHub();
    try {
      return await hub.searchAlbums(artist, album);
    } finally {
      hub.dispose();
    }
  }

  // ── songs without an album ──

  /// Takes the songs at [paths] out of their albums. They stay in the library
  /// as singles, each with its own cover. Remembered across rescans.
  Future<int> splitFromAlbum(Iterable<String> paths) async {
    var count = 0;
    for (final path in paths) {
      if (!await config.allowsPath(path)) continue;
      final index = source.entries.indexWhere((e) => e.path == path);
      if (index < 0) continue;
      final e = source.entries[index];
      if (e.album.isEmpty) continue;
      source.entries[index] = LocalEntry(
        path: e.path,
        title: e.title,
        artists: e.artists,
        album: '',
        albumArtist: '',
        tagAlbumArtist: '',
        year: e.year,
        disc: e.disc,
        number: e.number,
        durationMs: e.durationMs,
        cover: e.cover,
        modified: e.modified,
        size: e.size,
      );
      meta.entries.putIfAbsent(path, () => {}).addAll({
        'album': '',
        'albumArtist': '',
        'tagAlbumArtist': '',
      });
      count++;
    }
    if (count > 0) {
      source.rebuildIndexes();
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {}
      meta.save();
    }
    return count;
  }

  /// Splits the whole album into singles (for albums that are really a dump of
  /// unrelated songs).
  Future<int> splitAlbum(String albumId) async {
    final entries = source.byAlbum[albumId];
    if (entries == null || entries.isEmpty) {
      throw const LibraryServiceException(404, '找不到对应的专辑');
    }
    return splitFromAlbum([for (final e in entries) e.path]);
  }

  // ── lyrics ──

  Future<void> _writeAtomic(String path, String text) async {
    final tmp = File('$path.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(path);
  }

  /// Keeps scraped lyrics in the data folder (music folders are usually
  /// read-only). Plain text without time stamps is not stored: it cannot be
  /// shown line by line.
  Future<bool> _storeLyrics(String path, ScrapedLyrics lyrics) async {
    if (lyrics.isEmpty || !lyrics.isTimed) return false;
    await Directory(config.lyricsDir).create(recursive: true);
    await _writeAtomic(
      LocalSource.lyricsFileFor(config.lyricsDir, path, '.lrc'),
      lyrics.lrc,
    );
    final trans = File(
      LocalSource.lyricsFileFor(config.lyricsDir, path, '.trans.lrc'),
    );
    if (lyrics.translation.trim().isNotEmpty) {
      await _writeAtomic(trans.path, lyrics.translation);
    } else if (await trans.exists()) {
      await trans.delete();
    }
    return true;
  }

  /// Fetches lyrics for the song at [path] and stores them. With [source] and
  /// [songId] the lyrics of that exact result are taken; otherwise the song is
  /// looked up by its title and artist.
  Future<bool> scrapeLyrics(
    String path, {
    String? source,
    String? songId,
  }) async {
    if (!await config.allowsPath(path)) {
      throw const LibraryServiceException(403, '文件路径不在音乐目录内');
    }
    final entry = entryAt(path);
    if (entry == null) {
      throw const LibraryServiceException(404, '找不到对应的本地曲目');
    }
    final hub = ScrapeHub();
    try {
      final lyrics = (source != null && songId != null && songId.isNotEmpty)
          ? await hub.lyrics(source, songId)
          : await hub.findLyrics(
              entry.artists.isEmpty ? '' : entry.artists.first,
              entry.title,
            );
      return await _storeLyrics(path, lyrics);
    } finally {
      hub.dispose();
    }
  }

  LocalEntry? entryAt(String path) =>
      source.entries.where((e) => e.path == path).firstOrNull;

  // ── audio fingerprint ──

  /// Whether songs can be identified by their audio fingerprint, and if not,
  /// why not.
  Map<String, Object?> fingerprintStatus() {
    final svc = AcoustIdService(apiKey: config.acoustIdKey);
    try {
      return {'available': svc.available, 'reason': svc.unavailableReason};
    } finally {
      svc.dispose();
    }
  }

  /// Candidate songs for the file at [path], identified from its audio.
  Future<List<ScrapedTrack>> identifyByFingerprint(String path) async {
    if (!await config.allowsPath(path)) {
      throw const LibraryServiceException(403, '文件路径不在音乐目录内');
    }
    final svc = AcoustIdService(apiKey: config.acoustIdKey);
    try {
      if (!svc.available) {
        throw LibraryServiceException(501, '指纹识别不可用：${svc.unavailableReason}');
      }
      return await svc.identify(path);
    } finally {
      svc.dispose();
    }
  }

  // ── automatic scraping of the whole library ──

  Map<String, Object?> _auto = {'running': false};
  bool _autoCancel = false;

  /// Progress of the background run: running, kind, total, done, applied,
  /// current, error.
  Map<String, Object?> autoScrapeStatus() => Map.of(_auto);

  void cancelAutoScrape() => _autoCancel = true;

  /// Starts a background run over the library: `albums` looks up every album
  /// that has no introduction or track list yet and applies a result only when
  /// title and artist both match; `lyrics` fetches lyrics for songs that have
  /// none. Returns false when a run is already going.
  bool startAutoScrape(String kind) {
    if (kind != 'albums' && kind != 'lyrics') {
      throw const LibraryServiceException(400, '未知的任务类型');
    }
    if (_auto['running'] == true) return false;
    _autoCancel = false;
    _auto = {
      'running': true,
      'kind': kind,
      'total': 0,
      'done': 0,
      'applied': 0,
      'current': '',
    };
    unawaited(_runAuto(kind));
    return true;
  }

  static const _retryAfterMs = 30 * 24 * 3600 * 1000;

  Future<void> _runAuto(String kind) async {
    final hub = ScrapeHub();
    try {
      if (kind == 'albums') {
        await _autoAlbums(hub);
      } else {
        await _autoLyrics(hub);
      }
    } catch (e) {
      _auto['error'] = '$e';
    } finally {
      hub.dispose();
      meta.save();
      _auto['running'] = false;
      _auto['current'] = '';
    }
  }

  Future<void> _autoAlbums(ScrapeHub hub) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final albums = {
      for (final e in source.byAlbum.entries)
        e.key: List<LocalEntry>.of(e.value),
    };
    final todo = <String>[];
    for (final id in albums.keys) {
      final m = meta.albums[id];
      final hasInfo =
          m != null &&
          ('${m['description'] ?? ''}'.isNotEmpty ||
              (m['tracks'] is List && (m['tracks'] as List).isNotEmpty));
      if (hasInfo) continue;
      if (now - (meta.albumsTried[id] ?? 0) < _retryAfterMs) continue;
      todo.add(id);
    }
    _auto['total'] = todo.length;
    for (final id in todo) {
      if (_autoCancel) break;
      final first = albums[id]!.first;
      final album = first.album;
      final artist = first.albumArtist.isNotEmpty
          ? first.albumArtist
          : (first.artists.isEmpty ? '' : first.artists.first);
      _auto['current'] = '$artist - $album';
      meta.albumsTried[id] = now;
      if (album.isNotEmpty && artist.isNotEmpty) {
        try {
          final results = await hub.searchAlbums(artist, album);
          ScrapedAlbum? best;
          var bestScore = 0.0;
          for (final r in results) {
            final score = hub.matchScore(album, artist, r.title, r.artist);
            if (score > bestScore) {
              best = r;
              bestScore = score;
            }
          }
          // Title and artist must both match (4 + at least 2).
          if (best != null && bestScore >= 6) {
            await applyScrapedAlbum(id, best);
            _auto['applied'] = (_auto['applied'] as int) + 1;
          }
        } catch (_) {
          // One album failing must not stop the run.
        }
      }
      _auto['done'] = (_auto['done'] as int) + 1;
      if ((_auto['done'] as int) % 10 == 0) meta.save();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  }

  Future<void> _autoLyrics(ScrapeHub hub) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final todo = [
      for (final e in List<LocalEntry>.of(source.entries))
        if (now - (meta.lyricsTried[e.path] ?? 0) >= _retryAfterMs) e,
    ];
    _auto['total'] = todo.length;
    for (final e in todo) {
      if (_autoCancel) break;
      final artist = e.artists.isEmpty ? '' : e.artists.first;
      _auto['current'] = '$artist - ${e.title}';
      try {
        // Keep what the song already has (a .lrc file, scraped or embedded).
        final have = await source.lyrics(e.path);
        if (have.lrc.trim().isEmpty) {
          meta.lyricsTried[e.path] = now;
          final lyrics = await hub.findLyrics(artist, e.title);
          if (await _storeLyrics(e.path, lyrics)) {
            _auto['applied'] = (_auto['applied'] as int) + 1;
          }
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      } catch (_) {
        // Skip this song.
      }
      _auto['done'] = (_auto['done'] as int) + 1;
      if ((_auto['done'] as int) % 20 == 0) meta.save();
    }
  }

  /// [_applyOverrides] for tests: simulates the end of a rescan.
  @visibleForTesting
  void applyOverrides() => _applyOverrides();

  /// Re-applies what earlier scrapes changed, after the scanner rebuilt the
  /// entries from the tags on disk.
  void _applyOverrides() {
    if (meta.entries.isEmpty) return;
    final list = source.entries;
    var changed = 0;
    for (var i = 0; i < list.length; i++) {
      final o = meta.entries[list[i].path];
      if (o == null) continue;
      final e = list[i];
      String str(String key, String fallback) {
        final v = o[key];
        return v is String && v.isNotEmpty ? v : fallback;
      }

      // A song taken out of its album has these set to "" on purpose.
      String albumField(String key, String fallback) {
        final v = o[key];
        return v is String ? v : fallback;
      }

      int intOf(String key, int fallback) {
        final v = o[key];
        return v is num ? v.toInt() : fallback;
      }

      var cover = str('cover', e.cover);
      if (cover != e.cover && !File(cover).existsSync()) cover = e.cover;
      final rawArtists = o['artists'];
      final artists = rawArtists is List
          ? [
              for (final a in rawArtists)
                if ('$a'.isNotEmpty) '$a',
            ]
          : <String>[];
      list[i] = LocalEntry(
        path: e.path,
        title: str('title', e.title),
        artists: artists.isEmpty ? e.artists : artists,
        album: albumField('album', e.album),
        albumArtist: albumField('albumArtist', e.albumArtist),
        tagAlbumArtist: albumField('tagAlbumArtist', e.tagAlbumArtist),
        year: intOf('year', e.year),
        disc: intOf('disc', e.disc),
        number: intOf('number', e.number),
        durationMs: e.durationMs,
        cover: cover,
        modified: e.modified,
        size: e.size,
      );
      changed++;
    }
    if (changed > 0) source.rebuildIndexes();
  }

  /// Looks up the introduction, picture and track list for a scraped album
  /// and artist from the source the result came from, and stores them. Never
  /// throws: a failed lookup only means fewer extras.
  Future<void> _enrich({
    required String source,
    required String albumId,
    required String sourceAlbumId,
    required String sourceArtistId,
    required String artistName,
    required Iterable<LocalEntry> entries,
    AlbumInfo? prefetchedAlbum,
  }) async {
    final hub = ScrapeHub();
    final covers = CoverArtService(cacheDirectory: config.coverCacheDir);
    try {
      if (sourceAlbumId.isNotEmpty && albumId.isNotEmpty) {
        try {
          final info =
              prefetchedAlbum ?? await hub.albumInfo(source, sourceAlbumId);
          ScrapeMetaStore.merge(meta.albums.putIfAbsent(albumId, () => {}), {
            'source': source,
            'mbid': sourceAlbumId,
            'description': info.description,
            'tracks': info.tracks,
          });
        } catch (_) {}
      }
      if (artistName.isNotEmpty) {
        try {
          final info = await hub.artistInfo(source, sourceArtistId, artistName);
          var image = '';
          if (info.imageUrl.isNotEmpty) {
            image = await covers.fetchAndCacheFromUrl(info.imageUrl) ?? '';
          }
          // The artist page is keyed by the name in the track tags, which may
          // be spelled differently from the source's.
          final scraped = LocalSource.artistId(artistName);
          final ids = <String>{scraped};
          for (final e in entries) {
            for (final a in e.artists) {
              if (LocalSource.artistId(a) == scraped || e.artists.length == 1) {
                ids.add(LocalSource.artistId(a));
              }
            }
          }
          for (final id in ids) {
            ScrapeMetaStore.merge(meta.artists.putIfAbsent(id, () => {}), {
              'source': source,
              'description': info.description,
              'image': image,
            });
          }
        } catch (_) {}
      }
    } finally {
      hub.dispose();
      covers.dispose();
      meta.save();
    }
  }

  /// Runs [_enrich] but only waits a bounded time for it, so the request that
  /// triggered the scrape answers promptly; slow lookups finish in the
  /// background and show up on the next library refresh.
  Future<void> _enrichBounded({
    required String source,
    required String albumId,
    required String sourceAlbumId,
    required String sourceArtistId,
    required String artistName,
    required Iterable<LocalEntry> entries,
    AlbumInfo? prefetchedAlbum,
  }) async {
    final work = _enrich(
      source: source,
      albumId: albumId,
      sourceAlbumId: sourceAlbumId,
      sourceArtistId: sourceArtistId,
      artistName: artistName,
      entries: entries,
      prefetchedAlbum: prefetchedAlbum,
    );
    try {
      await work.timeout(const Duration(seconds: 25));
    } on TimeoutException {
      // Keeps running; see above.
    }
  }

  /// Applies scraped track metadata to a local file.
  /// Updates the LocalEntry and persists the index.
  ///
  /// The song is attached to the album the result names: joined to the album
  /// in the library when it already has one (see [_albumArtistFor]), otherwise
  /// that album is created. A result without an album leaves the song's album
  /// as it is.
  ///
  /// With [asSingle] the song is not attached to any album: it keeps the title,
  /// artist, year, cover and lyrics of the result, but is taken out of its
  /// current album (the one in its tags, or a wrong one it was merged into).
  ///
  /// [fetchExtras] false skips the lyrics and the introductions looked up
  /// online afterwards (for tests).
  Future<bool> applyScrapedTrack(
    String filePath,
    ScrapedTrack metadata, {
    bool asSingle = false,
    bool fetchExtras = true,
    bool Function()? stillCurrent,
  }) async {
    if (!await config.allowsPath(filePath)) {
      throw const LibraryServiceException(403, '文件路径不在音乐目录内');
    }
    final entry = source.entries.where((e) => e.path == filePath).firstOrNull;
    if (entry == null) {
      throw const LibraryServiceException(404, '找不到对应的本地曲目');
    }
    // An exact Kuwo or Kugou album may supply art missing from the chosen row.
    // Only a manual apply may fetch it, and enrichment will reuse that lookup.
    final isKuwo = metadata.source == KuwoProvider.sourceId;
    final isKugou = metadata.source == KugouProvider.sourceId;
    final sourceAlbumId = (isKuwo && !KuwoProvider.isAlbumId(metadata.albumId)) ||
            (isKugou && !KugouProvider.isAlbumId(metadata.albumId))
        ? ''
        : metadata.albumId ?? '';
    AlbumInfo? prefetchedAlbum;
    var trackCoverUrl = isKuwo
        ? KuwoProvider.albumCoverUrl(metadata.coverUrl)
        : isKugou ? KugouProvider.albumCoverUrl(metadata.coverUrl) : metadata.coverUrl;
    if ((isKuwo || isKugou) &&
        fetchExtras &&
        trackCoverUrl == null &&
        sourceAlbumId.isNotEmpty) {
      final kuwo = isKuwo ? KuwoProvider() : null;
      final kugou = isKugou ? KugouProvider() : null;
      var lookedUpAlbum = const AlbumInfo();
      try {
        final lookup = kuwo != null ? kuwo.albumInfo(sourceAlbumId, retry: false)
            : kugou!.albumInfo(sourceAlbumId);
        lookedUpAlbum = await lookup.timeout(
              const Duration(seconds: 8),
              onTimeout: () => const AlbumInfo(),
            );
      } on Exception {
        // The user may still apply the metadata without any cover.
      } finally {
        kuwo?.dispose();
        kugou?.dispose();
      }
      prefetchedAlbum = lookedUpAlbum;
      trackCoverUrl = lookedUpAlbum.coverUrl;
    }
    String? coverPath = entry.cover;
    if (trackCoverUrl != null && trackCoverUrl.isNotEmpty) {
      final coverService = CoverArtService(
        cacheDirectory: config.coverCacheDir,
      );
      try {
        coverPath = (isKuwo || isKugou)
            ? await coverService.fetchAndCacheFromUrl(trackCoverUrl)
            : await coverService.fetchScrapedCover(
                trackCoverUrl,
                artist: metadata.artist,
                album: metadata.album ?? '',
              );
      } finally {
        coverService.dispose();
      }
    }
    // "A / B" in a result is two artists; the first one is the album's artist.
    final resultArtists = [
      for (final a in metadata.artist.split(RegExp(r'\s*/\s*')))
        if (a.trim().isNotEmpty) a.trim(),
    ];
    final resultAlbum = (metadata.album ?? '').trim();
    final bind = !asSingle && resultAlbum.isNotEmpty;
    final String album, albumArtist, tagAlbumArtist;
    if (asSingle) {
      album = albumArtist = tagAlbumArtist = '';
    } else if (bind) {
      album = resultAlbum;
      albumArtist = _albumArtistFor(
        resultAlbum,
        resultArtists.isEmpty ? entry.albumArtist : resultArtists.first,
        entry.path,
      );
      tagAlbumArtist = albumArtist;
    } else {
      // The result has no album: leave the song where it is.
      album = entry.album;
      albumArtist = entry.albumArtist;
      tagAlbumArtist = entry.tagAlbumArtist;
    }
    final updatedEntry = LocalEntry(
      path: entry.path,
      title: metadata.title,
      artists: resultArtists.isNotEmpty ? resultArtists : entry.artists,
      album: album,
      albumArtist: albumArtist,
      tagAlbumArtist: tagAlbumArtist,
      year: metadata.year ?? entry.year,
      disc: metadata.discNumber ?? entry.disc,
      number: metadata.trackNumber ?? entry.number,
      durationMs: entry.durationMs,
      cover: coverPath ?? entry.cover,
      modified: entry.modified,
      size: entry.size,
    );
    final idx = source.entries.indexWhere((e) => e.path == filePath);
    if (stillCurrent?.call() == false) {
      throw const LibraryServiceException(409, '曲库已更新，请重新打开菜单');
    }
    if (idx < 0) return false;
    source.entries[idx] = updatedEntry;
    meta.entries[updatedEntry.path] = {
      'title': updatedEntry.title,
      'artists': updatedEntry.artists,
      // An empty album is only remembered when it was asked for; otherwise
      // tags added to the file later must still count.
      if (bind || asSingle) ...{
        'album': updatedEntry.album,
        'albumArtist': updatedEntry.albumArtist,
        'tagAlbumArtist': updatedEntry.tagAlbumArtist,
      },
      'year': updatedEntry.year,
      'disc': updatedEntry.disc,
      'number': updatedEntry.number,
      'cover': updatedEntry.cover,
    };
    source.rebuildIndexes();
    try {
      saveLocalIndex(config.indexPath, source.entries);
    } catch (_) {}
    meta.save();
    if (!fetchExtras) return true;
    // Lyrics of the result the user picked (best effort).
    try {
      await scrapeLyrics(
        filePath,
        source: metadata.source,
        songId: metadata.id,
      ).timeout(const Duration(seconds: 15));
    } catch (_) {}
    await _enrichBounded(
      source: metadata.source,
      albumId: updatedEntry.album.isEmpty
          ? ''
          : LocalSource.albumId(updatedEntry),
      sourceAlbumId: sourceAlbumId,
      sourceArtistId: metadata.artistId ?? '',
      artistName: resultArtists.isEmpty ? '' : resultArtists.first,
      entries: [updatedEntry],
      prefetchedAlbum: prefetchedAlbum,
    );
    return true;
  }

  static const _variousArtists = {
    'variousartists',
    'various',
    'va',
    '群星',
    '华语群星',
    '合辑',
    '未知艺术家',
    'unknownartist',
  };

  /// The album artist to file a song under when it joins [album] by [artist].
  ///
  /// If the library already has an album with that name that this song belongs
  /// with (same album artist, or one of its songs is by [artist], or it is a
  /// "Various Artists" collection), that album's own spelling is used, so the
  /// album ids are equal and the song joins it. Otherwise it is [artist], which
  /// starts a new album. A song's own current album is not considered: it may be
  /// the wrong one it is being taken out of.
  String _albumArtistFor(String album, String artist, String path) {
    final wantAlbum = fold(album);
    final wantArtist = fold(artist);
    for (final group in source.byAlbum.values) {
      final first = group.first;
      if (fold(first.album) != wantAlbum) continue;
      if (group.every((e) => e.path == path)) continue;
      final albumArtist = fold(first.albumArtist);
      final sameArtist =
          albumArtist == wantArtist ||
          group.any((e) => e.artists.any((a) => fold(a) == wantArtist));
      if (sameArtist || _variousArtists.contains(albumArtist)) {
        return first.albumArtist;
      }
    }
    return artist;
  }

  /// Applies scraped album metadata to all tracks in the album.
  Future<int> applyScrapedAlbum(
    String albumId,
    ScrapedAlbum metadata, {
    bool Function()? stillCurrent,
  }) async {
    final albumEntries = source.byAlbum[albumId];
    if (albumEntries == null || albumEntries.isEmpty) {
      throw const LibraryServiceException(404, '找不到对应的专辑');
    }
    // Download the cover of the result the user picked.
    String? coverPath;
    final isKuwo = metadata.source == KuwoProvider.sourceId;
    final albumCoverUrl = isKuwo
        ? KuwoProvider.albumCoverUrl(metadata.coverUrl)
        : metadata.coverUrl;
    if (albumCoverUrl != null && albumCoverUrl.isNotEmpty) {
      final coverService = CoverArtService(
        cacheDirectory: config.coverCacheDir,
      );
      try {
        coverPath = isKuwo
            ? await coverService.fetchAndCacheFromUrl(albumCoverUrl)
            : await coverService.fetchScrapedCover(
                albumCoverUrl,
                artist: metadata.artist,
                album: metadata.title,
              );
      } finally {
        coverService.dispose();
      }
    }
    if (stillCurrent?.call() == false) {
      throw const LibraryServiceException(409, '曲库已更新，请重新打开菜单');
    }
    var updated = 0;
    final result = <LocalEntry>[];
    for (final entry in List.of(albumEntries)) {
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
        result.add(updatedEntry);
        meta.entries[updatedEntry.path] = {
          'album': updatedEntry.album,
          'albumArtist': updatedEntry.albumArtist,
          'tagAlbumArtist': updatedEntry.tagAlbumArtist,
          'year': updatedEntry.year,
          'cover': updatedEntry.cover,
        };
        updated++;
      }
    }
    if (updated > 0) {
      source.rebuildIndexes();
      try {
        saveLocalIndex(config.indexPath, source.entries);
      } catch (_) {}
      meta.save();
      await _enrichBounded(
        source: metadata.source,
        albumId: LocalSource.albumId(result.first),
        sourceAlbumId: metadata.id,
        sourceArtistId: metadata.artistId ?? '',
        artistName: metadata.artist,
        entries: result,
      );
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
