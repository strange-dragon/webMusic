import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/net/public_url.dart';
import 'package:ypm_server/services/cover_art_service.dart';

/// The cover address of a scrape result is chosen by the browser, so the server
/// must never be talked into fetching local or private addresses with it.
void main() {
  late Directory dir;
  late HttpServer server;
  late int hits;
  late CoverArtService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cover-guard');
    hits = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      hits++;
      if (req.uri.path == '/redirect') {
        req.response.statusCode = 302;
        req.response.headers.set('location', '/cover.jpg');
      } else {
        req.response.headers.contentType = ContentType('image', 'jpeg');
        req.response.add([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);
      }
      await req.response.close();
    });
    service = CoverArtService(cacheDirectory: dir.path);
  });

  tearDown(() async {
    PublicUrlGuard.testAllowLoopback = false;
    service.dispose();
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('loopback, private and metadata addresses are never requested', () async {
    final port = server.port;
    for (final url in [
      'http://127.0.0.1:$port/cover.jpg',
      'http://localhost:$port/cover.jpg',
      'http://[::1]:$port/cover.jpg',
      'http://169.254.169.254/latest/meta-data/',
      'http://192.168.1.10/cover.jpg',
      'http://10.0.0.5/cover.jpg',
      'file:///etc/passwd',
      'ftp://example.com/cover.jpg',
    ]) {
      expect(await service.fetchAndCacheFromUrl(url), isNull, reason: url);
    }
    expect(hits, 0, reason: 'the local server must not have been contacted');
  });

  test('private LAN stays blocked even when plugins may use the LAN', () async {
    final saved = PublicUrlGuard.allowLan;
    addTearDown(() => PublicUrlGuard.allowLan = saved);
    PublicUrlGuard.allowLan = true;
    expect(
      await service.fetchAndCacheFromUrl('http://192.168.1.10/cover.jpg'),
      isNull,
    );
  });

  test('an allowed address is downloaded, redirects included, as a .jpg', () async {
    PublicUrlGuard.testAllowLoopback = true;
    final path = await service.fetchAndCacheFromUrl(
      'http://127.0.0.1:${server.port}/redirect',
    );
    expect(path, isNotNull);
    expect(path, endsWith('.jpg'));
    expect(File(path!).lengthSync(), 8);
    expect(hits, 2, reason: 'redirect, then the image');
    // A second request is served from the cache.
    expect(
      await service.fetchAndCacheFromUrl('http://127.0.0.1:${server.port}/redirect'),
      path,
    );
    expect(hits, 2);
  });
}
