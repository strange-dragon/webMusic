// Media Session integration.
//
// The desktop build talked to MPRemoteCommandCenter / SMTC through a method
// channel. The web equivalent is the Media Session API: it feeds the OS media
// panel (and the hardware media keys on Windows, macOS, Linux and Android) with
// title, artwork and position, and routes play/pause/prev/next/seek back here.
//
// It needs a secure context (https or localhost); on plain http over the LAN the
// browser simply ignores it, so nothing else has to change.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'backend/api.dart';
import 'data.dart';
import 'state.dart';

class MediaSession {
  MediaSession(this.app);
  final AppState app;

  /// The browser exposes Media Session only where it can publish OS media
  /// controls. Do not show the feature in Settings when the API is absent.
  static bool get supportsMediaKeys => _readSession() != null;

  static web.MediaSession? _readSession() {
    try {
      // Media Session is a secure-context API. The ordinary audio player still
      // works over HTTP, but system media controls require HTTPS or localhost.
      if (!web.window.isSecureContext) return null;
      final navigator = web.window.navigator;
      if (!navigator.has('mediaSession')) return null;
      return navigator.mediaSession;
    } catch (_) {
      return null;
    }
  }

  web.MediaSession? get _session => _readSession();

  Timer? _drift;
  String? _key;
  String? _metadataSignature;
  bool? _playing;
  double? _duration;
  double _sentPos = 0;
  DateTime _sentAt = DateTime(0);

  void attach() {
    final s = _session;
    if (s == null) return;
    _bind(s);
    app.addListener(_sync);
    // Seeking and track switches don't always notify, so re-sync every second.
    _drift = Timer.periodic(const Duration(seconds: 1), (_) => _sync());
    _sync();
  }

  void detach() {
    _drift?.cancel();
    app.removeListener(_sync);
    final s = _session;
    if (s == null) return;
    for (final a in const [
      'play',
      'pause',
      'stop',
      'previoustrack',
      'nexttrack',
      'seekto',
      'seekbackward',
      'seekforward',
    ]) {
      try {
        s.setActionHandler(a, null);
      } catch (_) {}
    }
    s.metadata = null;
    s.playbackState = 'none';
  }

  void _bind(web.MediaSession s) {
    void on(String action, void Function(JSObject details) fn) {
      try {
        s.setActionHandler(action, fn.toJS);
      } catch (_) {}
    }

    on('play', (_) {
      if (!app.playing) app.togglePlay();
      _sync();
    });
    on('pause', (_) {
      if (app.playing) app.togglePlay();
      _sync();
    });
    on('stop', (_) {
      app.pause();
      app.seekTo(0);
      _sync();
    });
    on('previoustrack', (_) => app.prev());
    on('nexttrack', (_) => app.next());
    on('seekbackward', (d) {
      final requested = _num(d, 'seekOffset');
      final delta = requested != null && requested.isFinite && requested > 0
          ? requested
          : 10.0;
      app.seekTo(app.position - delta);
      _sync();
    });
    on('seekforward', (d) {
      final requested = _num(d, 'seekOffset');
      final delta = requested != null && requested.isFinite && requested > 0
          ? requested
          : 10.0;
      app.seekTo(app.position + delta);
      _sync();
    });
    on('seekto', (d) {
      final t = _num(d, 'seekTime');
      if (t != null && t.isFinite && t >= 0) app.seekTo(t);
      _sync();
    });
  }

  /// Reads a numeric field off the action details object.
  static double? _num(JSObject o, String key) {
    try {
      final v = o.getProperty(key.toJS);
      if (v.isA<JSNumber>()) return (v as JSNumber).toDartDouble;
      return null;
    } catch (_) {
      return null;
    }
  }

  void _sync() {
    final s = _session;
    if (s == null) return;
    final t = app.track;
    final pos = app.position;
    final duration = app.playbackDuration;
    final expected = _playing == true
        ? _sentPos + DateTime.now().difference(_sentAt).inMilliseconds / 1000
        : _sentPos;
    final metadataSignature =
        '${t.title}\u0000${t.artist}\u0000${t.album}\u0000${t.cover}';
    final metadataChanged = metadataSignature != _metadataSignature;
    final changed =
        t.key != _key ||
        metadataChanged ||
        app.playing != _playing ||
        duration != _duration ||
        (pos - expected).abs() >= 1.5;
    if (!changed) return;

    _metadataSignature = metadataSignature;
    _key = t.key;
    _playing = app.playing;
    _duration = duration;
    _sentPos = pos;
    _sentAt = DateTime.now();

    if (identical(t, Track.none)) {
      s.metadata = null;
      s.playbackState = 'none';
      return;
    }
    if (metadataChanged) {
      s.metadata = web.MediaMetadata(
        web.MediaMetadataInit(
          title: t.title,
          artist: t.artist,
          album: t.album.isEmpty ? 'YesPlayMusic' : t.album,
          artwork: <web.MediaImage>[
            if (t.cover.isNotEmpty)
              web.MediaImage(src: Api.instance.imageUrl(t.cover, size: 512)),
          ].toJS,
        ),
      );
    }
    s.playbackState = app.playing ? 'playing' : 'paused';
    if (duration > 0) {
      try {
        s.setPositionState(
          web.MediaPositionState(
            duration: duration,
            playbackRate: 1,
            position: pos.clamp(0, duration),
          ),
        );
      } catch (_) {
        // Some browsers reject positions outside the duration while seeking.
      }
    }
  }
}

/// Kept so call sites that logged artwork failures still compile.
@visibleForTesting
void debugMediaSession(String message) => debugPrint(message);
