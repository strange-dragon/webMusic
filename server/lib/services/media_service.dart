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

  static const unknownType = 'application/octet-stream';

  /// These are labels for an already-authorized origin, not a list of file
  /// types that may be indexed or opened. Unknown bytes are never called MP3.
  String contentType(String type, String path) {
    final hint = type.split(';').first.trim().toLowerCase();
    final fromPath = _typeFromPath(path);
    // Source plugins sometimes report the codec rather than its container.
    // Opus in WebM is not Ogg, nor is AAC in M4A a raw ADTS stream.
    if (const {'opus', 'vorbis', 'aac', 'alac', 'flac'}.contains(hint) &&
        const {'audio/mp4', 'audio/ogg', 'audio/webm'}.contains(fromPath)) {
      return fromPath!;
    }
    return _canonicalType(hint) ?? fromPath ?? unknownType;
  }

  /// A binary CDN response is not a better format hint than the track.
  /// Preserve parameters on actual media declarations (e.g. codec/rate), but
  /// never relay an HTML/error page as active same-origin content.
  String proxiedContentType(ContentType? upstream, String hint, String path) {
    final mime = upstream?.mimeType.toLowerCase();
    if (mime == null ||
        const {
          'application/octet-stream',
          'binary/octet-stream',
          'application/binary',
          'application/download',
          'application/x-download',
        }.contains(mime)) {
      return hint == unknownType ? _typeFromPath(path) ?? unknownType : hint;
    }
    final canonical = _canonicalType(mime);
    if (canonical != null) {
      final parts = canonical.split('/');
      return ContentType(
        parts[0],
        parts[1],
        parameters: upstream!.parameters,
      ).toString();
    }
    if (upstream!.primaryType == 'audio' ||
        upstream.primaryType == 'video' ||
        const {
          'application/vnd.apple.mpegurl',
          'application/x-mpegurl',
        }.contains(mime)) {
      return upstream.toString();
    }
    return unknownType;
  }

  static String? _typeFromPath(String path) {
    final name = path.split('/').last, dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return null;
    return _canonicalType(name.substring(dot + 1).toLowerCase());
  }

  static String? _canonicalType(String v) => switch (v) {
    'mp3' || 'audio/mpeg' || 'audio/mp3' || 'audio/x-mp3' => 'audio/mpeg',
    'flac' || 'audio/flac' || 'audio/x-flac' => 'audio/flac',
    'm4a' ||
    'm4b' ||
    'mp4' ||
    'audio/mp4' ||
    'audio/m4a' ||
    'audio/x-m4a' => 'audio/mp4',
    'aac' || 'adts' || 'audio/aac' || 'audio/x-aac' => 'audio/aac',
    'ogg' ||
    'oga' ||
    'opus' ||
    'vorbis' ||
    'audio/ogg' ||
    'audio/x-ogg' ||
    'application/ogg' => 'audio/ogg',
    'webm' || 'weba' || 'audio/webm' => 'audio/webm',
    'wav' ||
    'wave' ||
    'audio/wav' ||
    'audio/wave' ||
    'audio/x-wav' ||
    'audio/vnd.wave' => 'audio/wav',
    'aiff' || 'aif' || 'aifc' || 'audio/aiff' || 'audio/x-aiff' => 'audio/aiff',
    'wv' ||
    'wavpack' ||
    'audio/wavpack' ||
    'audio/x-wavpack' => 'audio/x-wavpack',
    'tta' || 'audio/tta' || 'audio/x-tta' => 'audio/x-tta',
    'wma' || 'audio/wma' || 'audio/x-ms-wma' => 'audio/x-ms-wma',
    'ape' || 'audio/ape' || 'audio/x-ape' => 'audio/x-ape',
    _ => null,
  };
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
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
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
    final requestedEnd = rawEnd.isEmpty ? total - 1 : int.tryParse(rawEnd);
    if (requestedEnd == null || requestedEnd < start) return null;
    final end = requestedEnd.clamp(start, total - 1);
    return MediaByteRange(start, end);
  }
}
