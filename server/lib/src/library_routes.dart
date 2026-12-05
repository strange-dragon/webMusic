// Shelf adapters for the NAS local-library domain service.
//
// Business rules and filesystem operations live in LibraryService. This file
// translates HTTP requests into service calls and maps service errors to HTTP.

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:shelf_router/shelf_router.dart';
import 'package:ypm_core/ypm_core.dart';

import '../library/local_source.dart';
import '../library/library_service.dart';
import '../services/musicbrainz_service.dart';
import 'api.dart';
import 'config.dart';
import 'db.dart';
import 'media.dart';

class LibraryRoutes {
  LibraryRoutes({required ServerConfig config, required LocalSource source, required Db db})
    : service = LibraryService(config: config, source: source, db: db);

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

  void install(Router router, ApiRouter api, MediaRoutes media) {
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
          return json(await service.requestScan(full: full));
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/scan/cancel',
      api.admin((req, user) async => json(service.cancelScan())),
    );

    router.post(
      '/api/library/folders',
      api.authed((req, user) async {
        if (!user.isAdmin) return jsonError(403, '需要管理员权限');
        final body = await readJson(req);
        try {
          return json(
            await service.updateFolder(
              '${body['path'] ?? ''}',
              remove: body['remove'] == true,
            ),
          );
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
          (value) => value.name == (req.url.queryParameters['kind'] ?? 'tracks'),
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
          return json(
            await service.lyrics(req.url.queryParameters['p'] ?? ''),
          );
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
          final artist = req.url.queryParameters['artist'] ?? '';
          final title = req.url.queryParameters['title'] ?? '';
          if (artist.isEmpty && title.isEmpty) {
            return jsonError(400, '缺少 artist 或 title');
          }
          final results = await service.searchMusicBrainzTrack(artist, title);
          return json({'results': [for (final r in results) r.toJson()]});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/scrape/search-album',
      api.authed((req, user) async {
        try {
          final artist = req.url.queryParameters['artist'] ?? '';
          final album = req.url.queryParameters['album'] ?? '';
          if (artist.isEmpty && album.isEmpty) {
            return jsonError(400, '缺少 artist 或 album');
          }
          final results = await service.searchMusicBrainzAlbum(artist, album);
          return json({'results': [for (final r in results) r.toJson()]});
        } on LibraryServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );

    router.post(
      '/api/library/scrape/apply-track',
      api.authed((req, user) async {
        try {
          final body = await req.readAsString();
          final data = jsonDecode(body) as Map<String, dynamic>;
          final filePath = data['filePath'] as String?;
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
          );
          final ok = await service.applyScrapedTrack(filePath, scraped);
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
          final albumId = data['albumId'] as String?;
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
          );
          final count = await service.applyScrapedAlbum(albumId, scraped);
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
