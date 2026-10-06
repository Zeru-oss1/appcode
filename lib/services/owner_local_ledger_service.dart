import 'dart:async';
import 'package:flutter/services.dart';
import 'ethiopian_date_formatter.dart';

/// Per-day totals of INCOMING payments captured on this phone (local SQLite).
///
/// Money is kept as integer minor units (Rule 5). `double` is never used here.
class OwnerLedgerTotals {
  final int totalCount;
  final int syncedCount;
  final int waitingCount;
  final int failedCount;
  final int totalMinor;

  const OwnerLedgerTotals({
    required this.totalCount,
    required this.syncedCount,
    required this.waitingCount,
    required this.failedCount,
    required this.totalMinor,
  });

  static const OwnerLedgerTotals empty = OwnerLedgerTotals(
    totalCount: 0,
    syncedCount: 0,
    waitingCount: 0,
    failedCount: 0,
    totalMinor: 0,
  );
}

/// OwnerLocalLedgerService — reads the owner's incoming payments from the
/// phone's own SQLite (native Kotlin `NativePaymentDatabase`).
///
/// Why: the owner must see captured income even when Firestore has not
/// accepted it yet (offline, rejected, pending). Reading locally costs ZERO
/// Firestore reads.
///
/// Security: businessId / authUid are resolved NATIVELY (FirebaseAuth +
/// EncryptedPrefs). Nothing identity-related is sent from Dart.
///
/// Fail closed: any platform error returns an empty result and is logged
/// WITHOUT payment data. Never throws.
class OwnerLocalLedgerService {
  static final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  /// Foreground-only tick emitted after native SQLite commits a new payment.
  /// It carries no payment data; screens re-read their scoped local ledger.
  static Stream<void> get changes => _changesController.stream;

