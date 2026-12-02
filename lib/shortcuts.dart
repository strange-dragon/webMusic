import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'platform_info.dart';
import 'l10n/l10n.dart';
import 'shortcut_config.dart';
import 'state.dart';

export 'shortcut_config.dart';

/// In-app shortcuts and macOS menu bar integration.
/// Customizable high-frequency actions read dynamically from [AppState.shortcuts];
/// remaining built-in in-app shortcuts stay active as fallbacks.
/// While typing, only safe [whileTyping] shortcuts (search with modifier, Esc) work.

final bool _mac = isMac;

/// In a browser the ⌘/Ctrl combinations below belong to the browser itself
/// (⌘S saves the page, ⌘R reloads, ⌘P prints, ⌘[ goes back, ⌘1…4 switch tabs),
/// so the web build uses Alt+Shift combinations instead.
final bool _web = kIsWeb;

/// Modifier keycaps used by the built-in shortcuts. The web profile uses
/// Alt+Shift so it does not collide with browser navigation (Alt+Left/Right)
/// or the browser's common Ctrl/Command shortcuts.
List<String> get _modLabels => _web
    ? (_mac ? const ['⌥', '⇧'] : const ['Alt', 'Shift'])
    : const ['⌘'];

enum ShortcutGroup { playback, ui }

class AppShortcut {
  const AppShortcut({
    required this.id,
    required this.group,
    required this.label,
    required this.keys,
    required this.activators,
    required this.run,
    this.whileTyping = false,
    this.inMenu = true,
    this.repeatable = false,
  });

  final String id;
  final ShortcutGroup group;
  final String Function(AppLocalizations l) label;
  final List<String?> keys;
  final List<SingleActivator> activators;

  /// Returning false means it wasn't handled this time (e.g. Esc with Now Playing closed), so the key keeps propagating.
  final bool Function(AppState app) run;
  final bool whileTyping;
  final bool inMenu;
  final bool repeatable;
}

/// Primary modifier: ⌘ on mac, Ctrl on Windows/Linux — Alt+Shift in a browser.
SingleActivator _cmd(LogicalKeyboardKey k, {bool alt = false}) => _web
    ? SingleActivator(k, alt: true, shift: true)
    : SingleActivator(k, meta: _mac, control: !_mac, alt: alt);

bool _do(void Function() f) {
  f();
  return true;
}

