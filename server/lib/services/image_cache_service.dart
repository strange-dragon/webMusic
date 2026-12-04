// Filesystem cache policy for remote artwork.
//
// This class deliberately has no Shelf dependency. HTTP handlers decide when
// a URL is safe to fetch and how to respond; this service owns cache identity,
// layout, metadata and atomic persistence.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

class ImageCacheService {
  ImageCacheService({required this.cacheDirectory});

  final String cacheDirectory;

  /// Upper bound for a single downloaded image.
  static const maxImageBytes = 12 << 20;

  /// Returns the cache file for a normalized target URL.
  File fileFor(Uri target) {
    final key = sha1.convert(utf8.encode(target.toString())).toString();
    return File('$cacheDirectory/${key.substring(0, 2)}/$key');
  }

  /// Some hosts accept a size parameter and return smaller cover images.
  Uri resizedUri(Uri uri, int width) {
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

  Future<String> contentTypeOf(File file) async {
    final sidecar = File('${file.path}.type');
    try {
      if (await sidecar.exists()) return (await sidecar.readAsString()).trim();
    } on FileSystemException {
      // A missing or unreadable sidecar falls back to the file extension.
    }
    return contentTypeFromPath(file.path) ?? 'image/jpeg';
  }

  /// Writes content and its MIME sidecar using temporary files so readers
  /// never observe a partially written cache entry.
  Future<void> store(File file, List<int> bytes, String contentType) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
    await File('${file.path}.type').writeAsString(contentType, flush: true);
  }

  static String? contentTypeFromPath(String path) {
    final ext = path.toLowerCase();
    if (ext.endsWith('.png')) return 'image/png';
    if (ext.endsWith('.webp')) return 'image/webp';
    if (ext.endsWith('.gif')) return 'image/gif';
    if (ext.endsWith('.bmp')) return 'image/bmp';
    if (ext.endsWith('.svg')) return 'image/svg+xml';
    if (ext.endsWith('.jpg') || ext.endsWith('.jpeg')) return 'image/jpeg';
    return null;
  }
}
