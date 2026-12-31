import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/design.dart';
import 'package:oral_ulcer_ai/login_page.dart';
import 'package:oral_ulcer_ai/sign_up_page.dart';
import 'package:oral_ulcer_ai/web/web_login_page.dart';
import 'package:oral_ulcer_ai/web/web_sign_up_page.dart';

Future<void> renderAuth(
  WidgetTester tester,
  Widget page,
  Size size, {
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: Sentry.theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: page,
      routes: {
        '/login': (_) => const LoginPage(),
        '/forgot_password': (_) => const Scaffold(body: Text('Recovery')),
      },
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester tester, String label) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Desktop invitation slides across and back, recovery stays available',
    (tester) async {
      await renderAuth(tester, const WebLoginPage(), const Size(1200, 820));
      final invitation = find.byType(OutlinedButton);
      final start = tester.getCenter(invitation).dx;
      expect(start, greaterThan(600));
      await tester.tap(invitation);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.getCenter(invitation).dx, inExclusiveRange(400, start));
      await tester.pumpAndSettle();
      expect(tester.getCenter(invitation).dx, lessThan(600));
      expect(tester.getCenter(find.byType(FilledButton)).dx, greaterThan(600));
      expect(find.byType(TextField), findsNWidgets(4));
      await tapLabel(tester, 'Sign in');
      expect(tester.getCenter(invitation).dx, start);
      await tapLabel(tester, 'Forgot password?');
      expect(find.text('Recovery'), findsOneWidget);
    },
  );

  testWidgets(
    'Phone stacks the panels, validates input, and resets secrets on switch',
    (tester) async {
      await renderAuth(tester, const LoginPage(), const Size(390, 852));
      final fields = find.byType(TextField);
      expect(
        tester.getCenter(find.text('Sign up')).dy,
        greaterThan(tester.getCenter(fields.last).dy),
      );
      await tester.enterText(fields.first, 'name@example.org');
      await tester.enterText(fields.last, 'temporary');
      await tapLabel(tester, 'Sign in');
      expect(
        find.text('Use a Gmail address ending in @gmail.com.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.last).obscureText, isFalse);
      await tapLabel(tester, 'Sign up');
      expect(
        tester.getCenter(find.text('Sign in')).dy,
        lessThan(tester.getCenter(fields.first).dy),
      );
      expect(tester.widget<TextField>(fields.at(2)).obscureText, isTrue);
      expect(tester.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
      expect(
        find.text('Use a Gmail address ending in @gmail.com.'),
        findsNothing,
      );
      await tester.enterText(fields.first, 'Clinician');
      await tester.enterText(fields.at(1), 'example@gmail.com');
      await tester.enterText(fields.at(2), 'abc123!');
      await tester.enterText(fields.last, 'def456!');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.textContaining('Passwords do not match'), findsOneWidget);
      await tapLabel(tester, 'Sign in');
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.textContaining('Passwords do not match'), findsNothing);
    },
  );

  for (final page in const [WebSignUpPage(), SignUpPage()]) {
    testWidgets(
      '${page.runtimeType} supports larger text and direct navigation',
      (tester) async {
        await renderAuth(
          tester,
          page,
          const Size(320, 568),
          textScale: 1.6,
          reduceMotion: true,
        );
        expect(find.byType(TextField), findsNWidgets(4));
        await tapLabel(tester, 'Create account');
        expect(find.text('Please confirm your password.'), findsOneWidget);
        await tapLabel(tester, 'Sign in');
        expect(find.text('Forgot password?'), findsOneWidget);
      },
    );
  }

  testWidgets('Resizing and opening the keyboard preserve the current form', (
    tester,
  ) async {
    await renderAuth(tester, const WebLoginPage(), const Size(1024, 760));
    await tapLabel(tester, 'Sign up');
    await tester.enterText(find.byType(TextField).first, 'Clinician');
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField).last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 275);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Create account');
    expect(find.text('Clinician'), findsOneWidget);
    expect(find.text('Please enter your email.'), findsOneWidget);
  });
}
