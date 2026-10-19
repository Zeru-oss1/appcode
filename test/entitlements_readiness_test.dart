import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/entitlements_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late EntitlementsService service;
  late StreamController<Map<String, dynamic>?> source;
  late int opens;
  setUp(() {
    opens = 0;
    source = StreamController<Map<String, dynamic>?>.broadcast();
    service = EntitlementsService.forTesting(
      source: (_) {
        opens++;
        return source.stream;
      },
      now: () => DateTime.utc(2026, 10, 18),
    );
  });
  tearDown(() async {
    service.stop();
    await source.close();
  });

  testWidgets('synthetic init Free does not complete cold readiness', (
    tester,
  ) async {
    var done = false;
    final pending = service.ensureReady('shop').then((v) {
      done = true;
      return v;
    });
    await tester.pump();
    expect(done, isFalse);
    source.add({'subscriptionTier': 'premium', 'premiumExpiresAt': null});
    await tester.pump();
    expect(await pending, isTrue);
    expect(service.currentForBusiness('shop').isPremium, isTrue);
  });
  testWidgets('a real Free snapshot resolves without waiting for Premium', (
    tester,
  ) async {
    final pending = service.ensureReady('shop');
    source.add({'subscriptionTier': 'free', 'premiumExpiresAt': null});
    await tester.pump();
    expect(await pending, isTrue);
    expect(service.current.isPremium, isFalse);
  });
  testWidgets('timeout is unavailable, not an exhausted Free quota', (
    tester,
  ) async {
    final pending = service.ensureReady(
      'shop',
      timeout: const Duration(seconds: 1),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(await pending, isFalse);
    expect(service.current.isPremium, isFalse);
  });
  testWidgets('parallel waiters share one upstream subscription', (
    tester,
  ) async {
    final a = service.ensureReady('shop');
    final b = service.ensureReady(' shop ');
    source.add({'subscriptionTier': 'premium', 'premiumExpiresAt': null});
    await tester.pump();
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(opens, 1);
  });
  testWidgets('stop releases waiters immediately and revokes scope', (
    tester,
  ) async {
    final pending = service.ensureReady('shop');
    service.stop();
    await tester.pump();
    expect(await pending, isFalse);
    expect(service.currentForBusiness('shop').isPremium, isFalse);
  });
  testWidgets('business switch cannot satisfy an old business waiter', (
    tester,
  ) async {
    final a = service.ensureReady('A');
    final b = service.ensureReady('B');
    source.add({'subscriptionTier': 'premium', 'premiumExpiresAt': null});
    await tester.pump();
    expect(await a, isFalse);
    expect(await b, isTrue);
    expect(service.currentForBusiness('A').isPremium, isFalse);
  });
  testWidgets('denied/error snapshot is unavailable and fails closed', (
    tester,
  ) async {
    final pending = service.ensureReady('shop');
    source.addError(StateError('synthetic denial'));
    await tester.pump();
    expect(await pending, isFalse);
    expect(service.current.isPremium, isFalse);
  });
  testWidgets('missing document does not authorize a payment attempt', (
    tester,
  ) async {
    final pending = service.ensureReady('shop');
    source.add(null);
    await tester.pump();
    expect(await pending, isFalse);
  });
  test('stream completion releases waiters', () async {
    final pending = service.ensureReady('shop');
    await source.close();
    expect(await pending, isFalse);
  });
  testWidgets('late snapshot permits retry after a bounded timeout', (
    tester,
  ) async {
    final pending = service.ensureReady(
      'shop',
      timeout: const Duration(seconds: 1),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(await pending, isFalse);
    source.add({'subscriptionTier': 'premium', 'premiumExpiresAt': null});
    await tester.pump();
    expect(await service.ensureReady('shop'), isTrue);
    expect(opens, 1);
  });
  testWidgets('resume synthetic event cannot complete a cold read', (
    tester,
  ) async {
    var done = false;
    final pending = service.ensureReady('shop').then((v) {
      done = true;
      return v;
    });
    service.init('shop');
    await tester.pump();
    expect(done, isFalse);
    service.stop();
    await tester.pump();
    expect(await pending, isFalse);
  });
  testWidgets('empty scope and zero timeout do not open a listener', (
    tester,
  ) async {
    expect(await service.ensureReady(' '), isFalse);
    expect(await service.ensureReady('shop', timeout: Duration.zero), isFalse);
    expect(opens, 0);
  });
}
