// Client-side log.
//
// The desktop build appended to <data dir>/logs/app.log so users could attach it
// to a bug report. A browser cannot write there, so lines are kept in a small
// ring buffer and shipped to the server, which owns the log dir. Values of
// Cookie / Authorization / token / password are masked first, so nothing secret
// ever leaves the tab.

import 'dart:async';
import 'dart:ui' show ErrorCallback;

import 'package:flutter/foundation.dart';

import 'backend/api.dart';

class AppLog {
  AppLog._();

  static const maxLines = 500;
  static const _flushEvery = Duration(seconds: 10);

  static final _buffer = <String>[];
  static DebugPrintCallback? _origPrint;
  static FlutterExceptionHandler? _origFlutterError;
  static ErrorCallback? _origPlatformError;
  static Timer? _timer;
  static bool _sending = false;

  /// Server-side log path, for the settings page.
  static String? get path => null;

  /// No local log folder in a browser.
  static String? get dir => null;

  /// There is no local folder to open in a browser.
  static bool openFolder() => false;

  static final _secretLine = RegExp(
    r'\b((?:set-)?cookie|(?:proxy-)?authorization)(\s*[:=]\s*)[^\n]*',
    caseSensitive: false,
  );
  static final _secretParam = RegExp(
    r'\b(\w*(?:token|password|passwd|secret))=[^&\s"\x27]+',
    caseSensitive: false,
  );
  static final _secretJson = RegExp(
    r'("\w*(?:token|password|passwd|secret)"\s*:\s*)"[^"]*"',
    caseSensitive: false,
  );

  /// Replaces credential values with ***.
  static String redact(String s) => s
      .replaceAllMapped(_secretLine, (m) => '${m[1]}${m[2]}***')
      .replaceAllMapped(_secretParam, (m) => '${m[1]}=***')
      .replaceAllMapped(_secretJson, (m) => '${m[1]}"***"');

  /// Kept for call-site compatibility; the server decides where logs land.
  static void init(String dir) {
    _timer ??= Timer.periodic(_flushEvery, (_) => flush());
  }

  /// Takes over debugPrint, FlutterError.onError and PlatformDispatcher.onError.
  static void captureErrors() {
    if (_origPrint == null) {
      _origPrint = debugPrint;
      _origFlutterError = FlutterError.onError;
      _origPlatformError = PlatformDispatcher.instance.onError;
    }
    final orig = _origPrint!;
    debugPrint = (String? message, {int? wrapWidth}) {
      orig(message, wrapWidth: wrapWidth);
      if (message != null) write('I', message);
    };
    FlutterError.onError = (details) {
      write('E', '${details.exceptionAsString()}\n${details.stack ?? ''}');
      FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      orig('Uncaught exception: $error\n$stack');
      write('E', '$error\n$stack');
      return true;
    };
  }

  /// Appends one line. [level] is I / W / E.
  static void write(String level, String message) {
    final line = '${DateTime.now().toIso8601String()} $level ${redact(message)}';
    _buffer.add(line);
    if (_buffer.length > maxLines) _buffer.removeAt(0);
  }

  /// Sends buffered lines to the server. Safe to call at any time.
  static Future<void> flush() async {
    if (_sending || _buffer.isEmpty) return;
    _sending = true;
    final batch = _buffer.toList();
    _buffer.clear();
    try {
      await Api.instance.postJson('/api/log', {'lines': batch});
    } catch (_) {
      // Offline or signed out: keep the newest lines for the next attempt.
      _buffer.insertAll(0, batch);
      if (_buffer.length > maxLines) {
        _buffer.removeRange(0, _buffer.length - maxLines);
      }
    } finally {
      _sending = false;
    }
  }

  /// Restores the callbacks from before takeover (tests).
  static void close() {
    _timer?.cancel();
    _timer = null;
    if (_origPrint case final o?) {
      debugPrint = o;
      FlutterError.onError = _origFlutterError;
      PlatformDispatcher.instance.onError = _origPlatformError;
      _origPrint = null;
    }
  }
}
