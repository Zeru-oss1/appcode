import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/core/app_colors.dart';
import '../../models/offer.dart';
import '../../models/payment_request.dart';
import '../../services/app_session.dart';
import '../../services/offer_service.dart';
import 'payment_input_section.dart';
import 'pending_payment.dart';

/// Task 6 part B2-2 — what the employee does with an offer for one request
/// (STEP4-TASK6.md §3r): ONE_TAP name check or LAST_FOUR code entry.

/// `#1 · 500 ብር · ቴሌብር (ጫማ)` — owner request 2026-10-26: first line of the
/// request dialogs; the note is cut to one line.
String offerRequestLine(PendingPayment p, bool isAmharic) {
  final bank = p.bank.isEmpty
      ? ''
      : ' · ${PaymentInputSection.bankLabel(p.bank, isAmharic)}';
  final note = p.note.replaceAll(RegExp(r'\s+'), ' ').trim();
  return '#${p.queueNumber} · ${formatBirr(p.amountMinor)} '
      '${isAmharic ? 'ብር' : 'ETB'}$bank${note.isEmpty ? '' : ' ($note)'}';
}

/// Display only (Rule 1): integer minor units → "500" or "10.50".
String formatBirr(int amountMinor) {
  final whole = amountMinor ~/ 100;
  final cents = amountMinor % 100;
  return cents == 0 ? '$whole' : '$whole.${cents.toString().padLeft(2, '0')}';
}

/// What the card shows for one request. [callOwner] = the list may be cut
/// off (temporary); [ownerReview] = an offer for it went to owner review
/// (terminal: the request stops — owner 2026-10-29).
enum OfferCardHint { none, open, callOwner, ownerReview }

/// Offers that name [p] with its amount and bank (the rules check the same).
List<Offer> offersForRequest(List<Offer> offers, PendingPayment p) => offers
    .where(
      (o) =>
          o.namesRequest(p.id) &&
          o.amountMinor == p.amountMinor &&
          o.bank == p.bank,
    )
    .toList(growable: false);

/// R7: open → act; a list that may be cut off (10) → call the owner (fail
/// closed); owner review → [OfferCardHint.ownerReview]; claimed by someone
/// else → nothing. An offer the employee himself marked ❌ not mine is
/// ignored — the request keeps waiting for its own payment (owner 2026-10-28).
OfferCardHint offerHintFor(
  List<Offer> mine, {
  required bool mayOverflow,
  required bool requestOpen,
}) {
  if (!requestOpen) return OfferCardHint.none;
  if (mayOverflow) return OfferCardHint.callOwner;
  if (mine.any((o) => o.isOpen)) return OfferCardHint.open;
  if (mine.any(
    (o) =>
        o.status == OfferStatus.ownerReview &&
        o.reviewReason != Offer.reasonNotMine,
  )) {
    return OfferCardHint.ownerReview;
  }
  return OfferCardHint.none;
}

// ── Owner 2026-11-01 (§7n): one truth for card, pop-up and code box ──────

/// The latest moment the rules still take an entry / claim for [o] on [p]:
/// the request's own time + grace, or the offer's 10-minute verify window,
/// whichever ends later. A request never accepts NEW payments for longer.
DateTime claimableUntil(Offer o, PendingPayment p) {
  final requestEnd = p.expiresAt.add(PaymentRequest.expiryGrace);
  final offerEnd = o.verifyEndsAt;
  return (offerEnd != null && offerEnd.isAfter(requestEnd)) ? offerEnd : requestEnd;
}

bool offerClaimableAt(Offer o, PendingPayment p, DateTime now) =>
    o.isOpen && !now.isAfter(claimableUntil(o, p));

/// Offers for [p] as the card / dialog must see them now: every non-open one
/// (review, claimed) plus the open ones that can still be verified.
List<Offer> liveOffersFor(List<Offer> offers, PendingPayment p, DateTime now) =>
    offersForRequest(offers, p)
        .where((o) => !o.isOpen || offerClaimableAt(o, p, now))
        .toList(growable: false);

/// When the last still-verifiable open offer for [p] stops being verifiable;
/// null when there is none.
DateTime? verifyUntil(List<Offer> offers, PendingPayment p, DateTime now) {
  DateTime? end;
  for (final o in offersForRequest(offers, p)) {
    if (!offerClaimableAt(o, p, now)) continue;
    final e = claimableUntil(o, p);
    if (end == null || e.isAfter(end)) end = e;
  }
  return end;
}

/// Owner 2026-11-02 (phone test; replaces D2 "both equal cards say verify"):
/// one open payment lights ONE card. A payment names every equal request
/// (same amount + bank) it fits, so 3 equal requests and 1 payment must not
/// look like 3 paid customers. Each verifiable payment is given to at most
/// one of the requests it names — oldest request and earliest payment first,
/// as many cards as there are payments. Display only: the rules still decide
/// every claim. Returns request id → offer id for the cards that may say
/// "verify"; the others keep waiting.
Map<String, String> assignOffersToRequests(
  Iterable<PendingPayment> openRequests,
  List<Offer> offers,
  DateTime now,
) {
  final requests = List<PendingPayment>.of(openRequests)
    ..sort((a, b) => a.queueNumber.compareTo(b.queueNumber));
  final options = <String, List<String>>{
    for (final p in requests)
      p.id: [
        for (final o in numberedOffers(liveOffersFor(offers, p, now).where((o) => o.isOpen).toList()))
          o.id,
      ],
  };
  final holderOf = <String, String>{}; // offer id → request id
  // Augmenting path (Kuhn): an earlier request may move to another of its
  // payments so a later one gets a card too. A few requests × ≤ 10 offers.
  bool place(String requestId, Set<String> tried) {
    final mine = options[requestId]!;
    // A free payment first (earliest), so nobody moves without need.
    for (final offerId in mine) {
      if (!holderOf.containsKey(offerId) && tried.add(offerId)) {
        holderOf[offerId] = requestId;
        return true;
      }
    }
    for (final offerId in mine) {
      if (!tried.add(offerId)) continue;
      final holder = holderOf[offerId];
      if (holder != null && place(holder, tried)) {
        holderOf[offerId] = requestId;
        return true;
      }
    }
    return false;
  }

  for (final p in requests) {
    place(p.id, <String>{});
  }
  return {for (final e in holderOf.entries) e.value: e.key};
}

/// Equal-digit groups among the listed OPEN offers (row numbers, 1-based):
/// only groups of 2+ — a stale flag on a single offer warns nobody (§7n).
/// Offers flagged by an older owner app (no key) form one group.
List<List<int>> sameCodeGroups(List<Offer> numbered) {
  final groups = <String, List<int>>{};
  for (var i = 0; i < numbered.length; i++) {
    final o = numbered[i];
    if (!o.isOpen || !o.sameCode) continue;
    (groups[o.sameCodeKey ?? '-'] ??= <int>[]).add(i + 1);
  }
  return groups.values.where((g) => g.length >= 2).toList(growable: false);
}

