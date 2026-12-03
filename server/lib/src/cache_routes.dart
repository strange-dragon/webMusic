// Shelf adapter for Settings → Storage.

import 'package:shelf_router/shelf_router.dart';

import '../services/cache_service.dart';
import 'api.dart';
import 'config.dart';

class CacheRoutes {
  CacheRoutes({required ServerConfig config, this.libraryStats})
    : service = CacheService(config: config, libraryStats: libraryStats);

  final CacheService service;

  /// Tracks and bytes of the library, supplied by the library service.
  final Map<String, int> Function()? libraryStats;

  void install(Router router, ApiRouter api) {
    router.get(
      '/api/cache/stats',
      api.authed((req, user) async => json(await service.stats())),
    );

    router.post(
      '/api/cache/clear',
      api.authed((req, user) async {
        final body = await readJson(req);
        final which = '${body['which'] ?? 'all'}';
        try {
          return json(await service.clear(which));
        } on CacheServiceException catch (error) {
          return jsonError(error.statusCode, error.message);
        }
      }),
    );
  }
}
