import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/favorite_service.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late Db db;
  late FavoriteService favorites;
  late int firstUser;
  late int secondUser;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_favorites_service_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: tmp.path,
      musicDir: tmp.path,
      musicDirs: [tmp.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    final auth = Auth(db);
    firstUser = auth.createUser('favorite-one', 'favorite-password-one').id;
    secondUser = auth.createUser('favorite-two', 'favorite-password-two').id;
    favorites = FavoriteService(db: db);
  });

  tearDown(() async {
    db.close();
    await tmp.delete(recursive: true);
  });

  test('favourites persist and remain isolated by account', () {
    final track = {'id': 'song-1', 'name': 'Example'};
    expect(
      favorites.set(firstUser, 'local:song-1', true, track: track),
      {'on': true, 'count': 1},
    );
    expect(favorites.list(firstUser), [track]);
    expect(favorites.states(firstUser, ['local:song-1', 'other']), {
      'local:song-1': true,
      'other': false,
    });
    expect(favorites.list(secondUser), isEmpty);
    expect(favorites.states(secondUser, ['local:song-1']), {
      'local:song-1': false,
    });

    expect(
      favorites.set(firstUser, 'local:song-1', false),
      {'on': false, 'count': 0},
    );
    expect(favorites.list(firstUser), isEmpty);
  });
}
