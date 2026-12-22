// Playback engine for the browser.
//
// The desktop build handed the stream to libmpv (media_kit) and used FFI for the
// spectrum and for gapless. Here the same PlaybackEngine contract is implemented
// with two <audio> elements in one Web Audio graph:
//
//   element → MediaElementSource → 10 × BiquadFilter (EQ)
//                                 → gain (volume · fade · ReplayGain)
//                                 → analyser → destination
//
// Two elements give the near-gapless behaviour the desktop got from mpv's
// playlist: the next track is opened and buffered in the idle element shortly
// before the current one ends, and the swap on `ended` is one start() with no
// network round-trip.
//
// Everything the UI depends on stays identical: the same callbacks, the same
// queue semantics ([queuedKey] / [onAdvanced]), the same volume range.

import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'package:ypm_core/ypm_core.dart';

import 'browser_audio_compat.dart';
import 'live_spectrum.dart';
import 'playback_gesture.dart';
import 'replay_gain.dart';

/// The playback engine the app uses; tests swap in a fake.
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

class _MediaSource {
  _MediaSource(this.original);
  final String original;
  bool usedCompatibility = false;
  bool requestedOutput = false;
  bool terminal = false;
  web.AbortController? probe;
  Future<void>? recovery;

  void cancelProbe() {
    probe?.abort();
    probe = null;
    recovery = null;
  }
}

class AudioEngine implements PlaybackEngine, PlaybackGestureGate {
  AudioEngine();

  /// Install capture-phase listeners before Flutter handles the first click.
  /// A browser may reject AudioContext.resume() after an asynchronous plugin
  /// lookup, so prime the shared context while the original user gesture is
  /// still active.
  static web.AudioContext? _sharedContext;
  // Account changes can overlap teardown with the next renderer acquiring
  // the gesture-primed context. The last owner, not the oldest, closes it.
  static final _contextOwners = <web.AudioContext, int>{};
  static JSFunction? _gestureListener;

  static Future<void> init() {
    if (_gestureListener != null) return Future<void>.value();
    final listener = ((web.Event event) {
      if (event.isTrusted) _primeFromGesture();
    }).toJS;
    _gestureListener = listener;
    for (final name in ['pointerdown', 'pointerup', 'click', 'keydown']) {
      web.window.addEventListener(name, listener, true.toJS);
    }
    return Future<void>.value();
  }

  static void _primeFromGesture() {
    try {
      final ctx = _sharedContext ??= web.AudioContext();
      if (ctx.state != 'running') unawaited(_resumeContext(ctx));
    } catch (_) {
      // Older browsers without Web Audio still get the normal playback error.
    }
  }

  static Future<void> _resumeContext(web.AudioContext context) async {
    try {
      await context.resume().toDart;
    } catch (_) {
      // Playback will report a user-facing error if the browser keeps it locked.
    }
  }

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

  web.AudioContext? _ctx;
  web.GainNode? _gainNode;
  late web.AnalyserNode _analyser;
  final _filters = <web.BiquadFilterNode>[];

  /// [current, idle] — the idle one holds the queued track.
  late web.HTMLAudioElement _cur;
  late web.HTMLAudioElement _next;
  late web.MediaElementAudioSourceNode _curSrc;
  late web.MediaElementAudioSourceNode _nextSrc;

  bool _graphReady = false;
  Timer? _ticker;
  Timer? _viz;
  Duration? _pendingSeek;

