import 'dart:io';

import 'package:test/test.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_server/plugin/plugin_source.dart';

import 'fixture.dart';

void main() {
  late Directory tmp;
  late String pluginDir;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ypm_plugin_users_');
    pluginDir = writeFixture(p.join(tmp.path, 'plugins'), player: ['lyrics']);
  });

  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  test('each authenticated account receives an isolated runtime and storage', () async {
    final first = await PluginSource.start(
      pluginDir,
      dataRoot: p.join(tmp.path, 'data', 'users', '1'),
      userId: 1,
    );
    final second = await PluginSource.start(
      pluginDir,
      dataRoot: p.join(tmp.path, 'data', 'users', '2'),
      userId: 2,
    );
    addTearDown(first.close);
    addTearDown(second.close);

    expect(first.userId, 1);
    expect(second.userId, 2);
    expect(first.dataDir, isNot(second.dataDir));

    expect(await first.invoke('store', {'v': 'first'}), isNull);
    expect(await second.invoke('store', {'v': 'second'}), isNull);
    expect(await first.invoke('store', {'v': 'first-updated'}), 'first');
    expect(await second.invoke('store', {'v': 'second-updated'}), 'second');

    await first.lyricsChanged({'track': {'id': 'user-1-track'}, 'lyrics': {'lrc': 'user 1'}});
    expect(await first.invoke('readLyricsEvent'), {
      'track': {'id': 'user-1-track'},
      'lyrics': {'lrc': 'user 1'},
    });
    expect(await second.invoke('readLyricsEvent'), isNull);
  });
}
