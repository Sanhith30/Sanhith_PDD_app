import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oral_ulcer_ai/analytics_page.dart';
import 'package:oral_ulcer_ai/case_detail_page.dart';
import 'package:oral_ulcer_ai/clinical_findings.dart';
import 'package:oral_ulcer_ai/design.dart';
import 'package:oral_ulcer_ai/web/web_case_detail_page.dart';
import 'package:oral_ulcer_ai/web/web_analytics_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object> _sample(int id, String risk, String site, int daysAgo) => {
  'id': id,
  'patient_id': 'TEST-$id',
  'patient_name': 'Sample $id',
  'patient_age': 20 + id,
  'patient_sex': id == 1 ? 'Female' : 'Male',
  'created_at': DateTime.now()
      .subtract(Duration(days: daysAgo))
      .millisecondsSinceEpoch,
  'status': 'Completed',
  'risk_category': risk,
  'risk_score': id == 1 ? 85 : 32,
  'clinical_score': id == 1 ? 88 : 35,
  'visual_score': id == 1 ? 82 : 29,
  'confidence': 94,
  'biopsy_recommendation': id == 1
      ? 'Urgent Biopsy Required'
      : 'Topical Management / Review in 2 weeks',
  'clinical_json': jsonEncode({
    'clinicalExam': {'site': site, 'bleeding': id == 1},
    'demographics': {'smokingStatus': 'No', 'smokelessTobacco': false},
  }),
};

final _cases = [
  _sample(1, 'High Risk', 'Tongue (Lateral) ⚠️', 1),
  _sample(2, 'Low', 'Buccal Mucosa', 14),
  _sample(2, 'High', 'Tongue (Lateral) ⚠️', 21),
  {..._sample(3, 'Low', 'Tongue (Lateral) ⚠️', 22), 'status': 'Pending'},
];

Future<void> _mount(
  WidgetTester tester, {
  required bool web,
  required double width,
}) async {
  SharedPreferences.setMockInitialValues({});
  await tester.binding.setSurfaceSize(Size(width, 824));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: width == 320 ? Sentry.darkTheme : Sentry.theme,
      home: web ? const WebAnalyticsPage() : const AnalyticsPage(),
    ),
  );
  await tester.pumpAndSettle();
}

void _checkCount(int count) {
  final card = find
      .ancestor(of: find.text('Total cases'), matching: find.byType(InkWell))
      .first;
  expect(
    find.descendant(of: card, matching: find.text('$count')),
    findsOneWidget,
  );
}

