import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oral_ulcer_ai/new_case_page.dart';
import 'package:oral_ulcer_ai/web/web_new_case_page.dart';

void main() {
  for (final web in [false, true]) {
    testWidgets('Reject incomplete findings on ${web ? "web" : "mobile"}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(web ? 2400 : 640, 4500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(home: web ? const WebNewCasePage() : const NewCasePage()),
      );
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'TEST');
      await tester.enterText(fields.at(1), 'Synthetic Patient');
      await tester.enterText(fields.at(2), '0');
      final submit = find.text(
        'Continue to image',
      );
      Future<void> checkError(String message) async {
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
      }

      await checkError('Please enter a valid patient age');
      await tester.enterText(fields.at(2), '38');
      await checkError('Please select an anatomical site');
      if (!web) {
        await tester.tap(find.text('C. Clinical Examination'));
        await tester.pumpAndSettle();
      }
      await tester.tapAt(
        tester.getCenter(find.text('Select anatomical site').last),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buccal Mucosa').last);
      await tester.pumpAndSettle();
      await checkError('Please select an edge type');
    });
  }
}
