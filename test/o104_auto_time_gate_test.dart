// O104 (owner 2026-11-27, popup 2026-11-28): the "phone time must be Automatic"
// popup dialog (part A) and the three answers of [ዝለል]/[አቋርጥ] after the time
// check (part B).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/auto_time_gate_page.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

const _channel = MethodChannel('com.example.paybirr/notification_listener');

const _titleAm = 'የስልክዎ ሰዓት Automatic መሆን አለበት';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  /// A home screen with a button that runs the gate check (as OwnerMainScreen does).
  Future<void> pumpHome(
    WidgetTester tester, {
    required ClockTrustCheck isTrusted,
    OpenDateSettings? openSettings,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => PhoneClockGate.check(
              context,
              isAmharic: true,
              isTrusted: isTrusted,
              openSettings: openSettings ?? () async => true,
            ),
            child: const Text('home'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  group('part A: the time popup', () {
    testWidgets('shown as a popup when the phone time is not trusted', (tester) async {
      await pumpHome(tester, isTrusted: () async => false);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text(_titleAm), findsOneWidget);
      expect(
        find.text('PayBirr ክፍያዎችን እንዲያረጋግጥ የስልክዎን ሰዓት ኔትወርክ አብርተው Automatic ያድርጉት።'),
        findsOneWidget,
      );
      expect(find.text('ቅንብር → ቀን እና ሰዓት → «Automatic date & time» ያብሩ።'), findsOneWidget);
      expect(find.text('ወደ ቅንብር ሂድ'), findsOneWidget);
      expect(find.text('እንደገና ፈትሽ'), findsOneWidget);
      expect(find.text('ክፍያዎችን ከበስተጀርባ መቀበል አይቆምም።'), findsNothing);
    });

    testWidgets('not shown when the phone time is trusted', (tester) async {
      await pumpHome(tester, isTrusted: () async => true);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text(_titleAm), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('Back and tapping outside do not close it', (tester) async {
      await pumpHome(tester, isTrusted: () async => false);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text(_titleAm), findsOneWidget);
    });

    testWidgets('"check again": stays while untrusted, closes once trusted', (tester) async {
      bool trusted = false;
      await pumpHome(tester, isTrusted: () async => trusted);
      await tester.tap(find.text('እንደገና ፈትሽ'));
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsOneWidget);
      trusted = true;
      await tester.tap(find.text('እንደገና ፈትሽ'));
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(PhoneClockGate.isOpen, isFalse);
    });

    testWidgets('closes by itself when the app comes back (resume)', (tester) async {
      bool trusted = false;
      await pumpHome(tester, isTrusted: () async => trusted);
      trusted = true; // owner turned Automatic on in the phone settings
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsNothing);
    });

    testWidgets('"go to settings" opens the phone settings', (tester) async {
      int opened = 0;
      await pumpHome(
        tester,
        isTrusted: () async => false,
        openSettings: () async {
          opened++;
          return true;
        },
      );
      await tester.tap(find.text('ወደ ቅንብር ሂድ'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(find.text(_titleAm), findsOneWidget);
    });

    testWidgets('only one page even when checked twice', (tester) async {
      await pumpHome(tester, isTrusted: () async => false);
      final ctx = tester.element(find.text(_titleAm));
      await PhoneClockGate.check(ctx, isAmharic: true, isTrusted: () async => false);
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsOneWidget);
    });

    testWidgets('overlapping checks while awaiting still open only one page', (tester) async {
      final first = Completer<bool>();
      int calls = 0;
      late BuildContext homeCtx;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              homeCtx = context;
              return const Text('home');
            },
          ),
        ),
      ));
      unawaited(PhoneClockGate.check(
        homeCtx,
        isAmharic: true,
        isTrusted: () {
          calls++;
          return first.future;
        },
      ));
      unawaited(PhoneClockGate.check(
        homeCtx,
        isAmharic: true,
        isTrusted: () {
          calls++;
          return Future<bool>.value(false);
        },
      ));
      first.complete(false);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text(_titleAm), findsOneWidget);
      expect(PhoneClockGate.isOpen, isTrue);

      await PhoneClockGate.check(homeCtx, isAmharic: true, isTrusted: () async => false);
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsOneWidget);
      expect(PhoneClockGate.isOpen, isTrue);
    });

    testWidgets('re-opening during close animation keeps the new gate active', (tester) async {
      bool trusted = false;
      late BuildContext homeCtx;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              homeCtx = context;
              return const Text('home');
            },
          ),
        ),
      ));
      unawaited(PhoneClockGate.check(
        homeCtx,
        isAmharic: true,
        isTrusted: () async => trusted,
      ));
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsOneWidget);

      // Trust briefly so the first page starts popping, then re-open before its
      // pop animation finishes (so the old page disposes after the new push).
      trusted = true;
      await tester.tap(find.text('እንደገና ፈትሽ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(PhoneClockGate.isOpen, isFalse);

      trusted = false;
      unawaited(PhoneClockGate.check(
        homeCtx,
        isAmharic: true,
        isTrusted: () async => trusted,
      ));
      await tester.pumpAndSettle();
      expect(find.text(_titleAm), findsOneWidget);
      expect(PhoneClockGate.isOpen, isTrue);
    });

    test('native error → not trusted (fail closed: the page shows)', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: 'X');
      });
      expect(await OwnerLocalLedgerService.isPhoneClockTrusted(), isFalse);
    });

    test('native answer is read as-is', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
        return call.method == 'isPhoneClockTrusted' ? true : null;
      });
      expect(await OwnerLocalLedgerService.isPhoneClockTrusted(), isTrue);
    });
  });

  group('part B: [አቋርጥ] after the time check', () {
    Future<List<String>> tapStop(WidgetTester tester, Object? nativeResult) async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call.method);
        return call.method == 'skipOwnerPayment' ? nativeResult : null;
      });
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => skipPaymentWithFeedback(context, 'p1', true),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump();
      return calls;
    }

    testWidgets('time fits → stopped, as before', (tester) async {
      final calls = await tapStop(tester, 'skipped');
      expect(calls, ['skipOwnerPayment']); // one local call, no network step
      expect(find.text('ተቋርጧል፤ ለሰራተኛ አይላክም። በዛሬው ገቢ ውስጥ ይቆጠራል።'), findsOneWidget);
    });

    testWidgets('time does not fit → the existing "needs review" label', (tester) async {
      await tapStop(tester, 'suspect');
      expect(find.text('⚠️ ግምገማ የሚፈልግ'), findsOneWidget);
      expect(find.textContaining('ተቋርጧል'), findsNothing);
    });

    testWidgets('no trusted clock → nothing changed, check the internet', (tester) async {
      await tapStop(tester, 'need_clock');
      expect(find.text('ማረጋገጥ አልተቻለም። እባክዎ ኢንተርኔት ይፈትሹ።'), findsOneWidget);
      expect(find.textContaining('ተቋርጧል'), findsNothing);
    });

    testWidgets('refused → told so, never "stopped"', (tester) async {
      await tapStop(tester, 'refused');
      expect(find.text('ማቋረጥ አልተቻለም፤ ክፍያው ለሰራተኛ ቀርቦ ሊሆን ይችላል።'), findsOneWidget);
    });

    test('native answers → outcomes (older native `true`/`false` too)', () {
      expect(OwnerLocalLedgerService.skipOutcomeOf('skipped'), OwnerSkipOutcome.skipped);
      expect(OwnerLocalLedgerService.skipOutcomeOf(true), OwnerSkipOutcome.skipped);
      expect(OwnerLocalLedgerService.skipOutcomeOf('suspect'), OwnerSkipOutcome.review);
      expect(OwnerLocalLedgerService.skipOutcomeOf('need_clock'), OwnerSkipOutcome.needsNetwork);
      expect(OwnerLocalLedgerService.skipOutcomeOf('refused'), OwnerSkipOutcome.refused);
      expect(OwnerLocalLedgerService.skipOutcomeOf(false), OwnerSkipOutcome.refused);
      expect(OwnerLocalLedgerService.skipOutcomeOf(null), OwnerSkipOutcome.refused);
    });

    test('a native error → refused (fail closed)', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: 'DB_ERROR');
      });
      expect(await OwnerLocalLedgerService.skipPayment('p1'), OwnerSkipOutcome.refused);
    });

    test('[አቋርጥ] still shows for the same rows (canSkipRow unchanged)', () {
      expect(
        OwnerLocalLedgerService.canSkipRow(
          matchStatus: null,
          offerState: null,
          state: OwnerPaymentState.checking,
          hasEmployee: true,
        ),
        isTrue,
      );
      expect(
        OwnerLocalLedgerService.canSkipRow(
          matchStatus: 'ineligible',
          offerState: null,
          state: OwnerPaymentState.checking,
          hasEmployee: true,
        ),
        isTrue,
      );
    });
  });
}
