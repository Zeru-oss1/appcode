import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/payment_input_section.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/services/entitlements_service.dart';
import 'package:paybirr/services/plan_hint.dart';

// O134 (owner 2026-11-21): the employee bank row shows the last
// server-confirmed plan at once, the server's answer replaces it, and an
// unknown plan says "checking" — never "contact the owner".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime now = DateTime.utc(2026, 11, 21, 9);
  const String uid = 'emp1';
  const String shop = 'shopA';

  String premiumHint({int? expMs, String hintUid = uid, String hintShop = shop}) =>
      PlanHint(
        uid: hintUid,
        businessId: hintShop,
        premium: true,
        expiresAtMs: expMs,
      ).encode();

  group('PlanHint', () {
    test('round trip', () {
      const hint = PlanHint(uid: uid, businessId: shop, premium: true, expiresAtMs: 5);
      final back = PlanHint.decode(hint.encode());
      expect(back, isNotNull);
      expect(back!.sameAs(hint), isTrue);
    });

    test('bad data = no hint (fail closed)', () {
      for (final raw in <String?>[
        null,
        '',
        'not json',
        '{"v":2,"uid":"a","shop":"b","premium":true}',
        '{"v":1,"uid":"","shop":"b","premium":true}',
        '{"v":1,"uid":"a","shop":"x/y","premium":true}',
        '{"v":1,"uid":"a","shop":"b","premium":"yes","exp":null}',
        '{"v":1,"uid":"a","shop":"b","premium":true}',
        '{"v":1,"uid":"a","shop":"b","premium":true,"exp":"soon"}',
      ]) {
        expect(PlanHint.decode(raw), isNull, reason: '$raw');
      }
    });

    test('expired Premium is shown as Free; no end stays Premium', () {
      final past = now.subtract(const Duration(minutes: 1)).millisecondsSinceEpoch;
      final future = now.add(const Duration(days: 3)).millisecondsSinceEpoch;
      expect(
        const PlanHint(uid: uid, businessId: shop, premium: true).toEntitlements(now).isPremium,
        isTrue,
      );
      expect(
        PlanHint(uid: uid, businessId: shop, premium: true, expiresAtMs: past)
            .toEntitlements(now)
            .isPremium,
        isFalse,
      );
      expect(
        PlanHint(uid: uid, businessId: shop, premium: true, expiresAtMs: future)
            .toEntitlements(now)
            .isPremium,
        isTrue,
      );
    });
  });

  group('EntitlementsService.employeePlanView', () {
    late StreamController<Map<String, dynamic>?> server;
    late EntitlementsService service;

    setUp(() {
      server = StreamController<Map<String, dynamic>?>.broadcast();
      service = EntitlementsService.forTesting(
        source: (_) => server.stream,
        now: () => now,
      );
    });

    tearDown(() async {
      service.stop();
      await server.close();
    });

    test('nothing known = checking', () {
      final view = service.employeePlanView(uid: uid, boundBusinessId: '');
      expect(view.state, PlanDisplayState.checking);
      expect(view.plan.isPremium, isFalse);
    });

    test('remembered Premium shows at once, even while the bind runs', () {
      service.restoreHint(premiumHint());
      final view = service.employeePlanView(uid: uid, boundBusinessId: '');
      expect(view.state, PlanDisplayState.remembered);
      expect(view.plan.isBankAllowed('boa'), isTrue);
      expect(view.plan.isBankAllowed('awash'), isTrue);
    });

    test('another user or another shop never sees the hint', () {
      service.restoreHint(premiumHint());
      expect(
        service.employeePlanView(uid: 'other', boundBusinessId: '').state,
        PlanDisplayState.checking,
      );
      expect(
        service.employeePlanView(uid: '', boundBusinessId: '').state,
        PlanDisplayState.checking,
      );
      expect(
        service.employeePlanView(uid: uid, boundBusinessId: 'shopB').state,
        PlanDisplayState.checking,
      );
    });

    test('server answer replaces the hint and is remembered when changed', () async {
      service.restoreHint(premiumHint());
      service.init(shop, rememberForUid: uid);
      // Before the server: still the remembered plan.
      expect(
        service.employeePlanView(uid: uid, boundBusinessId: shop).state,
        PlanDisplayState.remembered,
      );
      // Server says Free (plan ended while the app was closed).
      server.add(<String, dynamic>{
        'subscriptionTier': 'free',
        'premiumExpiresAt': null,
      });
      await Future<void>.delayed(Duration.zero);
      final view = service.employeePlanView(uid: uid, boundBusinessId: shop);
      expect(view.state, PlanDisplayState.confirmed);
      expect(view.plan.isPremium, isFalse);
      // Next open (bind not done yet): the remembered plan is now Free.
      service.stop();
      final next = service.employeePlanView(uid: uid, boundBusinessId: '');
      expect(next.state, PlanDisplayState.remembered);
      expect(next.plan.isPremium, isFalse);
    });

    test('owner init (no uid) remembers nothing', () async {
      service.init(shop);
      server.add(<String, dynamic>{
        'subscriptionTier': 'premium',
        'premiumExpiresAt': null,
      });
      await Future<void>.delayed(Duration.zero);
      service.stop();
      expect(
        service.employeePlanView(uid: uid, boundBusinessId: '').state,
        PlanDisplayState.checking,
      );
    });

    test('stop() keeps the hint (network failure); forgetHint() drops it', () {
      service.restoreHint(premiumHint());
      service.stop();
      expect(
        service.employeePlanView(uid: uid, boundBusinessId: '').state,
        PlanDisplayState.remembered,
      );
      service.forgetHint();
      expect(
        service.employeePlanView(uid: uid, boundBusinessId: '').state,
        PlanDisplayState.checking,
      );
    });
  });

  group('EntitlementsService dead listener (O134)', () {
    const premium = <String, dynamic>{
      'subscriptionTier': 'premium',
      'premiumExpiresAt': null,
    };

    test('a confirmed plan answers at once: no new listener, no wait', () async {
      var attaches = 0;
      final server = StreamController<Map<String, dynamic>?>.broadcast();
      final service = EntitlementsService.forTesting(
        source: (_) {
          attaches++;
          return server.stream;
        },
        now: () => now,
      );
      service.init(shop, rememberForUid: uid);
      server.add(premium);
      await Future<void>.delayed(Duration.zero);
      for (var i = 0; i < 5; i++) {
        expect(await service.ensureReady(shop), isTrue);
      }
      expect(attaches, 1);
      service.stop();
      await server.close();
    });

    test('after a listener error, waiting for the plan attaches once again', () async {
      var attaches = 0;
      final streams = <StreamController<Map<String, dynamic>?>>[];
      final service = EntitlementsService.forTesting(
        source: (_) {
          attaches++;
          final c = StreamController<Map<String, dynamic>?>.broadcast();
          streams.add(c);
          return c.stream;
        },
        now: () => now,
      );
      service.init(shop, rememberForUid: uid);
      streams[0].addError(StateError('denied'));
      await Future<void>.delayed(Duration.zero);

      // A plain init() never re-attaches (no loop on a refused read).
      service.init(shop);
      service.init(shop);
      expect(attaches, 1);

      // Too soon after the failure: no new attach, answer is "not ready".
      service.reattachGap = const Duration(hours: 1);
      expect(await service.ensureReady(shop), isFalse);
      expect(attaches, 1);

      // Gap passed: ONE new attach; the server answer makes it ready and is
      // still remembered for the same employee.
      service.reattachGap = Duration.zero;
      final waiting = service.ensureReady(shop);
      expect(attaches, 2);
      streams[1].add(premium);
      expect(await waiting, isTrue);
      expect(await service.ensureReady(shop), isTrue);
      expect(attaches, 2);
      service.stop();
      final next = service.employeePlanView(uid: uid, boundBusinessId: '');
      expect(next.state, PlanDisplayState.remembered);
      expect(next.plan.isPremium, isTrue);
      for (final c in streams) {
        await c.close();
      }
    });
  });

  group('Owner plan display', () {
    test('cached Premium is only shown for the matching owner and shop', () async {
      final server = StreamController<Map<String, dynamic>?>.broadcast();
      final service = EntitlementsService.forTesting(source: (_) => server.stream, now: () => now);
      addTearDown(() async { service.stop(); await server.close(); });
      service.restoreHint(null, ownerRaw: premiumHint(hintUid: 'owner'));
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).state,
          PlanDisplayState.remembered);
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).plan.isPremium, isTrue);
      expect(service.ownerPlanView(uid: uid, businessId: shop).state, PlanDisplayState.checking);
      expect(service.ownerPlanView(uid: 'owner', businessId: 'other').state, PlanDisplayState.checking);
      expect(service.employeePlanView(uid: 'owner', boundBusinessId: shop).state, PlanDisplayState.checking);
      service.init(shop, rememberForUid: 'owner', forOwner: true);
      expect(service.currentForBusiness(shop).isPremium, isFalse);
      expect(await service.ensureReady(shop, timeout: const Duration(milliseconds: 5)), isFalse);
      server.add({'subscriptionTier': 'free', 'premiumExpiresAt': null});
      expect(await service.ensureReady(shop), isTrue);
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).state, PlanDisplayState.confirmed);
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).plan.isPremium, isFalse);
      service.stop();
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).plan.isPremium, isFalse);
      service.forgetHint();
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).state, PlanDisplayState.checking);
    });

    test('owner entry points reuse one shop listener', () async {
      var subscriptions = 0;
      final server = StreamController<Map<String, dynamic>?>.broadcast();
      final service = EntitlementsService.forTesting(source: (_) {
        subscriptions++;
        return server.stream;
      }, now: () => now);
      addTearDown(() async { service.stop(); await server.close(); });
      service.init(shop, rememberForUid: 'owner', forOwner: true);
      service.init(shop, rememberForUid: 'owner', forOwner: true);
      final ready = service.ensureReady(shop);
      server.add({'subscriptionTier': 'premium', 'premiumExpiresAt': null});
      expect(await ready, isTrue);
      expect(subscriptions, 1);
    });

    test('a removed shop clears the cached plan without retrying its read', () async {
      var subscriptions = 0;
      final server = StreamController<Map<String, dynamic>?>.broadcast();
      final service = EntitlementsService.forTesting(source: (_) {
        subscriptions++;
        return server.stream;
      }, now: () => now);
      addTearDown(() async { service.stop(); await server.close(); });
      service.restoreHint(null, ownerRaw: premiumHint(hintUid: 'owner'));
      service.init(shop, rememberForUid: 'owner', forOwner: true);
      server.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(service.hasTerminalPlanFailureFor(shop), isTrue);
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).state,
          PlanDisplayState.checking);
      expect(await service.ensureReady(shop), isFalse);
      expect(subscriptions, 1);
    });

    test('an expired owner hint is not Premium', () {
      final service = EntitlementsService.forTesting(source: (_) => const Stream.empty(), now: () => now);
      service.restoreHint(null, ownerRaw: premiumHint(hintUid: 'owner', expMs: now.millisecondsSinceEpoch));
      expect(service.ownerPlanView(uid: 'owner', businessId: shop).plan.isPremium, isFalse);
    });
  });

  group('PaymentInputSection checking chips', () {
    Future<void> pump(WidgetTester tester, {required bool am}) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PaymentInputSection(
                amountController: TextEditingController(),
                noteController: TextEditingController(),
                onSubmit: () {},
                isAmharic: am,
                banks: Entitlements.freeBanks,
                onBankSelected: (_) {},
                rowBanks: PaymentInputSection.bankRow,
                checkingBanks: const <String>['boa', 'awash'],
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('hourglass, no lock; tap says checking, not contact owner', (
      tester,
    ) async {
      await pump(tester, am: false);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
      expect(find.byIcon(Icons.hourglass_top_rounded), findsNWidgets(2));
      await tester.tap(find.byIcon(Icons.hourglass_top_rounded).first);
      await tester.pump();
      expect(find.text(PaymentInputSection.checkingBankMessage(false)), findsOneWidget);
      expect(find.textContaining('contact the owner'), findsNothing);
    });
  });
}
