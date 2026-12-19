// Shelf adapters for the NAS local-library domain service.
//
// Business rules and filesystem operations live in LibraryService. This file
// translates HTTP requests into service calls and maps service errors to HTTP.

import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shelf_router/shelf_router.dart';
import 'package:ypm_core/ypm_core.dart';

import '../library/local_source.dart';
import '../library/library_service.dart';
import '../services/musicbrainz_service.dart';
import '../services/plugin_local_library.dart' show NasScrapeTarget;
import 'api.dart';
import 'config.dart';
import 'db.dart';
import 'media.dart';

typedef NasScrapeLookup = Future<NasScrapeTarget?> Function(
  int user,
  String source,
  String kind,
  String id,
  String? revision,
);

class LibraryRoutes {
  LibraryRoutes({
    required ServerConfig config,
    required LocalSource source,
    required Db db,
  }) : service = LibraryService(config: config, source: source, db: db);

  static final _log = Logger('LibraryRoutes');

  final LibraryService service;

  int hydrate() => service.hydrate();

  Future<Map<String, Object?>> scan({bool full = false}) =>
      service.scan(full: full);

  Map<String, int> stats() => service.stats();

  /// Resolver for MediaRoutes. File access policy remains in LibraryService;
  /// this adapter only wraps the resolved file in the media transport type.
  Future<Origin?> resolve(String name, String id, String quality) async {
    final file = await service.resolveFile(name, id);
    if (file == null) return null;
    final ext = p.extension(file.path).toLowerCase();
    return FileOrigin(file, audioTypes[ext] ?? 'mp3');
  }