  Duration _duration = Duration.zero;
  String? _currentKey;
  _MediaSource? _media, _queuedMedia;
  String? _queuedKey;
  bool _playing = false;
  double _volume = 1;
  double _fade = 1;
  double _rgLinear = 1;
  double _nextRgLinear = 1;
  EqSettings _eq = const EqSettings();
  bool _disposed = false;
  // A key alone cannot fence the same song reopened on another output lease.
  // Invalidate outstanding unlock/play promises on every new output decision.
  int _outputGeneration = 0;
  bool _wantsPlay = false;
  @override
  bool waitingForPlaybackGesture = false;
  static const _unlockLimit = Duration(seconds: 2);
  static const _openHandoffLimit = Duration(seconds: 5);
  static const _autoplayHint = '浏览器阻止了自动播放，请点击播放按钮';
  bool _live(int generation, web.HTMLAudioElement el) =>
      !_disposed &&
      _currentKey != null &&
      _wantsPlay &&
      generation == _outputGeneration &&
      el == _cur;
  bool _current(web.HTMLAudioElement el) =>
      !_disposed && _currentKey != null && el == _cur;

  final _freqBins = Uint8List(64);

  @override
  String? get queuedKey => _queuedKey;

  @override
  Duration get duration => _duration;

  // ── Graph ──

  void _ensureGraph() {
    if (_graphReady) return;
    final shared = _sharedContext;
    final ctx = shared == null || shared.state == 'closed'
        ? web.AudioContext()
        : shared;
    _sharedContext = ctx;
    _ctx = ctx;
    _cur = web.document.createElement('audio') as web.HTMLAudioElement;
    _next = web.document.createElement('audio') as web.HTMLAudioElement;
    for (final el in [_cur, _next]) {
      el.preload = 'auto';
      el.setAttribute('playsinline', '');
      el.crossOrigin = 'anonymous';
    }
    _curSrc = ctx.createMediaElementSource(_cur);
    _nextSrc = ctx.createMediaElementSource(_next);

    // Chain: filters (in band order) → gain → analyser → speakers.
    final gain = ctx.createGain();
    web.AudioNode tail = gain;
    for (final hz in eqBands.reversed) {
      final f = ctx.createBiquadFilter();
      f.type = 'peaking';
      f.frequency.value = hz.toDouble();
      f.Q.value = 1.0;
      f.gain.value = 0;
      f.connect(tail);
      tail = f;
      _filters.insert(0, f);
    }
    final analyser = ctx.createAnalyser();
    analyser.fftSize = 128;
    analyser.smoothingTimeConstant = 0.75;
    gain.connect(analyser);
    analyser.connect(ctx.destination);
    _analyser = analyser;

    _curSrc.connect(tail);
    _nextSrc.connect(tail);
    _gainNode = gain;
    _applyGain();

    _attach(_cur);
    _attach(_next);
    _graphReady = true;
    _contextOwners[ctx] = (_contextOwners[ctx] ?? 0) + 1;
    // AppState applies its saved EQ before the first user gesture creates this
    // graph. Apply that snapshot now instead of silently starting flat.
    setEq(_eq);
    _startViz();
  }

  void _attach(web.HTMLAudioElement el) {
    el.addEventListener(
      'loadedmetadata',
      ((web.Event _) {
        if (!_current(el) || el.readyState < 1) return;
        _readElementDuration(el);
        _applyPendingSeek(el);
      }).toJS,
    );
    el.addEventListener(
      'playing',
      ((web.Event _) {
        if (_current(el) && _wantsPlay && !el.paused && !el.ended) {
          _setPlaying(true);
        }
      }).toJS,
    );
    el.addEventListener(
      'pause',
      ((web.Event _) {
        // A browser/OS audio interruption can pause an element independently
        // of our controls. Do not let the idle preloaded element affect state.
        if (_current(el) && el.paused && !el.ended) _setPlaying(false);
      }).toJS,
    );
    el.addEventListener('ended', ((web.Event _) => _onEnded(el)).toJS);
    el.addEventListener(
      'error',
      ((web.Event _) {
        if (!_current(el) || el.error == null) return;
        final source = _media;
        if (source == null || !_wantsPlay) return;
        unawaited(_mediaFailure(el, source, _outputGeneration, el.error!.code));
      }).toJS,
    );
    // `waiting` is a buffering state, not a user pause. Keep playback state
    // active so controls and Media Session don't flip to paused mid-stream.
  }

