import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../backend/api.dart';
import '../backend/store.dart';
import '../plugin/store_status.dart';
import '../l10n/l10n.dart';
import 'server_path.dart';
import '../log.dart';
import '../media_session.dart';
import 'package:ypm_core/ypm_core.dart';
import '../music/replay_gain.dart';
import '../plugin/installer.dart';
import '../plugin/plugin_source.dart';
import 'shortcuts_tab.dart';
import '../state.dart';
import '../system.dart';
import '../updater.dart';
import '../theme.dart';
import '../ui.dart';
import 'common.dart';
import 'plugin_install.dart';
import 'plugin_settings.dart';
import 'plugin_ui.dart';

// Changing the theme rebuilds the whole tree, so the selected category lives outside
int _nav = 0;

/// Opens the "Plugins" category of Settings (used by "Add music source" in the empty library).
void openPluginSettings(AppState app) {
  _nav = 2;
  app.go('/settings');
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key}) : _supportsMediaKeys = null;

  @visibleForTesting
  const SettingsPage.withMediaKeysSupport({super.key, required bool supported})
    : _supportsMediaKeys = supported;

  final bool? _supportsMediaKeys;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _scroll = ScrollController();

  void _selectNav(int i) {
    if (_nav == i) return;
    setState(() => _nav = i);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final nav = [
      ('gear', l.settingsGeneral),
      ('keyboard', l.settingsShortcuts),
      ('plugin', l.settingsPlugins),
      ('user', l.settingsAccount),
      ('info', l.settingsAbout),
    ];
    final currentNav = _nav.clamp(0, nav.length - 1);
    return Stack(
      children: [
        Positioned(left: 40, top: 20, child: BackBtn(onTap: app.back)),
        Positioned(
          left: 38,
          top: 72,
          // Line height fixed to Archivo: CJK fallback fonts like PingFang have different line heights, so titles would jump when switching languages
          child: CjkText(
            l.navSettings,
            maxLines: 1,
            softWrap: false,
            style: ts(44, w: w800, f: F.wide),
            strutStyle: const StrutStyle(
              fontFamily: 'ArchivoWide',
              fontSize: 44,
              forceStrutHeight: true,
            ),
          ),
        ),
        Positioned(
          left: 40,
          top: 148,
          width: 200,
          child: Column(
            children: [
              for (final (i, it) in nav.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tap(
                    onTap: () => _selectNav(i),
                    builder: (_, h, _) {
                      final sel = currentNav == i;
                      final fg = sel || h ? P.ink : P.muted;
                      return AnimatedContainer(
                        duration: fast,
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: squircle(
                          20,
                          color: sel
                              ? P.raised
                              : (h
                                    ? P.surface
                                    : P.surface.withValues(alpha: 0)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: Center(
                                child: Ico(it.$1, size: 20, color: fg),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Long labels (e.g. Russian) ellipsize instead of overflowing
                            Flexible(
                              child: tx(it.$2, 15, w: w500, f: F.semi, c: fg),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          left: 280,
          right: 0,
          top: 140,
          bottom: 0,
          child: ScrollEdgeFade(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(0, 8, 40, 140),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: fadeOnly,
                layoutBuilder: (cur, prev) => Stack(
                  alignment: Alignment.topLeft,
                  children: [...prev, ?cur],
                ),
                child: switch (currentNav) {
                  0 => const _GeneralTab(key: ValueKey('general')),
                  1 => ShortcutsTab(
                    key: const ValueKey('shortcuts'),
                    supportsMediaKeys:
                        widget._supportsMediaKeys ??
                        MediaSession.supportsMediaKeys,
                  ),
                  2 => const _PluginsTab(key: ValueKey('plugins')),
                  3 => const _AccountTab(key: ValueKey('account')),
                  _ => const _AboutTab(key: ValueKey('about')),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StateConflicts extends StatelessWidget {
  const _StateConflicts();

  @override
  Widget build(BuildContext context) {
    final store = Store.instance;
    final l = context.l10n;
    return StreamBuilder<void>(
      stream: store.changes,
      builder: (context, _) {
        final conflicts = store.conflicts;
        if (conflicts.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 28),
          child: _Section(
            title: l.syncConflictTitle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tx(l.syncConflictNotice, 13, c: P.muted, lines: 4),
                const SizedBox(height: 12),
                for (final key in conflicts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        tx(switch (key) {
                          Store.playerKey => l.settingsPlayback,
                          'doc:search_history.json' => l.capHistory,
                          _ => l.settingsGeneral,
                        }, 13),
                        Btn(
                          label: l.syncKeepLocal,
                          size: BtnSize.s,
                          onTap: () => unawaited(store.keepLocal(key)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _GeneralTab extends StatelessWidget {
  const _GeneralTab({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1048),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                const _StateConflicts(),
                _Section(
                  title: l.settingsAppearance,
                  child: const _Appearance(),
                ),
                const SizedBox(height: 28),
                _Section(title: l.settingsLyrics, child: const _LyricsCard()),
                const SizedBox(height: 28),
                _Section(title: l.settingsStorage, child: const _Storage()),
              ],
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              children: [
                _Section(title: l.settingsPlayback, child: const _Playback()),
                const SizedBox(height: 28),
                _Section(title: l.settingsEqualizer, child: const _Equalizer()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeIn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tx(title, 20, w: w700, f: F.semi),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            decoration: squircle(24, color: P.surface),
            child: child,
          ),
        ],
      ),
    );
  }
}

Widget _rule() => Container(height: 1, color: P.line);

Widget _row(
  double h,
  String label,
  Widget right, {
  String hint = '',
  VoidCallback? onInfo,
}) => SizedBox(
  height: h,
  child: Row(
    children: [
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onInfo == null)
              tx(label, 15, w: w700)
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: tx(label, 15, w: w700)),
                  const SizedBox(width: 6),
                  _InfoDot(onTap: onInfo),
                ],
              ),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 4),
              tx(hint, 12, w: w500, c: P.faint),
            ],
          ],
        ),
      ),
      right,
    ],
  ),
);

/// Small info icon next to a title; opens an explanation dialog.
class _InfoDot extends StatelessWidget {
  const _InfoDot({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    semanticLabel: context.l10n.settingsReplayGain,
    onTap: onTap,
    builder: (_, h, _) => Ico('info', size: 16, color: h ? P.ink : P.faint),
  );
}

/// Explains the volume normalization modes.
void _showGainInfo(BuildContext context) {
  final l = context.l10n;
  final rows = [
    (GainMode.smart, l.gainModeSmartInfo),
    (GainMode.track, l.gainModeTrackInfo),
    (GainMode.album, l.gainModeAlbumInfo),
    (GainMode.off, l.gainModeOffInfo),
  ];
  showDialogCard(
    context,
    title: l.settingsReplayGain,
    body: (_) => ScrollEdgeFade(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tx(l.settingsReplayGainHint, 14, w: w500, c: P.muted),
            for (final (m, info) in rows) ...[
              const SizedBox(height: 18),
              tx(_gainModeName(l, m), 14, w: w700),
              const SizedBox(height: 4),
              Text(
                info,
                style: ts(14, w: w500, c: P.muted, h: 22 / 14),
              ),
            ],
            const SizedBox(height: 20),
            Text(
              l.gainModeNote,
              style: ts(12, w: w500, c: P.faint, h: 18 / 12),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final swatchNames = swatchNamesOf(l);
    final currentLang = AppLanguage.byCode(app.lang);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: _row(
            52,
            l.settingsAccentColor,
            Row(
              children: [
                for (final (i, col)
                    in (app.isDark ? swatchesDark : swatchesLight).indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Tap(
                    tip: swatchNames[i],
                    onTap: () => app.setSwatch(i),
                    builder: (_, h, _) => AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 2,
                          color: app.swatch == i
                              ? P.ink
                              : P.ink.withValues(alpha: 0),
                        ),
                      ),
                      child: AnimatedScale(
                        scale: h && app.swatch != i ? 1.12 : 1,
                        duration: const Duration(milliseconds: 260),
                        curve: bouncy,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: col,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        _rule(),
        _row(
          64,
          l.settingsLanguage,
          Builder(
            builder: (ctx) => Tap(
              onTap: () => menuBelow(
                ctx,
                MenuSpec(
                  groups: [
                    [
                      for (final lang in AppLanguage.values)
                        MenuItem(
                          '',
                          lang.displayName(l),
                          checked: currentLang.code == lang.code,
                          onTap: () => app.setLang(lang.code),
                        ),
                    ],
                  ],
                ),
              ),
              builder: (_, h, _) => AnimatedContainer(
                duration: fast,
                width: 172,
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: squircle(
                  20,
                  color: P.dark
                      ? (h ? wa(0.12) : wa(0.08))
                      : (h ? ba(0.10) : ba(0.06)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: tx(
                        currentLang.displayName(l),
                        13,
                        w: w700,
                        f: F.semi,
                      ),
                    ),
                    Ico('chevron-down', size: 16, color: P.muted),
                  ],
                ),
              ),
            ),
          ),
        ),
        _rule(),
        _row(
          64,
          l.settingsLibraryDefaultPage,
          _Pick(
            label: _libraryDefaultTabName(l, app.libraryDefaultTab),
            items: [
              for (final tab in LibraryDefaultTab.values)
                MenuItem(
                  '',
                  _libraryDefaultTabName(l, tab),
                  checked: app.libraryDefaultTab == tab,
                  onTap: () => app.setLibraryDefaultTab(tab),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String _libraryDefaultTabName(AppLocalizations l, LibraryDefaultTab tab) =>
    switch (tab) {
      LibraryDefaultTab.songs => l.tabSongs,
      LibraryDefaultTab.albums => l.tabAlbums,
      LibraryDefaultTab.playlists => l.tabPlaylists,
    };

class _LyricsCard extends StatelessWidget {
  const _LyricsCard();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(
                child: tx(
                  context.l10n.settingsMiniLyric,
                  13,
                  w: w600,
                  c: P.muted,
                ),
              ),
              Toggle(
                value: app.miniLyric,
                onChanged: (v) => app.update(() => app.miniLyric = v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Playback extends StatelessWidget {
  const _Playback();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    return Column(
      children: [
        // Audio quality is decided by each plugin in its own settings, so it's no longer here.
        // "Keep running after closing the window", "system notification on track change" and
        // "Dynamic Island" lived here too; all three drove desktop-only code the browser can't
        // reach, so they were dropped instead of being left as switches that do nothing.
        _row(
          66,
          l.settingsReplayGain,
          onInfo: () => _showGainInfo(context),
          _Pick(
            label: _gainModeName(l, app.gainMode),
            items: [
              for (final m in GainMode.values)
                MenuItem(
                  '',
                  _gainModeName(l, m),
                  checked: app.gainMode == m,
                  onTap: () => app.setGainMode(m),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String _gainModeName(AppLocalizations l, GainMode m) => switch (m) {
  GainMode.off => l.gainModeOff,
  GainMode.track => l.gainModeTrack,
  GainMode.album => l.gainModeAlbum,
  GainMode.smart => l.gainModeSmart,
};

String _eqPresetName(AppLocalizations l, EqPreset p) => switch (p) {
  EqPreset.flat => l.eqPresetFlat,
  EqPreset.pop => l.eqPresetPop,
  EqPreset.rock => l.eqPresetRock,
  EqPreset.vocal => l.eqPresetVocal,
  EqPreset.bassBoost => l.eqPresetBassBoost,
  EqPreset.trebleBoost => l.eqPresetTrebleBoost,
  EqPreset.classical => l.eqPresetClassical,
  EqPreset.jazz => l.eqPresetJazz,
  EqPreset.electronic => l.eqPresetElectronic,
  EqPreset.custom => l.eqPresetCustom,
};

/// Pill dropdown (styled like the language picker) that opens the [items] menu.
/// Long names (German, Russian) are truncated.
class _Pick extends StatelessWidget {
  const _Pick({required this.label, required this.items});
  final String label;
  final List<MenuItem> items;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (ctx) => Tap(
        onTap: () => menuBelow(ctx, MenuSpec(groups: [items])),
        builder: (_, h, _) => AnimatedContainer(
          duration: fast,
          width: 172,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: squircle(
            20,
            color: P.dark
                ? (h ? wa(0.12) : wa(0.08))
                : (h ? ba(0.10) : ba(0.06)),
          ),
          child: Row(
            children: [
              Expanded(
                child: tx(label, 13, w: w700, f: F.semi),
              ),
              Ico('chevron-down', size: 16, color: P.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Equalizer: preset and toggle, then 10 vertical sliders (dragging shows the 2px
/// accent edge line, like the volume bar). Faded and locked when off.
class _Equalizer extends StatelessWidget {
  const _Equalizer();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final eq = app.eq;
    final canReset = eq.enabled && eq.gains.any((g) => g != 0);
    return Column(
      children: [
        SizedBox(
          height: 72,
          child: Row(
            children: [
              _Pick(
                label: _eqPresetName(l, eq.preset),
                items: [
                  for (final p in EqPreset.values)
                    MenuItem(
                      '',
                      _eqPresetName(l, p),
                      checked: eq.preset == p,
                      onTap: () =>
                          app.setEq(eq.copyWith(preset: p, enabled: true)),
                    ),
                ],
              ),
              const Spacer(),
              if (canReset) ...[
                Tap(
                  onTap: () => app.setEq(
                    eq.copyWith(
                      preset: EqPreset.flat,
                      custom: eqPresetGains[EqPreset.flat],
                    ),
                  ),
                  builder: (_, h, _) => AnimatedContainer(
                    duration: fast,
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: squircle(
                      16,
                      color: h ? P.hover : const Color(0x00000000),
                    ),
                    child: tx(l.actionReset, 13, w: w700, c: P.muted),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Toggle(
                value: eq.enabled,
                onChanged: (v) => app.setEq(eq.copyWith(enabled: v)),
              ),
            ],
          ),
        ),
        _rule(),
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 16),
          child: AnimatedOpacity(
            duration: fast,
            opacity: eq.enabled ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !eq.enabled,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < eqBands.length; i++)
                    Flexible(
                      child: _EqBand(
                        freq: eqBands[i],
                        db: eq.gains[i],
                        onChanged: (v) {
                          // A band changed: switch to custom, starting from the current preset
                          final g = [...app.eq.gains];
                          g[i] = v;
                          app.setEq(
                            app.eq.copyWith(preset: EqPreset.custom, custom: g),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One equalizer band: the bar fills up or down from the 0 dB midline. Adjust by
/// dragging, tapping or scrolling; double-tap resets to 0. Steps of 0.5 dB.
class _EqBand extends StatefulWidget {
  const _EqBand({
    required this.freq,
    required this.db,
    required this.onChanged,
  });
  final int freq;
  final double db;
  final ValueChanged<double> onChanged;

  @override
  State<_EqBand> createState() => _EqBandState();
}

class _EqBandState extends State<_EqBand> {
  bool _drag = false;
  static const _h = 160.0, _w = 28.0;

  /// Trackpad travel, in logical pixels, for one 0.5 dB step.
  static const _trackpadStepPx = 20.0;

  /// Unspent trackpad travel; positive means "up" (raise the gain).
  double _trackpad = 0;

  /// The last value sent to [_EqBand.onChanged], until the parent rebuilds
  /// with it, so several steps within one frame add up.
  double? _sent;

  @override
  void didUpdateWidget(_EqBand old) {
    super.didUpdateWidget(old);
    _sent = null;
  }

  void _step(int steps) {
    final v = clampEqDb((_sent ?? widget.db) + steps * 0.5);
    if (v == (_sent ?? widget.db)) return;
    _sent = v;
    widget.onChanged(v);
  }

  /// Adds trackpad travel ([up] > 0 raises the gain) and steps once per
  /// [_trackpadStepPx]. Reversing direction drops the unspent travel.
  void _addTrackpad(double up) {
    if (up == 0) return;
    if (_trackpad != 0 && up.sign != _trackpad.sign) _trackpad = 0;
    _trackpad += up;
    final steps = (_trackpad / _trackpadStepPx).truncate();
    if (steps == 0) return;
    _trackpad -= steps * _trackpadStepPx;
    _step(steps);
  }

  void _onPointerSignal(PointerSignalEvent e) {
    // Horizontal-only scrolling (Shift+wheel, sideways swipe) isn't ours:
    // leave it to the page.
    if (e is! PointerScrollEvent || e.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      if (e.kind == PointerDeviceKind.trackpad) {
        _addTrackpad(-dy);
      } else {
        _step(dy < 0 ? 1 : -1);
      }
    });
  }

  void _setFrom(double dy) {
    final v = (1 - dy / _h) * 2 * eqMaxDb - eqMaxDb;
    final snapped = clampEqDb((v * 2).round() / 2);
    if (snapped != widget.db) widget.onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.db;
    final f = widget.freq;
    final label = db == 0
        ? '0'
        : '${db > 0 ? '+' : ''}${db == db.roundToDouble() ? db.toInt() : db}';
    // 0 dB is in the middle; higher values raise the top of the fill
    final mid = _h / 2;
    final edge = mid - db / eqMaxDb * mid;
    final top = db >= 0 ? edge : mid;
    final height = (edge - mid).abs();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 40,
          child: tx(
            label,
            12,
            w: w700,
            tnum: true,
            align: TextAlign.center,
            c: _drag ? P.ink : P.muted,
          ),
        ),
        const SizedBox(height: 8),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Listener(
            onPointerSignal: _onPointerSignal,
            // Two-finger trackpad swipes arrive as pan-zoom gestures on
            // macOS and others; claim them so the page doesn't scroll too.
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: {
                _TrackpadPanRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _TrackpadPanRecognizer
                    >(_TrackpadPanRecognizer.new, (r) {
                      r.onStart = () => _trackpad = 0;
                      // Content follows the fingers, so a downward pan is
                      // what scrolls the page up: raise the gain.
                      r.onUpdate = _addTrackpad;
                    }),
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Trackpad pans are handled above, by step, not by position.
                supportedDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.stylus,
                  PointerDeviceKind.invertedStylus,
                  PointerDeviceKind.unknown,
                },
                onTapUp: (d) => _setFrom(d.localPosition.dy),
                onDoubleTap: () => widget.onChanged(0),
                onVerticalDragStart: (d) {
                  setState(() => _drag = true);
                  _setFrom(d.localPosition.dy);
                },
                onVerticalDragUpdate: (d) => _setFrom(d.localPosition.dy),
                onVerticalDragEnd: (_) => setState(() => _drag = false),
                onVerticalDragCancel: () => setState(() => _drag = false),
                child: Container(
                  width: _w,
                  height: _h,
                  decoration: squircle(12, color: P.dark ? wa(0.06) : ba(0.05)),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      // 0 dB midline
                      Positioned(
                        left: 0,
                        right: 0,
                        top: mid - 0.5,
                        height: 1,
                        child: Container(color: P.line),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        top: top,
                        height: height,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 90),
                          color: P.dark ? wa(0.18) : ba(0.1),
                        ),
                      ),
                      if (_drag)
                        Positioned(
                          left: 6,
                          right: 6,
                          top: edge - 1,
                          height: 2,
                          child: Container(
                            decoration: squircle(1, color: accent),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        tx(
          f >= 1000 ? '${f ~/ 1000}k' : '$f',
          12,
          w: w600,
          tnum: true,
          c: P.faint,
        ),
      ],
    );
  }
}

/// Claims two-finger trackpad pans (pan-zoom events) as soon as they start,
/// so an enclosing scroll view doesn't also scroll. Reports the vertical
/// pan movement since the last update.
class _TrackpadPanRecognizer extends OneSequenceGestureRecognizer {
  _TrackpadPanRecognizer()
    : super(supportedDevices: const {PointerDeviceKind.trackpad});

  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
    invokeCallback('onStart', () => onStart?.call());
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerPanZoomUpdateEvent) {
      final dy = event.localPanDelta.dy;
      invokeCallback('onUpdate', () => onUpdate?.call(dy));
    } else if (event is PointerPanZoomEndEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'trackpad pan';
}

class _AccountTab extends StatelessWidget {
  const _AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FadeIn(
        child: Column(
          children: [
            SvgPicture.asset('icons/logo.svg', width: 96, height: 96, colorFilter: ColorFilter.mode(P.ink, BlendMode.srcIn)),
            const SizedBox(height: 12),
            tx('NAS 音乐服务', 24, w: w800, f: F.wide),
            const SizedBox(height: 40),
            const SizedBox(width: 512, child: _AccountCard()),
          ],
        ),
      ),
    );
  }
}

/// Account settings: change password, display current user info.
class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  final passwordController = TextEditingController();
  final confirmController = TextEditingController();
  final passwordFocus = FocusNode();
  final confirmFocus = FocusNode();
  bool showPassword = false;
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    passwordController.dispose();
    confirmController.dispose();
    passwordFocus.dispose();
    confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l10n;
    if (busy) return;
    final newPass = passwordController.text;
    final confirm = confirmController.text;
    if (newPass.length < 12) {
      setState(() => error = l.accountPasswordTooShort);
      return;
    }
    if (newPass != confirm) {
      setState(() => error = l.accountPasswordMismatch);
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await Api.instance.changePassword(newPass);
      setState(() {
        busy = false;
        passwordController.clear();
        confirmController.clear();
      });
      if (mounted) showToast(l.accountPasswordChanged);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final user = Api.instance.user;
    final isAdmin = user?.isAdmin ?? false;
    final currentName = user?.name ?? l.toastNotSignedIn;
    final currentId = user?.id ?? 0;

    if (!isAdmin) {
      return Tap(
        onTap: () => showToast(l.pluginAccountAdminOnly),
        builder: (_, h, _) => Container(
          padding: const EdgeInsets.all(24),
          decoration: squircle(
            16,
            color: h ? P.raised : P.surface,
            side: BorderSide(color: P.line),
          ),
          child: Column(
            children: [
              tx(l.accountAdminRequired, 15, w: w500),
              const SizedBox(height: 8),
              tx(l.accountAdminRequiredHint, 12, c: P.faint),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: squircle(
        16,
        color: P.surface,
        side: BorderSide(color: P.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tx(l.accountCurrentUser, 15, w: w700),
          const SizedBox(height: 4),
          tx(currentName, 14, w: w500),
          const SizedBox(height: 4),
          tx(l.accountUserId(currentId), 12, c: P.faint),
          const SizedBox(height: 24),
          tx(l.accountChangePassword, 15, w: w700),
          const SizedBox(height: 12),
          FieldShell(
            focus: passwordFocus,
            child: EditableText(
              controller: passwordController,
              focusNode: passwordFocus,
              obscureText: !showPassword,
              autocorrect: false,
              enableSuggestions: false,
              style: ts(14, w: w500, c: P.ink),
              cursorColor: accent,
              backgroundCursorColor: P.muted,
              selectionColor: accent.withValues(alpha: 0.35),
              cursorWidth: 2,
              cursorRadius: const Radius.circular(1),
              onSubmitted: (_) => confirmFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: 6),
          tx(l.accountNewPasswordHint, 12, c: P.faint),
          const SizedBox(height: 12),
          FieldShell(
            focus: confirmFocus,
            child: EditableText(
              controller: confirmController,
              focusNode: confirmFocus,
              obscureText: !showPassword,
              autocorrect: false,
              enableSuggestions: false,
              style: ts(14, w: w500, c: P.ink),
              cursorColor: accent,
              backgroundCursorColor: P.muted,
              selectionColor: accent.withValues(alpha: 0.35),
              cursorWidth: 2,
              cursorRadius: const Radius.circular(1),
              onSubmitted: (_) => _save(),
            ),
          ),
          const SizedBox(height: 6),
          tx(l.accountConfirmPasswordHint, 12, c: P.faint),
          const SizedBox(height: 8),
          Row(
            children: [
              Tap(
                onTap: () => setState(() => showPassword = !showPassword),
                builder: (_, h, _) => Row(
                  children: [
                    Ico(showPassword ? 'eye-off' : 'eye', size: 16, color: h ? P.ink : P.muted),
                    const SizedBox(width: 8),
                    tx(showPassword ? l.actionHide : l.actionShow, 13, w: w500, c: h ? P.ink : P.muted),
                  ],
                ),
              ),
            ],
          ),
          if (error.isNotEmpty) ...[
            const SizedBox(height: 12),
            tx(error, 12, c: const Color(0xFFE5484D), w: FontWeight.w500),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Btn(
                label: busy ? l.actionSaving : l.actionSave,
                size: BtnSize.m,
                kind: BtnKind.primary,
                onTap: busy ? null : _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AboutTab extends StatelessWidget {
  const _AboutTab({super.key});

  @override
  Widget build(BuildContext context) {
    // Logo and name sit outside the card, centered horizontally as a whole
    return SizedBox(
      width: double.infinity,
      child: FadeIn(
        child: Column(
          children: [
            Image.asset('app_icon.png', width: 96, height: 96),
            const SizedBox(height: 12),
            tx('YesPlayMusic', 24, w: w800, f: F.wide),
            const SizedBox(height: 40),
            const SizedBox(width: 512, child: _About()),
          ],
        ),
      ),
    );
  }
}

/// Version, update check, anonymous stats, project links and log files, in one card.
class _About extends StatelessWidget {
  const _About();

  // 18 between rows and dividers
  static const _gap = SizedBox(height: 18);

  static Widget _line(String label, Widget right, {String hint = ''}) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            tx(label, 15, w: w700),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: 4),
              tx(hint, 12, w: w500, c: P.faint),
            ],
          ],
        ),
      ),
      right,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final u = Updater.instance;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: squircle(24, color: P.surface),
      child: Column(
        children: [
          _line(
            l.aboutVersionPort(u.serverVersion),
            u.latest != null
                ? Btn(
                    label: l.aboutDownloadVersion(u.latest!),
                    size: BtnSize.m,
                    kind: BtnKind.primary,
                    onTap: u.openDownload,
                  )
                : Btn(
                    label: u.checking ? l.aboutChecking : l.aboutCheckUpdate,
                    size: BtnSize.m,
                    kind: BtnKind.secondary,
                    onTap: u.checking ? null : () => u.check(manual: true),
                  ),
            hint: u.statusText(l),
          ),
          _gap,
          _rule(),
          _gap,
          _line(
            l.aboutAutoCheck,
            Toggle(value: u.autoCheck, onChanged: u.setAutoCheck),
          ),
          _gap,
          _rule(),
          _gap,
          _line(
            'GitHub',
            Btn(
              label: l.aboutOpen,
              size: BtnSize.m,
              kind: BtnKind.secondary,
              onTap: () => openExternal(u.repo),
            ),
            hint: l.aboutSourcePort,
          ),
          _gap,
          _rule(),
          _gap,
          // A browser has no log folder to open; the server's output is in the
          // container log, which this page can't reach.
          if (!kIsWeb)
            _line(
              l.aboutLogs,
              Btn(
                label: l.aboutOpenFolder,
                size: BtnSize.m,
                kind: BtnKind.secondary,
                onTap: AppLog.dir == null ? null : AppLog.openFolder,
              ),
              hint: l.aboutLogsHint,
            ),
        ],
      ),
    );
  }
}

String _mb(int bytes) => formatBytes(bytes, currentLocale);

// Cache bar colours: audio, images (proxied art), covers extracted from tags,
// and everything else the volume holds.
const _cacheCover = Color(0xFF2F7DE1);
const _cacheImg = Color(0xFF6E56CF);
const _cacheAudio = Color(0xFFE0892B);
const _cacheOther = Color(0xFF7A8089);

class _Storage extends StatefulWidget {
  const _Storage();

  @override
  State<_Storage> createState() => _StorageState();
}

class _StorageState extends State<_Storage> {
  bool _loading = true, _clearing = false;
  int _audio = 0, _image = 0, _cover = 0;
  int _libTracks = 0, _libBytes = 0;

  /// Total and free bytes of the volume the data directory lives on; null when
  /// the server can't ask the OS (no `df` in a minimal image).
  int? _diskTotal, _diskFree;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  static int _num(Object? v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0);

  Future<void> _measure() async {
    try {
      final j = await Api.instance.cacheStats();
      if (!mounted) return;
      final disk = j['disk'];
      final lib = j['library'];
      setState(() {
        _audio = _num(j['audio']);
        _image = _num(j['image']);
        _cover = _num(j['cover']);
        _diskTotal = disk is Map ? _num(disk['total']) : null;
        _diskFree = disk is Map ? _num(disk['free']) : null;
        if (lib is Map) {
          _libTracks = _num(lib['tracks']);
          _libBytes = _num(lib['bytes']);
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _clear() async {
    final l = context.l10n;
    final cache = _audio + _image + _cover;
    final ok = await confirmAction(
      context,
      icon: 'close',
      title: l.storageClearTitle(_mb(cache)),
      message: l.storageClearMessage,
      action: l.actionClear,
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _clearing = true);
    try {
      await Api.instance.clearCache();
    } catch (_) {
      // A failed clear still refreshes the numbers below, so the panel never
      // keeps claiming bytes that are gone.
    }
    if (mounted) await context.appRead.clearLocalCaches();
    if (!mounted) return;
    showToast(L.storageCleared(_mb(cache)));
    setState(() => _clearing = false);
    await _measure();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cache = _audio + _image + _cover;
    final total = _diskTotal;
    final free = _diskFree;
    final known = total != null && total > 0 && free != null;
    // Headline is the volume, not the cache: on a NAS this is the space the
    // share was given, and the caches below are a slice of it.
    final used = known ? total - free : cache;
    final other = known ? (used - cache).clamp(0, used) : 0;
    final denom = known ? total : (cache > 0 ? cache : 1);
    final segs = <(double, Color)>[
      if (_audio / denom > 0.002) (_audio / denom, _cacheAudio),
      if (_image / denom > 0.002) (_image / denom, _cacheImg),
      if (_cover / denom > 0.002) (_cover / denom, _cacheCover),
      if (other / denom > 0.002) (other / denom, _cacheOther),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              tx(_loading ? '—' : _mb(used), 32, w: w900, f: F.wide, tnum: true),
              if (known && !_loading) ...[
                const SizedBox(width: 10),
                tx(l.storageDiskTotal(_mb(total)), 13, w: w600, c: P.faint),
              ],
            ],
          ),
          const SizedBox(height: 20),
          // A plain progress bar: segments butt end to end, only the two ends of the whole bar are rounded.
          // Whatever the segments don't cover stays in the track colour, so free space reads as empty.
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(5),
            child: Container(
              height: 10,
              color: P.raised,
              child: LayoutBuilder(
                builder: (context, c) {
                  final sum = segs.fold<double>(0, (s, e) => s + e.$1);
                  final scale = sum > 1.0 ? 1.0 / sum : 1.0;
                  return Row(
                    children: [
                      for (final seg in segs)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 600),
                          curve: smooth,
                          width: c.maxWidth * (seg.$1 * scale).clamp(0.0, 1.0),
                          color: seg.$2,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 15),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _legend(_cacheAudio, l.storageAudio(_mb(_audio))),
              _legend(_cacheImg, l.storageImage(_mb(_image))),
              _legend(_cacheCover, l.storageCover(_mb(_cover))),
              if (other > 0) _legend(_cacheOther, l.storageOther(_mb(other))),
            ],
          ),
          if (known || _libTracks > 0) ...[
            const SizedBox(height: 12),
            tx(
              [
                if (known) l.storageFree(_mb(free)),
                if (_libTracks > 0)
                  l.storageLibrary(_libTracks, _mb(_libBytes)),
              ].join(' · '),
              12,
              w: w600,
              c: P.muted,
            ),
          ],
          const SizedBox(height: 16),
          Btn(
            label: _clearing ? l.storageClearing : l.storageClearCache,
            size: BtnSize.m,
            kind: BtnKind.secondary,
            enabled: !_clearing && cache > 0,
            onTap: _clear,
          ),
        ],
      ),
    );
  }

  Widget _legend(Color c, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      tx(label, 12, w: w600, c: P.muted),
    ],
  );
}

// ───────────── Plugin settings page (Sketch final "v31 / 设置 · 插件（卡片）") ─────────────

const _docsUrl =
    'https://github.com/qier222/YesPlayMusic/blob/main/docs/plugins.md';

void _openPluginsDir() {
  // Plugins live on the NAS. Copy the real path returned by the server; there
  // is no client-side folder that a browser can open.
  final dir = PluginSource.serverPluginDir;
  if (dir.isEmpty) {
    showToast('尚未获取 NAS 插件目录');
    return;
  }
  Clipboard.setData(ClipboardData(text: dir));
  showToast('已复制 NAS 插件目录：$dir');
}

/// "Check for updates" in a plugin's menu: reports the result in a toast; a new version shows on the card.
Future<void> _checkPluginUpdate(AppState app, String id, String name) async {
  try {
    final v = await app.checkPluginUpdate(id);
    showToast(
      v == null
          ? L.pluginUpToDate(name)
          : L.pluginUpdateFoundToast(name, versionLabel(v)),
    );
  } on InstallError catch (e) {
    showToast(L.pluginUpdateCheckFailed(e.message));
  }
}

Future<void> _reloadPlugins(AppState app) async {
  await app.loadPlugins();
  showToast(L.pluginsLoadedToast(app.plugins.length));
}

Future<void> _uninstall(
  BuildContext context,
  String id,
  String name,
  String dir,
) async {
  final app = context.appRead;
  final l = context.l10n;
  final ok = await confirmAction(
    context,
    icon: 'trash',
    title: l.pluginUninstallTitle(name),
    message: l.pluginUninstallMessage,
    action: l.actionUninstall,
    danger: true,
  );
  if (!ok) return;
  await app.uninstallPlugin(id, dir);
  showToast(L.pluginUninstalled(name));
}

class _PluginsTab extends StatefulWidget {
  const _PluginsTab({super.key});

  @override
  State<_PluginsTab> createState() => _PluginsTabState();
}

class _PluginsTabState extends State<_PluginsTab> {
  /// false: installed; true: official plugins.
  bool _official = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.appRead.checkPluginUpdates();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final cards = <Widget>[
      const _LocalCard(),
      for (final s in app.plugins) _RunningCard(plugin: s),
      for (final e in app.disabledPlugins.entries)
        _DisabledCard(dir: e.key, manifest: e.value),
      for (final e in app.pluginErrors.entries)
        _FailedCard(dir: e.key, reason: e.value),
      if (app.plugins.isEmpty &&
          app.disabledPlugins.isEmpty &&
          app.pluginErrors.isEmpty)
        const _EmptyCard(),
    ];
    final installed =
        1 +
        app.plugins.length +
        app.disabledPlugins.length +
        app.pluginErrors.length;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1048),
      child: FadeIn(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                tx(context.l10n.settingsPlugins, 20, w: w700, f: F.semi),
                const Spacer(),
                if (canManage)
                  Btn(
                    label: context.l10n.pluginInstallTitle,
                    size: BtnSize.m,
                    kind: BtnKind.primary,
                    onTap: () => showInstallPlugin(context),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            const _SourcePicker(),
            const SizedBox(height: 40),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _TextTab(
                  label: context.l10n.pluginTabInstalled,
                  count: installed,
                  selected: !_official,
                  onTap: () => setState(() => _official = false),
                ),
                const SizedBox(width: 32),
                _TextTab(
                  label: context.tr('插件商店', 'Plugin store'),
                  selected: _official,
                  onTap: () => setState(() => _official = true),
                ),
                const Spacer(),
                if (canManage) ...[
                  Btn(
                    label: '复制服务端目录',
                    icon: 'copy',
                    size: BtnSize.s,
                    onTap: _openPluginsDir,
                  ),
                  const SizedBox(width: 8),
                  Btn(
                    label: context.l10n.actionReload,
                    icon: 'refresh',
                    size: BtnSize.s,
                    onTap: () => _reloadPlugins(app),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 20),
            if (_official)
              const _StoreView()
            else
              for (var i = 0; i < cards.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[i]),
                      const SizedBox(width: 16),
                      Expanded(
                        child: i + 1 < cards.length
                            ? cards[i + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ],
            const SizedBox(height: 24),
            Row(
              children: [
                tx(context.l10n.pluginThirdPartyHint, 13, w: w500, c: P.faint),
                const SizedBox(width: 12),
                Tap(
                  onTap: () => openExternal(_docsUrl),
                  builder: (_, h, _) => tx(
                    context.l10n.pluginDevDocs,
                    13,
                    w: w600,
                    c: h ? P.ink : accent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Installed / Official plugins" text tab followed by a count.
class _TextTab extends StatelessWidget {
  const _TextTab({
    required this.label,
    this.count,
    required this.selected,
    required this.onTap,
  });
  final String label;

  /// Shown after the label; null shows none.
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      builder: (_, h, _) {
        final c = selected || h ? P.ink : (P.dark ? wa(0.4) : ba(0.4));
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            tx(label, 20, w: w700, f: F.semi, c: c),
            if (count != null) ...[
              const SizedBox(width: 6),
              tx('$count', 13, w: w600, c: selected ? P.faint : c, tnum: true),
            ],
          ],
        );
      },
    );
  }
}

/// The plugin store: official plugins and the community plugins published on
/// GitHub with the `yesplaymusic-plugin` topic, searchable, with install /
/// update buttons. Installing opens the usual permission review first.
class _StoreView extends StatefulWidget {
  const _StoreView();

  @override
  State<_StoreView> createState() => _StoreViewState();
}

class _StoreViewState extends State<_StoreView> {
  PluginStore? _store;
  String? _failure;
  var _loading = true;
  final _query = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() => _loading = true);
    try {
      final store = await Api.instance.pluginStore(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _store = store;
        _failure = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = '$e'.replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  bool _matches(StorePlugin p, String q) =>
      q.isEmpty ||
      p.name.toLowerCase().contains(q) ||
      p.description.toLowerCase().contains(q) ||
      p.author.toLowerCase().contains(q) ||
      p.id.toLowerCase().contains(q);

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final store = _store;
    // id -> installed version, for plugins that are on but also switched off.
    final installed = <String, String>{
      for (final s in app.plugins) s.id: s.manifest.info.version,
      for (final m in app.disabledPlugins.values) m.id: m.info.version,
    };

    // Nothing from the server (offline, or GitHub unreachable): the official
    // plugins are still installable.
    if (store == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_loading)
            tx(context.tr('正在读取插件列表…', 'Loading plugins…'), 13, w: w500, c: P.faint)
          else ...[
            Row(
              children: [
                Flexible(
                  child: tx(
                    context.tr(
                      '无法读取插件商店（$_failure），下面只列出官方插件。',
                      'Could not load the store ($_failure); only the official plugins are shown.',
                    ),
                    13,
                    w: w500,
                    c: P.faint,
                    lines: 2,
                  ),
                ),
                const SizedBox(width: 12),
                Btn(
                  label: context.tr('重试', 'Retry'),
                  icon: 'refresh',
                  size: BtnSize.s,
                  onTap: _load,
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _OfficialGrid(),
          ],
        ],
      );
    }

    final q = _query.text.trim().toLowerCase();
    final shown = [
      for (final p in store.plugins)
        if (_matches(p, q)) p,
    ];
    final cards = <Widget>[
      for (final p in shown)
        _StoreCard(
          plugin: p,
          status: storeStatus(
            installedVersion: installed[p.id],
            installedOrigin: app.pluginUpdateOrigin(p.id),
            link: p.link,
            version: p.version,
          ),
          installedVersion: installed[p.id],
          canManage: canManage,
        ),
      if (canManage && q.isEmpty) const _LinkInstallCard(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: FieldShell(
                focus: _focus,
                height: 44,
                child: Row(
                  children: [
                    Ico('search', size: 16, color: P.faint),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InputBox(
                        controller: _query,
                        focusNode: _focus,
                        placeholder: context.tr(
                          '搜索插件（名称、说明、作者）',
                          'Search plugins (name, description, author)',
                        ),
                        size: 14,
                      ),
                    ),
                    if (_query.text.isNotEmpty)
                      Tap(
                        tip: context.l10n.actionClear,
                        onTap: _query.clear,
                        builder: (_, h, _) =>
                            Ico('close', size: 16, color: h ? P.ink : P.muted),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Btn(
              label: context.l10n.actionReload,
              icon: 'refresh',
              size: BtnSize.s,
              enabled: !_loading,
              onTap: () => _load(refresh: true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        tx(
          context.tr(
            '官方插件由 YesPlayMusic 提供；社区插件由第三方开发，未经审核，安装前请仔细查看它请求的权限。',
            'Official plugins come from YesPlayMusic. Community plugins are written by third parties and are not reviewed: check the permissions they ask for before installing.',
          ),
          12,
          w: w500,
          c: P.faint,
          lines: 2,
        ),
        if (store.error.isNotEmpty) ...[
          const SizedBox(height: 6),
          tx(
            context.tr(
              '社区插件列表可能不完整：${store.error}',
              'The community list may be incomplete: ${store.error}',
            ),
            12,
            w: w500,
            c: P.faint,
          ),
        ],
        const SizedBox(height: 20),
        if (shown.isEmpty)
          tx(
            context.tr('没有找到匹配的插件。', 'No plugin matches.'),
            14,
            w: w500,
            c: P.faint,
          )
        else
          for (var i = 0; i < cards.length; i += 3) ...[
            if (i > 0) const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 3; j++) ...[
                    if (j > i) const SizedBox(width: 16),
                    Expanded(
                      child: j < cards.length ? cards[j] : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
      ],
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({
    required this.plugin,
    required this.status,
    required this.installedVersion,
    required this.canManage,
  });

  final StorePlugin plugin;
  final StoreStatus status;

  /// Version of the installed plugin with the same id, or null.
  final String? installedVersion;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final p = plugin;
    final have = installedVersion;
    final update = status == StoreStatus.updatable;
    final replace = status == StoreStatus.otherSource;
    final Widget action;
    if (status == StoreStatus.installed) {
      action = SizedBox(
        height: 32,
        child: Row(
          children: [
            Ico('check', size: 16, color: P.faint),
            const SizedBox(width: 4),
            tx(context.l10n.pluginTabInstalled, 13, w: w500, c: P.faint),
          ],
        ),
      );
    } else if (!canManage) {
      action = tx(
        context.tr('需 NAS 管理员安装', 'Ask the NAS admin to install'),
        12,
        w: w500,
        c: P.faint,
      );
    } else if (!p.compatible) {
      action = Btn(
        label: context.l10n.actionInstall,
        size: BtnSize.s,
        enabled: false,
        tip: context.tr(
          '需要 ${p.minAppVersion} 及以上版本的应用',
          'Needs app version ${p.minAppVersion} or newer',
        ),
      );
    } else {
      action = Btn(
        label: update
            ? context.tr('更新', 'Update')
            : replace
            ? context.tr('替换', 'Replace')
            : context.l10n.actionInstall,
        size: BtnSize.s,
        kind: BtnKind.primary,
        onTap: () => showInstallPlugin(context, link: p.link),
      );
    }
    final meta = [
      if (p.stars > 0) '★ ${p.stars}',
      versionLabel(p.version),
      if (p.updatedAt.isNotEmpty) p.updatedAt,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: squircle(24, color: P.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PluginIcon(
                id: p.id,
                name: p.name,
                image: p.iconUrl.isEmpty
                    ? null
                    : Api.instance.imageUrl(p.iconUrl, size: 96),
              ),
              const Spacer(),
              action,
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Flexible(child: tx(p.name, 16, w: w600, lines: 1)),
              const SizedBox(width: 8),
              tx(
                p.official
                    ? context.tr('官方', 'Official')
                    : context.tr('社区', 'Community'),
                11,
                w: w600,
                c: p.official ? accent : P.faint,
              ),
            ],
          ),
          const SizedBox(height: 4),
          tx(p.description, 13, w: w500, c: P.faint, lines: 2),
          const SizedBox(height: 10),
          tx(
            [
              if (p.author.isNotEmpty) p.author,
              if (meta.isNotEmpty) meta,
            ].join(' · '),
            12,
            w: w500,
            c: P.faint,
            lines: 1,
          ),
          if (have != null && replace) ...[
            const SizedBox(height: 4),
            tx(
              context.tr(
                '已安装另一个同 ID 的插件（${versionLabel(have)}），安装会替换它',
                'A different plugin with the same id is installed (${versionLabel(have)}); installing replaces it',
              ),
              12,
              w: w500,
              c: P.faint,
              lines: 2,
            ),
          ],
          if (have != null && update) ...[
            const SizedBox(height: 4),
            tx(
              context.tr(
                '已安装 ${versionLabel(have)}，有新版本',
                'Installed ${versionLabel(have)}, update available',
              ),
              12,
              w: w500,
              c: accent,
            ),
          ],
        ],
      ),
    );
  }
}

/// Official plugins: three per row, the last one is "Install from link".
class _OfficialGrid extends StatelessWidget {
  const _OfficialGrid();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final ids = {
      for (final s in app.plugins) s.id,
      for (final m in app.disabledPlugins.values) m.id,
    };
    final cards = <Widget>[
      for (final o in officialPlugins)
        _OfficialCard(plugin: o, installed: ids.contains(o.id)),
      if (Api.instance.user?.isAdmin ?? false) const _LinkInstallCard(),
    ];
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 3) ...[
          if (i > 0) const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + 3; j++) ...[
                  if (j > i) const SizedBox(width: 16),
                  Expanded(
                    child: j < cards.length
                        ? cards[j]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OfficialCard extends StatelessWidget {
  const _OfficialCard({required this.plugin, required this.installed});
  final OfficialPlugin plugin;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final o = plugin;
    final canManage = Api.instance.user?.isAdmin ?? false;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: squircle(24, color: P.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PluginIcon(id: o.id, name: o.name, bundled: true),
              const Spacer(),
              if (installed)
                SizedBox(
                  height: 32,
                  child: Row(
                    children: [
                      Ico('check', size: 16, color: P.faint),
                      const SizedBox(width: 4),
                      tx(
                        context.l10n.pluginTabInstalled,
                        13,
                        w: w500,
                        c: P.faint,
                      ),
                    ],
                  ),
                )
              else if (canManage)
                Btn(
                  label: context.l10n.actionInstall,
                  size: BtnSize.s,
                  kind: BtnKind.primary,
                  enabled: o.link.isNotEmpty,
                  tip: o.link.isEmpty ? context.l10n.pluginComingSoon : null,
                  onTap: () => showInstallPlugin(context, link: o.link),
                )
              else
                tx('需 NAS 管理员安装', 12, w: w500, c: P.faint),
            ],
          ),
          const SizedBox(height: 20),
          tx(o.name, 16, w: w600),
          const SizedBox(height: 4),
          tx(o.descOf(context.l10n), 13, w: w500, c: P.faint),
        ],
      ),
    );
  }
}

class _LinkInstallCard extends StatelessWidget {
  const _LinkInstallCard();

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: () => showInstallPlugin(context),
      builder: (_, h, p) => PressScale(
        pressed: p,
        child: AnimatedContainer(
          duration: fast,
          padding: const EdgeInsets.all(24),
          decoration: squircle(
            24,
            color: h ? P.surface : null,
            side: BorderSide(color: P.dark ? wa(0.12) : ba(0.12)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: P.dark ? wa(0.08) : ba(0.06),
                  shape: BoxShape.circle,
                ),
                child: Ico('link', size: 24),
              ),
              const SizedBox(height: 20),
              tx(context.l10n.pluginInstallFromLink, 16, w: w600),
              const SizedBox(height: 4),
              tx(
                context.l10n.pluginInstallFromLinkHint,
                13,
                w: w500,
                c: P.faint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Music source: a row of radio pills after "Music source"; the selected one has a white round background with a check.
class _SourcePicker extends StatelessWidget {
  const _SourcePicker();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: Center(
            child: tx(context.l10n.sourceMusicSource, 14, w: w600, c: P.muted),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in musicSources(app))
                _SourcePill(
                  id: s.id,
                  name: s.name,
                  selected: app.sourceId == s.id,
                  onTap: () => useSource(app, s.id, s.name),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill({
    required this.id,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String id, name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final line = sourceLine(context.app, id);
    return Tap(
      onTap: onTap,
      tip: line.text.isEmpty ? null : line.text,
      builder: (_, h, p) => PressScale(
        pressed: p,
        child: AnimatedContainer(
          duration: fast,
          height: 44,
          padding: const EdgeInsets.only(left: 13, right: 18),
          decoration: squircle(
            22,
            color: selected || h
                ? (P.dark ? wa(0.12) : ba(0.08))
                : (P.dark ? wa(0.06) : ba(0.04)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: fast,
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? P.ink : null,
                  border: selected
                      ? null
                      : Border.all(
                          color: P.dark ? wa(0.3) : ba(0.3),
                          width: 1.5,
                        ),
                ),
                child: selected
                    ? Ico('check', size: 16, color: P.ground)
                    : null,
              ),
              const SizedBox(width: 10),
              SourceIcon(id: id, name: name, size: 24),
              const SizedBox(width: 8),
              tx(name, 14, w: selected ? w600 : w500),
              if (line.color != null) ...[
                const SizedBox(width: 8),
                Ico('warning', size: 16, color: line.color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A status line at the bottom left of the card.
typedef _Status = ({String icon, String text, Color? color});

/// Plugin card (option A info card): icon, name, badges, author, switch; description and capabilities;
/// status at the bottom, "Settings" and a more menu. Two cards in the same row have the same height.
class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.icon,
    required this.name,
    required this.author,
    required this.status,
    this.badges = const [],
    this.dim = false,
    this.description = '',
    this.error,
    this.actions = const [],
    this.onSettings,
    this.menu,
  });
  final Widget icon;
  final String name, author, description;
  final List<Widget> badges;
  final bool dim;
  final String? error;
  final _Status status;
  final List<Widget> actions;
  final VoidCallback? onSettings;
  final MenuSpec Function()? menu;

  @override
  Widget build(BuildContext context) {
    final sc = status.color ?? P.faint;
    return Container(
      decoration: squircle(24, color: P.surface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    icon,
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: tx(
                                  name,
                                  16,
                                  w: w700,
                                  c: dim ? P.muted : P.ink,
                                ),
                              ),
                              for (final b in badges) ...[
                                const SizedBox(width: 6),
                                b,
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          tx(author, 13, w: w500, c: P.faint),
                        ],
                      ),
                    ),
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  CjkText(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ts(13, w: w500, c: P.muted, h: 20 / 13),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 16),
                  CjkText(
                    error!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: ts(13, w: w500, c: errorColor, h: 20 / 13),
                  ),
                ],
              ],
            ),
          ),
          const Spacer(),
          Container(height: 1, color: P.dark ? wa(0.06) : P.line),
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Ico(status.icon, size: 16, color: sc),
                  const SizedBox(width: 8),
                  Expanded(
                    child: tx(status.text, 13, w: w500, c: sc),
                  ),
                  for (final a in actions) ...[a, const SizedBox(width: 8)],
                  if (onSettings != null) ...[
                    Btn(
                      label: context.l10n.navSettings,
                      icon: 'gear',
                      size: BtnSize.s,
                      onTap: onSettings,
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (menu != null)
                    Builder(
                      builder: (ctx) => IconBtn(
                        'more',
                        size: BtnSize.s,
                        tip: context.l10n.actionMore,
                        onTap: () => menuBelow(ctx, menu!()),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Local music: the built-in music source, can't be disabled.
class _LocalCard extends StatelessWidget {
  const _LocalCard();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final isCurrent = app.sourceId == 'local';
    final albums = app.libraryAlbums.length;

    return _PluginCard(
      icon: SourceIcon(id: 'local', name: l.sourceLocal, size: 48),
      name: l.sourceLocal,
      badges: [
        UiBadge(l.sourceBuiltIn),
        if (isCurrent) UiBadge(l.sourceInUse, accented: true),
      ],
      author: 'YesPlayMusic',
      description: l.sourceLocalDesc,
      status: (
        icon: 'folder',
        text: app.scanning
            ? scanningLabel(app)
            : app.musicFolders.isEmpty
            ? l.sourceNoFolders
            : l.sourceFolderAlbums(app.musicFolders.length, albums),
        color: null,
      ),
      onSettings: () => _showLocalSettings(context),
      menu: canManage
          ? () => MenuSpec(
              groups: [
                [
                  MenuItem(
                    'plus',
                    l.sourceAddFolderEllipsis,
                    onTap: () => _addFolder(context, app),
                  ),
                  if (app.scanning)
                    MenuItem('close', l.sourceCancelScan, onTap: app.cancelScan)
                  else
                    MenuItem('repeat', l.sourceRescan, onTap: app.rescanLibrary),
                ],
              ],
            )
          : null,
    );
  }
}

Future<void> _addFolder(BuildContext context, AppState app) async {
  final dir = await askServerFolder(context);
  if (dir != null) await app.addMusicFolder(dir);
}

/// Local music settings: folders to scan.
void _showLocalSettings(BuildContext context) {
  final l = context.l10n;
  showDialogCard(
    context,
    title: l.sourceLocal,
    width: 520,
    body: (_) => ListenableBuilder(
      listenable: context.appRead,
      builder: (ctx, _) {
        final app = context.appRead;
        final l = ctx.l10n;
        final canManage = Api.instance.user?.isAdmin ?? false;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            sectionLabel(l.sourceMusicFolders),
            const SizedBox(height: 8),
            if (app.musicFolders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: tx(l.sourceNoFoldersAdded, 13, w: w500, c: P.muted),
              ),
            Flexible(
              child: ScrollEdgeFade(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final f in app.musicFolders)
                        SizedBox(
                          height: 44,
                          child: Row(
                            children: [
                              Ico('folder', size: 16, color: P.faint),
                              const SizedBox(width: 10),
                              Expanded(
                                child: tx(
                                  f,
                                  13,
                                  w: w500,
                                  c: P.muted,
                                ),
                              ),
                              if (!app.scanning &&
                                  app.unreadableFolders.contains(f)) ...[
                                const SizedBox(width: 12),
                                Flexible(
                                  child: tx(
                                    l.sourceFolderUnreadable,
                                    12,
                                    w: w500,
                                    c: warnColor,
                                  ),
                                ),
                              ],
                              const SizedBox(width: 12),
                              if (canManage)
                                IconBtn(
                                  'close',
                                  size: BtnSize.s,
                                  tip: l.sourceStopScanningFolder,
                                  onTap: () => app.removeMusicFolder(f),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (canManage)
              Row(
                children: [
                  Btn(
                    label: l.sourceAddFolder,
                    icon: 'plus',
                    size: BtnSize.s,
                    onTap: () => _addFolder(context, app),
                  ),
                  const SizedBox(width: 8),
                  Btn(
                    label: app.scanning ? l.sourceScanning : l.sourceRescan,
                    icon: 'refresh',
                    size: BtnSize.s,
                    enabled: !app.scanning,
                    onTap: app.rescanLibrary,
                  ),
                  if (app.scanning) ...[
                    const SizedBox(width: 8),
                    Btn(
                      label: l.sourceCancelScan,
                      size: BtnSize.s,
                      onTap: app.cancelScan,
                    ),
                  ],
                ],
              )
            else
              tx('曲库目录由 NAS 管理员统一管理', 12, w: w500, c: P.faint),
            if (canManage) ...[
              const SizedBox(height: 20),
              const _AutoScrape(),
            ],
          ],
        );
      },
    ),
  );
}

/// Buttons that scrape the whole library in the background (albums: cover,
/// introduction and track list; lyrics), with progress.
class _AutoScrape extends StatefulWidget {
  const _AutoScrape();

  @override
  State<_AutoScrape> createState() => _AutoScrapeState();
}

class _AutoScrapeState extends State<_AutoScrape> {
  Map<String, Object?> _status = const {};
  Timer? _timer;
  bool _wasRunning = false;

  @override
  void initState() {
    super.initState();
    unawaited(_poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final s = await Api.instance.autoScrapeStatus();
      if (!mounted) return;
      final running = s['running'] == true;
      setState(() => _status = s);
      // Show what the run changed.
      if (_wasRunning && !running && ((s['applied'] as num?) ?? 0) > 0) {
        unawaited(context.app.loadLibrary());
      }
      _wasRunning = running;
      _timer?.cancel();
      if (running) _timer = Timer(const Duration(seconds: 2), _poll);
    } catch (_) {
      // The next tap or visit tries again.
    }
  }

  Future<void> _start(String kind) async {
    try {
      await Api.instance.startAutoScrape(kind);
    } catch (_) {
      // Already running: just follow its progress.
    }
    _wasRunning = true;
    await _poll();
  }

  String _text(BuildContext context) {
    final s = _status;
    final done = (s['done'] as num?)?.toInt() ?? 0;
    final total = (s['total'] as num?)?.toInt() ?? 0;
    final applied = (s['applied'] as num?)?.toInt() ?? 0;
    final what = s['kind'] == 'lyrics'
        ? context.tr('歌词', 'lyrics')
        : context.tr('专辑信息', 'album info');
    if (s['running'] == true) {
      final current = '${s['current'] ?? ''}';
      final tail = current.isEmpty ? '' : '  $current';
      return context.tr(
        '正在补全$what：$done / $total，已更新 $applied$tail',
        'Filling in $what: $done / $total, $applied updated$tail',
      );
    }
    if (s['error'] != null) {
      return context.tr('自动刮削出错：${s['error']}', 'Automatic scrape failed: ${s['error']}');
    }
    if (done > 0) {
      return context.tr(
        '上次补全$what：处理 $done 项，更新 $applied 项',
        'Last run ($what): $done checked, $applied updated',
      );
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final running = _status['running'] == true;
    final text = _text(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Btn(
              label: context.tr('自动刮削专辑信息', 'Auto-scrape album info'),
              icon: 'refresh',
              size: BtnSize.s,
              enabled: !running,
              onTap: () => _start('albums'),
            ),
            const SizedBox(width: 8),
            Btn(
              label: context.tr('自动补全歌词', 'Auto-fill lyrics'),
              icon: 'refresh',
              size: BtnSize.s,
              enabled: !running,
              onTap: () => _start('lyrics'),
            ),
            if (running) ...[
              const SizedBox(width: 8),
              Btn(
                label: context.tr('停止', 'Stop'),
                size: BtnSize.s,
                onTap: () async {
                  await Api.instance.cancelAutoScrape();
                  await _poll();
                },
              ),
            ],
          ],
        ),
        if (text.isNotEmpty) ...[
          const SizedBox(height: 8),
          tx(text, 12, w: w500, c: P.faint),
        ],
      ],
    );
  }
}

/// A running plugin.
class _RunningCard extends StatelessWidget {
  const _RunningCard({required this.plugin});
  final PluginSource plugin;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final s = plugin;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final mf = s.manifest;
    final name = s.tr(s.info.name);
    final isCurrent = app.sourceId == s.id;
    final account = app.accounts[s.id];
    final update = app.pluginUpdates[s.id];
    final origin = app.pluginUpdateOrigin(s.id);
    final ver = versionLabel(s.info.version);
    final missing = missingServer(mf, s.setting);
    final _Status status = update != null
        ? (
            icon: 'download',
            text: l.pluginUpdateAvailable(versionLabel(update)),
            color: null,
          )
        : missing != null
        ? (
            icon: 'warning',
            text: l.pluginNeedSetting(
              missing.label.isEmpty ? missing.key : s.tr(missing.label),
            ),
            color: warnColor,
          )
        : account != null
        ? (icon: 'user', text: l.pluginSignedInAs(account.name), color: null)
        : s.can(Op.signIn)
        ? (icon: 'user', text: l.stateNotSignedIn, color: null)
        : (
            icon: 'globe',
            text: hostsText(mf, short: true, l10n: l),
            color: null,
          );
    void settings() => showPluginSettings(context, mf, s.dir, running: s);
    Future<void> disable() async {
      await app.setPluginEnabled(s.id, false);
      showToast(L.pluginDisabledToast(name));
    }

    return _PluginCard(
      icon: PluginIcon(id: s.id, name: name, image: pluginIconPath(mf, s.dir)),
      name: name,
      badges: [
        if (ver.isNotEmpty) UiBadge(ver),
        if (isCurrent) UiBadge(l.sourceInUse, accented: true),
        if (update != null) UiBadge(l.pluginHasUpdate, accented: true),
      ],
      author: mf.author.isEmpty ? s.id : mf.author,
      description: s.tr(mf.description),
      status: status,
      actions: [
        if (canManage && update != null && origin != null)
          Btn(
            label: l.actionUpdate,
            size: BtnSize.s,
            onTap: () => showInstallPlugin(context, link: origin),
          ),
      ],
      onSettings: settings,
      menu: () => MenuSpec(
        groups: [
          [
            if (canManage && s.can(Op.signIn))
              MenuItem(
                'user',
                account == null ? l.pluginSignInAccount : l.actionSignOut,
                onTap: () => account == null
                    ? app.signIn(s)
                    : confirmSignOut(context, s),
              ),
            MenuItem('gear', l.pluginSettingsEllipsis, onTap: settings),
          ],
          [
            MenuItem('pause', l.pluginDisable, onTap: disable),
            if (canManage) MenuItem(
              'download',
              l.pluginCheckUpdate,
              enabled: app.canCheckPluginUpdate(s.id),
              onTap: () => _checkPluginUpdate(app, s.id, name),
            ),
            if (canManage)
              MenuItem(
                'refresh',
                l.pluginReload,
                onTap: () => _reloadPlugins(app),
              ),
          ],
          if (canManage)
            [
              MenuItem(
                'trash',
                l.pluginUninstallEllipsis,
                danger: true,
                onTap: () => _uninstall(context, s.id, name, s.dir),
              ),
            ],
        ],
      ),
    );
  }
}

/// A plugin hidden by this browser profile; the shared NAS instance remains running.
class _DisabledCard extends StatelessWidget {
  const _DisabledCard({required this.dir, required this.manifest});
  final String dir;
  final PluginManifest manifest;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final mf = manifest;
    final name = pluginTr(dir, mf.info.name);
    final update = app.pluginUpdates[mf.id];
    final origin = app.pluginUpdateOrigin(mf.id);
    final ver = versionLabel(mf.info.version);
    return _PluginCard(
      icon: PluginIcon(
        id: mf.id,
        name: name,
        dim: true,
        image: pluginIconPath(mf, dir),
      ),
      name: name,
      dim: true,
      badges: [
        if (ver.isNotEmpty) UiBadge(ver),
        UiBadge(l.pluginDisabledBadge),
      ],
      author: mf.author.isEmpty ? mf.id : mf.author,
      description: pluginTr(dir, mf.description),
      status: update != null
          ? (
              icon: 'download',
              text: l.pluginUpdateAvailable(versionLabel(update)),
              color: null,
            )
          : (icon: 'pause', text: l.pluginDisabledBadge, color: null),
      actions: [
        if (canManage && update != null && origin != null)
          Btn(
            label: l.actionUpdate,
            size: BtnSize.s,
            onTap: () => showInstallPlugin(context, link: origin),
          ),
        Btn(
          label: l.actionEnable,
          size: BtnSize.s,
          onTap: () async {
            await app.setPluginEnabled(mf.id, true);
            showToast(L.pluginEnabledToast(name));
          },
        ),
      ],
      onSettings: () => showPluginSettings(context, mf, dir),
      menu: () => MenuSpec(
        groups: [
          [
            MenuItem(
              'download',
              l.pluginCheckUpdate,
              enabled: app.canCheckPluginUpdate(mf.id),
              onTap: () => _checkPluginUpdate(app, mf.id, name),
            ),
          ],
          if (canManage)
            [
              MenuItem(
                'trash',
                l.pluginUninstallEllipsis,
                danger: true,
                onTap: () => _uninstall(context, mf.id, name, dir),
              ),
            ],
        ],
      ),
    );
  }
}

/// A plugin that failed to load: shows the reason.
class _FailedCard extends StatelessWidget {
  const _FailedCard({required this.dir, required this.reason});
  final String dir, reason;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final canManage = Api.instance.user?.isAdmin ?? false;
    final name = p.basename(dir);
    return _PluginCard(
      icon: PluginIcon(id: name, name: name, dim: true),
      name: name,
      dim: true,
      badges: [UiBadge(l.pluginNotLoadedBadge)],
      author: dir,
      error: reason,
      status: (
        icon: 'warning',
        text: l.pluginNotLoadedStatus,
        color: errorColor,
      ),
      actions: [
        if (canManage)
          Btn(
            label: l.actionReload,
            size: BtnSize.s,
            onTap: () => _reloadPlugins(app),
          ),
      ],
      menu: canManage
          ? () => MenuSpec(
              groups: [
                [
                  MenuItem(
                    'trash',
                    l.pluginDeleteEllipsis,
                    danger: true,
                    onTap: () => _uninstall(context, '', name, dir),
                  ),
                ],
              ],
            )
          : null,
    );
  }
}

/// Placeholder next to local music when no plugins are installed.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canManage = Api.instance.user?.isAdmin ?? false;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: squircle(
        24,
        side: BorderSide(color: P.dark ? wa(0.08) : ba(0.08)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Ico('plugin', size: 24, color: P.faint),
          const SizedBox(height: 12),
          tx(l.pluginEmptyTitle, 15, w: w700),
          const SizedBox(height: 6),
          tx(l.pluginEmptyHint, 13, w: w500, c: P.faint),
          if (canManage) ...[
            const SizedBox(height: 16),
            Btn(
              label: l.pluginInstallTitle,
              size: BtnSize.s,
              onTap: () => showInstallPlugin(context),
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────── MCP server settings page ─────────────

class _McpTab extends StatefulWidget {
  const _McpTab();

  @override
  State<_McpTab> createState() => _McpTabState();
}

class _McpTabState extends State<_McpTab> {
  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    showToast(L.mcpCopiedLabel(label));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final l = context.l10n;
    final cfg = app.mcpConfig;
    final srv = app.mcp;
    final counts = srv.toolCounts;

    final statusColor = srv.error != null
        ? const Color(0xFFE5484D)
        : srv.running
        ? const Color(0xFF30A46C)
        : P.faint;
    final statusText = app.mcpConfigSaving
        ? (Localizations.localeOf(context).languageCode == 'zh' ? '正在保存…' : 'Saving…')
        : srv.error != null
        ? srv.error!
        : srv.running
        ? l.mcpRunning(srv.endpoint)
        : l.mcpStopped;

    final httpJson = srv.endpoint.isEmpty
        ? l.mcpEnableHint
        : cfg.httpClientConfigJson(endpointUrl: srv.endpoint);
    final stdioJson = srv.endpoint.isEmpty
        ? l.mcpEnableHint
        : cfg.stdioBridgeConfigJson(endpointUrl: srv.endpoint);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 512,
          child: Column(
            children: [
              _Section(
                title: 'MCP Server',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row(
                      72,
                      l.mcpEnableLocal,
                      Toggle(
                        value: cfg.enabled,
                        onChanged: app.mcpConfigSaving ? null : (v) =>
                            app.updateMcpConfig(cfg.copyWith(enabled: v)),
                      ),
                      hint: l.mcpEnableHint,
                    ),
                    _rule(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: tx(statusText, 13, w: w600, c: P.muted),
                          ),
                          if (srv.running)
                            tx(
                              l.mcpSessions(srv.sessionCount),
                              12,
                              w: w600,
                              c: P.faint,
                              tnum: true,
                            ),
                        ],
                      ),
                    ),
                    _rule(),

                    _row(
                      74,
                      l.mcpLazyMode,
                      Toggle(
                        value: cfg.lazyLoading,
                        onChanged: app.mcpConfigSaving ? null : (v) =>
                            app.updateMcpConfig(cfg.copyWith(lazyLoading: v)),
                      ),
                      hint: cfg.lazyLoading
                          ? l.mcpLazyHintOn(counts.core, counts.lazy)
                          : l.mcpLazyHintOff(counts.total),
                    ),
                    _rule(),
                    _row(
                      72,
                      l.mcpReadOnly,
                      Toggle(
                        value: cfg.readOnly,
                        onChanged: app.mcpConfigSaving ? null : (v) =>
                            app.updateMcpConfig(cfg.copyWith(readOnly: v)),
                      ),
                      hint: l.mcpReadOnlyHint,
                    ),
                    if (cfg.enabled && !cfg.readOnly) ...[
                      _rule(),
                      _row(
                        72,
                        Localizations.localeOf(context).languageCode == 'zh' ? '允许面板控制播放' : 'Allow panel playback control',
                        Toggle(value: cfg.allowPanelPlayback,
                          onChanged: app.mcpConfigSaving ? null : (v) => app.updateMcpConfig(cfg.copyWith(allowPanelPlayback: v), panelConsent: v)),
                        hint: Localizations.localeOf(context).languageCode == 'zh'
                          ? '允许持有此账号 MCP 凭据的面板播放、暂停或定位当前曲目。'
                          : 'Allow this account’s MCP token to play, pause, or seek the current track.',
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 28),
              _Section(
                title: l.mcpAuthSection,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row(
                      72,
                      l.mcpRequireToken,
                      Ico('lock', size: 16, color: P.muted),
                      hint: l.mcpRequireTokenHint,
                    ),
                    if (cfg.token.isNotEmpty) ...[
                      _rule(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: tx(
                                '${cfg.token.substring(0, 8)}••••••••${cfg.token.substring(cfg.token.length - 4)}',
                                13,
                                w: w600,
                                c: P.muted,
                                tnum: true,
                              ),
                            ),
                            Btn(
                              label: l.actionCopy,
                              size: BtnSize.s,
                              kind: BtnKind.secondary,
                              onTap: () => _copy(cfg.token, 'Bearer Token'),
                            ),
                            const SizedBox(width: 8),
                            Btn(
                              label: l.actionReset,
                              size: BtnSize.s,
                              kind: BtnKind.secondary,
                              enabled: !app.mcpConfigSaving,
                              onTap: () => app.updateMcpConfig(
                                cfg.copyWith(token: McpConfig.generateToken()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        SizedBox(
          width: 512,
          child: Column(
            children: [
              _Section(
                title: l.mcpHttpConfigTitle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tx(
                        l.mcpHttpConfigDesc,
                        13,
                        w: w500,
                        c: P.muted,
                        lines: 2,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: squircle(
                          12,
                          color: P.dark ? wa(0.05) : ba(0.04),
                        ),
                        child: tx(
                          httpJson,
                          12,
                          w: w500,
                          c: P.ink,
                          lines: 12,
                          h: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (srv.running)
                        Btn(
                          label: l.mcpCopyHttpConfig,
                          size: BtnSize.m,
                          kind: BtnKind.primary,
                          onTap: () => _copy(httpJson, l.mcpHttpConfigLabel),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _Section(
                title: l.mcpStdioConfigTitle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tx(
                        l.mcpStdioConfigDesc,
                        13,
                        w: w500,
                        c: P.muted,
                        lines: 2,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: squircle(
                          12,
                          color: P.dark ? wa(0.05) : ba(0.04),
                        ),
                        child: tx(
                          stdioJson,
                          12,
                          w: w500,
                          c: P.ink,
                          lines: 14,
                          h: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (srv.running)
                        Btn(
                          label: l.mcpCopyStdioConfig,
                          size: BtnSize.m,
                          kind: BtnKind.secondary,
                          onTap: () => _copy(stdioJson, l.mcpStdioConfigLabel),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
