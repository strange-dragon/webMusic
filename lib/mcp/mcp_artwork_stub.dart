import 'dart:typed_data';
typedef McpArtwork = ({Uint8List bytes, String mimeType});
Future<McpArtwork?> loadMcpArtwork(String cover, {int maxBytes = 512 * 1024}) async => null;
