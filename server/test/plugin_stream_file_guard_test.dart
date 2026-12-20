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

  test('allows a plugin-owned data file but rejects other host paths', () async {
    final data = await Directory(p.join(tmp.path, 'plugin-data', 'users', '7', 'demo')).create(recursive: true);
    final owned = await File(p.join(data.path, 'cache.mp3')).writeAsBytes([1, 2, 3]);
    expect(
      await library.resolveFilePath(
        owned.path,
        extraRoots: [data.path],
        includeMusicRoots: false,
      ),
      isNotNull,
    );
    final musicSong = await File(
      p.join(music.path, 'shared.mp3'),
    ).writeAsBytes([1, 2, 3]);
    expect(
      await library.resolveFilePath(
        musicSong.path,
        extraRoots: [data.path],
        includeMusicRoots: false,
      ),
      isNull,
      reason: 'music roots need the explicit localLibrary grant',
    );
    expect(await library.resolveFilePath(musicSong.path), isNotNull);

    final outside = await File(
      p.join(tmp.path, 'outside.mp3'),
    ).writeAsBytes([1, 2, 3]);
    expect(await library.resolveFilePath(outside.path, extraRoots: [data.path]), isNull);
    expect(
      await library.resolveFilePath(
        p.join(data.path, '..', '..', '..', '..', 'outside.mp3'),
        extraRoots: [data.path],
      ),
      isNull,
    );
    // Supplying a sibling user's data directory must not grant access to it.
    final other = await Directory(
      p.join(tmp.path, 'plugin-data', 'users', '8', 'demo'),
    ).create(recursive: true);
    final sibling = await File(p.join(other.path, 'song.mp3')).writeAsBytes([1, 2, 3]);
    expect(await library.resolveFilePath(sibling.path, extraRoots: [data.path]), isNull);
  });

  test('rejects a plugin-data symlink that points outside', () async {
    final data = await Directory(p.join(tmp.path, 'plugin-data', 'users', '7', 'demo')).create(recursive: true);
    final outside = await File(
      p.join(tmp.path, 'outside.mp3'),
    ).writeAsBytes([1, 2, 3]);
    final link = Link(p.join(data.path, 'link.mp3'));
    try {
      await link.create(outside.path);
    } on FileSystemException {
      return;
    }
    expect(await library.resolveFilePath(link.path, extraRoots: [data.path]), isNull);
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
