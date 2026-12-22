import 'package:flutter_test/flutter_test.dart';
import 'package:ypm_core/ypm_core.dart';
import 'package:yesplaymusic/music/output_quality.dart';
import 'package:yesplaymusic/music/replay_gain.dart';

class _Source extends Source {
  String selected = '';
  String requested = '';
  @override
  final info = const SourceInfo(
    id: 'source',
    name: 'Source',
    settings: [
      Setting(
        key: 'quality',
        label: 'Quality',
        type: 'select',
        options: [
          SettingOption(value: 'standard', label: 'Standard'),
          SettingOption(value: 'high', label: 'High'),
        ],
      ),
    ],
  );
  @override
  final ops = {Op.stream};
  @override
  String setting(String key) => selected;
  @override
  Future<AudioStream> stream(String id, {String quality = 'high'}) async {
    requested = quality;
    return const AudioStream(
      url: '/api/stream/source/one',
      type: 'mp3',
      quality: 'standard',
      bitRate: 128000,
    );
  }
}

void main() {
  test('asks for the closest lossless rendition unless the source explicitly selects quality', () async {
    final source = _Source();
    final sources = Sources()..add(source);
    const track = Track(id: 'one', source: 'source', name: 'song');
    final stream = await sources.stream(
      track,
      quality: preferredStreamQuality(source),
    );
    expect(source.requested, 'lossless');
    expect(stream.quality, 'standard');
    expect(stream.bitRate, 128000);
    expect(stream.type, 'mp3');
    source.selected = 'high';
    expect(preferredStreamQuality(source), 'high');
    source.selected = 'standard';
    expect(preferredStreamQuality(source), 'standard');
    source.selected = '320';
    expect(preferredStreamQuality(source), 'lossless');
    expect(source.selected, '320');
  });
  test('quality/account/settings bind warmed streams and cache keys', () {
    const profile = (space: 's@a', quality: 'lossless', generation: 2);
    final now = DateTime.utc(2026, 1, 1);
    const ttl = Duration(minutes: 10);
    final warm = (
      key: 'song',
      source: 's',
      profile: profile,
      stream: const AudioStream(url: 'protected', type: 'mp3'),
      at: now,
    );
    expect(warm.usable('song', profile, now, ttl), isTrue);
    expect(warm.usable('other', profile, now, ttl), isFalse);
    expect(warm.usable('song', profile, now.add(ttl), ttl), isFalse);
    for (final changed in [
      (space: 's@a', quality: 'lossless', generation: 3),
      (space: 's@b', quality: 'lossless', generation: 2),
      (space: 's@a', quality: 'high', generation: 2),
    ]) {
      expect(warm.usable('song', changed, now, ttl), isFalse);
    }
    expect(
      outputCacheKey(profile, 'song'),
      isNot(
        outputCacheKey((
          space: 's@b',
          quality: 'lossless',
          generation: 2,
        ), 'song'),
      ),
    );
    expect(
      outputCacheKey(profile, 'song'),
      isNot(
        outputCacheKey((space: 's@a', quality: 'high', generation: 2), 'song'),
      ),
    );
  });
  test(
    'renderer keeps peak-limited 0 dB at unity for both album and track',
    () {
      const full = AudioStream(
        url: 'x',
        type: 'flac',
        peak: 1,
        gain: 12,
        albumPeak: 1,
        albumGain: 9,
      );
      for (final mode in ['album', 'track']) {
        expect(effectiveGainLinear(mode, streamGainDb(full, mode)), 1);
      }
      const half = AudioStream(url: 'x', type: 'flac', peak: .5, gain: 12);
      expect(
        effectiveGainLinear('track', streamGainDb(half, 'track')) * .5,
        closeTo(1, 1e-12),
      );
      expect(effectiveGainLinear('no', 9), 1);
    },
  );
}
