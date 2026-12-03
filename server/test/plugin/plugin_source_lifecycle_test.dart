import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_server/plugin/plugin_source.dart';

import 'fixture.dart';

void main() {
  late Directory tmp;
  late HttpServer server;
  late String plugins, data;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('ypm_plugin_lifecycle_');
    server = await fixtureServer();
    plugins = p.join(tmp.path, 'plugins');
    data = p.join(tmp.path, 'data');
  });

  tearDown(() async {
    PluginSource.onAsk = null;
    await server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  test(
    'closing a plugin releases pending UI and player requests immediately',
    () async {
      final s = await PluginSource.start(
        writeFixture(plugins, player: ['state']),
        dataRoot: data,
        userId: 7,
      );

      const session = 'lifecycle-test-session';
      final dialogPending = s.requestUiDialog('7', session, {
        'title': 'Pending',
        'message': 'Wait',
      });
      final playerPending = s.requestPlayerSnapshot('7', session, 'state');

      await s.close();

      expect(await dialogPending, isFalse);
      expect(await playerPending, isNull);
      expect(s.pollUiDialog('7', session), isNull);
      expect(s.pollPlayerRequest('7', session), isNull);
      expect(s.stopped, isNull);
    },
  );
}
