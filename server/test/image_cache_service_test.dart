import 'dart:convert';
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
      Uri.parse('https://p1.music.126.net/a.jpg?x=1'),
      320,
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

  test('only complete responses with recognized image bytes are eligible', () {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );
    expect(
      ImageCacheService.responseContentType(png, status: 200),
      'image/png',
    );
    expect(ImageCacheService.responseContentType(png, status: 206), isNull);
    expect(
      ImageCacheService.responseContentType(
        png,
        status: 200,
        hasContentRange: true,
      ),
      isNull,
    );
    expect(
      ImageCacheService.responseContentType([], status: 200, hint: 'image/png'),
      isNull,
    );
    expect(
      ImageCacheService.responseContentType(
        utf8.encode('<html><title>Temporary error</title></html>'),
        status: 200,
        hint: 'image/png',
      ),
      isNull,
    );
    expect(
      ImageCacheService.responseContentType(
        utf8.encode('''<?xml version="1.0"?>
<!--icon-->
<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "svg11.dtd">
<svg xmlns="http://www.w3.org/2000/svg"/>'''),
        status: 200,
        hint: 'image/svg+xml',
      ),
      'image/svg+xml',
    );
    expect(
      ImageCacheService.responseContentType(
        utf8.encode('''<?xml version="1.0"?>
<html/>'''),
        status: 200,
        hint: 'image/svg+xml',
      ),
      isNull,
    );
    expect(
      ImageCacheService.responseContentType([
        0,
        0,
        0,
        20,
        ...'ftypmif1'.codeUnits,
        0,
        0,
        0,
        0,
        ...'avif'.codeUnits,
      ], status: 200),
      'image/avif',
    );
    expect(
      ImageCacheService.responseContentType([0, 0, 1, 0, 1, 0], status: 200),
      'image/x-icon',
    );
  });

  test(
    'a legacy error cache item is a miss and good bytes can replace it',
    () async {
      final file = cache.fileFor(Uri.parse('https://img.example/cover'));
      expect(await cache.readableContentType(file), isNull);
      await cache.store(
        file,
        utf8.encode('<html>Provider unavailable</html>'),
        'image/png',
      );
      expect(await cache.readableContentType(file), isNull);
      await cache.store(file, [0xff, 0xd8, 0xff, 0xe0], 'image/jpeg');
      expect(await cache.readableContentType(file), 'image/jpeg');
      await cache.store(file, [], 'image/jpeg');
      expect(await cache.readableContentType(file), isNull);
    },
  );

  test('falls back to extension when sidecar is absent', () async {
    final file = File('${temp.path}/cover.png');
    await file.writeAsBytes([1]);
    expect(await cache.contentTypeOf(file), 'image/png');
    expect(ImageCacheService.contentTypeFromPath('cover.gif'), 'image/gif');
    expect(ImageCacheService.contentTypeFromPath('cover.unknown'), isNull);
  });
}
