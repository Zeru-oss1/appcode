import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Status of a payment claim (`MASTER_GUIDE.md` §5.5.1, §5.5.3, §5.5.4).
///
/// "MATCH != PAYMENT CONFIRMED": a claim transitions from [pendingVerification]
/// to [approved] or [rejected] after human verification / conflict checks.
enum ClaimStatus {
  pendingVerification,
  approved,
  rejected,
  conflict;

  String get value => name;

  static ClaimStatus fromString(String? raw) {
    switch (raw?.trim()) {
      case 'pendingVerification':
      case 'pending_verification':
      case 'pending':
        return ClaimStatus.pendingVerification;
      case 'approved':
      case 'confirmed':
        return ClaimStatus.approved;
      case 'rejected':
        return ClaimStatus.rejected;
      case 'conflict':
        return ClaimStatus.conflict;
      default:
        return ClaimStatus.rejected; // Fail closed on unknown claim status
    }
  }
}

/// Exclusive binding between an employee [PaymentRequest] and an owner [PaymentEvent].
///
/// Rules enforced:
/// - Rule 1: [amountMinor] is integer minor units.
/// - Rule 18: Scoped to `businesses/{businessId}`.
/// - Rule 23: First-claim-wins concurrency safety; deterministic ID or reference binding.
class Claim {
  final String claimId;
  final String businessId;
  final String requestId;
  final String eventId; // Equals PaymentEvent.referenceId
  final String employeeId;
  final String ownerId;
  final int amountMinor;
  final double confidence; // 0.0 .. 1.0 matching confidence score
  final ClaimStatus status;
  final DateTime createdAt;
  final DateTime? verifiedAt;

  const Claim({
    required this.claimId,
    required this.businessId,
    required this.requestId,
    required this.eventId,
    required this.employeeId,
    required this.ownerId,
    required this.amountMinor,
    required this.confidence,
    this.status = ClaimStatus.pendingVerification,
    required this.createdAt,
    this.verifiedAt,
  });

  /// Deterministic claim ID from [eventId] so two competing claims on the same
  /// payment event target the same identity (`Rule 3` / `Rule 23` first-claim-wins).
  static String deterministicIdForEvent(String eventId) =>
      'CLAIM_${eventId.trim()}';

  bool get isValid =>
      claimId.isNotEmpty &&
      businessId.isNotEmpty &&
      requestId.isNotEmpty &&
      eventId.isNotEmpty &&
      employeeId.isNotEmpty &&
      ownerId.isNotEmpty &&
      amountMinor >= 1000 &&
      amountMinor <= 5000000 &&
      confidence >= 0.0 &&
      confidence <= 1.0;

  Map<String, dynamic> toFirestoreMap() {
    return <String, dynamic>{
      'claimId': claimId,
      'businessId': businessId,
      'requestId': requestId,
      'eventId': eventId,
      'employeeId': employeeId,
      'ownerId': ownerId,
      'amountMinor': amountMinor,
      'confidence': confidence,
      'status': status.value,
      'createdAt': Timestamp.fromDate(createdAt),
      if (verifiedAt != null) 'verifiedAt': Timestamp.fromDate(verifiedAt!),
    };
  }

  /// Debug-only parse diagnostic: fixed reason code, never document data.
  static void _logReject(String reason) {
    if (kDebugMode) debugPrint('[Claim] rejected: $reason');
  }

  static Claim? fromFirestoreMap(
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

      final rawConfidence = data['confidence'];
      final confidence =
          rawConfidence is num ? rawConfidence.toDouble() : 0.0;

      final createdAt = _readDateTime(data['createdAt']);
      if (createdAt == null) {
        _logReject('missing_created_at');
        return null;
      }

      final claim = Claim(
        claimId: (data['claimId'] as String?)?.trim().isNotEmpty == true
            ? (data['claimId'] as String).trim()
            : docId.trim(),
        businessId: (data['businessId'] as String?)?.trim() ?? '',
        requestId: (data['requestId'] as String?)?.trim() ?? '',
        eventId: (data['eventId'] as String?)?.trim() ?? '',
        employeeId: (data['employeeId'] as String?)?.trim() ?? '',
        ownerId: (data['ownerId'] as String?)?.trim() ?? '',
        amountMinor: rawAmount,
        confidence: confidence,
        status: ClaimStatus.fromString(data['status'] as String?),
        createdAt: createdAt,
        verifiedAt: _readDateTime(data['verifiedAt']),
      );

      if (!claim.isValid) {
        _logReject('invalid_model');
        return null;
      }
      return claim;
    } catch (_) {
      _logReject('parse_exception');
      return null;
    }
  }

  static Claim? fromFirestoreDoc(
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    if (!snap.exists) return null;
    return fromFirestoreMap(snap.id, snap.data());
  }

  static DateTime? _readDateTime(Object? raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    return null;
  }
}
