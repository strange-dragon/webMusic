import 'package:ypm_core/ypm_core.dart';

/// A request, not a promise: return the plugin's actual stream untouched.
/// Only interpret the manifest's standard select; private plugin settings are
/// still resolved by the plugin and must never be rewritten by the player.
String preferredStreamQuality(Source? source) {
  if (source == null) return 'lossless';
  final value = source.setting('quality');
  if (!const {'standard', 'high', 'lossless'}.contains(value)) {
    return 'lossless';
  }
  final declared = source.info.settings.any(
    (s) =>
        s.key == 'quality' &&
        s.type == 'select' &&
        s.options.any((option) => option.value == value),
  );
  return declared ? value : 'lossless';
}

/// Re-evaluate this tuple across await boundaries. Even a plugin-specific
/// setting we cannot interpret may select a different rendition of the track.
typedef OutputProfile = ({String space, String quality, int generation});

String outputCacheKey(OutputProfile profile, String id) =>
    '${profile.space}/audio-v2/${profile.quality}/$id';

/// A resolved URL can expire or select a different account/rendition after
/// settings change. Neither an old bearer URL nor stale quality may be reused.
typedef WarmedOutput = ({
  String key,
  String source,
  OutputProfile profile,
  AudioStream stream,
  DateTime at,
});

extension WarmedOutputCheck on WarmedOutput {
  bool usable(String key, OutputProfile profile, DateTime now, Duration ttl) =>
      this.key == key &&
      this.profile == profile &&
      !now.isBefore(at) &&
      now.difference(at) < ttl;
}
