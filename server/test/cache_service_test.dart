import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/cache_service.dart';
import 'package:ypm_server/src/config.dart';

void main() {
  late Directory tmp;
  late ServerConfig config;
  late CacheService cache;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('webmusic_cache_service_');
    config = ServerConfig(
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
    cache = CacheService(
      config: config,
      libraryStats: () => {'tracks': 12, 'bytes': 3456},
    );
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  test('stats report cache sizes and library statistics', () async {
    final image = File('${config.imageCacheDir}/image.bin');
    final cover = File('${config.coverCacheDir}/cover.bin');
    image.parent.createSync(recursive: true);
    cover.parent.createSync(recursive: true);
    image.writeAsBytesSync([1, 2, 3]);
    cover.writeAsBytesSync([1, 2]);

    final stats = await cache.stats();
    expect(stats['image'], 3);
    expect(stats['cover'], 2);
    expect(stats['library'], {'tracks': 12, 'bytes': 3456});
  });

  test('clear empties only selected cache and retains its directory', () async {
    final image = File('${config.imageCacheDir}/image.bin');
    final cover = File('${config.coverCacheDir}/cover.bin');
    image.parent.createSync(recursive: true);
    cover.parent.createSync(recursive: true);
    image.writeAsBytesSync([1]);
    cover.writeAsBytesSync([2]);

    final result = await cache.clear('image');
    expect(result['image'], 0);
    expect(await image.parent.exists(), isTrue);
    expect(await image.exists(), isFalse);
    expect(await cover.exists(), isTrue);
  });

  test('unknown cache category is rejected by the service', () async {
    await expectLater(
      cache.clear('unknown'),
      throwsA(
        isA<CacheServiceException>().having(
          (error) => error.statusCode,
          'statusCode',
          400,
        ),
      ),
    );
  });
}
