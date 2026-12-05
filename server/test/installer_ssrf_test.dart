import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:path/path.dart' as p;
import 'package:ypm_server/plugin/installer.dart';
import 'package:ypm_server/net/public_url.dart';

/// Local static file server: path → content. Records the paths requested.
Future<({HttpServer server, List<String> hits})> _serve(
  Map<String, List<int>> files,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final hits = <String>[];
  server.listen((req) async {
    final path = Uri.decodeFull(req.uri.path);
    hits.add(path);
    final body = files[path];
    if (body == null) {
      req.response.statusCode = 404;
    } else {
      req.response.add(body);
    }
    await req.response.close();
  });
  return (server: server, hits: hits);
}

void main() {
  HttpOverrides.global = null;

  late Directory tmp;
  late String root;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('ypm_installer_ssrf_');
    root = p.join(tmp.path, 'a', 'b', 'plugins');
    await Directory(root).create(recursive: true);
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  test('installer rejects localhost/127.0.0.1 via PublicUrlGuard', () async {
    PublicUrlGuard.testAllowLoopback = false;
    final h = await _serve({
      '/p/plugin.json': utf8.encode('{"id":"x","name":"X"}'),
      '/p/index.js': utf8.encode('export function search() {}'),
    });
    try {
      await fetchPlugin(
        'http://127.0.0.1:${h.server.port}/p/plugin.json',
        pluginsRoot: root,
      );
      fail('expected InstallError');
    } on InstallError catch (e) {
      expect(e.message, contains('localhost'));
    }
    await h.server.close(force: true);
  });

  test('installer accepts localhost when test flag enabled', () async {
    PublicUrlGuard.testAllowLoopback = true;
    final h = await _serve({
      '/p/plugin.json': utf8.encode('{"id":"x","name":"X"}'),
      '/p/index.js': utf8.encode('export function search() {}'),
    });
    final pkg = await fetchPlugin(
      'http://127.0.0.1:${h.server.port}/p/plugin.json',
      pluginsRoot: root,
    );
    expect(pkg.manifest.id, 'x');
    await h.server.close(force: true);
  });

  test('installer rejects link-local 169.254.x.x', () async {
    // We can't easily bind to link-local in the test; instead assert PublicUrlGuard
    // rejects it directly (the same guard the installer will use).
    expect(await PublicUrlGuard.allows(Uri.parse('http://169.254.169.254/p.json')),
        isFalse);
  });

  test('installer accepts public GitHub api.github.com (real public)', () async {
    // This test verifies the guard allows real public hosts. We don't hit GitHub in
    // CI; we just check the guard logic accepts a known public IP.
    expect(await PublicUrlGuard.allows(Uri.parse('https://1.1.1.1')),
        isTrue);
  });

  test('installer rejects http://internal.service:8080 (non-public)', () async {
    expect(await PublicUrlGuard.allows(Uri.parse('http://internal.service:8080')),
        isFalse);
  });
}
