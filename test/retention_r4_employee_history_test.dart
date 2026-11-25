import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/completed_transaction.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart' show formatBirr;
import 'package:paybirr/employee_screens/history/transaction_model.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/services/employee_confirmed_history.dart';
import 'package:paybirr/services/entitlements_service.dart';
import 'package:paybirr/services/local_history_range.dart';

class _Disk implements EmployeeHistoryDisk {
  (String, String)? owner;
  String? bytes;
  int writes = 0;
  int reads = 0;
  bool rejectWrite = false;
  bool rejectErase = false;
  Completer<void>? started;
  Future<void>? gate;

  @override
  Future<String?> read(EmployeeHistoryScope scope) async {
    reads++;
    if (owner != (scope.uid, scope.shop)) {
      if (scope.verified) await erase();
      return null;
    }
    return bytes;
  }

  @override
  Future<void> write(EmployeeHistoryScope scope, String rows) async {
    final signal = started;
    if (signal != null && !signal.isCompleted) signal.complete();
    final wait = gate;
    if (wait != null) await wait;
    if (rejectWrite) throw StateError('write not acknowledged');
    owner = (scope.uid, scope.shop);
    bytes = rows;
    writes++;
  }

  @override
  Future<void> erase() async {
    if (rejectErase) throw StateError('erase not acknowledged');
    owner = null;
    bytes = null;
  }
}

final _noon = DateTime(2026, 11, 25, 12);

CompletedTransaction _payment(
  EmployeeHistoryScope scope,
  String id, {
  int minor = 105,
  DateTime? time,
}) => CompletedTransaction.confirmed(
  id: id,
  senderName: '',
  refNumber: '',
  bankTag: 'CBE',
  amountMinor: minor,
  time: time ?? _noon,
  cashierId: scope.uid,
  cashierName: 'Cashier',
);

