import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Lifecycle states of an employee payment request (`MASTER_GUIDE.md` §5.5.1, `RUNTIME_DATA_POLICY.md` §8.7).
enum PaymentRequestStatus {
  pending,
  matched,
  confirmed,
  rejected,
  expired,
  cancelled;

  String get value => name;

  static PaymentRequestStatus fromString(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'pending':
        return PaymentRequestStatus.pending;
      case 'matched':
        return PaymentRequestStatus.matched;
      case 'confirmed':
        return PaymentRequestStatus.confirmed;
      case 'rejected':
        return PaymentRequestStatus.rejected;
      case 'expired':
        return PaymentRequestStatus.expired;
      case 'cancelled':
        return PaymentRequestStatus.cancelled;
      default:
        return PaymentRequestStatus.expired; // Fail closed: unknown status cannot be matched
    }
  }
}

/// Employee-created request waiting for an incoming owner bank payment.
///
/// Rules enforced:
/// - Rule 1: [amountMinor] is integer minor units (cents). `double` is display-only.
/// - Rule 25 / D7: valid retail range is 10 ETB (1,000 minor) to 50,000 ETB (5,000,000 minor).
/// - Rule 11: life = [ttlDuration] (5 min) + [extensionStep] × [extensions]
///   (max [maxExtensions] → 15 min) from [createdAt] (owner 2026-10-25, Task 6 §3m),
///   separate from 7/14-day PaymentEvent retention. Same numbers in firestore.rules
///   and PaymentMatcher.kt.
/// - Rule 18: Scoped to `businesses/{businessId}/paymentRequests/{requestId}`.
class PaymentRequest {
  static const int minAmountMinor = 1000; // 10.00 ETB
  static const int maxAmountMinor = 5000000; // 50,000.00 ETB
  static const Duration ttlDuration = Duration(minutes: 5);

  /// Banks the owner's phone can capture today (§3k R4). Request chips are
  /// allowed ∩ capturable. CBE added 2026-11-10 (O94): the owner confirmed the
  /// sender "CBE" and gave 3 real credit SMS samples. BOA added 2026-11-20
  /// (O95): sender "BOA", 2 real samples; a Premium bank, so its chip shows
  /// only where the shop's plan allows it (and the server refuses it for a
  /// free shop — firestore.rules bankAllowedForShop).
  /// Awash added 2026-11-20 (O95): sender "AWASH BANK", 2 real samples; Premium.
  static const List<String> capturableBanks = <String>[
    'telebirr',
    'cbe',
    'boa',
    'awash',
  ];
  static const Duration extensionStep = Duration(minutes: 5);
  static const int maxExtensions = 2;
  // firestore.rules: +5 is still accepted this long after expiry; the slot frees after it.
  static const Duration expiryGrace = Duration(minutes: 2);

  /// Request life end for [extensions] server-counted +5 taps (clamped 0..max).
  static DateTime expiryFor(DateTime createdAt, int extensions) =>
      createdAt.add(ttlDuration + extensionStep * extensions.clamp(0, maxExtensions));

  final String requestId;
  final String businessId;
  final String employeeId;
  final String ownerId;
  final int amountMinor;
  final String senderName; // Optional customer name hint (empty string if omitted)
  final String note; // Optional sanitized note (empty string if omitted)
  final String bank; // Task 6: bank the customer pays with ('' on old requests)
  final PaymentRequestStatus status;
  final DateTime createdAt;
  final int extensions; // server-counted [+5] taps, 0..maxExtensions
  final DateTime expiresAt;
  final String? matchedEventId;
  final DateTime? matchedAt;
  final DateTime? updatedAt;

  const PaymentRequest({
    required this.requestId,
    required this.businessId,
    required this.employeeId,
    required this.ownerId,
    required this.amountMinor,
    this.senderName = '',
    this.note = '',
    this.bank = '',
    this.status = PaymentRequestStatus.pending,
    required this.createdAt,
    this.extensions = 0,
    required this.expiresAt,
    this.matchedEventId,
    this.matchedAt,
    this.updatedAt,
  });

  /// Factory that computes [expiresAt] from [extensions] when omitted.
  factory PaymentRequest.create({
    required String requestId,
    required String businessId,
    required String employeeId,
    required String ownerId,
    required int amountMinor,
    String senderName = '',
    String note = '',
    String bank = '',
    PaymentRequestStatus status = PaymentRequestStatus.pending,
    required DateTime createdAt,
    int extensions = 0,
    DateTime? expiresAt,
    String? matchedEventId,
    DateTime? matchedAt,
    DateTime? updatedAt,
  }) {
    return PaymentRequest(
      requestId: requestId.trim(),
      businessId: businessId.trim(),
      employeeId: employeeId.trim(),
      ownerId: ownerId.trim(),
      amountMinor: amountMinor,
      senderName: senderName.trim(),
      note: note.trim(),
      bank: bank.trim(),
      status: status,
      createdAt: createdAt,
      extensions: extensions,
      expiresAt: expiresAt ?? expiryFor(createdAt, extensions),
      matchedEventId: matchedEventId,
      matchedAt: matchedAt,
      updatedAt: updatedAt,
    );
  }

