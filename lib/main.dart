// Entry point for the web build.
//
// The desktop version opened a local log, installed an HTTP proxy override,
// started libmpv, the MCP server and the auto-updater before the first frame.
// Here all of that lives on the server, so boot is short: ask who is signed in,
// then either show the sign-in page or the app.

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'backend/api.dart';
import 'backend/native_connection.dart';
import 'backend/vfs.dart';
import 'backend/store.dart';
import 'cover_color.dart';
import 'l10n/l10n.dart';
import 'music/player.dart';
import 'log.dart';
import 'media_session.dart';
import 'pages/sign_in_page.dart';
import 'pages/native_connection_page.dart';
import 'pip/pip_controller.dart';
import 'shell.dart';
import 'shortcuts.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';

// The non-localized web brand also appears in index.html and manifest.json.
const _appName = 'webMusic';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeVfs();
  await AudioEngine.init();
  AppLog.init('');
  AppLog.captureErrors();
  AppLog.write('I', '$_appName web client starting');
  await initializeDateFormatting();
  // The home page's date line is formatted for the UI language.
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  await CoverColors.instance.preload(
    manifest
        .listAssets()
        .where((a) => a.startsWith('assets/covers/') && a.endsWith('.jpg'))
        .map((a) => a.substring('assets/covers/'.length, a.length - 4)),
  );
  runApp(const YesPlayMusic());
}

class YesPlayMusic extends StatefulWidget {
  const YesPlayMusic({super.key});

  @override
  State<YesPlayMusic> createState() => _YesPlayMusicState();
}

class _YesPlayMusicState extends State<YesPlayMusic> {
  ApiUser? _user;
  bool _checked = false;
  bool _needsConnection = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _probe();
  }

  Future<void> _probe() async {
    try {
      if (!kIsWeb) {
        await NativeConnection.instance.restore();
        if (!NativeConnection.instance.configured) {
          if (!mounted) return;
          setState(() {
            _user = null;
            _checked = true;
            _needsConnection = true;
            _bootError = null;
          });
          return;
        }
      }
      final u = await Api.instance.me();
      if (u != null) {
        if (!await Store.instance.restoreDocuments(u.id, Store.documentKeys)) {
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _user = u;
        _checked = true;
        _needsConnection = !kIsWeb && u == null;
        _bootError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _user = null;
        _checked = true;
        _needsConnection = !kIsWeb;
        _bootError = kIsWeb ? '$e' : null;
      });
    }
  }

  Future<void> _onSignedIn(ApiUser u) async {
    if (!await Store.instance.restoreDocuments(u.id, Store.documentKeys)) {
      return;
    }
    if (mounted) {
      setState(() {
        _user = u;
        _needsConnection = false;
        _bootError = null;
      });
    }
  }

  void _onSignedOut() {
    Store.instance.deactivate();
    if (!kIsWeb) unawaited(NativeConnection.instance.clear());
    setState(() {
      _user = null;
      _needsConnection = !kIsWeb;
    });
  }

  @override
  Widget build(BuildContext context) {
    // The splash and the boot error are drawn before WidgetsApp exists, so they
    // bring their own Directionality — Text has no default of its own.
    if (!_checked) {
      return const Directionality(
        textDirection: TextDirection.ltr,
        child: _Splash(),
      );
    }
    if (_bootError case final boot?) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: _BootError(message: boot, onRetry: _probe),
      );
    }
    if (_needsConnection && !kIsWeb) {
      return WidgetsApp(
        title: _appName,
        color: const Color(0xFF0B0B0D),
        debugShowCheckedModeBanner: false,
        supportedLocales: AppLocalizations.supportedLocales,
        localeListResolutionCallback: resolveAppLocale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, _) {
          syncGlobalL10n(context);
          return NativeConnectionPage(
            initialServerUrl: NativeConnection.instance.serverUrl,
            onConnected: _onSignedIn,
          );
        },
      );
    }
    final u = _user;
    if (u == null) {
      // A WidgetsApp (not Material) gives the sign-in form what a text field
      // needs — Directionality, an Overlay for selection, MediaQuery — while
      // keeping the app's own look, which is not Material.
      return WidgetsApp(
        title: _appName,
        color: const Color(0xFF0B0B0D),
        debugShowCheckedModeBanner: false,
        supportedLocales: AppLocalizations.supportedLocales,
        localeListResolutionCallback: resolveAppLocale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, _) {
          syncGlobalL10n(context);
          return SignInPage(onSignedIn: _onSignedIn);
        },
      );
    }
    return _App(key: ValueKey(u.id), user: u, onSignedOut: _onSignedOut);
  }
}

