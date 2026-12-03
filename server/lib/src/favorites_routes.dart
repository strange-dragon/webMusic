// HTTP adapter for the user-scoped favourites service.

import 'package:shelf_router/shelf_router.dart';

import '../services/favorite_service.dart';
import 'api.dart';
import 'db.dart';

class FavoriteRoutes {
  FavoriteRoutes({required Db db}) : service = FavoriteService(db: db);

  final FavoriteService service;

  void install(Router router, ApiRouter api) {
    router.get(
      '/api/favorites',
      api.authed((req, user) async => json({
        'tracks': service.list(user.id),
      })),
    );

    router.post(
      '/api/favorites',
      api.authed((req, user) async {
        final body = await readJson(req);
        final key = '${body['key'] ?? ''}';
        if (key.isEmpty) return jsonError(400, '缺少曲目 key');
        final on = body['on'] != false;
        final rawTrack = body['track'];
        return json(
          service.set(
            user.id,
            key,
            on,
            track: rawTrack is Map
                ? rawTrack.cast<String, Object?>()
                : null,
          ),
        );
      }),
    );

    router.post(
      '/api/favorites/batch',
      api.authed((req, user) async {
        final body = await readJson(req);
        final keys = [
          for (final key in (body['keys'] as List? ?? const []))
            if (key is String && key.isNotEmpty) key,
        ];
        return json({'liked': service.states(user.id, keys)});
      }),
    );
  }
}
