import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/core/app_colors.dart';
import '../../models/offer.dart';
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

/// Owner 2026-10-27: the first open request whose card would say "verify"
/// and that has an open offer not yet auto-opened. Null = nothing new, or
/// the list may be cut off (call owner instead — never a pop-up).
PendingPayment? autoOpenTarget(
  Iterable<PendingPayment> openRequests,
  List<Offer> offers, {
  required bool mayOverflow,
  required Set<String> shownOfferIds,
}) {
  if (mayOverflow) return null;
  for (final p in openRequests) {
    final mine = offersForRequest(offers, p);
    if (offerHintFor(mine, mayOverflow: false, requestOpen: true) !=
        OfferCardHint.open) {
      continue;
    }
    if (mine.any((o) => o.isOpen && !shownOfferIds.contains(o.id))) return p;
  }
  return null;
}

class OfferDialogResult {
  const OfferDialogResult({this.payerName});

  /// Only from a ONE_TAP check; LAST_FOUR never shows a name.
  final String? payerName;
}

/// Returns a result only when the server confirmed the claim. Both dialogs
/// follow [service] live (review B2-2): a downgraded, reviewed or vanished
/// offer is never acted on from a stale snapshot.
Future<OfferDialogResult?> showOfferDialog({
  required BuildContext context,
  required PendingPayment payment,
  required List<Offer> offers,
  required bool isAmharic,
  required OfferService service,
  required DateTime Function() serverNow,
  required VoidCallback onCallOwner,
  VoidCallback? onVerificationFailed,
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
            onCallOwner: onCallOwner,
          )
        : _LastFourDialog(
            payment: payment,
            isAmharic: isAmharic,
            service: service,
            serverNow: serverNow,
            onCallOwner: onCallOwner,
            onVerificationFailed: onVerificationFailed,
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
    required this.onCallOwner,
  });

  final PendingPayment payment;
  final String offerId;
  final bool isAmharic;
  final OfferService service;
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
      !widget.service.mayOverflow;

  @override
  void initState() {
    super.initState();
    widget.service.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.service.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted || _closed) return;
    if (!_busy && _claimedForRequest(widget.service, widget.payment)) {
      _pop(const OfferDialogResult());
      return;
    }
    setState(() {});
  }

  void _pop([OfferDialogResult? result]) {
    if (_closed) return;
    _closed = true;
    Navigator.pop(context, result);
  }

  Future<void> _confirm() async {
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
      _pop(OfferDialogResult(payerName: name));
      return;
    }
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

  Future<void> _reject() async {
    if (!_usable(_live)) return;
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
    final message =
        _message ??
        (usable
            ? null
            : (am
                  ? 'ይህ ክፍያ ተቀይሯል። ዝግተው ካርዱን እንደገና ይጫኑ፣ ወይም ለባለቤቱ ይደውሉ 📞'
                  : 'This payment changed. Close and tap the card again, or call the owner 📞'));
    return PopScope(
      canPop: !_busy,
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
              if (message != null) ...[
                const SizedBox(height: 10),
                Text(message, style: const TextStyle(fontSize: 13, color: AppColors.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : widget.onCallOwner,
            child: Text(am ? '📞 ባለቤቱ' : '📞 Owner'),
          ),
          if (usable) ...[
            TextButton(
              key: const ValueKey('offer_one_tap_reject'),
              onPressed: _busy ? null : _reject,
              child: Text(
                am ? '❌ የእኔ አይደለም' : '❌ Not mine',
                style: const TextStyle(color: AppColors.error),
              ),
            ),
            ElevatedButton(
              key: const ValueKey('offer_one_tap_confirm'),
              onPressed: _busy ? null : _confirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
              ),
              child: Text(am ? '✅ አረጋግጥ' : '✅ Confirm'),
            ),
          ] else
            TextButton(
              onPressed: _busy ? null : () => _pop(),
              child: Text(am ? 'ዝጋ' : 'Close'),
            ),
        ],
      ),
    );
  }
}

class _LastFourDialog extends StatefulWidget {
  const _LastFourDialog({
    required this.payment,
    required this.isAmharic,
    required this.service,
    required this.serverNow,
    required this.onCallOwner,
    this.onVerificationFailed,
  });

  final PendingPayment payment;
  final bool isAmharic;
  final OfferService service;
  final DateTime Function() serverNow;
  final VoidCallback onCallOwner;