  void _readElementDuration(web.HTMLAudioElement el) {
    final d = el.duration;
    if (d.isFinite && d > 0) {
      _duration = Duration(milliseconds: (d * 1000).round());
      onDuration?.call(_duration);
    }
  }

  static String _errorText(int code) => switch (code) {
    1 => '播放被中断',
    2 => '网络错误，无法加载音频',
    3 => '音频解码失败',
    4 => '音频格式不受支持或地址失效',
    _ => '播放失败',
  };

  Future<void> _mediaFailure(
    web.HTMLAudioElement el,
    _MediaSource source,
    int generation,
    int code,
  ) async {
    if (!_live(generation, el) ||
        !identical(_media, source) ||
        source.terminal) {
      return;
    }
    // Report actual silence immediately; recovery does not cancel desired play.
    _setPlaying(false);
    if (!_live(generation, el)) return;
    if (!source.requestedOutput || _ctx?.state != 'running') return;
    final gate = (code == 3 || code == 4) && !source.usedCompatibility
        ? BrowserAudioCompat.gate(source.original)
        : null;
    if (gate == null) {
      _failOutput(source, _errorText(code));
      return;
    }
    final pending = source.recovery;
    if (pending != null) {
      await pending;
      return;
    }
    final controller = web.AbortController();
    source.probe = controller;
    // Preserve a seek requested before failure or during the probe.
    final at = el.currentTime;
    if (_pendingSeek == null && at.isFinite && at > 0) {
      _pendingSeek = Duration(milliseconds: (at * 1000).round());
    }
    bool valid() =>
        _live(generation, el) &&
        identical(_media, source) &&
        identical(source.probe, controller);
    Future<void> recover() async {
      Uri? compat;
      final timer = Timer(
        const Duration(seconds: 14),
        () => controller.abort(),
      );
      try {
        compat = await BrowserAudioCompat.negotiate(gate, controller.signal);
      } catch (_) {
        // HEAD on a stale session, blocked request or old server fails closed.
      } finally {
        timer.cancel();
      }
      if (!valid()) return;
      if (compat == null) {
        _failOutput(source, _errorText(code));
        return;
      }
      source.usedCompatibility = true;
      el.src = compat.toString();
      el.load();
      await _playBounded(generation, el);
    }

    final work = recover();
    source.recovery = work;
    try {
      await work;
    } finally {
      if (identical(source.probe, controller)) {
        source.probe = null;
        source.recovery = null;
      }
    }
  }

  void _failOutput(_MediaSource source, String message) {
    if (!identical(source, _media) || source.terminal) return;
    source.terminal = true;
    _wantsPlay = false;
    _setPlaying(false);
    onError?.call(message);
  }

