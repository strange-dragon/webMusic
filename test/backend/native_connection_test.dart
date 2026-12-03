import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/backend/native_connection_io.dart';

void main() {
  group('NativeConnection.normalizeServerUrl', () {
    test('trims whitespace and trailing slash', () {
      expect(
        NativeConnection.normalizeServerUrl(' https://music.example.test/player/ '),
        'https://music.example.test/player',
      );
    });

    test('accepts trusted LAN HTTP addresses', () {
      expect(
        NativeConnection.normalizeServerUrl('http://192.168.1.20:8080'),
        'http://192.168.1.20:8080',
      );
    });

    test('rejects missing hosts, unsupported schemes and embedded credentials', () {
      for (final value in [
        '',
        '/api',
        'ftp://music.example.test',
        'https://user:password@music.example.test',
        'https://music.example.test?token=secret',
      ]) {
        expect(
          () => NativeConnection.normalizeServerUrl(value),
          throwsFormatException,
          reason: value,
        );
      }
    });
  });
}
