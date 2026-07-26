enum PendingPaymentStatus { waiting, expired, confirmed }

/// PayBirr - Pending Payment Model
/// Firebase ሲገባ Firestore document ጋር mirror የሚያደርግ ውሂብ
class PendingPayment {
  final String id;
  final double amount;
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
    required this.amount,
    required this.note,
    required this.queueNumber,
    required this.createdAt,
    required this.expiresAt,
    required this.cashierId,
    required this.cashierName,
    this.status = PendingPaymentStatus.waiting,
  });

  Duration get remaining {
    final diff = expiresAt.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
