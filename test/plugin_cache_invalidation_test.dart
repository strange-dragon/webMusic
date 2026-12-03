import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  group('plugin cache path validation', () {
    test('normalizes null, lists and empty lists', () {
      expect(normalizePluginCachePaths(null), isNull);
      expect(normalizePluginCachePaths(['album', 'library/tracks']),
          ['album', 'library/tracks']);
      expect(normalizePluginCachePaths([]), isEmpty);
    });

    test('rejects traversal, unsupported roots and malformed paths', () {
      for (final path in [
        '../album',
        'album/../artist',
        '/album',
        'album/',
        'album//42',
        r'album\42',
        'unknown',
        'home/today',
        'library/unknown',
      ]) {
        expect(
          () => normalizePluginCachePaths([path]),
          throwsA(isA<PluginCachePathException>()),
          reason: path,
        );
      }
    });

    test('limits a single invalidation request to 32 paths', () {
      expect(
        () => normalizePluginCachePaths(List.filled(33, 'album')),
        throwsA(isA<PluginCachePathException>()),
      );
    });
  });

  group('plugin cache matching', () {
    test('matches only the plugin namespace and path segment boundaries', () {
      const key = 'music@account-1/zh-CN/album/42';
      expect(pluginCacheApiMatches('music', 'album', key), isTrue);
      expect(pluginCacheApiMatches('music', 'album/42', key), isTrue);
      expect(pluginCacheApiMatches('music', 'album/4', key), isFalse);
      expect(pluginCacheApiMatches('other', 'album', key), isFalse);
    });

    test('matches library keys whose logical path omits the language segment', () {
      const key = 'music@guest/zh-CN/library/tracks';
      expect(pluginCacheLogicalPath(key), 'library/tracks');
      expect(pluginCacheApiMatches('music', 'library/tracks', key), isTrue);
      expect(pluginCacheApiMatches('music', 'library', key), isTrue);
    });

    test('keeps stream invalidation out of the API cache matcher', () {
      const key = 'music@account-1/zh-CN/lyrics/song';
      expect(pluginCacheApiMatches('music', 'stream', key), isFalse);
      expect(pluginCacheAudioMatches('music', 'stream/song-id', 'music@account-1/song-id'), isTrue);
      expect(pluginCacheAudioMatches('other', 'stream/song-id', 'music@account-1/song-id'), isFalse);
    });
  });
}
