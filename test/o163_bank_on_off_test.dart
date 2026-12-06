import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/payment_input_section.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/more/widgets/payment_sources_card.dart';
import 'package:paybirr/owner_screens/widgets/home/bank_chips_section.dart';
import 'package:paybirr/services/entitlements_service.dart';
import 'package:paybirr/services/plan_hint.dart';

// Step 7 / O163: Shop-level bank ON/OFF switches (owner + employee + entitlements).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime now = DateTime.utc(2026, 12, 6, 10);

  group('Entitlements.disabledBanks & effectiveAllowedBanks', () {
    test('missing or malformed disabledBanks defaults to empty list', () {
      for (final bad in <Object?>[null, 'cbe', 123, true, {'cbe': true}]) {
        final e = Entitlements.fromBusinessMap(
          <String, dynamic>{
            'subscriptionTier': 'free',
            'premiumExpiresAt': null,
            'disabledBanks': bad,
          },
          now: now,
        );
        expect(e.disabledBanks, isEmpty);
        expect(e.effectiveAllowedBanks, Entitlements.freeBanks);
      }
    });

    test('normalizes aliases, deduplicates, and ignores unknown banks', () {
      final parsed = Entitlements.parseDisabledBanks(<Object?>[
        ' CBE ',
        'cbe_birr',
        'Abyssinia',
        'boa',
        'dashen',
        42,
        '',
      ]);
      expect(parsed, const <String>['cbe', 'boa']);
    });

    test('Free -> Premium automatically enables Awash + BoA when disabledBanks is empty', () {
      final free = Entitlements.fromBusinessMap(
        const <String, dynamic>{
          'subscriptionTier': 'free',
          'premiumExpiresAt': null,
        },
        now: now,
      );
      expect(free.effectiveAllowedBanks, const <String>['telebirr', 'cbe']);

      final premium = Entitlements.fromBusinessMap(
        const <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': null,
        },
        now: now,
      );
      expect(
        premium.effectiveAllowedBanks,
        const <String>['telebirr', 'cbe', 'awash', 'boa'],
      );
    });

    test('Premium -> Free preserves disabledBanks and enforces Free plan ceiling', () {
      final expiredPremium = Entitlements.fromBusinessMap(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': now.subtract(const Duration(minutes: 1)),
          'disabledBanks': const <String>['telebirr', 'awash'],
        },
        now: now,
      );
      expect(expiredPremium.isPremium, isFalse);
      expect(expiredPremium.allowedBanks, Entitlements.freeBanks);
      expect(expiredPremium.disabledBanks, const <String>['telebirr', 'awash']);
      expect(expiredPremium.effectiveAllowedBanks, const <String>['cbe']);
      expect(expiredPremium.isBankAllowed('telebirr'), isTrue);
      expect(expiredPremium.isBankEffectivelyAllowed('telebirr'), isFalse);
      expect(expiredPremium.isBankEffectivelyAllowed('awash'), isFalse);
      expect(expiredPremium.isBankEffectivelyAllowed('cbe'), isTrue);
    });

    test('all banks OFF yields empty effectiveAllowedBanks while keeping allowedBanks for history', () {
      final freeAllOff = Entitlements.freeWith(
        disabledBanks: const <String>['telebirr', 'cbe'],
      );
      expect(freeAllOff.allowedBanks, Entitlements.freeBanks);
      expect(freeAllOff.effectiveAllowedBanks, isEmpty);
    });
  });

  group('PlanHint with disabledBanks', () {
    test('round-trips disabledBanks and decodes legacy hint without disabled key', () {
      const hint = PlanHint(
        uid: 'emp1',
        businessId: 'shop1',
        premium: true,
        expiresAtMs: null,
        disabledBanks: <String>['awash'],
      );
      final decoded = PlanHint.decode(hint.encode());
      expect(decoded, isNotNull);
      expect(decoded!.sameAs(hint), isTrue);
      expect(decoded.toEntitlements(now).disabledBanks, const <String>['awash']);

      const legacy = '{"v":1,"uid":"emp1","shop":"shop1","premium":false,"exp":null}';
      final legacyDecoded = PlanHint.decode(legacy);
      expect(legacyDecoded, isNotNull);
      expect(legacyDecoded!.disabledBanks, isEmpty);

      const badDisabled =
          '{"v":1,"uid":"emp1","shop":"shop1","premium":false,"exp":null,"disabled":"cbe"}';
      expect(PlanHint.decode(badDisabled), isNull);
    });
  });

  group('EntitlementsService.setBankEnabled', () {
    late StreamController<Map<String, dynamic>?> server;
    late EntitlementsService service;

    setUp(() {
      server = StreamController<Map<String, dynamic>?>.broadcast();
      service = EntitlementsService.forTesting(
        sourceForTest: (_) => server.stream,
        now: () => now,
      );
      service.init('shop1');
    });

    tearDown(() async {
      service.stop();
      await server.close();
    });

    test('rejects invalid input and plan-locked bank', () async {
      server.add(const <String, dynamic>{
        'subscriptionTier': 'free',
        'premiumExpiresAt': null,
        'disabledBanks': <String>[],
      });
      await Future<void>.delayed(Duration.zero);

      expect(
        await service.setBankEnabled(
          businessId: '',
          bankId: 'cbe',
          enabled: false,
          writerForTest: (_, __, ___) async {},
        ),
        BankToggleStatus.invalid,
      );
      expect(
        await service.setBankEnabled(
          businessId: 'shop1',
          bankId: 'dashen',
          enabled: false,
          writerForTest: (_, __, ___) async {},
        ),
        BankToggleStatus.invalid,
      );
      expect(
        await service.setBankEnabled(
          businessId: 'shop1',
          bankId: 'awash',
          enabled: false,
          writerForTest: (_, __, ___) async {},
        ),
        BankToggleStatus.notAllowedByPlan,
      );
    });

    test('blocks double-tap while in flight, returns networkOrTimeout on failure without optimistic mutation', () async {
      server.add(const <String, dynamic>{
        'subscriptionTier': 'free',
        'premiumExpiresAt': null,
        'disabledBanks': <String>[],
      });
      await Future<void>.delayed(Duration.zero);

      final gate = Completer<void>();
      final first = service.setBankEnabled(
        businessId: 'shop1',
        bankId: 'cbe',
        enabled: false,
        writerForTest: (_, __, ___) => gate.future,
      );

      expect(service.isBankToggling('cbe'), isTrue);
      expect(service.togglingBanksNotifier.value, contains('cbe'));

      final second = await service.setBankEnabled(
        businessId: 'shop1',
        bankId: 'cbe',
        enabled: false,
        writerForTest: (_, __, ___) async {},
      );
      expect(second, BankToggleStatus.busy);

      gate.completeError(Exception('offline'));
      expect(await first, BankToggleStatus.networkOrTimeout);
      expect(service.isBankToggling('cbe'), isFalse);
      // No optimistic mutation: CBE is still effectively allowed.
      expect(service.currentForBusiness('shop1').isBankEffectivelyAllowed('cbe'), isTrue);
    });

    test('succeeds on server write and reflects updated server snapshot', () async {
      server.add(const <String, dynamic>{
        'subscriptionTier': 'premium',
        'premiumExpiresAt': null,
        'disabledBanks': <String>[],
      });
      await Future<void>.delayed(Duration.zero);

      final status = await service.setBankEnabled(
        businessId: 'shop1',
        bankId: 'awash',
        enabled: false,
        writerForTest: (bid, bank, enabled) async {
          expect(bid, 'shop1');
          expect(bank, 'awash');
          expect(enabled, isFalse);
          server.add(const <String, dynamic>{
            'subscriptionTier': 'premium',
            'premiumExpiresAt': null,
            'disabledBanks': <String>['awash'],
          });
        },
      );
      await Future<void>.delayed(Duration.zero);

      expect(status, BankToggleStatus.ok);
      expect(service.currentForBusiness('shop1').isBankEffectivelyAllowed('awash'), isFalse);
      expect(service.currentForBusiness('shop1').isBankEffectivelyAllowed('boa'), isTrue);
    });
  });

  group('Owner UI (BankChipsSection & PaymentSourcesCard)', () {
    testWidgets('shows turned-off message on OFF, retry message on failure, and all-banks-off banner', (tester) async {
      final server = StreamController<Map<String, dynamic>?>.broadcast();
      final service = EntitlementsService.forTesting(
        sourceForTest: (_) => server.stream,
        now: () => now,
      );
      addTearDown(() async {
        service.stop();
        await server.close();
      });
      service.init('shop1');
      server.add(const <String, dynamic>{
        'subscriptionTier': 'free',
        'premiumExpiresAt': null,
        'disabledBanks': <String>[],
      });
      await Future<void>.delayed(Duration.zero);

      BankToggleStatus nextResult = BankToggleStatus.networkOrTimeout;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  BankChipsSection(
                    isAmharic: true,
                    isPremium: false,
                    entitlementsService: service,
                    businessId: 'shop1',
                    onToggleBank: (_, __) async => nextResult,
                  ),
                  PaymentSourcesCard(
                    isAmharic: true,
                    isPremium: false,
                    entitlementsService: service,
                    businessId: 'shop1',
                    onToggleBank: (_, __) async => nextResult,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('2 ምንጮች ንቁ ናቸው'), findsOneWidget);
      expect(find.byKey(const ValueKey('all-banks-off-banner')), findsNothing);

      // Failed toggle shows retry message.
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(find.text(BankChipsSection.toggleFailedMessage(true)), findsOneWidget);

      // Successful OFF toggle shows turned-off message.
      nextResult = BankToggleStatus.ok;
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(find.text(BankChipsSection.bankTurnedOffMessage(true)), findsOneWidget);

      // Server confirms all Free banks disabled -> banner appears & Settings card shows 0.
      server.add(const <String, dynamic>{
        'subscriptionTier': 'free',
        'premiumExpiresAt': null,
        'disabledBanks': <String>['telebirr', 'cbe'],
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('all-banks-off-banner')), findsOneWidget);
      expect(find.text('0 ምንጮች ንቁ ናቸው'), findsOneWidget);
    });
  });

  group('Employee UI (PaymentInputSection)', () {
    test('disabledBanksFor intersects planAllowed with disabledBanks', () {
      expect(
        PaymentInputSection.disabledBanksFor(
          Entitlements.freeBanks,
          const <String>['telebirr', 'awash'],
        ),
        const <String>['telebirr'],
      );
      expect(
        PaymentInputSection.disabledBanksFor(
          Entitlements.premiumBanks,
          const <String>['telebirr', 'awash'],
        ),
        const <String>['telebirr', 'awash'],
      );
    });

    test('disabledBankMessage matches exact Amharic and English copy', () {
      expect(
        PaymentInputSection.disabledBankMessage(true),
        'ይህ ባንክ አልተፈቀደልዎትም፤ እባክዎ ባለቤቱን ያነጋግሩ።',
      );
      expect(
        PaymentInputSection.disabledBankMessage(false),
        'This bank is not enabled. Please contact the owner.',
      );
    });

    testWidgets('disabled bank cannot be selected and shows disabledBankMessage on tap', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(380, 900);
      addTearDown(tester.view.reset);

      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      final chosen = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PaymentInputSection(
                amountController: amount,
                noteController: note,
                onSubmit: () {},
                isAmharic: true,
                banks: const <String>['cbe'],
                selectedBank: null,
                onBankSelected: chosen.add,
                rowBanks: PaymentInputSection.bankRow,
                lockedBanks: const <String>['boa', 'awash'],
                disabledBanks: const <String>['telebirr'],
              ),
            ),
          ),
        ),
      );

      // Tapping owner-disabled Telebirr does not select it and shows exact Amharic message.
      await tester.tap(find.text('ቴሌብር'));
      await tester.pump();
      expect(chosen, isEmpty);
      expect(find.text(PaymentInputSection.disabledBankMessage(true)), findsOneWidget);

      // Tapping enabled CBE selects it.
      await tester.tap(find.text('ንግድ ባንክ (CBE)'));
      await tester.pump();
      expect(chosen, const <String>['cbe']);
    });
  });

  group('Owner PlanHint instant cache (resolveOwnerPlanView)', () {
    test('uses remembered owner PlanHint disabledBanks before server confirms and returns checking on first install', () {
      final svc = EntitlementsService.forTesting(now: () => now);

      // First install (no hint, not confirmed): state is checking.
      final firstInstall = svc.resolveOwnerPlanView(
        uid: 'owner1',
        businessId: 'shop1',
      );
      expect(firstInstall.state, PlanDisplayState.checking);

      // Restore cached owner PlanHint with telebirr + awash disabled.
      const cached = PlanHint(
        uid: 'owner1',
        businessId: 'shop1',
        premium: true,
        expiresAtMs: null,
        disabledBanks: <String>['telebirr', 'awash'],
      );
      svc.restoreHint(null, ownerRaw: cached.encode());

      final remembered = svc.resolveOwnerPlanView(
        uid: 'owner1',
        businessId: 'shop1',
      );
      expect(remembered.state, PlanDisplayState.remembered);
      expect(remembered.plan.isPremium, isTrue);
      expect(remembered.plan.disabledBanks, const <String>['telebirr', 'awash']);
      expect(
        remembered.plan.effectiveAllowedBanks,
        const <String>['cbe', 'boa'],
      );

      // Sign-out clears cached hint immediately.
      svc.forgetHint();
      expect(
        svc.resolveOwnerPlanView(uid: 'owner1', businessId: 'shop1').state,
        PlanDisplayState.checking,
      );
    });
  });
}