String _mmss(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Owner 2026-11-03 (part 2, O91): "already popped up" is per payment AND
/// request — a left-over payment added to a NEW request pops up for it once.
String offerShownKey(Offer o, PendingPayment p) => '${o.id}|${p.id}';

/// Owner 2026-10-27: the first open request whose card would say "verify"
/// and that has an open offer not yet auto-opened for it ([offerShownKey]).
/// Null = nothing new, or the list may be cut off (call owner instead —
/// never a pop-up).
PendingPayment? autoOpenTarget(
  Iterable<PendingPayment> openRequests,
  List<Offer> offers, {
  required bool mayOverflow,
  required Set<String> shownKeys,
  bool Function(PendingPayment p)? listCompleteFor,
  DateTime? now,
}) {
  if (mayOverflow && listCompleteFor == null) return null;
  for (final p in openRequests) {
    if (listCompleteFor != null && !listCompleteFor(p)) continue;
    final mine = now == null ? offersForRequest(offers, p) : liveOffersFor(offers, p, now);
    if (offerHintFor(mine, mayOverflow: false, requestOpen: true) !=
        OfferCardHint.open) {
      continue;
    }
    if (mine.any((o) => o.isOpen && !shownKeys.contains(offerShownKey(o, p)))) return p;
  }
  return null;
}

class OfferDialogResult {
  const OfferDialogResult({
    this.payerName,
    this.offerId,
    this.checkRequest = false,
    this.requestId,
    this.reopen = false,
    this.preferOfferId,
  });

  /// The request is no longer pending and the dialog cannot tell why (an
  /// earlier tap may have confirmed it, answer lost): the caller reads it.
  final bool checkRequest;

  /// Which request [checkRequest] means (null = the one the dialog opened on).
  final String? requestId;

  /// 2026-11-02: the ONE_TAP payment became LAST_FOUR while the name check
  /// was open (a second equal payment came). NOT a confirmation: the caller
  /// opens the code box for the same request ([preferOfferId] first).
  final bool reopen;
  final String? preferOfferId;

  /// Only from a ONE_TAP check (its full name was already on screen).
  final String? payerName;

  /// The payment the server confirmed; null when the dialog only saw the
  /// claim land (then the caller looks it up in the live offers).
  final String? offerId;
}

/// Returns a result only when the server confirmed the claim (or [reopen] /
/// [checkRequest]). Both dialogs follow [service] live (review B2-2): a
/// downgraded, reviewed or vanished offer is never acted on from a stale
/// snapshot. [onConfirmed] reports each confirmation the dialog stays open
/// after (the queue card turns ✅ at once, owner 2026-11-02).
Future<OfferDialogResult?> showOfferDialog({
  required BuildContext context,
  required PendingPayment payment,
  required List<Offer> offers,
  required bool isAmharic,
  required OfferService service,
  required DateTime Function() serverNow,
  required VoidCallback onCallOwner,
  required List<PendingPayment> Function() otherOpenRequests,
  String? preferOfferId,
  void Function(PendingPayment request, VerificationFailReason reason)? onVerificationFailed,
  void Function(PendingPayment request, String? offerId)? onConfirmed,
}) {
  final open = offers.where((o) => o.isOpen).toList();
  if (open.isEmpty) return Future.value(null);
  final oneTap = open.where((o) => o.mode == OfferMode.oneTap).toList();
  return showDialog<OfferDialogResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => oneTap.isNotEmpty
        ? _OneTapDialog(
            payment: payment,
            offerId: oneTap.first.id,
            isAmharic: isAmharic,
            service: service,
            serverNow: serverNow,
            onCallOwner: onCallOwner,
          )
        : _LastFourDialog(
            payment: payment,
            isAmharic: isAmharic,
            service: service,
            serverNow: serverNow,
            onCallOwner: onCallOwner,
            otherOpenRequests: otherOpenRequests,
            preferOfferId: preferOfferId,
            onVerificationFailed: onVerificationFailed,
            onConfirmed: onConfirmed,
          ),
  );
}

String _paidAtLine(Offer? o, bool isAmharic) {
  final at = o?.paidAt?.toLocal();
  if (at == null) return '';
  final hh = at.hour.toString().padLeft(2, '0');
  final mm = at.minute.toString().padLeft(2, '0');
  return isAmharic ? 'ክፍያ የደረሰበት ሰዓት፦ $hh:$mm' : 'Paid at $hh:$mm';
}

Widget _title(PendingPayment p, bool isAmharic) => Text(
  offerRequestLine(p, isAmharic),
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
);

/// The server already confirmed this request (e.g. the owner's late-SMS
/// auto-match landed while the dialog was open).
bool _claimedForRequest(OfferService service, PendingPayment p) => service
    .offers
    .any((o) => o.status == OfferStatus.claimed && o.claimedRequestId == p.id);

class _OneTapDialog extends StatefulWidget {
  const _OneTapDialog({
    required this.payment,
    required this.offerId,
    required this.isAmharic,
    required this.service,
    required this.serverNow,
    required this.onCallOwner,
  });

  final PendingPayment payment;
  final String offerId;
  final bool isAmharic;
  final OfferService service;
  final DateTime Function() serverNow;
  final VoidCallback onCallOwner;

  @override
  State<_OneTapDialog> createState() => _OneTapDialogState();
}

class _OneTapDialogState extends State<_OneTapDialog> {
  bool _busy = false;
  bool _closed = false;
  String? _message;

  Offer? get _live =>
      widget.service.offers.where((o) => o.id == widget.offerId).firstOrNull;

  /// Name check only on an open ONE_TAP that still shows a name (Q3, ❌,
  /// owner review or a possibly cut-off list all end it).
  bool _usable(Offer? o) =>
      o != null &&
      o.isOpen &&
      o.mode == OfferMode.oneTap &&
      o.payerName != null &&
      offerClaimableAt(o, widget.payment, widget.serverNow()) &&
      widget.service.listCompleteFor(widget.payment.createdAt);

