import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/widgets/home/free_plan_downgrade_card.dart';
import 'package:paybirr/owner_screens/widgets/home/premium_expiry_reminder_dialog.dart';
import 'package:paybirr/services/entitlements_service.dart';
import 'package:paybirr/services/premium_downgrade_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PremiumDowngradeService.clearServerClockCacheForTest();
  });

  group('O54 pickExcessConnections & pickExcessAcceptedEmployees', () {
    test('1 accepted + 1 pending at Free limit cancels pending and keeps accepted', () {
      final employees = <Map<String, dynamic>>[
        {
          'connectionId': 'conn_pending',
          'status': 'pending',
          'isPending': true,
          'requestedAtMs': 1000,
          'phone': '+251911000002',
        },
        {
          'connectionId': 'conn_accepted',
          'status': 'accepted',
          'isPending': false,
          'respondedAtMs': 2000,
          'requestedAtMs': 1500,
          'name': 'Abebe',
        },
      ];

      final selection = PremiumDowngradeService.pickExcessConnections(
        employees,
        maxAllowed: Entitlements.free.maxEmployees,
      );

      expect(selection.kept.map((e) => e['connectionId']), ['conn_accepted']);
      expect(selection.excess, isEmpty);
      expect(selection.keptPending, isEmpty);
      expect(
        selection.excessPending.map((e) => e['connectionId']),
        ['conn_pending'],
      );
      expect(selection.hasExcess, isTrue);
    });

    test('2 accepted at Free limit keeps first-connected by respondedAtMs and removes 2nd', () {
      final employees = <Map<String, dynamic>>[
        {
          'connectionId': 'conn_second',
          'status': 'accepted',
          'isPending': false,
          'respondedAtMs': 5000,
          'requestedAtMs': 1000,
          'employeeSlot': 2,
          'name': 'Kebede',
        },
        {
          'connectionId': 'conn_first',
          'status': 'accepted',
          'isPending': false,
          'respondedAtMs': 2000,
          'requestedAtMs': 1500,
          'employeeSlot': 1,
          'name': 'Abebe',
        },
      ];

      final selection = PremiumDowngradeService.pickExcessConnections(
        employees,
        maxAllowed: Entitlements.free.maxEmployees,
      );

      expect(selection.kept.map((e) => e['connectionId']), ['conn_first']);
      expect(selection.excess.map((e) => e['connectionId']), ['conn_second']);
      expect(selection.excessPending, isEmpty);
    });

    test('tie-breakers order accepted by requestedAtMs, employeeSlot, then connectionId', () {
      final employees = <Map<String, dynamic>>[
        {
          'connectionId': 'conn_b',
          'status': 'accepted',
          'isPending': false,
          'respondedAtMs': 3000,
          'requestedAtMs': 1000,
          'employeeSlot': 2,
        },
        {
          'connectionId': 'conn_a',
          'status': 'accepted',
          'isPending': false,
          'respondedAtMs': 3000,
          'requestedAtMs': 1000,
          'employeeSlot': 1,
        },
      ];

      final selection = PremiumDowngradeService.pickExcessConnections(
        employees,
        maxAllowed: Entitlements.free.maxEmployees,
      );

      expect(selection.kept.map((e) => e['connectionId']), ['conn_a']);
      expect(selection.excess.map((e) => e['connectionId']), ['conn_b']);
    });

    test('0 accepted + 2 pending at Free limit keeps oldest pending and cancels 2nd', () {
      final employees = <Map<String, dynamic>>[
        {
          'connectionId': 'pend_new',
          'status': 'pending',
          'isPending': true,
          'requestedAtMs': 4000,
        },
        {
          'connectionId': 'pend_old',
          'status': 'pending',
          'isPending': true,
          'requestedAtMs': 2000,
        },
      ];

      final selection = PremiumDowngradeService.pickExcessConnections(
        employees,
        maxAllowed: Entitlements.free.maxEmployees,
      );

      expect(selection.kept, isEmpty);
      expect(selection.excess, isEmpty);
      expect(selection.keptPending.map((e) => e['connectionId']), ['pend_old']);
      expect(
        selection.excessPending.map((e) => e['connectionId']),
        ['pend_new'],
      );
    });
  });

  group('O54 server-clock verification & last-day reminder window', () {
    final expiry = DateTime.utc(2026, 11, 25, 12, 0);
    final timedPremium = ConfirmedRetentionPlan(
      days: Entitlements.premium().retentionDays,
      freeDays: Entitlements.free.retentionDays,
      longestDays: Entitlements.premium().retentionDays,
      isPremium: true,
      premiumExpiresAtMs: expiry.millisecondsSinceEpoch,
    );

    test('fake future phone clock cannot trigger downgrade when server clock is before expiry', () async {
      final status = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        localNow: expiry.add(const Duration(days: 2)),
        serverClockFetcher: () async => expiry.subtract(const Duration(hours: 3)),
      );
      expect(status, PremiumExpiryVerification.activePremium);
    });

    test('offline / null server clock returns unverified (fail-closed)', () async {
      final status = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        localNow: expiry.add(const Duration(hours: 1)),
        serverClockFetcher: () async => null,
      );
      expect(status, PremiumExpiryVerification.unverified);
      expect(
        await PremiumDowngradeService.isServerVerifiedExpiredOrFree(
          timedPremium,
          localNow: expiry.add(const Duration(hours: 1)),
          serverClockFetcher: () async => null,
        ),
        isFalse,
      );
    });

    test('server clock at or after expiry returns expiredOrFree', () async {
      final status = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        localNow: expiry.add(const Duration(minutes: 1)),
        serverClockFetcher: () async => expiry,
      );
      expect(status, PremiumExpiryVerification.expiredOrFree);
    });

    test('rolled-back phone clock cannot bypass expiry when server clock is past expiry', () async {
      final status = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        uid: 'owner_rollback',
        localNow: expiry.subtract(const Duration(days: 30)),
        serverClockFetcher: () async => expiry.add(const Duration(minutes: 5)),
      );
      expect(status, PremiumExpiryVerification.expiredOrFree);
    });

    test('server clock is fetched at most once per session (cached with monotonic Stopwatch)', () async {
      var fetchCalls = 0;
      Future<DateTime?> fetcher() async {
        fetchCalls++;
        return expiry.subtract(const Duration(hours: 2));
      }

      final first = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        uid: 'owner_cached',
        serverClockFetcher: fetcher,
      );
      final second = await PremiumDowngradeService.verifyPlanStatus(
        timedPremium,
        uid: 'owner_cached',
        serverClockFetcher: fetcher,
      );
      expect(first, PremiumExpiryVerification.activePremium);
      expect(second, PremiumExpiryVerification.activePremium);
      expect(fetchCalls, 1);
      expect(
        PremiumDowngradeService.cachedServerNowUtc(uid: 'owner_cached'),
        isNotNull,
      );
    });

    test('lifetime Premium is activePremium and explicit Free is expiredOrFree', () async {
      final lifetime = ConfirmedRetentionPlan(
        days: Entitlements.premium().retentionDays,
        freeDays: Entitlements.free.retentionDays,
        longestDays: Entitlements.premium().retentionDays,
        isPremium: true,
        premiumExpiresAtMs: null,
      );
      final freePlan = ConfirmedRetentionPlan(
        days: Entitlements.free.retentionDays,
        freeDays: Entitlements.free.retentionDays,
        longestDays: Entitlements.premium().retentionDays,
        isPremium: false,
      );

      expect(
        await PremiumDowngradeService.verifyPlanStatus(lifetime),
        PremiumExpiryVerification.activePremium,
      );
      expect(
        await PremiumDowngradeService.verifyPlanStatus(freePlan),
        PremiumExpiryVerification.expiredOrFree,
      );
    });

    test('isWithinLastDayReminderWindow is true only in (0, 24h] before expiry', () {
      expect(
        PremiumDowngradeService.isWithinLastDayReminderWindow(
          timedPremium,
          now: expiry.subtract(const Duration(hours: 25)),
        ),
        isFalse,
      );
      expect(
        PremiumDowngradeService.isWithinLastDayReminderWindow(
          timedPremium,
          now: expiry.subtract(const Duration(hours: 24)),
        ),
        isTrue,
      );
      expect(
        PremiumDowngradeService.isWithinLastDayReminderWindow(
          timedPremium,
          now: expiry.subtract(const Duration(minutes: 10)),
        ),
        isTrue,
      );
      expect(
        PremiumDowngradeService.isWithinLastDayReminderWindow(
          timedPremium,
          now: expiry,
        ),
        isFalse,
      );
    });
  });

  group('O54 state persistence & isolation', () {
    test('remindedKey persists across same expiry and resets on renewal', () async {
      const uid = 'owner_1';
      const shop = 'shop_1';
      const exp1 = 1800000000000;
      const exp2 = 1802592000000;

      await PremiumDowngradeService.recordActivePremium(
        uid,
        shop,
        expiresAtMs: exp1,
      );
      await PremiumDowngradeService.recordExpiryReminded(
        uid,
        shop,
        expiryKey: 'exp_$exp1',
      );
      // Same expiry still active -> remindedKey preserved (no repeat spam).
      final sameExpiry = await PremiumDowngradeService.recordActivePremium(
        uid,
        shop,
        expiresAtMs: exp1,
      );
      expect(sameExpiry.remindedKey, 'exp_$exp1');

      // Renewed to a new expiry -> remindedKey cleared so next final day reminds.
      final renewed = await PremiumDowngradeService.recordActivePremium(
        uid,
        shop,
        expiresAtMs: exp2,
      );
      expect(renewed.remindedKey, isNull);

      // Different shop / uid stays isolated.
      final otherShop = await PremiumDowngradeService.loadState(uid, 'shop_2');
      expect(otherShop.wasPremium, isFalse);
      expect(otherShop.remindedKey, isNull);
    });

    test('removed names and cancelled pending count persist per expiryKey and dismiss cleanly', () async {
      const uid = 'owner_1';
      const shop = 'shop_1';
      const key = 'exp_1800000000000';

      final recorded = await PremiumDowngradeService.recordRemovedEmployees(
        uid,
        shop,
        expiryKey: key,
        names: const ['Kebede'],
        cancelledPendingCount: 1,
      );
      expect(recorded.removedNamesFor(key), ['Kebede']);
      expect(recorded.cancelledPendingFor(key), 1);

      final dismissed = await PremiumDowngradeService.dismissNotice(
        uid,
        shop,
        expiryKey: key,
      );
      expect(dismissed.dismissedKey, key);
    });
  });

  group('UI widgets (Rule 13 dynamic Entitlements)', () {
    testWidgets('PremiumExpiryReminderDialog displays Amharic side-by-side Free vs Premium columns', (
      tester,
    ) async {
      var renewed = false;
      final free = Entitlements.free;
      final premium = Entitlements.premium();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPremiumExpiryReminderDialog(
                  context: context,
                  isAmharic: true,
                  onRenew: () => renewed = true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('የፕሪሚየም ፕላንዎ ዛሬ ያልቃል'), findsOneWidget);
      expect(find.text('ነፃ (Free)'), findsOneWidget);
      expect(find.text('ፕሪሚየም'), findsOneWidget);
      expect(find.text('${free.maxEmployees} ሰራተኛ'), findsOneWidget);
      expect(find.text('ተጨማሪ ሰራተኞች'), findsOneWidget);
      expect(find.text('ተጨማሪ ባንኮች (+አዋሽ፣ አቢሲኒያ)'), findsOneWidget);
      expect(find.text('${free.retentionDays} ቀናት'), findsOneWidget);
      expect(find.text('ተጨማሪ የክፍያ ታሪኮች'), findsOneWidget);
      expect(find.text('በቀን ${free.dailyPaymentLimit}'), findsOneWidget);
      expect(find.text('በቀን ${premium.dailyPaymentLimit}'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('expiry_reminder_renew')));
      await tester.pumpAndSettle();
      expect(renewed, isTrue);
    });

    testWidgets('PremiumExpiryReminderDialog expired mode shows ended title and removed info', (
      tester,
    ) async {
      var renewed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPremiumExpiryReminderDialog(
                  context: context,
                  isAmharic: true,
                  isExpired: true,
                  removedEmployeeNames: const ['አበበ'],
                  cancelledPendingCount: 1,
                  onRenew: () => renewed = true,
                ),
                child: const Text('open-expired'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-expired'));
      await tester.pumpAndSettle();

      expect(find.text('የፕሪሚየም ፕላንዎን አጠናቀዋል'), findsOneWidget);
      expect(find.text('እሺ'), findsOneWidget);
      expect(find.textContaining('አበበ'), findsOneWidget);
      expect(find.textContaining('1 በመጠባበቅ ላይ ያለ ግብዣ'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('expiry_reminder_renew')));
      await tester.pumpAndSettle();
      expect(renewed, isTrue);
    });

    testWidgets('FreePlanDowngradeCard shows removed employee and cancelled pending notices', (
      tester,
    ) async {
      var dismissed = false;
      var renewed = false;
      final free = Entitlements.free;
      final premium = Entitlements.premium();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FreePlanDowngradeCard(
                isAmharic: true,
                removedEmployeeNames: const ['Kebede'],
                cancelledPendingCount: 1,
                onRenew: () => renewed = true,
                onDismiss: () => dismissed = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('ወደ ነፃው ዕቅድ ተመልሰዋል'), findsOneWidget);
      expect(find.textContaining('Kebede'), findsOneWidget);
      expect(find.textContaining('በመጠባበቅ ላይ የነበረ ግብዣ ተሰርዟል'), findsOneWidget);
      expect(find.text('${free.dailyPaymentLimit}'), findsOneWidget);
      expect(find.text('${premium.dailyPaymentLimit}'), findsOneWidget);

      await tester.tap(find.text('ፕሪሚየም አድስ'));
      expect(renewed, isTrue);
      await tester.tap(find.text('እሺ'));
      expect(dismissed, isTrue);
    });
  });
}
