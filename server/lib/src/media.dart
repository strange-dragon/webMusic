// The two media gates: audio and pictures.
//
// The browser never learns a real media URL. `<audio src>` points at
// /api/stream/<source>/<id> and every cover goes through /api/img or
// /api/library/cover. That single hop solves four problems at once:
//
//   * auth — the audio element sends the same-origin session cookie, so a track
//     URL cannot be pulled off the page and used by anyone else;
//   * headers — remote streams very often need a Referer or User-Agent that a
//     browser will not let JavaScript set, and the server can just set them;
//   * Range — seeking works because `Range:` is forwarded and the 206 response
//     is passed back untouched, on files and on remote URLs alike;
//   * canvas taint — CanvasKit refuses to read pixels of a cross-origin image,
//     and album colours are sampled from the cover, so covers must be same
//     origin. Proxying them makes that automatic.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'config.dart';
import '../net/public_url.dart';

/// Where a track really lives.
sealed class Origin {
  const Origin(this.type);

  /// `Stream.type` — 'mp3', 'flac', 'm4a'… Drives the Content-Type.
  final String type;
}

/// A file on this machine, served straight off disk.
class FileOrigin extends Origin {
  const FileOrigin(this.file, super.type);
  final File file;
}

/// A URL somewhere else, fetched by the server on the browser's behalf.
class UrlOrigin extends Origin {
  const UrlOrigin(
    this.url,
    super.type, {
    this.headers = const {},
    this.allowRedirect,
  });
  final Uri url;
  final Map<String, String> headers;
  final bool Function(Uri target)? allowRedirect;
}

/// Turns `source + id` into something fetchable, or null when the track is
/// gone. Implemented by the library (local files) and the plugin host (remote
/// streams) and handed to [MediaRoutes] at boot.
typedef OriginResolver =
    Future<Origin?> Function(int userId, String source, String id, String quality);

class MediaRoutes {
  MediaRoutes({required this.config, required this.resolve});

  final ServerConfig config;
  final OriginResolver resolve;

  /// Largest image the proxy will hold on to, so one odd URL can't fill the disk.
  static const _maxImageBytes = 12 << 20;

  void install(Router router, ApiRouter api) {
    // `<id|.*>` because a local track id is an absolute path: the client
    // percent-encodes it into one segment, but a hand-written URL may not.
    router.get(
      '/api/stream/<source>/<id|.*>',
      api.authed((req, user) async {
        return _stream(
          req,
          user.id,
          req.params['source'] ?? '',
          _routeId(req),
          req.url.queryParameters['q'] ?? '',
        );
      }),
    );

    router.get(
      '/api/img',
      api.authed((req, user) async {
        final url = req.url.queryParameters['u'] ?? '';
        final w = int.tryParse(req.url.queryParameters['w'] ?? '') ?? 0;
        if (url.isEmpty) return jsonError(400, '缺少图片地址');
        return _image(url, w);
      }),
    );
  }

  // ── audio ──

  /// The track id, decoded. `req.params` keeps the percent-encoding (a local
  /// id is an escaped absolute path), while the path segments are already
  /// decoded, so the id is rebuilt from them.
  static String _routeId(Request req) {
    final segments = req.url.pathSegments;
    if (segments.length <= 3) return '';
    return segments.skip(3).join('/');
  }

  Future<Response> _stream(
    Request req,
    int userId,
    String source,
    String id,
    String quality,
  ) async {
    // A local track id is a path; one that lost its leading slash came from a
    // hand-typed URL rather than the client.
    if (source == 'local' && id.isNotEmpty && !id.startsWith('/')) {
      id = '/$id';
    }
    final Origin? origin;
    try {
      origin = await resolve(userId, source, id, quality);
    } catch (e) {
      return jsonError(502, '取流失败：$e');
    }
    if (origin == null) return jsonError(404, '找不到这首歌的音源');

    switch (origin) {
      case FileOrigin(:final file, :final type):
        if (!file.existsSync()) return jsonError(410, '文件已不存在');
        return _fileRange(req, file, _mime(type, file.path));
      case UrlOrigin(
        :final url,
        :final type,
        :final headers,
        :final allowRedirect,
      ):
        return _proxied(
          req, url, _mime(type, url.path), headers,
          allowRedirect: allowRedirect,
        );
    }
  }

  // ── pictures ──

