import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/local_history_range.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

const _channel = MethodChannel('com.example.paybirr/notification_listener');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('day and retention use half-open local calendar bounds', () {
    final now = DateTime(2026, 3, 10, 18, 30);
    final day = LocalHistoryRange.day(now);
    final retained = LocalHistoryRange.retained(now, 7);
    expect(day.start, DateTime(2026, 3, 10));
    expect(day.end, DateTime(2026, 3, 11));
    expect(day.contains(day.start), isTrue);
    expect(day.contains(day.start.subtract(const Duration(milliseconds: 1))), isFalse);
    expect(day.contains(day.end.subtract(const Duration(milliseconds: 1))), isTrue);
    expect(day.contains(day.end), isFalse);
    expect(retained.start, DateTime(2026, 3, 4));
    expect(retained.end, day.end);
    expect(day.sameBounds(LocalHistoryRange.day(DateTime(2026, 3, 10, 1))), isTrue);
    expect(day.sameBounds(LocalHistoryRange.day(day.end)), isFalse);
  });

  test('default Today and picked Today share one in-flight and retained aggregate', () async {
    final now = DateTime(2026, 11, 25, 12);
    final memo = OwnerLedgerReadMemo<int>();
    final first = Completer<int?>();
    int calls = 0;
    Future<int?> read(DateTime date, int revision) => memo.read(
      key: ownerDayReadKey(revision, LocalHistoryRange.day(date)),
      now: now,
      load: () {
        calls++;
        return calls == 1 ? first.future : Future<int?>.value(106);
      },
    );
    final live = read(now, 0);
    final picked = read(DateTime(2026, 11, 25), 0);
    expect(identical(live, picked), isTrue);
    first.complete(105);
    expect(await picked, 105);
    expect(await read(now, 0), 105);
    expect(calls, 1);
    expect(await read(now, 1), 106);
    expect(calls, 2);
    expect(await read(DateTime(2026, 11, 24), 1), 106);
    expect(calls, 3);
  });

  test('unchanged badge is retained but a time-dependent total expires', () async {
    final from = DateTime(2026, 11, 25, 12);
    final flip = from.add(OwnerLocalLedgerService.checkingWindow);
    final groups = [{
      'match_status': 'none',
      'young': 1,
      'earliest_capture_ms': from.millisecondsSinceEpoch,
      'item_count': 2,
      'sum_minor': 215,
    }];
    final totals = OwnerLocalLedgerService.totalsFromGroups(groups);
    expect(totals.totalMinor, 215);
    expect(totals.waitingCount, 2);
    expect(totals.nextCheckingChange, flip);
    final total = OwnerLedgerReadMemo<OwnerLedgerTotals>();
    final badge = OwnerLedgerReadMemo<int>();
    await total.read(key: 1, now: from, load: () async => totals,
        validUntil: (value) => value.nextCheckingChange);
    await badge.read(key: 1, now: from, load: () async => 2);
    expect(total.current(1, flip), isNull);
    expect(badge.current(1, flip), 2);
    expect(total.current(1, from.subtract(const Duration(seconds: 1))), isNull);
  });

  test('failed or superseded reads cannot populate the shared snapshot', () async {
    final now = DateTime(2026, 11, 25);
    final memo = OwnerLedgerReadMemo<int>();
    expect(await memo.read(key: 'shop A', now: now, load: () async => null), isNull);
    final old = Completer<int?>();
    final pending = memo.read(key: 'shop A', now: now, load: () => old.future);
    memo.clear();
    expect(await memo.read(key: 'shop B', now: now, load: () async => 2), 2);
    old.complete(1);
    await pending;
    expect(memo.current('shop A', now), isNull);
    expect(memo.current('shop B', now), 2);
  });

  test('picked-day search continues after a whole batch of misses and tied times', () async {
    final range = LocalHistoryRange.day(DateTime(2026, 11, 24));
    final captured = range.start.add(const Duration(hours: 4)).millisecondsSinceEpoch;
    final bankTime = range.start.subtract(const Duration(hours: 2));
    Map<String, Object> row(int n, int at, String name) => {
      'id': n.toString().padLeft(3, '0'),
      'created_at': at,
      'source_event_time': bankTime.millisecondsSinceEpoch,
      'amount_minor': 105,
      'provider_id': 'cbe',
      'sender_name': name,
      'match_status': 'unmatched',
    };
    final fixture = [
      row(99, range.end.millisecondsSinceEpoch, 'needle'), // next day
      for (var n = 75; n > 0; n--) row(n, captured, n == 9 ? 'Needle' : 'Other'),
      row(98, range.start.millisecondsSinceEpoch - 1, 'needle'), // previous day
    ];
    final requested = <String?>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      expect(call.method, 'getOwnerIncomingRange');
      final args = call.arguments as Map;
      expect(args['expectedBusinessId'], 'owner-shop');
      expect(args['fromMs'], range.start.millisecondsSinceEpoch);
      expect(args['toMs'], range.end.millisecondsSinceEpoch);
      expect(args['limit'], ownerLedgerPageSize);
      final id = args['cursorId'] as String?;
      if (id != null) expect(args['cursorCreatedAt'], captured);
      requested.add(id);
      return fixture.where((raw) {
        final at = raw['created_at'] as int;
        return at >= (args['fromMs'] as int) && at < (args['toMs'] as int) &&
            (id == null || (raw['id'] as String).compareTo(id) < 0);
      }).take(ownerLedgerPageSize + 1).toList();
    });
    final ledger = OwnerLocalLedgerService();
    Future<OwnerLedgerPage?> scan({OwnerLedgerCursor? from, bool filtered = true}) =>
        scanOwnerLedgerPages(
          cursor: from,
          read: (cursor) => ledger.incomingPage(range: range, businessId: 'owner-shop', cursor: cursor),
          matches: (row) => !filtered || ownerLedgerMatchesText(row, ' needle '),
          isCurrent: () => true,
          filtered: filtered,
        );
    final list = (await scan(filtered: false))!;
    expect(requested, [null]);
    expect(list.rows.length, 15);
    expect(list.rows.first['id'], '075');
    expect(list.rows.last['id'], '061');
    expect(list.next, (createdAtMs: captured, id: '061'));
    requested.clear();

    final miss = (await scan())!;
    expect(miss.rows, isEmpty);
    expect(miss.next, (createdAtMs: captured, id: '016'));
    expect(requested, [null, '061', '046', '031']);

    final match = (await scan(from: miss.next))!;
    expect(requested.last, '016'); // not the lookahead row or a matching row
    expect(match.next, isNull);
    expect(match.rows.single['id'], '009');
    expect(match.rows.single['capturedAtMs'], captured);
    expect(match.rows.single['dateTime'], bankTime); // display stays on bank time
  });

  test('search matches customer name and exact amount text (not employee name)', () {
    final row = {'customerName': 'Customer', 'employeeName': 'Mimi', 'amountMinor': 105};
    expect(ownerLedgerMatchesText(row, 'customer'), isTrue);
    expect(ownerLedgerMatchesText(row, 'mimi'), isFalse);
    expect(ownerLedgerMatchesText(row, '1.05'), isTrue);
    expect(ownerLedgerMatchesText(row, '1.50'), isFalse);
  });

  test('a query or scope change discards an in-flight batch', () async {
    var current = true;
    final late = Completer<OwnerLedgerPage?>();
    final result = scanOwnerLedgerPages(
      read: (_) => late.future,
      matches: (_) => true,
      isCurrent: () => current,
      filtered: true,
    );
    current = false;
    late.complete((rows: [{'id': 'old'}], next: null));
    expect(await result, isNull);
  });

  test('a read error is not exhaustion and the caller can retry from the same cursor', () async {
    final start = (createdAtMs: 200, id: 'b');
    final after = (createdAtMs: 200, id: 'a');
    final seen = <OwnerLedgerCursor?>[];
    final failed = await scanOwnerLedgerPages(
      cursor: start,
      read: (cursor) async {
        seen.add(cursor);
        if (cursor == start) return (rows: [{'id': 'a'}], next: after);
        return null;
      },
      matches: (_) => true,
      isCurrent: () => true,
      filtered: true,
    );
    expect(failed, isNull);
    expect(seen, [start, after]);
    final retry = await scanOwnerLedgerPages(
      cursor: start,
      read: (cursor) async {
        expect(cursor, start);
        return (rows: <Map<String, dynamic>>[], next: null);
      },
      matches: (_) => true,
      isCurrent: () => true,
      filtered: true,
    );
    expect(retry!.rows, isEmpty);
    expect(retry.next, isNull);
  });
}
