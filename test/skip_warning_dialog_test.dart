import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/owner_dashboard/widgets/skip_warning_dialog.dart';

void main() {
  testWidgets('skip dialog does not continue when the user goes back', (
    tester,
  ) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSkipWarningDialog(
                  context: context,
                  title: 'Skip employee setup?',
                  message: 'You can add an employee later.',
                  backLabel: 'Go back',
                  continueLabel: 'Continue',
                );
              },
              child: const Text('Open dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go back'));
    await tester.pumpAndSettle();

    expect(result, isFalse);
  });

  testWidgets('skip dialog continues only after explicit confirmation', (
    tester,
  ) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSkipWarningDialog(
                  context: context,
                  title: 'Skip employee setup?',
                  message: 'You can add an employee later.',
                  backLabel: 'Go back',
                  continueLabel: 'Continue',
                );
              },
              child: const Text('Open dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(result, isTrue);
  });
}