  /// §7n: the verify window ended while open — said once, no flashing.
  bool get _timeOver {
    final o = _live;
    return o != null && o.isOpen && !offerClaimableAt(o, widget.payment, widget.serverNow());
  }

  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    widget.service.addListener(_onChange);
    AppSession.employeePaused.addListener(_onPausedChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_closed && !_busy) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.service.removeListener(_onChange);
    AppSession.employeePaused.removeListener(_onPausedChanged);
    super.dispose();
  }

  /// Step 7: Confirm follows the owner's pause live; call and close do not.
  void _onPausedChanged() {
    if (mounted && !_closed) setState(() {});
  }

  void _onChange() {
    if (!mounted || _closed) return;
    if (!_busy && _claimedForRequest(widget.service, widget.payment)) {
      _pop(const OfferDialogResult());
      return;
    }
    if (!_busy && _reopenAsCode()) return;
    setState(() {});
  }

  /// 2026-11-02 (phone test): a second equal payment turned this ONE_TAP
  /// into LAST_FOUR while the name check was open. Saying "close and tap the
  /// card again" lost it (both payments were marked shown): the caller opens
  /// the code box for the same request at once instead. Not a confirmation.
  bool _reopenAsCode() {
    final o = _live;
    if (o == null ||
        !o.isOpen ||
        o.mode != OfferMode.lastFour ||
        !offerClaimableAt(o, widget.payment, widget.serverNow()) ||
        !widget.service.listCompleteFor(widget.payment.createdAt)) {
      return false;
    }
    _pop(OfferDialogResult(reopen: true, preferOfferId: widget.offerId));
    return true;
  }

  void _pop([OfferDialogResult? result]) {
    if (_closed) return;
    _closed = true;
    // The "not verified" warning may be on top (claim landed meanwhile):
    // close it first, so the result reaches THIS dialog's route.
    final own = ModalRoute.of(context);
    if (own != null && !own.isCurrent) {
      Navigator.of(context).popUntil((route) => route == own);
    }
    Navigator.pop(context, result);
  }

  Future<void> _confirm() async {
    if (AppSession.employeePaused.value) {
      setState(() {}); // the paused message is derived from the notifier
      return;
    }
    final live = _live;
    if (!_usable(live)) return;
    final name = live!.payerName;
    setState(() => _busy = true);
    final outcome = await widget.service.confirmOneTap(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
      offerId: widget.offerId,
    );
    if (!mounted) return;
    if (outcome == OfferClaimOutcome.claimed) {
      _pop(OfferDialogResult(payerName: name, offerId: widget.offerId));
      return;
    }
    if (outcome == OfferClaimOutcome.paused) {
      // Same state as before the tap: still open, retry after the owner resumes.
      setState(() {
        _busy = false;
        _message = null;
      });
      return;
    }
    if (outcome != OfferClaimOutcome.failed && _reopenAsCode()) return;
    final am = widget.isAmharic;
    setState(() {
      _busy = false;
      _message = outcome == OfferClaimOutcome.failed
          ? (am
                ? 'ማረጋገጥ አልተቻለም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ፣ ወይም ለባለቤቱ ይደውሉ 📞'
                : 'Could not confirm. Check the internet and retry, or call the owner 📞')
          : (am
                ? 'ይህ ክፍያ ተቀይሯል። ዝግተው ካርዱን እንደገና ይጫኑ፣ ወይም ለባለቤቱ ይደውሉ 📞'
                : 'This payment changed. Close and tap the card again, or call the owner 📞');
    });
  }

  bool _askingClose = false;

  /// Back while the name check is open asks first (owner 2026-10-31).
  Future<void> _requestClose() async {
    if (_closed || _busy || _askingClose) return;
    if (!_usable(_live)) {
      _pop();
      return;
    }
    _askingClose = true;
    final leave = await confirmCloseUnverified(context, widget.isAmharic);
    _askingClose = false;
    if (leave && mounted) _pop();
  }

  bool _askingReject = false;

  Future<void> _reject() async {
    if (!_usable(_live) || _busy || _askingReject) return;
    // O92 (owner D6, 2026-11-03): one mis-tap must not send a real payment away.
    _askingReject = true;
    final sure = await confirmRejectOneTap(context, widget.isAmharic);
    _askingReject = false;
    // The offer may have changed (claimed, closed, timed out) while the question was open.
    if (!sure || !mounted || _closed || !_usable(_live)) return;
    setState(() => _busy = true);
    final ok = await widget.service.rejectOneTap(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
      offerId: widget.offerId,
    );
    if (!mounted) return;
    if (ok) {
      final messenger = ScaffoldMessenger.of(context);
      _pop();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            widget.isAmharic
                ? 'ለባለቤቱ ተልኳል። ጥያቄዎ የራሱን ክፍያ መጠበቁን ቀጥሏል።'
                : 'Sent to the owner. Your request keeps waiting for its payment.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _busy = false;
      _message = widget.isAmharic
          ? 'መላክ አልተቻለም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ፣ ወይም ለባለቤቱ ይደውሉ 📞'
          : 'Could not send. Check the internet and retry, or call the owner 📞';
    });
  }

  @override
  Widget build(BuildContext context) {
    final am = widget.isAmharic;
    final live = _live;
    final usable = _usable(live);
    final paused = AppSession.employeePaused.value;
    final message =
        _message ??
        (usable
            ? null
            : _timeOver
            ? (am
                  ? '⏱️ የማረጋገጫው ጊዜ አልፏል፤ ከዚህ በኋላ ማረጋገጥ አይቻልም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞'
                  : '⏱️ The verification time is over; it can no longer be verified. If the customer paid, call the owner 📞')
            : (am
                  ? 'ይህ ክፍያ ተቀይሯል። ዝግተው ካርዱን እንደገና ይጫኑ፣ ወይም ለባለቤቱ ይደውሉ 📞'
                  : 'This payment changed. Close and tap the card again, or call the owner 📞'));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: _title(widget.payment, am),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _paidAtLine(live, am),
                style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
              ),
              if (usable) ...[
                const SizedBox(height: 10),
                Text(
                  am ? 'የከፋዩ ስም፦' : 'Payer name:',
                  style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
                ),
                Text(
                  live!.payerName!,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Text(
                  am
                      ? '⚠️ ደንበኛው የከፈለበትን ስም ራሱ ይናገር። ስሙን እርስዎ በፍጹም አይናገሩ።'
                      : '⚠️ Let the customer say the name he paid with. Never say the name yourself.',
                  style: const TextStyle(fontSize: 13.5, height: 1.4, color: Colors.orange),
                ),
              ],
              if (paused) ...[
                const SizedBox(height: 10),
                Text(
                  EmployeePausedNotice.message(am),
                  key: const ValueKey('offer_paused_message'),
                  style: const TextStyle(fontSize: 13, color: AppColors.error),
                ),
              ],
              if (message != null) ...[
                const SizedBox(height: 10),
                Text(message, style: const TextStyle(fontSize: 13, color: AppColors.error)),
              ],
            ],
          ),
        ),
        // 2026-11-02 (phone test): [ዝጋ] was missing, so "close for a moment"
        // meant touching [❌]. One column, full width (small screens, large
        // font): ✅ on top, ❌ alone below, then 📞 and ዝጋ. ዝጋ/Back asks first
        // ("not verified = not paid"); closing never cancels or confirms.
        actions: usable
            ? [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton(
                      key: const ValueKey('offer_one_tap_confirm'),
                      onPressed: (_busy || paused) ? null : _confirm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.blue,
                        foregroundColor: AppColors.white,
                      ),
                      child: Text(am ? '✅ አረጋግጥ' : '✅ Confirm'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      key: const ValueKey('offer_one_tap_reject'),
                      onPressed: _busy ? null : _reject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                      ),
                      child: Text(am ? '❌ የእኔ አይደለም' : '❌ Not mine'),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: _busy ? null : widget.onCallOwner,
                            child: Text(am ? '📞 ባለቤቱ' : '📞 Owner'),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            key: const ValueKey('offer_one_tap_close'),
                            onPressed: _busy ? null : () => unawaited(_requestClose()),
                            child: Text(am ? 'ዝጋ' : 'Close'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ]
            : [
                TextButton(
                  onPressed: _busy ? null : widget.onCallOwner,
                  child: Text(am ? '📞 ባለቤቱ' : '📞 Owner'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _pop(),
                  child: Text(am ? 'ዝጋ' : 'Close'),
                ),
              ],
      ),
    );
  }
}

/// O92 (owner D6, 2026-11-03): [❌ የእኔ አይደለም] asks once before the payment is
/// sent to the owner's review. True = send it to the owner.
Future<bool> confirmRejectOneTap(BuildContext context, bool isAmharic) async {
  final sure = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      content: Text(
        isAmharic
            ? 'ይህ ክፍያ የእርስዎ ደንበኛ አይደለም? ለባለቤቱ ይላካል'
            : 'This payment is not your customer\'s? It goes to the owner.',
        style: const TextStyle(fontSize: 15, height: 1.4),
      ),
      actions: [
        TextButton(
          key: const ValueKey('offer_reject_cancel'),
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(isAmharic ? 'ተመለስ' : 'Go back'),
        ),
        ElevatedButton(
          key: const ValueKey('offer_reject_confirm'),
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.white,
          ),
          child: Text(isAmharic ? 'አዎ፣ ለባለቤቱ ላክ' : 'Yes, send to owner'),
        ),
      ],
    ),
  );
  return sure == true;
}

/// Owner 2026-10-31: [ዝጋ]/Back while a payment is still open asks first —
/// worded strongly so the step is not skipped. Closing never cancels and
/// never confirms. True = close anyway.
Future<bool> confirmCloseUnverified(BuildContext context, bool isAmharic) async {
  final leave = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        isAmharic ? '⚠️ ክፍያው አልተረጋገጠም!' : '⚠️ Payment NOT verified!',
        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.error),
      ),
      content: Text(
        isAmharic
            ? 'ይህን ክፍያ ካላረጋገጡት እንዳልተከፈለ ይቆጠራል። ክፍያው ሳይረጋገጥ እቃ አይስጡ።'
            : 'If you do not verify it, it counts as NOT paid. Do not hand over goods before it is verified.',
        style: const TextStyle(fontSize: 14.5, height: 1.4),
      ),
      actions: [
        TextButton(
          key: const ValueKey('offer_close_anyway'),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            isAmharic ? 'ሳላረጋግጥ ዝጋ' : 'Close without verifying',
            style: const TextStyle(color: AppColors.error),
          ),
        ),
        ElevatedButton(
          key: const ValueKey('offer_back_to_verify'),
          onPressed: () => Navigator.pop(ctx, false),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            foregroundColor: AppColors.white,
          ),
          child: Text(isAmharic ? 'ተመልሼ ላረጋግጥ' : 'Go back and verify'),
        ),
      ],
    ),
  );
  return leave == true;
}

