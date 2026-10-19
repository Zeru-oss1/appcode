import '../../models/payment_request.dart';

/// waiting          → on-screen wait timer is running (+5 allowed)
/// awaitingDecision → wait timer ran out; [እሺ]/[ይቅር] dialog is open
/// waitingSilently  → employee chose [እሺ]; keeps its slot until [expiresAt]
/// cancelled        → employee chose [ይቅር]; terminal, never revived
enum PendingPaymentStatus {
  waiting,
  awaitingDecision,
  waitingSilently,
  expired,
  confirmed,
  cancelled,
}

/// PayBirr - Pending Payment Model
/// Firebase ሲገባ Firestore document ጋር mirror የሚያደርግ ውሂብ
///
/// Two clocks (owner decision 2026-10-16, MASTER_GUIDE §5.5.2):
/// - [expiresAt]: the request's real 30-minute life from [createdAt]. Never extended.
/// - [waitUntil]: the 5-minute on-screen wait, +5 per tap, capped at [expiresAt].
class PendingPayment {
  static const Duration initialWaitWindow = Duration(minutes: 5);
  static const Duration waitExtensionStep = Duration(minutes: 5);

  final String id;
  // O52: shop whose paymentRequests/{id} holds this request ('' = local only).
  final String businessId;
  final int amountMinor; // Rule 1: integer minor units (cents)
  final String note;
  final int queueNumber;
  final DateTime createdAt;
  final DateTime expiresAt;
  DateTime _waitUntil;
  PendingPaymentStatus status;

  // Owner Dashboard ላይ የትኛው ሰራተኛ እንደሰራ ለማሳየት (background only)
  final String cashierId;
  final String cashierName;

  PendingPayment._({
    required this.id,
    required this.businessId,
    required this.amountMinor,
    required this.note,
    required this.queueNumber,
    required this.createdAt,
    required this.expiresAt,
    required this.cashierId,
    required this.cashierName,
    required this.status,
    required Duration initialWait,
  }) : _waitUntil = _minDate(createdAt.add(initialWait), expiresAt);

  factory PendingPayment({
    required String id,
    String businessId = '',
    double? amount,
    int? amountMinor,
    required String note,
    required int queueNumber,
    required DateTime createdAt,
    DateTime? expiresAt,
    required String cashierId,
    required String cashierName,
    PendingPaymentStatus status = PendingPaymentStatus.waiting,
    Duration initialWait = initialWaitWindow,
  }) {
    return PendingPayment._(
      id: id,
      businessId: businessId,
      amountMinor: amountMinor ?? ((amount ?? 0.0) * 100).round(),
      note: note,
      queueNumber: queueNumber,
      createdAt: createdAt,
      expiresAt: expiresAt ?? createdAt.add(PaymentRequest.ttlDuration),
      cashierId: cashierId,
      cashierName: cashierName,
      status: status,
      initialWait: initialWait,
    );
  }

  static DateTime _minDate(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  /// Display-only ETB conversion (Rule 1: never use double for money math).
  double get amount => amountMinor / 100.0;

  DateTime get waitUntil => _waitUntil;

  /// Time left on the 30-minute request life.
  Duration get remaining => remainingAt(DateTime.now());
  Duration remainingAt(DateTime now) {
    final diff = expiresAt.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Time left on the on-screen wait timer (what the employee sees).
  Duration get waitRemaining => waitRemainingAt(DateTime.now());
  Duration waitRemainingAt(DateTime now) {
    final diff = _waitUntil.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get isExpired => isExpiredAt(DateTime.now());
  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);

  bool isWaitWindowOverAt(DateTime now) =>
      status == PendingPaymentStatus.waiting && !now.isBefore(_waitUntil);

  /// +5 is allowed only while the visible timer runs and only if the
  /// extended wait still fits inside the 30-minute request life.
  bool get canExtendWait =>
      status == PendingPaymentStatus.waiting &&
      !_waitUntil.add(waitExtensionStep).isAfter(expiresAt);

  bool extendWait() {
    if (!canExtendWait) return false;
    _waitUntil = _waitUntil.add(waitExtensionStep);
    return true;
  }

  /// Counts against the 3-active-requests cap (RDP §8.7).
  bool holdsActiveSlotAt(DateTime now) =>
      (status == PendingPaymentStatus.waiting ||
          status == PendingPaymentStatus.awaitingDecision ||
          status == PendingPaymentStatus.waitingSilently) &&
      !isExpiredAt(now);

  /// [እሺ]: keep waiting quietly until [expiresAt].
  bool continueSilently() {
    if (status != PendingPaymentStatus.awaitingDecision) return false;
    status = PendingPaymentStatus.waitingSilently;
    return true;
  }

  /// [ይቅር]: terminal. A cancelled request never returns to any active state.
  void cancelByEmployee() {
    if (status == PendingPaymentStatus.confirmed) return;
    status = PendingPaymentStatus.cancelled;
  }
}
