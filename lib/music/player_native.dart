// Native / Dart VM playback engine.
//
// This adapter deliberately implements the existing PlaybackEngine contract:
// AppState remains the owner of queue semantics and source resolution, while
// just_audio owns native decoding, buffering, seeking and gapless preloading.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:audio_service/audio_service.dart';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:ypm_core/ypm_core.dart';

import '../backend/api.dart';
import '../backend/native_media_request.dart';
import 'live_spectrum.dart';
import 'native_audio_handler.dart';
import 'native_playback_controls.dart';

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

class AudioEngine implements PlaybackEngine, NativePlaybackControls {
  AudioEngine() {
    final handler = _handler;
    if (handler != null) {
      _handlerRef = handler;
      _player = handler.player;
      _equalizer = handler.equalizer;
      handler.onPlayCommand = () => onRemotePlay?.call();
      handler.onPauseCommand = () => onRemotePause?.call();
      handler.onNextCommand = () => onRemoteNext?.call();
      handler.onPreviousCommand = () => onRemotePrevious?.call();
    } else {
      _equalizer = Platform.isAndroid ? ja.AndroidEqualizer() : null;
      _player = ja.AudioPlayer(
        audioPipeline: _equalizer == null
            ? null
            : ja.AudioPipeline(androidAudioEffects: [_equalizer]),
        handleInterruptions: true,
      );
    }
    _attachPlayerStreams();
  }

  static NativeAudioHandler? _handler;
  static Future<void>? _initFuture;

  /// Initialise the OS media service before the first Flutter frame.
  static Future<void> init() => _initFuture ??= _initialize();

