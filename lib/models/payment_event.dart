import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Authoritative payment event model (`MASTER_GUIDE.md` §5.5.1, `RUNTIME_DATA_POLICY.md` §3.2, §6.1).
///
/// Rules enforced:
/// - Rule 1: [amountMinor] is integer minor units (cents). `double` is display-only.
/// - Rule 9 / RDP-19 / RDP-20: `localRawPayload`, owner `balanceMinor`, and unmasked accounts
///   NEVER serialize to Firestore or employee-safe projections.
/// - Rule 18 & 19 / RDP-22: Firestore document path is `businesses/{businessId}/paymentEvents/{referenceId}`
///   where document ID == [eventId] == [referenceId].
/// - Rule 22 / RDP-60: Only the owner creates PaymentEvents.
class PaymentEvent {
  static const int minAmountMinor = 1000; // 10.00 ETB (Rule 25)
  static const int maxAmountMinor = 5000000; // 50,000.00 ETB (Rule 25 / D7)

  /// Deterministic bank/fallback reference ID. Always equals the Firestore document ID (Rule 19).
  final String eventId;
  final String referenceId;
  final String businessId;
  final String? ownerId;
  final String provider; // e.g. 'telebirr', 'cbe'
  final int amountMinor;
  final String senderName;
  final String? senderAccountMasked; // Only bank-masked format (contains '*'), local/owner-safe
  final DateTime sourceEventTime;
  final DateTime? notificationReceivedAt;
  final DateTime createdAt;
  final bool isClaimed;
  final String? claimedByRequestId;
  final String? claimedByEmployeeId;
  final DateTime? claimedAt;
  final String syncStatus; // 'pending' | 'processing' | 'synced' | 'failed' | 'dead_letter' | 'local_only_over_limit'

  const PaymentEvent({
    required this.eventId,
    required this.referenceId,
    required this.businessId,
    this.ownerId,
    required this.provider,
    required this.amountMinor,
    required this.senderName,
    this.senderAccountMasked,
    required this.sourceEventTime,
    this.notificationReceivedAt,
    required this.createdAt,
    this.isClaimed = false,
    this.claimedByRequestId,
    this.claimedByEmployeeId,
    this.claimedAt,
    this.syncStatus = 'pending',
  });

  /// Display-only conversion to ETB. Never use for financial arithmetic.
  double get amountEtbDisplay => amountMinor / 100.0;

  /// Validates required identity, Rule 19 idempotency (`eventId == referenceId`),
  /// and Rule 25 retail bounds (1,000 .. 5,000,000 minor units).
  bool get isValid =>
      eventId.isNotEmpty &&
      referenceId.isNotEmpty &&
      eventId == referenceId &&
      businessId.isNotEmpty &&
      provider.isNotEmpty &&
      senderName.trim().isNotEmpty &&
      amountMinor >= minAmountMinor &&
      amountMinor <= maxAmountMinor;

  /// Serializes ONLY privacy-safe, `firestore.rules`-compliant fields for
  /// `businesses/{businessId}/paymentEvents/{eventId}`.
  ///
  /// Never includes `localRawPayload`, owner balance, or unmasked account numbers (RDP-19, RDP-20).
  Map<String, dynamic> toFirestoreCreateMap() {
    return <String, dynamic>{
      'eventId': eventId,
      'referenceId': referenceId,
      'businessId': businessId,
      if (ownerId != null && ownerId!.isNotEmpty) 'ownerId': ownerId,
      'provider': provider,
      'providerId': provider,
      'amountMinor': amountMinor,
      'senderName': senderName,
      'sourceEventTime': Timestamp.fromDate(sourceEventTime),
      'createdAt': Timestamp.fromDate(createdAt),
      'isClaimed': isClaimed,
      if (claimedByRequestId != null) 'claimedByRequestId': claimedByRequestId,
      if (claimedByEmployeeId != null)
        'claimedByEmployeeId': claimedByEmployeeId,
      if (claimedAt != null) 'claimedAt': Timestamp.fromDate(claimedAt!),
    };
  }

  /// Employee-safe projection (RDP-63, RDP-64): strips any owner-only metadata.
  Map<String, dynamic> toEmployeeSafeMap() {
    return <String, dynamic>{
      'eventId': eventId,
      'referenceId': referenceId,
      'businessId': businessId,
      'provider': provider,
      'amountMinor': amountMinor,
      'senderName': senderName,
      'sourceEventTime': Timestamp.fromDate(sourceEventTime),
      'createdAt': Timestamp.fromDate(createdAt),
      'isClaimed': isClaimed,
      if (claimedByRequestId != null) 'claimedByRequestId': claimedByRequestId,
    };
  }

  /// Debug-only parse diagnostic: fixed reason code, never document data.
  static void _logReject(String reason) {
    if (kDebugMode) debugPrint('[PaymentEvent] rejected: $reason');
  }

  static PaymentEvent? fromFirestoreMap(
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

      final eventId =
          (data['eventId'] as String?)?.trim().isNotEmpty == true
              ? (data['eventId'] as String).trim()
              : docId.trim();
      final referenceId =
          (data['referenceId'] as String?)?.trim().isNotEmpty == true
              ? (data['referenceId'] as String).trim()
              : eventId;

      // Enforce Rule 19 idempotency: docId and eventId must match
      if (docId.trim().isNotEmpty && eventId != docId.trim()) {
        _logReject('event_id_mismatch');
        return null;
      }

      final provider = ((data['provider'] as String?) ??
              (data['providerId'] as String?) ??
              '')
          .trim()
          .toLowerCase();
      final senderName = (data['senderName'] as String?)?.trim() ?? '';
      final businessId = (data['businessId'] as String?)?.trim() ?? '';

      final createdAt = _readDateTime(data['createdAt']);
      final sourceEventTime =
          _readDateTime(data['sourceEventTime']) ?? createdAt;
      if (createdAt == null || sourceEventTime == null) {
        _logReject('missing_created_at');
        return null;
      }

      final rawMasked = (data['senderAccount'] as String?)?.trim();
      final safeMasked =
          (rawMasked != null && rawMasked.contains('*')) ? rawMasked : null;

      final event = PaymentEvent(
        eventId: eventId,
        referenceId: referenceId,
        businessId: businessId,
        ownerId: (data['ownerId'] as String?)?.trim(),
        provider: provider,
        amountMinor: rawAmount,
        senderName: senderName,
        senderAccountMasked: safeMasked,
        sourceEventTime: sourceEventTime,
        notificationReceivedAt: _readDateTime(data['notificationReceivedAt']),
        createdAt: createdAt,
        isClaimed: data['isClaimed'] == true,
        claimedByRequestId: data['claimedByRequestId'] as String?,
        claimedByEmployeeId: data['claimedByEmployeeId'] as String?,
        claimedAt: _readDateTime(data['claimedAt']),
        syncStatus: (data['syncStatus'] as String?) ?? 'synced',
      );

      if (!event.isValid) {
        _logReject('invalid_model');
        return null;
      }
      return event;
    } catch (_) {
      _logReject('parse_exception');
      return null;
    }
  }

  static PaymentEvent? fromFirestoreDoc(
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