  /// No entry can verify this request any more (both tries wrong or locked
  /// today) → the request stops and its card says "call owner".
  final VoidCallback? onVerificationFailed;

  @override
  State<_LastFourDialog> createState() => _LastFourDialogState();
}

class _LastFourDialogState extends State<_LastFourDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  bool _closed = false;
  String? _message;
  // Entries the server holds for this request (read on open, review B2-2):
  // an entry already saved is retried as a claim, never typed again.
  int _knownEntries = 0;
  // The claim of a saved entry could not reach the server: retry it only.
  bool _claimPending = false;
  // The request (or a timed-out entry) could not be read: read it again.
  bool _needsReconcile = false;
  bool _done = false;
  // Owner 2026-10-29 (speed): the code can be typed while the request is read.
  bool _reconciling = false;
  // Offers every saved entry has already been tried on (and failed): the
  // next entry is tried alone on them (owner 2026-10-30, speed).
  final Set<String> _checkedOffers = {};
  EntryCounter? _lastCounter;
  OfferCodeKind? _kind;

  int get _entriesLeft => OfferService.maxEntriesPerRequest - _knownEntries;

  /// Live open LAST_FOUR offers for this request, newest first.
  List<Offer> get _open => offersForRequest(widget.service.offers, widget.payment)
      .where((o) => o.isOpen && o.mode == OfferMode.lastFour)
      .toList(growable: false);

  bool get _blocked => widget.service.mayOverflow || _open.isEmpty;

  /// Kind to ask for: the chosen one while it still exists, else the oldest
  /// offer's. Both kinds present → the employee picks (review B2-2).
  OfferCodeKind? get _effectiveKind {
    final kinds = _open.map((o) => o.codeKind).toSet();
    if (kinds.isEmpty) return null;
    final chosen = _kind;
    if (chosen != null && kinds.contains(chosen)) return chosen;
    return _open.last.codeKind;
  }

  @override
  void initState() {
    super.initState();
    widget.service.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_reconcile());
    });
  }

  @override
  void dispose() {
    widget.service.removeListener(_onChange);
    _controller.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted || _closed) return;
    if (!_busy && _claimedForRequest(widget.service, widget.payment)) {
      _pop(const OfferDialogResult());
      return;
    }
    setState(() {});
  }

  void _pop([OfferDialogResult? result]) {
    if (_closed) return;
    _closed = true;
    Navigator.pop(context, result);
  }

  /// Reads the request: closed → done; earlier entries → try them as claims.
  Future<void> _reconcile() async {
    final am = widget.isAmharic;
    setState(() {
      _busy = true;
      _reconciling = true;
      _message = null;
    });
    // Both reads start at once (no extra wait for the lock check).
    final readFuture = widget.service.readEntries(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
    );
    final lockedFuture = widget.service.readLockedToday(
      businessId: widget.payment.businessId,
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
        _message = am
            ? 'ኢንተርኔት አረጋግጠው [🔁 ድጋሚ] ይጫኑ።'
            : 'Check the internet and tap [🔁 Retry].';
      });
      return;
    }
    _needsReconcile = false;
    if (!read.pending) {
      _finish(am ? 'ጥያቄው ተዘግቷል።' : 'The request is closed.');
      return;
    }
    _knownEntries = read.entries;
    if (read.entries > 0) {
      // A saved entry may still be right: claiming needs no new entry.
      await _claim();
    } else if (locked == true ||
        (locked == null && widget.service.isEntryLockedOn(widget.serverNow()))) {
      _lockedOut();
    } else if (mounted) {
      setState(() => _busy = false);
    }
  }

  /// Owner 2026-10-29: locked today (5 wrong / 3 in a row) → no code box;
  /// this request stops and the card says "call owner".
  void _lockedOut() {
    widget.service.markEntryLocked(widget.serverNow());
    widget.onVerificationFailed?.call();
    _controller.clear();
    _finish(
      widget.isAmharic
          ? '🔒 ዛሬ ብዙ ጊዜ ስለተሳሳቱ የ4-ቁጥር ማረጋገጫ ተቆልፏል (እስከ ጠዋቱ 3:00)። 📞 ለባለቤቱ ይደውሉ'
          : '🔒 4-digit verification is locked for today (until 03:00) after too many wrong entries. 📞 Call the owner',
    );
  }

  Future<void> _submit() async {
    final am = widget.isAmharic;
    final kind = _effectiveKind;
    if (kind == null || _blocked) return;
    final entry = Offer.normalizeEntry(_controller.text, kind);
    if (entry == null) {
      setState(
        () => _message = kind == OfferCodeKind.phone
            ? (am ? '4 ቁጥሮች (0–9) ያስገቡ።' : 'Enter 4 digits (0–9).')
            : (am ? '2 ፊደላት ወይም ቁጥሮች ያስገቡ።' : 'Enter 2 letters or digits.'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final saved = await widget.service.enterCode(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
      entry: entry,
      serverNow: widget.serverNow(),
    );
    if (!mounted) return;
    switch (saved.outcome) {
      case OfferEntryOutcome.saved:
        _controller.clear();
        _knownEntries = OfferService.maxEntriesPerRequest - saved.entriesLeftOnRequest;
        _lastCounter = saved.counter;
        await _claim();
      case OfferEntryOutcome.locked:
        _lockedOut();
      case OfferEntryOutcome.noAttemptsLeft:
        // Both entries exist: they may still match an offer → try them.
        _knownEntries = OfferService.maxEntriesPerRequest;
        await _claim();
      case OfferEntryOutcome.closed:
        _finish(am ? 'ጥያቄው ተዘግቷል።' : 'The request is closed.');
      case OfferEntryOutcome.failed:
        await _afterEntryFailure();
    }
  }

  /// A failed/timed-out entry may still have landed: check before saying so.
  Future<void> _afterEntryFailure() async {
    final am = widget.isAmharic;
    final before = _knownEntries;
    final read = await widget.service.readEntries(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
    );
    if (!mounted) return;
    if (read == null) {
      setState(() {
        _busy = false;
        _needsReconcile = true;
        _message = am
            ? 'ቁጥሩ መድረሱ አልታወቀም። ኢንተርኔት አረጋግጠው [🔁 ድጋሚ] ይጫኑ (ቁጥሩን እንደገና አይጻፉ)።'
            : 'Unknown whether it was sent. Check the internet and tap [🔁 Retry] (do not type it again).';
      });
      return;
    }
    if (!read.pending) {
      _finish(am ? 'ጥያቄው ተዘግቷል።' : 'The request is closed.');
      return;
    }
    _knownEntries = read.entries;
    if (read.entries > before) {
      _controller.clear();
      await _claim();
      return;
    }
    setState(() {
      _busy = false;
      _message = am
          ? 'ቁጥሩ አልተላከም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
          : 'Not sent. Check the internet and try again.';
    });
  }

  Future<void> _claim() async {
    final am = widget.isAmharic;
    final candidates = _open;
    if (widget.service.mayOverflow || candidates.isEmpty) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _claimPending = false;
      });
      return; // the build shows "call the owner"
    }
    setState(() => _busy = true);
    final outcome = await widget.service.claimWithCode(
      businessId: widget.payment.businessId,
      requestId: widget.payment.id,
      candidates: candidates,
      serverNow: widget.serverNow(),
      latestEntry: _knownEntries,
      latestOnlyFor: _checkedOffers,
    );
    if (!mounted) return;
    switch (outcome) {
      case OfferClaimOutcome.claimed:
        _pop(const OfferDialogResult());
      case OfferClaimOutcome.failed:
        setState(() {
          _busy = false;
          _claimPending = true;
          _message = am
              ? 'ቁጥሩ ተመዝግቧል፤ ማረጋገጥ ግን አልተቻለም። ኢንተርኔት አረጋግጠው [🔁 ድጋሚ] ይጫኑ።'
              : 'Saved, but could not confirm. Check the internet and tap [🔁 Retry].';
        });
      case OfferClaimOutcome.notMatched:
        _claimPending = false;
        _checkedOffers.addAll(candidates.map((o) => o.id));
        final left = _entriesLeft;
        // The wrong entry just saved may have reached 3 in a row / 5 today.
        final lastCounter = _lastCounter;
        if (lastCounter != null &&
            lastCounter.isLockedOn(OfferService.utcDay(widget.serverNow()))) {
          widget.service.markEntryLocked(widget.serverNow());
        }
        if (left > 0 && widget.service.isEntryLockedOn(widget.serverNow())) {
          _lockedOut();
          return;
        }
        if (left <= 0) {
          widget.onVerificationFailed?.call();
          _finish(
            am
                ? 'ቁጥሩ አልገጠመም። በዚህ ጥያቄ ሙከራ አልቀረም። ለባለቤቱ ይደውሉ 📞'
                : 'No match. No tries left for this request. Call the owner 📞',
          );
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

  void _finish(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
      _claimPending = false;
      _needsReconcile = false;
      _message = message;
    });
  }

  VoidCallback? get _primaryAction {
    if (_busy || _done) return null;
    if (_needsReconcile) return () => unawaited(_reconcile());
    if (_blocked) return null;
    if (_claimPending) return () => unawaited(_claim());
    return () => unawaited(_submit());
  }

  @override
  Widget build(BuildContext context) {
    final am = widget.isAmharic;
    final kind = _effectiveKind;
    final kinds = _open.map((o) => o.codeKind).toSet();
    final isPhone = kind != OfferCodeKind.reference;
    // Known locked today → no code box, not even while the request is read.
    final canType = !_done && !_claimPending && !_needsReconcile && !_blocked && kind != null &&
        !widget.service.isEntryLockedOn(widget.serverNow());
    final blockedText = _blocked && !_done
        ? (am
              ? 'አሁን የሚጸድቅ ክፍያ አይታይም። ለባለቤቱ ይደውሉ 📞'
              : 'No payment to verify right now. Call the owner 📞')
        : null;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: _title(widget.payment, am),
        // The keyboard shrinks the dialog: scroll instead of overflowing.
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _paidAtLine(_open.lastOrNull, am),
                style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
              ),
              if (kinds.length > 1 && canType) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final k in OfferCodeKind.values)
                      ChoiceChip(
                        label: Text(
                          k == OfferCodeKind.phone
                              ? (am ? '📱 ስልክ · 4 ቁጥር' : '📱 Phone · 4 digits')
                              : (am ? '🧾 Reference · 2' : '🧾 Reference · 2'),
                        ),
                        selected: kind == k,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() {
                                _kind = k;
                                _controller.clear();
                              }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Text(
                isPhone
                    ? (am
                          ? 'ለማጽደቅ ደንበኛው የከፈለበትን ስልክ (ወይም አካውንት) የመጨረሻ 4 ቁጥሮች ይጠይቁና ያስገቡ (0–9)።'
                          : 'Ask the customer for the last 4 digits of the phone (or account) he paid from (0–9).')
                    : (am
                          ? 'ደንበኛው በSMS ያገኘውን የክፍያ ቁጥር (Reference) የመጨረሻ 2 ፊደላት/ቁጥሮች ያስገቡ።'
                          : 'Enter the last 2 letters/digits of the reference in the customer\'s SMS.'),
                style: const TextStyle(fontSize: 13.5, height: 1.4),
              ),
              if (canType) ...[
                const SizedBox(height: 10),
                TextField(
                  key: ValueKey('offer_code_field_${kind!.name}'),
                  controller: _controller,
                  enabled: !_busy || _reconciling,
                  autofocus: true,
                  maxLength: kind!.length,
                  keyboardType: isPhone ? TextInputType.number : TextInputType.visiblePassword,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    isPhone
                        ? FilteringTextInputFormatter.digitsOnly
                        : FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                  ],
                  decoration: InputDecoration(
                    hintText: isPhone ? '••••' : '••',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              for (final text in [if (_message != null) _message!, if (blockedText != null) blockedText]) ...[
                const SizedBox(height: 6),
                Text(text, style: const TextStyle(fontSize: 13, color: AppColors.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : widget.onCallOwner,
            child: Text(am ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call owner'),
          ),
          TextButton(
            onPressed: _busy ? null : () => _pop(),
            child: Text(am ? 'ዝጋ' : 'Close'),
          ),
          if (!_done)
            ElevatedButton(
              key: const ValueKey('offer_code_submit'),
              onPressed: _primaryAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
              ),
              child: Text(
                (_claimPending || _needsReconcile)
                    ? (am ? '🔁 ድጋሚ' : '🔁 Retry')
                    : (am ? 'አረጋግጥ' : 'Verify'),
              ),
            ),
        ],
      ),
    );
  }
}