void main() {
  const scope = EmployeeHistoryScope('employee', 'shop', 1);
  late _Disk disk;
  late EmployeeConfirmedHistory history;
  bool authorized = true;
  Entitlements? plan;

  void bind(EmployeeHistoryScope binding) =>
      history.bind(binding, authorized: () => authorized, retentionPlan: () => plan);

  setUp(() {
    disk = _Disk();
    history = EmployeeConfirmedHistory.forTesting(disk);
    authorized = true;
    plan = null;
  });

  test('persists exact amount once, then enriches the same request after reopen', () async {
    bind(scope);
    expect(await history.recordConfirmation(scope, _payment(scope, 'req'), offerId: 'offer'), isTrue);
    expect(await history.recordConfirmation(scope, _payment(scope, 'req'), offerId: 'offer'), isTrue);
    expect(disk.writes, 1);
    expect(history.entries.single.payment.amountMinor, 105);
    expect(history.entries.single.payment.senderName, isEmpty);
    expect(history.entries.single.pendingOfferId, 'offer');

    history.detach();
    history = EmployeeConfirmedHistory.forTesting(disk); // reopen on the same phone
    const reopened = EmployeeHistoryScope('employee', 'shop', 2);
    bind(reopened);
    await history.refresh();
    expect(await history.enrichReceipt(scope, 'req', 'offer', name: 'stale'), isFalse);
    expect(await history.enrichReceipt(reopened, 'req', 'wrong', name: 'wrong'), isFalse);
    expect(await history.enrichReceipt(reopened, 'req', 'offer', name: 'Hint'), isTrue);
    expect(history.entries.single.pendingOfferId, 'offer');
    expect(await history.enrichReceipt(
      reopened, 'req', 'offer', name: 'Payer', reference: 'ABCD1234', maskedAccount: '12****3456',
    ), isTrue);
    final entry = history.entries.single;
    expect(entry.pendingOfferId, isNull);
    expect(entry.payment.senderName, 'Payer');
    expect(entry.payment.refNumber, 'ABCD1234');
    expect(entry.payment.payerAccount, '12****3456');
    expect(entry.payment.amountMinor, 105);
    expect(entry.payment.time, _noon);
    expect((jsonDecode(disk.bytes!) as List).length, 1);
  });

  test('lock/sign-out hide; account/shop switch and revocation erase', () async {
    bind(scope);
    await history.recordConfirmation(scope, _payment(scope, 'first'));
    authorized = false;
    expect(history.entries, isEmpty);
    history.detach();
    expect(disk.bytes, isNotNull);
    authorized = true;
    final rebind = EmployeeHistoryScope(scope.uid, scope.shop, scope.generation);
    bind(rebind);
    await history.refresh();
    expect(history.entries.single.payment.id, 'first');
    expect(await history.recordConfirmation(scope, _payment(scope, 'late')), isFalse);

    const otherShop = EmployeeHistoryScope('employee', 'other-shop', 2);
    bind(otherShop);
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(disk.bytes, isNull);
    await history.recordConfirmation(otherShop, _payment(otherShop, 'second'));
    const otherUser = EmployeeHistoryScope('another-employee', 'other-shop', 3);
    bind(otherUser);
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(await history.recordConfirmation(otherUser, _payment(otherShop, 'wrong-user')), isFalse);
    await history.recordConfirmation(otherUser, _payment(otherUser, 'third'));
    expect(await history.eraseDeviceHistory(), isTrue);
    expect(history.entries, isEmpty);
    expect(disk.bytes, isNull);
  });

  test('same binding shares one file read; unknown access hides but preserves it', () async {
    bind(scope);
    await Future.wait<void>([history.refresh(), history.refresh()]);
    expect(disk.reads, 1);
    expect(await history.recordConfirmation(scope, _payment(scope, 'kept')), isTrue);
    final bytes = disk.bytes;
    history.detach(); // An unavailable invitation check is not an erase.
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(disk.bytes, bytes);
    expect(disk.reads, 1);
    final sameShop = EmployeeHistoryScope(scope.uid, scope.shop, 2);
    bind(sameShop);
    await history.refresh();
    expect(history.entries.single.payment.id, 'kept');
    expect(disk.reads, 2);
    expect(await history.eraseDeviceHistory(), isTrue);
    expect(disk.bytes, isNull);
  });

  test('late disk acknowledgement cannot publish into a rebound or revoked scope', () async {
    bind(scope);
    final entered = disk.started = Completer<void>();
    final release = Completer<void>();
    disk.gate = release.future;
    final saving = history.recordConfirmation(scope, _payment(scope, 'old'));
    await entered.future;
    final erase = history.eraseDeviceHistory();
    const replacement = EmployeeHistoryScope('employee', 'shop', 2);
    bind(replacement);
    release.complete();
    expect(await saving, isFalse);
    expect(await erase, isTrue);
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(disk.bytes, isNull);
  });

  test('a failed erase blocks reading the old store until erase can finish', () async {
    bind(scope);
    await history.recordConfirmation(scope, _payment(scope, 'old'));
    disk.rejectErase = true;
    expect(await history.eraseDeviceHistory(), isFalse);
    bind(EmployeeHistoryScope(scope.uid, scope.shop, 2));
    await history.refresh();
    expect(history.loadFailed, isTrue);
    expect(history.entries, isEmpty);
    disk.rejectErase = false;
    await history.refresh();
    expect(history.loadFailed, isFalse);
    expect(history.entries, isEmpty);
    expect(disk.bytes, isNull);
  });

  test('a failed write is not durable, keeps loaded rows, and can retry locally', () async {
    bind(scope);
    await history.recordConfirmation(scope, _payment(scope, 'kept'));
    disk.rejectWrite = true;
    expect(await history.recordConfirmation(scope, _payment(scope, 'not-yet')), isFalse);
    expect(history.loadFailed, isFalse);
    expect(history.writeFailed, isTrue);
    expect(history.entries.single.payment.id, 'kept');
    expect(await history.recordConfirmation(scope, _payment(scope, 'not-yet')), isFalse);
    expect(disk.writes, 1);
    disk.rejectWrite = false;
    await history.refresh();
    expect(history.writeFailed, isFalse);
    expect(history.entries.map((e) => e.payment.id), unorderedEquals(['kept', 'not-yet']));
    expect(await history.recordConfirmation(scope, _payment(scope, 'not-yet')), isTrue);
    expect(disk.writes, 2);
  });

  test('corrupt data does not publish partially; a true empty retry is possible', () async {
    disk.owner = (scope.uid, scope.shop);
    disk.bytes = jsonEncode([
      {'id': 'ok', 'amountMinor': 105, 'confirmedMs': _noon.millisecondsSinceEpoch},
      {'id': 'broken', 'amountMinor': 'not-int'},
    ]);
    bind(scope);
    await history.refresh();
    expect(history.loadFailed, isTrue);
    expect(history.entries, isEmpty);
    disk.bytes = null;
    await history.refresh();
    expect(history.loadFailed, isFalse);
    expect(history.loading, isFalse);
    expect(history.entries, isEmpty);
  });

  test('unknown plan preserves Premium dates; confirmed Free prunes at local midnight', () async {
    plan = Entitlements.premium();
    bind(scope);
    final freeStart = LocalHistoryRange.retained(_noon, Entitlements.free.retentionDays).start;
    final premiumOnly = freeStart.subtract(const Duration(milliseconds: 1));
    await history.recordConfirmation(scope, _payment(scope, 'premium', time: premiumOnly));
    await history.recordConfirmation(scope, _payment(scope, 'boundary', time: freeStart));
    plan = null;
    history.learnServerTime(scope, _noon);
    await history.refresh();
    expect(history.entries.length, 2);
    plan = Entitlements.free;
    await history.refresh(planChanged: true);
    expect(history.entries.single.payment.id, 'boundary');
  });

  test('row cap derives from the plan and an unknown plan does not assume Free', () async {
    final cap = employeeHistoryCap(Entitlements.free);
    disk.owner = (scope.uid, scope.shop);
    disk.bytes = jsonEncode(List.generate(cap + 1, (i) => {
      'id': 'row$i', 'amountMinor': 105, 'confirmedMs': _noon.millisecondsSinceEpoch + i,
    }));
    bind(scope);
    await history.refresh();
    expect(history.entries.length, cap + 1);
    expect(disk.writes, 0);
    plan = Entitlements.free;
    await history.refresh();
    expect(history.entries.length, cap);
    expect(history.entries.first.payment.id, 'row$cap');
    expect(disk.writes, 1);
  });

  test('selected-day income sums minor units only, excluding other days and statuses', () {
    TransactionModel row(String id, int minor, DateTime at, TransactionStatus status) =>
        TransactionModel(id: id, senderName: '', senderPhone: '', amount: 0,
            amountMinor: minor, bank: Bank.cbe, refNumber: '', status: status,
            dateTime: at, cashierName: '');
    final today = employeeTransactionsForDay([
      row('a', 10, _noon, TransactionStatus.success),
      row('b', 20, _noon, TransactionStatus.success),
      row('expired', 9900, _noon, TransactionStatus.failed),
      row('tomorrow', 9900, LocalHistoryRange.day(_noon).end, TransactionStatus.success),
    ], _noon);
    expect(employeeIncomeMinor(today), 30);
    expect(formatBirr(employeeIncomeMinor(today)), '0.30');
    expect(formatBirr(105), '1.05');
    expect(TransactionStatus.failed.label(false), 'Expired');
  });

  test('offline cached scope shows saved history, blocks writes, and upgrades without re-reading disk', () async {
    bind(scope);
    expect(await history.recordConfirmation(scope, _payment(scope, 'saved', minor: 2500)), isTrue);
    final savedBytes = disk.bytes;
    history.detach();

    final offline = EmployeeHistoryScope(scope.uid, scope.shop, 2, verified: false);
    history.bindOffline(offline, authorized: () => authorized);
    await history.refresh();
    expect(history.entries.single.payment.id, 'saved');
    expect(history.isVerified, isFalse);
    expect(history.verifiedScope, isNull);
    final readsBeforeUpgrade = disk.reads;
    expect(await history.recordConfirmation(offline, _payment(offline, 'offline-write')), isFalse);
    expect(disk.bytes, savedBytes);

    final verified = EmployeeHistoryScope(scope.uid, scope.shop, 2, verified: true);
    bind(verified);
    await history.refresh();
    expect(history.isVerified, isTrue);
    expect(history.entries.single.payment.id, 'saved');
    expect(disk.reads, readsBeforeUpgrade);

    // Offline mismatch never erases the file on disk.
    history.detach();
    final wrongOffline = EmployeeHistoryScope(scope.uid, 'other-shop', 3, verified: false);
    history.bindOffline(wrongOffline, authorized: () => true);
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(disk.bytes, savedBytes);
  });

  test('employee history filters cover all statuses and banks and exclude phone from search', () {
    TransactionModel row(
      String id, {
      required Bank bank,
      required TransactionStatus status,
      String name = 'Abebe',
      String phone = '0911223344',
      int minor = 120050,
    }) => TransactionModel(
      id: id,
      senderName: name,
      senderPhone: phone,
      amount: minor / 100.0,
      amountMinor: minor,
      bank: bank,
      refNumber: 'FT1234',
      status: status,
      dateTime: _noon,
      cashierName: 'Cashier',
    );

    expect(bankFromTag('Awash'), Bank.awash);
    expect(bankFromTag('Abyssinia'), Bank.boa);
    expect(bankFromTag('BoA'), Bank.boa);
    expect(bankFromTag('አቢሲኒያ'), Bank.boa);
    expect(employeeBankBadgeLabel(Bank.boa), 'Abyssinia');

    final rows = [
      row('tb', bank: Bank.telebirr, status: TransactionStatus.success, name: 'Selam', minor: 120000),
      row('cbe', bank: Bank.cbe, status: TransactionStatus.success, name: 'Dawit', minor: 50000),
      row('aw', bank: Bank.awash, status: TransactionStatus.success, name: 'Hana', minor: 3010),
      row('boa', bank: Bank.boa, status: TransactionStatus.failed, name: 'Yonas', minor: 7500),
    ];

    expect(filterEmployeeTransactions(rows, filter: 'all').length, 4);
    expect(filterEmployeeTransactions(rows, filter: 'success').map((r) => r.id), ['tb', 'cbe', 'aw']);
    expect(filterEmployeeTransactions(rows, filter: 'expired').map((r) => r.id), ['boa']);
    expect(filterEmployeeTransactions(rows, filter: 'Telebirr').map((r) => r.id), ['tb']);
    expect(filterEmployeeTransactions(rows, filter: 'CBE').map((r) => r.id), ['cbe']);
    expect(filterEmployeeTransactions(rows, filter: 'Awash').map((r) => r.id), ['aw']);
    expect(filterEmployeeTransactions(rows, filter: 'Abyssinia').map((r) => r.id), ['boa']);
    expect(filterEmployeeTransactions(rows, filter: 'all', query: '1200').map((r) => r.id), ['tb']);
    expect(filterEmployeeTransactions(rows, filter: 'all', query: '30.10').map((r) => r.id), ['aw']);
    expect(filterEmployeeTransactions(rows, filter: 'all', query: 'hana').map((r) => r.id), ['aw']);
    expect(filterEmployeeTransactions(rows, filter: 'all', query: '0911223344'), isEmpty);
  });

  test('local expired rows stay shop-isolated, auto-prune by retention, and never displace confirmed payments', () async {
    CompletedTransaction expiredRow(
      EmployeeHistoryScope s,
      String id, {
      int minor = 50000,
      DateTime? time,
    }) => CompletedTransaction.expired(
      id: id,
      senderName: 'Shoes',
      bankTag: 'telebirr',
      amountMinor: minor,
      time: time ?? _noon,
      cashierId: s.uid,
      cashierName: 'Cashier',
    );

    plan = Entitlements.free;
    bind(scope);
    history.learnServerTime(scope, _noon);

    final freeStart = LocalHistoryRange.retained(_noon, Entitlements.free.retentionDays).start;
    final tooOld = freeStart.subtract(const Duration(milliseconds: 1));
    expect(await history.recordExpired(scope, expiredRow(scope, 'exp-keep', time: _noon)), isTrue);
    expect(await history.recordExpired(scope, expiredRow(scope, 'exp-old', time: tooOld)), isTrue);
    expect(history.entries.map((e) => e.payment.id), ['exp-keep']);
    expect(history.entries.single.payment.status, 'expired');
    expect(history.entries.single.payment.amountMinor, 50000);

    // Late server confirmation upgrades expired -> success without duplicating.
    expect(await history.recordConfirmation(scope, _payment(scope, 'exp-keep', minor: 50000)), isTrue);
    expect(history.entries.length, 1);
    expect(history.entries.single.payment.status, 'success');

    // recordExpired never overwrites a confirmed payment.
    expect(await history.recordExpired(scope, expiredRow(scope, 'exp-keep', minor: 50000)), isTrue);
    expect(history.entries.single.payment.status, 'success');

    // Switching to another shop erases expired rows along with the shop file.
    expect(await history.recordExpired(scope, expiredRow(scope, 'exp-shop1')), isTrue);
    const otherShop = EmployeeHistoryScope('employee', 'other-shop', 2);
    bind(otherShop);
    await history.refresh();
    expect(history.entries, isEmpty);
    expect(disk.bytes, isNull);
  });

  test('O143 employee history steps down from Premium to Free on server clock and preserves on extension', () async {
    final freeDays = Entitlements.free.retentionDays;
    final premiumDays = Entitlements.premium().retentionDays;
    final expiryUtc = _noon.toUtc();
    var confirmedPlan = ConfirmedRetentionPlan(
      days: premiumDays,
      freeDays: freeDays,
      longestDays: premiumDays,
      isPremium: true,
      premiumExpiresAtMs: expiryUtc.millisecondsSinceEpoch,
    );

    history.bind(
      scope,
      authorized: () => authorized,
      retentionPlan: () => null,
      confirmedRetentionPlan: () => confirmedPlan,
    );

    final freeStart = LocalHistoryRange.retained(_noon, freeDays).start;
    final day8Row = freeStart.subtract(const Duration(hours: 2));
    await history.recordConfirmation(scope, _payment(scope, 'day8', time: day8Row));
    await history.recordConfirmation(scope, _payment(scope, 'recent', time: freeStart));

    // Offline / no server clock yet -> never prunes day 8-14 rows.
    await history.refresh();
    expect(history.entries.length, 2);

    // Server clock 1 minute BEFORE expiry -> still Premium, keeps day 8-14 rows.
    history.learnServerTime(scope, expiryUtc.subtract(const Duration(minutes: 1)));
    await history.refresh();
    expect(history.entries.length, 2);

    // Manual Console extension before expiry -> keeps day 8-14 rows.
    confirmedPlan = ConfirmedRetentionPlan(
      days: premiumDays,
      freeDays: freeDays,
      longestDays: premiumDays,
      isPremium: true,
      premiumExpiresAtMs: expiryUtc.add(const Duration(days: 30)).millisecondsSinceEpoch,
    );
    history.learnServerTime(scope, expiryUtc.add(const Duration(minutes: 1)));
    await history.refresh(planChanged: true);
    expect(history.entries.length, 2);

    // Expiry passes on server clock (0-hour grace) -> steps down to Free and prunes day 8 row.
    confirmedPlan = ConfirmedRetentionPlan(
      days: premiumDays,
      freeDays: freeDays,
      longestDays: premiumDays,
      isPremium: true,
      premiumExpiresAtMs: expiryUtc.millisecondsSinceEpoch,
    );
    history.learnServerTime(scope, expiryUtc);
    await history.refresh(planChanged: true);
    expect(history.entries.map((e) => e.payment.id), ['recent']);
  });
}