void main() {
  for (final (web, width) in [(false, 390.0), (true, 1280.0), (true, 320.0)]) {
    testWidgets('Completed case analytics at $width on web=$web', (
      tester,
    ) async {
      final requests = <Uri>[];
      await http.runWithClient(
        () async {
          await _mount(tester, web: web, width: width);
          expect(requests.single.queryParameters, {'completed': 'true'});
          _checkCount(2);
          expect(find.text('Tobacco Habit'), findsOneWidget);
          await tester.tap(find.text('7D'));
          await tester.pumpAndSettle();
          _checkCount(1);
          await tester.tap(find.text('ALL'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'TEST-2');
          await tester.pumpAndSettle();
          _checkCount(1);
          await tester.enterText(find.byType(TextField), '');
          await tester.pumpAndSettle();
          _checkCount(2);
          await tester.tap(find.text('High risk'));
          await tester.pumpAndSettle();
          _checkCount(1);
          await tester.tap(find.text('High risk'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Bleeding'));
          await tester.pumpAndSettle();
          _checkCount(1);
          final remaining = {
            'Diagnostic consensus',
            'ORAL ANATOMICAL HEATMAP',
            'PATIENT DEMOGRAPHICS',
            'DIAGNOSTIC RISK DISTRIBUTION',
            '1 (100%)',
            'SCREENING RATE VOLUMES',
            'CLINICAL FEATURE IMPORTANCE',
            'CLINICAL AGREEMENT DISTRIBUTION',
            'HABIT RISK CORRELATION',
            'ANATOMICAL FREQUENCIES',
            'RECOMMENDATIONS',
            'AUDIT EXPORTS REGISTRY',
          };
          final scroll = tester
              .state<ScrollableState>(
                find
                    .descendant(
                      of: find.byType(CustomScrollView),
                      matching: find.byType(Scrollable),
                    )
                    .first,
              )
              .position;
          for (var step = 0; step < 30; step++) {
            remaining.removeWhere(
              (text) => find.text(text).evaluate().isNotEmpty,
            );
            if (scroll.extentAfter == 0) break;
            scroll.jumpTo(
              (scroll.pixels + 450).clamp(0, scroll.maxScrollExtent),
            );
            await tester.pumpAndSettle();
          }
          expect(remaining, isEmpty);
        },
        () => MockClient((request) async {
          if (request.url.path == '/cases') {
            requests.add(request.url);
            return http.Response(
              jsonEncode(_cases),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{}', 200);
        }),
      );
    });
  }

  testWidgets(
    'Web distinguishes a failed request from an empty caseload and can refresh',
    (tester) async {
      var loads = 0;
      await http.runWithClient(
        () async {
          await _mount(tester, web: true, width: 1024);
          expect(find.text('Could not load completed cases.'), findsOneWidget);
          expect(find.text('Export report'), findsNothing);
          await tester.tap(find.text('Try again'));
          await tester.pumpAndSettle();
          _checkCount(2);
          expect(find.text('Export report'), findsOneWidget);
          await tester.tap(find.text('Dental registration'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField), 'TEST-REG');
          await tester.tap(find.text('Save'));
          await tester.pumpAndSettle();
          expect(find.text('Registration · TEST-REG'), findsOneWidget);
          await tester.tap(find.byTooltip('Refresh analytics'));
          await tester.pumpAndSettle();
          expect(find.text('No diagnostic logs found'), findsOneWidget);
          expect(find.text('Export report'), findsNothing);
          expect(find.text('Registration · TEST-REG'), findsOneWidget);
          expect(loads, 3);
        },
        () => MockClient((request) async {
          if (request.url.path != '/cases') return http.Response('{}', 200);
          return switch (++loads) {
            1 => http.Response('{}', 503),
            2 => http.Response(
              jsonEncode(_cases),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
            _ => http.Response('[]', 200),
          };
        }),
      );
    },
  );

  test('Unrecorded findings are not displayed as negative results', () {
    final fields = clinicalSections('{}');
    expect(fields.first.fields['Autoimmune'], 'N/A');
    expect(fields.last.fields['Weight Loss'], 'N/A');
    expect(fields.last.fields, isNot(contains('Node Mobility')));
    expect(clinicalSections('invalid').last.fields['Fever'], 'N/A');
  });

  for (final (web, width) in [(false, 390.0), (true, 1280.0), (true, 360.0)]) {
    testWidgets(
      'Saved case fields and completed visit trend at $width on web=$web',
      (tester) async {
        final sample = {
          ..._cases.first,
          'clinical_json': jsonEncode({
            'demographics': {
              'smokingStatus': 'Yes',
              'smokingFrequency': 'Daily',
              'autoimmune': true,
              'chemotherapy': false,
            },
            'associatedFindings': {
              'lymphPalpable': true,
              'nodeMobility': 'Mobile',
              'paraesthesia': false,
              'weightLoss': true,
              'fever': false,
            },
          }),
        };
        final visits = [
          {...sample, 'risk_score': 54},
          {...sample, 'risk_score': 0, 'status': 'Pending Image Analysis'},
          {...sample, 'risk_score': null},
          _cases.first,
        ];
        await http.runWithClient(
          () async {
            SharedPreferences.setMockInitialValues({});
            await tester.binding.setSurfaceSize(Size(width, 824));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            await tester.pumpWidget(
              MaterialApp(
                theme: Sentry.theme,
                onGenerateRoute: (_) => MaterialPageRoute(
                  settings: const RouteSettings(arguments: 1),
                  builder: (_) =>
                      web ? const WebCaseDetailPage() : const CaseDetailPage(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('D · Associated Findings'), findsOneWidget);
            for (final section in clinicalSections(sample['clinical_json'])) {
              for (final field in section.fields.entries) {
                expect(
                  find.text(web ? '${field.key}: ${field.value}' : field.key),
                  findsOneWidget,
                );
              }
            }
            expect(find.text('Clinical Risk Progression'), findsOneWidget);
            final chart = tester.widget<LineChart>(find.byType(LineChart));
            expect(chart.data.lineBarsData.single.spots.map((spot) => spot.y), [
              54,
              85,
            ]);
          },
          () => MockClient((request) async {
            final body = switch (request.url.path) {
              '/cases/1' => sample,
              '/patients/TEST-1/history' => visits,
              _ => throw StateError('Unexpected request'),
            };
            return http.Response(
              jsonEncode(body),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
      },
    );
  }
}