  /// Display-only conversion to ETB. Never use for financial arithmetic.
  double get amountEtbDisplay => amountMinor / 100.0;

  /// Validates integer amount bounds (1,000 .. 5,000,000 minor units) and required IDs.
  bool get isValid =>
      requestId.isNotEmpty &&
      businessId.isNotEmpty &&
      employeeId.isNotEmpty &&
      ownerId.isNotEmpty &&
      amountMinor >= minAmountMinor &&
      amountMinor <= maxAmountMinor &&
      !expiresAt.isBefore(createdAt);

  /// Whether the request life (5 min + extensions) has elapsed relative to [now].
  bool isExpiredAt(DateTime now) {
    if (status == PaymentRequestStatus.expired) return true;
    return !now.isBefore(expiresAt);
  }

  /// Still held on the server (expiry + [expiryGrace]): +5 or cancel is
  /// still possible, so a reopened app must show it (Task 6 §3n).
  bool isHeldAt(DateTime now) =>
      status == PaymentRequestStatus.pending &&
      !now.isAfter(expiresAt.add(expiryGrace));

  /// Whether this request counts toward the employee's 3-active-request cap
  /// (`RUNTIME_DATA_POLICY.md` §8.7) and is eligible for matching at [now].
  bool isActiveAt(DateTime now) {
    return status == PaymentRequestStatus.pending && !isExpiredAt(now);
  }

  /// Whether this request can be matched with a payment event at [eventTime].
  /// Forward-only window: event must not precede [createdAt] and must not exceed [expiresAt].
  bool canMatchEventAt(DateTime eventTime) {
    if (status != PaymentRequestStatus.pending) return false;
    if (eventTime.isBefore(createdAt)) return false;
    if (eventTime.isAfter(expiresAt)) return false;
    return true;
  }

  Map<String, dynamic> toFirestoreMap() {
    return <String, dynamic>{
      'requestId': requestId,
      'businessId': businessId,
      'employeeId': employeeId,
      'ownerId': ownerId,
      'amountMinor': amountMinor,
      'senderName': senderName,
      'note': note,
      if (bank.isNotEmpty) 'bank': bank,
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
      if (extensions > 0) 'extensions': extensions,
      'expiresAt': Timestamp.fromDate(expiresAt),
      if (matchedEventId != null) 'matchedEventId': matchedEventId,
      if (matchedAt != null) 'matchedAt': Timestamp.fromDate(matchedAt!),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
    };
  }

  /// Debug-only parse diagnostic: fixed reason code, never document data.
  static void _logReject(String reason) {
    if (kDebugMode) debugPrint('[PaymentRequest] rejected: $reason');
  }

  static PaymentRequest? fromFirestoreMap(
    String docId,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return null;
    try {
      final rawAmount = data['amountMinor'];
      if (rawAmount is! int) {
        _logReject('invalid_amount_type');
        return null;
      }

      final createdAt = _readDateTime(data['createdAt']);
      if (createdAt == null) {
        _logReject('missing_created_at');
        return null;
      }

      // Life comes only from the server-counted extensions (rules check the
      // same formula); a stored expiresAt is never trusted.
      final rawExtensions = data['extensions'];
      final extensions = rawExtensions is int
          ? rawExtensions.clamp(0, maxExtensions)
          : 0;
      final expiresAt = expiryFor(createdAt, extensions);

      final req = PaymentRequest(
        requestId: (data['requestId'] as String?)?.trim().isNotEmpty == true
            ? (data['requestId'] as String).trim()
            : docId.trim(),
        businessId: (data['businessId'] as String?)?.trim() ?? '',
        employeeId: (data['employeeId'] as String?)?.trim() ?? '',
        ownerId: (data['ownerId'] as String?)?.trim() ?? '',
        amountMinor: rawAmount,
        senderName: (data['senderName'] as String?)?.trim() ?? '',
        note: (data['note'] as String?)?.trim() ?? '',
        bank: (data['bank'] as String?)?.trim() ?? '',
        status: PaymentRequestStatus.fromString(data['status'] as String?),
        createdAt: createdAt,
        extensions: extensions,
        expiresAt: expiresAt,
        matchedEventId: data['matchedEventId'] as String?,
        matchedAt: _readDateTime(data['matchedAt']),
        updatedAt: _readDateTime(data['updatedAt']),
      );

      if (!req.isValid) {
        _logReject('invalid_model');
        return null;
      }
      return req;
    } catch (_) {
      _logReject('parse_exception');
      return null;
    }
  }

  static PaymentRequest? fromFirestoreDoc(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    if (!snap.exists) return null;
    return fromFirestoreMap(snap.id, snap.data());
  }

  static DateTime? _readDateTime( Object? raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return null;
  }
}
