// Cover art loading, web edition.
//
// Two things changed versus the desktop build. First, every remote URL is
// rewritten to /api/img so the image is same-origin: CanvasKit fetches images
// with XHR, and a host that does not send CORS headers would otherwise fail to
// load at all. Second, there is no disk cache — the server caches, and the
// browser keeps decoded images for the session.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../backend/api.dart';
import '../backend/native_media_request.dart';

/// Fetches cover bytes (used by the dominant-colour extractor).
class ImageDiskCache {
  ImageDiskCache._();
  static final ImageDiskCache instance = ImageDiskCache._();

  /// Unused on the web; kept so AppState's setup code compiles unchanged.
  String dir = '';
  int maxBytes = 200 << 20;

  /// Raw bytes of a cover, through the same-origin proxy that the display uses.
  Future<Uint8List> bytes(String source) async {
    final uri = coverUri(source);
    final response = await http.get(
      uri,
      headers: nativeBearerHeadersForUri(
        uri,
        serverBaseUrl: Api.instance.base,
        bearerToken: Api.instance.bearerToken,
      ),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('封面请求失败：HTTP ${response.statusCode}');
    }
    return response.bodyBytes;
  }

  Future<void> evict(String url) async {}
  Future<int> size() async => 0;
  Future<void> trim() async {}
  Future<void> clear() async {}
}

/// Where a cover can be fetched: a remote URL goes through /api/img, a path on
/// the server through /api/library/cover. Both end up same-origin, which is
/// what lets CanvasKit decode them and read their pixels.
Uri coverUri(String source) {
  if (source.isEmpty) return _blank;
  if (source.startsWith('/api/')) {
    return Api.instance.base.isEmpty
        ? Uri.parse(source)
        : Uri.parse('${Api.instance.base}$source');
  }
  if (source.startsWith('http://') || source.startsWith('https://')) {
    return Uri.parse(Api.instance.imageUrl(source));
  }
  final path = source.startsWith('file://')
      ? Uri.parse(source).toFilePath()
      : source;
  return Uri.parse(Api.instance.localCoverUrl(path));
}

/// A 1×1 transparent PNG, so "no cover" draws nothing instead of a broken image.
final Uri _blank = Uri.parse(
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwC'
  'AAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// Cover image that always goes through the proxy, so it can be decoded (and
/// sampled for its colour) regardless of the origin's CORS policy.
class DiskCachedImage extends ImageProvider<DiskCachedImage> {
  const DiskCachedImage(this.url, {this.scale = 1.0});

  final String url;
  final double scale;

  @override
  Future<DiskCachedImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<DiskCachedImage>(this);

  @override
  ImageStreamCompleter loadImage(
    DiskCachedImage key,
    ImageDecoderCallback decode,
  ) {
    final uri = coverUri(key.url);
    final provider = NetworkImage(
      uri.toString(),
      scale: key.scale,
      headers: nativeBearerHeadersForUri(
        uri,
        serverBaseUrl: Api.instance.base,
        bearerToken: Api.instance.bearerToken,
      ),
    );
    return provider.loadImage(provider, decode);
  }

  @override
  bool operator ==(Object other) =>
      other is DiskCachedImage && other.url == url && other.scale == scale;

  @override
  int get hashCode => Object.hash(url, scale);

  @override
  String toString() => 'DiskCachedImage("$url", scale: $scale)';
}