  void install(
    Router router,
    ApiRouter api,
    MediaRoutes media, {
    NasScrapeLookup? nasScrape,
  }) {
    Future<NasScrapeTarget?> lookup(
      int userId,
      String kind,
      Object? source,
      Object? id,
      String? revision,
    ) async {
      if (source is! String ||
          source.isEmpty ||
          source.length > 128 ||
          id is! String ||
          id.length > 100 ||
          (kind != 'track' && kind != 'album'))
        return null;
      if (nasScrape == null) return null;
      return nasScrape(userId, source, kind, id, revision);
    }

    if (nasScrape != null) {
      router.get(
        '/api/library/scrape/nas-target',
        api.authed((req, user) async {
          final args = req.url.queryParameters;
          final target = await lookup(
            user.id,
            args['kind'] ?? '',
            args['source'],
            args['id'],
            null,
          );
          if (target == null) return jsonError(404, '找不到对应的本地曲目或专辑');
          return json({
            'title': target.title,
            'artist': target.artist,
            'revision': target.revision,
          }).change(headers: {'cache-control': 'private, no-store'});
        }),
      );
    }

    Future<NasScrapeTarget> authorizedTarget(
      int userId,
      String kind,
      Object? raw,
    ) async {
      if (raw is! Map) throw const LibraryServiceException(400, '请求格式错误');
      final revision = raw['revision'];
      if (revision is! String || revision.isEmpty || revision.length > 100) {
        throw const LibraryServiceException(400, '请求格式错误');
      }
      final target = await lookup(
        userId,
        kind,
        raw['source'],
        raw['id'],
        revision,
      );
      if (target == null) {
        throw const LibraryServiceException(404, '找不到对应的本地曲目或专辑');
      }
      return target;
    }

    router.get(
      '/api/library',
      api.authed((req, user) async => json(service.libraryPayload())),
    );

    router.get(
      '/api/library/scan',
      api.authed((req, user) async => json(service.scanStatus())),
    );

    router.post(
      '/api/library/scan',
      api.admin((req, user) async {
        try {
          final full = req.url.queryParameters['full'] == '1';
          if (req.url.queryParameters['async'] == '1') {
            final status = service.startScan(full: full);
            return json(status, status: status['scanning'] == true ? 202 : 200);
          }
          return json(await service.requestScan(full: full));
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/scan/cancel',
      api.admin((req, user) async {
        final rawId = req.url.queryParameters['id'];
        final id = rawId == null ? null : int.tryParse(rawId);
        if (rawId != null && id == null) return jsonError(400, '扫描编号无效');
        return json(service.cancelScan(id: id));
      }),
    );

    router.post(
      '/api/library/folders',
      api.authed((req, user) async {
        if (!user.isAdmin) return jsonError(403, '需要管理员权限');
        final body = await readJson(req);
        try {
          final path = '${body['path'] ?? ''}';
          final remove = body['remove'] == true;
          if (req.url.queryParameters['async'] == '1') {
            final status = service.changeFolder(path, remove: remove);
            return json(status, status: status['scanning'] == true ? 202 : 200);
          }
          return json(await service.updateFolder(path, remove: remove));
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.get(
      '/api/library/cover',
      api.authed((req, user) async {
        try {
          final (file, contentType) = await service.cover(
            req.url.queryParameters['p'] ?? '',
          );
          return await media.serveFile(req, file, contentType: contentType);
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.get(
      '/api/library/search',
      api.authed((req, user) async {
        final kind = SearchKind.values.firstWhere(
          (value) =>
              value.name == (req.url.queryParameters['kind'] ?? 'tracks'),
          orElse: () => SearchKind.tracks,
        );
        final offset =
            int.tryParse(req.url.queryParameters['offset'] ?? '') ?? 0;
        return json(
          await service.search(
            req.url.queryParameters['q'] ?? '',
            kind,
            offset: offset,
          ),
        );
      }),
    );

    router.get(
      '/api/library/lyrics',
      api.authed((req, user) async {
        try {
          return json(await service.lyrics(req.url.queryParameters['p'] ?? ''));
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/cover/fetch',
      api.authed((req, user) async {
        try {
          final albumId = req.url.queryParameters['albumId'] ?? '';
          if (albumId.isEmpty) {
            return jsonError(400, '缺少 albumId');
          }
          final coverPath = await service.fetchAlbumCover(albumId);
          return json({'ok': true, 'coverPath': coverPath});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/cover/set',
      api.authed((req, user) async {
        try {
          final albumId = req.url.queryParameters['albumId'] ?? '';
          final coverPath = req.url.queryParameters['coverPath'] ?? '';
          if (albumId.isEmpty || coverPath.isEmpty) {
            return jsonError(400, '缺少 albumId 或 coverPath');
          }
          final ok = await service.setAlbumCover(albumId, coverPath);
          return json({'ok': ok});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    // MusicBrainz scrape search endpoints
    router.post(
      '/api/library/scrape/search-track',
      api.authed((req, user) async {
        try {
          String artist = req.url.queryParameters['artist'] ?? '';
          String title = req.url.queryParameters['title'] ?? '';
          // Also support form data in body
          if (artist.isEmpty && title.isEmpty) {
            final contentType = req.headers['content-type'] ?? '';
            if (contentType.contains('application/x-www-form-urlencoded') ||
                contentType.contains('application/json')) {
              final body = await req.readAsString();
              if (body.isNotEmpty) {
                if (contentType.contains('application/json')) {
                  final data = jsonDecode(body) as Map<String, dynamic>;
                  artist = data['artist'] as String? ?? '';
                  title = data['title'] as String? ?? '';
                } else {
                  final params = Uri.splitQueryString(body);
                  artist = params['artist'] ?? '';
                  title = params['title'] ?? '';
                }
              }
            }
          }
          if (artist.isEmpty && title.isEmpty) {
            return jsonError(400, '缺少 artist 或 title');
          }
          _log.fine('Scrape search track: artist="$artist" title="$title"');
          final results = await service.scrapeSearchTracks(artist, title);
          _log.fine('Scrape search track returned ${results.length} results');
          return json({
            'results': [for (final r in results) r.toJson()],
          });
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/scrape/search-album',
      api.authed((req, user) async {
        try {
          String artist = req.url.queryParameters['artist'] ?? '';
          String album = req.url.queryParameters['album'] ?? '';
          // Also support form data in body
          if (artist.isEmpty && album.isEmpty) {
            final contentType = req.headers['content-type'] ?? '';
            if (contentType.contains('application/x-www-form-urlencoded') ||
                contentType.contains('application/json')) {
              final body = await req.readAsString();
              if (body.isNotEmpty) {
                if (contentType.contains('application/json')) {
                  final data = jsonDecode(body) as Map<String, dynamic>;
                  artist = data['artist'] as String? ?? '';
                  album = data['album'] as String? ?? '';
                } else {
                  final params = Uri.splitQueryString(body);
                  artist = params['artist'] ?? '';
                  album = params['album'] ?? '';
                }
              }
            }
          }
          if (artist.isEmpty && album.isEmpty) {
            return jsonError(400, '缺少 artist 或 album');
          }
          _log.fine('Scrape search album: artist="$artist" album="$album"');
          final results = await service.scrapeSearchAlbums(artist, album);
          _log.fine('Scrape search album returned ${results.length} results');
          return json({
            'results': [for (final r in results) r.toJson()],
          });
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    // Identify a song from its audio (AcoustID); off unless configured.
    router.get(
      '/api/library/scrape/fingerprint',
      api.authed((req, user) async => json(service.fingerprintStatus())),
    );
    router.post(
      '/api/library/scrape/fingerprint',
      api.authed((req, user) async {
        try {
          final data =
              jsonDecode(await req.readAsString()) as Map<String, dynamic>;
          final path = data['filePath'] as String?;
          if (path == null || path.isEmpty)
            return jsonError(400, '缺少 filePath');
          final results = await service.identifyByFingerprint(path);
          return json({
            'results': [for (final r in results) r.toJson()],
          });
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    // Take songs out of their album (they become singles): one album at once,
    // or a list of files.
    router.post(
      '/api/library/scrape/detach',
      api.authed((req, user) async {
        try {
          final data =
              jsonDecode(await req.readAsString()) as Map<String, dynamic>;
          final albumId = data['albumId'] as String?;
          final files = data['filePaths'];
          final count = albumId != null && albumId.isNotEmpty
              ? await service.splitAlbum(albumId)
              : files is List
              ? await service.splitFromAlbum([
                  for (final f in files)
                    if (f is String) f,
                ])
              : 0;
          return json({'count': count});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    // Lyrics for one song: the exact result (source + id) or, without them,
    // a search by the song's title and artist.
    router.post(
      '/api/library/scrape/lyrics',
      api.authed((req, user) async {
        try {
          final data =
              jsonDecode(await req.readAsString()) as Map<String, dynamic>;
          final path = data['filePath'] as String?;
          if (path == null || path.isEmpty)
            return jsonError(400, '缺少 filePath');
          final found = await service.scrapeLyrics(
            path,
            source: data['source'] as String?,
            songId: data['id'] as String?,
          );
          return json({'found': found});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    // Background run over the whole library (admin): kind = albums | lyrics.
    router.post(
      '/api/library/scrape/auto',
      api.admin((req, user) async {
        try {
          final data =
              jsonDecode(await req.readAsString()) as Map<String, dynamic>;
          final started = service.startAutoScrape('${data['kind'] ?? ''}');
          if (!started) return jsonError(409, '已有任务在运行');
          return json(service.autoScrapeStatus());
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );
    router.get(
      '/api/library/scrape/auto',
      api.authed((req, user) async => json(service.autoScrapeStatus())),
    );
    router.post(
      '/api/library/scrape/auto/cancel',
      api.admin((req, user) async {
        service.cancelAutoScrape();
        return json(service.autoScrapeStatus());
      }),
    );

    router.post(
      '/api/library/scrape/apply-track',
      api.authed((req, user) async {
        try {
          final body = await req.readAsString();
          final data = jsonDecode(body) as Map<String, dynamic>;
          final target = data.containsKey('nasTarget')
              ? await authorizedTarget(user.id, 'track', data['nasTarget'])
              : null;
          final filePath = target?.value ?? data['filePath'] as String?;
          final metadata = data['metadata'] as Map<String, dynamic>?;
          if (filePath == null || filePath.isEmpty || metadata == null) {
            return jsonError(400, '缺少 filePath 或 metadata');
          }
          final scraped = ScrapedTrack(
            id: metadata['id'] as String? ?? '',
            title: metadata['title'] as String? ?? '',
            artist: metadata['artist'] as String? ?? '',
            artistId: metadata['artistId'] as String?,
            album: metadata['album'] as String?,
            albumId: metadata['albumId'] as String?,
            year: metadata['year'] as int?,
            trackNumber: metadata['trackNumber'] as int?,
            discNumber: metadata['discNumber'] as int?,
            coverUrl: metadata['coverUrl'] as String?,
            musicBrainzId: metadata['musicBrainzId'] as String?,
            source: metadata['source'] as String? ?? 'musicbrainz',
          );
          final ok = await service.applyScrapedTrack(
            filePath,
            scraped,
            asSingle: data['asSingle'] == true,
            stillCurrent: target?.stillCurrent,
          );
          return json({'ok': ok});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        } on FormatException {
          return jsonError(400, '请求格式错误');
        }
      }),
    );

    router.post(
      '/api/library/scrape/apply-album',
      api.authed((req, user) async {
        try {
          final body = await req.readAsString();
          final data = jsonDecode(body) as Map<String, dynamic>;
          final target = data.containsKey('nasTarget')
              ? await authorizedTarget(user.id, 'album', data['nasTarget'])
              : null;
          final albumId = target?.value ?? data['albumId'] as String?;
          final metadata = data['metadata'] as Map<String, dynamic>?;
          if (albumId == null || albumId.isEmpty || metadata == null) {
            return jsonError(400, '缺少 albumId 或 metadata');
          }
          final scraped = ScrapedAlbum(
            id: metadata['id'] as String? ?? '',
            title: metadata['title'] as String? ?? '',
            artist: metadata['artist'] as String? ?? '',
            artistId: metadata['artistId'] as String?,
            year: metadata['year'] as int?,
            coverUrl: metadata['coverUrl'] as String?,
            musicBrainzId: metadata['musicBrainzId'] as String?,
            trackCount: metadata['trackCount'] as int?,
            source: metadata['source'] as String? ?? 'musicbrainz',
          );
          final count = await service.applyScrapedAlbum(
            albumId,
            scraped,
            stillCurrent: target?.stillCurrent,
          );
          return json({'ok': true, 'updated': count});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        } on FormatException {
          return jsonError(400, '请求格式错误');
        }
      }),
    );
  }
}
