import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/appearance.dart';
import 'package:oral_ulcer_ai/dashboard_panels.dart';
import 'package:oral_ulcer_ai/design.dart';
import 'package:oral_ulcer_ai/web/web_navigation_container.dart';
import 'package:oral_ulcer_ai/web/web_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Switching the palette twice keeps the same form and route', (
    tester,
  ) async {
    var mode = ThemeMode.light;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (_, update) => Appearance(
          mode: mode,
          onChange: (value) async {
            update(() => mode = value);
            return true;
          },
          child: MaterialApp(
            theme: Sentry.theme,
            darkTheme: Sentry.darkTheme,
            themeMode: mode,
            builder: (_, child) => ThemeReveal(child: child!),
            home: const Scaffold(
              body: Column(children: [AppearanceSetting(), TextField()]),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Unsaved edit');
    await tester.pump();
    await tester.tap(find.text('Dark mode'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 145));
    expect(mode, ThemeMode.dark);
    await tester.tap(find.text('Dark mode'));
    await tester.pumpAndSettle();
    expect(mode, ThemeMode.light);
    expect(find.text('Unsaved edit'), findsOneWidget);
  });

  testWidgets('Row transitions preserve both case argument formats on return', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: Sentry.theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/case_detail',
                arguments: CaseOpening.fromRow(context, 16),
              ),
              child: const Text('Open row'),
            ),
          ),
        ),
        routes: {
          '/case_detail': (context) =>
              Scaffold(body: Text(CaseOpening.idOf(context).toString())),
        },
      ),
    );
    await tester.tap(find.text('Open row'));
    await tester.pumpAndSettle();
    expect(find.text('16'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final context = tester.element(find.text('Open row'));
    Navigator.pushNamed(context, '/case_detail', arguments: 17);
    await tester.pumpAndSettle();
    expect(find.text('17'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open row'), findsOneWidget);
  });

  testWidgets(
    'Risk chart selects the matching group and the centre clears it',
    (tester) async {
      final overview = PatientOverview([
        {'patient_id': 'A', 'risk_category': 'High'},
        {'patient_id': 'B', 'risk_category': 'Low'},
      ]);
      var selected = PatientFilter.all;
      await tester.pumpWidget(
        MaterialApp(
          theme: Sentry.darkTheme,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(800, 600),
                disableAnimations: true,
              ),
              child: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (_, update) => DashboardPanels(
                    overview: overview,
                    selected: selected,
                    onFilter: (value) => update(() => selected = value),
                    onNewCase: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final centre = tester.getCenter(
        find.byIcon(Icons.people_outline_rounded),
      );
      await tester.tapAt(centre + const Offset(31, 0));
      await tester.pump();
      expect(selected, PatientFilter.high);
      await tester.tapAt(centre);
      await tester.pump();
      expect(selected, PatientFilter.all);
      await tester.tapAt(centre - const Offset(31, 0));
      await tester.pump();
      expect(selected, PatientFilter.low);
    },
  );

  testWidgets(
    'Compact desktop rail preserves the chosen destination and keyboard navigation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1260, 820);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(theme: Sentry.theme, home: const WebMainScaffold()),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Collapse sidebar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.byTooltip('Expand sidebar'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(WebSettingsPage), findsOneWidget);
      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(WebSettingsPage), findsOneWidget);
      expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    },
  );
}
