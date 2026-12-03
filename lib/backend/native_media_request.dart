import 'package:ypm_core/ypm_core.dart';

/// A resolved native audio request. Bearer credentials are only attached to
/// same-origin NAS API paths; third-party stream URLs never receive the token.
class NativeMediaRequest {
  const NativeMediaRequest({required this.uri, required this.headers});

  final Uri uri;
  final Map<String, String> headers;

  factory NativeMediaRequest.fromAudioStream({
    required AudioStream stream,
    required String serverBaseUrl,
    String? bearerToken,
  }) {
    final raw = Uri.parse(stream.url);
    final baseText = serverBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final base = Uri.tryParse(baseText);
    Uri resolved;
    if (raw.hasScheme) {
      resolved = raw;
    } else {
      if (base == null ||
          !base.hasAuthority ||
          (base.scheme != 'http' && base.scheme != 'https')) {
        throw FormatException(
          '原生客户端需要先配置有效的 NAS 服务地址',
          serverBaseUrl,
        );
      }
      final path = stream.url.startsWith('/') ? stream.url : '/${stream.url}';
      resolved = Uri.parse('$baseText$path');
    }

    final headers = Map<String, String>.from(stream.headers);
    final token = bearerToken?.trim() ?? '';
    final sameOrigin = base != null &&
        base.hasAuthority &&
        resolved.scheme == base.scheme &&
        resolved.host == base.host &&
        resolved.port == base.port;
    final isApiPath = resolved.path == '/api' ||
        resolved.path.contains('/api/');
    if (token.isNotEmpty && sameOrigin && isApiPath) {
      headers['Authorization'] = 'Bearer $token';
    }
    return NativeMediaRequest(uri: resolved, headers: Map.unmodifiable(headers));
  }
}
