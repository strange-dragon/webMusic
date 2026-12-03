import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/image_cache_service.dart';

void main() {
  late Directory temp;
  late ImageCacheService cache;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic-image-cache-');
    cache = ImageCacheService(cacheDirectory: temp.path);
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('uses stable URL identity and separates cache entries by prefix', () {
    final first = cache.fileFor(Uri.parse('https://img.example/a.jpg'));
    final same = cache.fileFor(Uri.parse('https://img.example/a.jpg'));
    final other = cache.fileFor(Uri.parse('https://img.example/b.jpg'));

    expect(first.path, same.path);
    expect(first.path, isNot(other.path));
    expect(first.parent.path, isNot(temp.path));
  });

  test('resizes supported music artwork hosts only', () {
    final netease = cache.resizedUri(
      Uri.parse('https://p1.music.126.net/a.jpg?x=1'), 320,
    );
    expect(netease.queryParameters['param'], '320y320');
    expect(netease.queryParameters['x'], '1');

    final other = Uri.parse('https://images.example/a.jpg');
    expect(cache.resizedUri(other, 320), other);
    expect(cache.resizedUri(other, 0), other);
  });

  test('atomically stores bytes and reads MIME sidecar', () async {
    final file = cache.fileFor(Uri.parse('https://img.example/a.webp'));
    await cache.store(file, [1, 2, 3], 'image/webp');

    expect(await file.readAsBytes(), [1, 2, 3]);
    expect(await cache.contentTypeOf(file), 'image/webp');
  });

  test('falls back to extension when sidecar is absent', () async {
    final file = File('${temp.path}/cover.png');
    await file.writeAsBytes([1]);
    expect(await cache.contentTypeOf(file), 'image/png');
    expect(ImageCacheService.contentTypeFromPath('cover.gif'), 'image/gif');
    expect(ImageCacheService.contentTypeFromPath('cover.unknown'), isNull);
  });
}
