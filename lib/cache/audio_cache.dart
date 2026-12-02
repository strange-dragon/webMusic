// Audio cache, web edition.
//
// The desktop build downloaded a track to disk before playback so seeking and
// gapless handoff never touched the network again. In the browser the playback
// element streams straight from /api/stream, which is same-origin and supports
// Range — the browser's own HTTP cache does the rest, and the server keeps a
// disk copy of popular remote files. So this class keeps the same API but
// reports "nothing cached" and accepts writes as no-ops.
//
// Keeping the API matters: AppState's preload logic stays untouched, it just
// takes the network path every time.

import 'package:ypm_core/ypm_core.dart' as m;

class AudioDiskCache {
  AudioDiskCache({String dir = '', this.maxBytes = 2 << 30});

  /// Cap shown on the storage panel; the server enforces its own.
  final int maxBytes;

  /// Never returns a cached file: there is no filesystem to read from.
  Future<m.AudioStream?> get(String key) async => null;

  /// No-op; the server caches on its own side.
  Future<void> cache(String key, m.AudioStream stream) async {}

  /// True when the URL could be downloaded to disk. Always false here, which
  /// turns off the desktop-only "wait for the download" paths.
  static bool isCacheable(m.AudioStream s) => false;

  void cancel(String key) {}
  void cancelAll() {}
  void invalidate(String prefix) {}

  Future<int> size() async => 0;
  Future<void> trim() async {}
  Future<void> clear() async {}
  void dispose() {}
}
