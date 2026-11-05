// §8a (owner 2026-11-04): O93 — a payment with a suspect bank date/time is not
// today's income; the detail sheet names only two review reasons.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_detail_sheet.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

const _channel = MethodChannel('com.example.paybirr/notification_listener');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void mockNative({List<Map<String, Object?>> totals = const [], List<Map<String, Object?>> rows = const []}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'getOwnerTotals':
          return totals;
        case 'getOwnerIncoming':
          return rows;
      }
      return null;
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  group('O93: suspect date/time is not today\'s income', () {
    test('left out of the birr and the count, still counted for review', () async {
      mockNative(totals: [
        {'match_status': 'one_tap', 'offer_state': 'claimed', 'young': 0, 'item_count': 2, 'sum_minor': 30000},
        {'match_status': 'none', 'offer_state': null, 'young': 0, 'item_count': 1, 'sum_minor': 5000},
        {'match_status': 'suspect', 'offer_state': null, 'young': 0, 'item_count': 1, 'sum_minor': 99900},
        {'match_status': 'conflict', 'offer_state': null, 'young': 0, 'item_count': 1, 'sum_minor': 1000},
      ]);
      final t = await OwnerLocalLedgerService().todayTotals();
      expect(t.totalMinor, 36000); // 300 + 50 + 10 birr; the suspect 999 birr is not added
      expect(t.totalCount, 4);
      expect(t.reviewCount, 2); // conflict + suspect
      expect(t.confirmedCount, 2);
      expect(t.noRequestCount, 1);
    });

    test('a young suspect row is not income either', () async {
      mockNative(totals: [
        {'match_status': 'suspect', 'offer_state': null, 'young': 1, 'item_count': 3, 'sum_minor': 45000},
      ]);
      final t = await OwnerLocalLedgerService().todayTotals();
      expect(t.totalMinor, 0);
      expect(t.totalCount, 0);
      expect(t.reviewCount, 3);
    });

    test('yesterday (Home comparison) skips suspect too', () async {
      mockNative(totals: [
        {'match_status': 'one_tap', 'offer_state': 'claimed', 'young': 0, 'item_count': 3, 'sum_minor': 30000},
        {'match_status': 'suspect', 'offer_state': null, 'young': 0, 'item_count': 2, 'sum_minor': 99900},
      ]);
      expect(await OwnerLocalLedgerService().yesterdayCount(), 3);
    });

    test('only suspect is excluded', () {
      expect(OwnerLocalLedgerService.countsAsIncome('suspect'), isFalse);
      for (final m in [null, 'one_tap', 'last_four', 'conflict', 'late', 'none', 'ineligible', 'legacy', 'retry', 'skipped']) {
        expect(OwnerLocalLedgerService.countsAsIncome(m), isTrue, reason: '$m');
      }
    });

    test('native error: empty totals, never a crash', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async => throw PlatformException(code: 'x'));
      final t = await OwnerLocalLedgerService().todayTotals();
      expect(t.totalCount, 0);
      expect(t.totalMinor, 0);
    });
  });

  group('detail sheet: two named reasons, everything else "needs review"', () {
    String am(String? offer) =>
        OwnerLocalLedgerService.reviewDetailLabel(offerState: offer, isAmharic: true);
    String en(String? offer) =>
        OwnerLocalLedgerService.reviewDetailLabel(offerState: offer, isAmharic: false);

    test('daily limit', () {
      expect(am('denied'), '⚠️ የቀን ገደብ አልቋል');
      expect(en('denied'), '⚠️ Daily limit reached');
    });

    test('reached the employee, not confirmed: sent back or ran out of time', () {
      for (final o in ['not_mine', 'expired']) {
        expect(am(o), '⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም', reason: o);
        expect(en(o), '⚠️ Reached employee but not confirmed', reason: o);
      }
    });

    test('§8a: tries used up (3 wrong entries), nobody confirmed', () {
      expect(am('wrong_digits'), '⚠️ በተሳሳተ ዲጂት ክፍያውን ለማረጋገጥ ተደጋግሞ ተሞክሯል');
      expect(en('wrong_digits'), '⚠️ Repeated wrong digits entered to verify payment');
      expect(
        OwnerLocalLedgerService.ownerStateOf(matchStatus: 'last_four', offerState: 'wrong_digits', young: false),
        OwnerPaymentState.review,
      );
    });

    test('the inner rules are never named', () {
      for (final o in [null, 'owner_review', 'no_code', 'overflow', 'failed', 'late', 'something_new']) {
        expect(am(o), '⚠️ ግምገማ የሚፈልግ', reason: '$o');
        expect(en(o), '⚠️ Needs review', reason: '$o');
      }
    });
  });

  group('rows: card stays short, the sheet says the reason', () {
    Map<String, Object?> row(String id, String? match, String? offer) => {
          'id': id,
          'provider_id': 'telebirr',
          'amount_minor': 25000,
          'sender_name': 'Abebe',
          'transaction_id': 'REF$id',
          'source_event_time': DateTime.now().subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
          'created_at': DateTime.now().subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
          'match_status': match,
          'offer_state': offer,
        };

    Future<Map<String, Map<String, dynamic>>> load() async {
      mockNative(rows: [
        row('a', 'last_four', 'denied'),
        row('b', 'one_tap', 'not_mine'),
        row('c', 'last_four', 'expired'),
        row('d', 'suspect', null),
        row('e', 'last_four', 'owner_review'),
        row('f', 'one_tap', 'claimed'),
        row('h', 'last_four', 'wrong_digits'),
      ]);
      final list = await OwnerLocalLedgerService().recentIncoming(limit: 15);
      return {for (final m in list) m['id'] as String: m};
    }

    test('mapped detail line per reason; non-review rows have none', () async {
      final m = await load();
      expect(m['a']!['reviewDetailAm'], '⚠️ የቀን ገደብ አልቋል');
      expect(m['b']!['reviewDetailAm'], '⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም');
      expect(m['c']!['reviewDetailAm'], '⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም');
      expect(m['d']!['reviewDetailAm'], '⚠️ ግምገማ የሚፈልግ'); // suspect: no date/time words
      expect(m['e']!['reviewDetailAm'], '⚠️ ግምገማ የሚፈልግ');
      expect(m['f']!['reviewDetailAm'], '');
      expect(m['h']!['reviewDetailAm'], '⚠️ በተሳሳተ ዲጂት ክፍያውን ለማረጋገጥ ተደጋግሞ ተሞክሯል');
      expect(m['h']!['stateLabelAm'], '⚠️ ግምገማ የሚፈልግ'); // card unchanged
      for (final id in ['a', 'b', 'c', 'd', 'e']) {
        expect(m[id]!['ownerState'], 'review', reason: id);
        expect(m[id]!['stateLabelAm'], '⚠️ ግምገማ የሚፈልግ', reason: id); // card unchanged
        expect(m[id]!['canSkip'], isFalse, reason: id);
      }
    });

    testWidgets('card shows only "needs review"; the sheet shows the reason', (tester) async {
      final m = await tester.runAsync(load);
      final denied = m!['a']!;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageCard(
            message: denied,
            isAmharic: true,
            onTap: () {},
            onForward: () {},
            onIgnore: () {},
          ),
        ),
      ));
      expect(find.text('⚠️ ግምገማ የሚፈልግ'), findsOneWidget);
      expect(find.textContaining('የቀን ገደብ'), findsNothing);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: MessageDetailSheet(message: denied, isAmharic: true)),
      ));
      expect(find.text('⚠️ የቀን ገደብ አልቋል'), findsOneWidget);
      expect(find.text('⚠️ ግምገማ የሚፈልግ'), findsNothing);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: MessageDetailSheet(message: m['d']!, isAmharic: true)),
      ));
      expect(find.text('⚠️ ግምገማ የሚፈልግ'), findsOneWidget);
    });

    testWidgets('§8b: a "checking" row shows its text beside [አቋርጥ]', (tester) async {
      mockNative(rows: [
        {
          ...row('g', null, null),
          'created_at': DateTime.now().millisecondsSinceEpoch,
        },
      ]);
      final list = await tester.runAsync(() => OwnerLocalLedgerService().recentIncoming(limit: 15));
      final g = list!.single;
      expect(g['ownerState'], 'checking');
      expect(g['stateLabelAm'], 'ጥያቄ በመፈተሽ ላይ…');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageCard(message: g, isAmharic: true, onTap: () {}, onForward: () {}, onIgnore: () {}),
        ),
      ));
      expect(find.textContaining('ጥያቄ በመፈተሽ ላይ…'), findsOneWidget);
      expect(find.byKey(const ValueKey('owner_skip_g')), findsNothing); // no onSkip given

      // With the owner's skip handler the [ዝለል] button is still there (§7u/§7v).
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MessageCard(
            message: g,
            isAmharic: true,
            onTap: () {},
            onForward: () {},
            onIgnore: () {},
            onSkip: () {},
          ),
        ),
      ));
      expect(g['canSkip'], isTrue);
      expect(find.byKey(const ValueKey('owner_skip_g')), findsOneWidget);
      expect(find.text('አቋርጥ'), findsOneWidget); // §8a: was ዝለል
      expect(find.textContaining('ጥያቄ በመፈተሽ ላይ…'), findsOneWidget);
    });

    test('§8b: "no request found" only when not stopped by the owner', () async {
      final old = DateTime.now().subtract(const Duration(minutes: 30)).millisecondsSinceEpoch;
      mockNative(rows: [
        {...row('n', 'none', null), 'created_at': old},
        {...row('k', 'skipped', null), 'created_at': old},
      ]);
      final list = await OwnerLocalLedgerService().recentIncoming(limit: 15);
      final m = {for (final r in list) r['id'] as String: r};
      expect(m['n']!['ownerState'], 'noRequest');
      expect(m['n']!['stateLabelAm'], 'ያልተጋራ · ጥያቄ ያልተገኘለት');
      expect(m['k']!['ownerState'], 'noRequest');
      expect(m['k']!['stateLabelAm'], 'ያልተጋራ');
    });
  });

  group('§8a [አቋርጥ] (was [ዝለል])', () {
    Future<void> tapStop(WidgetTester tester, bool nativeResult) async {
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
      // One local SQLite call only: no network step in between (works offline).
      expect(calls, ['skipOwnerPayment']);
    }

    testWidgets('stopped: told it will not go to an employee', (tester) async {
      await tapStop(tester, true);
      expect(find.text('ተቋርጧል፤ ለሰራተኛ አይላክም። በዛሬው ገቢ ውስጥ ይቆጠራል።'), findsOneWidget);
    });

    testWidgets('refused (already offered): told so, never "stopped"', (tester) async {
      await tapStop(tester, false);
      expect(find.text('ማቋረጥ አልተቻለም፤ ክፍያው ለሰራተኛ ቀርቦ ሊሆን ይችላል።'), findsOneWidget);
      expect(find.textContaining('ተቋርጧል'), findsNothing);
    });

    test('a suspect payment never offers [አቋርጥ]', () {
      expect(
        OwnerLocalLedgerService.canSkipRow(
          matchStatus: 'suspect',
          offerState: null,
          state: OwnerLocalLedgerService.ownerStateOf(matchStatus: 'suspect', offerState: null, young: true),
          hasEmployee: true,
        ),
        isFalse,
      );
    });
  });
}
