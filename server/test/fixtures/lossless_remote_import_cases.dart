// Executable offline transport regression cases. No external servers, auth
// secrets, media executable or global network configuration are required.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:ypm_server/net/public_url.dart';
import 'package:ypm_server/services/lossless_remote_import_service.dart';
import 'package:ypm_server/services/media_service.dart';

void _check(bool ok, String label) {
  if (!ok) throw StateError(label);
}

Future<String> _rejected(Future<Object?> action) async {
  try {
    await action;
  } on LosslessRemoteImportError catch (e) {
    _check(!e.toString().contains('fixture-secret'), 'redacted error');
    return e.code;
  }
  throw StateError('unsafe input was accepted');
}

Future<void> runRemoteImportCases({void Function(String)? progress}) async {
  final old = PublicUrlGuard.testAllowLoopback;
  PublicUrlGuard.testAllowLoopback = true;
  final a = await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      b = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final bytes = Uint8List.fromList(List<int>.generate(65536, (i) => i % 211));
  final tmp = await Directory.systemTemp.createTemp('wm_import_');
  final aBase = Uri.parse('http://127.0.0.1:${a.port}/'),
      bBase = Uri.parse('http://127.0.0.1:${b.port}/');
  var mode = 'normal', tag = '"stable-1"', allow = true, allowRedirect = true;
  var heads = 0, gets = 0, resolves = 0, crossLeaks = false, originAuth = false;
  var receivedIfMatch = '', receivedRange = '';
  Completer<void>? started, release;
  final pending = <Future<void>>[];
  void serve(HttpServer server, bool second) {
    server.listen((req) {
      final f = () async {
        final r = req.response;
        final h = req.headers;
        if (second) {
          crossLeaks |= [
            'x-provider-key',
            'authorization',
            'cookie',
            'referer',
          ].any((k) => h.value(k) != null);
        } else {
          originAuth |= h.value('x-provider-key') == 'fixture-secret';
        }
        if (req.uri.path == '/redirect') {
          r.statusCode = 302;
          r.headers.set('location', bBase.resolve('song.flac'));
          await r.close();
          return;
        }
        final head = req.method == 'HEAD';
        head ? heads++ : gets++;
        if (!head) {
          receivedIfMatch = h.value('if-match') ?? '';
          receivedRange = h.value('range') ?? '';
        }
        r.statusCode = (mode == 'partial' && !head) ? 206 : 200;
        r.headers.set(
          'content-type',
          mode == 'playlist' ? 'application/vnd.apple.mpegurl' : 'audio/flac',
        );
        if (mode != 'no-tag')
          r.headers.set('etag', mode == 'weak' ? 'W/"weak"' : tag);
        if (mode == 'encoding') r.headers.set('content-encoding', 'gzip');
        if (mode == 'range') r.headers.set('content-range', 'bytes 0-12/44');
        if (mode == 'live') r.headers.set('icy-metaint', '10');
        if (mode != 'unknown') r.contentLength = bytes.length;
        if (head) {
          await r.close();
          return;
        }
        if (mode == 'stall') {
          r.add(bytes.sublist(0, 64));
          await r.flush();
          started?.complete();
          await release?.future;
          try {
            r.add(bytes.sublist(64));
          } catch (_) {}
        } else {
          r.add(bytes);
        }
        await r.close();
      }().catchError((Object _) {});
      pending.add(f);
    });
  }

  serve(a, false);
  serve(b, true);
  UrlOrigin origin([String path = 'song.flac']) => UrlOrigin(
    aBase.resolve(path),
    'flac',
    headers: {
      'X-Provider-Key': 'fixture-secret',
      'Cookie': 'test-cookie',
      'Referer': 'https://fixture.invalid/private',
      'Authorization': 'test-only',
      'Range': 'bytes=3-5',
    },
    allowRedirect: (u) =>
        allow &&
        (u.origin == aBase.origin ||
            (allowRedirect && u.origin == bBase.origin)),
  );
  Future<LosslessRemoteInput> open([
    String path = 'song.flac',
    Future<void>? cancelled,
  ]) {
    final o = origin(path);
    return LosslessRemoteInput.open(
      o,
      maxBytes: bytes.length,
      resolve: () async {
        resolves++;
        return allow ? origin(path) : null;
      },
      cancelled: cancelled,
    );
  }

  DateTime end() => DateTime.now().add(const Duration(seconds: 15));
  try {
    // Untrusted browser/network fields cannot choose a destination or produce a
    // ranged import. A complete regular file is the stage's only output.
    progress?.call('opening finite object');
    final plain = await open();
    _check(
      await plain.isCurrent() && resolves >= 2 && heads == 1,
      'reauth on cache hit without extra HEAD',
    );
    final file = await plain.stage(tmp, bytes.length, end());
    final copy = await file.readAsBytes();
    _check(
      copy.length == bytes.length &&
          List.generate(
            copy.length,
            (i) => copy[i] == bytes[i],
          ).every((v) => v),
      'full byte-for-byte stage',
    );
    _check(
      receivedRange.isEmpty && receivedIfMatch == tag && originAuth,
      'If-Match only, not Range',
    );
    _check(
      RegExp(r'^[0-9a-f]{64}$').hasMatch(plain.identity),
      'opaque scoped identity',
    );
    await file.parent.delete(recursive: true);

    progress?.call('redirect binding');
    final redirected = await open('redirect');
    final rfile = await redirected.stage(tmp, bytes.length, end());
    _check(
      !crossLeaks,
      'cross-origin redirect stripped even nonstandard credentials',
    );
    await rfile.parent.delete(recursive: true);
    allowRedirect = false;
    _check(
      await _rejected(open('redirect')) == 'target',
      'redirect grant rejected',
    );
    allowRedirect = true;

    progress?.call('credential rotation');
    final headers = {'X-Key': 'version-one'};
    final mutable = UrlOrigin(
      aBase.resolve('song.flac'),
      'flac',
      headers: headers,
      allowRedirect: (u) => u.origin == aBase.origin,
    );
    final grant = await LosslessRemoteInput.open(
      mutable,
      maxBytes: bytes.length,
      resolve: () async => mutable,
    );
    headers['X-Key'] = 'version-two';
    _check(
      !await grant.isCurrent(),
      'rotated credential scope invalidates existing handle',
    );
    await _rejected(grant.stage(tmp, bytes.length, end()));

    progress?.call('version and revocation');
    final initial = await open();
    tag = '"stable-2"';
    await _rejected(initial.stage(tmp, bytes.length, end()));
    final newer = await open();
    _check(
      initial.identity != newer.identity,
      'same length, different version changes cache identity',
    );
    allow = false;
    _check(
      !await newer.isCurrent(),
      'grant revoked despite one second HEAD reuse',
    );
    await _rejected(newer.stage(tmp, bytes.length, end()));
    allow = true;

    progress?.call('non-finite and unsafe responses');
    for (final m in [
      'weak',
      'no-tag',
      'unknown',
      'encoding',
      'range',
      'live',
      'playlist',
    ]) {
      mode = m;
      final before = gets;
      await _rejected(open());
      _check(before == gets, 'probe never downloads invalid object: $m');
    }
    mode = 'normal';
    final good = await open();
    mode = 'partial';
    await _rejected(good.stage(tmp, bytes.length, end()));
    mode = 'normal';
    await _rejected(good.stage(tmp, bytes.length - 1, end()));
    _check(await tmp.list().isEmpty, 'failure cleaned partial private files');

    final fallback = UrlOrigin(aBase.resolve('song.flac'), 'flac');
    final before = heads;
    await _rejected(
      LosslessRemoteInput.open(
        fallback,
        maxBytes: bytes.length,
        resolve: () async => fallback,
      ),
    );
    _check(heads == before, 'unscoped URL cannot be imported');

    progress?.call('explicit cancellation');
    final cancel = Completer<void>();
    final stopping = await open('song.flac', cancel.future);
    mode = 'stall';
    started = Completer<void>();
    release = Completer<void>();
    final result = _rejected(stopping.stage(tmp, bytes.length, end()));
    await started.future.timeout(const Duration(seconds: 10));
    cancel.complete();
    await result.timeout(const Duration(seconds: 5));
    release.complete();
    _check(
      await tmp.list().isEmpty,
      'cancelled transfer leaves no partial file',
    );

    progress?.call('absolute deadline');
    // Deadline cancellation also interrupts a server which never sends EOF.
    mode = 'normal';
    final timed = await open();
    mode = 'stall';
    started = Completer<void>();
    release = Completer<void>();
    await _rejected(
      timed.stage(
        tmp,
        bytes.length,
        DateTime.now().add(const Duration(milliseconds: 350)),
      ),
    ).timeout(const Duration(seconds: 5));
    release.complete();
    _check(await tmp.list().isEmpty, 'deadline removes partial staging file');
  } finally {
    if (release != null && !release.isCompleted) release.complete();
    progress?.call('closing fixture sockets');
    await a.close(force: true);
    await b.close(force: true);
    PublicUrlGuard.testAllowLoopback = old;
    // A fixture response.close future can remain pending after the client has
    // deliberately torn down an incomplete response. Both listening sockets
    // and all their connections are already force-closed above.
    await Future.wait(pending)
        .timeout(const Duration(seconds: 2), onTimeout: () => <void>[]);
    await tmp.delete(recursive: true);
  }
}

Future<void> main() async {
  await runRemoteImportCases(progress: stdout.writeln)
      .timeout(const Duration(seconds: 75));
  stdout.writeln(
    'PASS: finite remote import, validators, grants, redirects, byte bounds, cleanup/cancellation',
  );
}
