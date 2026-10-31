import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/core/app_colors.dart';
import '../../models/entitlements.dart';
import '../../models/offer.dart';
import '../../models/payment_request.dart';
import '../../owner_screens/payment_premium_page.dart';
import '../../services/app_session.dart';
import '../../services/entitlements_service.dart';
import '../../services/firebase_service.dart';
import '../../services/input_validator.dart';
import '../../services/offer_service.dart';
import '../../services/payment_limit_exceeded_sheet.dart';
import '../../services/payment_request_service.dart';
import '../history/transaction_model.dart';
import '../history/transaction_detail_sheet.dart';
import '../shared_transaction_service.dart';
import 'pending_payment.dart';
import 'completed_transaction.dart';
import 'employee_payment_card.dart';
import 'offer_dialog.dart';
import 'payment_input_section.dart';
import 'pending_payment_card.dart';
import 'request_clock.dart';

/// PayBirr - Employee Home Tab
class EmployeeHomeTab extends StatefulWidget {
  final String employeeName;
  final String employeePhone;
  final bool isAmharic;
  final VoidCallback? onNavigateToHistory;

  const EmployeeHomeTab({
    super.key,
    required this.employeeName,
    required this.employeePhone,
    required this.isAmharic,
    this.onNavigateToHistory,
  });

  @override
  State<EmployeeHomeTab> createState() => _EmployeeHomeTabState();
}