  void _setPlaying(bool on) {
    if (_playing == on) return;
    _playing = on;
    if (on) {
      _startTicker();
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    LiveSpectrum.instance.playing = on;
    onPlaying?.call(on);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (_disposed || !_graphReady) return;
      final t = _cur.currentTime;
      if (t.isFinite) {
        onPosition?.call(Duration(milliseconds: (t * 1000).round()));
      }
    });
  }

  void _startViz() {
    _viz?.cancel();
    _viz = Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (_disposed || !_graphReady || !_playing) return;
      _analyser.getByteFrequencyData(_freqBins.toJS);
      LiveSpectrum.instance.push(
        LiveSpectrum.bandsFromSpectrum(
          Float64List.fromList([for (final b in _freqBins) b.toDouble()]),
          _ctx?.sampleRate.toDouble() ?? 48000,
        ),
      );
    });
  }

  void _applyGain() {
    final g = _gainNode;
    if (g == null) return;
    // Perceptual volume: the desktop app had to compensate mpv's cube-root
    // curve, so squaring here reproduces the same feel at the low end.
    final v = _volume <= 0 ? 0.0 : math.pow(_volume, 2).toDouble();
    final target = v * _fade * _rgLinear;
    final now = _ctx!.currentTime.toDouble();
    g.gain.setTargetAtTime(target, now, 0.015);
  }

  // ── Playback ──

  @override
  Future<void> open(
    AudioStream s, {
    required String key,
    bool play = true,
    Duration? start,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    if (_disposed) return;
    final generation = ++_outputGeneration;
    _wantsPlay = play;
    waitingForPlaybackGesture = false;
    _ensureGraph();
    _media?.cancelProbe();
    _media = _MediaSource(s.url);
    _currentKey = key;
    // Load synchronously, even while locked. Only starting audible output
    // needs an unlock. A late resume must never replace a newer media URL.
    if (_queuedKey != null) unawaited(dropQueued());
    _cur.pause();
    _setPlaying(false);
    if (_disposed || generation != _outputGeneration) return;
    _duration = Duration.zero;
    onDuration?.call(Duration.zero);
    if (_disposed || generation != _outputGeneration) return;
    _pendingSeek = (start != null && start > Duration.zero) ? start : null;
    _cur.src = s.url;
    _cur.load();
    _rgLinear = effectiveGainLinear(rg, gainDb);
    _applyGain();
    LiveSpectrum.instance.reset(hold: true);
    if (play) await this.play();
  }

  /// Applies a resume position only after metadata is available. Browsers may
  /// throw or ignore currentTime assignments while readyState is HAVE_NOTHING.
  void _applyPendingSeek(web.HTMLAudioElement el) {
    if (el != _cur || el.readyState < 1) return;
    final seek = _pendingSeek;
    if (seek == null) return;
    try {
      var seconds = seek.inMilliseconds / 1000;
      final duration = el.duration;
      if (duration.isFinite && duration > 0) {
        seconds = seconds.clamp(0.0, duration).toDouble();
      }
      el.currentTime = seconds;
      _pendingSeek = null;
      onPosition?.call(Duration(milliseconds: (seconds * 1000).round()));
    } catch (_) {
      // Keep the seek pending; loadedmetadata can retry it.
    }
  }

  Future<bool> _unlock() async {
    final ctx = _ctx;
    if (ctx == null) return false;
    if (ctx.state == 'running') return true;
    try {
      // Firefox may leave this promise pending, rather than reject it, until
      // the user activates the page. Never hold the renderer lease on it.
      await ctx.resume().toDart.timeout(_unlockLimit);
      return ctx.state == 'running';
    } catch (_) {
      return false;
    }
  }

  void _gestureBlocked(_MediaSource source) {
    if (!identical(source, _media)) return;
    waitingForPlaybackGesture = true;
    _wantsPlay = false;
    // Do not let a later context unlock play a stale advancing element.
    if (_graphReady) _cur.pause();
    _setPlaying(false);
    onError?.call(_autoplayHint);
  }

  @override
  Future<void> queueNext(
    AudioStream s, {
    required String key,
    String rg = 'no',
    double gainDb = 0,
  }) async {
    if (_disposed || _currentKey == null) return;
    _ensureGraph();
    _queuedKey = key;
    _queuedMedia = _MediaSource(s.url);
    _nextRgLinear = effectiveGainLinear(rg, gainDb);
    _next.src = s.url;
    _next.load();
  }

  @override
  Future<void> dropQueued() async {
    _queuedKey = null;
    _queuedMedia = null;
    _nextRgLinear = 1;
    if (!_graphReady) return;
    _next.pause();
    _next.removeAttribute('src');
    _next.load();
  }

  void _onEnded(web.HTMLAudioElement el) {
    if (!_graphReady || !_current(el) || !_wantsPlay || !el.ended) return;
    final key = _queuedKey;
    if (key != null) {
      // Swap: the buffered element becomes the current one, no reload needed.
      final played = _cur;
      _cur = _next;
      _next = played;
      final src = _curSrc;
      _curSrc = _nextSrc;
      _nextSrc = src;
      _queuedKey = null;
      _currentKey = key;
      _media?.cancelProbe();
      _media = _queuedMedia;
      _queuedMedia = null;
      _pendingSeek = null;
      _rgLinear = _nextRgLinear;
      _nextRgLinear = 1;
      _applyGain();
      _duration = Duration.zero;
      _readElementDuration(_cur);
      final generation = ++_outputGeneration, current = _cur;
      unawaited(_playBounded(generation, current));
      onAdvanced?.call(key);
      return;
    }
    _setPlaying(false);
    final t = _cur.currentTime;
    if (t.isFinite) {
      onPosition?.call(Duration(milliseconds: (t * 1000).round()));
    }
    onCompleted?.call();
  }

  @override
  Future<void> play() async {
    if (_disposed || _currentKey == null) return;
    _ensureGraph();
    // A duplicate play while negotiating joins the same output request.
    final pending = _media?.recovery;
    if (_wantsPlay && pending != null) {
      await pending.timeout(_openHandoffLimit, onTimeout: () {});
      return;
    }
    final previous = _media;
    if (previous != null && previous.terminal) {
      // Only a new explicit play may retry a terminal failure. Recheck the
      // original and its authorization rather than recycling a failed URL.
      previous.cancelProbe();
      _media = _MediaSource(previous.original);
      _cur.src = previous.original;
      _cur.load();
    }
    final generation = ++_outputGeneration, el = _cur;
    _wantsPlay = true;
    final unlocked = await _unlock();
    if (!_live(generation, el)) return;
    if (!unlocked) {
      final source = _media;
      if (source != null) _gestureBlocked(source);
      return;
    }
    waitingForPlaybackGesture = false;
    _applyPendingSeek(el);
    await _playBounded(generation, el);
  }

  Future<void> _playBounded(int generation, web.HTMLAudioElement el) async {
    // A slow media request may still legitimately be buffering. The open
    // handoff is bounded, not the audio load: real completion/error callbacks
    // retain their generation fence, and a deadline is never a codec error.
    await _playElement(generation, el).timeout(
      _openHandoffLimit,
      onTimeout: () {
        if (!_live(generation, el) || _playing) return;
        final source = _media;
        if (source != null &&
            (source.recovery == null || source.usedCompatibility) &&
            el.error == null &&
            el.paused &&
            el.readyState >= 3) {
          // Decoded data is available but this browser never started output.
          // Require an explicit retry, just as for an autoplay rejection.
          _gestureBlocked(source);
        } else {
          onPlaying?.call(false);
        }
      },
    );
  }

  Future<void> _playElement(int generation, web.HTMLAudioElement el) async {
    if (!_live(generation, el)) return;
    final source = _media;
    if (source == null) return;
    final url = el.src;
    source.requestedOutput = true;
    try {
      await el.play().toDart;
    } catch (failure) {
      // Some engines reject play() before dispatching the media error event.
      // Give it one event turn, then distinguish codec failures from autoplay.
      await Future<void>.delayed(Duration.zero);
      if (!_live(generation, el) ||
          !identical(source, _media) ||
          url != el.src) {
        return;
      }
      String name = '';
      try {
        if ((failure as JSAny).isA<web.DOMException>()) {
          name = (failure as web.DOMException).name;
        }
      } catch (_) {
        // A non-DOM exception still uses the element's actual media state.
      }
      if (name == 'NotAllowedError') {
        _gestureBlocked(source);
      } else if (name == 'AbortError') {
        _failOutput(source, _errorText(1));
      } else if (el.error case final error?) {
        await _mediaFailure(el, source, generation, error.code);
      } else {
        _gestureBlocked(source);
      }
      return;
    }
    if (!_live(generation, el) || el.paused || el.ended) return;
    LiveSpectrum.instance.resume();
    _setPlaying(true);
  }

  @override
  Future<void> pause() async {
    waitingForPlaybackGesture = false;
    _media?.cancelProbe();
    _outputGeneration++;
    _wantsPlay = false;
    if (!_graphReady) return;
    _cur.pause();
    _setPlaying(false);
  }

  @override
  Future<void> seek(Duration d) async {
    if (!_graphReady) return;
    if (_media?.recovery != null || _cur.readyState < 1) {
      _pendingSeek = d;
      // When probing, currentTime still belongs to the failed original.
      if (_media?.probe == null || _media?.usedCompatibility == true) {
        _applyPendingSeek(_cur);
      }
      onPosition?.call(d);
      return;
    }
    try {
      _cur.currentTime = d.inMilliseconds / 1000;
    } catch (_) {}
    onPosition?.call(d);
  }

  @override
  Future<Duration> readDuration() async {
    if (!_graphReady) return Duration.zero;
    _readElementDuration(_cur);
    return _duration;
  }

  @override
  Future<void> setVolume(double v) async {
    _volume = v.clamp(0.0, 1.0);
    if (_graphReady) _applyGain();
  }

  @override
  Future<void> setFade(double f) async {
    _fade = f.clamp(0.0, 1.0);
    if (_graphReady) _applyGain();
  }

  @override
  Future<void> setReplayGain(String rg, double gainDb) async {
    _rgLinear = effectiveGainLinear(rg, gainDb);
    if (_graphReady) _applyGain();
  }

  @override
  Future<void> setEq(EqSettings s) async {
    _eq = s;
    if (!_graphReady) return;
    final active = s.active;
    final gains = s.gains;
    for (var i = 0; i < _filters.length; i++) {
      _filters[i].gain.value = active ? gains[i].clamp(-eqMaxDb, eqMaxDb) : 0;
    }
  }

  @override
  Future<void> stop() async {
    waitingForPlaybackGesture = false;
    _outputGeneration++;
    _media?.cancelProbe();
    _media = null;
    _queuedMedia = null;
    _currentKey = null;
    _wantsPlay = false;
    if (!_graphReady) return;
    _cur.pause();
    _pendingSeek = null;
    _cur.removeAttribute('src');
    _cur.load();
    if (_queuedKey != null) unawaited(dropQueued());
    _setPlaying(false);
    LiveSpectrum.instance.reset(hold: true);
    onPosition?.call(Duration.zero);
  }

  @override
  Future<void> dispose() async {
    waitingForPlaybackGesture = false;
    if (_disposed) return;
    _outputGeneration++;
    _media?.cancelProbe();
    _media = null;
    _queuedMedia = null;
    _currentKey = null;
    _wantsPlay = false;
    _disposed = true;
    _playing = false;
    _ticker?.cancel();
    _viz?.cancel();
    if (_graphReady) {
      _cur.pause();
      _next.pause();
      _cur.removeAttribute('src');
      _next.removeAttribute('src');
      _cur.load();
      _next.load();
      _curSrc.disconnect();
      _nextSrc.disconnect();
      for (final filter in _filters) {
        filter.disconnect();
      }
      _gainNode?.disconnect();
      _analyser.disconnect();
    }
    final ctx = _ctx;
    _ctx = null;
    if (ctx == null) return;
    final owners = (_contextOwners[ctx] ?? 1) - 1;
    if (owners > 0) {
      _contextOwners[ctx] = owners;
      return;
    }
    _contextOwners.remove(ctx);
    if (_sharedContext == ctx) _sharedContext = null;
    try {
      await ctx.close().toDart;
    } catch (_) {}
  }

  /// The track currently loaded, for tests and diagnostics.
  String? get currentKey => _currentKey;

  /// A local diagnostic; never include signed stream URLs in logs or receipts.
  String? get loadedUrlForTesting =>
      _graphReady ? _cur.getAttribute('src') : null;

  bool get isPlaying => _playing;
}
