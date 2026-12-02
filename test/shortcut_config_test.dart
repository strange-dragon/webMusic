import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/shortcut_config.dart';

void main() {
  group('ShortcutConfig web profile', () {
    test('uses browser-safe default bindings', () {
      final config = ShortcutConfig.defaults(mac: false, web: true);

      expect(config.globalEnabled, isFalse);
      expect(
        config.appBindings[ShortcutAction.next],
        const KeyBinding(key: 'ArrowRight', alt: true, shift: true),
      );
      expect(
        config.appBindings[ShortcutAction.prev],
        const KeyBinding(key: 'ArrowLeft', alt: true, shift: true),
      );
      expect(
        config.appBindings[ShortcutAction.mute],
        const KeyBinding(key: 'M', alt: true, shift: true),
      );
      expect(
        config.appBindings[ShortcutAction.search],
        const KeyBinding(key: 'Slash'),
      );
    });

    test('migrates legacy desktop and old web defaults', () {
      final legacyDesktop = ShortcutConfig.defaults(
        mac: true,
        web: false,
      ).toJson()
        ..['version'] = 1;
      final desktopMigrated = ShortcutConfig.fromJson(
        legacyDesktop,
        mac: true,
        web: true,
      );

      expect(
        desktopMigrated.appBindings[ShortcutAction.next],
        const KeyBinding(key: 'ArrowRight', alt: true, shift: true),
      );
      expect(
        desktopMigrated.appBindings[ShortcutAction.search],
        const KeyBinding(key: 'Slash'),
      );

      final oldWeb = ShortcutConfig.defaults(
        mac: false,
        web: true,
      ).toJson()
        ..['version'] = 1;
      final webMigrated = ShortcutConfig.fromJson(
        oldWeb,
        mac: false,
        web: true,
      );

      expect(
        webMigrated.appBindings[ShortcutAction.prev],
        const KeyBinding(key: 'ArrowLeft', alt: true, shift: true),
      );
    });

    test('preserves customized bindings during migration', () {
      final raw = ShortcutConfig.defaults(mac: false, web: false).toJson()
        ..['version'] = 1;
      final app = Map<String, Object?>.from(raw['app']! as Map);
      app['next'] = 'ctrl+shift+N';
      raw['app'] = app;

      final migrated = ShortcutConfig.fromJson(raw, mac: false, web: true);
      expect(
        migrated.appBindings[ShortcutAction.next],
        const KeyBinding(key: 'N', ctrl: true, shift: true),
      );
      expect(migrated.globalEnabled, isFalse);
    });
  });
}
