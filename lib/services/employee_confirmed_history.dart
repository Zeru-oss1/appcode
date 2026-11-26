import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../employee_screens/employee_main_screen/completed_transaction.dart';
import '../models/entitlements.dart';
import 'entitlements_service.dart';
import 'local_history_range.dart';

/// One employee shop binding ([verified] = server-accepted invitation;
/// false = offline read-only view of the last server-confirmed shop).
/// Object identity also invalidates callbacks on a rebind of the same UID/shop.
class EmployeeHistoryScope {
  const EmployeeHistoryScope(
    this.uid,
    this.shop,
    this.generation, {
    this.verified = true,
  });
  final String uid;
  final String shop;
  final int generation;
  final bool verified;
}

typedef EmployeeHistoryEntry = ({
  CompletedTransaction payment,
  String? pendingOfferId,
});

abstract interface class EmployeeHistoryDisk {
  Future<String?> read(EmployeeHistoryScope scope);
  Future<void> write(EmployeeHistoryScope scope, String rows);
  Future<void> erase();
}

class _AndroidHistoryDisk implements EmployeeHistoryDisk {
  static const _channel = MethodChannel('com.example.paybirr/employee_history');

  @override
  Future<String?> read(EmployeeHistoryScope scope) =>
      _channel.invokeMethod<String>('read', {
        'uid': scope.uid,
        'shop': scope.shop,
        'verified': scope.verified,
      });

  @override
  Future<void> write(EmployeeHistoryScope scope, String rows) async {
    final saved = await _channel.invokeMethod<bool>('write', {
      'uid': scope.uid,
      'shop': scope.shop,
      'rows': rows,
    });
    if (saved != true) throw StateError('History write not acknowledged');
  }

  @override
  Future<void> erase() async {
    if (await _channel.invokeMethod<bool>('erase') != true) {
      throw StateError('History erase not acknowledged');
    }
  }
}

int employeeHistoryCap(Entitlements plan) =>
    plan.retentionDays * plan.dailyPaymentLimit;

/// A single, bounded device-local History for server-confirmed payments and
/// local-only display records of unverified expired requests. No optimistic
/// or demo rows, and no new Firestore collection.
class EmployeeConfirmedHistory {
  EmployeeConfirmedHistory._(this._disk);

  static final instance = EmployeeConfirmedHistory._(_AndroidHistoryDisk());

  @visibleForTesting
  EmployeeConfirmedHistory.forTesting(this._disk);

  final EmployeeHistoryDisk _disk;
  final revision = ValueNotifier<int>(0);
  Future<void> _tail = Future<void>.value();
  EmployeeHistoryScope? _scope;
  bool Function()? _authorized;
  Entitlements? Function()? _retentionPlan;
  ConfirmedRetentionPlan? Function()? _confirmedRetentionPlan;
  Map<String, EmployeeHistoryEntry> _entries = {};
  // Failed writes are kept apart from the last durable view, and retried
  // locally. Retention is recomputed at retry time, not from a stale plan.
  Map<String, EmployeeHistoryEntry> _unwritten = {};
  bool _loaded = false;
  bool _loadFailed = false;
  bool _writeFailed = false;
  bool _erasePending = false;
  final _sinceClock = Stopwatch();
  DateTime? _serverTime;

  EmployeeHistoryScope? get scope => _authorized?.call() == true ? _scope : null;
  bool get isVerified => scope?.verified == true;
  EmployeeHistoryScope? get verifiedScope {
    final current = scope;
    return current != null && current.verified ? current : null;
  }

  bool isCurrent(EmployeeHistoryScope scope) => identical(scope, this.scope);

  bool sameOwnerScope(EmployeeHistoryScope other) {
    final current = scope;
    return current != null &&
        current.uid == other.uid &&
        current.shop == other.shop &&
        current.generation == other.generation;
  }

  bool get loading => scope != null && !_loaded && !_loadFailed;
  bool get loadFailed => scope != null && _loadFailed;
  bool get writeFailed => scope != null && _writeFailed;
  List<EmployeeHistoryEntry> get entries => scope == null
      ? const []
      : List.unmodifiable(_entries.values);

