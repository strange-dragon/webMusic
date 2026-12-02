// Liked songs, per signed-in user.
//
// The desktop build kept `liked` as a set in memory for the local library, so
// hearts disappeared on restart. Here they live in SQLite next to the rest of
// the per-user state: the browser asks once at launch (`/batch`), writes on
// every tap, and the favourites page reads them back.

import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'db.dart';

class FavoriteRoutes {
  FavoriteRoutes({required this.db});

  final Db db;

  void install(Router router, ApiRouter api) {
    // Every liked song, newest first, as the browser stored them.
    router.get(
      '/api/favorites',
      api.authed((req, user) async => json({'tracks': db.favorites(user.id)})),
    );

    // `{key, on, track}`: `on` defaults to true (adding). `track` is the song
    // JSON, kept so the favourites page works before a scan has run.
    router.post(
      '/api/favorites',
      api.authed((req, user) async {
        final body = await readJson(req);
        final key = '${body['key'] ?? ''}';
        if (key.isEmpty) return jsonError(400, '缺少曲目 key');
        final on = body['on'] != false;
        final track = body['track'];
        db.setFavorite(
          user.id,
          key,
          on,
          track is Map ? track.cast<String, Object?>() : null,
        );
        return json({'on': on, 'count': db.favoriteCount(user.id)});
      }),
    );

    /// `{keys}`: which of these the user has liked, so a list of hearts only
    /// costs one request.
    router.post(
      '/api/favorites/batch',
      api.authed((req, user) async {
        final body = await readJson(req);
        final keys = [
          for (final k in (body['keys'] as List? ?? const []))
            if (k is String && k.isNotEmpty) k,
        ];
        final liked = db.favoriteKeys(user.id, keys);
        return json({
          'liked': {for (final k in keys) k: liked.contains(k)},
        });
      }),
    );
  }
}
