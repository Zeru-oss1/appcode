import 'package:cloud_firestore/cloud_firestore.dart';

/// Task 6 part B2-2 — `businesses/{b}/offers/{offerId}` as an employee may read
/// it (STEP4-TASK6.md §3r). Never holds digits: the code lives in owner-only
/// `offerSecrets` and only firestore.rules compare it with an entry.
enum OfferMode { oneTap, lastFour }

enum OfferCodeKind {
  /// Last 4 digits of the payer's phone / account.
  phone(4),

  /// Last 2 letters/digits of the transaction reference (no payer number).
  reference(2);

  const OfferCodeKind(this.length);
  final int length;
}

enum OfferStatus { open, claimed, ownerReview, unknown }

class Offer {
  const Offer({
    required this.id,
    required this.amountMinor,
    required this.bank,
    required this.paidAt,
    required this.mode,
    required this.codeKind,
    required this.candidateRequestIds,
    required this.status,
    this.payerName,
    this.claimedRequestId,
    this.claimedBy,
    this.reviewReason,
    this.showNames = false,
    this.sameCode = false,
    this.sameCodeKey,
    this.createdAt,
  });

  /// ONE_TAP [❌ የእኔ አይደለም] (firestore.rules: only the employee's own reject).
  static const String reasonNotMine = 'not_mine';

  /// = `PaymentMatcher.ONE_TAP_BELOW_AMOUNT_MINOR` (Kotlin) and firestore.rules,
  /// must stay equal. ONE_TAP only BELOW it: 300 ብር itself needs the code
  /// (owner 2026-11-01, was 500).
  static const int oneTapBelowAmountMinor = 30000;

  /// Owner 2026-11-01 (§7n): an open offer can be verified this long after it
  /// was published, even when its request's own time is over (= Kotlin
  /// OfferPlanner.VERIFY_WINDOW_MS and firestore.rules verifyWindowOpen).
  static const Duration verifyWindow = Duration(minutes: 10);

  final String id;
  final int amountMinor; // Rule 1: integer minor units
  final String bank;
  final DateTime? paidAt;
  final OfferMode mode;
  final OfferCodeKind codeKind;
  final List<String> candidateRequestIds;
  final OfferStatus status;

  /// Only on an open ONE_TAP offer (§3j); removed by Q3 or ❌.
  final String? payerName;
  final String? claimedRequestId;
  final String? claimedBy;

  /// Why an offer is in owner review: equal_code / ambiguous / not_mine.
  final String? reviewReason;

  /// Owner 2026-10-31: 2+ similar open payments for one request → the
  /// payer's first name (offerHints) may be read; never otherwise.
  final bool showNames;

  /// Owner 2026-11-01: another open payment for the same request has the
  /// same last 4 digits — the digits alone cannot tell them apart.
  final bool sameCode;

  /// One id per group of equal digits (§7n): warn only when 2+ open offers in
  /// the list share it. Null on offers flagged by an older owner app.
  final String? sameCodeKey;

  /// Server time the owner phone published it (orders the list; proves the
  /// 10-offer list is complete for a request created before the oldest).
  final DateTime? createdAt;

  /// End of its own verify window (published + 10 min); paidAt if the
  /// publish time is unknown (earlier = safer). Null when both are unknown.
  DateTime? get verifyEndsAt => (createdAt ?? paidAt)?.add(verifyWindow);

  bool get isOpen => status == OfferStatus.open;

  bool namesRequest(String requestId) =>
      candidateRequestIds.contains(requestId);

  /// Null when a field is missing or malformed: such an offer is never shown
  /// as claimable (fail closed).
  static Offer? fromMap(String id, Map<String, dynamic>? data) {
    if (data == null) return null;
    final amount = data['amountMinor'];
    final bank = data['bank'];
    final ids = data['candidateRequestIds'];
    if (amount is! int || bank is! String || ids is! List) return null;
    final OfferMode mode;
    switch (data['mode']) {
      case 'one_tap':
        mode = OfferMode.oneTap;
      case 'last_four':
        mode = OfferMode.lastFour;
      default:
        return null;
    }
    final OfferCodeKind kind;
    switch (data['codeKind']) {
      case 'phone':
        kind = OfferCodeKind.phone;
      case 'reference':
        kind = OfferCodeKind.reference;
      default:
        return null;
    }
    final OfferStatus status;
    switch (data['status']) {
      case 'open':
        status = OfferStatus.open;
      case 'claimed':
        status = OfferStatus.claimed;
      case 'owner_review':
        status = OfferStatus.ownerReview;
      default:
        status = OfferStatus.unknown;
    }
    final paidAt = data['paidAt'];
    final name = data['payerName'];
    final claimedRequestId = data['claimedRequestId'];
    final claimedBy = data['claimedBy'];
    final reviewReason = data['reviewReason'];
    return Offer(
      id: id,
      amountMinor: amount,
      bank: bank,
      paidAt: paidAt is Timestamp ? paidAt.toDate() : null,
      mode: mode,
      codeKind: kind,
      candidateRequestIds: ids.whereType<String>().toList(growable: false),
      status: status,
      payerName: name is String && name.trim().isNotEmpty ? name.trim() : null,
      claimedRequestId: claimedRequestId is String ? claimedRequestId : null,
      claimedBy: claimedBy is String ? claimedBy : null,
      reviewReason: reviewReason is String ? reviewReason : null,
      showNames: data['showNames'] == true,
      sameCode: data['sameCode'] == true,
      sameCodeKey: data['sameCodeKey'] is String ? data['sameCodeKey'] as String : null,
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : null,
    );
  }

  /// Copy of `PaymentMatcher.normalizeEntry` (Kotlin) — must stay identical.
  /// Owner (§3m c): digits never mixed with letters (no O≡0, no I≡1); only a
  /// reference treats a = A. Spaces around the entry are ignored.
  static String? normalizeEntry(String? entry, OfferCodeKind kind) {
    final value = entry?.trim();
    if (value == null || value.length != kind.length) return null;
    bool isDigit(int c) => c >= 0x30 && c <= 0x39;
    bool isLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
    final units = value.codeUnits;
    switch (kind) {
      case OfferCodeKind.phone:
        return units.every(isDigit) ? value : null;
      case OfferCodeKind.reference:
        return units.every((c) => isDigit(c) || isLetter(c))
            ? value.toUpperCase()
            : null;
    }
  }
}