  void notifyAccessChanged() {
    if (_scope != null) revision.value++;
  }

  /// Offline read-only binding for the last server-confirmed (uid, shop).
  /// Never downgrades an active verified scope and never writes or prunes disk.
  void bindOffline(
    EmployeeHistoryScope scope, {
    required bool Function() authorized,
  }) {
    if (scope.verified) return;
    final current = _scope;
    final sameOwner = current != null &&
        current.uid == scope.uid &&
        current.shop == scope.shop &&
        current.generation == scope.generation;
    if (sameOwner && current.verified && _authorized?.call() == true) return;
    if (sameOwner && !current.verified) {
      _authorized = authorized;
      if (!_loaded || _loadFailed) unawaited(refresh());
      return;
    }
    detach();
    _scope = scope;
    _authorized = authorized;
    _retentionPlan = () => null;
    _confirmedRetentionPlan = () => null;
    revision.value++;
    unawaited(refresh());
  }

  void bind(
    EmployeeHistoryScope scope, {
    required bool Function() authorized,
    required Entitlements? Function() retentionPlan,
    ConfirmedRetentionPlan? Function()? confirmedRetentionPlan,
  }) {
    final current = _scope;
    // Seamless upgrade from an already-loaded offline view of the exact same
    // (uid, shop, generation): avoids flicker and a duplicate disk read.
    if (scope.verified &&
        current != null &&
        !current.verified &&
        current.uid == scope.uid &&
        current.shop == scope.shop &&
        current.generation == scope.generation &&
        _loaded &&
        !_loadFailed &&
        !_erasePending) {
      _scope = scope;
      _authorized = authorized;
      _retentionPlan = retentionPlan;
      _confirmedRetentionPlan = confirmedRetentionPlan;
      revision.value++;
      unawaited(refresh());
      return;
    }
    detach();
    _scope = scope;
    _authorized = authorized;
    _retentionPlan = retentionPlan;
    _confirmedRetentionPlan = confirmedRetentionPlan;
    revision.value++;
    unawaited(refresh());
  }

  /// Sign-out, lock and transient loss of a binding hide history immediately;
  /// only an actual account/shop change or revocation erases the device file.
  void detach() {
    final hadScope = _scope != null;
    _scope = null;
    _authorized = null;
    _retentionPlan = null;
    _confirmedRetentionPlan = null;
    _entries = {};
    _unwritten = {};
    _loaded = false;
    _loadFailed = false;
    _writeFailed = false;
    _serverTime = null;
    _sinceClock.stop();
    if (hadScope) revision.value++;
  }

  Future<bool> eraseDeviceHistory() {
    detach();
    _erasePending = true;
    return _serialize(false, () async {
      await _eraseBeforeRead();
      return true;
    });
  }

  Future<void> _eraseBeforeRead() async {
    if (!_erasePending) return;
    await _disk.erase();
    _erasePending = false;
  }

  /// Reuse Home's existing server clock check, without a new network read.
  /// The phone's unverified wall clock never destructively ages history.
  void learnServerTime(EmployeeHistoryScope scope, DateTime now) {
    if (!isCurrent(scope)) return;
    _serverTime = now;
    _sinceClock..reset()..start();
    unawaited(refresh());
  }

  Future<void> refresh({bool planChanged = false}) async {
    final current = scope;
    if (current == null) {
      // E.g. the live shop check has just failed/been revoked.
      if (_scope != null) revision.value++;
      return;
    }
    await _serialize(false, () async {
      if (!await _load(current)) return false;
      if (planChanged) revision.value++;
      return _flush(current);
    });
  }

