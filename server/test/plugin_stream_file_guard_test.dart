import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_server/library/local_source.dart';
import 'package:ypm_server/services/plugin_local_library.dart';
import 'package:ypm_server/src/config.dart';

void main() {
  late Directory tmp;
  late Directory music;
  late ServerConfig config;
  late PluginLocalLibrary library;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_plugin_stream_guard_');
    music = await Directory(p.join(tmp.path, 'music')).create();
    config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: p.join(tmp.path, 'data'),
      musicDir: music.path,
      musicDirs: [music.path],
      webDir: tmp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    final source = LocalSource(
      folders: [music.path],
      cacheDir: config.coverCacheDir,
    );
    library = PluginLocalLibrary(
      source,
      config,
      List<int>.filled(32, 7),
    );
  });

  tearDown(() => tmp.delete(recursive: true));

  test('allows a supported file inside a configured music root', () async {
    final song = await File(p.join(music.path, 'song.mp3')).writeAsBytes([1, 2, 3]);
    final result = await library.resolveFilePath(song.path);
    expect(result, isNotNull);
    expect(result!.file.path, await song.resolveSymbolicLinks());
    expect(result.type, 'mp3');
  });

  test('rejects outside files and path traversal', () async {
    final outside = await File(
      p.join(tmp.path, 'outside.mp3'),
    ).writeAsBytes([1, 2, 3]);
    expect(await library.resolveFilePath(outside.path), isNull);
    expect(
      await library.resolveFilePath(p.join(music.path, '..', 'outside.mp3')),
      isNull,
    );
  });

  test('rejects a music-root symlink that points outside', () async {
    final outside = await File(
      p.join(tmp.path, 'outside.mp3'),
    ).writeAsBytes([1, 2, 3]);
    final link = Link(p.join(music.path, 'link.mp3'));
    try {
      await link.create(outside.path);
    } on FileSystemException {
      // Symlink creation can be disabled on a restricted CI worker.
      return;
    }
    expect(await library.resolveFilePath(link.path), isNull);
  });
}
