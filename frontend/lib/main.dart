import 'design.dart';
import 'appearance.dart';
import 'app_info.dart';
import 'db/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'db/local_db.dart';
import 'splash_screen.dart';
import 'onboarding_screen.dart';
import 'login_page.dart';
import 'sign_up_page.dart';
import 'forgot_password_page.dart';
import 'navigation_container.dart';
import 'new_case_page.dart';
import 'image_upload_page.dart';
import 'ai_result_screen.dart';
import 'history_screen.dart';
import 'case_detail_page.dart';
import 'analytics_page.dart';
import 'web/web_analytics_page.dart';
import 'profile_page.dart';
import 'settings_page.dart';
import 'change_password_page.dart';

// Web specific imports
import 'web/browser_theme_stub.dart'
    if (dart.library.js_interop) 'web/browser_theme.dart';
import 'web/web_onboarding_screen.dart';
import 'web/web_login_page.dart';
import 'web/web_sign_up_page.dart';
import 'web/web_forgot_password_page.dart';
import 'web/web_navigation_container.dart';
import 'web/web_new_case_page.dart';
import 'web/web_image_upload_page.dart';
import 'web/web_ai_result_screen.dart';
import 'web/web_case_detail_page.dart';
import 'web/web_change_password_page.dart';

import 'package:flutter/semantics.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();

  // Load dynamically configured API Base URL from local storage
  await LocalDb.loadBaseUrl();

  // Initialise local storage settings
  await Session.instance.migratePreferences(server: LocalDb.baseUrl);

  // Check first-launch flag for onboarding
  final bool onboardingDone = await LocalDb.instance.isOnboardingDone();

  final mode = await Appearance.loadMode();
  runApp(
    SaveethaOralSentry(showOnboarding: !onboardingDone, initialMode: mode),
  );
}

class SaveethaOralSentry extends StatefulWidget {
  final bool showOnboarding;
  final ThemeMode initialMode;
  const SaveethaOralSentry({
    super.key,
    required this.showOnboarding,
    this.initialMode = ThemeMode.light,
  });

  @override
  State<SaveethaOralSentry> createState() => _SaveethaOralSentryState();
}

class _SaveethaOralSentryState extends State<SaveethaOralSentry> {
  late ThemeMode _mode = widget.initialMode;

  @override
  void initState() {
    super.initState();
    applyBrowserTheme(_mode == ThemeMode.dark);
  }

  // Apply immediately and serialize writes so rapid toggles keep the last choice.
  Future<bool> _saved = Future.value(true);
  Future<bool> _changeMode(ThemeMode mode) {
    if (mode == _mode) return _saved;
    setState(() => _mode = mode);
    applyBrowserTheme(mode == ThemeMode.dark);
    return _saved = _saved.then((_) => Appearance.saveMode(mode));
  }

  @override
  Widget build(BuildContext context) {
    return Appearance(
      mode: _mode,
      onChange: _changeMode,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Saveetha Oral Sentry',
        theme: Sentry.theme,
        darkTheme: Sentry.darkTheme,
        themeMode: _mode,
        themeAnimationDuration:
            MediaQuery.maybeDisableAnimationsOf(context) == true
            ? Duration.zero
            : const Duration(milliseconds: 220),
        themeAnimationCurve: Curves.easeOutCubic,
        builder: (context, child) {
          final palette = context.palette;
          final icons = palette.isDark ? Brightness.light : Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: icons,
              systemNavigationBarColor: palette.paper,
              systemNavigationBarIconBrightness: icons,
            ),
            child: ThemeReveal(child: child!),
          );
        },
        initialRoute: startRoute(),
        onGenerateInitialRoutes: (name) => [
          appRoute(
            RouteSettings(name: name),
            showOnboarding: widget.showOnboarding,
          ),
        ],
        onGenerateRoute: (settings) =>
            appRoute(settings, showOnboarding: widget.showOnboarding),
      ),
    );
  }
}

String startRoute() {
  if (!kIsWeb || Uri.base.fragment.isEmpty) return '/';
  final path = Uri.tryParse(Uri.base.fragment)?.path ?? '/404';
  if (path == '/privacy' || path == '/terms') return path;
  // Resolve the authenticated landing page through the splash session check.
  return _routeTitles.containsKey(path) ? '/' : '/404';
}

const _routeTitles = {
  '/': 'Saveetha Oral Sentry',
  '/onboarding': 'Welcome',
  '/login': 'Sign in',
  '/sign_up': 'Create account',
  '/forgot_password': 'Reset password',
  '/dashboard': 'Dashboard',
  '/new_case': 'New case',
  '/image_upload': 'Upload image',
  '/ai_result': 'Screening result',
  '/history': 'Case history',
  '/case_detail': 'Case details',
  '/analytics': 'Analytics',
  '/profile': 'Profile',
  '/settings': 'Settings',
  '/change_password': 'Change password',
  '/privacy': 'Privacy Policy',
  '/terms': 'Terms & Conditions',
};

const _public = {
  '/',
  '/login',
  '/sign_up',
  '/forgot_password',
  '/onboarding',
  '/privacy',
  '/terms',
  '/404',
};

Route<dynamic> appRoute(
  RouteSettings requested, {
  bool showOnboarding = false,
}) {
  var route = requested.name ?? '/404';
  if (!_routeTitles.containsKey(route)) route = '/404';
  if (!_public.contains(route) && !Session.instance.isLoggedIn) {
    route = '/login';
  }
  final args = requested.arguments;
  if ((route == '/case_detail' && args is! CaseOpening && args is! int) ||
      ((route == '/image_upload' || route == '/ai_result') && args is! int)) {
    route = '/404';
  }
  return MaterialPageRoute<dynamic>(
    settings: RouteSettings(
      name: route,
      arguments: route == requested.name ? args : null,
    ),
    builder: (context) {
      final page = switch (route) {
        '/' => SplashScreen(showOnboarding: showOnboarding),
        '/onboarding' =>
          kIsWeb ? const WebOnboardingScreen() : const OnboardingScreen(),
        '/login' => kIsWeb ? const WebLoginPage() : const LoginPage(),
        '/sign_up' => kIsWeb ? const WebSignUpPage() : const SignUpPage(),
        '/forgot_password' =>
          kIsWeb ? const WebForgotPasswordPage() : const ForgotPasswordPage(),
        '/dashboard' => kIsWeb ? const WebMainScaffold() : const MainScaffold(),
        '/new_case' => kIsWeb ? const WebNewCasePage() : const NewCasePage(),
        '/image_upload' =>
          kIsWeb ? const WebImageUploadPage() : const ImageUploadPage(),
        '/ai_result' =>
          kIsWeb ? const WebAiResultScreen() : const AiResultScreen(),
        '/history' => const HistoryScreen(),
        '/case_detail' =>
          kIsWeb ? const WebCaseDetailPage() : const CaseDetailPage(),
        '/analytics' => kIsWeb ? const WebAnalyticsPage() : const AnalyticsPage(),
        '/profile' => const ProfilePage(),
        '/settings' => const SettingsPage(),
        '/change_password' =>
          kIsWeb ? const WebChangePasswordPage() : const ChangePasswordPage(),
        _ => AppInfoPage(route),
      };
      final heading = _routeTitles[route] ?? 'Page not found';
      return Title(
        color: Sentry.brand,
        title: route == '/' ? heading : '$heading | Saveetha Oral Sentry',
        child: page,
      );
    },
  );
}
