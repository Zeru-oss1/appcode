// Step 7: the owner paused this employee — pure decision, notice text and
// the closed request form. Widgets here need no Firebase; the session
// listener itself (AppSession) is not pumpable without Firebase.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/payment_input_section.dart';
import 'package:paybirr/services/app_session.dart';

const _am = 'አገልግሎትዎ ለጊዜው ቆሟል። እባክዎ ባለቤቱን ያነጋግሩ።';
const _en = 'Your service is paused. Please contact the owner.';

Widget _host({
  required bool isAmharic,
  required VoidCallback onSubmit,
  required TextEditingController amount,
  required TextEditingController note,
  List<String> picked = const [],
}) {
  // Same wiring as EmployeeHomeTab: the section follows the session notifier.
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ValueListenableBuilder<bool>(
          valueListenable: AppSession.employeePaused,
          builder: (context, paused, _) => PaymentInputSection(
            amountController: amount,
            noteController: note,
            onSubmit: onSubmit,
            paused: paused,
            isAmharic: isAmharic,
            banks: const ['telebirr', 'cbe'],
            selectedBank: null,
            onBankSelected: picked.add,
            rowBanks: PaymentInputSection.bankRow,
            lockedBanks: PaymentInputSection.lockedBanksFor(const ['telebirr', 'cbe']),
          ),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() => AppSession.employeePaused.value = false);

  group('pausedFromConnection', () {
    test('only a bool true pauses', () {
      expect(AppSession.pausedFromConnection({'isPaused': true}), isTrue);
      expect(AppSession.pausedFromConnection({'isPaused': false}), isFalse);
      expect(AppSession.pausedFromConnection(<String, dynamic>{}), isFalse);
      expect(AppSession.pausedFromConnection({'isPaused': null}), isFalse);
      expect(AppSession.pausedFromConnection({'isPaused': 'true'}), isFalse);
      expect(AppSession.pausedFromConnection({'isPaused': 1}), isFalse);
      expect(AppSession.pausedFromConnection(null), isFalse);
    });

    test('notifier starts false and notifies both ways', () {
      expect(AppSession.employeePaused.value, isFalse);
      final seen = <bool>[];
      void listener() => seen.add(AppSession.employeePaused.value);
      AppSession.employeePaused.addListener(listener);
      AppSession.employeePaused.value = true;
      AppSession.employeePaused.value = false;
      AppSession.employeePaused.removeListener(listener);
      expect(seen, [true, false]);
    });
  });

  test('owner-approved wording', () {
    expect(EmployeePausedNotice.message(true), _am);
    expect(EmployeePausedNotice.message(false), _en);
  });

  for (final am in [true, false]) {
    final lang = am ? 'Amharic' : 'English';

    testWidgets('not paused ($lang): form open, no notice', (tester) async {
      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      var sent = 0;
      await tester.pumpWidget(_host(
        isAmharic: am, onSubmit: () => sent++, amount: amount, note: note,
      ));
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsNothing);
      expect(find.text(_am), findsNothing);
      expect(find.text(_en), findsNothing);
      await tester.tap(find.byType(ElevatedButton));
      expect(sent, 1);
      expect(tester.widget<TextField>(find.byType(TextField).first).enabled, isTrue);
    });

    testWidgets('paused ($lang): notice shown, form closed, flips live',
        (tester) async {
      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      var sent = 0;
      final picked = <String>[];
      AppSession.employeePaused.value = true;
      await tester.pumpWidget(_host(
        isAmharic: am, onSubmit: () => sent++, amount: amount, note: note,
        picked: picked,
      ));
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
      expect(find.text(am ? _am : _en), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.enabled, isFalse);
      }
      await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
      await tester.tap(
        find.text(am ? 'ቴሌብር' : 'telebirr'),
        warnIfMissed: false,
      );
      expect(sent, 0);
      expect(picked, isEmpty);

      // The owner resumes him: everything re-opens without a restart.
      AppSession.employeePaused.value = false;
      await tester.pump();
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsNothing);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull);
      await tester.tap(find.text(am ? 'ቴሌብር' : 'telebirr'));
      expect(picked, ['telebirr']);

      // And paused again live.
      AppSession.employeePaused.value = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
    });

    testWidgets('notice ($lang): no overflow at 320x568', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: EmployeePausedNotice(isAmharic: am),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text(am ? _am : _en), findsOneWidget);
    });
  }

  // English is left out: the test font (Ahem) is wider than the app font and
  // already overflows the unchanged "Wait for Payment" button row at 320 px.
  testWidgets('paused form (Amharic): no overflow at 320x568', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final amount = TextEditingController();
    final note = TextEditingController();
    addTearDown(amount.dispose);
    addTearDown(note.dispose);
    AppSession.employeePaused.value = true;
    await tester.pumpWidget(_host(
      isAmharic: true, onSubmit: () {}, amount: amount, note: note,
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
  });
}
