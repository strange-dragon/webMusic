// YesPlayMusic server: one process that serves the Flutter Web client, the
// plugin host, the local library index and the audio/image gates.
//
// Configuration is by environment variable (see server/README.md):
//   YPM_PORT      listen port, default 8080
//   YPM_DATA_DIR  data directory (SQLite, plugin data, caches), default ./data
//   YPM_MUSIC_DIR music directory mounted read-only, default /music
//   YPM_WEB_DIR   directory holding the built web client, default ./build/web
//   YPM_QJS_LIB   path to libypm_qjs.so, default <exe dir>/libypm_qjs.so
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/server.dart';

Future<void> main(List<String> args) async {
  Logger.root.level = Level.INFO;
  Logger.root.onRecord.listen((r) {
    stdout.writeln(
      '${r.time.toIso8601String()} ${r.level.name.padRight(7)} '
      '${r.loggerName}: ${r.message}',
    );
  });

  final config = ServerConfig.fromEnvironment();
  await config.prepare();

  final server = await YpmServer.start(config);

  final pw = server.firstPassword;
  if (pw != null) {
    stdout.writeln('''
────────────────────────────────────────────────────────────
  首次启动已创建管理员账号
    用户名：admin
    密码：  $pw
  登录后请在「设置 → 账号」里改掉它。
  （这行只打印一次，请立即保存）
────────────────────────────────────────────────────────────''');
  }

  stdout.writeln(
    'YesPlayMusic server listening on http://${config.host}:${config.port} '
    '(data: ${config.dataDir})',
  );

  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Caught $signal, shutting down');
    await server.stop();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
