// Per-user JSON document storage, independent of the HTTP transport.
import '../src/db.dart';

class UserStateService {
  const UserStateService(this.db);

  final Db db;

  Object? read(int userId, String key) => db.readState(userId, key);

  void write(int userId, String key, Object? value) {
    db.writeState(userId, key, value);
  }

  void delete(int userId, String key) {
    db.deleteState(userId, key);
  }
}
