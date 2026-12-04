import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/user_state_service.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';

void main() {
  late Directory tmp;
  late Db db;
  late UserStateService state;
  late int firstUser;
  late int secondUser;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_user_state_');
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
    firstUser = auth.createUser('state-one', 'state-password-one').id;
    secondUser = auth.createUser('state-two', 'state-password-two').id;
    state = UserStateService(db);
  });

  tearDown(() async {
    db.close();
    await tmp.delete(recursive: true);
  });

  test('stores and updates JSON documents for one account', () {
    expect(state.read(firstUser, 'player'), isNull);
    state.write(firstUser, 'player', {'volume': 0.7, 'muted': false});
    expect(state.read(firstUser, 'player'), {'volume': 0.7, 'muted': false});

    state.write(firstUser, 'player', {'volume': 0.4});
    expect(state.read(firstUser, 'player'), {'volume': 0.4});
  });

  test('documents remain isolated between accounts', () {
    state.write(firstUser, 'settings', {'theme': 'dark'});
    state.write(secondUser, 'settings', {'theme': 'light'});
    expect(state.read(firstUser, 'settings'), {'theme': 'dark'});
    expect(state.read(secondUser, 'settings'), {'theme': 'light'});
  });

  test('deleting a document does not affect other accounts', () {
    state.write(firstUser, 'queue', ['a', 'b']);
    state.write(secondUser, 'queue', ['c']);
    state.delete(firstUser, 'queue');
    expect(state.read(firstUser, 'queue'), isNull);
    expect(state.read(secondUser, 'queue'), ['c']);
  });
}
