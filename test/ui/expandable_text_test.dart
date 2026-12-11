import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/ui.dart';

void main() {
  testWidgets('shows a few lines, opens fully when tapped', (t) async {
    final text = List.filled(60, '很长的介绍文字').join('，');
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: ExpandableText(text: text, maxWidth: 300)),
      ),
    );
    final closed = t.widget<Text>(find.text(text));
    expect(closed.maxLines, 3);
    expect(closed.overflow, TextOverflow.ellipsis);
    expect(find.byType(SingleChildScrollView), findsNothing);

    await t.tap(find.text(text));
    await t.pump();
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(t.widget<Text>(find.text(text)).maxLines, isNull);
  });
}
