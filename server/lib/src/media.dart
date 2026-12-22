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
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'api.dart';
import 'config.dart';
import '../net/public_url.dart';
import '../services/image_cache_service.dart';

export '../services/media_service.dart'
    show Origin, FileOrigin, UrlOrigin, OriginResolver;
import '../services/media_service.dart';
import '../services/lossless_media_service.dart';
import '../services/lossless_local_input.dart';
import '../services/lossless_remote_import_service.dart';

class MediaRoutes {
  MediaRoutes({
    required this.config,
    required OriginResolver resolve,
    LosslessMediaService? lossless,
  }) : service = MediaService(resolveOrigin: resolve),
       lossless =
           lossless ??
           LosslessMediaService(
             cacheDirectory: Directory(config.privatePlaybackCacheDir),
           ),
       imageCache = ImageCacheService(cacheDirectory: config.imageCacheDir);

  final ServerConfig config;
  final MediaService service;
  final LosslessMediaService lossless;
  final ImageCacheService imageCache;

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
          () => api.auth.userFor(req)?.id == user.id,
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
    bool Function() sessionValid,
  ) async {
    // A local track id is a path; one that lost its leading slash came from a
    // hand-typed URL rather than the client.
    if (source == 'local' && id.isNotEmpty && !id.startsWith('/')) {
      id = '/$id';
    }
    final Origin? origin;
    try {
      origin = await service.resolve(userId, source, id, quality);
    } catch (e) {
      if (req.url.queryParameters.containsKey('compat'))
        return jsonError(
          502,
          'Media source unavailable',
          code: 'lossless_source_unavailable',
        );
      return jsonError(502, '取流失败：$e');
    }
    if (origin == null) return jsonError(404, '找不到这首歌的音源');

    if (req.url.queryParameters.containsKey('compat')) {
      if (req.url.queryParameters['compat'] != 'lossless')
        return jsonError(
          400,
          'Unknown compatibility mode',
          code: 'invalid_compat',
        );
      return _lossless(req, userId, source, id, quality, origin, sessionValid);
    }
    switch (origin) {
      case FileOrigin(:final file, :final type):
        if (!file.existsSync()) return jsonError(410, '文件已不存在');
        final mime = service.contentType(type, file.path);
        return _fileRange(
          req,
          file,
          mime,
          extra: mime.startsWith('audio/')
              ? const {'x-webmusic-compatibility': 'lossless'}
              : null,
        );
      case UrlOrigin(
        :final url,
        :final type,
        :final headers,
        :final allowRedirect,
      ):
        return _proxied(
          req,
          url,
          service.contentType(type, url.path),
          headers,
          allowRedirect: allowRedirect,
        );
    }
  }

  Future<Response> _lossless(
    Request req,
    int userId,
    String source,
    String id,
    String quality,
    Origin origin,
    bool Function() sessionValid,
  ) async {
    LosslessLocalInput? local;
    try {
      final profiles = LosslessMediaService.parseProfiles(
        req.url.queryParameters['profiles'],
      );
      Future<Origin?> resolve() async =>
          sessionValid() ? service.resolve(userId, source, id, quality) : null;
      late LosslessStage stage;
      late Future<bool> Function() authorized;
      late String identity;
      switch (origin) {
        case FileOrigin(:final file):
          // The library's ordinary read policy also covers cover art. Only
          // configured music roots, never the cover cache, enter a decoder.
          Future<String?> canonical(FileOrigin input) async {
            final path = await input.file.resolveSymbolicLinks();
            if (ServerConfig.isPrivatePlaybackPath(path)) return null;
            if (source == 'local') {
              final cover = Directory(config.coverCacheDir);
              if (await cover.exists() &&
                  p.isWithin(await cover.resolveSymbolicLinks(), path))
                return null;
              for (final root in config.musicDirs) {
                try {
                  final realRoot = await Directory(root).resolveSymbolicLinks();
                  if (p.isWithin(realRoot, path)) return path;
                } on FileSystemException {
                  continue;
                }
              }
              return null;
            }
            // Plugin file resolvers already return an absolute, authorized,
            // canonical path. Do not follow a substituted symlink afterwards.
            return p.normalize(input.file.absolute.path) == path ? path : null;
          }
          if (!service
              .contentType(origin.type, file.path)
              .startsWith('audio/')) {
            throw const LosslessMediaError('lossless_input_unsupported', 415);
          }
          final first = await canonical(FileOrigin(file, origin.type));
          if (first == null)
            throw const LosslessMediaError('lossless_source_changed', 409);
          final input = LosslessLocalInput.open(
            File(first),
            maxBytes: lossless.maxInputBytes,
          );
          local = input;
          stage = input.stage;
          identity = input.identity;
          authorized = () async {
            final fresh = await resolve();
            return fresh is FileOrigin &&
                await canonical(fresh) == first &&
                await input.isCurrent();
          };
        case UrlOrigin():
          if (origin.allowRedirect == null)
            throw const LosslessMediaError('lossless_remote_unsupported', 415);
          final input = await LosslessRemoteInput.open(
            origin,
            maxBytes: lossless.maxInputBytes,
            resolve: resolve,
            deadline: DateTime.now().add(lossless.jobTimeout),
          );
          stage = input.stage;
          identity = input.identity;
          authorized = () async => sessionValid() && await input.isCurrent();
      }
      final asset = await lossless.prepare(
        userId: userId,
        source: source,
        trackId: id,
        quality: quality,
        sourceIdentity: identity,
        cachedOnly: req.method == 'HEAD',
        profiles: profiles,
        stage: stage,
        authorized: authorized,
      );
      if (!sessionValid()) {
        await asset.release();
        return jsonError(401, 'Session expired');
      }
      try {
        return await _fileRange(
          req,
          asset.file,
          asset.contentType,
          asset: asset,
          extra: const {
            'x-webmusic-representation': 'lossless',
            'x-content-type-options': 'nosniff',
          },
        );
      } catch (_) {
        await asset.release();
        rethrow;
      }
    } on LosslessMediaError catch (e) {
      return jsonError(
        e.status,
        'Lossless representation unavailable',
        code: e.code,
      );
    } on LosslessLocalInputException catch (e) {
      final code = e.code;
      final status = switch (code) {
        'input_too_large' => 413,
        'stage_timeout' => 504,
        'source_changed' => 409,
        _ => 503,
      };
      return jsonError(status, 'Local input unavailable', code: code);
    } on LosslessRemoteImportError catch (e) {
      final status = switch (e.code) {
        'busy' || 'output' => 503,
        'timeout' => 504,
        'upstream' || 'incomplete' => 502,
        'changed' || 'cancelled' => 409,
        'size' => 413,
        _ => 415,
      };
      return jsonError(
        status,
        'No stable authorized remote representation',
        code: e.code,
      );
    } on FileSystemException {
      return jsonError(
        503,
        'Media storage unavailable',
        code: 'lossless_storage_unavailable',
      );
    } on TimeoutException {
      return jsonError(
        504,
        'Media preparation timed out',
        code: 'lossless_timeout',
      );
    } catch (_) {
      return jsonError(
        502,
        'Media source unavailable',
        code: 'lossless_source_unavailable',
      );
    } finally {
      local?.close();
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
    final target = imageCache.resizedUri(parsed, width);
    if (!await PublicUrlGuard.allows(target)) {
      return jsonError(403, '图片地址不能指向本机或保留地址');
    }
    final cached = imageCache.fileFor(target);
    // A rejected legacy cache entry is a miss; replace it only if a valid
    // response arrives, so an upstream outage cannot evict sound artwork.
    final cachedType = await imageCache.readableContentType(cached);
    if (cachedType != null) return _immutable(cached, cachedType);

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
        if (peer == null || !PublicUrlGuard.isAllowedAddress(peer)) {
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
      if (res.statusCode != HttpStatus.ok ||
          res.headers[HttpHeaders.contentRangeHeader] != null) {
        await res.drain<void>();
        return jsonError(502, '图片源返回 ${res.statusCode}');
      }
      final bytes = await _collect(res, ImageCacheService.maxImageBytes);
      final type = ImageCacheService.responseContentType(
        bytes,
        status: res.statusCode,
        hint:
            res.headers.contentType?.mimeType ??
            ImageCacheService.contentTypeFromPath(current.path),
      );
      if (type == null) return jsonError(502, '图片源没有返回可识别的图片');
      await imageCache.store(cached, bytes, type);
      return Response.ok(
        bytes,
        headers: {
          'content-type': type,
          'content-length': '${bytes.length}',
          'cache-control': 'public, max-age=31536000, immutable',
        },
      );
    } on SocketException catch (e) {
      return jsonError(502, '取图失败：${e.message}');
    } on TimeoutException {
      return jsonError(504, '取图超时');
    } on HttpException catch (e) {
      return jsonError(413, e.message);
    } finally {
      client.close(force: true);
    }
  }

  // ── responses ──

  /// Serves [file], honouring `Range` so the browser can seek without pulling
  /// the whole track.
  Future<Response> _fileRange(
    Request req,
    File file,
    String contentType, {
    Map<String, String>? extra,
    LosslessAsset? asset,
  }) async {
    final total = asset?.length ?? await file.length();
    final modified = asset?.modified ?? await file.lastModified();
    final etag =
        asset?.etag ??
        '"${total.toRadixString(16)}-'
            '${modified.millisecondsSinceEpoch.toRadixString(16)}"';
    final base = {
      'content-type': contentType,
      'accept-ranges': 'bytes',
      'etag': etag,
      'cache-control': 'private, max-age=0, must-revalidate',
      if (asset != null) 'vary': 'Cookie, Authorization',
      'last-modified': HttpDate.format(modified),
      ...?extra,
    };
    if (req.headers['if-none-match'] == etag) {
      await asset?.release();
      return Response.notModified(headers: base);
    }

    final match = req.headers['if-range'];
    final range = asset != null && match != null && match != etag
        ? null
        : req.headers['range'];
    final parsed = range == null ? null : MediaByteRange.parse(range, total);
    if (range != null && parsed == null) {
      await asset?.release();
      return Response(
        416,
        headers: {...base, 'content-range': 'bytes */$total'},
      );
    }
    if (parsed == null) {
      if (req.method == 'HEAD') {
        await asset?.release();
        return Response.ok(
          null,
          headers: {...base, 'content-length': '$total'},
        );
      }
      return Response.ok(
        asset?.read(0, total) ?? file.openRead(),
        headers: {...base, 'content-length': '$total'},
      );
    }
    final start = parsed.start;
    final end = parsed.end;
    if (req.method == 'HEAD') await asset?.release();
    return Response(
      206,
      body: req.method == 'HEAD'
          ? null
          : (asset?.read(start, end + 1) ?? file.openRead(start, end + 1)),
      headers: {
        ...base,
        'content-range': 'bytes $start-$end/$total',
        'content-length': '${parsed.length}',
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
        final request = req.method == 'HEAD'
            ? await client.headUrl(current)
            : await client.getUrl(current);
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
            next.host.isEmpty ||
            next.userInfo.isNotEmpty ||
            (allowRedirect != null && !allowRedirect(next))) {
          client.close(force: true);
          closed = true;
          return jsonError(403, '音源重定向目标不在插件网络权限内');
        }
        if (current.scheme != next.scheme ||
            current.host != next.host ||
            current.port != next.port) {
          forwarded = {
            for (final e in forwarded.entries)
              if (!const {
                'authorization',
                'cookie',
                'proxy-authorization',
              }.contains(e.key.toLowerCase()))
                e.key: e.value,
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
      final resolvedMime = service.proxiedContentType(
        res.headers.contentType,
        contentType,
        current.path,
      );
      final responseHeaders = <String, String>{
        if (resolvedMime.startsWith('audio/') &&
            allowRedirect != null &&
            res.statusCode == 200 &&
            (res.contentLength > 0 &&
                res.contentLength <= lossless.maxInputBytes) &&
            (res.headers.value('etag') ?? '').startsWith('"') &&
            res.headers.value('content-range') == null &&
            (res.headers.value('content-encoding') ?? 'identity') == 'identity')
          'x-webmusic-compatibility': 'lossless',
        'content-type': resolvedMime,
        'accept-ranges': res.headers.value('accept-ranges') ?? 'bytes',
        'cache-control': 'private, max-age=0, no-store',
        if (length != null) 'content-length': length,
        if (res.headers.value('content-range') case final r?)
          'content-range': r,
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
        try {
          yield* res;
        } finally {
          client.close(force: true);
        }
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

  static Future<List<int>> _collect(Stream<List<int>> s, int cap) async {
    final out = BytesBuilder(copy: false);
    await for (final chunk in s) {
      out.add(chunk);
      if (out.length > cap) {
        throw const HttpException('图片超过缓存大小限制');
      }
    }
    return out.takeBytes();
  }
}