class _EmployeeHomeTabState extends State<EmployeeHomeTab>
    with WidgetsBindingObserver {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  final GlobalKey<AnimatedListState> _pendingListKey =
      GlobalKey<AnimatedListState>();
  final List<PendingPayment> _pendingQueue = [];
  int _queueCounter = 0;
  // Task 6 §3m (owner 2026-10-25): one clock — 5 min, +5 at most twice,
  // server-counted (PendingPayment / PaymentRequest.expiryFor).
  Timer? _ticker;
  bool _waitDecisionDialogOpen = false;

  // O59: every request timer reads this clock, never DateTime.now().
  final RequestClock _clock = RequestClock();
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );
  Future<bool>? _clockSync;
  bool _wasBackgrounded = false;
  // Background, or back from it and not yet re-calibrated: no expiry or
  // wait decisions, so a clock changed in Settings cannot expire requests.
  bool _timersHeld = false;
  // Bumped on every background/resume, so a late re-sync cannot release a
  // newer hold.
  int _lifecycleGeneration = 0;
  // Ticks until the next re-sync try while a hold waits for server time.
  int _resyncCountdown = 0;
  static const int _resyncEveryTicks = 15;
  // Requests this screen cancelled/closed: restore must never bring them back.
  final Set<String> _closedRequestIds = {};
  // O65: first restore still running → loading row instead of an empty area.
  bool _restoring = true;

  // Limit stream subscription — UI ዝናብ ለ count changes
  StreamSubscription<int>? _countSub;
  StreamSubscription<bool>? _premiumSub;
  // Owner 2026-10-30: a queued server cancel is sent as soon as the internet returns.
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  StreamSubscription<Entitlements>? _entitlementsSub;

  final _transactionService = SharedTransactionService();
  final _entitlementsService = EntitlementsService();
  final _requestService = PaymentRequestService();
  // Task 6 B2-2: offers for this employee's open requests (one listener).
  final _offerService = OfferService();
  bool _offerDialogOpen = false;
  // Owner 2026-10-27: a new open offer opens its dialog by itself, once per
  // offer; after that only the card button reopens it. Static: this tab is
  // rebuilt on every tab switch (O83) and must not pop the same offer again.
  static final Set<String> _autoOpenedOfferIds = <String>{};
  static const int _autoOpenedMax = 200;
  // Owner 2026-10-29: a request whose verification failed shows "call owner"
  // this long, then leaves the queue (its server request is already closed).
  static const Duration _failedCardStays = Duration(minutes: 5);
  // "Is this the correct owner?" once per shop + owner per app session.
  static final Set<String> _ownerConfirmedKeys = <String>{};
  // Server cancels that could not be sent (offline): retried every
  // [_cancelRetryEvery] ticks and after a restart (saved on the phone).
  static const String _pendingCancelsKey = 'paybirr_pending_server_cancels_v1';
  static const int _pendingCancelsMax = 10;
  static const int _cancelRetryEvery = 15;
  // Process-wide: this tab is rebuilt on every tab switch (O83); loaded once.
  static final List<_PendingServerCancel> _pendingServerCancels = [];
  static Future<void>? _pendingCancelsLoad;
  static bool _retryingCancels = false;
  int _cancelRetryCountdown = _cancelRetryEvery;
  bool _autoOpenScheduled = false;
  // From the accepted invitation; for [📞 ለባለቤቱ ይደውሉ].
  String _ownerPhone = '';
  // Swiped away, Undo still possible: server cancel not sent yet.
  final Set<PendingPayment> _undoPendingCancels = {};

  bool _submitting = false;

  /// Task 6: chosen bank for the next request; cleared after each request.
  /// Pre-selected only when exactly one bank can be chosen (§3j).
  String? _selectedBank;

  /// §3k R4: banks the shop is entitled to ∩ banks the owner's phone captures.
  List<String> get _shopBanks {
    List<String> allowed;
    try {
      allowed = _entitlementsService
          .currentForBusiness(AppSession.businessId)
          .allowedBanks;
    } catch (e) {
      debugPrint('[EmployeeHomeTab] bank list read failed: ${e.runtimeType}');
      allowed = Entitlements.freeBanks;
    }
    return allowed.where(PaymentRequest.capturableBanks.contains).toList();
  }

  String? get _effectiveBank {
    final banks = _shopBanks;
    final chosen = _selectedBank;
    if (chosen != null && banks.contains(chosen)) return chosen;
    return banks.length == 1 ? banks.first : null;
  }

  int get _dailyLimit => _transactionService.currentLimit;
  bool get _isPremium => _transactionService.isPremium;

  void _showEntitlementsUnavailable() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.isAmharic ? 'የአገልግሎት መረጃ አልተጫነም። ኢንተርኔት አረጋግጠው ድጋሚ ይሞክሩ።' : 'Plan unavailable. Check your connection and retry; pending requests are kept.',
        ),
      ),
    );
  }

  Future<bool> _prepareEntitlements() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final generation = AppSession.scopeGeneration;
    final ready = await _transactionService.prepareEntitlements();
    if (!mounted) return false;
    if (!ready ||
        uid == null ||
        uid != FirebaseAuth.instance.currentUser?.uid ||
        generation != AppSession.scopeGeneration) {
      _showEntitlementsUnavailable();
      return false;
    }
    setState(() {});
    return true;
  }

  int get _activePendingCount {
    final now = _clock.now();
    return _pendingQueue.where((p) => p.holdsActiveSlotAt(now)).length;
  }

  @override
  void initState() {
    super.initState();
    // Bind the accepted employee invitation; never initialize a cached scope.
    unawaited(_transactionService.prepareEntitlements());
    WidgetsBinding.instance.addObserver(this);
    unawaited(_anchorClock());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _pendingCancelsLoad ??= _loadPendingServerCancels();
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen(
        (results) {
          if (results.any((r) => r != ConnectivityResult.none)) {
            unawaited(_retryServerCancels());
          }
        },
        onError: (Object e) =>
            debugPrint('⚠️ [EmployeeHomeTab] connectivity stream failed: ${e.runtimeType}'),
      );
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] connectivity listen failed: ${e.runtimeType}');
    }
    unawaited(_restorePendingRequests());
    _offerService.onChanged = _onOffersChanged;

    // Limit/Premium ሲቀየር UI ዳግም ይሳሉ (streak badge ያዘምናል)
    _countSub = _transactionService.paymentCountStream.listen((_) {
      if (mounted) setState(() {});
    });
    _premiumSub = _transactionService.isPremiumStream.listen((_) {
      if (mounted) setState(() {});
    });
    _entitlementsSub = _entitlementsService.stream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clock.resume();
      // inactive → resumed (dialog, notification shade) keeps any hold.
      if (!_wasBackgrounded) return;
      _wasBackgrounded = false;
      final generation = ++_lifecycleGeneration;
      unawaited(_resumeClock(generation));
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _lifecycleGeneration++;
      _clock.pause();
      _wasBackgrounded = true;
      _timersHeld = true;
      // No listener in the background (Spark quota); [_tick] restarts it.
      _offerService.stop();
    }
  }

  /// Android boot clock in ms (counts deep sleep, ignores clock changes),
  /// or null (old native build, error).
  Future<int?> _bootClockMs() async {
    try {
      return await _nativeChannel.invokeMethod<int>('elapsedRealtime');
    } catch (e) {
      debugPrint(
        '⚠️ [EmployeeHomeTab] boot clock unavailable: ${e.runtimeType}',
      );
      return null;
    }
  }

  /// Ties the current (correct, foreground) clock to the boot clock.
  Future<void> _anchorClock() async {
    final generation = _lifecycleGeneration;
    final bootMs = await _bootClockMs();
    // Backgrounded meanwhile: the phone clock may already have changed.
    if (bootMs == null ||
        _wasBackgrounded ||
        generation != _lifecycleGeneration) {
      return;
    }
    _clock.anchorToBootClock(bootMs);
  }

  /// The phone clock may have been changed in Settings while away. The boot
  /// clock answers locally (no internet); server time only as a fallback.
  Future<void> _resumeClock(int generation) async {
    final bootMs = await _bootClockMs();
    if (generation != _lifecycleGeneration) return;
    if (bootMs != null && _clock.restoreFromBootClock(bootMs)) {
      _timersHeld = false;
      if (mounted) setState(() {});
      // Refresh from the server when online (re-anchors on success).
      unawaited(_freshSync());
      return;
    }
    // No boot clock (old native build): wait for server time. Offline, the
    // hold stays and [_tick] retries.
    final ok = await _freshSync();
    if (generation != _lifecycleGeneration) return;
    if (ok) {
      _timersHeld = false;
    } else {
      _resyncCountdown = _resyncEveryTicks;
    }
  }

  /// A sync started before the pause is discarded; run a new one after it,
  /// unless the app went to the background again meanwhile.
  Future<bool> _freshSync() {
    final inFlight = _clockSync;
    if (inFlight == null) return _syncClock();
    final generation = _lifecycleGeneration;
    return inFlight.then((_) {
      if (_wasBackgrounded || generation != _lifecycleGeneration) {
        return false;
      }
      return _syncClock();
    });
  }

  /// O59: one forced ID-token refresh (no Firestore quota). Concurrent
  /// callers share the same attempt. False on failure (last offset kept).
  Future<bool> _syncClock() {
    return _clockSync ??= () async {
      final generation = _lifecycleGeneration;
      try {
        final offset = await _requestService.serverClockOffset();
        // Measured across a pause, or while in the background: stale.
        if (_wasBackgrounded || generation != _lifecycleGeneration) {
          return false;
        }
        if (offset == null) {
          debugPrint(
            '⚠️ [EmployeeHomeTab] server clock unknown; keeping last offset',
          );
          return false;
        }
        // Also shifts the boot-clock anchor into the server frame.
        _clock.setServerOffset(offset);
        if (mounted) setState(() {});
        return true;
      } finally {
        _clockSync = null;
      }
    }();
  }

  /// Held after resume without server time: retry every
  /// [_resyncEveryTicks] seconds while in the foreground.
  void _retryHeldSync() {
    if (_wasBackgrounded || _clockSync != null || _resyncCountdown <= 0) {
      return;
    }
    if (--_resyncCountdown > 0) return;
    final generation = _lifecycleGeneration;
    unawaited(
      _syncClock().then((ok) {
        if (generation != _lifecycleGeneration) return;
        if (ok) {
          _timersHeld = false;
        } else {
          _resyncCountdown = _resyncEveryTicks;
        }
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Undo is gone with the screen: free the server slots now.
    for (final payment in _undoPendingCancels) {
      unawaited(_cancelOnServer(payment));
    }
    _undoPendingCancels.clear();
    _ticker?.cancel();
    _offerService.onChanged = null;
    _offerService.stop();
    _offerService.dispose();
    _countSub?.cancel();
    _connectivitySub?.cancel();
    _premiumSub?.cancel();
    _entitlementsSub?.cancel();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    _clock.checkForClockChange();
    if (_timersHeld) {
      _retryHeldSync();
      return;
    }
    final now = _clock.now();
    if (_pendingServerCancels.isEmpty) {
      // Sent by another screen instance or after a restart: drop its card.
      if (_pendingQueue.any((p) => p.cancelPendingOffline)) _removeFinishedCancels();
    } else if (--_cancelRetryCountdown <= 0) {
      // Faster while a "⏳ cancelling" card is on screen.
      _cancelRetryCountdown =
          _pendingQueue.any((p) => p.cancelPendingOffline) ? 5 : _cancelRetryEvery;
      unawaited(_retryServerCancels());
    }
    _removeOldFailedCards(now);
    // Past expiry + grace nothing can match it any more: the card can go.
    for (final p in List.of(_pendingQueue)) {
      if (p.cancelPendingOffline && p.isExpiredAt(now)) _removeFromQueue(p);
    }
    PendingPayment? timedOut;
    setState(() {
      for (final p in _pendingQueue) {
        final isOpen =
            p.status == PendingPaymentStatus.waiting ||
            p.status == PendingPaymentStatus.awaitingDecision;
        if (isOpen && !p.verificationFailed && p.isExpiredAt(now)) {
          p.status = PendingPaymentStatus.expired;
        }
      }
      if (!_waitDecisionDialogOpen && !_offerDialogOpen) {
        for (final p in _pendingQueue) {
          if (p.isLifeOverAt(now)) {
            p.status = PendingPaymentStatus.awaitingDecision;
            timedOut = p;
            break;
          }
        }
      }
    });
    _syncOffers(now);
    final payment = timedOut;
    if (payment != null) _showWaitDecisionDialog(payment);
    // An offer that arrived while another dialog was open opens once it closes.
    _maybeAutoOpenOffer();
  }

  // ══════════════════════════════════════════════════════════════
  // Task 6 B2-2 — offers (STEP4-TASK6.md §3r, R7/R10)
  // ══════════════════════════════════════════════════════════════
  bool _isOpenRequest(PendingPayment p, DateTime now) =>
      p.businessId.isNotEmpty &&
      !p.verificationFailed &&
      !p.cancelPendingOffline &&
      (p.status == PendingPaymentStatus.waiting ||
          p.status == PendingPaymentStatus.awaitingDecision) &&
      !p.isExpiredAt(now);

  /// Listener only while a request is open; refreshed by [OfferService.sync].
  void _syncOffers(DateTime now) {
    final open = _pendingQueue.where((p) => _isOpenRequest(p, now)).toList();
    _offerService.sync(
      businessId: open.isEmpty ? '' : open.first.businessId,
      uid: FirebaseAuth.instance.currentUser?.uid ?? '',
      openRequestIds: {for (final p in open) p.id},
      serverNow: now,
    );
  }

  /// A claimed offer naming one of our requests (own claim or the owner's
  /// late-SMS auto-match) closes that request as paid.
  void _onOffersChanged() {
    if (!mounted) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      for (final o in _offerService.offers) {
        if (o.status != OfferStatus.claimed || o.claimedBy != uid) continue;
        for (final p in List.of(_pendingQueue)) {
          if (p.id == o.claimedRequestId) {
            unawaited(_applyServerConfirm(p, payerName: o.payerName));
          }
        }
      }
    }
    // An offer for one of our requests went to owner review → that request stops.
    final now = _clock.now();
    for (final p in List.of(_pendingQueue)) {
      if (_isOpenRequest(p, now) && _offerHint(p) == OfferCardHint.ownerReview) {
        _failVerification(p);
      }
    }
    setState(() {});
    _scheduleAutoOpen();
  }

  /// Owner 2026-10-29: this request can no longer be verified here. The card
  /// stops (no timer, no +5, no dialog) and says "call owner"; the server
  /// request is closed so it never meets a new payment or holds a slot.
  void _failVerification(PendingPayment p) {
    if (!p.markVerificationFailed(_clock.now())) return;
    if (mounted) setState(() {});
    unawaited(_cancelOnServer(p, silent: true));
  }

  void _removeOldFailedCards(DateTime now) {
    for (final p in List.of(_pendingQueue)) {
      final at = p.verificationFailedAt;
      if (at != null && now.difference(at) >= _failedCardStays) {
        _removeFromQueue(p);
      }
    }
  }

  /// Leaves the queue at once, no Undo (used for failed requests).
  void _removeFromQueue(PendingPayment p) {
    final index = _pendingQueue.indexOf(p);
    if (index == -1) return;
    _closedRequestIds.add(p.id);
    setState(() => _pendingQueue.removeAt(index));
    _pendingListKey.currentState?.removeItem(
      index,
      (context, animation) => _buildPendingCardAnimated(p, animation),
      duration: const Duration(milliseconds: 250),
    );
  }

  /// After the frame that shows the new card: never opens a dialog from
  /// inside a listener callback or a build.
  void _scheduleAutoOpen() {
    if (_autoOpenScheduled) return;
    _autoOpenScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoOpenScheduled = false;
      _maybeAutoOpenOffer();
    });
  }

  /// Opens only in the foreground, on this screen, with no other dialog or
  /// sheet on top and a trusted clock. Never calls the owner by itself: only
  /// a card that says "verify" opens.
  void _maybeAutoOpenOffer() {
    if (!mounted ||
        _offerDialogOpen ||
        _waitDecisionDialogOpen ||
        _timersHeld ||
        _wasBackgrounded) {
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final now = _clock.now();
    final target = autoOpenTarget(
      _pendingQueue.where((p) => _isOpenRequest(p, now)),
      _offerService.offers,
      mayOverflow: _offerService.mayOverflow,
      shownOfferIds: _autoOpenedOfferIds,
    );
    if (target == null || _offerHint(target) != OfferCardHint.open) return;
    // Marked before opening: closing the dialog never reopens it by itself.
    for (final o in offersForRequest(_offerService.offers, target)) {
      if (o.isOpen) _autoOpenedOfferIds.add(o.id);
    }
    while (_autoOpenedOfferIds.length > _autoOpenedMax) {
      _autoOpenedOfferIds.remove(_autoOpenedOfferIds.first);
    }
    unawaited(_offerArrivedFeedback());
    unawaited(_openOffer(target, auto: true));
  }

  /// Short vibration (follows the phone's touch-vibration setting). Sound is
  /// O82: SystemSound has no alert sound on Android.
  Future<void> _offerArrivedFeedback() async {
    try {
      await HapticFeedback.vibrate();
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] offer vibration failed: ${e.runtimeType}');
    }
  }

  OfferCardHint _offerHint(PendingPayment p) => offerHintFor(
    offersForRequest(_offerService.offers, p),
    mayOverflow: _offerService.mayOverflow,
    requestOpen: _isOpenRequest(p, _clock.now()),
  );

  /// [auto] = the pop-up: if the card no longer says "verify" it just
  /// returns — only the employee's own tap may call the owner.
  Future<void> _openOffer(PendingPayment payment, {bool auto = false}) async {
    if (_offerDialogOpen) return;
    final mine = offersForRequest(_offerService.offers, payment);
    final hint = _offerHint(payment);
    if (hint == OfferCardHint.ownerReview) _failVerification(payment);
    if (hint != OfferCardHint.open) {
      if (!auto) await _callOwner();
      return;
    }
    _offerDialogOpen = true;
    OfferDialogResult? result;
    try {
      result = await showOfferDialog(
        context: context,
        payment: payment,
        offers: mine,
        isAmharic: widget.isAmharic,
        service: _offerService,
        serverNow: _clock.now,
        onCallOwner: () => unawaited(_callOwner()),
        onVerificationFailed: () => _failVerification(payment),
      );
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] offer dialog failed: ${e.runtimeType}');
    } finally {
      _offerDialogOpen = false;
    }
    if (!mounted || result == null) return;
    await _applyServerConfirm(payment, payerName: result.payerName);
  }

  Future<void> _callOwner() async {
    final phone = _ownerPhone.trim();
    if (phone.isNotEmpty) {
      try {
        if (await launchUrl(Uri(scheme: 'tel', path: phone))) return;
      } catch (e) {
        debugPrint('⚠️ [EmployeeHomeTab] call owner failed: ${e.runtimeType}');
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          widget.isAmharic
              ? 'ለባለቤቱ ይደውሉ 📞 ${phone.isEmpty ? '' : phone}'
              : 'Call the owner 📞 ${phone.isEmpty ? '' : phone}',
        ),
      ),
    );
  }

  /// The SERVER confirmed this request (claim, ONE_TAP ✅ or auto-match) and
  /// already counted it in the 20/50 limit: no local limit check here.
  Future<void> _applyServerConfirm(
    PendingPayment payment, {
    String? payerName,
  }) async {
    if (!_pendingQueue.contains(payment) ||
        payment.status == PendingPaymentStatus.confirmed ||
        payment.status == PendingPaymentStatus.cancelled) {
      return;
    }
    setState(() => payment.status = PendingPaymentStatus.confirmed);
    _showConfirmedSnackBar(payment);
    // Direct insert, once per request: addTransaction would re-judge the
    // legacy local limit and could drop a payment the server confirmed.
    if (!_transactionService.allTransactions.any((t) => t.id == payment.id)) {
      _transactionService.addTransactionDirect(
        CompletedTransaction(
          id: payment.id,
          senderName:
              payerName ?? (widget.isAmharic ? 'ደንበኛ' : 'Customer'),
          // The reference never reaches an employee phone (privacy).
          refNumber: '—',
          bankTag: PaymentInputSection.bankLabel(payment.bank, widget.isAmharic),
          amount: payment.amount,
          time: DateTime.now(),
          cashierId: payment.cashierId,
          cashierName: payment.cashierName,
        ),
      );
    }
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    final index = _pendingQueue.indexOf(payment);
    if (index == -1) return;
    _closedRequestIds.add(payment.id);
    setState(() => _pendingQueue.removeAt(index));
    _pendingListKey.currentState?.removeItem(
      index,
      (context, animation) => _buildPendingCardAnimated(payment, animation),
      duration: const Duration(milliseconds: 300),
    );
  }

  /// Owner 2026-10-28: every server confirmation (ONE_TAP, LAST_FOUR, late-SMS
  /// auto-match) says so clearly. Amount only; it is the employee's own request.
  void _showConfirmedSnackBar(PendingPayment payment) {
    if (!mounted) return;
    final birr = formatBirr(payment.amountMinor);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.blue,
          duration: const Duration(seconds: 4),
          content: Text(
            widget.isAmharic
                ? '✅ የ $birr ብር ክፍያ ተረጋግጧል!'
                : '✅ Payment of $birr ETB confirmed!',
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
  }

  // ══════════════════════════════════════════════════════════════
  // Life ran out (Task 6 §3m) — [+5 ደቂቃ ጨምር] or [ጥያቄውን ሰርዝ] only.
  // No answer: the request simply ends (no silent waiting).
  // ══════════════════════════════════════════════════════════════
  Future<void> _showWaitDecisionDialog(PendingPayment payment) async {
    _waitDecisionDialogOpen = true;
    final canExtend = payment.canExtend;
    bool? extend;
    try {
      extend = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: AppColors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            // Owner 2026-10-26: which request this is, at a glance.
            title: Text(
              offerRequestLine(payment, widget.isAmharic),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            content: Text(
              widget.isAmharic
                  ? (canExtend
                        ? '⏱️ በ5 ደቂቃ ውስጥ ክፍያው አልደረሰም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞 ወይም [+5 ደቂቃ ጨምር] ይጫኑ።'
                        : '⏱️ ክፍያው አልደረሰም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞')
                  : (canExtend
                        ? '⏱️ The payment did not arrive within 5 minutes. If the customer paid, call the owner 📞 or tap [+5 min].'
                        : '⏱️ The payment did not arrive. If the customer paid, call the owner 📞'),
              style: const TextStyle(fontSize: 14.5, height: 1.4),
            ),
            actions: [
              if (canExtend)
                ElevatedButton(
                  key: const ValueKey('wait_decision_extend'),
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
                  ),
                  child: Text(widget.isAmharic ? '+5 ደቂቃ ጨምር' : '+5 min'),
                ),
              TextButton(
                key: const ValueKey('wait_decision_cancel'),
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  widget.isAmharic ? 'ጥያቄውን ሰርዝ' : 'Cancel request',
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      // No answer = the request ends by itself (server time); nothing to undo.
      debugPrint('⚠️ [EmployeeHomeTab] wait-decision dialog failed: $e');
    } finally {
      _waitDecisionDialogOpen = false;
    }
    if (!mounted) return;
    // The +5 grace ended while the dialog was open: say so, never stay silent.
    if (payment.status == PendingPaymentStatus.expired && extend == true) {
      _showTimeOver();
      return;
    }
    if (payment.status != PendingPaymentStatus.awaitingDecision) return;

    if (extend == true) {
      await _extendWait(payment);
    } else if (extend == false) {
      _cancelPendingPermanently(payment);
    }
  }

  /// O52: one bounded server read on open, so requests survive app close,
  /// reboot and background kills. No listener. Also run by pull-to-refresh.
  Future<void> _restorePendingRequests() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final generation = AppSession.scopeGeneration;
    try {
      if (uid == null) return;
      // O65: invitation read and server-clock read run in parallel.
      final results = await Future.wait<Object?>([
        FirebaseService.getAcceptedOwnerContact(uid),
        _syncClock(),
      ]);
      final contact = results.first as Map<String, String>?;
      final businessId = contact?['ownerBusinessId'] ?? '';
      if (businessId.isEmpty) return;
      _ownerPhone = contact?['ownerPhoneNumber'] ?? _ownerPhone;
      // O59: request times stay in server time; [_clock] is in that frame.
      if (!_clock.hasServerTime) {
        debugPrint(
          '⚠️ [EmployeeHomeTab] server clock unknown; using phone clock',
        );
      }
      final restored = await _requestService.loadActive(
        businessId: businessId,
        now: _clock.now,
      );
      // Requests cancelled offline before a restart must not come back;
      // online now, so send those cancels right away.
      await _pendingCancelsLoad;
      unawaited(_retryServerCancels());
      if (!mounted ||
          uid != FirebaseAuth.instance.currentUser?.uid ||
          generation != AppSession.scopeGeneration) {
        return;
      }
      final now = _clock.now();
      for (final request in restored) {
        if (_isKnownRequest(request.requestId)) continue;
        _queueCounter += 1;
        final payment = PendingPayment(
          id: request.requestId,
          businessId: businessId,
          amountMinor: request.amountMinor,
          note: request.note,
          bank: request.bank,
          queueNumber: _queueCounter,
          createdAt: request.createdAt,
          extensions: request.extensions,
          cashierId: widget.employeePhone,
          cashierName: widget.employeeName,
        );
        // Ran out while the app was closed and past the +5 grace: not shown.
        if (payment.isExpiredAt(now)) continue;
        setState(() => _pendingQueue.add(payment));
        _pendingListKey.currentState?.insertItem(
          _pendingQueue.length - 1,
          duration: const Duration(milliseconds: 300),
        );
      }
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] restore failed: ${e.runtimeType}');
    } finally {
      if (mounted && _restoring) setState(() => _restoring = false);
    }
  }

  /// On screen, waiting for Undo, or already cancelled/closed here.
  bool _isKnownRequest(String requestId) =>
      _closedRequestIds.contains(requestId) ||
      _pendingQueue.any((p) => p.id == requestId) ||
      _undoPendingCancels.any((p) => p.id == requestId) ||
      _pendingServerCancels.any((c) => c.requestId == requestId);

  /// Frees the server slot. Offline: the request stays off the queue and the
  /// cancel is retried (also after a restart) until the server has it, so a
  /// payment can never land on a request the employee removed (owner 2026-10-29).
  Future<void> _cancelOnServer(
    PendingPayment payment, {
    bool silent = false,
  }) async {
    _closedRequestIds.add(payment.id);
    if (payment.businessId.isEmpty) return;
    // Intent first: an app killed during the call still cancels after restart.
    final entry = await _queueServerCancel(payment);
    final result = await _requestService.cancelRequest(
      businessId: payment.businessId,
      requestId: payment.id,
    );
    if (result != PaymentRequestCancelResult.failed) {
      if (entry != null && _pendingServerCancels.remove(entry)) {
        await _savePendingServerCancels();
      }
      return;
    }
    debugPrint('⚠️ [EmployeeHomeTab] server cancel failed; queued for retry');
    if (!mounted || silent) return;
    _showCancelling(payment);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.orange.shade800,
        content: Text(
          widget.isAmharic
              ? 'ጥያቄውን መሰረዝ አልተሳካም። እባክዎ ኢንተርኔት ያረጋግጡ — ኢንተርኔት ሲገኝ ወዲያው ይሰረዛል።'
              : 'Could not cancel the request. Please check the internet — it is cancelled as soon as the internet returns.',
        ),
      ),
    );
  }

  /// Owner 2026-10-30: the card stays (or comes back) as "⏳ cancelling"
  /// until the server has the cancel — the queue never hides a request the
  /// server still holds.
  void _showCancelling(PendingPayment payment) {
    if (!_pendingServerCancels.any((c) => c.requestId == payment.id)) return;
    if (payment.isExpiredAt(_clock.now())) return;
    setState(() => payment.cancelPendingOffline = true);
    if (_pendingQueue.contains(payment)) return;
    setState(() => _pendingQueue.add(payment));
    _pendingListKey.currentState?.insertItem(
      _pendingQueue.length - 1,
      duration: const Duration(milliseconds: 250),
    );
  }

  /// "⏳ cancelling" cards whose cancel is no longer queued (done or dropped).
  void _removeFinishedCancels() {
    if (!mounted) return;
    for (final p in List.of(_pendingQueue)) {
      if (p.cancelPendingOffline &&
          !_pendingServerCancels.any((c) => c.requestId == p.id)) {
        _removeFromQueue(p);
      }
    }
  }

  Future<_PendingServerCancel?> _queueServerCancel(PendingPayment payment) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    await _pendingCancelsLoad;
    final entry = _PendingServerCancel(
      uid: uid,
      businessId: payment.businessId,
      requestId: payment.id,
      expiresAtMs: payment.expiresAt.millisecondsSinceEpoch,
    );
    _pendingServerCancels.removeWhere((c) => c.requestId == payment.id);
    _pendingServerCancels.add(entry);
    while (_pendingServerCancels.length > _pendingCancelsMax) {
      _pendingServerCancels.removeAt(0);
    }
    await _savePendingServerCancels();
    return entry;
  }

  /// Sends the queued cancels; drops those the server no longer needs
  /// (done, closed, other account, or past expiry + grace: nothing can match
  /// them any more). Stops at the first network failure (still offline).
  Future<void> _retryServerCancels() async {
    await _pendingCancelsLoad;
    if (_retryingCancels || _pendingServerCancels.isEmpty) return;
    _retryingCancels = true;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final nowMs = _clock.now().millisecondsSinceEpoch;
      final graceMs = PaymentRequest.expiryGrace.inMilliseconds;
      for (final c in List.of(_pendingServerCancels)) {
        if (c.uid != uid || nowMs > c.expiresAtMs + graceMs) {
          _pendingServerCancels.remove(c);
          continue;
        }
        final result = await _requestService.cancelRequest(
          businessId: c.businessId,
          requestId: c.requestId,
        );
        if (result == PaymentRequestCancelResult.failed) break;
        _pendingServerCancels.remove(c);
      }
      await _savePendingServerCancels();
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] cancel retry failed: ${e.runtimeType}');
    } finally {
      _retryingCancels = false;
      _removeFinishedCancels();
    }
  }

  static Future<void> _loadPendingServerCancels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingCancelsKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final item in list.take(_pendingCancelsMax)) {
        final c = _PendingServerCancel.fromJson(item);
        if (c != null && !_pendingServerCancels.any((x) => x.requestId == c.requestId)) {
          _pendingServerCancels.add(c);
        }
      }
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] pending cancels load failed: ${e.runtimeType}');
    }
  }

  static Future<void> _savePendingServerCancels() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_pendingServerCancels.isEmpty) {
        await prefs.remove(_pendingCancelsKey);
      } else {
        await prefs.setString(
          _pendingCancelsKey,
          jsonEncode([for (final c in _pendingServerCancels) c.toJson()]),
        );
      }
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] pending cancels save failed: ${e.runtimeType}');
    }
  }

  /// Sends every Undo-pending cancel now so its slot is free before a new
  /// request is created.
  Future<void> _flushUndoPendingCancels() async {
    if (_undoPendingCancels.isEmpty) return;
    final pending = _undoPendingCancels.toList();
    _undoPendingCancels.clear();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Future.wait(pending.map((p) => _cancelOnServer(p)));
  }

  void _showMaxActiveRequests() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.error,
        content: Text(
          widget.isAmharic
              ? 'በአንድ ጊዜ ከ ${Entitlements.maxConcurrentActiveRequestsPerEmployee} በላይ ንቁ የክፍያ ጥያቄዎች ማስገባት አይቻልም'
              : 'Maximum ${Entitlements.maxConcurrentActiveRequestsPerEmployee} active payment requests allowed at once',
        ),
      ),
    );
  }

  /// +5 only counts once the SERVER accepted it (matching on the owner's
  /// phone reads the same count). Bug #2 (owner review 2026-10-25): a failed
  /// +5 is never silent. Time over → card closes; network failure while
  /// time is left → card stays so +5 on the card can be tried again.
  final Set<String> _extending = {};
  Future<void> _extendWait(PendingPayment payment) async {
    if (payment.businessId.isEmpty) return;
    if (!payment.canExtend) {
      _expireWithNotice(payment);
      return;
    }
    if (!_extending.add(payment.id)) return;
    try {
      final result = await _requestService.extend(
        businessId: payment.businessId,
        requestId: payment.id,
      );
      if (!mounted) return;
      final next = result.extensions;
      if (next != null) {
        setState(() => payment.applyServerExtensions(next));
        return;
      }
      if (result.closed || payment.isExpiredAt(_clock.now())) {
        _expireWithNotice(payment);
        return;
      }
      _showSnack(
        widget.isAmharic
            ? 'ጊዜ መጨመር አልተቻለም። ኢንተርኔት አረጋግጠው በካርዱ ላይ +5 እንደገና ይጫኑ፣ ወይም ለባለቤቱ ይደውሉ 📞'
            : 'Could not add time. Check the internet and tap +5 on the card again, or call the owner 📞',
      );
    } finally {
      _extending.remove(payment.id);
    }
  }

  void _expireWithNotice(PendingPayment payment) {
    if (payment.status == PendingPaymentStatus.waiting ||
        payment.status == PendingPaymentStatus.awaitingDecision) {
      setState(() => payment.status = PendingPaymentStatus.expired);
    }
    _showTimeOver();
  }

  void _showTimeOver() {
    _showSnack(
      widget.isAmharic
          ? 'ጊዜው አልፏል። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞'
          : 'Time is over. If the customer paid, call the owner 📞',
    );
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.error,
        content: Text(text),
      ),
    );
  }

  /// Real-internet gate before a request is queued: network check first,
  /// then a server-only read of the accepted invitation (owner name/phone).
  /// Null = offline or owner unknown → the request is not created.
  Future<Map<String, String>?> _fetchOwnerContactOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (results.every((r) => r == ConnectivityResult.none)) return null;
      final uid = FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
      return await FirebaseService.getAcceptedOwnerContact(uid);
    } catch (e) {
      debugPrint(
        '⚠️ [EmployeeHomeTab] online/owner check failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  Future<void> _onRefresh() async {
    await _restorePendingRequests();
    if (mounted) setState(() {});
  }

  // ══════════════════════════════════════════════════════════════
  // Premium upgrade helper — ከ sheet ውስጥ ጠርቶ ፔጅ ይከፍታል
  // ══════════════════════════════════════════════════════════════
  void _openPremiumFlow() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentPremiumPage(
          isAmharic: widget.isAmharic,
          onFinished: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Pre-Submit Owner Verification Dialog (EMPLOYEE_VERIFICATION_UX.md)
  // ══════════════════════════════════════════════════════════════
  Future<bool> _showOwnerVerificationDialog(
    Map<String, String> contact, {
    required int amountMinor,
    required String bank,
    String note = '',
  }) async {
    // AppSession.fullName/phoneNumber are the EMPLOYEE's own profile —
    // never show them as the owner; the invitation is the source.
    final invitedShop = contact['ownerBusinessName'] ?? '';
    final shopName = invitedShop.isNotEmpty
        ? invitedShop
        : (AppSession.businessName.trim().isNotEmpty
              ? AppSession.businessName.trim()
              : (widget.isAmharic ? 'የሱቅ ስም' : 'Shop'));
    final ownerName = (contact['ownerName'] ?? '').isNotEmpty
        ? contact['ownerName']!
        : (widget.isAmharic ? 'የሱቅ ባለቤት' : 'Shop Owner');
    final ownerPhone = (contact['ownerPhoneNumber'] ?? '').isNotEmpty
        ? contact['ownerPhoneNumber']!
        : '—';

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.info_outline, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.isAmharic ? 'Owner ማረጋገጫ' : 'Owner Verification',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.isAmharic
                  ? 'የክፍያ ማሳወቂያ የሚደርስበት owner:'
                  : 'Payment request will be sent to owner:',
              style: TextStyle(fontSize: 13.5, color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.greyBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.greyLight),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.blue.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.business,
                          color: AppColors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shopName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ownerName,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[700],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      const Icon(Icons.phone, size: 15, color: Colors.grey),
                      const SizedBox(width: 8),
                      Text(
                        ownerPhone,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Task 6: what the customer must pay, and with which bank.
            Text(
              '${(amountMinor / 100).toStringAsFixed(2)} ${widget.isAmharic ? 'ብር' : 'ETB'}'
              ' · ${PaymentInputSection.bankLabel(bank, widget.isAmharic)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                note,
                style: TextStyle(fontSize: 13, color: Colors.grey[700]),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              widget.isAmharic
                  ? 'ይህ ትክክለኛው owner ነው?'
                  : 'Is this the correct owner?',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              widget.isAmharic ? 'አይ' : 'No',
              style: const TextStyle(color: AppColors.error),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.check_circle, size: 18),
            label: Text(widget.isAmharic ? 'አዎ አረጋግጫለሁ' : 'Yes, Confirm'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              foregroundColor: AppColors.white,
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  // ══════════════════════════════════════════════════════════════
  // Payment Input submit
  // ══════════════════════════════════════════════════════════════
  Future<void> _submitPayment() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final submitUid = FirebaseAuth.instance.currentUser?.uid;
    final submitGeneration = AppSession.scopeGeneration;
    try {
      final amountStr = _amountController.text.trim();

      // Parse amount
      final amount = InputValidator.parseAmount(amountStr);

      if (amount == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(
              widget.isAmharic
                  ? 'እባክዎ ትክክለኛ ቁጥር ያስገቡ'
                  : 'Please enter a valid number',
            ),
          ),
        );
        return;
      }

      final int amountMinor = (amount * 100).round();

      // Validate amount against MASTER_GUIDE §5.5.2 & D7 (10 ETB .. 50,000 ETB)
      if (!InputValidator.isValidAmount(amount) ||
          amountMinor < PaymentRequest.minAmountMinor ||
          amountMinor > PaymentRequest.maxAmountMinor) {
        String errorMsg;
        if (amountMinor < PaymentRequest.minAmountMinor) {
          errorMsg = widget.isAmharic
              ? 'የክፍያ መጠን ቢያንስ 10 ብር መሆን አለበት'
              : 'Amount must be at least 10 ETB';
        } else if (amountMinor > PaymentRequest.maxAmountMinor) {
          errorMsg = widget.isAmharic
              ? 'የክፍያ መጠን ከ 50,000 ብር በላይ ሊሆን አይችልም'
              : 'Amount cannot exceed 50,000 ETB';
        } else {
          errorMsg = widget.isAmharic
              ? 'እባክዎ ትክክለኛ የክፍያ መጠን ያስገቡ'
              : 'Please enter a valid amount';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(errorMsg),
          ),
        );
        return;
      }

      final bank = _effectiveBank;
      if (bank == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(
              widget.isAmharic
                  ? 'እባክዎ ደንበኛው የሚከፍልበትን ባንክ ይምረጡ'
                  : 'Please choose the bank the customer pays with',
            ),
          ),
        );
        return;
      }

      // Sanitize note (XSS prevention)
      final rawNote = _noteController.text.trim();
      final note = InputValidator.sanitizeText(rawNote);

      // ── Max 3 concurrent active PaymentRequests per employee (RDP §8.7) ──
      if (_activePendingCount >=
          Entitlements.maxConcurrentActiveRequestsPerEmployee) {
        _showMaxActiveRequests();
        return;
      }

      if (!await _prepareEntitlements()) return;
      if (!mounted) return;
      // ── Hard block — limit ሙሉ ────────────────────────────────
      final usedCount = _transactionService.usedCount;
      final limitCount = _dailyLimit;
      if (usedCount >= limitCount) {
        showPaymentLimitExceededSheet(
          context: context,
          isAmharic: widget.isAmharic,
          usedCount: usedCount,
          limitCount: limitCount,
          isPremium: _isPremium,
          onSeePlans: _openPremiumFlow,
          isHardBlock: true,
        );
        return;
      }

      // ── Soft warning — ከ 3 ቀሪ ሲቀር አስጠንቅቃ (ክፍያ ግን ይሄዳል) ──
      final remainingSlots = limitCount - usedCount;
      if (remainingSlots <= 3) {
        showPaymentLimitExceededSheet(
          context: context,
          isAmharic: widget.isAmharic,
          usedCount: usedCount,
          limitCount: limitCount,
          isPremium: _isPremium,
          onSeePlans: _openPremiumFlow,
          isHardBlock: false,
        );
        // Soft warning ላይ ክፍያ ይቀጥላል — return የለም
      }

      // ── Pre-submit Owner Verification Dialog (EMPLOYEE_VERIFICATION_UX.md) ──
      // ── Online only: offline must not create a request that goes nowhere ──
      final ownerContact = await _fetchOwnerContactOnline();
      if (!mounted) return;
      if (ownerContact == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(
              widget.isAmharic
                  ? 'ኢንተርኔት የለም ወይም የባለቤቱ መረጃ አልተገኘም። ጥያቄው አልተላከም — ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
                  : 'No internet or owner details unavailable. Request not sent — check the internet and try again.',
            ),
          ),
        );
        return;
      }
      _ownerPhone = ownerContact['ownerPhoneNumber'] ?? _ownerPhone;
      final requestBusinessId = ownerContact['ownerBusinessId'] ?? '';
      final requestConnectionId = ownerContact['connectionId'] ?? '';
      final requestOwnerUid = ownerContact['ownerUid'] ?? '';
      if (requestBusinessId.isEmpty ||
          requestConnectionId.isEmpty ||
          requestOwnerUid.isEmpty) {
        // Invitation sent before O52 carries no shop id.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(
              widget.isAmharic
                  ? 'የግብዣዎ መረጃ ያረጀ ነው። ባለቤቱ አስወግዶ እንደገና እንዲጋብዝዎ ይጠይቁ። ጥያቄው አልተላከም።'
                  : 'Your invitation is outdated. Ask the owner to remove and re-invite you. Request not sent.',
            ),
          ),
        );
        return;
      }

      // Owner 2026-10-29: asked once per shop + owner per app session (it
      // catches a wrong-shop invitation); "No" just returns, amount kept.
      final ownerKey = '$requestBusinessId|$requestOwnerUid';
      if (!_ownerConfirmedKeys.contains(ownerKey)) {
        final confirmed = await _showOwnerVerificationDialog(
          ownerContact,
          amountMinor: amountMinor,
          bank: bank,
          note: note,
        );
        if (!mounted || !confirmed) return;
        _ownerConfirmedKeys.add(ownerKey);
      }

      if (submitUid != FirebaseAuth.instance.currentUser?.uid ||
          submitGeneration != AppSession.scopeGeneration ||
          !await _prepareEntitlements()) {
        return;
      }
      if (!mounted) return;

      // ── O52: server first; only a saved request enters the queue ──
      await _flushUndoPendingCancels();
      await _retryServerCancels();
      if (!mounted) return;
      final createStartedAt = DateTime.now();
      final created = await _requestService.create(
        businessId: requestBusinessId,
        connectionId: requestConnectionId,
        ownerUid: requestOwnerUid,
        amountMinor: amountMinor,
        bank: bank,
        note: note,
      );
      if (!mounted) return;
      final requestId = created.requestId;
      if (requestId == null) {
        if (created.failure == PaymentRequestCreateFailure.noFreeSlot) {
          _showMaxActiveRequests();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.error,
              content: Text(
                widget.isAmharic
                    ? 'ጥያቄው አልተላከም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
                    : 'Request not sent. Check the internet and try again.',
              ),
            ),
          );
        }
        return;
      }
      // Saved, but the session changed meanwhile: it restores for its owner.
      if (submitUid != FirebaseAuth.instance.currentUser?.uid ||
          submitGeneration != AppSession.scopeGeneration) {
        return;
      }

      final createEndedAt = DateTime.now();
      // O59: never time a request with an unsynced phone clock if avoidable:
      // calibrate, else derive the offset from this request's server
      // createdAt (committed during the create call; error ≈ call time).
      DateTime? createdAt;
      if (!_clock.hasServerTime) await _syncClock();
      if (!_clock.hasServerTime) {
        createdAt = await _requestService.fetchCreatedAt(
          businessId: requestBusinessId,
          requestId: requestId,
        );
        if (createdAt == null) {
          debugPrint(
            '⚠️ [EmployeeHomeTab] server time unknown; timing on phone clock',
          );
        } else {
          final commitMid = createStartedAt.add(
            createEndedAt.difference(createStartedAt) ~/ 2,
          );
          _clock.setServerOffset(createdAt.difference(commitMid));
        }
      }
      if (!mounted ||
          submitUid != FirebaseAuth.instance.currentUser?.uid ||
          submitGeneration != AppSession.scopeGeneration) {
        return;
      }
      // Pull-to-refresh may already have restored this saved request.
      if (_isKnownRequest(requestId)) {
        _amountController.clear();
        _noteController.clear();
        setState(() => _selectedBank = null);
        FocusScope.of(context).unfocus();
        return;
      }

      // ── ወረፋ ላይ ጨምር ──────────────────────────────────────────
      _queueCounter += 1;
      final start = createdAt ?? _clock.now();
      final payment = PendingPayment(
        id: requestId,
        businessId: requestBusinessId,
        amountMinor: amountMinor,
        note: note, // Sanitized note
        bank: bank,
        queueNumber: _queueCounter,
        createdAt: start,
        // TODO(Firebase): cashierId ን ከ Firebase Auth UID ጋር ተካ
        cashierId: widget.employeePhone,
        cashierName: widget.employeeName,
      );

      setState(() => _pendingQueue.add(payment));
      _pendingListKey.currentState?.insertItem(
        _pendingQueue.length - 1,
        duration: const Duration(milliseconds: 300),
      );

      _amountController.clear();
      _noteController.clear();
      setState(() => _selectedBank = null);
      FocusScope.of(context).unfocus();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      } else {
        _submitting = false;
      }
    }
  }

  // ══════════════════════════════════════════════════════════════
  // Pending Queue helpers
  // ══════════════════════════════════════════════════════════════
  Widget _buildPendingCardAnimated(
    PendingPayment payment,
    Animation<double> animation,
  ) {
    return SizeTransition(
      sizeFactor: animation,
      axis: Axis.horizontal,
      child: FadeTransition(
        opacity: animation,
        child: PendingPaymentCard(
          payment: payment,
          now: _clock.now(),
          isAmharic: widget.isAmharic,
          onCancel: () {},
        ),
      ),
    );
  }

  /// O65: shown only until the first restore finishes.
  Widget _buildRestoringRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.isAmharic
                  ? 'የክፍያ ጥያቄዎችዎን በመጫን ላይ…'
                  : 'Loading your payment requests…',
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingItemBuilder(
    BuildContext context,
    int index,
    Animation<double> animation,
  ) {
    final payment = _pendingQueue[index];
    return SizeTransition(
      sizeFactor: animation,
      axis: Axis.horizontal,
      child: FadeTransition(
        opacity: animation,
        child: PendingPaymentCard(
          payment: payment,
          now: _clock.now(),
          isAmharic: widget.isAmharic,
          // A "⏳ cancelling" card has no ✕: it leaves when the server has the cancel.
          onCancel: () {
            if (payment.cancelPendingOffline) return;
            if (payment.verificationFailed) {
              _removeFromQueue(payment);
            } else {
              _cancelPending(index);
            }
          },
          onExtendWait: () => _extendWait(payment),
          offerHint: _offerHint(payment),
          onOffer: () => payment.verificationFailed
              ? unawaited(_callOwner())
              : unawaited(_openOffer(payment)),
        ),
      ),
    );
  }

  void _cancelPending(int index) {
    final removed = _pendingQueue[index];
    _undoPendingCancels.add(removed);
    setState(() => _pendingQueue.removeAt(index));
    _pendingListKey.currentState?.removeItem(
      index,
      (context, animation) => _buildPendingCardAnimated(removed, animation),
      duration: const Duration(milliseconds: 250),
    );

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        content: Text(widget.isAmharic ? 'ከወረፋ ተወግዷል' : 'Removed from queue'),
        action: SnackBarAction(
          label: widget.isAmharic ? 'መልስ' : 'Undo',
          onPressed: () {
            if (!mounted || !_undoPendingCancels.remove(removed)) return;
            if (_pendingQueue.any((p) => p.id == removed.id)) return;
            final at = index <= _pendingQueue.length
                ? index
                : _pendingQueue.length;
            setState(() => _pendingQueue.insert(at, removed));
            _pendingListKey.currentState?.insertItem(
              at,
              duration: const Duration(milliseconds: 250),
            );
          },
        ),
      ),
    );
    // A snackbar with an action may stay until dismissed (newer Flutter /
    // accessibility settings); close it after its intended 2 seconds.
    Future.delayed(const Duration(seconds: 3), controller.close);
    // Server cancel only once Undo is no longer possible (or earlier via
    // dispose / next submit, which take it out of the set first).
    unawaited(
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action &&
            _undoPendingCancels.remove(removed)) {
          return _cancelOnServer(removed);
        }
      }),
    );
  }

  /// [ይቅር] — removes the request for good: no Undo, never matched later.
  /// Only the employee's request is dropped; any real payment record stays
  /// on the owner's phone (Rule 6).
  void _cancelPendingPermanently(PendingPayment payment) {
    _closedRequestIds.add(payment.id);
    final index = _pendingQueue.indexOf(payment);
    payment.cancelByEmployee();
    if (payment.status == PendingPaymentStatus.cancelled) {
      unawaited(_cancelOnServer(payment));
    }
    if (index == -1) return;
    setState(() => _pendingQueue.removeAt(index));
    _pendingListKey.currentState?.removeItem(
      index,
      (context, animation) => _buildPendingCardAnimated(payment, animation),
      duration: const Duration(milliseconds: 250),
    );

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        content: Text(widget.isAmharic ? 'ጥያቄው ተሰርዟል' : 'Request cancelled'),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Helpers
  // ══════════════════════════════════════════════════════════════
  String _formatTime(DateTime dt) {
    final minute = dt.minute.toString().padLeft(2, '0');
    final isAM = dt.hour < 12;
    int hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final period = widget.isAmharic
        ? (isAM ? 'ጠዋት' : 'ከሰዓት')
        : (isAM ? 'AM' : 'PM');
    return '$hour12:$minute $period';
  }

  TransactionModel _toTransactionModel(CompletedTransaction t) {
    Bank bank;
    if (t.bankTag.toLowerCase().contains('tele') ||
        t.bankTag.contains('ቴሌብር')) {
      bank = Bank.telebirr;
    } else if (t.bankTag.toLowerCase().contains('cbe') ||
        t.bankTag.contains('ሲቢኢ')) {
      bank = Bank.cbe;
    } else {
      bank = Bank.telebirr;
    }

    TransactionStatus status;
    if (t.status == 'success') {
      status = TransactionStatus.success;
    } else if (t.status == 'pending') {
      status = TransactionStatus.expired;
    } else {
      status = TransactionStatus.failed;
    }

    return TransactionModel(
      id: t.id,
      senderName: t.senderName,
      senderPhone: '',
      amount: t.amount,
      dateTime: t.time,
      refNumber: t.refNumber,
      bank: bank,
      status: status,
      cashierName: t.cashierName,
    );
  }

  Widget _sectionTitle(String text, {Widget? trailing, double fontSize = 15}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: AppColors.black,
            letterSpacing: -0.2,
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  // ── Limit banner — ከ PaymentInputSection በላይ ──────────────────
  Widget _buildLimitBanner() {
    final used = _transactionService.usedCount;
    final limit = _dailyLimit;
    final remaining = (limit - used).clamp(0, limit);
    final isReached = used >= limit;
    final isWarning = !isReached && remaining <= 3;

    // Limit ሩቅ ከሆነ banner አያሳይ
    if (!isReached && !isWarning) return const SizedBox.shrink();

    final Color bannerColor = isReached
        ? const Color(0xFFFEE2E2)
        : const Color(0xFFFEF3C7);
    final Color textColor = isReached
        ? const Color(0xFF991B1B)
        : const Color(0xFF92400E);
    final Color borderColor = isReached
        ? const Color(0xFFFCA5A5)
        : const Color(0xFFFCD34D);
    final IconData iconData = isReached
        ? Icons.block_rounded
        : Icons.warning_amber_rounded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => showPaymentLimitExceededSheet(
          context: context,
          isAmharic: widget.isAmharic,
          usedCount: used,
          limitCount: limit,
          isPremium: _isPremium,
          onSeePlans: _openPremiumFlow,
          isHardBlock: isReached,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bannerColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              Icon(iconData, color: textColor, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isReached
                      ? (widget.isAmharic
                            ? 'የቀን ታሪክዎ ሞልቷል ($used/$limit) — ተጨማሪ ቀናት ለማግኘት ያሳድጉ'
                            : 'Storage full ($used/$limit) — upgrade for more capacity')
                      : (widget.isAmharic
                            ? '$remaining ክፍያ ብቻ ይቀራል ($used/$limit) — ተጨማሪ ለማግኘት ያሳድጉ'
                            : '$remaining payments left ($used/$limit) — upgrade for more'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: textColor.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Build
  // ══════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.blue,
      backgroundColor: AppColors.white,
      onRefresh: _onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Limit Banner (warning/block) ─────────────────────
            _buildLimitBanner(),

            // ── Payment Input ─────────────────────────────────────
            PaymentInputSection(
              amountController: _amountController,
              noteController: _noteController,
              onSubmit: _submitPayment,
              isSubmitting: _submitting,
              isAmharic: widget.isAmharic,
              banks: _shopBanks,
              selectedBank: _effectiveBank,
              onBankSelected: (bank) => setState(() => _selectedBank = bank),
            ),

            // ── Pending Queue ─────────────────────────────────────
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _pendingQueue.isEmpty
                  ? (_restoring
                        ? _buildRestoringRow()
                        : const SizedBox.shrink())
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 22),
                        _sectionTitle(
                          widget.isAmharic ? 'በመጠባበቅ ላይ' : 'Pending Queue',
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.blue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_pendingQueue.length}',
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          // Room for the offer button (178 overflowed).
                          height: 216,
                          child: AnimatedList(
                            key: _pendingListKey,
                            scrollDirection: Axis.horizontal,
                            initialItemCount: _pendingQueue.length,
                            itemBuilder: _pendingItemBuilder,
                          ),
                        ),
                      ],
                    ),
            ),

            // ── Completed Transactions ────────────────────────────
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _sectionTitle(
                  widget.isAmharic ? 'የተጠናቀቁ ክፍያዎች' : 'Completed Transactions',
                  fontSize: 13,
                ),
                GestureDetector(
                  onTap: () => widget.onNavigateToHistory?.call(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.blue.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.isAmharic ? 'ሁሉንም ይመልከቱ' : 'View All',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.blue,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: AppColors.blue,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_transactionService.successTransactions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text(
                    widget.isAmharic
                        ? 'ገና ምንም ክፍያ አልተጠናቀቀም'
                        : 'No completed payments yet',
                    style: const TextStyle(
                      color: AppColors.greyMedium,
                      fontSize: 12,
                    ),
                  ),
                ),
              )
            else
              ..._transactionService.successTransactions
                  .take(5)
                  .map(
                    (t) => EmployeePaymentCard(
                      senderName: t.senderName,
                      refNumber: t.refNumber,
                      amount: t.amount,
                      time: _formatTime(t.time),
                      bankType: t.bankTag,
                      isAmharic: widget.isAmharic,
                      onTap: () => TransactionDetailSheet.show(
                        context,
                        _toTransactionModel(t),
                        widget.isAmharic,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

/// A server cancel still to send (owner 2026-10-29). Ids only — no payment data.
class _PendingServerCancel {
  const _PendingServerCancel({
    required this.uid,
    required this.businessId,
    required this.requestId,
    required this.expiresAtMs,
  });

  final String uid;
  final String businessId;
  final String requestId;
  // Server frame (RequestClock); after this + grace nothing can match it.
  final int expiresAtMs;

  Map<String, Object> toJson() => {
    'u': uid,
    'b': businessId,
    'r': requestId,
    'e': expiresAtMs,
  };

  static _PendingServerCancel? fromJson(Object? json) {
    if (json is! Map) return null;
    final u = json['u'], b = json['b'], r = json['r'], e = json['e'];
    if (u is! String || b is! String || r is! String || e is! int) return null;
    if (u.isEmpty || b.isEmpty || r.isEmpty) return null;
    return _PendingServerCancel(uid: u, businessId: b, requestId: r, expiresAtMs: e);
  }
}
