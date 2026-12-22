import 'dart:io';

import 'package:ypm_server/library/local_source.dart' show audioTypes;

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
        7,
        'local',
        '/music/example.flac',
        'lossless',
      );

      expect(origin, isA<FileOrigin>());
      expect((origin! as FileOrigin).file.path, file.path);
    });

    test('maps known formats and falls back to file extensions', () {
      const service = MediaService(resolveOrigin: _unusedResolver);

      for (final entry in const {
        '.wv': 'audio/x-wavpack',
        '.tta': 'audio/x-tta',
        '.wma': 'audio/x-ms-wma',
        '.oga': 'audio/ogg',
      }.entries) {
        expect(audioTypes.containsKey(entry.key), true);
        expect(
          service.contentType(audioTypes[entry.key]!, 'song${entry.key}'),
          entry.value,
        );
      }
      for (final unsupported in ['.mkv', '.exe', '.m3u8', '.txt']) {
        expect(audioTypes.containsKey(unsupported), false);
      }
      expect(service.contentType('mp3', 'track.bin'), 'audio/mpeg');
      expect(service.contentType('opus', 'track.bin'), 'audio/ogg');
      expect(service.contentType('unknown', 'track.flac'), 'audio/flac');
      expect(service.contentType('unknown', 'track.aiff'), 'audio/aiff');
      expect(
        service.contentType('unknown', 'track.bin'),
        MediaService.unknownType,
      );
      expect(service.contentType(' Audio/X-FLAC ', 'opaque'), 'audio/flac');
      expect(
        service.contentType('audio/x-m4a; codecs=alac', 'opaque'),
        'audio/mp4',
      );
      expect(service.contentType('audio/vnd.wave', 'opaque'), 'audio/wav');
      expect(service.contentType('', 'song.AIFC'), 'audio/aiff');
      expect(service.contentType('opus', 'signed/song.webm'), 'audio/webm');
      expect(service.contentType('aac', 'album/song.M4A'), 'audio/mp4');
      expect(service.contentType('alac', 'album/song.m4a'), 'audio/mp4');
      expect(service.contentType('application/ogg', 'opaque'), 'audio/ogg');
      expect(
        service.contentType('text/html', 'unknown'),
        MediaService.unknownType,
      );
    });
    test('a generic CDN type does not mask a known audio format', () {
      const service = MediaService(resolveOrigin: _unusedResolver);
      String choose(String raw, String hint, [String path = '/ticket']) =>
          service.proxiedContentType(ContentType.parse(raw), hint, path);
      expect(choose('application/octet-stream', 'audio/flac'), 'audio/flac');
      expect(
        choose('binary/octet-stream', MediaService.unknownType, '/song.OGA'),
        'audio/ogg',
      );
      expect(
        choose('application/octet-stream', MediaService.unknownType),
        MediaService.unknownType,
      );
      expect(choose('audio/x-m4a', 'audio/mpeg'), 'audio/mp4');
      final declaration = ContentType.parse(
        choose('audio/ogg; codecs=opus', 'audio/flac'),
      );
      expect(declaration.mimeType, 'audio/ogg');
      expect(declaration.parameters['codecs'], 'opus');
      expect(choose('text/html', 'audio/flac'), MediaService.unknownType);
      expect(
        choose('application/vnd.apple.mpegurl', MediaService.unknownType),
        'application/vnd.apple.mpegurl',
      );
    });
  });
}

Future<Origin?> _unusedResolver(
  int userId,
  String source,
  String id,
  String quality,
) async => null;
