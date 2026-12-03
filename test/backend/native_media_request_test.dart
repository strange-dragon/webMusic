import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:yesplaymusic/backend/native_media_request.dart';

void main() {
  group('NativeMediaRequest', () {
    test('resolves relative API streams against a reverse-proxy base path', () {
      final request = NativeMediaRequest.fromAudioStream(
        stream: const AudioStream(url: '/api/stream/local/song.mp3', type: 'mp3'),
        serverBaseUrl: 'https://music.example.test/player/',
        bearerToken: 'secret-token',
      );

      expect(
        request.uri.toString(),
        'https://music.example.test/player/api/stream/local/song.mp3',
      );
      expect(request.headers['Authorization'], 'Bearer secret-token');
    });

    test('does not leak the NAS token to a third-party stream host', () {
      final request = NativeMediaRequest.fromAudioStream(
        stream: const AudioStream(
          url: 'https://cdn.example.test/audio.mp3',
          type: 'mp3',
          headers: {'X-Source-Key': 'source-value'},
        ),
        serverBaseUrl: 'https://music.example.test',
        bearerToken: 'secret-token',
      );

      expect(request.uri.host, 'cdn.example.test');
      expect(request.headers['Authorization'], isNull);
      expect(request.headers['X-Source-Key'], 'source-value');
    });

    test('adds bearer only for API paths on the configured origin', () {
      final request = NativeMediaRequest.fromAudioStream(
        stream: const AudioStream(
          url: 'https://music.example.test/api/stream/plugin/song',
          type: 'mp3',
        ),
        serverBaseUrl: 'https://music.example.test',
        bearerToken: 'secret-token',
      );

      expect(request.headers['Authorization'], 'Bearer secret-token');
    });

    test('adds bearer headers to NAS cover requests but not external URLs', () {
      final server = nativeBearerHeadersForUri(
        Uri.parse('https://music.example.test/player/api/img?u=cover'),
        serverBaseUrl: 'https://music.example.test/player',
        bearerToken: 'secret-token',
      );
      final external = nativeBearerHeadersForUri(
        Uri.parse('https://cdn.example.test/cover.jpg'),
        serverBaseUrl: 'https://music.example.test/player',
        bearerToken: 'secret-token',
      );

      expect(server['Authorization'], 'Bearer secret-token');
      expect(external, isEmpty);
    });

    test('rejects relative streams before a server URL is configured', () {
      expect(
        () => NativeMediaRequest.fromAudioStream(
          stream: const AudioStream(url: '/api/stream/local/song', type: 'mp3'),
          serverBaseUrl: '',
          bearerToken: 'secret-token',
        ),
        throwsFormatException,
      );
    });
  });
}
