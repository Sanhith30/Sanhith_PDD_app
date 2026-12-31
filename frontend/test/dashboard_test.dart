import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/dashboard_panels.dart';
import 'package:oral_ulcer_ai/design.dart';

void main() {
  final overview = PatientOverview([
    {'id': 6, 'patient_id': 'A', 'risk_category': 'Low Risk'},
    {'id': 5, 'patient_id': 'B', 'risk_category': 'Moderate Risk'},
    {'id': 4, 'patient_id': 'C', 'risk_category': 'HIGH RISK'},
    {'id': 3, 'patient_id': 'D', 'risk_category': 'Pending'},
    {'id': 2, 'patient_id': 'A', 'risk_category': 'High Risk'},
    {'id': 1, 'patient_id': 'E', 'risk_category': 'Intermediate Risk'},
  ]);

  test(
    'Counts all cases, filters by the latest risk per patient and keeps pending records separate',
    () {
      expect(overview.totalCases, 6);
      expect(overview.patients.length, 5);
      expect(overview.counts, {
        PatientFilter.all: 5,
        PatientFilter.low: 1,
        PatientFilter.high: 1,
        PatientFilter.intermediate: 2,
      });
      for (final filter in PatientFilter.values) {
        expect(
          overview.patients.where(filter.includes).length,
          overview.counts[filter],
        );
      }
      expect(
        overview.patients.where(PatientFilter.high.includes).single['id'],
        4,
      );
    },
  );

  for (final (width, scale) in [
    (320.0, 1.4),
    (390.0, 1.0),
    (850.0, 1.0),
    (1300.0, 1.0),
  ]) {
    testWidgets('New case and patient risk controls work at width $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var selected = PatientFilter.all;
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: Sentry.theme,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, update) => DashboardPanels(
                    overview: overview,
                    selected: selected,
                    onFilter: (value) => update(() => selected = value),
                    onNewCase: () => tapped = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        const AssetImage('assets/images/molar.webp'),
      );
      expect(find.text('1 without a risk category'), findsOneWidget);
      await tester.tap(find.text('New case'));
      expect(tapped, isTrue);
      await tester.tap(find.text('High risk'));
      await tester.pump();
      expect(selected, PatientFilter.high);
      await tester.tap(find.text('High risk'));
      await tester.pump();
      expect(selected, PatientFilter.all);
    });
  }
}
