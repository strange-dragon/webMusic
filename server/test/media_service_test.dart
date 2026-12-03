import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/media_service.dart';

void main() {
  group('MediaService', () {
    test('resolves logical media requests without an HTTP transport', () async {
      final file = File('/music/example.flac');
      final service = MediaService(
        resolveOrigin: (userId, source, id, quality) async {
          expect(userId, 7);
          expect(source, 'local');
          expect(id, '/music/example.flac');
          expect(quality, 'lossless');
          return FileOrigin(file, 'flac');
        },
      );

      final origin = await service.resolve(
        7, 'local', '/music/example.flac', 'lossless',
      );

      expect(origin, isA<FileOrigin>());
      expect((origin! as FileOrigin).file.path, file.path);
    });

    test('maps known formats and falls back to file extensions', () {
      const service = MediaService(
        resolveOrigin: _unusedResolver,
      );

      expect(service.contentType('mp3', 'track.bin'), 'audio/mpeg');
      expect(service.contentType('opus', 'track.bin'), 'audio/ogg');
      expect(service.contentType('unknown', 'track.flac'), 'audio/flac');
      expect(service.contentType('unknown', 'track.aiff'), 'audio/aiff');
      expect(service.contentType('unknown', 'track.bin'), 'audio/mpeg');
    });
  });
}

Future<Origin?> _unusedResolver(
  int userId, String source, String id, String quality,
) async => null;
