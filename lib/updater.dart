// Update check for a self-hosted deployment.
//
// A container cannot replace itself, so "auto update" changes meaning: the
// server reports the build it is running and the newest release it knows about
// (/api/version), and the settings page offers a link to the release notes. The
// auto-check toggle still exists and is persisted with the user's preferences.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'backend/api.dart';
import 'backend/store.dart';
import 'l10n/l10n.dart';
import 'system.dart';
import 'version.dart';

class Updater extends ChangeNotifier {
  Updater._();
  static final instance = Updater._();

  /// Automatically check for updates shortly after launch, then once a day.
  bool autoCheck = true;

  /// Newer version found, and where to read about it. Null when up to date.
  String? latest;
  String? latestPage;
  bool checking = false;

  String _statusKind = '';
  String _statusVer = '';

  /// Version this build reports, filled from /api/version.
  String serverVersion = appVersionWeb;

  /// Where the source is; the server can override the build-time default with
  /// YPM_REPO_URL, so a fork doesn't need a rebuild to point at itself.
  String repo = repoPage;

  String statusText(AppLocalizations l) => switch (_statusKind) {
    'checking' => l.aboutChecking,
    'new' => l.updaterNewVersion(_statusVer),
    'upToDate' => l.updaterUpToDate,
    'failed' => l.updaterCheckFailed,
    _ => '',
  };

  Timer? _timer;

  Future<void> start() async {
    try {
      final raw = Store.instance.read('updater');
      if (raw != null) {
        final j = jsonDecode(raw);
        if (j is Map && j['autoCheck'] is bool) {
          autoCheck = j['autoCheck'] as bool;
        }
      }
    } catch (_) {}
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!autoCheck) return;
    _timer = Timer(const Duration(seconds: 30), () {
      check();
      _timer = Timer.periodic(const Duration(days: 1), (_) => check());
    });
  }

  Future<void> setAutoCheck(bool on) async {
    if (autoCheck == on) return;
    autoCheck = on;
    Store.instance.write('updater', jsonEncode({'autoCheck': on}));
    notifyListeners();
    _schedule();
  }

  /// [manual] shows progress and the result on the settings page.
  Future<void> check({bool manual = false}) async {
    if (checking) return;
    checking = true;
    if (manual) _statusKind = 'checking';
    notifyListeners();
    try {
      final j = await Api.instance.version();
      serverVersion = '${j['version'] ?? appVersionWeb}';
      final r = '${j['repo'] ?? ''}';
      if (r.isNotEmpty) repo = r.replaceAll(RegExp(r'/+$'), '');
      final newest = '${j['latest'] ?? ''}';
      final page = '${j['releasePage'] ?? '$repo/releases'}';
      if (newest.isNotEmpty && compareVersions(newest, serverVersion) > 0) {
        latest = newest;
        latestPage = page.isEmpty ? '$repo/releases' : page;
        _statusKind = 'new';
        _statusVer = newest;
      } else {
        latest = latestPage = null;
        _statusKind = 'upToDate';
      }
    } catch (e) {
      _statusKind = 'failed';
      debugPrint('updater: $e');
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  /// Opens the release page for the new version (or all releases).
  void openDownload() => openExternal(latestPage ?? '$repo/releases');
}