  static void notifyChanged() {
    if (!_changesController.isClosed) _changesController.add(null);
  }

  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );

  /// App rule (MASTER_GUIDE Task 6: 30-minute TTL). ONE place only; move to
  /// Remote Config / settings when the request flow is built. Not scattered.
  static const int pendingWindowMinutes = 30;

  /// Session-only "dismissed" ids (UI hint only; money is still counted).
  static final Set<String> ignoredIds = <String>{};
  static void ignore(String id) {
    if (id.isNotEmpty) ignoredIds.add(id);
  }

  /// Latest incoming payments (newest first), mapped to the Owner UI shape.
  Future<List<Map<String, dynamic>>> recentIncoming({int limit = 20}) async {
    // No row, identity, reference, amount or notification payload is logged.
    // ignore: avoid_print
    print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_STARTED method=recentIncoming');
    try {
      final dynamic raw = await _channel.invokeMethod('getOwnerIncoming', {
        'limit': limit,
      });
      if (raw is! List) {
        // ignore: avoid_print
        print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_INVALID_RESULT method=recentIncoming');
        return const [];
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_RESULT method=recentIncoming count=${raw.length}');
      final out = <Map<String, dynamic>>[];
      for (final item in raw) {
        try {
          out.add(_mapRow(Map<String, dynamic>.from(item as Map)));
        } catch (e) {
          // Skip one bad row; never lose the whole list.
          // ignore: avoid_print
          print('[PaybirrLedgerDiag] UI_LEDGER_ROW_MAPPING_FAILED error=${e.runtimeType}');
        }
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_MAPPING_RESULT count=${out.length}');
      return out;
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=recentIncoming error=${e.runtimeType}');
      return const [];
    }
  }

  /// Totals for the device-local calendar day (today).
  Future<OwnerLedgerTotals> todayTotals() async {
    // ignore: avoid_print
    print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_STARTED method=todayTotals');
    try {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day);
      final end = DateTime(now.year, now.month, now.day + 1);
      final dynamic raw = await _channel.invokeMethod('getOwnerTotals', {
        'fromMs': start.millisecondsSinceEpoch,
        'toMs': end.millisecondsSinceEpoch,
      });
      if (raw is! List) {
        // ignore: avoid_print
        print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_INVALID_RESULT method=todayTotals');
        return OwnerLedgerTotals.empty;
      }
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_RESULT method=todayTotals groups=${raw.length}');

      int synced = 0, waiting = 0, failed = 0, minor = 0;
      for (final item in raw) {
        final row = Map<String, dynamic>.from(item as Map);
        final int count = (row['item_count'] as num?)?.toInt() ?? 0;
        final int sum = (row['sum_minor'] as num?)?.toInt() ?? 0;
        minor += sum;
        switch (_bucket(row['sync_status'] as String?)) {
          case _Bucket.synced:
            synced += count;
            break;
          case _Bucket.failed:
            failed += count;
            break;
          case _Bucket.waiting:
            waiting += count;
            break;
        }
      }
      return OwnerLedgerTotals(
        totalCount: synced + waiting + failed,
        syncedCount: synced,
        waitingCount: waiting,
        failedCount: failed,
        totalMinor: minor,
      );
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=todayTotals error=${e.runtimeType}');
      return OwnerLedgerTotals.empty;
    }
  }

  // ── helpers ────────────────────────────────────────────────────────────

  static _Bucket _bucket(String? syncStatus) {
    switch (syncStatus) {
      case 'synced':
        return _Bucket.synced;
      case 'failed':
      case 'dead_letter':
        return _Bucket.failed;
      default: // pending | processing | syncing
        return _Bucket.waiting;
    }
  }

  Map<String, dynamic> _mapRow(Map<String, dynamic> row) {
    final int minor = (row['amount_minor'] as num?)?.toInt() ?? 0;
    final int? ms =
        (row['source_event_time'] as num?)?.toInt() ??
        (row['created_at'] as num?)?.toInt();
    final DateTime? dt = ms != null
        ? DateTime.fromMillisecondsSinceEpoch(ms)
        : null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    String labelAm = '';
    String labelEn = '';
    String compactDateAm = '';
    String compactDateEn = '';
    if (dt != null) {
      compactDateAm = EthiopianDateFormatter.compact(dt, isAmharic: true);
      compactDateEn = EthiopianDateFormatter.compact(dt, isAmharic: false);
      final d = DateTime(dt.year, dt.month, dt.day);
      if (d == today) {
        labelAm = 'ዛሬ';
        labelEn = 'Today';
      } else if (d == yesterday) {
        labelAm = 'ትናንት';
        labelEn = 'Yesterday';
      } else {
        labelAm = EthiopianDateFormatter.full(dt, isAmharic: true);
        labelEn = EthiopianDateFormatter.full(dt, isAmharic: false);
      }
    }

    final String provider = ((row['provider_id'] as String?) ?? '')
        .toLowerCase();
    final String id = (row['id'] as String?) ?? '';
    final String txn = (row['transaction_id'] as String?) ?? '';

    // 'forwarded' means "forwarded to an employee" (feature not built yet, Task 6/7),
    // so a local row is 'pending' (= not forwarded to an employee) or 'ignored'.
    // Whether it reached the server is a separate field: 'syncStatus'.
    // After the pending window with no matching request -> 'notforwarded'.
    final String uiStatus;
    if (ignoredIds.contains(id)) {
      uiStatus = 'ignored';
    } else if (dt != null &&
        DateTime.now().difference(dt).inMinutes >= pendingWindowMinutes) {
      uiStatus = 'notforwarded';
    } else {
      uiStatus = 'pending';
    }

    return {
      'id': id,
      'customerName': (row['sender_name'] as String?) ?? '',
      'customerPhone': '',
      'customerAccount': (row['sender_account'] as String?) ?? '', // Work B3: masked account
      'amount': minor / 100.0, // display only (Rule 5)
      'amountMinor': minor,
      'bank': provider.contains('telebirr')
          ? 'Telebirr'
          : (provider.contains('cbe') ? 'CBE' : provider),
      'status': uiStatus,
      'syncStatus': (row['sync_status'] as String?) ?? '',
      'employeeName': '',
      'time': dt != null ? _formatTime(dt) : '',
      'dateTime': dt,
      'dateLabelAm': labelAm,
      'dateLabelEn': labelEn,
      'compactDateAm': compactDateAm,
      'compactDateEn': compactDateEn,
      'referenceNumber': txn.isNotEmpty ? txn : '',
      'rawSms': '', // raw SMS never leaves SQLite (Rule 9/11)
      'source': 'local',
    };
  }

  static String _formatTime(DateTime dt) {
    final int h = dt.hour;
    final String m = dt.minute.toString().padLeft(2, '0');
    final String ampm = h < 12 ? 'ጠዋት' : 'ከሰዓት';
    final int hour12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$hour12:$m $ampm';
  }
}

enum _Bucket { synced, waiting, failed }
