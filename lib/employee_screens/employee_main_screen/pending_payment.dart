import '../../models/payment_request.dart';

/// waiting          → request is live; timer shows time left to [expiresAt]
/// awaitingDecision → life ran out; [+5 ደቂቃ ጨምር]/[ጥያቄውን ሰርዝ] dialog is open
/// cancelled        → employee chose cancel; terminal, never revived
/// (Owner 2026-10-25, Task 6 §3m: the silent "keep waiting" state was removed.)
enum PendingPaymentStatus { waiting, awaitingDecision, expired, confirmed, cancelled }

/// Why a card says "call the owner" (owner 2026-11-01: the reason is shown).
enum VerificationFailReason { triesUsed, locked, ownerReview }

/// Owner 2026-11-02 (phone test): where an open card goes in the queue —
/// newest request first (a new one is always in front), never behind a final
/// (past) card. Numbers never change, so a removed card renumbers nothing.
int activeInsertIndex(List<PendingPayment> queue, PendingPayment p) {
  var i = 0;
  while (i < queue.length && !queue[i].isPast && queue[i].queueNumber > p.queueNumber) {
    i++;
  }
  return i;
}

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
  VerificationFailReason failReason = VerificationFailReason.triesUsed;

  /// Owner 2026-11-01 (§7l): the last reminder was closed with [ዝጋ] (no +5
  /// left). NOT a cancel: the server request stays until expiry + grace, so a
  /// payment made in time can still be verified; the card says "time is
  /// over, not verified" and leaves 5 minutes later.
  DateTime? timeUpAt;

  /// Owner 2026-11-01 (§7n, D3): when the card became final (confirmed,
  /// failed, or time over with nothing left to verify). Final cards move
  /// behind the open ones, dimmed, and leave after 10 min (confirmed) or
  /// 15 min (others) or on ✕ — screen only, never a server call.
  DateTime? pastSince;
  bool get isPast => pastSince != null;

  /// How long a final card stays (D3).
  Duration get pastStay =>
      status == PendingPaymentStatus.confirmed ? const Duration(minutes: 10) : const Duration(minutes: 15);

  /// Owner 2026-10-30: the employee cancelled it but the server did not get
  /// the cancel yet (offline). Shown as "⏳ cancelling" until the server has
  /// it (or nothing can match it any more); no timer, no +5, no dialog.
  bool cancelPendingOffline = false;

  /// Owner 2026-10-31: ✕ / [ጥያቄውን ሰርዝ] pressed; the card stays as
  /// "⏳ cancelling…" (Undo still possible for 2 s) until the server has it.
  /// Like [cancelPendingOffline]: no timer, no +5, no dialog, no slot.
  bool cancelRequested = false;

  bool get _stopped => verificationFailed || cancelPendingOffline || cancelRequested;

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
      timeUpAt == null &&
      !now.isBefore(expiresAt);

  /// Past the server's +5 grace: nothing can revive it any more.
  bool isExpiredAt(DateTime now) =>
      now.isAfter(expiresAt.add(PaymentRequest.expiryGrace));

  /// +5 is offered while the request is open and below the server cap.
  bool get canExtend =>
      (status == PendingPaymentStatus.waiting ||
          status == PendingPaymentStatus.awaitingDecision) &&
      !_stopped &&
      timeUpAt == null &&
      _extensions < PaymentRequest.maxExtensions;

  /// Card shows "⚠️ time is over, not verified" (closed reminder or expired).
  bool get isTimeUp => timeUpAt != null || status == PendingPaymentStatus.expired;

  /// When a time-up card leaves the screen: 5 min after it was closed (never
  /// before the server request ended — a late payment can still be checked).
  DateTime timeUpCardUntil(Duration stay) {
    final from = timeUpAt ?? expiresAt;
    final end = from.add(stay);
    final serverEnd = expiresAt.add(PaymentRequest.expiryGrace);
    return end.isBefore(serverEnd) ? serverEnd : end;
  }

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
  bool markVerificationFailed(
    DateTime now, [
    VerificationFailReason reason = VerificationFailReason.triesUsed,
  ]) {
    if (verificationFailed ||
        (status != PendingPaymentStatus.waiting &&
            status != PendingPaymentStatus.awaitingDecision)) {
      return false;
    }
    verificationFailedAt = now;
    failReason = reason;
    status = PendingPaymentStatus.waiting;
    return true;
  }

  /// [ጥያቄውን ሰርዝ]: terminal. A cancelled request never returns to any active state.
  void cancelByEmployee() {
    if (status == PendingPaymentStatus.confirmed) return;
    status = PendingPaymentStatus.cancelled;
  }
}
