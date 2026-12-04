// No-op playback engine used by non-web Dart targets and unit tests.
import 'package:ypm_core/ypm_core.dart';

abstract interface class PlaybackEngine {
  abstract void Function(Duration)? onPosition, onDuration;
  abstract void Function(bool)? onPlaying;
  abstract void Function()? onCompleted;
  abstract void Function(String)? onError;
  abstract void Function(String key)? onAdvanced;
  String? get queuedKey;
  Duration get duration;
  Future<Duration> readDuration();
  Future<void> open(
    AudioStream s, {
    required String key,
    bool play = true,
    Duration? start,
    String rg = 'no',
    double gainDb = 0,
  });
  Future<void> queueNext(
    AudioStream s, {
    required String key,
    String rg = 'no',
    double gainDb = 0,
  });
  Future<void> dropQueued();
  Future<void> setReplayGain(String rg, double gainDb);
  Future<void> setEq(EqSettings s);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration d);
  Future<void> setVolume(double v);
  Future<void> setFade(double f);
  Future<void> stop();
  Future<void> dispose();
}

class AudioEngine implements PlaybackEngine {
  AudioEngine();

  static Future<void> init() async {}

  @override
  void Function(Duration)? onPosition, onDuration;
  @override
  void Function(bool)? onPlaying;
  @override
  void Function()? onCompleted;
  @override
  void Function(String)? onError;
  @override
  void Function(String key)? onAdvanced;

  @override
  String? queuedKey;

  @override
  Duration duration = Duration.zero;

  @override
  Future<Duration> readDuration() async => duration;

  @override
  Future<void> open(
    AudioStream s, {
    required String key,
    bool play = true,
    Duration? start,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    duration = Duration.zero;
    onDuration?.call(duration);
    if (start != null) onPosition?.call(start);
    if (play) await this.play();
  }

  @override
  Future<void> queueNext(
    AudioStream s, {
    required String key,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    queuedKey = key;
  }

  @override
  Future<void> dropQueued() async {
    queuedKey = null;
  }

  @override
  Future<void> setReplayGain(String rg, double gainDb) async {}

  @override
  Future<void> setEq(EqSettings s) async {}

  @override
  Future<void> play() async => onPlaying?.call(true);

  @override
  Future<void> pause() async => onPlaying?.call(false);

  @override
  Future<void> seek(Duration d) async => onPosition?.call(d);

  @override
  Future<void> setVolume(double v) async {}

  @override
  Future<void> setFade(double f) async {}

  @override
  Future<void> stop() async {
    queuedKey = null;
    duration = Duration.zero;
    onPosition?.call(Duration.zero);
    onPlaying?.call(false);
  }

  @override
  Future<void> dispose() async {
    queuedKey = null;
  }
}
