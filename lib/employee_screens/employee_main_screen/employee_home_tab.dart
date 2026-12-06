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
import '../../services/app_session.dart';
import '../../services/employee_confirmed_history.dart';
import '../../services/local_history_range.dart';
import '../../services/entitlements_service.dart';
import '../../services/firebase_service.dart';
import '../../services/input_validator.dart';
import '../../services/offer_service.dart';
import '../../services/payment_request_service.dart';
import '../../services/plan_hint.dart';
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

  /// Owner 2026-11-01 (§7l): the tab is kept alive (IndexedStack). While
  /// another tab is shown it does no per-second redraw and opens no dialog.
  final bool isActive;

  /// A payment waits for verification while this tab is hidden (badge).
  final ValueChanged<bool>? onAttentionChanged;

  /// [ክፈት] on the "payment waiting" message: show this tab.
  final VoidCallback? onRequestShow;

  /// Owner 2026-11-08: pull-to-refresh or a request the server refused
  /// asks the main screen to check the connection (removed → notice).
  final VoidCallback? onConnectionCheck;

  const EmployeeHomeTab({
    super.key,
    required this.employeeName,
    required this.employeePhone,
    required this.isAmharic,
    this.onNavigateToHistory,
    this.isActive = true,
    this.onAttentionChanged,
    this.onRequestShow,
    this.onConnectionCheck,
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
  // Open offers that actually arrived for each active card (requestId -> offerIds).
  // History's local `expired` section records ONLY cards whose payment arrived
  // and expired unverified — never requests where no payment arrived.
  final Map<String, Set<String>> _arrivedOfferIds = {};
  final Set<String> _recordedExpiredOfferIds = {};
  // O65: first restore still running → loading row instead of an empty area.
  bool _restoring = true;

  // Limit stream subscription — UI ዝናብ ለ count changes
  StreamSubscription<int>? _countSub;
  StreamSubscription<bool>? _premiumSub;
  // Owner 2026-10-30: a queued server cancel is sent as soon as the internet returns.
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  StreamSubscription<Entitlements>? _entitlementsSub;

  final _transactionService = SharedTransactionService();
  final _history = EmployeeConfirmedHistory.instance;
  late final String _homeUid;
  late final int _homeGeneration;

  bool get _historySessionCurrent => _homeUid.isNotEmpty &&
      _homeGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'employee' && !AppSession.signedOutOnDevice &&
      AppSession.authUid == _homeUid &&
      FirebaseAuth.instance.currentUser?.uid == _homeUid;

  EmployeeHistoryScope? get _historyScope =>
      _historySessionCurrent ? _history.verifiedScope : null;
  EmployeeHistoryScope? get _displayHistoryScope =>
      _historySessionCurrent ? _history.scope : null;
  static String _lockRestoreScope = '';
  static bool _hadOpenRequestsBeforeLock = false;

  void _learnHistoryClock() {
    final scope = _historyScope;
    if (scope != null && _clock.hasServerTime) _history.learnServerTime(scope, _clock.now());
  }

  void _onHistoryChanged() {
    final scope = _historyScope;
    if (!identical(scope, _knownScope)) _resetKnownRequests(scope);
    if (mounted) setState(() {});
  }

  bool _outcomeIsCurrent(String shop, EmployeeHistoryScope? captured) {
    if (!_historySessionCurrent) return false;
    final current = _historyScope;
    return captured == null
        ? current == null || current.shop == shop
        : captured.shop == shop && identical(captured, current);
  }
  final _entitlementsService = EntitlementsService();
  final _requestService = PaymentRequestService();
  // Task 6 B2-2: offers for this employee's open requests (one listener).
  final _offerService = OfferService();
  bool _offerDialogOpen = false;
  // Owner 2026-10-27: a new open offer opens its dialog by itself, once per
  // offer; after that only the card button reopens it. Static: this tab is
  // rebuilt on every tab switch (O83) and must not pop the same offer again.
  // Keys: [offerShownKey] (payment + request, owner 2026-11-03).
  static final Set<String> _autoOpenedOfferIds = <String>{};
  static const int _autoOpenedMax = 200;
  // Owner 2026-10-29: a request whose verification failed shows "call owner"
  // this long, then leaves the queue (its server request is already closed).
  // §7n: an offer published at the very end of a request's grace can reach
  // this phone a little later — the request waits this long for it.
  static const Duration _offerLag = Duration(seconds: 30);
  static const int _pastCardsMax = 6;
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

  /// O134 (owner 2026-11-21): what the bank row shows — the server's answer
  /// for the bound shop; before it, this employee's last server-confirmed
  /// plan (display only); otherwise "checking". «ክፍያ ጠብቅ» still waits for
  /// the server ([_prepareEntitlements]) and the rules check the bank again.
  EmployeePlanView get _planView {
    try {
      final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      return _entitlementsService.employeePlanView(
        uid: uid == AppSession.authUid ? uid : '',
        boundBusinessId: AppSession.businessId,
      );
    } catch (e) {
      debugPrint('[EmployeeHomeTab] plan view failed: ${e.runtimeType}');
      return EmployeePlanView.checking;
    }
  }

  bool get _planConfirmed => _planView.state == PlanDisplayState.confirmed;

  /// Banks the shown plan allows (nothing known: Free banks only).
  List<String> get _allowedBanks => _planView.plan.allowedBanks;

  /// O163: plan-allowed banks minus owner-disabled banks.
  List<String> get _effectiveAllowedBanks => _planView.plan.effectiveAllowedBanks;

  /// §3k R4 + O163: banks the shop is entitled to and enabled by the owner ∩
  /// banks the owner's phone captures. Only these can be chosen.
  List<String> get _shopBanks => _effectiveAllowedBanks
      .where(PaymentRequest.capturableBanks.contains)
      .toList();

  /// O95 (owner 2026-11-20): shown with a small grey lock (plan does not
  /// allow them); a tap only says "contact the owner".
  /// O134: while the plan is unknown these show "checking" instead.
  List<String> get _lockedBanks => _planView.state == PlanDisplayState.checking
      ? const <String>[]
      : PaymentInputSection.lockedBanksFor(_allowedBanks);

  /// O163: banks allowed by the plan but turned OFF by the owner.
  List<String> get _disabledBanks => _planView.state == PlanDisplayState.checking
      ? const <String>[]
      : PaymentInputSection.disabledBanksFor(
          _allowedBanks,
          _planView.plan.disabledBanks,
        );

  /// O134: Premium-only banks while nothing about the plan is known yet.
  List<String> get _checkingBanks =>
      _planView.state == PlanDisplayState.checking
      ? PaymentInputSection.lockedBanksFor(_allowedBanks)
      : const <String>[];

  // O134 (ለ): a failed plan bind (weak network, offline start) is tried
  // again a few times and when the internet returns — never polled. Offline
  // attempts fail before the server (0 reads); a successful bind is kept
  // and later calls reuse it (0 reads).
  static const List<Duration> _planRetryDelays = <Duration>[
    Duration(seconds: 3),
    Duration(seconds: 10),
    Duration(seconds: 30),
  ];
  static const Duration _planRetryMinGap = Duration(seconds: 5);
  Timer? _planRetryTimer;
  int _planRetryStep = 0;
  bool _planRequestInFlight = false;
  bool _canRetryPlan = false;
  bool get _planRetryAllowed => _canRetryPlan && !_planConfirmed &&
      !AppSession.employeeScopeDenied &&
      !_entitlementsService.hasTerminalPlanFailureFor(AppSession.businessId);
  final Stopwatch _planTryWatch = Stopwatch();

  String? get _effectiveBank {
    final banks = _shopBanks;
    final chosen = _selectedBank;
    if (chosen != null && banks.contains(chosen)) return chosen;
    return banks.length == 1 ? banks.first : null;
  }

  int get _dailyLimit => _transactionService.currentLimit;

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
    _homeUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _homeGeneration = AppSession.scopeGeneration;
    _transactionService.bindScope(_homeUid);
    _history.revision.addListener(_onHistoryChanged);
    AppSession.employeePaused.addListener(_onPausedChanged);
    // Bind the accepted employee invitation; never initialize a cached scope.
    // O125 review 4: then start the one counter listener (read on change only).
    _transactionService.sharedTodayRevision.addListener(_onSharedTodayChanged);
    unawaited(_startSharedToday());
    WidgetsBinding.instance.addObserver(this);
    unawaited(_anchorClock());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _pendingCancelsLoad ??= _loadPendingServerCancels();
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen(
        (results) {
          if (results.any((r) => r != ConnectivityResult.none)) {
            unawaited(_retryServerCancels());
            unawaited(_reconcileKnownOnline());
            if (!AppSession.employeeScopeIsLive && !AppSession.employeeScopeDenied) {
              _planRetryStep = 0;
            }
            _retryPlanOnReconnect();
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
      if (!mounted) return;
      setState(() {
        if (_selectedBank != null && !_shopBanks.contains(_selectedBank)) {
          _selectedBank = null;
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clock.resume();
      // inactive → resumed (dialog, notification shade) keeps any hold.
      if (!_wasBackgrounded) return;
      _wasBackgrounded = false;
      _backgroundPause?.cancel();
      _backgroundPause = null;
      unawaited(_reconcileKnownOnline());
      final generation = ++_lifecycleGeneration;
      // The stopwatch skips deep sleep (screen off); the wall clock may jump.
      // Either one long enough = away long enough (a refresh is harmless).
      final wall = _awaySince == null ? Duration.zero : DateTime.now().difference(_awaySince!).abs();
      final away = wall > _awayWatch.elapsed ? wall : _awayWatch.elapsed;
      _awayWatch.stop();
      _awaySince = null;
      // O125 review 4 (owner): coming back reads nothing — the listener
      // brings the number only when it changed. This only starts it again
      // if it is not attached (failed earlier; no-op otherwise).
      // O134: a plan still not confirmed is asked again on return too.
      if (away >= _resumeRefreshAfter && _planConfirmed) {
        unawaited(_startSharedToday());
      } else {
        _retryPlanOnReconnect();
      }
      unawaited(_resumeClock(generation, away));
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _lifecycleGeneration++;
      _clock.pause();
      if (!_wasBackgrounded) {
        _awayWatch
          ..reset()
          ..start();
        _awaySince = DateTime.now();
      }
      _wasBackgrounded = true;
      _timersHeld = true;
      // Owner 2026-11-01 (§7l): the listener KEEPS running in the background
      // (it costs reads only when an offer changes) — coming back shows the
      // same list and code box at once, nothing is read again, and a payment
      // that arrives meanwhile is ready. [_tick] is held in the background, so
      // nothing re-subscribes there. Long away (> one offer window, all
      // requests are over by then): it pauses; data stays for this user.
      _backgroundPause?.cancel();
      _backgroundPause = Timer(OfferService.window, () {
        if (_wasBackgrounded) _offerService.pause();
      });
    }
  }

  Timer? _backgroundPause;
  // How long the app was away (calculator, another app); monotonic.
  final Stopwatch _awayWatch = Stopwatch();
  DateTime? _awaySince;
  // Shorter trips (notification shade, a quick glance) need no server refresh.
  static const Duration _resumeRefreshAfter = Duration(seconds: 5);

  /// 2026-11-02 (phone test): back with a trusted clock — the server is
  /// asked for offers at once (one throttled re-subscribe, the list on
  /// screen stays) and a payment that already came pops up now, not at the
  /// next tick. A listener paused while away restarts here too.
  void _afterResume(Duration away) {
    if (!mounted) return;
    debugPrint('[EmployeeHomeTab] resume away_s=${away.inSeconds}');
    final now = _clock.now();
    // First: the pre-background list stops counting as "nothing came", so no
    // request ends (and stops the listener) before the server has answered.
    if (away >= _resumeRefreshAfter) {
      _offerService.refreshAfterResume(serverNow: now);
      unawaited(_reconcileKnownOnline());
    }
    _syncOffers(now);
    setState(() {});
    _scheduleAutoOpen();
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
  Future<void> _resumeClock(int generation, Duration away) async {
    final bootMs = await _bootClockMs();
    if (generation != _lifecycleGeneration) return;
    if (bootMs != null && _clock.restoreFromBootClock(bootMs)) {
      _timersHeld = false;
      _afterResume(away);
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
      _afterResume(away);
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
        _learnHistoryClock();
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
    if (AppSession.uiLocked && AppSession.employeeScopeIsLive) {
      final now = _clock.now();
      _lockRestoreScope =
          '$_homeUid|$_homeGeneration|${AppSession.businessId.trim()}';
      _hadOpenRequestsBeforeLock =
          _pendingQueue.any((p) => _isOpenRequest(p, now));
    }
    WidgetsBinding.instance.removeObserver(this);
    _history.revision.removeListener(_onHistoryChanged);
    AppSession.employeePaused.removeListener(_onPausedChanged);
    // Undo is gone with the screen: free the server slots now.
    for (final payment in _undoPendingCancels) {
      unawaited(_cancelOnServer(payment));
    }
    _undoPendingCancels.clear();
    _ticker?.cancel();
    _backgroundPause?.cancel();
    _planRetryTimer?.cancel();
    _planRetryTimer = null;
    _offerService.onChanged = null;
    _offerService.stop();
    _offerService.dispose();
    _transactionService.sharedTodayRevision.removeListener(
      _onSharedTodayChanged,
    );
    _transactionService.stopSharedTodayListening(_counterOwner, notify: false);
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
    _prunePastCards(now);
    // Past expiry + grace nothing can match it any more: the card can go.
    for (final p in List.of(_pendingQueue)) {
      if ((p.cancelPendingOffline || p.cancelRequested) &&
          !_undoPendingCancels.contains(p) &&
          p.status != PendingPaymentStatus.confirmed &&
          p.isExpiredAt(now)) {
        _removeFromQueue(p);
      }
    }
    _trackArrivedOffers(now);
    PendingPayment? timedOut;
    final justExpired = <PendingPayment>[];
    void update() {
      for (final p in _pendingQueue) {
        final isOpen =
            p.status == PendingPaymentStatus.waiting ||
            p.status == PendingPaymentStatus.awaitingDecision;
        // §7n: over only when nothing can still be verified (its own time,
        // a payment's 10-minute window, or offers not loaded yet).
        final over = p.businessId.isEmpty ? p.isExpiredAt(now) : !_mayStillVerify(p, now);
        if (isOpen && !p.verificationFailed && over) {
          p.status = PendingPaymentStatus.expired;
          justExpired.add(p);
        }
      }
      // Owner 2026-11-01: never a dialog over History/More — it waits for Home.
      // §7n: no "+5 / cancel" reminder while a payment waits for verification
      // (the card keeps [+5] for a customer still paying) — no two windows.
      if (widget.isActive && !_waitDecisionDialogOpen && !_offerDialogOpen) {
        for (final p in _pendingQueue) {
          if (p.isLifeOverAt(now) && !p.isExpiredAt(now) && _offerHint(p) != OfferCardHint.open) {
            p.status = PendingPaymentStatus.awaitingDecision;
            timedOut = p;
            break;
          }
        }
      }
    }

    // Hidden (IndexedStack): state moves on, but no per-second redraw (battery).
    if (widget.isActive) {
      setState(update);
    } else {
      update();
    }
    // A confirmation missed while offline/hidden is read once, by id.
    for (final p in justExpired) {
      _moveToPast(p);
      if (_consumeUnverifiedArrivedOffer(p, now)) {
        unawaited(_recordExpired(p));
      }
      unawaited(_reconcileRequest(p, quiet: true));
    }
    _syncOffers(now);
    final payment = timedOut;
    if (payment != null) _showWaitDecisionDialog(payment);
    // An offer that arrived while another dialog was open opens once it closes.
    _maybeAutoOpenOffer();
    _updateAttention();
  }

  @override
  void didUpdateWidget(covariant EmployeeHomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      // Back on Home: catch up the screen, then a waiting payment pops up.
      setState(() {});
      _scheduleAutoOpen();
      // Owner 2026-11-02: the orange message goes as soon as Home is back.
      WidgetsBinding.instance.addPostFrameCallback((_) => _closeNotice());
    }
  }

  // Payments already seen on Home or announced on History/More (once each).
  final Set<String> _hiddenNoticeOfferIds = {};
  bool _attention = false;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _notice;
  // Our message is on screen now (not only queued): it is the current one.
  bool _noticeVisible = false;

  void _closeNotice() {
    if (!mounted || _notice == null || !_noticeVisible) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  /// Owner 2026-11-01: on History/More a waiting payment gets a quiet badge
  /// and ONE message with [ክፈት] — never a pop-up, never "confirmed".
  void _updateAttention() {
    if (!mounted) return;
    final now = _clock.now();
    final waiting = <String>[]; // [offerShownKey]s: a payment added to a new request is new
    for (final p in _pendingQueue) {
      if (!_isOpenRequest(p, now) || _offerHint(p) != OfferCardHint.open) continue;
      waiting.addAll(offersForRequest(_offerService.offers, p).where((o) => o.isOpen).map((o) => offerShownKey(o, p)));
    }
    final attention = !widget.isActive && waiting.isNotEmpty;
    if (attention != _attention) {
      _attention = attention;
      widget.onAttentionChanged?.call(attention);
    }
    if (widget.isActive) {
      // Owner 2026-11-02: a payment that came while on Home was seen there —
      // leaving for History/More never announces it as new.
      _hiddenNoticeOfferIds
        ..clear()
        ..addAll([
          for (final o in _offerService.offers)
            if (o.isOpen)
              for (final p in _pendingQueue)
                if (o.namesRequest(p.id)) offerShownKey(o, p),
        ]);
      return;
    }
    final listed = {for (final o in _offerService.offers) o.id};
    _hiddenNoticeOfferIds.retainWhere((k) => listed.contains(k.split('|').first)); // bounded by the list
    final fresh = waiting.where(_hiddenNoticeOfferIds.add).isNotEmpty;
    if (!fresh) return;
    unawaited(_offerArrivedFeedback());
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> bar;
    bar = messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.orange.shade800,
        duration: const Duration(seconds: 6),
        content: Text(
          widget.isAmharic
              ? '🔒 ያልተረጋገጠ ክፍያ ማረጋገጫ ይጠብቃል'
              : '🔒 An unverified payment waits for verification',
        ),
        action: SnackBarAction(
          label: widget.isAmharic ? 'ክፈት' : 'Open',
          textColor: AppColors.white,
          onPressed: () => widget.onRequestShow?.call(),
        ),
        // Queued behind another message and Home came back meanwhile: it
        // closes the moment it shows.
        onVisible: () {
          if (!mounted || _notice != bar) return;
          _noticeVisible = true;
          if (widget.isActive) messenger.hideCurrentSnackBar();
        },
      ),
    );
    _notice = bar;
    _noticeVisible = false;
    unawaited(
      bar.closed.then((_) {
        if (_notice != bar) return;
        _notice = null;
        _noticeVisible = false;
      }),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Task 6 B2-2 — offers (STEP4-TASK6.md §3r, R7/R10)
  // ══════════════════════════════════════════════════════════════
  bool _isOpenRequest(PendingPayment p, DateTime now) =>
      p.businessId.isNotEmpty &&
      !p.verificationFailed &&
      !p.cancelPendingOffline &&
      !p.cancelRequested &&
      (p.status == PendingPaymentStatus.waiting ||
          p.status == PendingPaymentStatus.awaitingDecision) &&
      _mayStillVerify(p, now);

  /// §7n (owner 2026-11-01) — one truth for card, pop-up, listener and the
  /// "+5" reminder: a request is alive while it may still receive a payment
  /// (its own time + grace + listener lag), while a payment for it is inside
  /// its 10-minute verify window, or — after a restart — until the offers
  /// were loaded once (never "expired" from an empty list not read yet).
  bool _mayStillVerify(PendingPayment p, DateTime now) {
    final offersEnd = p.expiresAt.add(PaymentRequest.expiryGrace).add(_offerLag);
    if (!now.isAfter(offersEnd)) return true;
    if (verifyUntil(_offerService.offers, p, now) != null) return true;
    final lastPossible = offersEnd.add(Offer.verifyWindow);
    // 2026-11-02: also while the list may still be from before the
    // background (bounded by OfferService.freshWaitMax).
    return !_offerService.hasFreshSnapshot && !now.isAfter(lastPossible);
  }

  /// Owner 2026-11-02 (replaces D2): which open cards may say "verify" —
  /// at most one card per open payment (request id → offer id).
  Map<String, String> _litOffers(DateTime now) => assignOffersToRequests(
    _pendingQueue.where(
      (q) => _isOpenRequest(q, now) && _offerService.listCompleteFor(q.createdAt),
    ),
    _offerService.offers,
    now,
  );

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
    final historyScope = _historyScope;
    if (uid != null) {
      for (final o in _offerService.offers) {
        if (o.status != OfferStatus.claimed || o.claimedBy != uid ||
            !_offerService.claimConfirmedByServer(o.id)) continue;
        for (final p in List.of(_pendingQueue)) {
          if (p.id == o.claimedRequestId && p.status != PendingPaymentStatus.confirmed) {
            unawaited(_applyServerConfirm(
              p,
              scope: historyScope,
              payerName: o.payerName,
              offerId: o.id,
              confirmedAt: _offerService.serverClaimTime(o.id),
            ));
          }
        }
      }
    }
    // An offer for one of our requests went to owner review → that request stops.
    final now = _clock.now();
    for (final p in List.of(_pendingQueue)) {
      if (_isOpenRequest(p, now) && _offerHint(p) == OfferCardHint.ownerReview) {
        _failVerification(p, VerificationFailReason.ownerReview);
      }
    }
    // Owner 2026-11-01: the time reminder is open but a payment for it came
    // (or it was confirmed): close the reminder, the payment comes first.
    final waitFor = _waitDecisionFor;
    // Only a NEW payment (not one already shown and closed) — no flicker.
    if (waitFor != null &&
        (waitFor.status == PendingPaymentStatus.confirmed ||
            (_offerHint(waitFor) == OfferCardHint.open &&
                offersForRequest(_offerService.offers, waitFor)
                    .any((o) => o.isOpen && !_autoOpenedOfferIds.contains(offerShownKey(o, waitFor)))))) {
      _closeWaitDecision(reopenLater: waitFor.status != PendingPaymentStatus.confirmed);
    }
    _trackArrivedOffers(now);
    setState(() {});
    _scheduleAutoOpen();
    _updateAttention();
  }

  /// Owner 2026-10-29: this request can no longer be verified here. The card
  /// stops (no timer, no +5, no dialog) and says "call owner"; the server
  /// request is closed so it never meets a new payment or holds a slot.
  void _failVerification(
    PendingPayment p, [
    VerificationFailReason reason = VerificationFailReason.triesUsed,
  ]) {
    if (!p.markVerificationFailed(_clock.now(), reason)) return;
    if (mounted) setState(() {});
    _moveToPast(p);
    unawaited(_cancelOnServer(p, silent: true));
  }

  /// D3 (owner 2026-11-01): final cards leave after 10 min (confirmed) or
  /// 15 min (failed / time over) — screen only; the bank payment record stays
  /// on the owner's phone. A time-over card whose outcome is unknown stays
  /// remembered and is read by id when online.
  void _prunePastCards(DateTime now) {
    for (final p in List.of(_pendingQueue)) {
      final since = p.pastSince;
      if (since == null || now.difference(since) < p.pastStay) continue;
      final unknown = p.status == PendingPaymentStatus.expired;
      _removeFromQueue(p);
      if (unknown) unawaited(_reconcileKnownOnline());
    }
  }

  int get _firstPastIndex {
    final i = _pendingQueue.indexWhere((p) => p.isPast);
    return i == -1 ? _pendingQueue.length : i;
  }

  /// Owner 2026-11-02: open cards newest first (a new request is always in
  /// front), final cards behind them; numbers never change.
  void _insertActive(PendingPayment p, {Duration duration = const Duration(milliseconds: 300)}) {
    final at = activeInsertIndex(_pendingQueue, p);
    setState(() => _pendingQueue.insert(at, p));
    _pendingListKey.currentState?.insertItem(at, duration: duration);
  }

  /// D3: a card that became final moves behind the open ones (dimmed);
  /// at most [_pastCardsMax] final cards are kept (oldest leaves first).
  void _moveToPast(PendingPayment p) {
    if (!mounted || p.isPast) return;
    final index = _pendingQueue.indexOf(p);
    if (index == -1) return;
    p.pastSince = _clock.now();
    final last = _pendingQueue.length - 1;
    if (index != last) {
      setState(() => _pendingQueue.removeAt(index));
      _pendingListKey.currentState?.removeItem(
        index,
        (context, animation) => _buildPendingCardAnimated(p, animation),
        duration: const Duration(milliseconds: 200),
      );
      setState(() => _pendingQueue.add(p));
      _pendingListKey.currentState?.insertItem(
        _pendingQueue.length - 1,
        duration: const Duration(milliseconds: 250),
      );
    } else {
      setState(() {});
    }
    final past = _pendingQueue.where((q) => q.isPast).toList()
      ..sort((a, b) => a.pastSince!.compareTo(b.pastSince!));
    for (var i = 0; i < past.length - _pastCardsMax; i++) {
      _removeFromQueue(past[i]);
    }
  }

  /// Removes only the visible card. Hiding an expired/failed/cancelling
  /// card does not settle its server outcome or clear its recovery marker.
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

  /// Step 7: resumed by the owner → a payment that waited meanwhile may pop up.
  void _onPausedChanged() {
    if (mounted && !AppSession.employeePaused.value) _scheduleAutoOpen();
  }

  // Queued, not _showSnack: clearing the current snackbar would close a
  // pending-cancel Undo early and send that cancellation.
  void _showPausedSnack() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.black,
        content: Text(
          EmployeePausedNotice.message(widget.isAmharic),
          style: const TextStyle(color: AppColors.white),
        ),
      ),
    );
  }

  /// After the frame that shows the new card: never opens a dialog from
  /// inside a listener callback or a build.
  void _scheduleAutoOpen() {
    if (_autoOpenScheduled) return;
    _autoOpenScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // §7n: let a burst of changes (claim, review, a 2nd payment) settle
      // first — one stable pop-up instead of one that flashes and closes.
      Future.delayed(const Duration(milliseconds: 300), () {
        _autoOpenScheduled = false;
        if (mounted) _maybeAutoOpenOffer();
      });
    });
  }

  /// Opens only in the foreground, on this screen, with no other dialog or
  /// sheet on top and a trusted clock. Never calls the owner by itself: only
  /// a card that says "verify" opens.
  void _maybeAutoOpenOffer() {
    if (!mounted ||
        AppSession.employeePaused.value ||
        !widget.isActive ||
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
    final lit = _litOffers(now);
    final target = autoOpenTarget(
      _pendingQueue.where((p) => lit.containsKey(p.id)).toList()
        ..sort((a, b) => a.queueNumber.compareTo(b.queueNumber)),
      _offerService.offers,
      mayOverflow: _offerService.mayOverflow,
      shownKeys: _autoOpenedOfferIds,
      listCompleteFor: (p) => _offerService.listCompleteFor(p.createdAt),
      now: now,
    );
    if (target == null || _offerHint(target) != OfferCardHint.open) return;
    // Marked before opening: closing the dialog never reopens it by itself.
    for (final o in offersForRequest(_offerService.offers, target)) {
      if (o.isOpen) _autoOpenedOfferIds.add(offerShownKey(o, target));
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

  // O89 (2026-11-01): "call owner" only for a request whose list may really
  // be cut off — not for every card as soon as 10 offers exist.
  OfferCardHint _offerHint(PendingPayment p) {
    final now = _clock.now();
    final own = offerHintFor(
      liveOffersFor(_offerService.offers, p, now),
      mayOverflow: !_offerService.listCompleteFor(p.createdAt),
      requestOpen: _isOpenRequest(p, now),
    );
    if (own != OfferCardHint.open) return own;
    // Owner 2026-11-02: equal requests share the payments — a card without
    // one of its own keeps waiting (never "3 paid" for 1 payment).
    return _litOffers(now).containsKey(p.id) ? OfferCardHint.open : OfferCardHint.none;
  }

  /// §7n: time left to verify the payment this card shows.
  Duration? _verifyLeft(PendingPayment p, DateTime now) {
    final id = _litOffers(now)[p.id];
    final o = id == null ? null : _offerService.offers.where((x) => x.id == id).firstOrNull;
    return o == null ? null : claimableUntil(o, p).difference(now);
  }

  /// [auto] = the pop-up: if the card no longer says "verify" it just
  /// returns — only the employee's own tap may call the owner.
  Future<void> _openOffer(
    PendingPayment card, {
    bool auto = false,
    String? preferOfferId,
  }) async {
    if (_offerDialogOpen) return;
    final payment = card;
    final hint = _offerHint(payment);
    if (hint == OfferCardHint.ownerReview) {
      _failVerification(payment, VerificationFailReason.ownerReview);
    }
    // Calling the owner stays reachable while paused (the notice says to).
    if (hint != OfferCardHint.open) {
      if (!auto) await _callOwner();
      return;
    }
    // Only a card that leads to confirming is shut by the pause.
    if (AppSession.employeePaused.value) {
      if (!auto) _showPausedSnack();
      return;
    }
    final mine = liveOffersFor(_offerService.offers, payment, _clock.now());
    final scopeAtOpen = _historyScope;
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
        otherOpenRequests: () {
          final now = _clock.now();
          return _pendingQueue.where((p) => _isOpenRequest(p, now)).toList();
        },
        preferOfferId: preferOfferId,
        onVerificationFailed: _failVerification,
        // Owner 2026-11-02: each confirmation in the pop-up turns its card ✅ now.
        onConfirmed: (request, offerId) => unawaited(_confirmFromDialog(
          request, scope: scopeAtOpen, offerId: offerId,
        )),
      );
    } catch (e) {
      debugPrint('⚠️ [EmployeeHomeTab] offer dialog failed: ${e.runtimeType}');
    } finally {
      _offerDialogOpen = false;
      // Payments that arrived while it was open were seen in it: closing
      // must not pop the same request up again; other requests still open.
      // A payment seen in the dialog is seen for every request it names NOW; a
      // request added to it later (O91) still pops up once.
      for (final o in offersForRequest(_offerService.offers, payment)) {
        if (!o.isOpen) continue;
        for (final q in _pendingQueue) {
          if (o.namesRequest(q.id)) _autoOpenedOfferIds.add(offerShownKey(o, q));
        }
      }
      while (_autoOpenedOfferIds.length > _autoOpenedMax) {
        _autoOpenedOfferIds.remove(_autoOpenedOfferIds.first);
      }
      if (mounted) _scheduleAutoOpen();
    }
    if (!mounted || result == null || !_outcomeIsCurrent(payment.businessId, scopeAtOpen)) return;
    if (result.reopen) {
      // ONE_TAP became LAST_FOUR while open — NOT a confirmation: the code
      // box for the same request, that payment first.
      if (_isOpenRequest(payment, _clock.now())) {
        await _openOffer(payment, auto: true, preferOfferId: result.preferOfferId);
      }
      return;
    }
    if (result.checkRequest) {
      // Closed under the dialog: maybe confirmed by a tap whose answer was lost.
      final id = result.requestId;
      final checked = id == null ? null : _pendingQueue.where((p) => p.id == id).firstOrNull;
      await _reconcileRequest(checked ?? payment);
      return;
    }
    await _confirmFromDialog(
      payment, scope: scopeAtOpen, offerId: result.offerId, payerName: result.payerName,
    );
  }

  /// The server confirmed [payment] in the dialog. Without an offer id the
  /// dialog only saw the claim land: it is taken from the live offers.
  Future<void> _confirmFromDialog(
    PendingPayment payment, {
    required EmployeeHistoryScope? scope,
    String? offerId,
    String? payerName,
  }) async {
    if (!_outcomeIsCurrent(payment.businessId, scope)) return;
    var id = offerId;
    var name = payerName;
    if (id == null) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final claimed = _offerService.offers
          .where(
            (o) =>
                o.status == OfferStatus.claimed &&
                o.claimedRequestId == payment.id &&
                o.claimedBy == uid && _offerService.claimConfirmedByServer(o.id),
          )
          .firstOrNull;
      id = claimed?.id;
      name ??= claimed?.payerName;
    }
    // A dialog can close on an optimistic/cached listener event with no
    // transaction acknowledgement. That alone must not create History.
    if (id == null) {
      await _reconcileRequest(payment);
      return;
    }
    await _applyServerConfirm(
      payment,
      scope: scope,
      payerName: name,
      offerId: id,
      confirmedAt: _offerService.serverClaimTime(id),
    );
  }

  /// Owner 2026-11-01 (§7l): what really happened to one request (one read
  /// by id) after a lost answer, an expiry seen offline, or a restart.
  /// Confirmed → ✅ + listed once; cancelled/closed → the card goes; still
  /// pending → nothing changes; unreadable → nothing is assumed.
  Future<void> _reconcileRequest(PendingPayment payment, {bool quiet = false}) async {
    if (!_historySessionCurrent || payment.businessId.isEmpty ||
        payment.status == PendingPaymentStatus.confirmed) return;
    final scopeAtStart = _historyScope;
    if (!_outcomeIsCurrent(payment.businessId, scopeAtStart)) return;
    final answer = await _requestService.fetchOutcome(
      businessId: payment.businessId,
      requestId: payment.id,
    );
    if (!mounted || answer == null || !_outcomeIsCurrent(payment.businessId, scopeAtStart)) return;
    switch (answer.result) {
      case PaymentRequestCancelResult.confirmed:
        final offer = _offerService.offers
            .where((o) => o.id == answer.matchedOfferId)
            .firstOrNull;
        await _applyServerConfirm(
          payment,
          scope: scopeAtStart,
          payerName: offer?.payerName,
          offerId: answer.matchedOfferId,
          confirmedAt: answer.confirmedAt,
        );
      case PaymentRequestCancelResult.cancelled:
      case PaymentRequestCancelResult.closed:
        if (quiet || payment.isTimeUp || payment.verificationFailed) {
          if (scopeAtStart != null) _forgetKnownRequest(payment.id, payment.businessId);
          return; // its info card stays until it times out
        }
        _closedRequestIds.add(payment.id);
        if (scopeAtStart != null) _forgetKnownRequest(payment.id, payment.businessId);
        _removeFromQueue(payment);
        _showSnack(
          widget.isAmharic ? 'ጥያቄው ተዘግቷል (አልተረጋገጠም)።' : 'The request is closed (not verified).',
        );
      case PaymentRequestCancelResult.pending:
      case PaymentRequestCancelResult.failed:
        break;
    }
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
  Future<bool> _applyServerConfirm(
    PendingPayment payment, {
    required EmployeeHistoryScope? scope,
    String? payerName,
    String? offerId,
    DateTime? confirmedAt,
  }) async {
    if (!_outcomeIsCurrent(payment.businessId, scope)) return false;
    if (mounted && _pendingQueue.contains(payment) &&
        payment.status != PendingPaymentStatus.confirmed &&
        payment.status != PendingPaymentStatus.cancelled) {
      setState(() => payment.status = PendingPaymentStatus.confirmed);
      _showConfirmedSnackBar(payment);
      _closedRequestIds.add(payment.id);
      // D3: this card stays behind the open requests for a little while.
      _moveToPast(payment);
    }
    if (scope == null) return false;
    return _recordConfirmed(scope, payment, payerName: payerName, offerId: offerId, confirmedAt: confirmedAt);
  }

  final Set<(EmployeeHistoryScope, String)> _receiptReads = {};
  EmployeeHistoryScope? _recoveredReceiptsFor;

  /// Store amount/id first, without waiting for any receipt lookup. A known
  /// request can only be forgotten once the on-device write is acknowledged.
  Future<bool> _recordConfirmed(
    EmployeeHistoryScope scope,
    PendingPayment payment, {
    String? payerName,
    String? offerId,
    DateTime? confirmedAt,
  }) async {
    if (!_outcomeIsCurrent(payment.businessId, scope)) return false;
    final time = (confirmedAt ?? _clock.now()).toLocal();
    final offer = _offerService.offers.where((o) => o.id == offerId).firstOrNull;
    final saved = await _history.recordConfirmation(
      scope,
      CompletedTransaction.confirmed(
        id: payment.id,
        senderName: payerName ?? '',
        refNumber: '',
        bankTag: PaymentInputSection.bankLabel(payment.bank, false),
        amountMinor: payment.amountMinor,
        time: time,
        paidAt: offer?.paidAt,
        cashierId: scope.uid,
        cashierName: payment.cashierName,
      ),
      offerId: offerId,
    );
    if (!saved || !_history.isCurrent(scope)) return false;
    _forgetKnownRequest(payment.id, scope.shop);
    if (offerId != null) unawaited(_fillHistoryReceipt(scope, payment.id, offerId, retry: true));
    return true;
  }

  /// Tracks open offers currently assigned to open cards (at most 1 card per
  /// payment via [_litOffers]) and drops any offer that was claimed or marked
  /// "not mine".
  void _trackArrivedOffers(DateTime now) {
    for (final o in _offerService.offers) {
      if (o.status == OfferStatus.claimed ||
          (o.status == OfferStatus.ownerReview &&
              o.reviewReason == Offer.reasonNotMine)) {
        for (final ids in _arrivedOfferIds.values) {
          ids.remove(o.id);
        }
      }
    }
    final lit = _litOffers(now);
    for (final entry in lit.entries) {
      (_arrivedOfferIds[entry.key] ??= <String>{}).add(entry.value);
    }
    final activeIds = {for (final p in _pendingQueue) p.id};
    _arrivedOfferIds.removeWhere(
      (reqId, ids) => ids.isEmpty || !activeIds.contains(reqId),
    );
  }

  /// True only when a payment offer actually arrived for [payment] and went
  /// unverified until its verification window expired. Never true when no
  /// payment arrived, when the offer was claimed, or when rejected as not-mine.
  bool _consumeUnverifiedArrivedOffer(PendingPayment payment, DateTime now) {
    final tracked = _arrivedOfferIds.remove(payment.id);
    if (tracked != null) {
      for (final id in tracked) {
        if (_recordedExpiredOfferIds.contains(id)) continue;
        final live = _offerService.offers.where((o) => o.id == id).firstOrNull;
        if (live != null &&
            (live.status == OfferStatus.claimed ||
                (live.status == OfferStatus.ownerReview &&
                    live.reviewReason == Offer.reasonNotMine))) {
          continue;
        }
        _recordedExpiredOfferIds.add(id);
        return true;
      }
    }
    for (final o in offersForRequest(_offerService.offers, payment)) {
      if (!o.isOpen || offerClaimableAt(o, payment, now)) continue;
      if (_recordedExpiredOfferIds.add(o.id)) return true;
    }
    return false;
  }

  /// Stores a card whose payment offer arrived but expired unverified locally
  /// for History display only (zero server calls; isolated to uid + shop).
  Future<void> _recordExpired(PendingPayment payment) async {
    final scope = _historyScope;
    if (scope == null || !_outcomeIsCurrent(payment.businessId, scope)) return;
    await _history.recordExpired(
      scope,
      CompletedTransaction.expired(
        id: payment.id,
        senderName: payment.note.trim(),
        bankTag: PaymentInputSection.bankLabel(payment.bank, false),
        amountMinor: payment.amountMinor,
        time: _clock.now().toLocal(),
        cashierId: scope.uid,
        cashierName: payment.cashierName,
      ),
    );
  }

  Future<void> _fillHistoryReceipt(
    EmployeeHistoryScope scope,
    String requestId,
    String offerId, {
    bool retry = false,
  }) async {
    final key = (scope, requestId);
    bool current() => _history.isCurrent(scope) && _history.entries.any(
      (e) => e.payment.id == requestId && e.pendingOfferId == offerId,
    );
    if (!current() || !_receiptReads.add(key)) return;
    try {
      final name = _history.entries.firstWhere((e) => e.payment.id == requestId).payment.senderName;
      final hintRead = name.isEmpty
          ? _offerService.readHint(businessId: scope.shop, offerId: offerId)
          : Future<String?>.value(null);
      var receipt = await _offerService.readReceipt(businessId: scope.shop, offerId: offerId);
      final hint = await hintRead;
      if (!current()) return;
      if (receipt == null && hint != null) {
        await _history.enrichReceipt(scope, requestId, offerId, name: hint);
      }
      if (receipt == null && retry) {
        await Future<void>.delayed(const Duration(seconds: 15));
        if (!mounted || !current()) return;
        receipt = await _offerService.readReceipt(businessId: scope.shop, offerId: offerId);
      }
      if (receipt == null || !current()) return;
      await _history.enrichReceipt(
        scope, requestId, offerId,
        name: receipt.payerName ?? hint,
        reference: receipt.reference ?? '…${receipt.refTail}',
        maskedAccount: receipt.payerAccount,
      );
    } catch (e) {
      debugPrint('[EmployeeHomeTab] history receipt failed: ${e.runtimeType}');
    } finally {
      _receiptReads.remove(key);
    }
  }

  /// A restart during enrichment leaves the base row and a bounded retry.
  Future<void> _recoverHistoryReceipts(EmployeeHistoryScope scope) async {
    if (identical(_recoveredReceiptsFor, scope)) return;
    _recoveredReceiptsFor = scope;
    await _history.refresh();
    if (!mounted || !_history.isCurrent(scope)) return;
    if (_history.loadFailed) {
      _recoveredReceiptsFor = null;
      return;
    }
    for (final entry in _history.entries.where((e) => e.pendingOfferId != null).take(3)) {
      unawaited(_fillHistoryReceipt(scope, entry.payment.id, entry.pendingOfferId!));
    }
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
  // The open time reminder (owner 2026-11-01: closed when its payment comes).
  PendingPayment? _waitDecisionFor;
  BuildContext? _waitDecisionCtx;
  bool _waitDecisionReopen = false;

  void _closeWaitDecision({required bool reopenLater}) {
    final ctx = _waitDecisionCtx;
    if (ctx == null || !ctx.mounted) return;
    _waitDecisionReopen = reopenLater;
    Navigator.of(ctx).pop();
  }

  /// Owner 2026-11-01 (§7l): "the payment is not verified yet" — never "did
  /// not arrive" (it may have arrived and wait for the code). While +5 is
  /// possible: [+5 ደቂቃ] / [ጥያቄውን ሰርዝ]. At the last one: [📞] / [ዝጋ];
  /// [ዝጋ] cancels nothing — the request keeps its server grace (a payment
  /// made in time can still be verified) and the card says "time is over".
  Future<void> _showWaitDecisionDialog(PendingPayment payment) async {
    _waitDecisionDialogOpen = true;
    _waitDecisionFor = payment;
    _waitDecisionReopen = false;
    final canExtend = payment.canExtend;
    final am = widget.isAmharic;
    String? choice;
    try {
      choice = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          _waitDecisionCtx = ctx;
          var busy = false;
          var failed = false;
          return StatefulBuilder(
            builder: (dctx, setDialog) {
              // Owner 2026-11-12: +5 runs inside the dialog; on failure the dialog
              // stays with its buttons so the employee can try again.
              Future<void> extend() async {
                setDialog(() {
                  busy = true;
                  failed = false;
                });
                final r = await _tryExtend(payment);
                if (!dctx.mounted) return;
                switch (r) {
                  case _ExtendResult.extended:
                    Navigator.pop(dctx, 'extended');
                  case _ExtendResult.confirmed:
                    Navigator.pop(dctx, 'confirmed');
                  case _ExtendResult.over:
                    Navigator.pop(dctx, 'over');
                  case _ExtendResult.failed:
                  case _ExtendResult.busy:
                    setDialog(() {
                      busy = false;
                      failed = r == _ExtendResult.failed;
                    });
                }
              }

              return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              // Owner 2026-10-26: which request this is, at a glance.
              title: Text(
                offerRequestLine(payment, am),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    am
                        ? (canExtend
                              ? '⏱️ ክፍያው ገና አልተረጋገጠም። ደንበኛው እየከፈለ ከሆነ [+5 ደቂቃ] ይጫኑ። ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞'
                              : '⏱️ ክፍያው ገና አልተረጋገጠም፤ ጊዜ መጨመር አይቻልም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞 — እቃ አይስጡ።')
                        : (canExtend
                              ? '⏱️ The payment is not verified yet. If the customer is still paying, tap [+5 min]. If he paid, call the owner 📞'
                              : '⏱️ The payment is not verified yet; no more time can be added. If the customer paid, call the owner 📞 — do not hand over goods.'),
                    style: const TextStyle(fontSize: 14.5, height: 1.4),
                  ),
                  if (failed) ...[
                    const SizedBox(height: 10),
                    Text(
                      _extendFailedText,
                      key: const ValueKey('wait_decision_extend_failed'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: canExtend
                  ? [
                      TextButton(
                        key: const ValueKey('wait_decision_cancel'),
                        onPressed: busy ? null : () => Navigator.pop(dctx, 'cancel'),
                        child: Text(
                          am ? 'ጥያቄውን ሰርዝ' : 'Cancel request',
                          style: TextStyle(color: busy ? AppColors.greyMedium : AppColors.error),
                        ),
                      ),
                      ElevatedButton(
                        key: const ValueKey('wait_decision_extend'),
                        onPressed: busy ? null : extend,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.blue,
                          foregroundColor: AppColors.white,
                          disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.6),
                          disabledForegroundColor: AppColors.white,
                        ),
                        child: busy
                            ? const SizedBox(
                                key: ValueKey('wait_decision_extend_busy'),
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.white,
                                ),
                              )
                            : Text(am ? '+5 ደቂቃ' : '+5 min'),
                      ),
                    ]
                  : [
                      TextButton(
                        key: const ValueKey('wait_decision_call'),
                        onPressed: () => unawaited(_callOwner()),
                        child: Text(am ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call owner'),
                      ),
                      ElevatedButton(
                        key: const ValueKey('wait_decision_close'),
                        onPressed: () => Navigator.pop(dctx, 'close'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.blue,
                          foregroundColor: AppColors.white,
                        ),
                        child: Text(am ? 'ዝጋ' : 'Close'),
                      ),
                    ],
            ),
          );
            },
          );
        },
      );
    } catch (e) {
      // No answer = the request ends by itself (server time); nothing to undo.
      debugPrint('⚠️ [EmployeeHomeTab] wait-decision dialog failed: ${e.runtimeType}');
    } finally {
      _waitDecisionDialogOpen = false;
      _waitDecisionFor = null;
      _waitDecisionCtx = null;
    }
    if (!mounted) return;
    if (choice == null) {
      // Closed for a payment that came meanwhile: ask again after it, if still open.
      if (_waitDecisionReopen && payment.status == PendingPaymentStatus.awaitingDecision) {
        setState(() => payment.status = PendingPaymentStatus.waiting);
      }
      _scheduleAutoOpen();
      return;
    }
    // +5 already ran inside the dialog; the grace ending is never silent.
    if (choice == 'over') {
      _showTimeOver();
      return;
    }
    if (choice == 'extended' || choice == 'confirmed') return;
    if (payment.status != PendingPaymentStatus.awaitingDecision) return;

    switch (choice) {
      case 'cancel':
        _cancelPendingPermanently(payment);
      case 'close':
        setState(() {
          payment.timeUpAt = _clock.now();
          payment.status = PendingPaymentStatus.waiting;
        });
    }
  }

  /// O52: one bounded server read on open, so requests survive app close,
  /// reboot and background kills. No listener. Also run by pull-to-refresh.
  Future<void>? _restoringPending;

  Future<void> _restorePendingRequests() => _restoringPending ??=
      _restorePendingRequestsOnce().whenComplete(() {
        _restoringPending = null;
      });

  Future<void> _restorePendingRequestsOnce() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final generation = AppSession.scopeGeneration;
    try {
      if (uid == null || !_historySessionCurrent) return;
      // A confirmed binding supplies the same contact to the dashboard and
      // to History. The existing clock check may run in parallel, once.
      final results = await Future.wait<bool>([
        AppSession.ensureEmployeeEntitlementScope(),
        if (!_clock.hasServerTime) _syncClock(),
      ]);
      if (!mounted || !_historySessionCurrent || !results.first) return;
      final contact = AppSession.employeeOwnerContact;
      final businessId = contact?['ownerBusinessId'] ?? '';
      final connectionId = contact?['connectionId'];
      if (businessId.isEmpty || connectionId == null) return;
      _ownerPhone = contact?['ownerPhoneNumber'] ?? _ownerPhone;
      if (!_clock.hasServerTime) {
        debugPrint('[EmployeeHomeTab] server clock unknown; using phone clock');
      }
      final historyScope = _historyScope;
      bool canRestore() => mounted && _outcomeIsCurrent(businessId, historyScope) &&
          AppSession.employeeOwnerContact?['connectionId'] == connectionId;
      if (!canRestore()) return;
      final lockScopeKey = '$uid|$generation|$businessId';
      final skipRestoreAfterLock = _lockRestoreScope == lockScopeKey &&
          !_hadOpenRequestsBeforeLock &&
          AppSession.employeeScopeIsLive;
      if (_lockRestoreScope == lockScopeKey) {
        _lockRestoreScope = '';
        _hadOpenRequestsBeforeLock = false;
      }
      if (skipRestoreAfterLock) return;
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
      if (!canRestore()) return;
      var knownLoaded = false;
      if (historyScope != null) {
        knownLoaded = await _ensureKnownRequests(historyScope);
        if (knownLoaded) {
          for (final k in _knownRequests) {
            if (k.queueNumber > _queueCounter) _queueCounter = k.queueNumber;
          }
        }
      }
      if (!canRestore()) return;
      if (historyScope != null && knownLoaded) {
        final restoredIds = {for (final r in restored) r.requestId};
        unawaited(_reconcileKnownRequests(historyScope, restoredIds));
      }
      // Restore only requests created on THIS phone (present in this device's
      // no-backup recovery journal). Another phone signing into the same
      // account never displays, listens to offers for, or mixes this phone's
      // pending queue, while returning on the same phone works unchanged.
      if (!knownLoaded) return;
      for (final request in restored) {
        if (_isKnownRequest(request.requestId)) continue;
        // Owner 2026-11-01: the same number as before a restart (#5 stays #5).
        final known = _knownRequests
            .where((k) => identical(historyScope, _knownScope) &&
                k.uid == uid && k.businessId == businessId && k.requestId == request.requestId)
            .firstOrNull;
        if (known == null) continue;
        final payment = PendingPayment(
          id: request.requestId,
          businessId: businessId,
          amountMinor: request.amountMinor,
          note: request.note,
          bank: request.bank,
          queueNumber: known.queueNumber,
          createdAt: request.createdAt,
          extensions: request.extensions,
          cashierId: widget.employeePhone,
          cashierName: widget.employeeName,
        );
        // Ran out while the app was closed and past the +5 grace: not shown.
        // §7n: a payment may still be verifiable for 10 min after the
        // request's own time — such a request comes back after a restart.
        final lastPossible = payment.expiresAt
            .add(PaymentRequest.expiryGrace)
            .add(_offerLag)
            .add(Offer.verifyWindow);
        if (now.isAfter(lastPossible)) continue;
        if (!canRestore()) return;
        if (!_isKnownRequest(payment.id)) _insertActive(payment);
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
    if (payment.businessId.isEmpty) {
      _finishCancelled(payment);
      return;
    }
    final scope = _historyScope;
    if (!_outcomeIsCurrent(payment.businessId, scope)) return;
    // Intent first: an app killed during the call still cancels after restart.
    final entry = await _queueServerCancel(payment);
    if (!_outcomeIsCurrent(payment.businessId, scope)) return;
    if (scope == null) {
      if (mounted && !silent) _showCancelling(payment);
      return;
    }
    final answer = await _requestService.cancelRequestWithMatch(
      businessId: payment.businessId,
      requestId: payment.id,
    );
    if (!_outcomeIsCurrent(payment.businessId, scope)) return;
    if (answer.result != PaymentRequestCancelResult.failed) {
      final settled = await _afterServerClosed(scope, payment, answer);
      if (settled && entry != null && _pendingServerCancels.remove(entry)) {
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

  /// The server answered a cancel. If a claim won the race the request is
  /// PAID: shown as confirmed, never as cancelled (owner 2026-10-31).
  Future<bool> _afterServerClosed(
    EmployeeHistoryScope scope, PendingPayment payment, PaymentRequestCancelAnswer answer,
  ) async {
    if (!_outcomeIsCurrent(payment.businessId, scope)) return false;
    if (answer.result == PaymentRequestCancelResult.confirmed) {
      final offer = _offerService.offers.where((o) => o.id == answer.matchedOfferId).firstOrNull;
      return _applyServerConfirm(
        payment,
        scope: scope,
        payerName: offer?.payerName,
        offerId: answer.matchedOfferId,
        confirmedAt: answer.confirmedAt,
      );
    }
    if (mounted) _finishCancelled(payment);
    return true;
  }

  Future<bool> _recordConfirmedWithoutCard(
    EmployeeHistoryScope scope,
    String requestId,
    PaymentRequestCancelAnswer answer,
  ) async {
    if (answer.result != PaymentRequestCancelResult.confirmed ||
        !_outcomeIsCurrent(scope.shop, scope) || !await _ensureKnownRequests(scope)) return false;
    // Legacy offline-cancel metadata can be present in Android backups. It
    // must not create History on a different phone or after a scope purge.
    final known = _knownRequests.where((k) => k.requestId == requestId).firstOrNull;
    if (known == null) return true; // no local recovery marker to preserve
    final amountMinor = answer.amountMinor ?? known.amountMinor;
    final payment = PendingPayment(
      id: requestId,
      businessId: scope.shop,
      amountMinor: amountMinor,
      note: '',
      bank: answer.bank.isEmpty ? known.bank : answer.bank,
      queueNumber: known.queueNumber,
      createdAt: DateTime.fromMillisecondsSinceEpoch(known.savedAtMs),
      cashierId: widget.employeePhone,
      cashierName: widget.employeeName,
      status: PendingPaymentStatus.confirmed,
    );
    final alreadyListed = _history.entries.any((e) => e.payment.id == requestId);
    final saved = await _recordConfirmed(
      scope, payment,
      offerId: answer.matchedOfferId,
      // A legacy outcome without a match time must not look newly paid just
      // because this phone reopened today.
      confirmedAt: answer.confirmedAt ?? payment.createdAt,
    );
    if (saved && !alreadyListed && _history.isCurrent(scope)) {
      _showConfirmedSnackBar(payment);
    }
    return saved;
  }

  /// The server has the cancel (or there was nothing left to cancel): the
  /// card leaves with its animation. A failed card keeps its 5 minutes.
  void _finishCancelled(PendingPayment payment) {
    if (payment.status == PendingPaymentStatus.confirmed) return;
    _forgetKnownRequest(payment.id, payment.businessId);
    if (payment.verificationFailed) return;
    payment.cancelByEmployee();
    if (mounted) _removeFromQueue(payment);
  }

  /// Owner 2026-10-30/31: the card stays where it is as "⏳ cancelling ·
  /// check internet" until the server has the cancel — it never leaves and
  /// comes back (no flicker).
  void _showCancelling(PendingPayment payment) {
    if (!_pendingServerCancels.any((c) => c.requestId == payment.id)) return;
    if (!_pendingQueue.contains(payment)) return;
    if (payment.isExpiredAt(_clock.now())) {
      _removeFromQueue(payment);
      return;
    }
    setState(() => payment.cancelPendingOffline = true);
  }

  /// "⏳ cancelling" cards whose cancel is no longer queued (done or dropped).
  void _removeFinishedCancels() {
    if (!mounted) return;
    for (final p in List.of(_pendingQueue)) {
      if (p.cancelPendingOffline &&
          p.status != PendingPaymentStatus.confirmed &&
          !_pendingServerCancels.any((c) => c.requestId == p.id)) {
        _removeFromQueue(p);
      }
    }
  }

  Future<_PendingServerCancel?> _queueServerCancel(PendingPayment payment) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    await _pendingCancelsLoad;
    if (!_historySessionCurrent || uid != _homeUid) return null;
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
    final scope = _historyScope;
    if (!mounted || scope == null || _retryingCancels || _pendingServerCancels.isEmpty) return;
    _retryingCancels = true;
    try {
      final nowMs = _clock.now().millisecondsSinceEpoch;
      final graceMs = PaymentRequest.expiryGrace.inMilliseconds;
      for (final c in List.of(_pendingServerCancels)) {
        if (!_history.isCurrent(scope)) break;
        if (c.uid != scope.uid || c.businessId != scope.shop) {
          _pendingServerCancels.remove(c);
          continue;
        }
        // Still inside its 2-second Undo: not sent yet.
        if (_undoPendingCancels.any((p) => p.id == c.requestId)) continue;
        final card = _pendingQueue.where((p) => p.id == c.requestId && p.businessId == scope.shop).firstOrNull;
        // Undone ([መልስ]) — its card is live again: the intent is stale.
        if (card != null &&
            !card.cancelRequested &&
            !card.cancelPendingOffline &&
            !card.verificationFailed) {
          _pendingServerCancels.remove(c);
          continue;
        }
        final expired = nowMs > c.expiresAtMs + graceMs;
        final answer = await _requestService.cancelRequestWithMatch(
          businessId: c.businessId,
          requestId: c.requestId,
        );
        if (!_history.isCurrent(scope)) break;
        if (answer.result == PaymentRequestCancelResult.failed) {
          // Past expiry + grace nothing can match it any more: drop it.
          if (expired) {
            _pendingServerCancels.remove(c);
            continue;
          }
          break;
        }
        if (answer.result == PaymentRequestCancelResult.confirmed) {
          final saved = card != null
              ? await _afterServerClosed(scope, card, answer)
              : await _recordConfirmedWithoutCard(scope, c.requestId, answer);
          if (!saved) continue; // keep the intent for a durable History retry
        } else if (card != null) {
          await _afterServerClosed(scope, card, answer);
        }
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

  // ── Owner 2026-11-01 (§7l): requests whose outcome this phone must learn ──
  // Device-only, separate from History (ids + amount/bank/number only), so
  // a lost answer, offline time or a restart never hides a confirmation: on
  // the next start each one not pending any more is read once, by id.
  static const int _knownMax = 10;
  final List<_KnownRequest> _knownRequests = [];
  EmployeeHistoryScope? _knownScope;
  Future<bool>? _knownLoad;
  final Stopwatch _knownReconcileWatch = Stopwatch();

  void _resetKnownRequests(EmployeeHistoryScope? scope) {
    _knownScope = scope;
    _knownLoad = null;
    _knownRequests.clear();
    _knownReconcileWatch..stop()..reset();
  }

  Future<bool> _ensureKnownRequests(EmployeeHistoryScope scope) async {
    if (!_history.isCurrent(scope)) return false;
    if (!identical(scope, _knownScope)) _resetKnownRequests(scope);
    final load = _knownLoad ??= _loadKnownRequests(scope);
    final ready = await load;
    if (!ready && identical(_knownLoad, load)) _knownLoad = null;
    return ready && _history.isCurrent(scope);
  }

  Future<void> _rememberKnownRequest(PendingPayment p, EmployeeHistoryScope? scope) async {
    if (scope == null || !_outcomeIsCurrent(p.businessId, scope) ||
        !await _ensureKnownRequests(scope)) return;
    final uid = scope.uid;
    _knownRequests.removeWhere((k) => k.uid == uid && k.businessId == p.businessId && k.requestId == p.id);
    _knownRequests.add(
      _KnownRequest(
        uid: uid,
        businessId: p.businessId,
        requestId: p.id,
        amountMinor: p.amountMinor,
        bank: p.bank,
        queueNumber: p.queueNumber,
        savedAtMs: p.createdAt.millisecondsSinceEpoch,
      ),
    );
    while (_knownRequests.length > _knownMax) {
      _knownRequests.removeAt(0);
    }
    await _saveKnownRequests(scope);
  }

  void _forgetKnownRequest(String requestId, String shop) {
    final scope = _historyScope;
    if (scope == null || scope.shop != shop || !identical(scope, _knownScope)) return;
    final before = _knownRequests.length;
    _knownRequests.removeWhere((k) => k.uid == _homeUid && k.businessId == shop && k.requestId == requestId);
    if (_knownRequests.length != before) unawaited(_saveKnownRequests(scope));
  }

  EmployeeHistoryScope? _reconcilingKnownScope;

  /// Network back / app reopened: at most one bounded pass every 30 s.
  /// No History query or new listener on Firestore.
  Future<void> _reconcileKnownOnline() async {
    final scope = _historyScope;
    if (scope != null) await _reconcileKnownRequests(scope, const {});
  }

  Future<void> _reconcileKnownRequests(EmployeeHistoryScope scope, Set<String> stillPending) async {
    if (identical(_reconcilingKnownScope, scope) || !mounted || !_history.isCurrent(scope) ||
        (_knownReconcileWatch.isRunning && _knownReconcileWatch.elapsed < const Duration(seconds: 30))) return;
    _reconcilingKnownScope = scope;
    try {
      if (!await _ensureKnownRequests(scope) || !mounted) return;
      _knownReconcileWatch..reset()..start();
      final now = _clock.now().toLocal();
      if (_clock.hasServerTime) {
        final cutoff = LocalHistoryRange.retained(now, Entitlements.premium().retentionDays)
            .start.millisecondsSinceEpoch;
        final before = _knownRequests.length;
        _knownRequests.removeWhere((k) => k.savedAtMs < cutoff);
        if (before != _knownRequests.length) unawaited(_saveKnownRequests(scope));
      }
      final toCheck = _knownRequests.where((k) =>
          !stillPending.contains(k.requestId) && !_pendingQueue.any((p) =>
              p.id == k.requestId && p.status != PendingPaymentStatus.confirmed)).toList();
      final answers = await Future.wait(toCheck.map((k) => _requestService.fetchOutcome(
        businessId: k.businessId, requestId: k.requestId,
      )));
      for (var i = 0; i < toCheck.length; i++) {
        if (!mounted || !_history.isCurrent(scope)) return;
        final k = toCheck[i];
        final answer = answers[i];
        if (answer == null) continue;
        switch (answer.result) {
          case PaymentRequestCancelResult.confirmed:
            await _recordConfirmedWithoutCard(scope, k.requestId, answer);
            // _recordConfirmed removes the marker only on a durable ack.
          case PaymentRequestCancelResult.cancelled:
          case PaymentRequestCancelResult.closed:
            _forgetKnownRequest(k.requestId, k.businessId);
          case PaymentRequestCancelResult.pending:
          case PaymentRequestCancelResult.failed:
            break;
        }
      }
    } catch (e) {
      debugPrint('[EmployeeHomeTab] history reconciliation failed: ${e.runtimeType}');
    } finally {
      if (identical(_reconcilingKnownScope, scope)) _reconcilingKnownScope = null;
    }
  }

  Future<bool> _loadKnownRequests(EmployeeHistoryScope scope) async {
    final rows = await _history.readRecovery(scope);
    if (rows == null || !_history.isCurrent(scope)) return false;
    for (final item in rows.take(_knownMax)) {
      final k = _KnownRequest.fromJson(item);
      if (k != null && k.uid == scope.uid && k.businessId == scope.shop &&
          !_knownRequests.any((x) => x.requestId == k.requestId)) {
        _knownRequests.add(k);
      }
    }
    return true;
  }

  Future<bool> _saveKnownRequests(EmployeeHistoryScope scope) => _history.writeRecovery(
    scope, [for (final k in _knownRequests) k.toJson()],
  );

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

  /// Owner 2026-10-31: a locked employee cannot verify by 4 digits today.
  /// From [Offer.oneTapBelowAmountMinor] up a payment always needs them →
  /// no request (unknown lock counts as locked there). Below it, a second
  /// request of the same amount + bank would also force 4 digits → none;
  /// otherwise a warning only. ONE_TAP is still never promised (one
  /// employee, a payer name and no similar payment are needed as well).
  bool _lockAllowsRequest(bool? locked, int amountMinor, String bank) {
    final am = widget.isAmharic;
    final needsDigits = amountMinor >= Offer.oneTapBelowAmountMinor;
    final limit = formatBirr(Offer.oneTapBelowAmountMinor);
    String? block;
    if (locked == null && needsDigits) {
      block = am
          ? 'የቁጥር ማረጋገጫ ሁኔታ አልታወቀም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ። ጥያቄው አልተላከም።'
          : 'Could not check the number verification. Check the internet and try again. Request not sent.';
    } else if (locked == true && needsDigits) {
      block = am
          ? '🔒 የቁጥር ማረጋገጫ ዛሬ ስለተቆለፈ የ$limit ብር እና ከዚያ በላይ ጥያቄ መላክ አይቻልም። ለባለቤቱ ይደውሉ።'
          : '🔒 Number verification is locked today: requests of $limit ETB or more cannot be sent. Call the owner.';
    } else if (locked == true) {
      final now = _clock.now();
      final same = _pendingQueue.any(
        (p) => _isOpenRequest(p, now) && p.amountMinor == amountMinor && p.bank == bank,
      );
      if (same) {
        block = am
            ? '🔒 የቁጥር ማረጋገጫ ስለተቆለፈ ተመሳሳይ መጠንና ባንክ ያለው ሁለተኛ ጥያቄ መላክ አይቻልም። ለባለቤቱ ይደውሉ።'
            : '🔒 Number verification is locked: a second request with the same amount and bank cannot be sent. Call the owner.';
      }
    }
    if (block != null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.black,
            content: Text(block, style: const TextStyle(color: AppColors.white)),
          ),
        );
      return false;
    }
    if (locked == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.pending,
          content: Text(
            am
                ? '⚠️ የቁጥር ማረጋገጫ ዛሬ ተቆልፏል። ይህ ክፍያ 4 ቁጥር ከጠየቀ ለባለቤቱ መደወል ይኖርብዎታል።'
                : '⚠️ Number verification is locked today. If this payment asks for 4 digits, you will have to call the owner.',
          ),
        ),
      );
    }
    return true;
  }

  void _showMaxActiveRequests() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.black,
          content: Text(
            widget.isAmharic
                ? 'በአንድ ጊዜ ከ ${Entitlements.maxConcurrentActiveRequestsPerEmployee} በላይ ንቁ የክፍያ ጥያቄዎች ማስገባት አይቻልም'
                : 'Maximum ${Entitlements.maxConcurrentActiveRequestsPerEmployee} active payment requests allowed at once',
            style: const TextStyle(color: AppColors.white),
          ),
        ),
      );
  }

  /// +5 only counts once the SERVER accepted it (matching on the owner's
  /// phone reads the same count). Bug #2 (owner review 2026-10-25): a failed
  /// +5 is never silent. Time over → card closes; network failure while
  /// time is left → card stays so +5 on the card can be tried again.
  final Set<String> _extending = {};

  String get _extendFailedText => widget.isAmharic
      ? 'ደቂቃ መጨመር አልተሳካም። እባክዎ ኢንተርኔትዎን ያረጋግጡ።'
      : 'Could not add time. Please check your internet.';

  /// Card [+5]: on failure the request and its [+5] stay as they were.
  Future<void> _extendWait(PendingPayment payment) async {
    switch (await _tryExtend(payment)) {
      case _ExtendResult.failed:
        _showSnack(_extendFailedText);
      case _ExtendResult.over:
        _showTimeOver();
      case _ExtendResult.extended:
      case _ExtendResult.confirmed:
      case _ExtendResult.busy:
        break;
    }
  }

  /// One server-counted +5 (card and reminder dialog). Owner 2026-11-12: check the
  /// network first, then ask the server; a failure changes nothing, so the employee
  /// can tap again. The server rule (life + 2 min, at most 2) still decides.
  Future<_ExtendResult> _tryExtend(PendingPayment payment) async {
    if (payment.businessId.isEmpty) return _ExtendResult.failed;
    if (!payment.canExtend) {
      _markExpired(payment);
      return _ExtendResult.over;
    }
    if (!_extending.add(payment.id)) return _ExtendResult.busy;
    if (mounted) setState(() {});
    try {
      try {
        final net = await Connectivity().checkConnectivity();
        if (net.every((r) => r == ConnectivityResult.none)) return _ExtendResult.failed;
      } catch (e) {
        // Unknown network state: the server call below decides.
        debugPrint('⚠️ [EmployeeHomeTab] +5 network check failed: ${e.runtimeType}');
      }
      final result = await _requestService.extend(
        businessId: payment.businessId,
        requestId: payment.id,
        expectedExtensions: payment.extensions,
      );
      if (!mounted) return _ExtendResult.failed;
      final next = result.extensions;
      if (next != null) {
        setState(() => payment.applyServerExtensions(next));
        return _ExtendResult.extended;
      }
      if (result.closed) {
        // Not pending any more: maybe CONFIRMED meanwhile — read it, never guess.
        await _reconcileRequest(payment, quiet: true);
        if (payment.status == PendingPaymentStatus.confirmed) return _ExtendResult.confirmed;
        _markExpired(payment);
        return _ExtendResult.over;
      }
      if (payment.isExpiredAt(_clock.now())) {
        _markExpired(payment);
        return _ExtendResult.over;
      }
      return _ExtendResult.failed;
    } finally {
      _extending.remove(payment.id);
      if (mounted) setState(() {});
    }
  }

  void _markExpired(PendingPayment payment) {
    if (!mounted) return;
    if (payment.status == PendingPaymentStatus.waiting ||
        payment.status == PendingPaymentStatus.awaitingDecision) {
      setState(() => payment.status = PendingPaymentStatus.expired);
    }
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
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.black,
          content: Text(text, style: const TextStyle(color: AppColors.white)),
        ),
      );
  }
  /// Use the same verified invitation as the dashboard and History; an
  /// unresolved or revoked binding cannot be reused for a new request.
  Future<Map<String, String>?> _fetchOwnerContactOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (!mounted || !_historySessionCurrent ||
          results.every((r) => r == ConnectivityResult.none)) return null;
      if (!await AppSession.ensureEmployeeEntitlementScope() ||
          !mounted || !_historySessionCurrent) return null;
      final contact = AppSession.employeeOwnerContact;
      if (contact == null || ((contact['ownerName'] ?? '').isEmpty &&
          (contact['ownerPhoneNumber'] ?? '').isEmpty)) return null;
      return contact;
    } catch (e) {
      debugPrint(
        '⚠️ [EmployeeHomeTab] online/owner check failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  Future<void> _onRefresh() async {
    // O131 (owner 2026-11-19): with the invitation listener attached a
    // removal is told at once by it (EmployeeMainScreen), so the pull asks
    // the server "am I still connected?" only when that listener is not
    // attached (bind failed, offline start).
    if (!AppSession.employeeScopeIsLive) widget.onConnectionCheck?.call();
    await _restorePendingRequests();
    // O125 review 4 (owner): the pull reads no counter — it comes by itself
    // when it changes. Only a listener that failed earlier is started again.
    unawaited(_startSharedToday());
    if (mounted) setState(() {});
  }

  // ══════════════════════════════════════════════════════════════
  // O125: today's shared payments — one listener, read on change only
  // ══════════════════════════════════════════════════════════════
  // Review 4 (owner 2026-11-18): no read on open / return / pull / «ላክ».
  // The service keeps ONE document listener for this user + shop; asking
  // again while it is attached does nothing. This Home is its owner.
  final Object _counterOwner = Object();

  Future<void> _startSharedToday() async {
    if (_planRequestInFlight || _wasBackgrounded) return;
    _planRequestInFlight = true;
    _planRetryTimer?.cancel();
    _planRetryTimer = null;
    _planTryWatch
      ..reset()
      ..start();
    try {
      final bool ready = await _transactionService.prepareEntitlements();
      if (!mounted) return;
      final scope = _historyScope;
      if (scope != null) {
        _learnHistoryClock();
        unawaited(_recoverHistoryReceipts(scope));
        unawaited(_reconcileKnownOnline());
        unawaited(_retryServerCancels());
      }
      if (!ready) {
        // No shop bound (removed, signed out, plan not loaded): no listener.
        _transactionService.stopSharedTodayListening(_counterOwner);
        if (AppSession.employeeScopeDenied) {
          widget.onConnectionCheck?.call();
        }
        _canRetryPlan = true;
        _schedulePlanRetry();
        return;
      }
      _canRetryPlan = false;
      _planRetryStep = 0;
      _transactionService.startSharedTodayListening(_counterOwner);
      // The row may have shown "checking" / the remembered plan.
      setState(() {});
    } catch (e) {
      debugPrint('[EmployeeHomeTab] daily counter start failed: ${e.runtimeType}');
    } finally {
      _planRequestInFlight = false;
    }
  }

  /// O134: next of at most 3 tries (3 s · 10 s · 30 s) after a failure.
  void _schedulePlanRetry() {
    if (!mounted || !_planRetryAllowed ||
        _planRetryStep >= _planRetryDelays.length) return;
    final Duration delay = _planRetryDelays[_planRetryStep];
    _planRetryTimer?.cancel();
    _planRetryTimer = Timer(delay, () {
      _planRetryTimer = null;
      // In the background nothing is asked; the return asks (see resume).
      if (!mounted || _wasBackgrounded || !_planRetryAllowed ||
          _planRequestInFlight) return;
      _planRetryStep++;
      unawaited(_startSharedToday());
    });
  }

  /// O134: the internet came back and the plan is still not confirmed.
  void _retryPlanOnReconnect() {
    if (!mounted || _wasBackgrounded || !_planRetryAllowed ||
        _planRequestInFlight || _planRetryStep >= _planRetryDelays.length) return;
    // A flapping connection must not start a bind per event.
    if (_planTryWatch.isRunning && _planTryWatch.elapsed < _planRetryMinGap) {
      return;
    }
    _planRetryStep++;
    unawaited(_startSharedToday());
  }

  void _onSharedTodayChanged() {
    if (mounted) setState(() {});
  }

  /// O125 review 2 (GPT-6.1): the counter's day is judged on the
  /// server-anchored clock only (never the phone's own date); null = no
  /// server time yet → the count is unknown (no banner, no block).
  DateTime? _counterNow() => _clock.hasServerTime ? _clock.now() : null;

  /// Owner 2026-11-17: no Premium button or page on the employee phone.
  /// Owner 2026-11-18: full = title, «ዛሬ N/limit», then the two ways out
  /// (wait until tomorrow · ask the owner to move to Premium — the second
  /// only for a free shop). Full = blocks; warning = info.
  Future<void> _showDailyLimitSheet({
    required int used,
    required int limit,
    required bool full,
  }) {
    final am = widget.isAmharic;
    final int remaining = (limit - used).clamp(0, limit);
    final String title = full
        ? (am ? 'የዛሬው ገደብ ሞልቷል' : "Today's limit is full")
        : (am ? 'የዛሬው ገደብ ሊሞላ ነው' : "Today's limit is almost used up");
    final String body = full
        ? employeeDailyLimitFullBody(
            isAmharic: am,
            isPremium: _transactionService.isPremium,
          )
        : (am
              ? '$remaining ክፍያ ብቻ ይቀራል።'
              : 'Only $remaining payments are left.');
    final Color accent = full ? AppColors.error : const Color(0xFFF59E0B);
    // O125 review 3 (owner): while this sheet is up the «ክፍያ መጣ» window
    // cannot open (_maybeAutoOpenOffer); when it closes, try at once.
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  full ? Icons.block_rounded : Icons.warning_amber_rounded,
                  color: accent,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              am ? 'ዛሬ $used/$limit' : 'Today $used/$limit',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.black),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(am ? 'እሺ' : 'OK'),
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      if (mounted) _scheduleAutoOpen();
    });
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
  // Owner 2026-11-06: temporary per-request cap (10,000 ETB) while the app
  // is proven with real money; larger requests come later.
  static const int _requestCapMinor = 1000000;

  Future<void> _submitPayment() async {
    if (_submitting) return;
    if (AppSession.employeePaused.value) {
      _showPausedSnack();
      return;
    }
    setState(() => _submitting = true);
    final submitUid = FirebaseAuth.instance.currentUser?.uid;
    final submitGeneration = AppSession.scopeGeneration;
    try {
      final amountStr = _amountController.text.trim();

      // Parse amount
      final amount = InputValidator.parseAmount(amountStr);

      if (amount == null) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              content: Text(
                widget.isAmharic
                    ? 'እባክዎ ትክክለኛ ቁጥር ያስገቡ'
                    : 'Please enter a valid number',
                style: const TextStyle(color: AppColors.white),
              ),
            ),
          );
        return;
      }

      final int amountMinor = (amount * 100).round();

      // Validate amount: 10 ETB .. owner's temporary 10,000 ETB cap
      // (the model/rules bound PaymentRequest.maxAmountMinor stays 50,000).
      if (!InputValidator.isValidAmount(amount) ||
          amountMinor < PaymentRequest.minAmountMinor ||
          amountMinor > _requestCapMinor) {
        String errorMsg;
        final minBirr = PaymentRequest.minAmountMinor ~/ 100;
        final maxBirr = (_requestCapMinor ~/ 100)
            .toString()
            .replaceAllMapped(
              RegExp(r'\B(?=(\d{3})+(?!\d))'),
              (_) => ',',
            );
        if (amountMinor < PaymentRequest.minAmountMinor) {
          errorMsg = widget.isAmharic
              ? 'የክፍያ መጠን ቢያንስ $minBirr ብር መሆን አለበት'
              : 'Amount must be at least $minBirr ETB';
        } else if (amountMinor > _requestCapMinor) {
          errorMsg = widget.isAmharic
              ? 'ከ $maxBirr ብር በላይ መጠየቅ የሚያስችል ባህሪ በቅርቡ ይመጣል። እባክዎ ለአሁኑ $maxBirr ብር ወይም ከዚያ በታች ያስገቡ'
              : 'Requests above $maxBirr ETB are coming soon. For now, please enter $maxBirr ETB or less';
        } else {
          errorMsg = widget.isAmharic
              ? 'እባክዎ ትክክለኛ የክፍያ መጠን ያስገቡ'
              : 'Please enter a valid amount';
        }

        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              content: Text(errorMsg, style: const TextStyle(color: AppColors.white)),
            ),
          );
        return;
      }

      final bank = _effectiveBank;
      if (bank == null) {
        final allBanksDisabled =
            _shopBanks.isEmpty && _disabledBanks.isNotEmpty;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              content: Text(
                allBanksDisabled
                    ? PaymentInputSection.disabledBankMessage(widget.isAmharic)
                    : (widget.isAmharic
                          ? 'እባክዎ ደንበኛው የሚከፍልበትን ባንክ ይምረጡ'
                          : 'Please choose the bank the customer pays with'),
                style: const TextStyle(color: AppColors.white),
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
      // O134 + O163: the row may have shown the remembered plan; the server's
      // answer decides. A bank the confirmed plan or owner does not allow is not sent.
      if (!_shopBanks.contains(bank)) {
        final isOwnerDisabled = _disabledBanks.contains(bank);
        setState(() => _selectedBank = null);
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              duration: const Duration(seconds: 2),
              content: Text(
                isOwnerDisabled
                    ? PaymentInputSection.disabledBankMessage(widget.isAmharic)
                    : PaymentInputSection.lockedBankMessage(
                        bank,
                        widget.isAmharic,
                      ),
                style: const TextStyle(color: AppColors.white),
              ),
            ),
          );
        return;
      }
      // ── O125: today's shared payments ──
      // Review 4 (owner 2026-11-18): «ላክ» reads nothing and waits for
      // nothing — the listener already holds the server's last number.
      // Unknown (no server answer yet, refused) = no block: the server still
      // refuses an offer over the limit (firestore.rules countsThisOffer).
      // "Full" from the kept number is safe: the count only goes up within a
      // day, and the day is judged here on trusted time.
      _transactionService.startSharedTodayListening(_counterOwner);
      final int? usedCount = _transactionService.sharedTodayOn(_counterNow());
      final limitCount = _dailyLimit;
      final limitState = employeeDailyLimitState(
        used: usedCount,
        limit: limitCount,
      );
      // ── Hard block — limit ሙሉ ────────────────────────────────
      if (usedCount != null && limitState == EmployeeDailyLimitState.full) {
        unawaited(
          _showDailyLimitSheet(used: usedCount, limit: limitCount, full: true),
        );
        return;
      }

      // ── Soft warning — ከ 3 ቀሪ ሲቀር አስጠንቅቃ (ክፍያ ግን ይሄዳል) ──
      if (usedCount != null && limitState == EmployeeDailyLimitState.warning) {
        unawaited(
          _showDailyLimitSheet(used: usedCount, limit: limitCount, full: false),
        );
        // Soft warning ላይ ክፍያ ይቀጥላል — return የለም
      }

      // ── Pre-submit Owner Verification Dialog (EMPLOYEE_VERIFICATION_UX.md) ──
      // ── Online only: offline must not create a request that goes nowhere ──
      final ownerContact = await _fetchOwnerContactOnline();
      if (!mounted) return;
      if (ownerContact == null) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              content: Text(
                widget.isAmharic
                    ? 'ኢንተርኔት የለም ወይም የባለቤቱ መረጃ አልተገኘም። ጥያቄው አልተላከም — ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
                    : 'No internet or owner details unavailable. Request not sent — check the internet and try again.',
                style: const TextStyle(color: AppColors.white),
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
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppColors.black,
              content: Text(
                widget.isAmharic
                    ? 'የግብዣዎ መረጃ ያረጀ ነው። ባለቤቱ አስወግዶ እንደገና እንዲጋብዝዎ ይጠይቁ። ጥያቄው አልተላከም።'
                    : 'Your invitation is outdated. Ask the owner to remove and re-invite you. Request not sent.',
                style: const TextStyle(color: AppColors.white),
              ),
            ),
          );
        return;
      }

      // Owner 2026-10-31: is this employee's number check locked today? Read
      // from the server (the lock outlives an app restart), started now so it
      // runs while the owner check / entitlements below are done.
      // 2026-11-03 (issue 3): known today in this session (own reads/entries
      // update it) → no read; the rules still refuse a locked entry.
      final lockNow = _clock.now();
      final lockedFuture = _offerService.lockKnownOn(lockNow)
          ? Future<bool?>.value(_offerService.isEntryLockedOn(lockNow))
          : _offerService.readLockedToday(
              businessId: requestBusinessId,
              serverNow: lockNow,
            );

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
      // The owner may have paused him while the owner check / plan ran.
      if (AppSession.employeePaused.value) {
        _showPausedSnack();
        return;
      }
      final locked = await lockedFuture;
      if (!mounted || !_lockAllowsRequest(locked, amountMinor, bank)) return;

      // ── O52: server first; only a saved request enters the queue ──
      await _flushUndoPendingCancels();
      await _retryServerCancels();
      if (!mounted) return;
      if (AppSession.employeePaused.value) {
        _showPausedSnack();
        return;
      }
      final scopeAtCreate = _historyScope;
      if (!_outcomeIsCurrent(requestBusinessId, scopeAtCreate) ||
          AppSession.employeeOwnerContact?['connectionId'] != requestConnectionId) return;
      final createStartedAt = DateTime.now();
      final created = await _requestService.create(
        businessId: requestBusinessId,
        connectionId: requestConnectionId,
        ownerUid: requestOwnerUid,
        amountMinor: amountMinor,
        bank: bank,
        note: note,
        // Slots this phone believes taken are tried last (fewer 2G round trips).
        busyRequestIds: {
          for (final p in _pendingQueue)
            if (p.status != PendingPaymentStatus.confirmed && p.status != PendingPaymentStatus.cancelled) p.id,
          for (final p in _undoPendingCancels) p.id,
        },
      );
      if (!mounted) return;
      final requestId = created.requestId;
      if (requestId == null) {
        if (created.failure == PaymentRequestCreateFailure.noFreeSlot) {
          _showMaxActiveRequests();
        } else {
          // The live invitation supplies removal; an error itself is not
          // proof of a revoked invitation.
          widget.onConnectionCheck?.call();
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                backgroundColor: AppColors.black,
                content: Text(
                  widget.isAmharic
                      ? 'ጥያቄው አልተላከም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
                      : 'Request not sent. Check the internet and try again.',
                  style: const TextStyle(color: AppColors.white),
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
          submitGeneration != AppSession.scopeGeneration ||
          AppSession.employeeOwnerContact?['connectionId'] != requestConnectionId) {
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

      await _rememberKnownRequest(payment, scopeAtCreate);
      if (!mounted || !_outcomeIsCurrent(requestBusinessId, scopeAtCreate)) return;
      if (!_isKnownRequest(payment.id)) _insertActive(payment);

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
    final now = _clock.now();
    final hint = _offerHint(payment);
    final card = PendingPaymentCard(
      payment: payment,
      now: now,
      isAmharic: widget.isAmharic,
      // A "⏳ cancelling" card has no ✕: it leaves when the server has the cancel.
      onCancel: () {
        if (payment.cancelPendingOffline || payment.cancelRequested) return;
        if (payment.isPast ||
            payment.verificationFailed ||
            payment.status == PendingPaymentStatus.expired) {
          // D3: a final card leaves the screen only — no server call. Failed:
          // its cancel is already saved and retried. Time over with an
          // unknown outcome: still remembered, read by id when online.
          _removeFromQueue(payment);
        } else {
          _cancelPending(payment);
        }
      },
      onExtendWait: () => _extendWait(payment),
      extending: _extending.contains(payment.id),
      offerHint: hint,
      verifyLeft: hint == OfferCardHint.open ? _verifyLeft(payment, now) : null,
      canExtendNow: !payment.isExpiredAt(now) && !payment.isPast,
      onOffer: () => payment.verificationFailed
          ? unawaited(_callOwner())
          : unawaited(_openOffer(payment)),
    );
    return SizeTransition(
      sizeFactor: animation,
      axis: Axis.horizontal,
      child: FadeTransition(
        opacity: animation,
        // D3: final cards sit behind the open ones, dimmed.
        child: payment.isPast ? Opacity(opacity: 0.6, child: card) : card,
      ),
    );
  }

  /// ✕ (owner 2026-10-31): the card stays where it is as "⏳ cancelling…"
  /// — it never jumps out and back. The server cancel starts only after the
  /// 2-second [መልስ] (Undo); the intent is saved at once, so a phone that is
  /// killed during those 2 seconds still cancels after the restart.
  void _cancelPending(PendingPayment payment) {
    if (payment.cancelRequested ||
        payment.cancelPendingOffline ||
        payment.status == PendingPaymentStatus.confirmed) {
      return;
    }
    setState(() => payment.cancelRequested = true);
    _undoPendingCancels.add(payment);
    final queued = _queueServerCancel(payment);

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        content: Text(
          widget.isAmharic ? '⏳ ጥያቄው በመሰረዝ ላይ…' : '⏳ Cancelling the request…',
        ),
        action: SnackBarAction(
          label: widget.isAmharic ? 'መልስ' : 'Undo',
          onPressed: () {
            if (!mounted || !_undoPendingCancels.remove(payment)) return;
            setState(() => payment.cancelRequested = false);
            _pendingServerCancels.removeWhere((c) => c.requestId == payment.id);
            unawaited(_dropQueuedCancel(payment, queued));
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
            _undoPendingCancels.remove(payment)) {
          return _cancelOnServer(payment);
        }
      }),
    );
  }

  /// [መልስ]: the saved cancel intent is dropped again (after it was written).
  Future<void> _dropQueuedCancel(
    PendingPayment payment,
    Future<Object?> queued,
  ) async {
    await queued;
    if (payment.cancelRequested) return; // ✕ pressed again meanwhile
    _pendingServerCancels.removeWhere((c) => c.requestId == payment.id);
    await _savePendingServerCancels();
  }

  /// [ጥያቄውን ሰርዝ] after the time ran out: no Undo, otherwise the same safe
  /// path as ✕ — "⏳ cancelling" until the server has it (owner 2026-10-31).
  /// Only the employee's request is dropped; any real payment record stays
  /// on the owner's phone (Rule 6).
  void _cancelPendingPermanently(PendingPayment payment) {
    if (payment.cancelRequested ||
        payment.cancelPendingOffline ||
        payment.status == PendingPaymentStatus.confirmed) {
      return;
    }
    if (_pendingQueue.contains(payment) && mounted) {
      setState(() => payment.cancelRequested = true);
    }
    unawaited(_cancelOnServer(payment));
  }

  // ══════════════════════════════════════════════════════════════
  // Helpers
  // ══════════════════════════════════════════════════════════════
  void _showHistoryDetail(CompletedTransaction payment) {
    final scope = _displayHistoryScope;
    if (scope == null) return;
    TransactionDetailSheet.show(
      context, _toTransactionModel(payment), widget.isAmharic,
      changes: _transactionService.revision,
      current: () {
        if (!_history.sameOwnerScope(scope)) return null;
        final row = _transactionService.successTransactions.where((t) => t.id == payment.id).firstOrNull;
        return row == null ? null : _toTransactionModel(row);
      },
    );
  }

  String _historySenderName(CompletedTransaction t) => t.senderName.isEmpty
      ? (widget.isAmharic ? 'ደንበኛ' : 'Customer')
      : t.senderName;

  TransactionModel _toTransactionModel(CompletedTransaction t) {
    final bank = bankFromTag(t.bankTag);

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
      senderName: _historySenderName(t),
      senderPhone: t.payerAccount ?? '', // masked (O85), only after the claim
      amount: t.amount,
      amountMinor: t.amountMinor,
      dateTime: t.time,
      paidAt: t.paidAt,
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
    // O125: unknown (not read yet / no internet) = no banner, never a fake 0.
    final int? used = _transactionService.sharedTodayOn(_counterNow());
    if (used == null) return const SizedBox.shrink();
    final limit = _dailyLimit;
    final remaining = (limit - used).clamp(0, limit);
    final limitState = employeeDailyLimitState(used: used, limit: limit);
    final isReached = limitState == EmployeeDailyLimitState.full;
    final isWarning = limitState == EmployeeDailyLimitState.warning;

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
        onTap: () =>
            _showDailyLimitSheet(used: used, limit: limit, full: isReached),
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
                            ? 'የዛሬውን ገደብ ጨርሰዋል ($used/$limit) — እባክዎ ባለቤቱን ያነጋግሩ'
                            : "Today's limit is used up ($used/$limit) — please contact the owner")
                      : (widget.isAmharic
                            ? 'ዛሬ $remaining ክፍያ ብቻ ይቀራል ($used/$limit)'
                            : '$remaining payments left today ($used/$limit)'),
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
            ValueListenableBuilder<bool>(
              valueListenable: AppSession.employeePaused,
              builder: (context, paused, _) => PaymentInputSection(
                amountController: _amountController,
                noteController: _noteController,
                onSubmit: _submitPayment,
                isSubmitting: _submitting,
                paused: paused,
                isAmharic: widget.isAmharic,
                banks: _shopBanks,
                selectedBank: _effectiveBank,
                onBankSelected: (bank) => setState(() => _selectedBank = bank),
                // O95: telebirr · CBE · Abyssinia · Awash always in one row.
                rowBanks: PaymentInputSection.bankRow,
                lockedBanks: _lockedBanks,
                // O163: owner-disabled banks shown closed; tap directs to owner.
                disabledBanks: _disabledBanks,
                // O134: plan not known yet → "checking", not the lock.
                checkingBanks: _checkingBanks,
              ),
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
                          // Uniform compact card height: fits 50,000 ETB + bank
                          // badge + 2-line note + status/action button.
                          height: 194,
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
                      senderName: _historySenderName(t),
                      refNumber: t.refNumber.isEmpty ? '—' : t.refNumber,
                      amount: t.amount,
                      amountMinor: t.amountMinor,
                      time: formatEmployeeCardTime(t.time, isAmharic: widget.isAmharic),
                      bankType: t.bankTag,
                      isAmharic: widget.isAmharic,
                      onTap: () => _showHistoryDetail(t),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

/// Outcome of one [+5]: busy = another +5 for the same request is still running.
enum _ExtendResult { extended, confirmed, over, failed, busy }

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

/// A request this phone created/restored whose final outcome it must learn
/// (owner 2026-11-01). Ids, amount, bank and queue number only.
class _KnownRequest {
  const _KnownRequest({
    required this.uid,
    required this.businessId,
    required this.requestId,
    required this.amountMinor,
    required this.bank,
    required this.queueNumber,
    required this.savedAtMs,
  });

  final String uid;
  final String businessId;
  final String requestId;
  final int amountMinor;
  final String bank;
  final int queueNumber;
  final int savedAtMs;

  Map<String, Object> toJson() => {
    'uid': uid,
    'businessId': businessId,
    'requestId': requestId,
    'amountMinor': amountMinor,
    'bank': bank,
    'queueNumber': queueNumber,
    'savedAtMs': savedAtMs,
  };

  static _KnownRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final uid = json['uid'];
    final businessId = json['businessId'];
    final requestId = json['requestId'];
    final amount = json['amountMinor'];
    final bank = json['bank'];
    final number = json['queueNumber'];
    final savedAt = json['savedAtMs'];
    if (uid is! String ||
        businessId is! String ||
        requestId is! String ||
        amount is! int ||
        bank is! String ||
        number is! int ||
        savedAt is! int) {
      return null;
    }
    return _KnownRequest(
      uid: uid,
      businessId: businessId,
      requestId: requestId,
      amountMinor: amount,
      bank: bank,
      queueNumber: number,
      savedAtMs: savedAt,
    );
  }
}
