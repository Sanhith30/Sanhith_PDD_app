import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oral_ulcer_ai/splash_screen.dart';
import 'package:oral_ulcer_ai/onboarding_screen.dart';
import 'package:oral_ulcer_ai/login_page.dart';

void main() {
  setUp(() {
    // Mock SharedPreferences values for local test environment
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Splash Screen Widget Tests', () {
    testWidgets('Mobile splash fills over 2.5 seconds before sign-in', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const SplashScreen(),
          routes: {'/login': (_) => const Scaffold(body: Text('Login'))},
        ),
      );
      await tester.pump();
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        const AssetImage('assets/images/premium_medical_logo.png'),
      );
      await tester.pump(const Duration(milliseconds: 1250));
      expect(
        tester
            .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
            .widthFactor,
        closeTo(.5, .01),
      );
      await tester.pump(const Duration(milliseconds: 1249));
      expect(find.text('Login'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(
        tester
            .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
            .widthFactor,
        1.0,
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Login'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsNothing);
    });

    testWidgets('SplashScreen displays brand elements and institution text', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: '/',
          routes: {
            '/': (_) => const SplashScreen(showOnboarding: true),
            '/onboarding': (_) => const Scaffold(body: Text('Onboarding')),
            '/login': (_) => const Scaffold(body: Text('Login')),
            '/dashboard': (_) => const Scaffold(body: Text('Dashboard')),
          },
        ),
      );

      // Verify the title is present
      expect(find.text('Oral Ulcer AI'), findsOneWidget);
      expect(find.text('CLINICAL DECISION SUPPORT'), findsOneWidget);
      expect(find.text('v2.0'), findsOneWidget);

      // Verify the institution subtitle is present
      expect(find.text('Saveetha Dental College & Hospital'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Onboarding'), findsOneWidget);
    });
  });

  group('Onboarding Screen Widget Tests', () {
    testWidgets('OnboardingScreen displays slides and handles skip button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: '/onboarding',
          routes: {
            '/onboarding': (_) => const OnboardingScreen(),
            '/login': (_) => const Scaffold(body: Text('Login Page')),
          },
        ),
      );

      expect(find.text('Oral lesion screening'), findsOneWidget);
      expect(find.textContaining('Start a new case'), findsOneWidget);

      // Verify "Skip" button exists
      final skipButton = find.text('Skip');
      expect(skipButton, findsOneWidget);

      // Verify "Next" button exists on the first slide
      expect(find.text('Next'), findsOneWidget);

      // Tap skip to finish onboarding
      await tester.tap(skipButton);
      await tester.pumpAndSettle();

      // Verify it successfully navigated to login
      expect(find.text('Login Page'), findsOneWidget);
    });
  });

  group('Login Screen Widget Tests', () {
    testWidgets(
      'LoginPage renders input fields and switches between sign-in and sign-up',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            initialRoute: '/login',
            routes: {
              '/login': (_) => const LoginPage(),
              '/dashboard': (_) => const Scaffold(body: Text('Dashboard Page')),
            },
          ),
        );

        // Verify initial sign-in mode fields
        expect(find.text('Clinician sign-in'), findsOneWidget);
        expect(find.text('Gmail address'), findsOneWidget);

        // Fields
        expect(find.byIcon(Icons.mail_outline_rounded), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
        expect(find.text('Forgot password?'), findsOneWidget);

        // Check text entering on Email field
        await tester.enterText(
          find.byType(TextField).first,
          'doctor@saveetha.ac.in',
        );
        expect(find.text('doctor@saveetha.ac.in'), findsOneWidget);

        // Switch to sign-up mode
        final signUpToggle = find.text('Sign up');
        expect(signUpToggle, findsOneWidget);
        await tester.tap(signUpToggle);
        await tester.pumpAndSettle();

        // Verify fields in sign-up mode
        expect(find.text('Clinician registration'), findsOneWidget);
        expect(find.text('Create account'), findsOneWidget);
        expect(find.text('Full name'), findsOneWidget);
        expect(
          find.byIcon(Icons.person_outline_rounded),
          findsOneWidget,
        ); // Full Name field
      },
    );
  });
}
