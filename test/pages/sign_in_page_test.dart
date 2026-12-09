import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yesplaymusic/backend/api.dart';
import 'package:yesplaymusic/pages/sign_in_page.dart';

void main() {
  const user = ApiUser(
    id: 7,
    name: 'alice',
    isAdmin: false,
    displayName: 'Alice',
  );

  Future<void> pumpSignIn(
    WidgetTester tester, {
    required Future<ApiUser> Function(String, String) login,
    Future<void> Function(ApiUser)? onSignedIn,
  }) async {
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFF000000),
        // `builder` instead of `home`: WidgetsApp asserts that it has a builder,
        // onGenerateRoute or pageRouteBuilder, and this page needs no routing.
        builder: (context, _) => SignInPage(
          login: login,
          onSignedIn: onSignedIn ?? (_) async {},
        ),
      ),
    );
  }

  testWidgets('validates empty credentials before calling the API', (
    tester,
  ) async {
    var calls = 0;
    await pumpSignIn(
      tester,
      login: (name, password) async {
        calls++;
        return user;
      },
    );

    await tester.tap(find.text('登录'));
    await tester.pump();

    expect(find.text('请输入用户名和密码'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('shows authentication errors without signing in', (tester) async {
    var signedIn = false;
    await pumpSignIn(
      tester,
      login: (name, password) async {
        expect(name, 'alice');
        expect(password, 'wrong-password');
        throw ApiException(401, '账号或密码错误');
      },
      onSignedIn: (_) async {
        signedIn = true;
      },
    );

    final fields = find.byType(EditableText);
    expect(fields, findsNWidgets(2));
    expect(tester.widget<EditableText>(fields.at(1)).obscureText, isTrue);
    await tester.enterText(fields.at(0), '  alice  ');
    await tester.enterText(fields.at(1), 'wrong-password');
    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('账号或密码错误'), findsOneWidget);
    expect(signedIn, isFalse);
  });

  testWidgets('prevents duplicate submits and reports successful sign-in', (
    tester,
  ) async {
    final pending = Completer<ApiUser>();
    var calls = 0;
    ApiUser? signedInUser;
    await pumpSignIn(
      tester,
      login: (name, password) {
        calls++;
        expect(name, 'alice');
        expect(password, 'correct-password');
        return pending.future;
      },
      onSignedIn: (value) async {
        signedInUser = value;
      },
    );

    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), ' alice ');
    await tester.enterText(fields.at(1), 'correct-password');
    await tester.tap(find.text('登录'));
    await tester.pump();

    expect(find.text('登录中…'), findsOneWidget);
    expect(calls, 1);

    await tester.tap(find.text('登录中…'));
    await tester.pump();
    expect(calls, 1);

    pending.complete(user);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(signedInUser, user);
    expect(find.text('登录'), findsOneWidget);
    expect(find.text('登录中…'), findsNothing);
  });
}
