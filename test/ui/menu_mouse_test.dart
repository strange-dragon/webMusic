import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/l10n/l10n.dart';
import 'package:yesplaymusic/ui/menu.dart';

void main() {
  testWidgets('real mouse click activates a menu row without early dismissal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late BuildContext rootCtx;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF0B0B0D),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, _) {
          syncGlobalL10n(context);
          return Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (ctx) {
                  rootCtx = ctx;
                  return const SizedBox.expand();
                },
              ),
            ],
          );
        },
      ),
    );
    addTearDown(closeMenu);

    var tapped = false;
    showMenu(
      rootCtx,
      const Offset(200, 200),
      MenuSpec(
        groups: [
          [MenuItem('music', 'Click target', onTap: () => tapped = true)],
        ],
      ),
    );
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final at = tester.getCenter(find.text('Click target'));
    await mouse.moveTo(at);
    await tester.pump();
    await mouse.down(at);
    await tester.pump(const Duration(milliseconds: 120));
    await mouse.up();
    await tester.pumpAndSettle();

    expect(tapped, isTrue);
    expect(find.text('Click target'), findsNothing);
  });
}
