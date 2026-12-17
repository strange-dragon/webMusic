import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:ypm_server/src/web_static.dart';

void main() {
  late Directory tmp;
  final jsBody = utf8.encode('console.log("${'x' * 40000}");');

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('ypm-webstatic');
    await File('${tmp.path}/main.dart.js').writeAsBytes(jsBody);
    await File('${tmp.path}/index.html').writeAsString('<html>hi</html>');
    await File('${tmp.path}/logo.png')
        .writeAsBytes(List<int>.generate(512, (i) => i));
    await Directory('${tmp.path}/assets').create();
  });

  tearDown(() => tmp.delete(recursive: true));

  Future<Response> get(String path, {Map<String, String>? headers}) =>
      serveWebAsset(
        Request(
          'GET',
          Uri.parse('http://localhost/$path'),
          headers: headers ?? const {},
        ),
        tmp.path,
      );

  Future<List<int>> read(Response res) async => [
    for (final chunk in await res.read().toList()) ...chunk,
  ];

  test('gzip compresses the bundle and round-trips', () async {
    final res = await get(
      'main.dart.js',
      headers: {'accept-encoding': 'gzip, deflate, br'},
    );
    expect(res.statusCode, 200);
    expect(res.headers['content-encoding'], 'gzip');
    expect(res.headers['vary'], 'accept-encoding');
    expect(res.headers['content-type'], startsWith('application/javascript'));
    // A 40 KB body of one repeated character must shrink.
    final raw = await read(res);
    expect(raw.length, lessThan(jsBody.length ~/ 2));
    expect(gzip.decode(raw), jsBody);
  });

  test('no accept-encoding means the bytes go out untouched', () async {
    final res = await get('main.dart.js');
    expect(res.statusCode, 200);
    expect(res.headers['content-encoding'], isNull);
    expect(res.headers['content-length'], '${jsBody.length}');
    expect(await read(res), jsBody);
  });

  test('gzip;q=0 is honoured', () async {
    final res = await get(
      'main.dart.js',
      headers: {'accept-encoding': 'gzip;q=0'},
    );
    expect(res.headers['content-encoding'], isNull);
  });

  test('already-compressed types are not re-encoded', () async {
    final res = await get('logo.png', headers: {'accept-encoding': 'gzip'});
    expect(res.statusCode, 200);
    expect(res.headers['content-encoding'], isNull);
    expect(res.headers['content-type'], 'image/png');
  });

  test('ETag gives a 304 with no body on the second visit', () async {
    final first = await get(
      'main.dart.js',
      headers: {'accept-encoding': 'gzip'},
    );
    final etag = first.headers['etag'];
    expect(etag, isNotNull);
    expect(first.headers['cache-control'], 'no-cache');

    final again = await get(
      'main.dart.js',
      headers: {'accept-encoding': 'gzip', 'if-none-match': etag!},
    );
    expect(again.statusCode, 304);
    expect(await read(again), isEmpty);
  });

  test('the gzip and plain variants do not share an ETag', () async {
    final plain = await get('main.dart.js');
    final zipped = await get(
      'main.dart.js',
      headers: {'accept-encoding': 'gzip'},
    );
    expect(plain.headers['etag'], isNot(zipped.headers['etag']));
  });

  test('a service worker left by an earlier build is told to remove itself', () async {
    // Even when the build still contains Flutter's own worker.
    await File('${tmp.path}/flutter_service_worker.js')
        .writeAsString('self.addEventListener("fetch", () => {}); // caches the app');
    final res = await get('flutter_service_worker.js');
    expect(res.statusCode, 200);
    expect(res.headers['content-type'], startsWith('text/javascript'));
    expect(res.headers['cache-control'], contains('no-store'));
    final body = utf8.decode(await read(res));
    expect(body, contains('registration.unregister()'));
    expect(body, contains('caches.delete'));
    expect(body, contains('navigate'));
    expect(body, isNot(contains('"fetch"')), reason: 'it must not intercept requests');
  });

  test('unknown deep links fall back to index.html', () async {
    final res = await get('library/albums/whatever');
    expect(res.statusCode, 200);
    expect(utf8.decode(await read(res)), contains('<html>hi</html>'));
  });

  test('missing build reports 503 rather than a blank 404', () async {
    final empty = await Directory.systemTemp.createTemp('ypm-empty');
    addTearDown(() => empty.delete(recursive: true));
    final res = await serveWebAsset(
      Request('GET', Uri.parse('http://localhost/main.dart.js')),
      empty.path,
    );
    expect(res.statusCode, 503);
  });

  test('cannot read a file outside the web root', () async {
    // Utf8 percent-encoded dots survive into the handler as `..` on some
    // clients; whether that ends in a 403 or the index.html fallback doesn't
    // matter, as long as the bytes outside the root never come back.
    final secret = File('${tmp.parent.path}/ypm-secret-${tmp.path.hashCode}.txt');
    await secret.writeAsString('TOP-SECRET');
    addTearDown(() => secret.delete());

    final res = await get('%2e%2e/${secret.uri.pathSegments.last}');
    final body = utf8.decode(await read(res), allowMalformed: true);
    expect(body, isNot(contains('TOP-SECRET')));
  });
}