  static Future<void> _initialize() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    await _configureAudioSession();
    try {
      _handler = await AudioService.init<NativeAudioHandler>(
        builder: NativeAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'app.webmusic.audio',
          androidNotificationChannelName: 'webMusic 播放控制',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: false,
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
        ),
      );
    } catch (error) {
      // Keep foreground playback available if the platform service cannot
      // start; the native player falls back to a direct just_audio instance.
      debugPrint('AudioService init failed: $error');
    }
  }

  static Future<void> _configureAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {
      // Some desktop / VM targets do not register the audio-session plugin.
    }
  }

  late final ja.AudioPlayer _player;
  late final ja.AndroidEqualizer? _equalizer;
  NativeAudioHandler? _handlerRef;

  void _attachPlayerStreams() {
    _subscriptions.add(_player.positionStream.listen((value) {
      onPosition?.call(value);
    }));
    _subscriptions.add(_player.durationStream.listen((value) {
      _duration = value ?? Duration.zero;
      onDuration?.call(_duration);
    }));
    _subscriptions.add(_player.playerStateStream.listen((state) {
      _setPlaying(state.playing);
      if (state.processingState == ja.ProcessingState.completed &&
          _queuedKey == null) {
        onCompleted?.call();
      }
    }));
    _subscriptions.add(_player.currentIndexStream.listen(_onCurrentIndex));
    _subscriptions.add(_player.errorStream.listen((error) {
      onError?.call(error.message ?? '$error');
    }));
  }
  final _subscriptions = <StreamSubscription<dynamic>>[];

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
  void Function()? onRemotePlay, onRemotePause, onRemoteNext, onRemotePrevious;

  @override
  void setMediaMetadata({
    required String id,
    required String title,
    required String artist,
    required String album,
    required String artworkUrl,
    required Duration duration,
  }) {
    _handlerRef?.updateMetadata(
      id: id,
      title: title,
      artist: artist,
      album: album,
      artworkUrl: artworkUrl,
      duration: duration,
    );
  }

  String? _currentKey;
  String? _queuedKey;
  double _volume = 0.72;
  double _fade = 1;
  double _replayGain = 1;
  Duration _duration = Duration.zero;
  bool _disposed = false;
  bool _advancing = false;

  @override
  String? get queuedKey => _queuedKey;

  @override
  Duration get duration => _duration;

  @override
  Future<Duration> readDuration() async {
    _duration = _player.duration ?? _duration;
    onDuration?.call(_duration);
    return _duration;
  }

  ja.AudioSource _source(AudioStream stream) {
    final request = NativeMediaRequest.fromAudioStream(
      stream: stream,
      serverBaseUrl: Api.instance.base,
      bearerToken: Api.instance.bearerToken,
    );
    return ja.AudioSource.uri(
      request.uri,
      headers: request.headers.isEmpty ? null : request.headers,
    );
  }

  @override
  Future<void> open(
    AudioStream stream, {
    required String key,
    bool play = true,
    Duration? start,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    if (_disposed) throw StateError('AudioEngine has been disposed');
    _currentKey = key;
    _queuedKey = null;
    _advancing = false;
    _duration = Duration.zero;
    onDuration?.call(Duration.zero);
    _replayGain = _gainFor(stream, rg, gainDb);
    _applyVolume();
    await _player.setAudioSource(
      _source(stream),
      initialPosition: start ?? Duration.zero,
    );
    if (play) await this.play();
  }

  @override
  Future<void> queueNext(
    AudioStream stream, {
    required String key,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    if (_disposed || _currentKey == null || _player.audioSources.isEmpty) return;
    await dropQueued();
    _queuedKey = key;
    _nextReplayGain = _gainFor(stream, rg, gainDb);
    try {
      await _player.addAudioSource(_source(stream));
    } catch (_) {
      _queuedKey = null;
      rethrow;
    }
  }

  double _nextReplayGain = 1;

  @override
  Future<void> dropQueued() async {
    _queuedKey = null;
    _nextReplayGain = 1;
    if (_player.audioSources.length > 1) {
      await _player.removeAudioSourceAt(_player.audioSources.length - 1);
    }
  }

  void _onCurrentIndex(int? index) {
    if (index != 1 || _advancing || _queuedKey == null) return;
    final nextKey = _queuedKey!;
    _advancing = true;
    _currentKey = nextKey;
    _queuedKey = null;
    _replayGain = _nextReplayGain;
    _nextReplayGain = 1;
    _applyVolume();
    onAdvanced?.call(nextKey);
    unawaited(_player.removeAudioSourceAt(0).then((_) {
      _advancing = false;
    }).catchError((Object error) {
      _advancing = false;
      onError?.call('切换下一首失败：$error');
    }));
  }

  void _setPlaying(bool value) {
    onPlaying?.call(value);
    LiveSpectrum.instance.playing = value;
    if (!value && _player.processingState == ja.ProcessingState.completed) {
      LiveSpectrum.instance.reset(hold: true);
    }
  }

  double _gainFor(AudioStream stream, String mode, double gainDb) {
    if (mode == 'no') return 1;
    final useAlbum = mode == 'album' && stream.albumGain != 0;
    final db = gainDb != 0 ? gainDb : (useAlbum ? stream.albumGain : stream.gain);
    if (db == 0) return 1;
    final peak = useAlbum ? stream.albumPeak : stream.peak;
    final safeDb = peak > 0
        ? math.min(db, -20 * math.log(peak) / math.ln10)
        : db;
    return math.pow(10, safeDb / 20).toDouble();
  }

  void _applyVolume() {
    if (_disposed) return;
    final value = (_volume * _volume * _fade * _replayGain)
        .clamp(0.0, 1.0)
        .toDouble();
    unawaited(_player.setVolume(value).catchError((Object _) {}));
  }

  @override
  Future<void> setReplayGain(String mode, double gainDb) async {
    // The stream-specific gain is applied by open()/queueNext(). This method is
    // retained for live preference changes; AppState calls it after settings
    // updates, so the current stream's metadata is retained below.
    if (mode == 'no') {
      _replayGain = 1;
    } else {
      _replayGain = math.pow(10, gainDb / 20).toDouble();
    }
    _applyVolume();
  }

  @override
  Future<void> setEq(EqSettings settings) async {
    final equalizer = _equalizer;
    if (equalizer == null) return; // Native EQ is currently Android-only.
    try {
      final parameters = await equalizer.parameters;
      for (final band in parameters.bands) {
        final gain = settings.active
            ? _interpolatedGain(band.centerFrequency, settings.gains)
            : 0.0;
        await band.setGain(gain.clamp(parameters.minDecibels, parameters.maxDecibels).toDouble());
      }
      await equalizer.setEnabled(settings.active);
    } catch (error) {
      onError?.call('无法启用系统均衡器：$error');
    }
  }

  double _interpolatedGain(double frequency, List<double> gains) {
    if (frequency <= eqBands.first) return gains.first;
    if (frequency >= eqBands.last) return gains.last;
    for (var i = 0; i < eqBands.length - 1; i++) {
      final low = eqBands[i].toDouble();
      final high = eqBands[i + 1].toDouble();
      if (frequency < low || frequency > high) continue;
      final ratio = (math.log(frequency) - math.log(low)) /
          (math.log(high) - math.log(low));
      return gains[i] + (gains[i + 1] - gains[i]) * ratio;
    }
    return 0;
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    try {
      unawaited(_player.play().catchError((Object error) {
        onError?.call('播放失败：$error');
      }));
    } catch (error) {
      onError?.call('播放失败：$error');
    }
  }

  @override
  Future<void> pause() async {
    if (!_disposed) await _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed) return;
    await _player.seek(position);
    onPosition?.call(position);
  }

  @override
  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0).toDouble();
    _applyVolume();
  }

  @override
  Future<void> setFade(double value) async {
    _fade = value.clamp(0.0, 1.0).toDouble();
    _applyVolume();
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _queuedKey = null;
    _currentKey = null;
    _advancing = false;
    await _player.stop();
    await _player.clearAudioSources();
    _duration = Duration.zero;
    onPosition?.call(Duration.zero);
    onDuration?.call(Duration.zero);
    LiveSpectrum.instance.reset(hold: true);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    final handler = _handlerRef;
    if (handler != null) {
      handler.clearAppCommands();
      await _player.stop();
      await _player.clearAudioSources();
    } else {
      await _player.dispose();
    }
    _queuedKey = null;
    _currentKey = null;
  }
}
