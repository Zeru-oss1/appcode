import 'dart:async';
import 'package:flutter/services.dart';
import 'ethiopian_date_formatter.dart';

/// Per-day totals of INCOMING payments captured on this phone (local SQLite).
///
/// Money is kept as integer minor units (Rule 5). `double` is never used here.
/// Part C (owner D5b + O98, 2026-11-03): counted by the real Task 6 state, not by
/// the old server-upload status (payments are no longer uploaded).
class OwnerLedgerTotals {
  final int totalCount;
  final int sentCount; // sent to an employee or confirmed by one
  final int waitingCount; // still being checked, or waiting for the owner's review
  final int noRequestCount; // no employee request took it (the owner's own income)
  final int totalMinor;

  const OwnerLedgerTotals({
    required this.totalCount,
    required this.sentCount,
    required this.waitingCount,
    required this.noRequestCount,
    required this.totalMinor,
  });

  static const OwnerLedgerTotals empty = OwnerLedgerTotals(
    totalCount: 0,
    sentCount: 0,
    waitingCount: 0,
    noRequestCount: 0,
    totalMinor: 0,
  );
}

/// Where one payment stands for the owner (part C, owner D5b 2026-11-03).
enum OwnerPaymentState {
  confirmed, // an employee confirmed it (offer claimed)
  sent, // shown to an employee, not confirmed (yet)
  checking, // looking for a request / being sent
  review, // the owner must look at it
  noRequest, // no request took it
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

  /// O91: a request made up to this long after a payment can still take it, so
  /// an unmatched payment shows "checking" this long. = PaymentMatcher
  /// .GRACE_BEFORE_REQUEST_MS (Kotlin) = the `young` flag of getOwnerTotals.
  /// Replaces the old 30-minute pendingWindowMinutes (O77).
  static const Duration checkingWindow = Duration(minutes: 2);

  /// The owner state of one payment from its native SQLite columns
  /// (match_status, offer_state; NativePaymentDatabase MATCH_* / OFFER_*).
  /// [young] = captured within [checkingWindow]. Unknown values never count as
  /// sent or as "no request": they stay "checking" (Rule: an unknown result is
  /// neither success nor failure).
  static OwnerPaymentState ownerStateOf({
    String? matchStatus,
    String? offerState,
    required bool young,
  }) {
    switch (offerState) {
      case 'claimed':
        return OwnerPaymentState.confirmed;
      case 'open':
      case 'published':
        return OwnerPaymentState.sent;
      case 'owner_review':
      case 'no_code':
      case 'overflow':
      case 'denied':
      case 'failed':
        return OwnerPaymentState.review;
      case 'retry':
        return OwnerPaymentState.checking;
      case 'late':
        return young ? OwnerPaymentState.checking : OwnerPaymentState.noRequest;
    }
    switch (matchStatus) {
      case 'conflict':
      case 'suspect':
        return OwnerPaymentState.review;
      case 'none':
      case 'late':
      case 'ineligible':
      case 'legacy':
        return young ? OwnerPaymentState.checking : OwnerPaymentState.noRequest;
      default:
        // null / retry / one_tap / last_four not published yet: still working.
        return OwnerPaymentState.checking;
    }
  }

  /// Existing UI status values: forwarded / pending / notforwarded.
  static String uiStatusOf(OwnerPaymentState s) {
    switch (s) {
      case OwnerPaymentState.confirmed:
      case OwnerPaymentState.sent:
        return 'forwarded';
      case OwnerPaymentState.checking:
      case OwnerPaymentState.review:
        return 'pending';
      case OwnerPaymentState.noRequest:
        return 'notforwarded';
    }
  }

  /// Owner 2026-11-03: plain words that never look like "not received" and
  /// never explain the inner checks (a cheater could learn from them).
  static String stateLabel(OwnerPaymentState s, {required bool isAmharic}) {
    switch (s) {
      case OwnerPaymentState.confirmed:
        return isAmharic ? 'ሰራተኛው አረጋግጧል' : 'Confirmed by employee';
      case OwnerPaymentState.sent:
        return isAmharic ? 'ለሰራተኛ ተልኳል' : 'Sent to employee';
      case OwnerPaymentState.checking:
        return isAmharic ? 'ገብቷል · በሂደት ላይ' : 'Received · in progress';
      case OwnerPaymentState.review:
        return isAmharic ? 'ገብቷል · እርስዎ ይዩት' : 'Received · please check';
      case OwnerPaymentState.noRequest:
        return isAmharic ? 'ገብቷል · ጥያቄ አልነበረም' : 'Received · no request';
    }
  }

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

      int sent = 0, waiting = 0, noRequest = 0, minor = 0;
      for (final item in raw) {
        final row = Map<String, dynamic>.from(item as Map);
        final int count = (row['item_count'] as num?)?.toInt() ?? 0;
        final int sum = (row['sum_minor'] as num?)?.toInt() ?? 0;
        minor += sum;
        final state = ownerStateOf(
          matchStatus: row['match_status'] as String?,
          offerState: row['offer_state'] as String?,
          young: ((row['young'] as num?)?.toInt() ?? 0) == 1,
        );
        switch (uiStatusOf(state)) {
          case 'forwarded':
            sent += count;
            break;
          case 'notforwarded':
            noRequest += count;
            break;
          default:
            waiting += count;
        }
      }
      return OwnerLedgerTotals(
        totalCount: sent + waiting + noRequest,
        sentCount: sent,
        waitingCount: waiting,
        noRequestCount: noRequest,
        totalMinor: minor,
      );
    } catch (e) {
      // ignore: avoid_print
      print('[PaybirrLedgerDiag] UI_LEDGER_QUERY_FAILED method=todayTotals error=${e.runtimeType}');
      return OwnerLedgerTotals.empty;
    }
  }

  // ── helpers ────────────────────────────────────────────────────────────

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

    // Part C (owner D5b): the real Task 6 state from native SQLite. `young` uses
    // created_at (phone capture time), the same clock as getOwnerTotals.
    final int? capturedMs = (row['created_at'] as num?)?.toInt();
    final bool young = capturedMs == null ||
        DateTime.now()
                .difference(DateTime.fromMillisecondsSinceEpoch(capturedMs))
                .compareTo(checkingWindow) <
            0;
    final OwnerPaymentState state = ownerStateOf(
      matchStatus: row['match_status'] as String?,
      offerState: row['offer_state'] as String?,
      young: young,
    );
    final String uiStatus =
        ignoredIds.contains(id) ? 'ignored' : uiStatusOf(state);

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
      'ownerState': state.name,
      'stateLabelAm': stateLabel(state, isAmharic: true),
      'stateLabelEn': stateLabel(state, isAmharic: false),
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
