// O95 (owner 2026-11-20): the employee's bank row — telebirr · CBE ·
// Abyssinia · Awash always in ONE row; a bank the plan does not allow has a
// small grey lock and a tap only says "contact the owner"; in a Premium shop
// Abyssinia and Awash can be chosen (Awash since 2026-11-20, sender "AWASH BANK").
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/payment_input_section.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/models/payment_request.dart';

void main() {
  group('bank row (pure)', () {
    test('order is telebirr, cbe, boa, awash', () {
      expect(PaymentInputSection.bankRow, const ['telebirr', 'cbe', 'boa', 'awash']);
    });

    test('free shop: boa + awash locked; premium shop: none', () {
      expect(
        PaymentInputSection.lockedBanksFor(Entitlements.freeBanks),
        const ['boa', 'awash'],
      );
      expect(PaymentInputSection.lockedBanksFor(Entitlements.premiumBanks), isEmpty);
    });

    test('messages use the owner\'s words', () {
      expect(
        PaymentInputSection.lockedBankMessage('awash', true),
        'አዋሽ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።',
      );
      expect(
        PaymentInputSection.lockedBankMessage('boa', true),
        'አቢሲኒያ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።',
      );
      expect(
        PaymentInputSection.lockedBankMessage('awash', false),
        'To check Awash Bank payments, please contact the owner.',
      );
    });

    test('one shared font size, never above 13, smaller when narrow', () {
      final wide = PaymentInputSection.sharedChipFontSize(
        row: PaymentInputSection.bankRow,
        locked: const {'boa', 'awash'},
        isAmharic: true,
        maxWidth: 2000,
      );
      final narrow = PaymentInputSection.sharedChipFontSize(
        row: PaymentInputSection.bankRow,
        locked: const {'boa', 'awash'},
        isAmharic: true,
        maxWidth: 260,
      );
      expect(wide, 13);
      expect(narrow, lessThanOrEqualTo(wide));
      expect(narrow, greaterThanOrEqualTo(9));
    });
  });

  group('bank row (widget)', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      required List<String> allowed,
      bool isAmharic = true,
      double width = 360,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      final chosen = <String>[];
      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PaymentInputSection(
                amountController: amount,
                noteController: note,
                onSubmit: () {},
                isAmharic: isAmharic,
                banks: allowed.where(PaymentRequest.capturableBanks.contains).toList(),
                onBankSelected: chosen.add,
                rowBanks: PaymentInputSection.bankRow,
                lockedBanks: PaymentInputSection.lockedBanksFor(allowed),
              ),
            ),
          ),
        ),
      );
      return chosen;
    }

    testWidgets('free shop: 4 banks in one row, 2 grey locks, locked tap = message only',
        (tester) async {
      final chosen = await pump(tester, allowed: Entitlements.freeBanks, width: 320);
      expect(tester.takeException(), isNull); // no overflow on a narrow phone

      final labels = PaymentInputSection.bankRow
          .map((b) => PaymentInputSection.bankLabel(b, true))
          .toList();
      final tops = labels.map((l) => tester.getTopLeft(find.text(l)).dy).toSet();
      expect(tops.length, 1, reason: 'all four banks on the same row');
      final sizes = labels
          .map((l) => tester.widget<Text>(find.text(l)).style?.fontSize)
          .toSet();
      expect(sizes.length, 1, reason: 'one shared font size');

      final locks = find.byIcon(Icons.lock_outline_rounded);
      expect(locks, findsNWidgets(2));
      expect(tester.widget<Icon>(locks.first).color, isNot(equals(Colors.amber)));

      await tester.tap(find.text('አዋሽ'));
      await tester.pump();
      expect(find.text('አዋሽ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።'), findsOneWidget);
      expect(chosen, isEmpty);

      await tester.tap(find.text('ቴሌብር'));
      expect(chosen, const ['telebirr']);
    });

    testWidgets('premium shop: no lock; Abyssinia and Awash selectable',
        (tester) async {
      final chosen = await pump(tester, allowed: Entitlements.premiumBanks);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);

      await tester.tap(find.text('አዋሽ'));
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);
      expect(chosen, const ['awash']);

      await tester.tap(find.text('አቢሲኒያ'));
      expect(chosen, const ['awash', 'boa']);
    });
  });
}
