// Task 10 Step 2 (owner 2026-11-13): Messages page — Ethiopian-calendar day list
// limited by Entitlements.retentionDays, owner-state chips, picked-day totals.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/owner_screens/widgets/messages/messages_day_picker.dart';
import 'package:paybirr/owner_screens/widgets/messages/messages_search_filter_section.dart';
import 'package:paybirr/owner_screens/widgets/messages/messages_stats_strip.dart';
import 'package:paybirr/services/ethiopian_date_formatter.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

void main() {
  final now = DateTime(2026, 11, 12, 15, 30);

  group('historyDayOptions (read from Entitlements, never hardcoded)', () {
    test('Free: allowed days open, the extra Premium days locked', () {
      final free = Entitlements.free.retentionDays;
      final premium = Entitlements.premium().retentionDays;
      final o = historyDayOptions(now, allowedDays: free, premiumDays: premium);
      expect(o.length, premium);
      expect(o.where((x) => !x.locked).length, free);
      expect(o.first.day, DateTime(2026, 11, 12));
      expect(o.first.locked, isFalse);
      expect(o[free - 1].locked, isFalse);
      expect(o[free].locked, isTrue);
    });

    test('Premium: every listed day open', () {
      final premium = Entitlements.premium().retentionDays;
      final o = historyDayOptions(
        now,
        allowedDays: premium,
        premiumDays: premium,
      );
      expect(o.length, premium);
      expect(o.any((x) => x.locked), isFalse);
    });

    test('days cross a month boundary correctly', () {
      final o = historyDayOptions(
        DateTime(2026, 3, 2),
        allowedDays: 3,
        premiumDays: 3,
      );
      expect(o.map((x) => x.day).toList(), [
        DateTime(2026, 3, 2),
        DateTime(2026, 3, 1),
        DateTime(2026, 2, 28),
      ]);
    });
  });

  group('historyDayLabel — Ethiopian calendar in both languages', () {
    test('today / yesterday', () {
      expect(
        historyDayLabel(DateTime(2026, 11, 12), now, isAmharic: true),
        'ዛሬ',
      );
      expect(
        historyDayLabel(DateTime(2026, 11, 12), now, isAmharic: false),
        'Today',
      );
      expect(
        historyDayLabel(DateTime(2026, 11, 11), now, isAmharic: true),
        'ትናንት',
      );
      expect(
        historyDayLabel(DateTime(2026, 11, 11), now, isAmharic: false),
        'Yesterday',
      );
    });

    test('older days use EthiopianDateFormatter (never Gregorian names)', () {
      final d = DateTime(2026, 11, 9);
      expect(
        historyDayLabel(d, now, isAmharic: true),
        EthiopianDateFormatter.full(d, isAmharic: true),
      );
      final en = historyDayLabel(d, now, isAmharic: false);
      expect(en, EthiopianDateFormatter.full(d, isAmharic: false));
      expect(en.contains('November'), isFalse);
      expect(en.endsWith('E.C.'), isTrue);
    });
  });

  group('totalsFromGroups = todayTotals rules', () {
    test('suspect is review but not income; checking counts as waiting', () {
      final t = OwnerLocalLedgerService.totalsFromGroups([
        {
          'match_status': 'one_tap',
          'offer_state': 'claimed',
          'young': 0,
          'item_count': 2,
          'sum_minor': 1050,
        },
        {
          'match_status': 'suspect',
          'offer_state': null,
          'young': 0,
          'item_count': 1,
          'sum_minor': 99900,
        },
        {
          'match_status': null,
          'offer_state': null,
          'young': 1,
          'item_count': 1,
          'sum_minor': 500,
        },
        {
          'match_status': 'none',
          'offer_state': null,
          'young': 0,
          'item_count': 3,
          'sum_minor': 300,
        },
      ]);
      expect(t.confirmedCount, 2);
      expect(t.reviewCount, 1);
      expect(t.waitingCount, 1);
      expect(t.noRequestCount, 3);
      expect(t.totalMinor, 1050 + 500 + 300);
      expect(t.totalCount, 6);
    });

    test('malformed group throws (caller shows unknown, not 0)', () {
      expect(
        () => OwnerLocalLedgerService.totalsFromGroups(['bad']),
        throwsA(anything),
      );
    });
  });

  group('shared widgets: old behaviour by default, new only when opted in', () {
    Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

    final controller = TextEditingController();
    tearDownAll(controller.dispose);

    MessagesSearchFilterSection section({required bool ownerStateChips}) =>
        MessagesSearchFilterSection(
          isAmharic: true,
          searchController: controller,
          onSearchChanged: (_) {},
          selectedFilter: 'all',
          pendingCount: 0,
          bankFilters: const [],
          onFilterSelected: (_) {},
          onBankFilterTap: (_, _) {},
          ownerStateChips: ownerStateChips,
          reviewCount: 2,
        );

    testWidgets('filter section default keeps the old chips', (tester) async {
      await tester.pumpWidget(host(section(ownerStateChips: false)));
      expect(find.text('የተላለፉ'), findsOneWidget);
      expect(find.text('ያልተላለፉ'), findsOneWidget);
      expect(find.text('ግምገማ የሚፈልግ'), findsNothing);
    });

    testWidgets('owner-state chips: no own chip for checking', (tester) async {
      await tester.pumpWidget(host(section(ownerStateChips: true)));
      expect(find.text('ሁሉም'), findsOneWidget);
      expect(find.text('ተረጋግጧል'), findsOneWidget);
      expect(find.text('ግምገማ የሚፈልግ'), findsOneWidget);
      expect(find.text('ያልተጋሩ'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('የተላለፉ'), findsNothing);
      expect(find.text('በመፈተሽ ላይ'), findsNothing);
    });

    MessagesStatsStrip strip({
      String? title,
      bool unknown = false,
      bool loading = false,
      bool isAmharic = true,
    }) => MessagesStatsStrip(
          isAmharic: isAmharic,
          totalIncome: 10.5,
          forwardedCount: 1,
          pendingCount: 2,
          isAmountHidden: false,
          onToggleHidden: () {},
          incomeTitle: title,
          incomeUnknown: unknown,
          incomeLoading: loading,
        );

    testWidgets('stats strip default keeps today title', (tester) async {
      await tester.pumpWidget(host(strip()));
      expect(find.text('የዛሬ ጠቅላላ ገቢ'), findsOneWidget);
      expect(find.text('10.50 ብር'), findsOneWidget);
    });

    testWidgets('stats strip picked day + unknown never shows a fake 0', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(strip(title: 'የጥቅምት 28 ጠቅላላ ገቢ', unknown: true)),
      );
      expect(find.text('የጥቅምት 28 ጠቅላላ ገቢ'), findsOneWidget);
      expect(find.text('ማግኘት አልተቻለም'), findsOneWidget);
      expect(find.text('0 ብር'), findsNothing);
    });

    testWidgets('stats strip loading shows … and —, never 0 ብር', (
      tester,
    ) async {
      await tester.pumpWidget(host(strip(loading: true)));
      expect(find.text('…'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.text('0 ብር'), findsNothing);
      expect(find.text('10.50 ብር'), findsNothing);
    });

    testWidgets('stats strip English failed read says Could not load', (
      tester,
    ) async {
      await tester.pumpWidget(host(strip(unknown: true, isAmharic: false)));
      expect(find.text('Could not load'), findsOneWidget);
      expect(find.textContaining('0 ETB'), findsNothing);
    });
  });

  group('owner 2026-11-13 market risks', () {
    test('Pagume 5/6 and the Ethiopian new year are labelled correctly', () {
      final ref = DateTime(2027, 1, 1);
      expect(
        historyDayLabel(DateTime(2026, 9, 10), ref, isAmharic: true),
        'ጳጉሜን 5፣ 2018 ዓ.ም.',
      );
      expect(
        historyDayLabel(DateTime(2026, 9, 11), ref, isAmharic: true),
        'መስከረም 1፣ 2019 ዓ.ም.',
      );
      expect(
        historyDayLabel(DateTime(2023, 9, 11), ref, isAmharic: false),
        'Pagumen 6, 2015 E.C.',
      );
      expect(
        historyDayLabel(DateTime(2023, 9, 12), ref, isAmharic: false),
        'Meskerem 1, 2016 E.C.',
      );
    });

    test(
      'day list across the Ethiopian year boundary has no gap or repeat',
      () {
        final o = historyDayOptions(
          DateTime(2026, 9, 12),
          allowedDays: Entitlements.free.retentionDays,
          premiumDays: Entitlements.premium().retentionDays,
        );
        final labels = o
            .map(
              (x) => historyDayLabel(
                x.day,
                DateTime(2026, 9, 12),
                isAmharic: true,
              ),
            )
            .toList();
        expect(labels.toSet().length, labels.length);
        expect(labels, contains('ጳጉሜን 5፣ 2018 ዓ.ም.'));
      },
    );

    test(
      'midnight while the page is open: timer fires at the next local midnight',
      () {
        expect(
          untilNextLocalMidnight(DateTime(2026, 11, 12, 23, 59, 30)),
          const Duration(seconds: 30),
        );
        expect(
          untilNextLocalMidnight(DateTime(2026, 11, 12, 0, 0)),
          const Duration(hours: 24),
        );
        // After midnight the same day is "yesterday" (labels follow the clock).
        final day = DateTime(2026, 11, 12);
        expect(
          historyDayLabel(day, DateTime(2026, 11, 12, 23, 59), isAmharic: true),
          'ዛሬ',
        );
        expect(
          historyDayLabel(
            day,
            DateTime(2026, 11, 13, 0, 0, 1),
            isAmharic: true,
          ),
          'ትናንት',
        );
      },
    );

    test(
      'clock moved back/forward: list always starts at the phone\'s today',
      () {
        for (final now in [
          DateTime(2025, 1, 1, 8),
          DateTime(2030, 6, 30, 22),
        ]) {
          final o = historyDayOptions(
            now,
            allowedDays: Entitlements.free.retentionDays,
            premiumDays: Entitlements.premium().retentionDays,
          );
          expect(o.first.day, DateTime(now.year, now.month, now.day));
        }
      },
    );

    test(
      'Free → Premium on the page: 7 open → 14 open (from Entitlements)',
      () {
        final free = historyDayOptions(
          now,
          allowedDays: Entitlements.free.retentionDays,
          premiumDays: Entitlements.premium().retentionDays,
        );
        final premium = historyDayOptions(
          now,
          allowedDays: Entitlements.premium().retentionDays,
          premiumDays: Entitlements.premium().retentionDays,
        );
        expect(
          free.where((x) => !x.locked).length,
          Entitlements.free.retentionDays,
        );
        expect(
          premium.where((x) => !x.locked).length,
          Entitlements.premium().retentionDays,
        );
      },
    );

    test('busy shop: totals come from native groups, not from loaded rows', () {
      // 350 payments in one day arrive as ONE native group (COUNT/SUM), so the
      // 200-row list cap never limits the total.
      final t = OwnerLocalLedgerService.totalsFromGroups([
        {
          'match_status': 'one_tap',
          'offer_state': 'claimed',
          'young': 0,
          'item_count': 350,
          'sum_minor': 35000000,
        },
      ]);
      expect(t.confirmedCount, 350);
      expect(t.totalMinor, 35000000);
    });
  });

  group('Retention R2: plan-length line + upgrade on the day list', () {
    final int free = Entitlements.free.retentionDays;
    final int premium = Entitlements.premium().retentionDays;

    test('the line shows the plan length it is given', () {
      expect(historyRetentionNotice(free, isAmharic: true), 'የ$free ቀን ክፍያዎች');
      expect(
        historyRetentionNotice(premium, isAmharic: true),
        'የ$premium ቀን ክፍያዎች',
      );
      expect(
        historyRetentionNotice(free, isAmharic: false),
        '$free days of payments',
      );
      expect(historyRetentionNotice(1, isAmharic: false), '1 day of payments');
      expect(historyRetentionNotice(0, isAmharic: true), 'የ1 ቀን ክፍያዎች');
    });

    test('upgrade only below the Premium length and only with an action', () {
      expect(
        historyUpgradeOffered(
          allowedDays: free,
          premiumDays: premium,
          hasUpgradeAction: true,
        ),
        free < premium,
      );
      expect(
        historyUpgradeOffered(
          allowedDays: free,
          premiumDays: premium,
          hasUpgradeAction: false,
        ),
        isFalse,
      );
      expect(
        historyUpgradeOffered(
          allowedDays: premium,
          premiumDays: premium,
          hasUpgradeAction: true,
        ),
        isFalse,
      );
    });

    Future<void> openPicker(
      WidgetTester tester, {
      required int allowedDays,
      required bool isAmharic,
      VoidCallback? onUpgrade,
      void Function(DateTime? picked)? onClosed,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  final DateTime? picked = await showHistoryDayPicker(
                    context,
                    isAmharic: isAmharic,
                    allowedDays: allowedDays,
                    premiumDays: premium,
                    onUpgrade: onUpgrade,
                  );
                  onClosed?.call(picked);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('Free shop: line + button; the tap closes the list and '
        'opens the upgrade once', (tester) async {
      int upgrades = 0;
      int closed = 0;
      DateTime? picked;
      await openPicker(
        tester,
        allowedDays: free,
        isAmharic: true,
        onUpgrade: () => upgrades++,
        onClosed: (d) {
          closed++;
          picked = d;
        },
      );
      expect(find.text('የ$free ቀን ክፍያዎች'), findsOneWidget);
      expect(find.text('አሳድግ'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('messages_day_picker_upgrade')),
      );
      await tester.pumpAndSettle();
      expect(upgrades, 1);
      expect(closed, 1);
      expect(picked, isNull); // no day was picked
      expect(find.byKey(const ValueKey('messages_day_picker')), findsNothing);
    });

    testWidgets('Premium shop: the line without the button', (tester) async {
      await openPicker(
        tester,
        allowedDays: premium,
        isAmharic: true,
        onUpgrade: () {},
      );
      expect(find.text('የ$premium ቀን ክፍያዎች'), findsOneWidget);
      expect(find.text('አሳድግ'), findsNothing);
    });

    testWidgets('plan still being checked (no action given): no button', (
      tester,
    ) async {
      await openPicker(tester, allowedDays: free, isAmharic: true);
      expect(find.text('የ$free ቀን ክፍያዎች'), findsOneWidget);
      expect(find.text('አሳድግ'), findsNothing);
    });

    testWidgets('English wording', (tester) async {
      await openPicker(
        tester,
        allowedDays: free,
        isAmharic: false,
        onUpgrade: () {},
      );
      expect(find.text('$free days of payments'), findsOneWidget);
      expect(find.text('Upgrade'), findsOneWidget);
    });
  });

  group('local read only: failed read vs empty day', () {
    const channel = MethodChannel('com.example.paybirr/notification_listener');
    TestWidgetsFlutterBinding.ensureInitialized();
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    void mock(Object? Function(MethodCall c) f) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (c) async => f(c));
    }

    test('empty day = [] and zero totals (normal empty state)', () async {
      mock((c) => <Object>[]);
      final svc = OwnerLocalLedgerService();
      expect(await svc.recentIncomingOrNull(limit: 15), isEmpty);
      final t = await svc.dayTotals(DateTime(2026, 11, 12));
      expect(t, isNotNull);
      expect(t!.totalMinor, 0);
      final today = await svc.todayTotalsOrNull();
      expect(today, isNotNull);
      expect(today!.totalMinor, 0);
    });

    test(
      'failed read = null (page shows ማግኘት አልተቻለም), never a fake 0',
      () async {
        mock((c) => throw PlatformException(code: 'DB'));
        final svc = OwnerLocalLedgerService();
        expect(await svc.recentIncomingOrNull(limit: 15), isNull);
        expect(await svc.dayTotals(DateTime(2026, 11, 12)), isNull);
        // Messages page "today" (no day picked): failed read = null too.
        expect(await svc.todayTotalsOrNull(), isNull);
        // The old method keeps its old contract for other pages.
        expect(await svc.recentIncoming(limit: 15), isEmpty);
        expect((await svc.todayTotals()).totalMinor, 0); // Home: unchanged
      },
    );
  });
}
