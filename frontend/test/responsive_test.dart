import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oral_ulcer_ai/design.dart';
import 'package:oral_ulcer_ai/ai_result_screen.dart';
import 'package:oral_ulcer_ai/analytics_page.dart';
import 'package:oral_ulcer_ai/case_detail_page.dart';
import 'package:oral_ulcer_ai/change_password_page.dart';
import 'package:oral_ulcer_ai/dashboard.dart';
import 'package:oral_ulcer_ai/forgot_password_page.dart';
import 'package:oral_ulcer_ai/history_screen.dart';
import 'package:oral_ulcer_ai/image_upload_page.dart';
import 'package:oral_ulcer_ai/login_page.dart';
import 'package:oral_ulcer_ai/navigation_container.dart';
import 'package:oral_ulcer_ai/new_case_page.dart';
import 'package:oral_ulcer_ai/onboarding_screen.dart';
import 'package:oral_ulcer_ai/profile_page.dart';
import 'package:oral_ulcer_ai/settings_page.dart';
import 'package:oral_ulcer_ai/sign_up_page.dart';
import 'package:oral_ulcer_ai/web/web_ai_result_screen.dart';
import 'package:oral_ulcer_ai/web/web_analytics_page.dart';
import 'package:oral_ulcer_ai/web/web_case_detail_page.dart';
import 'package:oral_ulcer_ai/web/web_change_password_page.dart';
import 'package:oral_ulcer_ai/web/web_dashboard.dart';
import 'package:oral_ulcer_ai/web/web_forgot_password_page.dart';
import 'package:oral_ulcer_ai/web/web_history_screen.dart';
import 'package:oral_ulcer_ai/web/web_image_upload_page.dart';
import 'package:oral_ulcer_ai/web/web_login_page.dart';
import 'package:oral_ulcer_ai/web/web_navigation_container.dart';
import 'package:oral_ulcer_ai/web/web_new_case_page.dart';
import 'package:oral_ulcer_ai/web/web_onboarding_screen.dart';
import 'package:oral_ulcer_ai/web/web_profile_page.dart';
import 'package:oral_ulcer_ai/web/web_settings_page.dart';
import 'package:oral_ulcer_ai/web/web_sign_up_page.dart';

void main() {
  for (final web in [false, true]) {
    testWidgets(
      'Compact ${web ? "web" : "mobile"} navigation opens each destination',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.binding.setSurfaceSize(const Size(390, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: Sentry.theme,
            home: web ? const WebMainScaffold() : const MainScaffold(),
          ),
        );
        final destinations = web
            ? [
                WebDashboardPage,
                WebAnalyticsPage,
                WebHistoryScreen,
                WebSettingsPage,
                WebProfilePage,
              ]
            : [
                DashboardPage,
                AnalyticsPage,
                HistoryScreen,
                SettingsPage,
                ProfilePage,
              ];
        for (final i in [2, 1, 3, 4, 0]) {
          await tester.tap(find.byType(NavigationDestination).at(i));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.byType(destinations[i]), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      },
    );
  }

  testWidgets('Recent assessment wraps long identifiers and risk labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 176,
              child: AssessmentSummary(
                name: 'Synthetic Patient With A Long Name',
                patientId: 'QA00123456789123456789',
                clinician: 'Demo Clinician With A Long Name',
                risk: 'Intermediate Risk',
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Intermediate Risk'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.textContaining('Dr. Demo')).dy,
      lessThan(tester.getTopLeft(find.text('Intermediate Risk')).dy),
    );
  });

  for (final page in const <Widget>[
    AiResultScreen(),
    AnalyticsPage(),
    CaseDetailPage(),
    ChangePasswordPage(),
    DashboardPage(),
    ForgotPasswordPage(),
    HistoryScreen(),
    ImageUploadPage(),
    LoginPage(),
    MainScaffold(),
    NewCasePage(),
    OnboardingScreen(),
    ProfilePage(),
    SettingsPage(),
    SignUpPage(),
    WebAiResultScreen(),
    WebAnalyticsPage(),
    WebCaseDetailPage(),
    WebChangePasswordPage(),
    WebDashboardPage(),
    WebForgotPasswordPage(),
    WebHistoryScreen(),
    WebImageUploadPage(),
    WebLoginPage(),
    WebMainScaffold(),
    WebNewCasePage(),
    WebOnboardingScreen(),
    WebProfilePage(),
    WebSettingsPage(),
    WebSignUpPage(),
  ]) {
    testWidgets('Compact layout ${page.runtimeType}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final web = page.runtimeType.toString().startsWith('Web');
      await tester.binding.setSurfaceSize(Size(web ? 390 : 360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: Sentry.theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.1)),
            child: child!,
          ),
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: const RouteSettings(arguments: 1),
            builder: (_) => Scaffold(body: page),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