  /// Acknowledges a save (or a duplicate already on disk). A row outside
  /// confirmed retention is settled only by a successful bounded write.
  /// Callers must keep their request-outcome recovery marker until then.
  Future<bool> recordConfirmation(
    EmployeeHistoryScope scope,
    CompletedTransaction payment, {
    String? offerId,
  }) => _serialize(false, () async {
    if (!scope.verified || payment.status != 'success' || !_validId(payment.id) ||
        payment.cashierId != scope.uid || payment.amountMinor <= 0 ||
        _date(payment.time.millisecondsSinceEpoch) == null || !await _load(scope)) return false;
    final existing = _unwritten[payment.id] ?? _entries[payment.id];
    final old = existing != null && existing.payment.status == 'success' ? existing : null;
    final nextPayment = old == null ? payment : _enrich(
      old.payment,
      name: old.payment.senderName.isEmpty ? payment.senderName : null,
      paidAt: payment.paidAt,
    );
    final nextOffer = old?.pendingOfferId ?? (
      nextPayment.refNumber.isEmpty && _validId(offerId) ? offerId : null
    );
    if (old != null && identical(old.payment, nextPayment) && nextOffer == old.pendingOfferId) {
      if (_unwritten.containsKey(payment.id)) return _flush(scope);
      return isCurrent(scope);
    }
    final entry = (payment: nextPayment, pendingOfferId: nextOffer);
    _stage(old == null ? _decode(_encode(entry), scope) : entry);
    return _flush(scope);
  });

  /// Records an unverified expired request locally for display only (100%
  /// device-local, shop-isolated, auto-deleted by retention). Never overwrites
  /// an existing confirmed or expired entry.
  Future<bool> recordExpired(
    EmployeeHistoryScope scope,
    CompletedTransaction expired,
  ) => _serialize(false, () async {
    if (!scope.verified || expired.status != 'expired' || !_validId(expired.id) ||
        expired.cashierId != scope.uid || expired.amountMinor <= 0 ||
        _date(expired.time.millisecondsSinceEpoch) == null || !await _load(scope)) return false;
    final old = _unwritten[expired.id] ?? _entries[expired.id];
    if (old != null) {
      if (_unwritten.containsKey(expired.id)) return _flush(scope);
      return isCurrent(scope);
    }
    final entry = (payment: expired, pendingOfferId: null);
    _stage(_decode(_encode(entry), scope));
    return _flush(scope);
  });

  Future<bool> enrichReceipt(
    EmployeeHistoryScope scope,
    String requestId,
    String offerId, {
    String? name,
    String? reference,
    String? maskedAccount,
  }) => _serialize(false, () async {
    if (!scope.verified || !await _load(scope)) return false;
    final old = _unwritten[requestId] ?? _entries[requestId];
    if (old == null || old.payment.status != 'success' || old.pendingOfferId != offerId) return false;
    final next = _enrich(old.payment, name: name, reference: reference, account: maskedAccount);
    final nextOffer = _text(reference, 41).isEmpty ? offerId : null;
    if (identical(next, old.payment) && nextOffer == old.pendingOfferId) return true;
    _stage((payment: next, pendingOfferId: nextOffer));
    return _flush(scope);
  });

  /// A separate, device-bound journal of unresolved request IDs. It is not
  /// displayed as History, and cannot resurrect rows from a restored backup.
  Future<List<dynamic>?> readRecovery(EmployeeHistoryScope scope) =>
      _serialize<List<dynamic>?>(null, () async {
        if (!scope.verified || !isCurrent(scope)) return null;
        await _eraseBeforeRead();
        if (!isCurrent(scope)) return null;
        final raw = await _AndroidHistoryDisk._channel.invokeMethod<String>(
          'readRecovery', {'uid': scope.uid, 'shop': scope.shop},
        );
        if (!isCurrent(scope)) return null;
        if (raw == null) return const [];
        final rows = jsonDecode(raw);
        if (rows is! List) throw const FormatException('Invalid recovery data');
        return rows;
      });

  Future<bool> writeRecovery(EmployeeHistoryScope scope, List<Map<String, Object>> rows) =>
      _serialize(false, () async {
        if (!scope.verified || !isCurrent(scope)) return false;
        await _eraseBeforeRead();
        if (!isCurrent(scope)) return false;
        final written = await _AndroidHistoryDisk._channel.invokeMethod<bool>(
          'writeRecovery', {'uid': scope.uid, 'shop': scope.shop, 'rows': jsonEncode(rows)},
        );
        return written == true && isCurrent(scope);
      });

