import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/consent_check.dart';
import 'package:oral_ulcer_ai/db/session.dart';
import 'package:oral_ulcer_ai/design.dart';
import 'package:oral_ulcer_ai/login_page.dart';
import 'package:oral_ulcer_ai/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final session = Session.instance;
  const server = 'https://clinic.example';
  const account = {
    'id': 8,
    'email': 'clinician@example.test',
    'name': 'Test',
    'token': 'test-session',
  };
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await session.clear();
  });

  test(
    'Preferences migrate without keeping a local password history',
    () async {
      SharedPreferences.setMockInitialValues({
        'active_session': jsonEncode(account),
        'history_clinician@example.test': <String>['legacy'],
        'pref_dark_mode': true,
      });
      await session.migratePreferences(server: server);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'pref_dark_mode'});
      expect(await session.restoreSession(server: server), isTrue);
      expect(session.email, account['email']);
      final save = session.set(account, server: server);
      await session.clear();
      await save;
      expect(await session.restoreSession(server: server), isFalse);
      expect(session.isLoggedIn, isFalse);
    },
  );

  test('A stored token is never restored for another API host', () async {
    await session.set(account, server: server);
    expect(
      await session.restoreSession(server: 'https://other.example'),
      isFalse,
    );
    expect(session.token, isNull);
  });

  test(
    'Protected screens and invalid links cannot bypass navigation checks',
    () async {
      RouteSettings route(String name) =>
          appRoute(RouteSettings(name: name)).settings;
      for (final name in [
        '/dashboard',
        '/profile',
        '/history',
        '/new_case',
        '/change_password',
      ]) {
        expect(route(name).name, '/login');
      }
      expect(route('/privacy').name, '/privacy');
      expect(route('/terms').name, '/terms');
      expect(route('/invalid').name, '/404');
      await session.set(account, server: server);
      expect(route('/dashboard').name, '/dashboard');
      expect(route('/case_detail').name, '/404');
      expect(route('/ai_result').name, '/404');
      await session.clear();
      expect(route('/dashboard').name, '/login');
    },
  );

  testWidgets(
    'Sign-in links open both policies and return on a narrow screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 560));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: Sentry.theme,
          onGenerateRoute: (settings) => appRoute(settings),
          home: const LoginPage(),
        ),
      );
      await tester.pumpAndSettle();
      for (final heading in ['Privacy Policy', 'Terms & Conditions']) {
        final link = find.text(heading);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.text(heading), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Consent can be cancelled before a photo or case is submitted', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'pref_require_consent': true});
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    bool? approved;
    await tester.pumpWidget(
      MaterialApp(
        theme: Sentry.darkTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                approved = await confirmScreeningConsent(
                  context,
                  portrait: true,
                );
              },
              child: const Text('Choose photo'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose photo'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Continue'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(approved, isFalse);
    expect(tester.takeException(), isNull);
  });
}
