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
        queryParameters: {...uri.queryParameters, 'param': '${width}y$width'},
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

  /// An old server might have persisted a non-image body as an immutable
  /// cache entry. Check only a bounded prefix and keep all valid cache files.
  Future<String?> readableContentType(File file) async {
    try {
      final input = await file.open();
      try {
        final length = await input.length();
        if (length <= 0 || length > maxImageBytes) return null;
        return _imageContentType(
          await input.read(_probeSize),
          await contentTypeOf(file),
        );
      } finally {
        await input.close();
      }
    } on FileSystemException {
      return null;
    }
  }

  /// Confirm a complete successful response is plausibly an image before
  /// publishing it to disk or marking it immutable in the client.
  static String? responseContentType(
    List<int> bytes, {
    required int status,
    bool hasContentRange = false,
    String? hint,
  }) {
    if (status != HttpStatus.ok ||
        hasContentRange ||
        bytes.isEmpty ||
        bytes.length > maxImageBytes) {
      return null;
    }
    return _imageContentType(bytes, hint);
  }

  static const _probeSize = 1024;

  static String? _imageContentType(List<int> bytes, String? hint) {
    bool at(int offset, List<int> expected) {
      if (bytes.length < offset + expected.length) return false;
      for (var i = 0; i < expected.length; i++) {
        if (bytes[offset + i] != expected[i]) return false;
      }
      return true;
    }

    bool tag(int offset, String value) => at(offset, value.codeUnits);
    if (at(0, const [0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (at(0, const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return 'image/png';
    }
    if (tag(0, 'GIF87a') || tag(0, 'GIF89a')) return 'image/gif';
    if (tag(0, 'RIFF') && tag(8, 'WEBP')) return 'image/webp';
    if (tag(0, 'BM') && bytes.length >= 14) return 'image/bmp';
    if (at(0, const [0, 0, 1, 0]) && bytes.length >= 6 && bytes[4] > 0) {
      return 'image/x-icon';
    }
    if (tag(4, 'ftyp') && bytes.length >= 16) {
      // AVIF can feature a generic ISO major brand and an AVIF compatible
      // brand. Only inspect complete brands inside the bounded ftyp header.
      final end =
          (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
      if (end >= 16) {
        if (tag(8, 'avif') || tag(8, 'avis')) return 'image/avif';
        for (var i = 16; i + 4 <= end && i + 4 <= _probeSize; i += 4) {
          if (tag(i, 'avif') || tag(i, 'avis')) return 'image/avif';
        }
      }
    }
    if (hint?.split(';').first.trim().toLowerCase() == 'image/svg+xml') {
      // Keep support for known SVG artwork without interpreting arbitrary XML
      // or an upstream HTML error as an image.
      if (_hasSvgRoot(bytes)) return 'image/svg+xml';
    }
    return null;
  }

  static bool _hasSvgRoot(List<int> bytes) {
    var text = utf8
        .decode(bytes.take(_probeSize).toList(), allowMalformed: true)
        .trimLeft();
    if (text.startsWith('\ufeff')) text = text.substring(1).trimLeft();
    if (text.startsWith('<?xml ')) {
      final end = text.indexOf('?>');
      if (end < 0) return false;
      text = text.substring(end + 2).trimLeft();
    }
    var doctype = false;
    for (;;) {
      if (text.startsWith('<!--')) {
        final end = text.indexOf('-->');
        if (end < 0) return false;
        text = text.substring(end + 3).trimLeft();
      } else if (!doctype && text.startsWith('<!DOCTYPE svg ')) {
        // Older valid SVG icons may declare SVG 1.1 here.
        final end = text.indexOf('>');
        if (end < 0 || text.substring(0, end).contains('[')) return false;
        doctype = true;
        text = text.substring(end + 1).trimLeft();
      } else {
        return _svgRoot.hasMatch(text);
      }
    }
  }

  static final _svgRoot = RegExp(r'^<svg(?:\s|/?>)');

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