  /// Proxies and disk-caches a remote image. [width] is a hint for the hosts
  /// that can resize server-side; everywhere else it is ignored.
  Future<Response> _image(String raw, int width) async {
    final parsed = Uri.tryParse(raw);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        parsed.userInfo.isNotEmpty) {
      return jsonError(400, '只支持不带账号信息的 http(s) 图片地址');
    }
    final target = _resized(parsed, width);
    if (!await PublicUrlGuard.allows(target)) {
      return jsonError(403, '图片地址不能指向本机、内网或保留地址');
    }
    final key = sha1.convert(utf8.encode(target.toString())).toString();
    final cached = File(
      '${config.imageCacheDir}/${key.substring(0, 2)}/$key',
    );
    if (await cached.exists()) {
      return _immutable(cached, await _typeOf(cached));
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 15);
    PublicUrlGuard.configurePinnedConnections(client);
    try {
      var current = target;
      HttpClientResponse? response;
      for (var redirects = 0; redirects <= 5; redirects++) {
        if (!await PublicUrlGuard.allows(current)) {
          return jsonError(403, '图片重定向目标不能指向本机或内网');
        }
        final request = await client.getUrl(current);
        request.followRedirects = false;
        request.headers.set(
          'user-agent',
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/124.0 Safari/537.36',
        );
        request.headers.set('referer', '${current.scheme}://${current.host}/');
        response = await request.close();
        final peer = response.connectionInfo?.remoteAddress;
        if (peer == null || !PublicUrlGuard.isPublicAddress(peer)) {
          await response.drain<void>();
          return jsonError(403, '图片源实际连接到非公网地址');
        }
        if (!response.isRedirect) break;
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          return jsonError(502, '图片源重定向缺少目标地址');
        }
        if (redirects == 5) return jsonError(502, '图片重定向次数过多');
        current = current.resolve(location);
      }
      final res = response;
      if (res == null) return jsonError(502, '图片源没有响应');
      if (res.statusCode >= 400) {
        await res.drain<void>();
        return jsonError(502, '图片源返回 ${res.statusCode}');
      }
      final bytes = await _collect(res, _maxImageBytes);
      final type = res.headers.contentType?.mimeType ??
          _typeFromPath(current.path) ?? 'image/jpeg';
      await cached.parent.create(recursive: true);
      final tmp = File('${cached.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(cached.path);
      await File('${cached.path}.type').writeAsString(type, flush: true);
      return Response.ok(bytes, headers: {
        'content-type': type,
        'content-length': '${bytes.length}',
        'cache-control': 'public, max-age=31536000, immutable',
      });
    } on SocketException catch (e) {
      return jsonError(502, '取图失败：${e.message}');
    } on TimeoutException {
      return jsonError(504, '取图超时');
    } finally {
      client.close(force: true);
    }
  }

  /// Some hosts (NetEase, QQ) take a size parameter and send far fewer bytes
  /// for a 300px cover than for the 3000px one.
  Uri _resized(Uri uri, int width) {
    if (width <= 0) return uri;
    final host = uri.host;
    if (host.endsWith('music.126.net') || host.endsWith('y.qq.com')) {
      return uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          'param': '${width}y$width',
        },
      );
    }
    return uri;
  }

  Future<String> _typeOf(File file) async {
    final side = File('${file.path}.type');
    try {
      if (await side.exists()) return (await side.readAsString()).trim();
    } catch (_) {}
    return _typeFromPath(file.path) ?? 'image/jpeg';
  }

  static String? _typeFromPath(String path) {
    final ext = path.toLowerCase();
    if (ext.endsWith('.png')) return 'image/png';
    if (ext.endsWith('.webp')) return 'image/webp';
    if (ext.endsWith('.gif')) return 'image/gif';
    if (ext.endsWith('.bmp')) return 'image/bmp';
    if (ext.endsWith('.svg')) return 'image/svg+xml';
    if (ext.endsWith('.jpg') || ext.endsWith('.jpeg')) return 'image/jpeg';
    return null;
  }

  // ── responses ──

  /// Serves [file], honouring `Range` so the browser can seek without pulling
  /// the whole track.
  Future<Response> _fileRange(
    Request req,
    File file,
    String contentType, {
    Map<String, String>? extra,
  }) async {
    final total = await file.length();
    final modified = await file.lastModified();
    final etag = '"${total.toRadixString(16)}-'
        '${modified.millisecondsSinceEpoch.toRadixString(16)}"';
    final base = {
      'content-type': contentType,
      'accept-ranges': 'bytes',
      'etag': etag,
      'cache-control': 'private, max-age=0, must-revalidate',
      'last-modified': HttpDate.format(modified),
      ...?extra,
    };
    if (req.headers['if-none-match'] == etag) {
      return Response.notModified(headers: base);
    }

    final range = req.headers['range'];
    final parsed = range == null ? null : _parseRange(range, total);
    if (range != null && parsed == null) {
      return Response(
        416,
        headers: {...base, 'content-range': 'bytes */$total'},
      );
    }
    if (parsed == null) {
      if (req.method == 'HEAD') {
        return Response.ok(null, headers: {...base, 'content-length': '$total'});
      }
      return Response.ok(
        file.openRead(),
        headers: {...base, 'content-length': '$total'},
      );
    }
    final (start, end) = parsed;
    return Response(
      206,
      body: req.method == 'HEAD' ? null : file.openRead(start, end + 1),
      headers: {
        ...base,
        'content-range': 'bytes $start-$end/$total',
        'content-length': '${end - start + 1}',
      },
    );
  }

  /// Fetches [url] and hands the body straight back, `Range` and all.
  Future<Response> _proxied(
    Request req,
    Uri url,
    String contentType,
    Map<String, String> headers, {
    bool Function(Uri target)? allowRedirect,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..idleTimeout = const Duration(seconds: 30);
    var closed = false;
    try {
      var current = url;
      var forwarded = Map<String, String>.from(headers);
      HttpClientResponse? response;
      for (var redirects = 0; redirects <= 5; redirects++) {
        final request = await client.getUrl(current);
        request.followRedirects = false;
        forwarded.forEach(request.headers.set);
        final range = req.headers['range'];
        if (range != null) request.headers.set('range', range);
        request.headers.set('accept', '*/*');
        response = await request.close();
        if (!response.isRedirect) break;
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty || redirects == 5) {
          client.close(force: true);
          closed = true;
          return jsonError(502, '音源重定向无效或次数过多');
        }
        final next = current.resolve(location);
        if ((next.scheme != 'http' && next.scheme != 'https') ||
            next.host.isEmpty || next.userInfo.isNotEmpty ||
            (allowRedirect != null && !allowRedirect(next))) {
          client.close(force: true);
          closed = true;
          return jsonError(403, '音源重定向目标不在插件网络权限内');
        }
        if (current.scheme != next.scheme || current.host != next.host ||
            current.port != next.port) {
          forwarded = {
            for (final e in forwarded.entries)
              if (!const {'authorization', 'cookie', 'proxy-authorization'}
                  .contains(e.key.toLowerCase())) e.key: e.value,
          };
        }
        current = next;
      }
      final res = response;
      if (res == null) {
        client.close(force: true);
        closed = true;
        return jsonError(502, '音源没有响应');
      }
      final length = res.headers.value('content-length');
      final responseHeaders = <String, String>{
        'content-type': res.headers.contentType?.toString() ?? contentType,
        'accept-ranges': res.headers.value('accept-ranges') ?? 'bytes',
        'cache-control': 'private, max-age=0, no-store',
        if (length != null) 'content-length': length,
        if (res.headers.value('content-range') case final r?) 'content-range': r,
      };
      if (res.statusCode >= 400) {
        unawaited(res.drain<void>().catchError((_) {}));
        client.close();
        closed = true;
        return jsonError(502, '音源返回 ${res.statusCode}');
      }
      if (req.method == 'HEAD') {
        unawaited(res.drain<void>().catchError((_) {}));
        client.close();
        closed = true;
        return Response(res.statusCode, headers: responseHeaders);
      }
      Stream<List<int>> body() async* {
        try { yield* res; } finally { client.close(force: true); }
      }
      return Response(res.statusCode, body: body(), headers: responseHeaders);
    } catch (e) {
      if (!closed) client.close(force: true);
      return jsonError(502, '取流失败：$e');
    }
  }

  Response _immutable(File file, String contentType) => Response.ok(
    file.openRead(),
    headers: {
      'content-type': contentType,
      'content-length': '${file.lengthSync()}',
      'cache-control': 'public, max-age=31536000, immutable',
    },
  );

  /// Serves a file the caller has already decided is allowed, with the long
  /// cache headers that suit an album cover.
  Future<Response> serveFile(
    Request req,
    File file, {
    required String contentType,
  }) => _fileRange(req, file, contentType);

  static (int, int)? _parseRange(String header, int total) {
    final m = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
    if (m == null) return null;
    final rawStart = m[1] ?? '', rawEnd = m[2] ?? '';
    if (rawStart.isEmpty && rawEnd.isEmpty) return null;
    if (rawStart.isEmpty) {
      // "bytes=-500" — the last 500 bytes.
      final n = int.tryParse(rawEnd);
      if (n == null || n <= 0) return null;
      final start = (total - n).clamp(0, total);
      return (start, total - 1);
    }
    final start = int.tryParse(rawStart);
    if (start == null || start >= total) return null;
    final end = rawEnd.isEmpty
        ? total - 1
        : (int.tryParse(rawEnd) ?? total - 1).clamp(start, total - 1);
    return (start, end);
  }

  static Future<List<int>> _collect(Stream<List<int>> s, int cap) async {
    final out = BytesBuilder(copy: false);
    await for (final chunk in s) {
      out.add(chunk);
      if (out.length > cap) break;
    }
    return out.takeBytes();
  }

  static String _mime(String type, String path) => switch (type) {
    'mp3' => 'audio/mpeg',
    'flac' => 'audio/flac',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'ogg' => 'audio/ogg',
    'opus' => 'audio/ogg',
    'wav' => 'audio/wav',
    'aiff' || 'aif' => 'audio/aiff',
    'ape' => 'audio/x-ape',
    _ => _guessFromPath(path),
  };

  static String _guessFromPath(String path) {
    final ext = path.toLowerCase();
    if (ext.endsWith('.flac')) return 'audio/flac';
    if (ext.endsWith('.m4a') || ext.endsWith('.mp4')) return 'audio/mp4';
    if (ext.endsWith('.ogg') || ext.endsWith('.opus')) return 'audio/ogg';
    if (ext.endsWith('.wav')) return 'audio/wav';
    if (ext.endsWith('.aac')) return 'audio/aac';
    if (ext.endsWith('.ape')) return 'audio/x-ape';
    return 'audio/mpeg';
  }
}
