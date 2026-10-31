import '../../models/payment_request.dart';

/// waiting          → request is live; timer shows time left to [expiresAt]
/// awaitingDecision → life ran out; [+5 ደቂቃ ጨምር]/[ጥያቄውን ሰርዝ] dialog is open
/// cancelled        → employee chose cancel; terminal, never revived
/// (Owner 2026-10-25, Task 6 §3m: the silent "keep waiting" state was removed.)
enum PendingPaymentStatus { waiting, awaitingDecision, expired, confirmed, cancelled }

/// PayBirr - Pending Payment Model
/// Firebase ሲገባ Firestore document ጋር mirror የሚያደርግ ውሂብ
///
/// One clock (owner decision 2026-10-25): [expiresAt] = [createdAt] + 5 min,
/// +5 per server-confirmed extension, at most [PaymentRequest.maxExtensions].
/// Matching uses the same window on the owner's phone (PaymentMatcher.kt).
class PendingPayment {
  final String id;
  // O52: shop whose paymentRequests/{id} holds this request ('' = local only).
  final String businessId;
  final int amountMinor; // Rule 1: integer minor units (cents)
  final String note;
  final String bank; // Task 6: chosen bank ('' on requests from before Task 6)
  final int queueNumber;
  final DateTime createdAt;
  int _extensions;
  PendingPaymentStatus status;

  /// Owner 2026-10-29: set when this request can no longer be verified here
  /// (both 4-digit tries wrong, locked today, or owner review). Terminal:
  /// no timer, no +5, no dialog; the server request is cancelled.
  DateTime? verificationFailedAt;
  bool get verificationFailed => verificationFailedAt != null;

  /// Owner 2026-10-30: the employee cancelled it but the server did not get
  /// the cancel yet (offline). Shown as "⏳ cancelling" until the server has
  /// it (or nothing can match it any more); no timer, no +5, no dialog.
  bool cancelPendingOffline = false;

  bool get _stopped => verificationFailed || cancelPendingOffline;

  // Owner Dashboard ላይ የትኛው ሰራተኛ እንደሰራ ለማሳየት (background only)
  final String cashierId;
  final String cashierName;

  PendingPayment({
    required this.id,
    this.businessId = '',
    double? amount,
    int? amountMinor,
    required this.note,
    this.bank = '',
    required this.queueNumber,
    required this.createdAt,
    int extensions = 0,
    required this.cashierId,
    required this.cashierName,
    this.status = PendingPaymentStatus.waiting,
  }) : amountMinor = amountMinor ?? ((amount ?? 0.0) * 100).round(),
       _extensions = extensions.clamp(0, PaymentRequest.maxExtensions);

  /// Display-only ETB conversion (Rule 1: never use double for money math).
  double get amount => amountMinor / 100.0;

  int get extensions => _extensions;

  DateTime get expiresAt => PaymentRequest.expiryFor(createdAt, _extensions);

  /// Time left of the request life (what the employee sees).
  Duration get remaining => remainingAt(DateTime.now());
  Duration remainingAt(DateTime now) {
    final diff = expiresAt.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Dialog moment: the 5 (or 10/15) minutes are over.
  bool isLifeOverAt(DateTime now) =>
      status == PendingPaymentStatus.waiting &&
      !_stopped &&
      !now.isBefore(expiresAt);

  /// Past the server's +5 grace: nothing can revive it any more.
  bool isExpiredAt(DateTime now) =>
      now.isAfter(expiresAt.add(PaymentRequest.expiryGrace));

  /// +5 is offered while the request is open and below the server cap.
  bool get canExtend =>
      (status == PendingPaymentStatus.waiting ||
          status == PendingPaymentStatus.awaitingDecision) &&
      !_stopped &&
      _extensions < PaymentRequest.maxExtensions;

  /// Applies the count the SERVER accepted (never a local guess). The reply
  /// may land after the local timer marked it expired; the server is right.
  /// Cancelled/confirmed stay as they are.
  void applyServerExtensions(int serverExtensions) {
    if (status == PendingPaymentStatus.cancelled ||
        status == PendingPaymentStatus.confirmed ||
        _stopped) {
      return;
    }
    _extensions = serverExtensions.clamp(0, PaymentRequest.maxExtensions);
    status = PendingPaymentStatus.waiting;
  }

  /// Counts against the 3-active-requests cap (RDP §8.7). Held until the
  /// server frees the slot (expiry + grace), so the phone never over-counts.
  bool holdsActiveSlotAt(DateTime now) =>
      (status == PendingPaymentStatus.waiting ||
          status == PendingPaymentStatus.awaitingDecision) &&
      !_stopped &&
      !isExpiredAt(now);

  /// Only an open, unconfirmed request can fail; true when it changed now.
  bool markVerificationFailed(DateTime now) {
    if (verificationFailed ||
        (status != PendingPaymentStatus.waiting &&
            status != PendingPaymentStatus.awaitingDecision)) {
      return false;
    }
    verificationFailedAt = now;
    status = PendingPaymentStatus.waiting;
    return true;
  }

  /// [ጥያቄውን ሰርዝ]: terminal. A cancelled request never returns to any active state.
  void cancelByEmployee() {
    if (status == PendingPaymentStatus.confirmed) return;
    status = PendingPaymentStatus.cancelled;
  }
}
