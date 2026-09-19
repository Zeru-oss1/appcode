import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/owner_dashboard/widgets/continue_button.dart';
import 'package:paybirr/owner_screens/owner_dashboard/widgets/header_bar.dart';

/// Regression guards for the Owner Dashboard Skip/Continue separation.
///
/// Skip ("ለጊዜው ዝለል") and Continue ("እሺ ቀጥል") are two independent actions.
/// Neither may drive the other's loading state, and each must block its own
/// repeat taps while a submission is in flight.
void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  group('HeaderBar skip button', () {
    testWidgets('is tappable and shows the arrow when idle', (tester) async {
      var skipTaps = 0;

      await tester.pumpWidget(
        wrap(
          HeaderBar(
            title: 'PayBirr',
            skipLabel: 'Skip for now',
            onSkip: () => skipTaps++,
          ),
        ),
      );

      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('Skip for now'));
      await tester.pump();

      expect(skipTaps, 1);
    });

    testWidgets('shows its own spinner and blocks repeat taps while loading', (
      tester,
    ) async {
      var skipTaps = 0;

      await tester.pumpWidget(
        wrap(
          HeaderBar(
            title: 'PayBirr',
            skipLabel: 'Skip for now',
            onSkip: () => skipTaps++,
            isLoading: true,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsNothing);

      await tester.tap(find.text('Skip for now'));
      await tester.pump();

      expect(skipTaps, 0);
    });
  });

  group('ContinueButton', () {
    testWidgets('is tappable and shows its label when idle', (tester) async {
      var continueTaps = 0;

      await tester.pumpWidget(
        wrap(
          ContinueButton(
            label: 'Continue',
            onPressed: () => continueTaps++,
          ),
        ),
      );

      expect(find.text('Continue'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('Continue'));
      await tester.pump();

      expect(continueTaps, 1);
    });

    testWidgets('shows a spinner and blocks repeat taps while loading', (
      tester,
    ) async {
      var continueTaps = 0;

      await tester.pumpWidget(
        wrap(
          ContinueButton(
            label: 'Continue',
            onPressed: () => continueTaps++,
            isLoading: true,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);

      await tester.tap(find.byType(ContinueButton));
      await tester.pump();

      expect(continueTaps, 0);
    });
  });

  testWidgets(
    'a Skip submission never puts the Continue button into a loading state',
    (tester) async {
      var skipTaps = 0;
      var continueTaps = 0;

      // Mirrors the dashboard wiring: HeaderBar.isLoading is fed by the Skip
      // action only, ContinueButton.isLoading by the Continue action only.
      await tester.pumpWidget(
        wrap(
          Column(
            children: [
              HeaderBar(
                title: 'PayBirr',
                skipLabel: 'Skip for now',
                onSkip: () => skipTaps++,
                isLoading: true, // Skip is in flight.
              ),
              ContinueButton(
                label: 'Continue',
                onPressed: () => continueTaps++,
                isLoading: false, // Continue must stay untouched.
              ),
            ],
          ),
        ),
      );

      // Exactly one spinner on screen, and it belongs to the header (Skip).
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(HeaderBar),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ContinueButton),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      // The Continue button still renders its normal label.
      expect(find.text('Continue'), findsOneWidget);

      // And the in-flight Skip button ignores further taps.
      await tester.tap(find.text('Skip for now'));
      await tester.pump();
      expect(skipTaps, 0);
      expect(continueTaps, 0);
    },
  );
}
