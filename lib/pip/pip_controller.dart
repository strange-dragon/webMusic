// Keeps the mini window in step with the player.
//
// The window is a separate document, so it can't read AppState — it is pushed a
// snapshot instead. Pushing on every notification would be far too often
// (position changes 10 times a second, and quite unrelated things notify), so
// updates are keyed on a signature and only sent when the visible result would
// change.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;

import '../cache/image_cache.dart' show coverUri;
import '../data.dart';
import '../l10n/l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/misc.dart' show showToast;
import 'pip_bridge_stub.dart'
    if (dart.library.js_interop) 'pip_bridge.dart';
import 'pip_snapshot.dart';

/// The app has one window, so one controller. Created eagerly because the
/// player bar's button reads it during build.
final pip = PipController();

class PipController {
  final _bridge = PipBridge();

  /// Whether a window is open; the player bar's button shows a dot and swaps
  /// its tooltip on this.
  final ValueNotifier<bool> visible = ValueNotifier(false);

  AppState? _app;
  Timer? _tick;
  String _sig = '';

  /// ?pipPreview=1 mounts the window inside the page, which is the only way to
  /// see it in headless Chrome (there is no PiP window there).
  bool get _previewMode => Uri.base.queryParameters['pipPreview'] == '1';

  void attach(AppState app) {
    if (identical(_app, app)) return;
    _app = app;
    _bridge.setHandler(_onMessage);
    app.addListener(_maybePush);
    _tick ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _maybePush());
    if (_previewMode && !visible.value) {
      // Nothing to click in a screenshot run; show it and keep it fed.
      visible.value = true;
      _sig = '';
      _maybePush();
    }
  }

  void detach(AppState app) {
    // A different account rebuilds AppState; don't let the old one unhook the
    // new one's listener.
    if (!identical(_app, app)) return;
    if (visible.value) close();
    app.removeListener(_maybePush);
    _tick?.cancel();
    _tick = null;
    _app = null;
    _sig = '';
  }

  /// Opens the window. Call from a tap: the browser needs the click's
  /// activation, so nothing may await before this.
  void show() {
    if (_app == null) return;
    _sig = '';
    _bridge.open();
  }

  void close() {
    _bridge.close();
    visible.value = false;
    _sig = '';
  }

  void toggle() => visible.value ? close() : show();

  // ── updates ─────────────────────────────────────────────────────────────

  /// Everything the window draws, squeezed into a string. Equal strings mean
  /// the window would look identical, so nothing is sent.
  String _signature(AppState app) {
    final t = app.track;
    final lyricIndex = app.lyricIndex;
    final lyrics = pipLinesSignature(
      _line(app, lyricIndex - 1),
      _line(app, lyricIndex),
      _line(app, lyricIndex < 0 ? 0 : lyricIndex + 1),
    );
    return [
      t.key,
      t.title,
      t.artist,
      t.album,
      t.cover,
      app.playing ? 1 : 0,
      app.isLiked ? 1 : 0,
      app.volume.toStringAsFixed(3),
      app.muted ? 1 : 0,
      lyricIndex,
      app.lyricMode.name,
      lyrics,
      app.playbackDuration.round(),
      // Seconds, not the raw 10Hz value: this is what makes the stream ~1Hz.
      app.position.floor(),
      app.hasQueue ? '${app.index}/${app.queue.length}' : '-',
      _themeSignature(),
    ].join('|');
  }

  String _themeSignature() => [
    P.dark ? 1 : 0,
    ..._theme().values,
  ].join(',');

  void _maybePush() {
    final app = _app;
    if (app == null || !visible.value) return;
    final sig = _signature(app);
    if (sig == _sig) return;
    _sig = sig;
    _bridge.update(jsonEncode(_snapshot(app).toJson()));
  }

  PipSnapshot _snapshot(AppState app) {
    final t = app.track;
    final empty = !app.hasQueue;
    final i = app.lyricIndex;
    final pos = app.position;
    final dur = app.playbackDuration;
    return PipSnapshot(
      title: empty ? '' : t.title,
      artist: empty ? '' : t.artist,
      album: t.album,
      cover: empty ? '' : _coverUrl(t),
      playing: app.playing,
      muted: app.muted,
      liked: app.isLiked,
      empty: empty,
      position: pos,
      duration: dur,
      volume: app.volume,
      elapsed: fmtTime(pos),
      total: fmtTime(dur),
      index: app.index,
      count: app.queue.length,
      theme: _theme(),
      dark: P.dark,
      prev: _line(app, i - 1),
      cur: _line(app, i),
      next: _line(app, i < 0 ? 0 : i + 1),
    );
  }

  PipLine? _line(AppState app, int at) {
    final lines = app.lyricLines;
    if (at < 0 || at >= lines.length) return null;
    final l = lines[at];
    final trans = l.trans.trim();
    final wantTrans = trans.isNotEmpty && app.lyricMode == LyricMode.trans;
    final sub = trans.isNotEmpty && app.lyricMode == LyricMode.both ? trans : '';
    return PipLine(
      wantTrans ? trans : l.text,
      sub,
      l.start >= 0 ? l.start ~/ 1000 : -1,
    );
  }

  /// `coverUri` already routes local art through the server; make it absolute
  /// because the window's document has a different base.
  String _coverUrl(Track t) {
    if (t.cover.isEmpty) return '';
    final raw = coverUri(t.cover).toString();
    return Uri.base.resolve(raw).toString();
  }

  Map<String, String> _theme() {
    String c(Color x) =>
        'rgba(${(x.r * 255).round()},${(x.g * 255).round()},'
        '${(x.b * 255).round()},${x.a.toStringAsFixed(3)})';
    return {
      'ground': c(P.ground),
      'surface': c(P.surface),
      'raised': c(P.raised),
      'hover': c(P.hover),
      'line': c(P.line),
      'ink': c(P.ink),
      'muted': c(P.muted),
      'faint': c(P.faint),
      'floating': c(P.floating),
      'accent': c(accent),
    };
  }

  // ── commands from the window ────────────────────────────────────────────

  void _onMessage(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    switch (decoded['t']) {
      case 'opened':
        visible.value = true;
        _sig = '';
        _maybePush();
      case 'closed':
        visible.value = false;
        _sig = '';
      case 'blocked':
        visible.value = false;
        _sig = '';
        showToast(L.toastPipBlocked);
      case 'cmd':
        _command(decoded);
    }
  }

  void _command(Map message) {
    final app = _app;
    if (app == null) return;
    final v = (message['v'] as num?)?.toDouble();
    // Transport never makes sense without a queue; volume and mute do.
    switch (message['c']) {
      case 'toggle':
        if (app.hasQueue) app.togglePlay();
      case 'next':
        if (app.hasQueue) app.next();
      // Same rule as the player bar: past 3 seconds this restarts the song.
      case 'prev':
        if (app.hasQueue) app.prev();
      case 'like':
        if (app.hasQueue) app.toggleLike();
      case 'mute':
        app.toggleMute();
      case 'seek':
        if (v != null && app.hasQueue) app.seekTo(v);
      case 'seekBy':
        if (v != null && app.hasQueue) app.seekBy(v);
      case 'volume':
        if (v != null) app.setVolume(v.clamp(0.0, 1.0));
      case 'volumeBy':
        if (v != null) app.volumeBy(v);
    }
  }
}
