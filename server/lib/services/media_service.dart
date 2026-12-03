// Transport-independent media resolution and format policy.
//
// HTTP Range handling, proxy sockets and Shelf responses belong to the
// transport adapter. This service only resolves a logical track request into
// a local file or a remote stream descriptor, and determines its media type.
// A native/mobile API can reuse the same resolution contract without importing
// Shelf or depending on browser routes.

import 'dart:io';

/// A resolved media origin. The caller owns delivery and response semantics.
sealed class Origin {
  const Origin(this.type);

  /// Stream type such as mp3, flac or m4a.
  final String type;
}

/// A local file that the transport can stream directly.
class FileOrigin extends Origin {
  const FileOrigin(this.file, super.type);
  final File file;
}

/// A remote URL that the transport fetches on the client's behalf.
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

/// Resolves a source/id pair for a specific account and quality.
typedef OriginResolver = Future<Origin?> Function(
  int userId,
  String source,
  String id,
  String quality,
);

class MediaService {
  const MediaService({required this.resolveOrigin});

  final OriginResolver resolveOrigin;

  /// Resolves a track independently of any HTTP request or client platform.
  Future<Origin?> resolve(
    int userId,
    String source,
    String id,
    String quality,
  ) => resolveOrigin(userId, source, id, quality);

  /// Maps plugin metadata and file extensions to a stable MIME type.
  String contentType(String type, String path) => switch (type.toLowerCase()) {
    'mp3' => 'audio/mpeg',
    'flac' => 'audio/flac',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'ogg' || 'opus' => 'audio/ogg',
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
    if (ext.endsWith('.aiff') || ext.endsWith('.aif')) return 'audio/aiff';
    return 'audio/mpeg';
  }
}

/// A validated byte range for media seeking.
class MediaByteRange {
  const MediaByteRange(this.start, this.end);

  final int start;
  final int end;

  int get length => end - start + 1;

  /// Parses a single RFC 7233 byte range. Multiple ranges are intentionally
  /// unsupported because the media endpoint streams one contiguous segment.
  static MediaByteRange? parse(String header, int total) {
    if (total <= 0) return null;
    final match = RegExp(r'^bytes=(\\d*)-(\\d*)$')
        .firstMatch(header.trim());
    if (match == null) return null;
    final rawStart = match[1] ?? '';
    final rawEnd = match[2] ?? '';
    if (rawStart.isEmpty && rawEnd.isEmpty) return null;

    if (rawStart.isEmpty) {
      final suffixLength = int.tryParse(rawEnd);
      if (suffixLength == null || suffixLength <= 0) return null;
      final start = (total - suffixLength).clamp(0, total);
      return MediaByteRange(start, total - 1);
    }

    final start = int.tryParse(rawStart);
    if (start == null || start >= total) return null;
    final end = rawEnd.isEmpty
        ? total - 1
        : (int.tryParse(rawEnd) ?? total - 1).clamp(start, total - 1);
    return MediaByteRange(start, end);
  }
}