/// Built-in non-customizable shortcuts that remain active alongside
/// user-customizable [ShortcutAction] bindings.
final List<AppShortcut> builtInShortcuts = [
  // ───── Playback ─────
  AppShortcut(
    id: 'seekForward',
    group: ShortcutGroup.playback,
    label: (l) => l.shortcutSeekForward,
    keys: const ['⇧', '→'],
    activators: const [
      SingleActivator(LogicalKeyboardKey.arrowRight, shift: true),
    ],
    run: (a) => _do(() => a.seekBy(5)),
    inMenu: false,
    repeatable: true,
  ),
  AppShortcut(
    id: 'seekBackward',
    group: ShortcutGroup.playback,
    label: (l) => l.shortcutSeekBackward,
    keys: const ['⇧', '←'],
    activators: const [
      SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true),
    ],
    run: (a) => _do(() => a.seekBy(-5)),
    inMenu: false,
    repeatable: true,
  ),
  AppShortcut(
    id: 'shuffle',
    group: ShortcutGroup.playback,
    label: (l) => l.actionShuffle,
    keys: [..._modLabels, 'S'],
    activators: [_cmd(LogicalKeyboardKey.keyS)],
    run: (a) => _do(a.toggleShuffle),
  ),
  AppShortcut(
    id: 'repeat',
    group: ShortcutGroup.playback,
    label: (l) => l.shortcutRepeat,
    keys: [..._modLabels, 'R'],
    activators: [_cmd(LogicalKeyboardKey.keyR)],
    run: (a) => _do(a.toggleRepeat),
  ),
  // ───── Interface ─────
  AppShortcut(
    id: 'nowPlaying',
    group: ShortcutGroup.ui,
    label: (l) => l.miniOpenNowPlaying,
    keys: [..._modLabels, 'P'],
    activators: [_cmd(LogicalKeyboardKey.keyP)],
    run: (a) => _do(() => a.npOpen ? a.closeNowPlaying() : a.openNowPlaying()),
  ),
  AppShortcut(
    id: 'dismiss',
    group: ShortcutGroup.ui,
    label: (l) => l.shortcutDismissOverlay,
    keys: const ['Esc'],
    activators: const [SingleActivator(LogicalKeyboardKey.escape)],
    // Only handles Now Playing; dialogs take Esc themselves (passed on to them when unhandled)
    run: (a) {
      if (!a.npOpen) return false;
      a.closeNowPlaying();
      return true;
    },
    whileTyping: true,
    inMenu: false,
  ),
  AppShortcut(
    id: 'back',
    group: ShortcutGroup.ui,
    label: (l) => l.shortcutBack,
    keys: [..._modLabels, '['],
    activators: [_cmd(LogicalKeyboardKey.bracketLeft)],
    run: (a) => _do(a.back),
  ),
  AppShortcut(
    id: 'forward',
    group: ShortcutGroup.ui,
    label: (l) => l.shortcutForward,
    keys: [..._modLabels, ']'],
    activators: [_cmd(LogicalKeyboardKey.bracketRight)],
    run: (a) => _do(a.forward),
  ),
  AppShortcut(
    id: 'settings',
    group: ShortcutGroup.ui,
    label: (l) => l.navSettings,
    keys: [..._modLabels, ','],
    activators: [_cmd(LogicalKeyboardKey.comma)],
    run: (a) => _do(() {
      a.closeNowPlaying();
      a.go('/settings');
    }),
  ),
  AppShortcut(
    id: 'switchTab',
    group: ShortcutGroup.ui,
    label: (l) => l.shortcutSwitchTab,
    keys: [..._modLabels, '1', null, '4'],
    activators: [
      _cmd(LogicalKeyboardKey.digit1),
      _cmd(LogicalKeyboardKey.digit2),
      _cmd(LogicalKeyboardKey.digit3),
      _cmd(LogicalKeyboardKey.digit4),
    ],
    // Which page to go to is computed from the key in [_onKey]
    run: (_) => true,
    inMenu: false,
  ),
];

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
];

/// Focus is in a text field (the user is typing).
bool get _typing {
  final c = FocusManager.instance.primaryFocus?.context;
  if (c == null) return false;
  return c.widget is EditableText ||
      c.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Installs a global handler on [HardwareKeyboard]: it gets keys before focus handling in pages,
/// so space in the shelf or Coverflow isn't handled twice.
class ShortcutHandler {
  ShortcutHandler(this.app);
  final AppState app;

  void attach() => HardwareKeyboard.instance.addHandler(_onKey);
  void detach() => HardwareKeyboard.instance.removeHandler(_onKey);

  bool _onKey(KeyEvent e) {
    if (e is KeyUpEvent) return false;
    // Never fire app shortcuts while the user is editing a binding in the popover.
    if (app.editingShortcut) return false;
    final typing = _typing;

    // 1. User-customizable in-app bindings take priority.
    for (final action in ShortcutAction.values) {
      final binding = app.shortcuts.appBindings[action];
      if (binding == null) continue;
      if (typing && !(action.whileTyping && binding.hasCommandModifier)) {
        continue;
      }
      final activator = binding.toActivator();
      if (activator == null ||
          !activator.accepts(e, HardwareKeyboard.instance)) {
        continue;
      }
      if (e is KeyRepeatEvent && !action.repeatable) {
        return true;
      }
      app.runShortcutAction(action);
      return true;
    }

    // 2. Remaining built-in in-app shortcuts.
    for (final s in builtInShortcuts) {
      if (typing && !s.whileTyping) continue;
      for (final a in s.activators) {
        if (!a.accepts(e, HardwareKeyboard.instance)) continue;
        if (e is KeyRepeatEvent && !s.repeatable) {
          return true;
        }
        if (_digits.contains(a.trigger)) {
          final tabs = app.visibleTabs;
          final i = _digits.indexOf(a.trigger);
          if (i < tabs.length) {
            app.closeNowPlaying();
            app.goTab(tabs[i]);
          }
          return true;
        }
        return s.run(app);
      }
    }
    return false;
  }
}
