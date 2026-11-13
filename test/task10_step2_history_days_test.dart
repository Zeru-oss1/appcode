// Task 10 Step 2 (owner 2026-11-13): Messages page — Ethiopian-calendar day list
// limited by Entitlements.retentionDays, owner-state chips, picked-day totals.
import 'package:flutter/material.dart';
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
      final o = historyDayOptions(now, allowedDays: premium, premiumDays: premium);
      expect(o.length, premium);
      expect(o.any((x) => x.locked), isFalse);
    });

    test('days cross a month boundary correctly', () {
      final o = historyDayOptions(DateTime(2026, 3, 2), allowedDays: 3, premiumDays: 3);
      expect(o.map((x) => x.day).toList(), [
        DateTime(2026, 3, 2),
        DateTime(2026, 3, 1),
        DateTime(2026, 2, 28),
      ]);
    });
  });

  group('historyDayLabel — Ethiopian calendar in both languages', () {
    test('today / yesterday', () {
      expect(historyDayLabel(DateTime(2026, 11, 12), now, isAmharic: true), 'ዛሬ');
      expect(historyDayLabel(DateTime(2026, 11, 12), now, isAmharic: false), 'Today');
      expect(historyDayLabel(DateTime(2026, 11, 11), now, isAmharic: true), 'ትናንት');
      expect(historyDayLabel(DateTime(2026, 11, 11), now, isAmharic: false), 'Yesterday');
    });

    test('older days use EthiopianDateFormatter (never Gregorian names)', () {
      final d = DateTime(2026, 11, 9);
      expect(historyDayLabel(d, now, isAmharic: true),
          EthiopianDateFormatter.full(d, isAmharic: true));
      final en = historyDayLabel(d, now, isAmharic: false);
      expect(en, EthiopianDateFormatter.full(d, isAmharic: false));
      expect(en.contains('November'), isFalse);
      expect(en.endsWith('E.C.'), isTrue);
    });
  });

  group('totalsFromGroups = todayTotals rules', () {
    test('suspect is review but not income; checking counts as waiting', () {
      final t = OwnerLocalLedgerService.totalsFromGroups([
        {'match_status': 'one_tap', 'offer_state': 'claimed', 'young': 0, 'item_count': 2, 'sum_minor': 1050},
        {'match_status': 'suspect', 'offer_state': null, 'young': 0, 'item_count': 1, 'sum_minor': 99900},
        {'match_status': null, 'offer_state': null, 'young': 1, 'item_count': 1, 'sum_minor': 500},
        {'match_status': 'none', 'offer_state': null, 'young': 0, 'item_count': 3, 'sum_minor': 300},
      ]);
      expect(t.confirmedCount, 2);
      expect(t.reviewCount, 1);
      expect(t.waitingCount, 1);
      expect(t.noRequestCount, 3);
      expect(t.totalMinor, 1050 + 500 + 300);
      expect(t.totalCount, 6);
    });

    test('malformed group throws (caller shows unknown, not 0)', () {
      expect(() => OwnerLocalLedgerService.totalsFromGroups(['bad']), throwsA(anything));
    });
  });

  group('shared widgets: old behaviour by default, new only when opted in', () {
    Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

    MessagesSearchFilterSection section({required bool ownerStateChips}) =>
        MessagesSearchFilterSection(
          isAmharic: true,
          searchController: TextEditingController(),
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

    MessagesStatsStrip strip({String? title, bool unknown = false}) =>
        MessagesStatsStrip(
          isAmharic: true,
          totalIncome: 10.5,
          forwardedCount: 1,
          pendingCount: 2,
          isAmountHidden: false,
          onToggleHidden: () {},
          incomeTitle: title,
          incomeUnknown: unknown,
        );

    testWidgets('stats strip default keeps today title', (tester) async {
      await tester.pumpWidget(host(strip()));
      expect(find.text('የዛሬ ጠቅላላ ገቢ'), findsOneWidget);
      expect(find.text('10.50 ብር'), findsOneWidget);
    });

    testWidgets('stats strip picked day + unknown never shows a fake 0', (tester) async {
      await tester.pumpWidget(host(strip(title: 'የጥቅምት 28 ጠቅላላ ገቢ', unknown: true)));
      expect(find.text('የጥቅምት 28 ጠቅላላ ገቢ'), findsOneWidget);
      expect(find.text('— አልታወቀም'), findsOneWidget);
      expect(find.text('0 ብር'), findsNothing);
    });
  });
}
