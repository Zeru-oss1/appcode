import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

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
/// - Rule 11: 30-minute TTL ([ttlDuration]) from [createdAt], separate from 7/14-day PaymentEvent retention.
/// - Rule 18: Scoped to `businesses/{businessId}/paymentRequests/{requestId}`.
class PaymentRequest {
  static const int minAmountMinor = 1000; // 10.00 ETB
  static const int maxAmountMinor = 5000000; // 50,000.00 ETB
  static const Duration ttlDuration = Duration(minutes: 30);

  final String requestId;
  final String businessId;
  final String employeeId;
  final String ownerId;
  final int amountMinor;
  final String senderName; // Optional customer name hint (empty string if omitted)
  final String note; // Optional sanitized note (empty string if omitted)
  final PaymentRequestStatus status;
  final DateTime createdAt;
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
    this.status = PaymentRequestStatus.pending,
    required this.createdAt,
    required this.expiresAt,
    this.matchedEventId,
    this.matchedAt,
    this.updatedAt,
  });

  /// Factory that computes [expiresAt] as `createdAt + 30 minutes` when omitted.
  factory PaymentRequest.create({
    required String requestId,
    required String businessId,
    required String employeeId,
    required String ownerId,
    required int amountMinor,
    String senderName = '',
    String note = '',
    PaymentRequestStatus status = PaymentRequestStatus.pending,
    required DateTime createdAt,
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
      status: status,
      createdAt: createdAt,
      expiresAt: expiresAt ?? createdAt.add(ttlDuration),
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

  /// Whether the 30-minute request window has elapsed relative to [now].
  bool isExpiredAt(DateTime now) {
    if (status == PaymentRequestStatus.expired) return true;
    return !now.isBefore(expiresAt);
  }

  /// Whether this request counts toward the employee's 3-active-request cap
  /// (`RUNTIME_DATA_POLICY.md` §8.7) and is eligible for matching at [now].
  bool isActiveAt(DateTime now) {
    return status == PaymentRequestStatus.pending && !isExpiredAt(now);
  }

  /// Whether this request can be matched with a payment event at [eventTime].
  /// Forward-only 30-minute window: event must not precede [createdAt] and must not exceed [expiresAt].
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
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      if (matchedEventId != null) 'matchedEventId': matchedEventId,
      if (matchedAt != null) 'matchedAt': Timestamp.fromDate(matchedAt!),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
    };
  }

  static PaymentRequest? fromFirestoreMap(
    String docId,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return null;
    try {
      final rawAmount = data['amountMinor'];
      if (rawAmount is! int) return null;

      final createdAt = _readDateTime(data['createdAt']);
      if (createdAt == null) return null;

      final expiresAt =
          _readDateTime(data['expiresAt']) ?? createdAt.add(ttlDuration);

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
        status: PaymentRequestStatus.fromString(data['status'] as String?),
        createdAt: createdAt,
        expiresAt: expiresAt,
        matchedEventId: data['matchedEventId'] as String?,
        matchedAt: _readDateTime(data['matchedAt']),
        updatedAt: _readDateTime(data['updatedAt']),
      );

      return req.isValid ? req : null;
    } catch (e) {
      debugPrint('[PaymentRequest] parse failed: ${e.runtimeType}');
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