  Future<T> _serialize<T>(T onFailure, Future<T> Function() work) {
    final result = _tail.then((_) async {
      try {
        return await work();
      } catch (e) {
        debugPrint('[EmployeeConfirmedHistory] local operation failed: ${e.runtimeType}');
        return onFailure;
      }
    });
    _tail = result.then<void>((_) {});
    return result;
  }

  Future<bool> _load(EmployeeHistoryScope scope) async {
    if (!isCurrent(scope)) return false;
    if (_loaded) return true;
    try {
      await _eraseBeforeRead();
      if (!isCurrent(scope)) return false;
      final raw = await _disk.read(scope);
      if (!isCurrent(scope)) return false;
      final decoded = raw == null ? const [] : jsonDecode(raw);
      if (decoded is! List || decoded.length > employeeHistoryCap(Entitlements.premium()) * 2) {
        throw const FormatException('Invalid history length');
      }
      // Publish all or none. A corrupt file is not an empty or partial history.
      final rows = <String, EmployeeHistoryEntry>{};
      for (final item in decoded) {
        final entry = _decode(item, scope);
        rows[entry.payment.id] = entry;
      }
      _entries = rows;
      _loaded = true;
      _loadFailed = false;
      revision.value++;
      return true;
    } catch (e) {
      if (isCurrent(scope)) {
        _loadFailed = true;
        revision.value++;
      }
      rethrow;
    }
  }

  void _stage(EmployeeHistoryEntry entry) {
    _unwritten = _bounded({..._unwritten, entry.payment.id: entry}, usePlan: false);
  }

  Future<bool> _flush(EmployeeHistoryScope scope) async {
    if (!isCurrent(scope)) return false;
    if (!scope.verified) return true;
    final rows = _bounded({..._entries, ..._unwritten});
    if (_unwritten.isEmpty && rows.length == _entries.length) {
      // A previously failed prune can become unnecessary (plan re-check).
      if (_writeFailed) {
        _writeFailed = false;
        revision.value++;
      }
      return true;
    }
    try {
      await _disk.write(scope, jsonEncode(rows.values.map(_encode).toList()));
    } catch (e) {
      if (isCurrent(scope)) {
        _writeFailed = true;
        revision.value++;
      }
      rethrow;
    }
    if (!isCurrent(scope)) return false;
    _entries = rows;
    _unwritten = {};
    _writeFailed = false;
    revision.value++;
    return true;
  }

  Map<String, EmployeeHistoryEntry> _bounded(
    Map<String, EmployeeHistoryEntry> entries, {bool usePlan = true}
  ) {
    final serverNow = _serverTime?.add(_sinceClock.elapsed);
    final confirmedPlan = usePlan ? _confirmedRetentionPlan?.call() : null;
    final Entitlements? plan;
    if (!usePlan) {
      plan = null;
    } else if (confirmedPlan != null) {
      // O143: evaluate expiry strictly against the server-verified clock.
      // Offline / missing server clock -> keep unknown (never prune on device clock).
      plan = serverNow == null
          ? null
          : confirmedPlan.effectiveEntitlementsAt(serverNow.toUtc());
    } else {
      plan = _retentionPlan?.call();
    }
    final time = serverNow?.toLocal();
    final cutoff = plan == null || time == null
        ? null
        : LocalHistoryRange.retained(time, plan.retentionDays).start;
    // Unknown never shrinks the history to Free; the longest plan is only
    // an absolute space bound for newly arriving rows.
    final limit = employeeHistoryCap(plan ?? Entitlements.premium());
    int newestFirst(EmployeeHistoryEntry a, EmployeeHistoryEntry b) {
      final order = b.payment.time.compareTo(a.payment.time);
      return order == 0 ? b.payment.id.compareTo(a.payment.id) : order;
    }
    final retained = entries.values
        .where((e) => cutoff == null || !e.payment.time.isBefore(cutoff))
        .toList();
    final confirmed = retained.where((e) => e.payment.status == 'success').toList()
      ..sort(newestFirst);
    final expired = retained.where((e) => e.payment.status == 'expired').toList()
      ..sort(newestFirst);
    final kept = [...confirmed.take(limit), ...expired.take(limit)]
      ..sort(newestFirst);
    return {for (final entry in kept) entry.payment.id: entry};
  }

