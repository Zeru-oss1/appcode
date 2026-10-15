import '../../models/payment_request.dart';

enum PendingPaymentStatus { waiting, expired, confirmed }

/// PayBirr - Pending Payment Model
/// Firebase ሲገባ Firestore document ጋር mirror የሚያደርግ ውሂብ
class PendingPayment {
  final String id;
  final int amountMinor; // Rule 1: integer minor units (cents)
  final String note;
  final int queueNumber;
  final DateTime createdAt;
  final DateTime expiresAt;
  PendingPaymentStatus status;

  // Owner Dashboard ላይ የትኛው ሰራተኛ እንደሰራ ለማሳየት (background only)
  final String cashierId;
  final String cashierName;

  PendingPayment({
    required this.id,
    double? amount,
    int? amountMinor,
    required this.note,
    required this.queueNumber,
    required this.createdAt,
    DateTime? expiresAt,
    required this.cashierId,
    required this.cashierName,
    this.status = PendingPaymentStatus.waiting,
  }) : amountMinor = amountMinor ?? ((amount ?? 0.0) * 100).round(),
       expiresAt = expiresAt ?? createdAt.add(PaymentRequest.ttlDuration);

  /// Display-only ETB conversion (Rule 1: never use double for money math).
  double get amount => amountMinor / 100.0;

  Duration get remaining {
    final diff = expiresAt.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
