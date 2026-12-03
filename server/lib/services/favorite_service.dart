// User-scoped favourites domain operations.
//
// This service owns persistence and per-user isolation. HTTP request parsing
// and response serialization stay in FavoriteRoutes.

import '../src/db.dart';

class FavoriteService {
  FavoriteService({required this.db});

  final Db db;

  List<Map<String, Object?>> list(int userId) => db.favorites(userId);

  Map<String, Object?> set(
    int userId,
    String key,
    bool on, {
    Map<String, Object?>? track,
  }) {
    db.setFavorite(userId, key, on, track);
    return {'on': on, 'count': db.favoriteCount(userId)};
  }

  Map<String, bool> states(int userId, List<String> keys) {
    final liked = db.favoriteKeys(userId, keys);
    return {for (final key in keys) key: liked.contains(key)};
  }
}
