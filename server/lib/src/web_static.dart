// Serving the Flutter Web build.
//
// Two details decide how the app feels over a NAS link:
//
//  * The bundle is ~15 MB uncompressed (main.dart.js 7.6 MB + canvaskit.wasm
//    7.3 MB), and it used to be sent as-is. Everything compressible is gzipped
//    on the fly; that alone takes the first load down to about 5 MB.
//  * Flutter's filenames carry no content hash. Marking them
//    `immutable, max-age=31536000` therefore pins old code in every browser
//    that has visited once — an upgrade looks like "nothing happened" until the
//    user force-reloads. Each file gets an ETag and `cache-control: no-cache`
//    instead: repeat visits cost one 304 and zero bytes, and a rebuilt file
//    takes effect immediately because its size/mtime changed.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';

/// Types worth compressing. Anything already compressed (png, woff2, audio,
/// zip) is passed through: gzipping it costs CPU and makes it bigger.
bool compressible(String path) {
  switch (p.extension(path).toLowerCase()) {
    case '.html':
    case '.htm':
    case '.js':
    case '.mjs':
    case '.json':
    case '.css':
    case '.svg':
    case '.wasm':
    case '.map':
    case '.txt':
    case '.xml':
    // TrueType/OpenType carry uncompressed glyph outlines; a weight drops from
    // 121 KB to 43 KB. WOFF2 is already compressed and stays untouched.
    case '.ttf':
    case '.otf':
      return true;
    default:
      return false;
  }
}

/// Whether the client accepts gzip. `gzip;q=0` means it explicitly does not.
bool wantsGzip(String? acceptEncoding) {
  if (acceptEncoding == null || acceptEncoding.isEmpty) return false;
  for (final part in acceptEncoding.split(',')) {
    final bits = part.trim().split(';');
    final name = bits.first.trim().toLowerCase();
    if (name != 'gzip' && name != '*') continue;
    for (final param in bits.skip(1)) {
      final kv = param.trim().split('=');
      if (kv.length == 2 && kv.first.trim() == 'q') {
        final q = double.tryParse(kv.last.trim());
        if (q != null && q <= 0) return false;
      }
    }
    return true;
  }
  return false;
}

String contentTypeFor(String path) {
  switch (p.extension(path).toLowerCase()) {
    case '.html':
      return 'text/html; charset=utf-8';
    case '.js':
    case '.mjs':
      return 'application/javascript; charset=utf-8';
    case '.json':
      return 'application/json; charset=utf-8';
    case '.css':
      return 'text/css; charset=utf-8';
    case '.wasm':
      return 'application/wasm';
    case '.png':
      return 'image/png';
    case '.jpg':
    case '.jpeg':
      return 'image/jpeg';
    case '.webp':
      return 'image/webp';
    case '.svg':
      return 'image/svg+xml';
    case '.ico':
      return 'image/x-icon';
    case '.woff2':
      return 'font/woff2';
    case '.woff':
      return 'font/woff';
    case '.ttf':
      return 'font/ttf';
    case '.otf':
      return 'font/otf';
    case '.mp3':
      return 'audio/mpeg';
    case '.flac':
      return 'audio/flac';
    case '.m4a':
      return 'audio/mp4';
    case '.ogg':
    case '.opus':
      return 'audio/ogg';
    default:
      return 'application/octet-stream';
  }
}

/// The address earlier builds registered a service worker under.
const _legacyServiceWorker = 'flutter_service_worker.js';

/// This app no longer uses a service worker, but browsers that registered one
/// from an earlier build keep it, and it keeps answering with its cached copy of
/// the old app: the page is never fetched again, so the code in index.html that
/// removes the worker never runs and an upgrade looks like "nothing happened".
/// A browser re-reads the worker's script from its address (bypassing the HTTP
/// cache), so answering there with a worker that removes itself and the caches
/// it owned, and reloads the open tabs, repairs those browsers without the user
/// clearing anything.
const _selfRemovingServiceWorker = '''
// Intentionally empty of caching: this worker only removes itself.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) await caches.delete(key);
    await self.registration.unregister();
    const tabs = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const tab of tabs) tab.navigate(tab.url);
  })());
});
''';

/// Serves [req] from the built web client in [root]. Unknown paths fall back to
/// index.html so the client's own router handles deep links.
Future<Response> serveWebAsset(Request req, String root) async {
  final rel = req.url.path.isEmpty ? 'index.html' : req.url.path;
  if (rel == _legacyServiceWorker) {
    return Response.ok(
      _selfRemovingServiceWorker,
      headers: {
        'content-type': 'text/javascript; charset=utf-8',
        'cache-control': 'no-cache, no-store, max-age=0',
      },
    );
  }
  var file = File(p.join(root, p.normalize(rel)));
  if (!p.isWithin(root, file.path)) {
    return _text({'error': 'forbidden'}, 403);
  }
  if (!file.existsSync() || FileSystemEntity.isDirectorySync(file.path)) {
    final fallback = File(p.join(root, 'index.html'));
    if (!fallback.existsSync()) {
      return _text({'error': 'web_client_not_built'}, 503);
    }
    file = fallback;
  }

  final type = contentTypeFor(file.path);
  final stat = await file.stat();
  final zipped =
      compressible(file.path) && wantsGzip(req.headers['accept-encoding']);
  // Encoding is part of the identity: a gzip and a plain copy of the same file
  // must not share an ETag, or a cache that honours the weak match would hand
  // the wrong body to the next request.
  final etag =
      '"${stat.size.toRadixString(16)}-'
      '${stat.modified.millisecondsSinceEpoch.toRadixString(16)}'
      '${zipped ? '-gz' : ''}"';

  final headers = <String, String>{
    'content-type': type,
    'cache-control': 'no-cache',
    'etag': etag,
    'vary': 'accept-encoding',
    if (type.startsWith('application/wasm'))
      'cross-origin-embedder-policy': 'require-corp',
  };

  if (req.headers['if-none-match'] == etag) {
    return Response.notModified(headers: headers);
  }
  if (!zipped) {
    return Response.ok(
      file.openRead(),
      headers: {...headers, 'content-length': '${stat.size}'},
    );
  }
  // Streamed, so a 7 MB bundle never lands in memory in one piece and the
  // response starts as soon as the first block is encoded.
  return Response.ok(
    file.openRead().transform(gzip.encoder),
    headers: {...headers, 'content-encoding': 'gzip'},
  );
}

Response _text(Object body, int status) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json; charset=utf-8'},
);