String _clockLine(DateTime? at) {
  final t = at?.toLocal();
  if (t == null) return '--:--';
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// Open LAST_FOUR payments for one request, oldest first = #1, #2 … (the
/// order the customers paid in).
List<Offer> numberedOffers(List<Offer> open) {
  final list = List<Offer>.of(open);
  list.sort((a, b) {
    final x = a.paidAt, y = b.paidAt;
    if (x == null || y == null) return a.id.compareTo(b.id);
    final c = x.compareTo(y);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  return list;
}

/// The number typed now and the entry slot holding it, kept when the claim
/// could not reach the server: [🔁 ድጋሚ] retries exactly this.
class _PendingClaim {
  const _PendingClaim(this.entry, this.entryNumber);
  final String entry;
  final int entryNumber;
}

/// Owner 2026-11-01 (§7l): after a confirmation while other payments were
/// open — each row keeps its own result; nothing else disappears with it.
/// 2026-11-02: left-over rows are confirmed here too, one by one.
class _ResultView {
  _ResultView(this.rows, this.names);
  final List<Offer> rows; // numbered snapshot, taken before the first claim
  final Map<String, String> names; // first names read before each claim
  // offer id → the request it confirmed in this pop-up (server said yes)
  final Map<String, PendingPayment> confirmed = {};

  String? confirmedFor(String requestId) =>
      confirmed.entries.where((e) => e.value.id == requestId).firstOrNull?.key;
}

/// Owner 2026-10-31 (§7k): one open payment → straight to the code box;
/// two or more → step 1 list (first names, since they must be told apart),
/// then step 2 code box for the chosen one. Nothing is ever confirmed by
/// opening, listing or choosing — only [✅ አረጋግጥ] and the server's yes.
class _LastFourDialog extends StatefulWidget {
  const _LastFourDialog({
    required this.payment,
    required this.isAmharic,
    required this.service,
    required this.serverNow,
    required this.onCallOwner,
    required this.otherOpenRequests,
    this.preferOfferId,
    this.onVerificationFailed,
    this.onConfirmed,
  });

  final PendingPayment payment;
  final bool isAmharic;
  final OfferService service;
  final DateTime Function() serverNow;
  final VoidCallback onCallOwner;

  /// The employee's open requests (for a payment left over after a
  /// confirmation that also names another of them).
  final List<PendingPayment> Function() otherOpenRequests;
  final String? preferOfferId;

  /// No entry can verify [request] any more (tries used up or locked).
  final void Function(PendingPayment request, VerificationFailReason reason)? onVerificationFailed;

  /// The server confirmed [request] and this dialog stays open (more rows).
  final void Function(PendingPayment request, String? offerId)? onConfirmed;

  @override
  State<_LastFourDialog> createState() => _LastFourDialogState();
}

class _LastFourDialogState extends State<_LastFourDialog> {
  static const Duration _slowAfter = Duration(seconds: 4);

  final TextEditingController _controller = TextEditingController();
  // Owner 2026-11-02: the request being verified now. Starts as the card's;
  // after a confirmation a left-over row is verified here for another equal
  // request, in this same pop-up (rows turn ✅ one by one).
  late PendingPayment _target = widget.payment;
  // A left-over row's code box is open (Back / [← ዝርዝር] returns to the rows).
  bool _continuing = false;
  bool _busy = false;
  bool _closed = false;
  bool _askingClose = false;
  String? _message;
  // attempt1..3 as the server holds them (memory only, never logged): a
  // number typed again is reused instead of spending a try.
  List<String?> _saved = List<String?>.filled(OfferService.maxEntriesPerRequest, null);
  bool _needsReconcile = false;
  bool _reconciling = false;
  bool _done = false;
  bool _locked = false;
  String? _selectedId;
  _PendingClaim? _pendingClaim;
  _ResultView? _result;
  DateTime? _checkingSince;
  // payment id → numbers its rules refused (memory; the server counts tries).
  final Map<String, Set<String>> _refused = {};
  EntryCounter? _lastCounter;

  int get _entriesLeft => _saved.where((a) => a == null).length;

  /// Open LAST_FOUR payments for this request, newest first, whatever the time.
  List<Offer> get _openAll => offersForRequest(widget.service.offers, _target)
      .where((o) => o.isOpen && o.mode == OfferMode.lastFour)
      .toList(growable: false);

  /// §7n: the ones that can still be verified now (request time or the
  /// offer's own 10-minute window) — the rules accept exactly these.
  List<Offer> get _open {
    final now = widget.serverNow();
    return _openAll.where((o) => offerClaimableAt(o, _target, now)).toList(growable: false);
  }

  Timer? _ticker;

  /// Every second: countdown, and the verify window ending while open is
  /// said once ("time over") — never a flash to "no payment" and back.
  void _onTick() {
    if (!mounted || _closed || (_result != null && !_continuing) || _done || _locked) return;
    if (!_busy && _openAll.isNotEmpty && _open.isEmpty) {
      _expired();
      return;
    }
    if (!_busy) setState(() {});
  }

  /// O89 (2026-11-01): only when a payment for THIS request may be missing.
  bool get _listIncomplete => !widget.service.listCompleteFor(_target.createdAt);

  bool get _blocked => _listIncomplete || _open.isEmpty;

  Offer? get _selected {
    final open = _open;
    final chosen = open.where((o) => o.id == _selectedId).firstOrNull;
    if (chosen != null) return chosen;
    return open.length == 1 ? open.first : null;
  }

  bool get _showList =>
      !_done && !_blocked && !_needsReconcile && _selected == null && _open.length > 1;

  /// Names where payments must be told apart (owner 2026-10-31), and — owner
  /// 2026-11-02 — where one payment fits 2+ of HIS equal open requests (the
  /// owner phone then sets showNames): he need not ask every customer.
  bool get _namesShown {
    final open = _open;
    if (open.length > 1) return true;
    if (!open.any((o) => o.showNames)) return false;
    final equal = widget
        .otherOpenRequests()
        .where((r) => r.amountMinor == _target.amountMinor && r.bank == _target.bank)
        .length;
    return equal >= 2;
  }

  String _nameOf(Offer o) =>
      widget.service.hintFor(o.id) ?? (widget.isAmharic ? 'ደንበኛ' : 'Customer');

  String get _noInternet => widget.isAmharic
      ? 'ኢንተርኔት የለም። እባክዎ ኢንተርኔት ያረጋግጡ።'
      : 'No internet. Please check the internet.';

  @override
  void initState() {
    super.initState();
    _selectedId = widget.preferOfferId;
    widget.service.addListener(_onChange);
    AppSession.employeePaused.addListener(_onPausedChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadNames();
      unawaited(_reconcile());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.service.removeListener(_onChange);
    AppSession.employeePaused.removeListener(_onPausedChanged);
    _controller.dispose();
    super.dispose();
  }

  /// Step 7: Verify follows the owner's pause live; call and close do not.
  void _onPausedChanged() {
    if (mounted && !_closed) setState(() {});
  }

  /// A pause (known before the tap, or the server's answer to it) is not a
  /// wrong number: nothing is counted, refused or failed. The typed number and
  /// any saved entry stay, so the same entry is retried after the owner resumes.
  void _showPaused({_PendingClaim? retry}) {
    if (!mounted || _closed) return;
    setState(() {
      _busy = false;
      _pendingClaim = retry;
      _message = null;
    });
  }

  void _onChange() {
    if (!mounted || _closed) return;
    if (_result != null) {
      // A payment arriving now joins the list below: read its name if allowed.
      widget.service.loadHints(businessId: _target.businessId, offers: _open);
      setState(() {});
      return;
    }
    if (!_busy && _claimedForRequest(widget.service, _target)) {
      _pop(const OfferDialogResult());
      return;
    }
    _loadNames();
    setState(() {});
  }

  void _loadNames() {
    if (!_namesShown) return;
    widget.service.loadHints(businessId: _target.businessId, offers: _open);
  }

  void _pop([OfferDialogResult? result]) {
    if (_closed) return;
    _closed = true;
    // The "not verified" warning may be on top (claim landed meanwhile):
    // close it first, so the result reaches THIS dialog's route.
    final own = ModalRoute.of(context);
    if (own != null && !own.isCurrent) {
      Navigator.of(context).popUntil((route) => route == own);
    }
    Navigator.pop(context, result);
  }

  /// "Checking…" now; "taking long…" if no answer within [_slowAfter].
  void _startChecking() {
    _checkingSince ??= DateTime.now();
    Timer(_slowAfter, () {
      if (mounted && _busy) setState(() {});
    });
  }

  /// [ዝጋ] / Back: asks first while a payment is still open and not locked.
  /// In a left-over row's code box Back returns to the rows instead.
  Future<void> _requestClose() async {
    if (_closed || _busy || _askingClose) return;
    if (_continuing) {
      _backToRows();
      return;
    }
    final result = _result;
    if (result != null) {
      // Each confirmation was already reported; without an id, report none.
      final id = result.confirmedFor(widget.payment.id);
      _pop(id == null ? null : OfferDialogResult(offerId: id));
      return;
    }
    final warn = !_done && !_locked && !_blocked && !_needsReconcile;
    if (!warn) {
      _pop();
      return;
    }
    _askingClose = true;
    final leave = await confirmCloseUnverified(context, widget.isAmharic);
    _askingClose = false;
    if (leave && mounted) _pop();
  }

  /// Owner 2026-11-02: verify a left-over row for [next] (an equal open
  /// request it names) right here — its own saved entries and tries are read
  /// first; nothing is confirmed until [✅ አረጋግጥ] and the server's yes.
  void _continueOn(Offer row, PendingPayment next) {
    if (_busy || _closed) return;
    setState(() {
      _target = next;
      _continuing = true;
      _selectedId = row.id;
      _saved = List<String?>.filled(OfferService.maxEntriesPerRequest, null);
      // Review 2026-11-02: the counter seen before the last claim is stale
      // (a claim refunds the right entry) — never a lock from it.
      _lastCounter = null;
      _pendingClaim = null;
      _needsReconcile = false;
      _done = false;
      _message = null;
      _controller.clear();
    });
    _loadNames();
    unawaited(_reconcile());
  }

  void _backToRows() {
    if (!mounted || _closed) return;
    setState(() {
      _target = widget.payment;
      _busy = false;
      _continuing = false;
      _selectedId = null;
      _pendingClaim = null;
      _needsReconcile = false;
      _done = false;
      _message = null;
      _controller.clear();
    });
  }

  /// Reads the request (closed? saved entries?) and the lock, together.
  /// Never claims by itself (owner 2026-10-31): only [✅ አረጋግጥ] does.
  /// §7n: both are known from earlier in this session → no read, no wait.
  Future<void> _reconcile() async {
    final cached = widget.service.cachedAttempts(_target.id);
    final now = widget.serverNow();
    if (cached != null && widget.service.lockKnownOn(now)) {
      _saved = cached;
      if (widget.service.isEntryLockedOn(now)) {
        _lockedOut();
      } else if (mounted) {
        setState(() => _busy = false);
      }
      return;
    }
    setState(() {
      _busy = true;
      _reconciling = true;
      _message = null;
    });
    final readFuture = widget.service.readEntries(
      businessId: _target.businessId,
      requestId: _target.id,
    );
    final lockedFuture = widget.service.readLockedToday(
      businessId: _target.businessId,
      serverNow: widget.serverNow(),
    );
    final read = await readFuture;
    final locked = await lockedFuture;
    if (!mounted) return;
    _reconciling = false;
    if (read == null) {
      setState(() {
        _busy = false;
        _needsReconcile = true;
        _message = '$_noInternet ${widget.isAmharic ? '[🔁 ድጋሚ] ይጫኑ።' : 'Tap [🔁 Retry].'}';
      });
      return;
    }
    _needsReconcile = false;
    if (!read.pending) {
      // Maybe confirmed by an earlier tap whose answer was lost: the caller checks.
      _pop(OfferDialogResult(checkRequest: true, requestId: _target.id));
      return;
    }
    _saved = read.attempts;
    if (locked == true ||
        (locked == null && widget.service.isEntryLockedOn(widget.serverNow()))) {
      _lockedOut();
      return;
    }
    setState(() => _busy = false);
  }

  /// Locked today (10 wrong / 6 in a row since 2026-11-01) → only the lock
  /// text, [📞] and [ዝጋ]; this request stops and the card says why. The
  /// server keeps the lock: reopening the app never lifts it.
  void _lockedOut() {
    widget.service.markEntryLocked(widget.serverNow());
    widget.onVerificationFailed?.call(_target, VerificationFailReason.locked);
    _controller.clear();
    _locked = true;
    _finish(
      widget.isAmharic
          ? '🔒 ብዙ የተሳሳቱ ሙከራዎች ስለነበሩ የቁጥር ማረጋገጫ ለጊዜው ተቆልፏል። ለባለቤቱ ይደውሉ።'
          : '🔒 Number verification is locked for now after too many wrong tries. Call the owner.',
    );
  }

  void _expired() {
    _finish(
      widget.isAmharic
          ? '⏱️ የማረጋገጫው ጊዜ አልፏል፤ ከዚህ በኋላ ማረጋገጥ አይቻልም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞'
          : '⏱️ The verification time is over; it can no longer be verified. If the customer paid, call the owner 📞',
    );
  }

  Future<void> _submit() async {
    if (AppSession.employeePaused.value) {
      _showPaused(retry: _pendingClaim);
      return;
    }
    final am = widget.isAmharic;
    final chosen = _selected;
    if (chosen == null || _blocked) return;
    final kind = chosen.codeKind;
    final entry = Offer.normalizeEntry(_controller.text, kind);
    if (entry == null) {
      setState(
        () => _message = kind == OfferCodeKind.phone
            ? (am ? '4 ቁጥሮች (0–9) ያስገቡ።' : 'Enter 4 digits (0–9).')
            : (am ? '2 ፊደላት ወይም ቁጥሮች ያስገቡ።' : 'Enter 2 letters or digits.'),
      );
      return;
    }
    // Owner 2026-10-31: a number every open payment already refused is not
    // sent again — no server call, no try spent.
    if (OfferService.claimTargets(_open, chosen.id, kind, refused: _refusedFor(entry)).isEmpty) {
      setState(
        () => _message = am
            ? 'ይህ ቁጥር በዚህ ክፍያ ላይ አልገጠመም። ከደንበኛው ጋር ደግመው ያረጋግጡ።'
            : 'This number did not match this payment. Check again with the customer.',
      );
      return;
    }
    // Typed before (e.g. before this SMS came): reuse it, no new try.
    final savedN = OfferService.savedEntryNumber(_saved, entry);
    if (savedN != null) {
      await _claim(_PendingClaim(entry, savedN));
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    _startChecking();
    final saved = await widget.service.enterCode(
      businessId: _target.businessId,
      requestId: _target.id,
      entry: entry,
      serverNow: widget.serverNow(),
      forOffer: _entryOffer(chosen, kind),
    );
    if (!mounted) return;
    switch (saved.outcome) {
      case OfferEntryOutcome.saved:
      case OfferEntryOutcome.alreadySaved:
        final n = saved.entryNumber;
        if (n == null) {
          await _afterEntryFailure(entry);
          return;
        }
        _remember(entry, n);
        if (saved.outcome == OfferEntryOutcome.saved) _lastCounter = saved.counter;
        await _claim(_PendingClaim(entry, n));
      case OfferEntryOutcome.locked:
        _lockedOut();
      case OfferEntryOutcome.noAttemptsLeft:
        _noTriesLeft();
      case OfferEntryOutcome.closed:
        _pop(OfferDialogResult(checkRequest: true, requestId: _target.id));
      case OfferEntryOutcome.expired:
        _expired();
      case OfferEntryOutcome.paused:
        _showPaused();
      case OfferEntryOutcome.refused:
        await _afterEntryRefused();
      case OfferEntryOutcome.failed:
        await _afterEntryFailure(entry);
    }
  }

  Set<String> _refusedFor(String entry) => {
    for (final e in _refused.entries)
      if (e.value.contains(entry)) e.key,
  };

  void _remember(String entry, int n) {
    final next = List<String?>.of(_saved);
    while (next.length < OfferService.maxEntriesPerRequest) {
      next.add(null);
    }
    next[n - 1] = entry;
    _saved = next;
  }

  /// The rules refused the entry itself (not the network): a lock reached
  /// meanwhile, or this employee is no longer allowed — never "no internet".
  /// §7n: the open payment whose verify window lasts longest — named on the
  /// entry so the rules accept it after the request's own time.
  Offer? _entryOffer(Offer chosen, OfferCodeKind kind) {
    Offer? best;
    for (final o in OfferService.claimTargets(_open, chosen.id, kind)) {
      final end = o.verifyEndsAt;
      final bestEnd = best?.verifyEndsAt;
      if (best == null || (end != null && (bestEnd == null || end.isAfter(bestEnd)))) best = o;
    }
    return best;
  }

  Future<void> _afterEntryRefused() async {
    final locked = await widget.service.readLockedToday(
      businessId: _target.businessId,
      serverNow: widget.serverNow(),
    );
    if (!mounted) return;
    if (locked == true) {
      _lockedOut();
      return;
    }
    // Refused because the time ran out or the payment was taken meanwhile.
    if (_open.isEmpty) {
      if (_openAll.isNotEmpty) {
        _expired();
      } else {
        _finish(
          widget.isAmharic
              ? 'ክፍያው ተቀይሯል (በሌላ ጥያቄ ተወስዷል ወይም ለባለቤቱ ተልኳል)። ለባለቤቱ ይደውሉ 📞'
              : 'The payment changed (taken by another request or sent to the owner). Call the owner 📞',
        );
      }
      return;
    }
    _finish(
      widget.isAmharic
          ? 'ቁጥሩን መላክ አልተፈቀደም። ለባለቤቱ ይደውሉ 📞'
          : 'The number was not accepted. Call the owner 📞',
    );
  }

  /// A failed/timed-out entry may still have landed: check before saying so.
  Future<void> _afterEntryFailure(String entry) async {
    final am = widget.isAmharic;
    final read = await widget.service.readEntries(
      businessId: _target.businessId,
      requestId: _target.id,
    );
    if (!mounted) return;
    if (read == null) {
      setState(() {
        _busy = false;
        _needsReconcile = true;
        _message = am
            ? '$_noInternet ከዚያ [🔁 ድጋሚ] ይጫኑ (ቁጥሩን እንደገና አይጻፉ)።'
            : '$_noInternet Then tap [🔁 Retry] (do not type it again).';
      });
      return;
    }
    if (!read.pending) {
      _pop(OfferDialogResult(checkRequest: true, requestId: _target.id));
      return;
    }
    _saved = read.attempts;
    final n = OfferService.savedEntryNumber(_saved, entry);
    if (n != null) {
      await _claim(_PendingClaim(entry, n));
      return;
    }
    setState(() {
      _busy = false;
      _message = am ? '$_noInternet ቁጥሩ አልተላከም፤ እንደገና ይሞክሩ።' : '$_noInternet Not sent; try again.';
    });
  }

  /// The chosen payment first, then the other open ones, with this number
  /// only (owner 2026-10-31). One number = at most one try, however many
  /// payments it is checked on.
  Future<void> _claim(_PendingClaim pending) async {
    if (AppSession.employeePaused.value) {
      _showPaused(retry: pending);
      return;
    }
    final am = widget.isAmharic;
    final chosen = _selected;
    final kind = chosen?.codeKind ?? _open.firstOrNull?.codeKind;
    if (_listIncomplete || kind == null) {
      setState(() {
        _busy = false;
        _pendingClaim = null;
      });
      return; // the build shows "call the owner"
    }
    final snapshot = numberedOffers(_open);
    final targets = OfferService.claimTargets(
      _open,
      chosen?.id,
      kind,
      refused: _refusedFor(pending.entry),
    );
    if (targets.isEmpty) {
      setState(() {
        _busy = false;
        _pendingClaim = null;
        _message = am
            ? 'ይህ ቁጥር በዚህ ክፍያ ላይ አልገጠመም። ከደንበኛው ጋር ደግመው ያረጋግጡ።'
            : 'This number did not match this payment. Check again with the customer.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    _startChecking();
    final result = await widget.service.claimWithEntry(
      businessId: _target.businessId,
      requestId: _target.id,
      entryNumber: pending.entryNumber,
      targets: targets,
      serverNow: widget.serverNow(),
    );
    if (!mounted) return;
    if (result.outcome != OfferClaimOutcome.paused) {
      for (final id in result.refused) {
        (_refused[id] ??= <String>{}).add(pending.entry);
      }
    }
    switch (result.outcome) {
      case OfferClaimOutcome.paused:
        _showPaused(retry: pending);
      case OfferClaimOutcome.claimed:
        final claimedId = result.offerId;
        _lastCounter = null; // refunded by this claim: no longer the server's
        final view = _result;
        if (view != null) {
          // A left-over row, confirmed for [_target] in this same pop-up.
          if (claimedId != null) {
            view.confirmed[claimedId] = _target;
            final name = widget.service.hintFor(claimedId);
            if (name != null) view.names[claimedId] = name;
          }
          widget.onConfirmed?.call(_target, claimedId);
          _backToRows();
          return;
        }
        final others = snapshot.where((o) => o.id != claimedId).toList();
        if (claimedId == null || others.isEmpty) {
          _pop(OfferDialogResult(offerId: claimedId));
          return;
        }
        // Owner 2026-11-01: only THIS payment is confirmed — show each row;
        // 2026-11-02: the queue card turns ✅ now, not when the pop-up closes.
        widget.onConfirmed?.call(_target, claimedId);
        setState(() {
          _busy = false;
          _pendingClaim = null;
          _result = _ResultView(snapshot, {
            for (final o in snapshot)
              if (widget.service.hintFor(o.id) != null) o.id: widget.service.hintFor(o.id)!,
          })..confirmed[claimedId] = _target;
        });
      case OfferClaimOutcome.failed:
        setState(() {
          _busy = false;
          _pendingClaim = pending;
          _message = am
              ? '$_noInternet ከዚያ [🔁 ድጋሚ] ይጫኑ (ቁጥሩ እንደገና አይቆጠርም)።'
              : '$_noInternet Then tap [🔁 Retry] (not counted again).';
        });
      case OfferClaimOutcome.requestClosed:
        // Often: an earlier tap DID confirm it and only the answer was lost.
        _pop(OfferDialogResult(checkRequest: true, requestId: _target.id));
      case OfferClaimOutcome.expired:
        _expired();
      case OfferClaimOutcome.changed:
        setState(() {
          _busy = false;
          _pendingClaim = null;
          _message = am
              ? 'ክፍያው ተቀይሯል (በሌላ ጥያቄ ተወስዷል ወይም ለባለቤቱ ተልኳል)። ዝርዝሩን ይመልከቱ።'
              : 'The payment changed (taken by another request or sent to the owner). Check the list.';
        });
      case OfferClaimOutcome.notMatched:
        _pendingClaim = null;
        _controller.clear();
        final lastCounter = _lastCounter;
        if (lastCounter != null &&
            lastCounter.isLockedOn(OfferService.utcDay(widget.serverNow()))) {
          widget.service.markEntryLocked(widget.serverNow());
        }
        final left = _entriesLeft;
        if (left <= 0) {
          _noTriesLeft();
          return;
        }
        if (widget.service.isEntryLockedOn(widget.serverNow())) {
          _lockedOut();
          return;
        }
        setState(() {
          _busy = false;
          _message = am
              ? 'ቁጥሩ አልገጠመም። ደንበኛው ቁጥሩን ደግሞ ይመልከት። ቀሪ ሙከራ፦ $left'
              : 'No match. Ask the customer to check again. Tries left: $left';
        });
    }
  }

  void _noTriesLeft() {
    widget.onVerificationFailed?.call(_target, VerificationFailReason.triesUsed);
    _finish(
      widget.isAmharic
          ? 'ቁጥሩ አልገጠመም። በዚህ ጥያቄ ሙከራ አልቀረም። ለባለቤቱ ይደውሉ 📞'
          : 'No match. No tries left for this request. Call the owner 📞',
    );
  }

  void _finish(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
      _pendingClaim = null;
      _needsReconcile = false;
      _message = message;
    });
  }

  VoidCallback? get _primaryAction {
    if (_busy || _done) return null;
    if (_needsReconcile) return () => unawaited(_reconcile());
    if (AppSession.employeePaused.value) return null;
    if (_blocked || _selected == null) return null;
    final pending = _pendingClaim;
    if (pending != null) return () => unawaited(_claim(pending));
    return () => unawaited(_submit());
  }

  Widget _warningLine(String text, {Color color = AppColors.pending}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(Icons.warning_amber_rounded, size: 18, color: color),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color),
        ),
      ),
    ],
  );

  /// "⚠️ #1 and #2 …" — only for 2+ OPEN listed payments in one group (§7n).
  String? _sameCodeText(List<Offer> numbered, {Offer? only}) {
    var groups = sameCodeGroups(numbered);
    if (only != null) {
      final row = numbered.indexWhere((o) => o.id == only.id) + 1;
      groups = groups.where((g) => g.contains(row)).toList();
    }
    if (groups.isEmpty) return null;
    final am = widget.isAmharic;
    final rows = groups.map((g) => g.map((n) => '#$n').join(am ? ' እና ' : ' and ')).join(' · ');
    return am
        ? '$rows ተመሳሳይ የመጨረሻ 4 ቁጥር አላቸው። ደንበኛውን ስሙንና የከፈለበትን ሰዓት ይጠይቁ፤ ስሙን እርስዎ አይናገሩ።'
        : '$rows have the same last 4 digits. Ask the customer his name and the time he paid; never say the name yourself.';
  }

  List<Widget> _listStep(bool am) {
    final rows = numberedOffers(_open);
    return [
      _warningLine(am ? 'እነዚህ ክፍያዎች ገና አልተረጋገጡም።' : 'These payments are not verified yet.'),
      if (_sameCodeText(rows) != null) ...[
        const SizedBox(height: 6),
        _warningLine(_sameCodeText(rows)!, color: AppColors.error),
      ],
      const SizedBox(height: 6),
      Text(
        am ? 'ደንበኛው የከፈለበትን ክፍያ ይምረጡ።' : 'Choose the payment this customer made.',
        style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < rows.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '#${i + 1} · 👤 ${_nameOf(rows[i])} · ${_clockLine(rows[i].paidAt)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: ValueKey('offer_pick_${rows[i].id}'),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _selectedId = rows[i].id;
                        _message = null;
                      }),
                child: Text(am ? 'አረጋግጥ' : 'Verify'),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _codeStep(bool am, Offer chosen) {
    final isPhone = chosen.codeKind == OfferCodeKind.phone;
    final isAwash = chosen.bank == 'awash';
    final canType = !_done && _pendingClaim == null && !_needsReconcile && !_blocked &&
        !widget.service.isEntryLockedOn(widget.serverNow());
    final numbered = numberedOffers(_open);
    final number = numbered.indexWhere((o) => o.id == chosen.id) + 1;
    final who = _namesShown ? '#$number · 👤 ${_nameOf(chosen)} · ' : '';
    return [
      _warningLine(am ? 'ይህ ክፍያ ገና አልተረጋገጠም።' : 'This payment is not verified yet.'),
      if (_sameCodeText(numbered, only: chosen) != null) ...[
        const SizedBox(height: 6),
        _warningLine(_sameCodeText(numbered, only: chosen)!, color: AppColors.error),
      ],
      const SizedBox(height: 6),
      Text(
        '$who${formatBirr(chosen.amountMinor)} ${am ? 'ብር' : 'ETB'} · '
        '${am ? 'ክፍያ የደረሰበት ሰዓት፦' : 'Paid at'} ${_clockLine(chosen.paidAt)}',
        style: const TextStyle(fontSize: 13.5, color: AppColors.greyDark),
      ),
      // §7n: how long this payment can still be verified (request time or 10 min).
      Text(
        '⏱️ ${am ? 'ለማረጋገጥ የቀረው ጊዜ፦' : 'Time left to verify:'} '
        '${_mmss(claimableUntil(chosen, _target).difference(widget.serverNow()))}',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.pending),
      ),
      const SizedBox(height: 10),
      Text(
        isPhone && isAwash
            // O95 (owner 2026-11-20): Awash shows no payer phone/account — the code is
            // the last 4 digits of the Txn ID the customer's own SMS calls "Transaction ID".
            ? (am
                  ? 'አዋሽ፦ በደንበኛው SMS ውስጥ «Transaction ID» የሚለውን ቁጥር ይመልከቱ፤ የመጨረሻ 4 ቁጥሮቹን ያስገቡ።'
                  : 'Awash: look for "Transaction ID" in the customer\'s SMS and enter its last 4 digits.')
            : isPhone
            ? (am
                  ? 'ደንበኛው የከፈለበትን ስልክ/አካውንት የመጨረሻ 4 ቁጥሮች ያስገቡ።'
                  : 'Enter the last 4 digits of the phone/account the customer paid from.')
            : chosen.bank == 'boa'
            // O95 (owner 2026-11-20): BOA shows no payer phone/account — say
            // "receipt" clearly so an employee used to "last 4" is not confused.
            ? (am
                  ? 'አቢሲኒያ፦ ደንበኛው ያገኘውን የደረሰኝ ቁጥር (FT…) የመጨረሻ 2 ቁጥሮች ያስገቡ።'
                  : 'Abyssinia: enter the last 2 characters of the receipt number (FT…) the customer got.')
            : (am
                  ? 'ደንበኛው በSMS ያገኘውን የክፍያ ቁጥር (Reference) የመጨረሻ 2 ፊደላት/ቁጥሮች ያስገቡ።'
                  : 'Enter the last 2 letters/digits of the reference in the customer\'s SMS.'),
        style: const TextStyle(fontSize: 13.5, height: 1.4),
      ),
      if (canType || _pendingClaim != null) ...[
        const SizedBox(height: 10),
        TextField(
          key: ValueKey('offer_code_field_${chosen.codeKind.name}'),
          controller: _controller,
          enabled: canType && (!_busy || _reconciling),
          autofocus: true,
          maxLength: chosen.codeKind.length,
          keyboardType: isPhone ? TextInputType.number : TextInputType.visiblePassword,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            isPhone
                ? FilteringTextInputFormatter.digitsOnly
                : FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
          ],
          decoration: InputDecoration(
            // O95 (owner's words): the field's name for Awash.
            labelText: isPhone && isAwash
                ? (am ? 'የTxn ID መጨረሻ 4 ቁጥሮች' : 'Last 4 digits of the Txn ID')
                : null,
            hintText: isPhone ? '••••' : '••',
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    ];
  }

  /// Owner 2026-11-01/11-02 (phone test): every row in payment order (the
  /// choice list's numbers). Confirmed here → `#1 · 👤 name · ✅`; a left-over
  /// row keeps [አረጋግጥ] for an equal open request — the same one-card-per-
  /// payment share as the queue — and is verified right here. A payment that
  /// arrives while this is shown is added below.
  List<Widget> _resultStep(bool am, _ResultView view) {
    final rows = _resultRows(view);
    final now = widget.serverNow();
    final doneHere = {for (final r in view.confirmed.values) r.id};
    final open = widget
        .otherOpenRequests()
        .where((r) => !doneHere.contains(r.id) && widget.service.listCompleteFor(r.createdAt))
        .toList()
      ..sort((a, b) => a.queueNumber.compareTo(b.queueNumber));
    final share = assignOffersToRequests(open, widget.service.offers, now);
    final assigned = <String, PendingPayment>{
      for (final r in open)
        if (share[r.id] != null) share[r.id]!: r,
    };
    // Its own request in the queue's share; otherwise any open equal request
    // it names (two rows may then offer the same one — the customer's name
    // decides, and the rules take only one).
    PendingPayment? nextFor(Offer o) =>
        assigned[o.id] ??
        open.where((q) => offersForRequest([o], q).isNotEmpty && offerClaimableAt(o, q, now)).firstOrNull;
    // Locked today: a tap would only stop that request — "call owner" instead.
    final locked = _locked || widget.service.isEntryLockedOn(now);
    final anyLeft = rows.any((r) => !view.confirmed.containsKey(r.offer.id));
    return [
      if (anyLeft) ...[
        _warningLine(am ? '✅ የሌላቸው ክፍያዎች ገና አልተረጋገጡም።' : 'Payments without ✅ are not verified yet.'),
        const SizedBox(height: 8),
      ],
      for (final r in rows) ..._resultRow(am, r, view, locked ? null : nextFor(r.offer)),
    ];
  }

  /// Snapshot rows (numbers as in the choice list) + payments that arrived
  /// after the first claim, or were confirmed here outside it (next numbers).
  List<({int number, Offer offer})> _resultRows(_ResultView view) {
    final rows = <({int number, Offer offer})>[
      for (var i = 0; i < view.rows.length; i++) (number: i + 1, offer: view.rows[i]),
    ];
    final known = {for (final o in view.rows) o.id};
    final added = numberedOffers(
      widget.service.offers
          .where(
            (o) =>
                !known.contains(o.id) &&
                (view.confirmed.containsKey(o.id) ||
                    (o.isOpen &&
                        o.mode == OfferMode.lastFour &&
                        offersForRequest([o], _target).isNotEmpty)),
          )
          .toList(),
    );
    for (final o in added) {
      rows.add((number: rows.length + 1, offer: o));
    }
    return rows;
  }

  /// A name read before the claim stays (the listener may stop after it).
  /// After a claim the receipt's full name (O85, read once by the home tab).
  String _resultName(_ResultView view, Offer o) =>
      widget.service.receiptFor(o.id)?.payerName ??
      view.names[o.id] ??
      widget.service.hintFor(o.id) ??
      (widget.isAmharic ? 'ደንበኛ' : 'Customer');

  List<Widget> _resultRow(
    bool am,
    ({int number, Offer offer}) r,
    _ResultView view,
    PendingPayment? next,
  ) {
    final row = r.offer;
    final live = widget.service.offers.where((o) => o.id == row.id).firstOrNull ?? row;
    final mine = view.confirmed[row.id];
    final Widget status;
    if (mine != null) {
      // O85 (owner 2026-11-03): short receipt after the claim; full in history.
      final rc = widget.service.receiptFor(row.id);
      status = Text(
        [
          am ? 'ለጥያቄ #${mine.queueNumber}' : 'Request #${mine.queueNumber}',
          if (rc?.payerAccount != null) '📱 ${rc!.payerAccount}',
          if (rc != null) '🧾 …${rc.refTail}',
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, color: AppColors.blue),
      );
    } else if (live.status == OfferStatus.claimed) {
      status = Text(
        am ? '✅ በሌላ ጥያቄ ተረጋግጧል' : '✅ Confirmed on another request',
        style: const TextStyle(fontSize: 12.5, color: AppColors.blue),
      );
    } else if (next != null && live.isOpen && live.mode == OfferMode.lastFour) {
      status = Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          key: ValueKey('offer_continue_${row.id}'),
          onPressed: _busy ? null : () => _continueOn(live, next),
          child: Text(am ? 'አረጋግጥ · ጥያቄ #${next.queueNumber}' : 'Verify · request #${next.queueNumber}'),
        ),
      );
    } else {
      status = Text(
        am ? 'ለዚህ ክፍያ ክፍት ጥያቄ የለም · ለባለቤቱ ይደውሉ' : 'No open request for this payment · Call the owner',
        style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
      );
    }
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              '#${r.number} · 👤 ${_resultName(view, row)}',
              style: TextStyle(fontSize: 15, fontWeight: mine != null ? FontWeight.w800 : FontWeight.w600),
            ),
          ),
          if (mine != null) ...[
            const SizedBox(width: 8),
            Text(
              am ? '✅ ተረጋግጧል' : '✅ Confirmed',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.blue),
            ),
          ],
        ],
      ),
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 12, top: 2, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${formatBirr(row.amountMinor)} ${am ? 'ብር' : 'ETB'} · '
              '${PaymentInputSection.bankLabel(row.bank, am)} · ${_clockLine(row.paidAt)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
            ),
            const SizedBox(height: 2),
            status,
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final am = widget.isAmharic;
    final chosen = _selected;
    final result = _result;
    // The rows after a confirmation; a left-over row's code box hides them.
    final showRows = result != null && !_continuing;
    final blockedText = _blocked && !_done && !showRows
        ? (_listIncomplete
              ? (am
                    ? '📋 ብዙ ክፍያዎች ስላሉ ሁሉም አይታዩም። ለባለቤቱ ይደውሉ 📞'
                    : '📋 Too many payments to show them all. Call the owner 📞')
              : (am
                    ? 'አሁን የሚጸድቅ ክፍያ አይታይም። ለባለቤቱ ይደውሉ 📞'
                    : 'No payment to verify right now. Call the owner 📞'))
        : null;
    final paused = AppSession.employeePaused.value;
    final checking = _busy && !_reconciling;
    final since = _checkingSince;
    final slow = checking && since != null && DateTime.now().difference(since) >= _slowAfter;
    if (!_busy) _checkingSince = null;
    final List<Widget> body;
    if (showRows) {
      body = _resultStep(am, result!);
    } else if (_locked) {
      // Owner 2026-10-31: locked → the lock text only.
      body = [
        Text(
          _message ?? '',
          style: const TextStyle(fontSize: 14.5, height: 1.4, color: AppColors.error),
        ),
      ];
    } else {
      body = [
        if (_showList) ..._listStep(am) else if (chosen != null && !_done) ..._codeStep(am, chosen),
        if (_busy) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
          if (checking) ...[
            const SizedBox(height: 4),
            Text(
              slow
                  ? (am
                        ? '⏳ ማረጋገጫው ዘግይቷል፤ እያጣራን ነው… (ተረጋግጧል ብለው አይቁጠሩት)'
                        : '⏳ Verification is slow; still checking… (not confirmed yet)')
                  : (am ? 'ማረጋገጫው እየተፈተሸ ነው…' : 'Checking the verification…'),
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
          ],
        ],
        if (paused && !_done) ...[
          const SizedBox(height: 6),
          Text(
            EmployeePausedNotice.message(am),
            key: const ValueKey('offer_paused_message'),
            style: const TextStyle(fontSize: 13, color: AppColors.error),
          ),
        ],
        for (final text in [if (_message != null) _message!, if (blockedText != null) blockedText]) ...[
          const SizedBox(height: 6),
          Text(text, style: const TextStyle(fontSize: 13, color: AppColors.error)),
        ],
      ];
    }
    // Paused: the notice says "contact the owner", so the call stays reachable.
    final showCall = showRows || _locked || _done || _showList || _blocked || paused;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestClose());
      },
      child: AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: _title(_target, am),
        // The keyboard shrinks the dialog: the body scrolls, the buttons stay.
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: body,
          ),
        ),
        actions: [
          if (showCall)
            TextButton(
              onPressed: _busy ? null : widget.onCallOwner,
              child: Text(am ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call owner'),
            ),
          TextButton(
            onPressed: _busy ? null : () => unawaited(_requestClose()),
            child: Text(_continuing ? (am ? '← ዝርዝር' : '← List') : (am ? 'ዝጋ' : 'Close')),
          ),
          if (!showRows && !_done && !_locked && !_showList && !_blocked)
            ElevatedButton(
              key: const ValueKey('offer_code_submit'),
              onPressed: _primaryAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
              ),
              child: Text(
                (_pendingClaim != null || _needsReconcile)
                    ? (am ? '🔁 ድጋሚ' : '🔁 Retry')
                    : (am ? '✅ አረጋግጥ' : '✅ Verify'),
              ),
            ),
        ],
      ),
    );
  }
}
