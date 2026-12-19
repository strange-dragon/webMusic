import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/l10n/l10n.dart';
import 'package:yesplaymusic/pages/common.dart';
import 'package:yesplaymusic/ui/menu.dart';
import 'package:yesplaymusic/ui/tap.dart';

void main() {
  testWidgets(
    'song row right-click and keyboard/click More open the same actions',
    (tester) async {
      var play = 0, applied = 0;
      MenuSpec menu() => MenuSpec(
        groups: [
          [MenuItem('music', 'Scrape song', onTap: () => applied++)],
        ],
      );
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff000000),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (_, _) => Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (ctx) => Center(
                  child: Tap(
                    songMenu: true,
                    onDoubleTap: () => play++,
                    onMenu: (p) => showMenu(ctx, p, menu()),
                    builder: (_, _, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Song title'),
                        SongMoreButton(menu: menu),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      addTearDown(closeMenu);
      final at = tester.getCenter(find.text('Song title'));
      final right = await tester.startGesture(
        at,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await right.up();
      await tester.pumpAndSettle();
      expect(find.text('Scrape song'), findsOneWidget);
      await tester.tap(find.text('Scrape song'));
      await tester.pumpAndSettle();
      expect(applied, 1);
      await tester.tap(find.byType(SongMoreButton));
      // The row also recognizes double tap to play.
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Scrape song'), findsOneWidget);
      closeMenu();
      await tester.pumpAndSettle();
      final focus = tester.element(
        find.descendant(
          of: find.byType(SongMoreButton),
          matching: find.byType(Tap),
        ),
      );
      Focus.of(focus).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Scrape song'), findsOneWidget);
      expect(play, 0);
    },
  );
}