  static bool _validId(Object? value) => value is String && value.isNotEmpty && value.length <= 128;
  static String _text(Object? value, int max) => value is String && value.length <= max ? value.trim() : '';
  static String? _masked(Object? value) => value is String && RegExp(r'^[0-9]{0,4}\*{4}[0-9]{4}$').hasMatch(value) ? value : null;
  static DateTime? _date(Object? ms) => ms is int && ms > 0 && ms < 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

  static CompletedTransaction _enrich(CompletedTransaction old, {
    String? name, String? reference, String? account, DateTime? paidAt,
  }) {
    final payer = _text(name, 60);
    final ref = _text(reference, 41);
    final masked = _masked(account);
    if ((payer.isEmpty || payer == old.senderName) &&
        (ref.isEmpty || ref == old.refNumber) &&
        (masked == null || masked == old.payerAccount) &&
        (paidAt == null || old.paidAt != null)) return old;
    return CompletedTransaction.confirmed(
      id: old.id,
      senderName: payer.isEmpty ? old.senderName : payer,
      refNumber: ref.isEmpty ? old.refNumber : ref,
      bankTag: old.bankTag,
      amountMinor: old.amountMinor,
      time: old.time,
      paidAt: old.paidAt ?? paidAt,
      payerAccount: masked ?? old.payerAccount,
      cashierId: old.cashierId,
      cashierName: old.cashierName,
    );
  }

  static Map<String, Object> _encode(EmployeeHistoryEntry entry) {
    final t = entry.payment;
    final account = _masked(t.payerAccount);
    return {
      'id': t.id,
      'amountMinor': t.amountMinor,
      'confirmedMs': t.time.millisecondsSinceEpoch,
      'bank': _text(t.bankTag, 32),
      'name': _text(t.senderName, 60),
      'reference': _text(t.refNumber, 41),
      'cashier': _text(t.cashierName, 120),
      if (t.status == 'expired') 'status': 'expired',
      if (t.paidAt != null) 'paidMs': t.paidAt!.millisecondsSinceEpoch,
      if (account != null) 'account': account,
      if (entry.pendingOfferId != null) 'offer': entry.pendingOfferId!,
    };
  }

  static EmployeeHistoryEntry _decode(Object? item, EmployeeHistoryScope scope) {
    if (item is! Map) throw const FormatException('Invalid history row');
    final id = item['id'];
    final minor = item['amountMinor'];
    final time = _date(item['confirmedMs']);
    final offer = item['offer'];
    final rawStatus = item['status'];
    if (!_validId(id) ||
        minor is! int ||
        minor <= 0 ||
        time == null ||
        (rawStatus != null && rawStatus != 'success' && rawStatus != 'expired')) {
      throw const FormatException('Invalid history row');
    }
    if (rawStatus == 'expired') {
      return (
        payment: CompletedTransaction.expired(
          id: id as String,
          senderName: _text(item['name'], 60),
          bankTag: _text(item['bank'], 32),
          amountMinor: minor,
          time: time,
          cashierId: scope.uid,
          cashierName: _text(item['cashier'], 120),
        ),
        pendingOfferId: null,
      );
    }
    return (
      payment: CompletedTransaction.confirmed(
        id: id as String,
        senderName: _text(item['name'], 60),
        refNumber: _text(item['reference'], 41),
        bankTag: _text(item['bank'], 32),
        amountMinor: minor,
        time: time,
        paidAt: _date(item['paidMs']),
        payerAccount: _masked(item['account']),
        cashierId: scope.uid,
        cashierName: _text(item['cashier'], 120),
      ),
      pendingOfferId: _validId(offer) ? offer as String : null,
    );
  }
}