/// The whole app tree; rebuilt from scratch when the account changes.
class _App extends StatefulWidget {
  const _App({super.key, required this.user, required this.onSignedOut});

  final ApiUser user;
  final void Function() onSignedOut;

  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final state = AppState();
  late int _swatch = state.swatch;
  late String _lang = state.lang;
  late final _keys = ShortcutHandler(state);
  late final _media = MediaSession(state);
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<bool>? _sessionWatch;
  StreamSubscription<void>? _syncWatch;

  @override
  void initState() {
    super.initState();
    state.addListener(_onState);
    _keys.attach();
    _media.attach();
    pip.attach(state);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        state.onAppResume();
        unawaited(Store.instance.flush());
      },
      onHide: state.persistPlaybackResume,
    );
    state.initLocalLibrary();
    state.loadPlugins().then((_) {
      state.startPlaybackSync();
      return state.startMcpIfEnabled();
    });
    void reportConflicts() {
      if (mounted && Store.instance.conflicts.isNotEmpty) {
        showToast(L.syncConflictNotice);
      }
    }

    _syncWatch = Store.instance.changes.listen((_) => reportConflicts());
    WidgetsBinding.instance.addPostFrameCallback((_) => reportConflicts());
    _sessionWatch = Api.instance.authChanges.listen((ok) {
      if (!ok && mounted) widget.onSignedOut();
    });
  }

  /// Theme colors are globals; const widgets don't rebuild on their own.
  void _onState() {
    final swatchChanged = state.swatch != _swatch;
    final langChanged = state.lang != _lang;
    if (!swatchChanged && !langChanged) return;
    _swatch = state.swatch;
    _lang = state.lang;
    if (swatchChanged) state.applyTheme();
    if (langChanged) setState(() {});
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  @override
  void dispose() {
    _sessionWatch?.cancel();
    _syncWatch?.cancel();
    state.removeListener(_onState);
    _keys.detach();
    _media.detach();
    pip.detach(state);
    _lifecycle.dispose();
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: _appName,
      color: const Color(0xFF0B0B0D),
      debugShowCheckedModeBanner: false,
      locale: state.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveAppLocale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      builder: (context, _) {
        syncGlobalL10n(context);
        return ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            state.applyTheme();
            return KeyedSubtree(
              child: AppScope(
                state: state,
                child: DefaultTextStyle(
                  style: ts(14),
                  child: Overlay(
                    initialEntries: [
                      OverlayEntry(builder: (_) => const Shell()),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: P.ground,
      alignment: Alignment.center,
      child: tx(_appName, 20, c: P.faint),
    );
  }
}

class _BootError extends StatelessWidget {
  const _BootError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: P.ground,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          tx('无法连接服务端', 18, w: FontWeight.w700),
          const SizedBox(height: 10),
          tx(
            message,
            12,
            c: P.faint,
            w: FontWeight.w500,
            align: TextAlign.center,
            lines: 3,
          ),
          const SizedBox(height: 20),
          Btn(
            label: '重试',
            size: BtnSize.m,
            kind: BtnKind.primary,
            onTap: onRetry,
          ),
        ],
      ),
    );
  }
}
