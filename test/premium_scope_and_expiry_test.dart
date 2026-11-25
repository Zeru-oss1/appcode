import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/more/widgets/payment_sources_card.dart';
import 'package:paybirr/owner_screens/more/widgets/premium_status_card.dart';
import 'package:paybirr/services/bank_filter_service.dart';
import 'package:paybirr/services/entitlements_service.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 10, 17, 12);
}

class _Source {
  final controllers = <String, StreamController<Map<String, dynamic>?>>{};
  int calls = 0;
  int cancellations = 0;

  Stream<Map<String, dynamic>?> open(String id) {
    calls++;
    return controllers
        .putIfAbsent(
          id,
          () => StreamController<Map<String, dynamic>?>(
            onCancel: () {
              cancellations++;
            },
          ),
        )
        .stream;
  }

  void add(String id, Map<String, dynamic>? data) => controllers[id]!.add(data);

  Future<void> close() async {
    for (final controller in controllers.values) {
      if (!controller.isClosed) await controller.close();
    }
  }
}

Map<String, dynamic> _premium(DateTime expiry) => {
  'subscriptionTier': 'premium',
  'premiumExpiresAt': expiry,
};

void main() {
  late _Clock clock;
  late _Source source;
  late EntitlementsService service;

  setUp(() {
    clock = _Clock();
    source = _Source();
    service = EntitlementsService.forTesting(
      source: source.open,
      now: () => clock.now,
    );
  });

  tearDown(() async {
    service.stop();
    await source.close();
  });

  final invalidCases = <String, Map<String, dynamic>?>{
    'missing document': null,
    'missing tier': {'premiumExpiresAt': null},
    'missing expiry field': {'subscriptionTier': 'premium'},
    'malformed expiry': {
      'subscriptionTier': 'premium',
      'premiumExpiresAt': 'bad',
    },
    'expired grant': _premium(DateTime.utc(2026, 10, 17, 11)),
  };
  for (final entry in invalidCases.entries) {
    testWidgets('${entry.key} fails closed in shared service', (tester) async {
      service.init('A');
      source.add('A', entry.value);
      await tester.pump();
      expect(service.currentForBusiness('A').isPremium, isFalse);
    });
  }

  testWidgets('explicit null expiry preserves documented no-expiry plan', (
    tester,
  ) async {
    service.init('A');
    source.add('A', {'subscriptionTier': 'premium', 'premiumExpiresAt': null});
    await tester.pump();
    expect(service.currentForBusiness('A').isPremium, isTrue);
    expect(service.currentForBusiness('A').premiumExpiresAt, isNull);
  });

  testWidgets('expiry timer revokes without snapshots despite clock rollback', (
    tester,
  ) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(seconds: 2))));
    await tester.pump();
    expect(service.current.isPremium, isTrue);
    clock.now = clock.now.subtract(const Duration(days: 365));
    await tester.pump(const Duration(seconds: 2));
    expect(service.current.isPremium, isFalse);
  });

  testWidgets(
    'same business init does not duplicate the upstream subscription',
    (tester) async {
      service.init('A');
      for (var i = 0; i < 10; i++) {
        service.init(' A ');
      }
      await tester.pump();
      expect(source.calls, 1);
      expect(source.cancellations, 0);
    },
  );

  testWidgets('switch rejects old scope and queued old source data', (
    tester,
  ) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(days: 2))));
    service.init('B');
    await tester.pump();
    expect(service.currentForBusiness('A').isPremium, isFalse);
    expect(service.currentForBusiness('B').isPremium, isFalse);
    expect(source.calls, 2);
    expect(source.cancellations, 1);
  });

  testWidgets('old expiry timer cannot revoke a new business grant', (
    tester,
  ) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(seconds: 2))));
    await tester.pump();
    service.init('B');
    source.add('B', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(service.currentForBusiness('B').isPremium, isTrue);
    expect(service.currentForBusiness('A').isPremium, isFalse);
    service.stop(); // Dispose the new grant's timer before widget invariants.
  });

  testWidgets('synchronous source setup failure is contained and Free', (
    tester,
  ) async {
    final broken = EntitlementsService.forTesting(
      source: (_) => throw StateError('synthetic setup failure'),
      now: () => clock.now,
    );
    try {
      expect(() => broken.init('A'), returnsNormally);
      expect(broken.currentForBusiness('A').isPremium, isFalse);
    } finally {
      broken.stop();
    }
  });

  testWidgets('queued broadcast payload cannot grant via latest scoped read', (
    tester,
  ) async {
    final observed = <bool>[];
    final listener = service.stream.listen((_) {
      observed.add(service.currentForBusiness('B').isPremium);
    });
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    observed.clear();
    // Synchronously queue a Premium value, then invalidate before delivery.
    service.applyBusinessMapForTest({
      'subscriptionTier': 'premium',
      'premiumExpiresAt': null,
    });
    service.init('B');
    await tester.pump();
    expect(observed, isNotEmpty);
    expect(observed.every((premium) => !premium), isTrue);
    await tester.runAsync(() => listener.cancel());
    service.stop();
  });

  testWidgets('scope missing first can recover without remounting consumer', (
    tester,
  ) async {
    final observed = <bool>[];
    final listener = service.stream.listen((_) {
      observed.add(service.currentForBusiness('B').isPremium);
    });
    expect(service.currentForBusiness('').isPremium, isFalse);
    service.init('B');
    source.add('B', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    expect(observed.last, isTrue);
    await tester.runAsync(() => listener.cancel());
    service.stop();
  });

  testWidgets('upstream error clears Premium and cancels expiry work', (
    tester,
  ) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    expect(service.current.isPremium, isTrue);
    source.controllers['A']!.addError(StateError('synthetic failure'));
    await tester.pump();
    expect(service.current.isPremium, isFalse);
  });

  testWidgets('upstream completion fails closed', (tester) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    await tester.runAsync(() => source.controllers['A']!.close());
    await tester.pump();
    expect(service.current.isPremium, isFalse);
  });

  testWidgets('stop clears scope and pending expiry work', (tester) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(seconds: 2))));
    await tester.pump();
    service.stop();
    await tester.pump(const Duration(seconds: 3));
    expect(service.current.isPremium, isFalse);
    expect(service.currentForBusiness('A').isPremium, isFalse);
    expect(source.cancellations, 1);
  });

  testWidgets('resume revalidates wall-clock expiry without a remote read', (
    tester,
  ) async {
    service.init('A');
    source.add('A', _premium(clock.now.add(const Duration(days: 2))));
    await tester.pump();
    expect(service.current.isPremium, isTrue);
    clock.now = clock.now.add(const Duration(days: 3));
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(service.current.isPremium, isFalse);
    expect(source.calls, 1);
  });

  testWidgets('no-expiry card never claims zero days remaining', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PremiumStatusCard(
            isAmharic: false,
            isPremium: true,
            daysLeft: null,
          ),
        ),
      ),
    );
    expect(find.text('No expiry date'), findsOneWidget);
    expect(find.text('0 days remaining'), findsNothing);
  });

  testWidgets('display count never grants Premium on its own', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PremiumStatusCard(
            isAmharic: false,
            isPremium: false,
            daysLeft: 395,
          ),
        ),
      ),
    );
    expect(find.text('Plan Active'), findsNothing);
    expect(find.text('395 days remaining'), findsNothing);
  });

  test('retention handoff requires an unambiguous plan snapshot', () {
    expect(
      confirmedRetentionDaysFromSnapshot(null, now: clock.now),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        {'subscriptionTier': 'premium'},
        now: clock.now,
      ),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        {'subscriptionTier': 'premium', 'premiumExpiresAt': 'bad'},
        now: clock.now,
      ),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        _premium(clock.now.subtract(const Duration(seconds: 1))),
        now: clock.now,
      ),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        {'subscriptionTier': 'free', 'premiumExpiresAt': null},
        now: clock.now,
      ),
      Entitlements.free.retentionDays,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        {'subscriptionTier': 'premium', 'premiumExpiresAt': null},
        now: clock.now,
      ),
      Entitlements.premium().retentionDays,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        _premium(clock.now.add(const Duration(days: 1))),
        now: clock.now,
      ),
      Entitlements.premium().retentionDays,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        {'subscriptionTier': 'unknown', 'premiumExpiresAt': null},
        now: clock.now,
      ),
      isNull,
    );
  });

  test('ordinary Free shop without a tier field still gets the Free length', () {
    // Clients can never write subscriptionTier, so a normal Free shop has no tier field.
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{'name': 'Shop'},
        now: clock.now,
      ),
      Entitlements.free.retentionDays,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{'premiumExpiresAt': null},
        now: clock.now,
      ),
      Entitlements.free.retentionDays,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{'subscriptionTier': 'free'},
        now: clock.now,
      ),
      Entitlements.free.retentionDays,
    );
    // Doubtful: an expiry without a tier, or a tier that is not text -> keep the last value.
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{
          'premiumExpiresAt': clock.now.add(const Duration(days: 1)),
        },
        now: clock.now,
      ),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{'subscriptionTier': 7, 'premiumExpiresAt': null},
        now: clock.now,
      ),
      isNull,
    );
    expect(
      confirmedRetentionDaysFromSnapshot(
        <String, dynamic>{'subscriptionTier': null},
        now: clock.now,
      ),
      isNull,
    );
  });

  test('O143 confirmedRetentionPlanFromSnapshot preserves expiry for server-clock step-down', () {
    final futureExp = clock.now.add(const Duration(days: 5));
    final pastExp = clock.now.subtract(const Duration(hours: 2));
    final extendedExp = clock.now.add(const Duration(days: 30));

    // Active Premium -> carries days, freeDays, longestDays, isPremium, expiryMs.
    final active = confirmedRetentionPlanFromSnapshot(_premium(futureExp));
    expect(active, isNotNull);
    expect(active!.isPremium, isTrue);
    expect(active.days, Entitlements.premium().retentionDays);
    expect(active.freeDays, Entitlements.free.retentionDays);
    expect(active.longestDays, Entitlements.premium().retentionDays);
    expect(active.premiumExpiresAtMs, futureExp.toUtc().millisecondsSinceEpoch);

    // Expired Premium (by phone clock) still hands over plan + expiryMs so
    // Kotlin / employee history / O54 can verify against SERVER clock.
    final expired = confirmedRetentionPlanFromSnapshot(_premium(pastExp));
    expect(expired, isNotNull);
    expect(expired!.isPremium, isTrue);
    expect(expired.premiumExpiresAtMs, pastExp.toUtc().millisecondsSinceEpoch);
    expect(
      expired.effectiveRetentionDaysAt(pastExp.subtract(const Duration(seconds: 1))),
      Entitlements.premium().retentionDays,
    );
    expect(
      expired.effectiveRetentionDaysAt(pastExp),
      Entitlements.free.retentionDays,
    );

    // Manual Console extension updates expiryMs immediately.
    final extended = confirmedRetentionPlanFromSnapshot(_premium(extendedExp));
    expect(extended, isNotNull);
    expect(extended!.premiumExpiresAtMs, extendedExp.toUtc().millisecondsSinceEpoch);
    expect(
      extended.effectiveRetentionDaysAt(clock.now),
      Entitlements.premium().retentionDays,
    );

    // Lifetime Premium (explicit null) never steps down.
    final lifetime = confirmedRetentionPlanFromSnapshot(
      {'subscriptionTier': 'premium', 'premiumExpiresAt': null},
    );
    expect(lifetime, isNotNull);
    expect(lifetime!.isPremium, isTrue);
    expect(lifetime.premiumExpiresAtMs, isNull);
    expect(
      lifetime.effectiveRetentionDaysAt(clock.now.add(const Duration(days: 3650))),
      Entitlements.premium().retentionDays,
    );

    // Ordinary Free (no tier) and explicit Free.
    final implicitFree = confirmedRetentionPlanFromSnapshot({'businessName': 'Shop'});
    expect(implicitFree, isNotNull);
    expect(implicitFree!.isPremium, isFalse);
    expect(implicitFree.days, Entitlements.free.retentionDays);

    final explicitFree = confirmedRetentionPlanFromSnapshot({'subscriptionTier': 'free'});
    expect(explicitFree, isNotNull);
    expect(explicitFree!.isPremium, isFalse);
    expect(explicitFree.days, Entitlements.free.retentionDays);

    // O133 fail-safe: missing expiry field or malformed fields return null.
    expect(confirmedRetentionPlanFromSnapshot({'subscriptionTier': 'premium'}), isNull);
    expect(
      confirmedRetentionPlanFromSnapshot({
        'subscriptionTier': 'premium',
        'premiumExpiresAt': 'bad',
      }),
      isNull,
    );
    expect(
      confirmedRetentionPlanFromSnapshot({'premiumExpiresAt': futureExp}),
      isNull,
    );
    expect(confirmedRetentionPlanFromSnapshot(null), isNull);
  });

  testWidgets('More page PremiumStatusCard shows remaining days only and Ends today on final day', (
    tester,
  ) async {
    expect(
      PremiumStatusCard.formatRemainingLabel(isAmharic: true, daysLeft: 5),
      'ቀሪ 5 ቀናት',
    );
    expect(
      PremiumStatusCard.formatRemainingLabel(isAmharic: true, daysLeft: 1),
      'ቀሪ 1 ቀን',
    );
    expect(
      PremiumStatusCard.formatRemainingLabel(
        isAmharic: true,
        daysLeft: 1,
        endsToday: true,
      ),
      'ዛሬ ያበቃል',
    );
    expect(
      PremiumStatusCard.formatRemainingLabel(isAmharic: true, daysLeft: 0),
      'ዛሬ ያበቃል',
    );
    expect(
      PremiumStatusCard.formatRemainingLabel(
        isAmharic: false,
        daysLeft: 1,
        endsToday: true,
      ),
      'Ends today',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PremiumStatusCard(
            isAmharic: true,
            isPremium: true,
            daysLeft: 1,
            endsToday: true,
          ),
        ),
      ),
    );
    expect(find.text('ዛሬ ያበቃል'), findsOneWidget);
    expect(find.text('ቀሪ 0 ቀናት'), findsNothing);
  });

  testWidgets('PaymentSourcesCard excludes locked premium banks from active count when Free', (
    tester,
  ) async {
    addTearDown(() => BankFilterService().reset());
    final bankService = BankFilterService();
    bankService.unlockPremiumBanks();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PaymentSourcesCard(
            isAmharic: false,
            isPremium: false,
          ),
        ),
      ),
    );
    final freeCount = Entitlements.free.allowedBanks.length;
    expect(find.text('$freeCount sources active'), findsOneWidget);
  });
}
