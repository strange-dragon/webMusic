import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:ypm_server/src/config.dart';

void main() {
  late Directory temp;
  late Directory music;
  late Directory outside;
  late ServerConfig config;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ypm_path_guard_');
    music = Directory(p.join(temp.path, 'music'))..createSync();
    outside = Directory(p.join(temp.path, 'outside'))..createSync();
    Directory(p.join(temp.path, 'data', 'cache', 'cover'))
        .createSync(recursive: true);
    File(p.join(music.path, 'track.mp3')).writeAsBytesSync([1, 2, 3]);
    File(p.join(outside.path, 'secret.mp3')).writeAsBytesSync([4, 5, 6]);
    Link(p.join(music.path, 'escape.mp3'))
        .createSync(p.join(outside.path, 'secret.mp3'));
    config = ServerConfig(
      host: '127.0.0.1', port: 8080,
      dataDir: p.join(temp.path, 'data'),
      musicDir: music.path, musicDirs: [music.path],
      webDir: p.join(temp.path, 'web'), publicUrl: '',
      cacheMaxBytes: 1024, repoUrl: 'https://example.com/project',
    );
  });

  tearDown(() => temp.delete(recursive: true));

  test('allows regular files under configured roots', () async {
    expect(await config.allowsPath(p.join(music.path, 'track.mp3')), isTrue);
  });

  test('rejects symlinks escaping configured roots', () async {
    expect(await config.allowsPath(p.join(music.path, 'escape.mp3')), isFalse);
  });

  test('rejects ordinary files outside configured roots', () async {
    expect(await config.allowsPath(p.join(outside.path, 'secret.mp3')), isFalse);
  });
}
