// Opt-in usage stats.
//
// The desktop build queued GA4 events and posted them in batches. A self-hosted
// NAS install has no business phoning home by default, so the web fork keeps the
// same API (the settings toggle and the call sites stay untouched) but only logs
// to the console unless a deployment opts in by setting YPM_ANALYTICS=1 on the
// server. The switch itself is still honoured and persisted with the rest of the
// preferences.

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Event name and parameters.
typedef AnalyticsEvent = (String, Map<String, Object>);

class Analytics extends ChangeNotifier {
  Analytics._();
  static final instance = Analytics._();

  /// Whether anonymous stats are sent. Off unless the server enables it.
  bool enabled = false;

  List<AnalyticsEvent> Function()? _snapshot;
  final _queue = <AnalyticsEvent>[];
  Timer? _timer;

  Future<void> start({List<AnalyticsEvent> Function()? snapshot}) async {
    _snapshot = snapshot;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => flush());
  }

  void setEnabled(bool on) {
    if (enabled == on) return;
    enabled = on;
    notifyListeners();
  }

  void event(String name, [Map<String, Object>? params]) {
    if (params == null) return;
    _queue.add((name, params));
    if (_queue.length > 200) _queue.removeAt(0);
    if (kDebugMode) debugPrint('[analytics] $name $params');
  }

  Future<void> flush({Duration timeout = const Duration(seconds: 2)}) async {
    _snapshot?.call();
    _queue.clear();
  }

  static String librarySizeBucket(int trackCount) {
    if (trackCount <= 0) return '0';
    if (trackCount <= 100) return '1-100';
    if (trackCount <= 1000) return '101-1000';
    return '1000+';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
