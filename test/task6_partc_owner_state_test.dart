// Part C (owner D5b + O98, 2026-11-03): the owner screen shows the real Task 6
// state of each payment, read from native SQLite (match_status, offer_state).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

void main() {
  OwnerPaymentState s(String? match, String? offer, {bool young = false}) =>
      OwnerLocalLedgerService.ownerStateOf(
        matchStatus: match,
        offerState: offer,
        young: young,
      );

  group('ownerStateOf', () {
    test('an employee confirmed it / it was shown to an employee', () {
      expect(s('one_tap', 'claimed'), OwnerPaymentState.confirmed);
      expect(s('last_four', 'open'), OwnerPaymentState.sent);
      expect(s('last_four', 'published'), OwnerPaymentState.sent);
    });

    test('owner review states', () {
      for (final o in ['owner_review', 'no_code', 'overflow', 'denied', 'failed']) {
        expect(s('last_four', o), OwnerPaymentState.review, reason: o);
      }
      expect(s('conflict', null), OwnerPaymentState.review);
      expect(s('suspect', null), OwnerPaymentState.review);
    });

    test('no request only after the 2-minute window (O91 may still take it)', () {
      for (final m in ['none', 'late', 'ineligible', 'legacy']) {
        expect(s(m, null, young: true), OwnerPaymentState.checking, reason: m);
        expect(s(m, null), OwnerPaymentState.noRequest, reason: m);
      }
      expect(s('last_four', 'late', young: true), OwnerPaymentState.checking);
      expect(s('last_four', 'late'), OwnerPaymentState.noRequest);
    });

    test('undecided or still sending is never called sent or "no request"', () {
      expect(s(null, null), OwnerPaymentState.checking);
      expect(s('retry', null), OwnerPaymentState.checking);
      expect(s('one_tap', null), OwnerPaymentState.checking);
      expect(s('last_four', 'retry'), OwnerPaymentState.checking);
      expect(s('something_new', null), OwnerPaymentState.checking);
    });
  });

  test('UI status: sent·confirmed / waiting·review / no request', () {
    String ui(OwnerPaymentState x) => OwnerLocalLedgerService.uiStatusOf(x);
    expect(ui(OwnerPaymentState.confirmed), 'forwarded');
    expect(ui(OwnerPaymentState.sent), 'forwarded');
    expect(ui(OwnerPaymentState.checking), 'pending');
    expect(ui(OwnerPaymentState.review), 'pending');
    expect(ui(OwnerPaymentState.noRequest), 'notforwarded');
  });

  test('labels: both languages, every one says the payment was received or sent', () {
    for (final x in OwnerPaymentState.values) {
      final am = OwnerLocalLedgerService.stateLabel(x, isAmharic: true);
      expect(am, isNotEmpty);
      // Owner 2026-11-03: no inner reason (time, code, quota…) on the screen.
      for (final hidden in ['ቀን', 'ሰዓት', 'ኮድ', 'ሰርቨር']) {
        expect(am.contains(hidden), isFalse, reason: '$x: $hidden');
      }
      expect(OwnerLocalLedgerService.stateLabel(x, isAmharic: false), isNotEmpty);
    }
    expect(
      OwnerLocalLedgerService.stateLabel(OwnerPaymentState.noRequest, isAmharic: true),
      'ገብቷል · ጥያቄ አልነበረም',
    );
  });

  test('checking window = PaymentMatcher.GRACE_BEFORE_REQUEST_MS (2 min)', () {
    expect(OwnerLocalLedgerService.checkingWindow, const Duration(minutes: 2));
  });

  group('O92 (owner D6): ❌ የእኔ አይደለም asks once', () {
    Future<bool?> ask(WidgetTester tester, String key) async {
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  answer = await confirmRejectOneTap(context, true),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('ይህ ክፍያ የእርስዎ ደንበኛ አይደለም? ለባለቤቱ ይላካል'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('go back = nothing is sent', (tester) async {
      expect(await ask(tester, 'offer_reject_cancel'), isFalse);
    });

    testWidgets('yes = send to the owner', (tester) async {
      expect(await ask(tester, 'offer_reject_confirm'), isTrue);
    });
  });
}
