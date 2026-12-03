import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/entitlements.dart';

import '../core/core/app_colors.dart';

import '../services/payment_limit_exceeded_sheet.dart';
import 'payment_premium_page.dart';
import 'widgets/premium/upgrade_bottom_sheet.dart';
import 'widgets/home/status_indicators/system_health_card.dart';
import 'widgets/home/status_indicators/connection_badge.dart';
import 'widgets/home/quick_actions_row.dart';
import 'widgets/home/employee_status_section.dart';
import 'widgets/home/recent_messages_section.dart';
import 'widgets/home/bank_chips_section.dart';
import '../services/app_session.dart';
import '../services/owner_sim_lock_service.dart';
import 'widgets/owner_session_actions.dart';
import '../services/ethiopian_date_formatter.dart';
import '../services/entitlements_service.dart';
import '../services/owner_local_ledger_service.dart';

class TodayPaymentsPage extends StatefulWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> employees; // shared from owner_main_screen
  final VoidCallback? onGoToEmployees;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;
  final String businessName;
  final String ownerName;
  final bool isPremium;
  final int announcementCount;
  final VoidCallback? onShowAnnouncements;
  final VoidCallback? onShowUpgradeTeaser;
  final VoidCallback? onOpenDrawer;

  const TodayPaymentsPage({
    super.key,
    required this.isAmharic,
    required this.employees,
    this.onGoToEmployees,
    this.onGoToPremium,
    this.onGoToMessages,
    required this.businessName,
    required this.ownerName,
    required this.isPremium,
    required this.announcementCount,
    this.onShowAnnouncements,
    this.onShowUpgradeTeaser,
    this.onOpenDrawer,
  });

  @override
  State<TodayPaymentsPage> createState() => _TodayPaymentsPageState();
}

class _TodayPaymentsPageState extends State<TodayPaymentsPage>
    with WidgetsBindingObserver {
  static const Color textColor = AppColors.black;

  final _entitlementsService = EntitlementsService();
  late final int _premiumSessionGeneration;
  late final String _premiumSessionUid;

  bool get _hasCurrentPremiumSession =>
      _premiumSessionUid.isNotEmpty &&
      _premiumSessionGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'owner' &&
      AppSession.authUid == _premiumSessionUid &&
      FirebaseAuth.instance.currentUser?.uid == _premiumSessionUid;

  Entitlements get _scopedEntitlements {
    try {
      return _hasCurrentPremiumSession
          ? AppSession.ownerPlanView.plan
          : Entitlements.free;
    } catch (e) {
      debugPrint(
        '[TodayPaymentsPage] entitlement read failed: ${e.runtimeType}',
      );
      return Entitlements.free;
    }
  }

  StreamSubscription<Entitlements>? _entitlementSub;
  StreamSubscription<User?>? _premiumAuthSub;
  bool _entitlementStreamFailed = false;

  Entitlements get _entitlements =>
      _entitlementStreamFailed ? Entitlements.free : _scopedEntitlements;

  void _refreshEntitlements({bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _entitlementStreamFailed = failed;
    });
  }

  void _listenToEntitlements() {
    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    try {
      _entitlementSub = _entitlementsService.stream.listen(
        // Ignore queued payloads; render the current session-scoped value.
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint(
            '[TodayPaymentsPage] entitlement stream failed: ${e.runtimeType}',
          );
          _refreshEntitlements(failed: true);
        },
      );
      _premiumAuthSub = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint(
            '[TodayPaymentsPage] auth stream failed: ${e.runtimeType}',
          );
          _refreshEntitlements(failed: true);
        },
      );
    } catch (e) {
      debugPrint(
        '[TodayPaymentsPage] entitlement setup failed: ${e.runtimeType}',
      );
      _entitlementStreamFailed = true;
    }
  }

  Future<void> _cancelEntitlementSubscription(
    StreamSubscription<dynamic>? subscription,
  ) async {
    try {
      await subscription?.cancel();
    } catch (e) {
      debugPrint(
        '[TodayPaymentsPage] entitlement cancel failed: ${e.runtimeType}',
      );
    }
  }

  final ScrollController _scrollController = ScrollController();

  // AppColors.premium (same hue) much darker: a calm dark gold for the small header badge.
  static const Color _darkGold = Color(0xFF8A5906);
  static const double _avatarSize = 38;
  static const double _avatarGap = 10;
  bool _amountHidden = false; // eye on the money line (memory only)

  // §7w: real phone state. null = not checked yet (banner stays hidden, no false alarm).
  static const MethodChannel _healthChannel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );
  bool? _notificationEnabled;
  bool? _backgroundRunning; // true = battery saver may NOT stop the app
  bool _simPermissionNeeded = false; // PR 2: owner SIM lock paused capture
  int? _yesterdayCount; // null = could not be read (no fake 0)

  // ── Owner ledger: LOCAL (SQLite) source of truth for the owner's own income ──
  // Zero Firestore reads. Part C: payments are no longer uploaded to
  // paymentEvents, so this page opens no Firestore listener for them.
  final OwnerLocalLedgerService _ledger = OwnerLocalLedgerService();
  OwnerLedgerTotals _totals = OwnerLedgerTotals.empty;
  List<Map<String, dynamic>> _localMessages = const [];
  StreamSubscription<void>? _ledgerChangeSub;
  // §7t point 2: one timer to the moment a "looking for a request" row turns
  // "no request" (nothing is written then), instead of a reload every minute.
  Timer? _flipTimer;
  Timer? _midnightTimer;
  Timer? _agoTicker; // repaints "ከX ደቂቃ በፊት" only (no read)
  bool _ledgerLoading = false;
  bool _ledgerAgain = false;

  Future<void> _reloadLedger() async {
    // §7t: a change signal during a read is not dropped — one more read follows.
    if (_ledgerLoading) {
      _ledgerAgain = true;
      return;
    }
    _ledgerLoading = true;
    try {
      do {
        _ledgerAgain = false;
        final results = await Future.wait<Object?>([
          _ledger.todayTotals(),
          _ledger.recentIncoming(limit: 20),
          _ledger.yesterdayCount(),
        ]);
        if (!mounted) return;
        setState(() {
          _totals = results[0] as OwnerLedgerTotals;
          _localMessages = results[1] as List<Map<String, dynamic>>;
          _yesterdayCount = results[2] as int?;
        });
        _scheduleLedgerTimers();
      } while (_ledgerAgain && mounted);
    } catch (e) {
      // ignore: avoid_print
      print('[TodayPaymentsPage] ledger reload error: ${e.runtimeType}');
    } finally {
      _ledgerLoading = false;
    }
  }

  void _scheduleLedgerTimers() {
    _flipTimer?.cancel();
    final flip = OwnerLocalLedgerService.nextCheckingFlip(
      _localMessages,
      DateTime.now(),
    );
    if (flip != null) {
      _flipTimer = Timer(flip + const Duration(seconds: 1), _reloadLedger);
    }
    final inProgress = _localMessages.any(
      (m) => m['ownerState'] == 'checking' || m['ownerState'] == 'sent',
    );
    if (inProgress && _agoTicker == null) {
      _agoTicker = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!inProgress) {
      _agoTicker?.cancel();
      _agoTicker = null;
    }
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      if (!mounted) return;
      setState(() {});
      unawaited(_reloadLedger());
      _scheduleMidnightRefresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleMidnightRefresh();
      _refreshEntitlements();
      _reloadLedger();
      _listenSharedToday(); // no read while the listener is attached
      unawaited(_checkSystemHealth()); // back from Settings
    }
  }

  Future<bool> _askNative(String method) async {
    try {
      return (await _healthChannel.invokeMethod<bool>(method)) == true;
    } catch (e) {
      // ignore: avoid_print
      print('[TodayPaymentsPage] $method failed: ${e.runtimeType}');
      return false; // fail closed: the banner shows
    }
  }

  Future<void> _checkSystemHealth() async {
    final bool notif = await _askNative('isNotificationListenerEnabled');
    final bool battery = await _askNative('isBatteryUnrestricted');
    // PR 2: also enforces the SIM rule (a new SIM signs out right here).
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final simStatus = AppSession.role == 'owner'
        ? await OwnerSimLockService.instance.check(uid)
        : 'unknown';
    if (!mounted) return;
    setState(() {
      _notificationEnabled = notif;
      _backgroundRunning = battery;
      _simPermissionNeeded = OwnerSimLockService.permissionNeededStatuses
          .contains(simStatus);
    });
  }

  /// PR 2 health-card button: Android permission (Settings when blocked). If
  /// this phone's SIMs are not registered yet, the PIN is asked once (App Lock
  /// screen → PIN) and the SIMs are registered there.
  Future<void> _fixSimPermission() async {
    final sim = OwnerSimLockService.instance;
    final status = await sim.requestPermission();
    if (!mounted) return;
    if (status == 'blocked') {
      await sim.openAppSettings();
      return;
    }
    if (status != 'granted') return;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final simStatus = await sim.check(uid);
    if (!mounted) return;
    if (OwnerSimLockService.enrolNeededStatuses.contains(simStatus)) {
      await lockOwnerApp(context);
      return;
    }
    unawaited(_checkSystemHealth());
  }

  // ── Task 4 B: today's shared-payment counter (owner only) ──
  // ONE document, businesses/{id}/dailyCounters/offers, which the native
  // publisher writes and firestore.rules guard (offerDailyLimit). The limit
  // shown comes from Entitlements.dailyPaymentLimit, never a literal.
  // null = not known (no server answer, refused, bad data): never a fake 0.
  // O125 review 4 (owner 2026-11-18): one document LISTENER instead of a
  // server read on open / return / pull / every ledger signal — the server
  // sends the document once and again only when the number changes, so
  // "nothing new" costs no read. Only a server snapshot is used.
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sharedTodaySub;
  String _sharedTodaySubBusinessId = '';
  bool _sharedTodayKnown = false;
  bool _sharedTodayExists = false;
  Object? _sharedTodayDocDay;
  Object? _sharedTodayDocCount;
  DateTime? _sharedTodayFailedAt;

  /// Today's count from the last server snapshot; a document of an older
  /// day counts as 0 without a new read.
  int? get _sharedToday {
    if (!_sharedTodayKnown || !_hasCurrentPremiumSession) return null;
    // Same UTC day number as firestore.rules utcDay().
    final int today = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 86400000;
    return sharedTodayFromCounter(
      exists: _sharedTodayExists,
      data: <String, dynamic>{
        'day': _sharedTodayDocDay,
        'count': _sharedTodayDocCount,
      },
      utcDay: today,
    );
  }

  // No setState here: also called from dispose().
  void _cancelSharedTodaySub() {
    final sub = _sharedTodaySub;
    _sharedTodaySub = null;
    _sharedTodaySubBusinessId = '';
    if (sub == null) return;
    unawaited(
      sub.cancel().catchError((Object e) {
        debugPrint(
          '[TodayPaymentsPage] counter listener cancel failed: ${e.runtimeType}',
        );
      }),
    );
  }

  void _stopSharedToday() {
    _cancelSharedTodaySub();
    if (!_sharedTodayKnown) return;
    _sharedTodayKnown = false;
    _sharedTodayExists = false;
    _sharedTodayDocDay = null;
    _sharedTodayDocCount = null;
    if (mounted) setState(() {});
  }

  /// Starts the one counter listener for this owner + shop. Safe to call
  /// again and again (open, return, pull, ledger signal): while it is
  /// attached nothing happens and nothing is read. After a failure it is
  /// tried again only [counterListenerMayStart]'s gap later.
  void _listenSharedToday() {
    try {
      final String businessId = AppSession.businessId.trim();
      if (!_hasCurrentPremiumSession || businessId.isEmpty) {
        _stopSharedToday();
        return;
      }
      final DateTime? failedAt = _sharedTodayFailedAt;
      final bool listening =
          _sharedTodaySub != null && _sharedTodaySubBusinessId == businessId;
      if (!counterListenerMayStart(
        listening: listening,
        sinceFailure: failedAt == null
            ? null
            : DateTime.now().difference(failedAt).abs(),
      )) {
        return;
      }
      // A listener of another shop (if any) ends here.
      _stopSharedToday();
      debugPrint('[TodayPaymentsPage] counter listen: started');
      _sharedTodaySubBusinessId = businessId;
      _sharedTodaySub = FirebaseFirestore.instance
          .collection('businesses')
          .doc(businessId)
          .collection('dailyCounters')
          .doc('offers')
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snap) => _onSharedTodaySnapshot(businessId, snap),
            onError: (Object e) => _onSharedTodayError(businessId, e),
          );
    } catch (e) {
      debugPrint(
        '[TodayPaymentsPage] counter listener start failed: ${e.runtimeType}',
      );
    }
  }

  void _onSharedTodaySnapshot(
    String businessId,
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    try {
      // A late event of a listener that was already replaced or stopped.
      if (businessId != _sharedTodaySubBusinessId) return;
      // Signed out / another shop meanwhile: this number belongs to nobody.
      if (!_hasCurrentPremiumSession ||
          businessId != AppSession.businessId.trim()) {
        _stopSharedToday();
        return;
      }
      // A cached copy is not a server answer: wait for the server one.
      if (snap.metadata.isFromCache) return;
      final Map<String, dynamic>? data = snap.data();
      final Object? day = data?['day'];
      final Object? count = data?['count'];
      // The same server answer again (internet came back, nothing new).
      if (_sharedTodayKnown &&
          _sharedTodayExists == snap.exists &&
          _sharedTodayDocDay == day &&
          _sharedTodayDocCount == count) {
        return;
      }
      if (!mounted) return;
      debugPrint('[TodayPaymentsPage] counter update');
      setState(() {
        _sharedTodayKnown = true;
        _sharedTodayExists = snap.exists;
        _sharedTodayDocDay = day;
        _sharedTodayDocCount = count;
      });
    } catch (e) {
      debugPrint(
        '[TodayPaymentsPage] counter snapshot failed: ${e.runtimeType}',
      );
    }
  }

  // Firestore ends a listener on an error (refused, quota). Shown as
  // "unknown", never 0; tried again later, never in a loop.
  void _onSharedTodayError(String businessId, Object e) {
    try {
      if (businessId != _sharedTodaySubBusinessId) return;
      debugPrint(
        '[TodayPaymentsPage] daily counter listener failed: ${e.runtimeType}',
      );
      _sharedTodayFailedAt = DateTime.now();
      _stopSharedToday();
    } catch (err) {
      debugPrint(
        '[TodayPaymentsPage] counter error handling failed: ${err.runtimeType}',
      );
    }
  }

  // 1,234.50 style; integer math only (Rule 5).
  String _formatMinor(int minor) {
    final int whole = minor ~/ 100;
    final int frac = minor % 100;
    final String w = whole.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    return frac == 0 ? w : '$w.${frac.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _listenToEntitlements();
    unawaited(_checkSystemHealth());

    // Local ledger: load now, on resume, on pull-to-refresh and on every native
    // change signal (new payment, Task 6 state, employee names — §7t), plus one
    // timer for the 2-minute "checking" window. Part C: no paymentEvents listener.
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
    _reloadLedger();
    _listenSharedToday();
    _ledgerChangeSub = OwnerLocalLedgerService.changes.listen(
      (_) {
        _reloadLedger();
        _listenSharedToday(); // no read while the listener is attached
      },
      onError: (Object e) {
        // ignore: avoid_print
        print('[TodayPaymentsPage] ledger signal error: ${e.runtimeType}');
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cancelEntitlementSubscription(_entitlementSub));
    unawaited(_cancelEntitlementSubscription(_premiumAuthSub));
    // The shared EntitlementsService is owned by AppSession, not this route.
    _ledgerChangeSub?.cancel();
    _cancelSharedTodaySub();
    _flipTimer?.cancel();
    _agoTicker?.cancel();
    _midnightTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  // ── "ሰራተኛ ይመዝግቡ" — limit check ──────────────────────────
  void _onAddEmployeeFromHome() {
    if (AppSession.ownerPlanChecking) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(AppSession.ownerPlanCheckingLabel(widget.isAmharic)),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    final int employeeCount = widget.employees.length;
    // O43 / D9: Free 1 · Premium 2 from Entitlements (legacy flag not used here).
    final entitlements = _entitlements;
    final bool isPremium = entitlements.isPremium;
    final int employeeLimit = entitlements.maxEmployees;
    final bool limitReached = employeeCount >= employeeLimit;

    if (limitReached) {
      if (isPremium) return;
      // Free employee limit reached — open the employee upgrade sheet.
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: employeeCount,
        limitCount: employeeLimit,
        isPremium: isPremium,
        isEmployeeLimit: true,
        onSeePlans: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PaymentPremiumPage(
              isAmharic: widget.isAmharic,
              onFinished: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        isHardBlock: true,
      );
    } else {
      // Limit አልሞላም — Employees tab ይሄዳል
      widget.onGoToEmployees?.call();
    }
  }

  Future<void> _onRefresh() async {
    // O125 review 4: the pull reloads the local ledger only; the counter
    // comes by itself when it changes (a failed listener is started again).
    _listenSharedToday();
    if (_hasCurrentPremiumSession && AppSession.businessId.isNotEmpty) {
      AppSession.ensureOwnerPlanListening();
      unawaited(_entitlementsService.ensureReady(AppSession.businessId));
    }
    await _reloadLedger();
  }

  Future<void> _openHealthSettings(String method) async {
    final bool opened = await _askNative(method);
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            widget.isAmharic ? 'Settings መክፈት አልተቻለም' : 'Could not open Settings',
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;

    // ✅ Owner income = LOCAL ledger (counts + SUM in integer minor units).
    // §7t (owner E2): ✅ confirmed by an employee ONLY · ⏳ looking for a
    // request + offered to an employee · ⚠️ please check.
    final int forwardedCount = _totals.confirmedCount;
    final int reviewCount = _totals.reviewCount;
    final int notSharedCount = _totals.noRequestCount;
    final displayName = widget.ownerName.isNotEmpty ? widget.ownerName : 'ባለቤት';
    final initials = displayName.isNotEmpty
        ? displayName[0].toUpperCase()
        : '?';
    final String ownerShown = widget.ownerName.trim();
    final String greeting = ownerShown.isEmpty
        ? (isAmharic ? 'ሰላም' : 'Hello')
        : (isAmharic ? 'ሰላም፣ $ownerShown' : 'Hello, $ownerShown');

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      // verticalDirection.up: the first child sits at the bottom, the header (last child) is
      // painted last = on top, so the badge hanging on its edge is not covered when scrolling.
      body: Column(
        verticalDirection: VerticalDirection.up,
        children: [
          // ***** Scrollable section *****
          Expanded(
            child: RefreshIndicator(
              color: AppColors.blue,
              backgroundColor: Colors.white,
              onRefresh: _onRefresh,
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 90),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ***** 1. System Status Banner (notification + background only) *****
                    SystemStatusBanner(
                      notificationEnabled: _notificationEnabled,
                      backgroundRunning: _backgroundRunning,
                      simPermissionNeeded: _simPermissionNeeded,
                      onFixSimPermission: _fixSimPermission,
                      isAmharic: isAmharic,
                      onFixNotification: () => _openHealthSettings(
                        'openNotificationListenerSettings',
                      ),
                      onFixBackground: () =>
                          _openHealthSettings('openBatterySettings'),
                    ),
                    const SizedBox(height: 12),

                    // ***** 1b. Today's shared payments: N / limit (Task 4 B) *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: AppSession.ownerPlanChecking
                          ? Text(AppSession.ownerPlanCheckingLabel(isAmharic))
                          : _buildSharedTodayLine(isAmharic: isAmharic),
                    ),
                    const SizedBox(height: 12),

                    // ***** 2. Business Insight Card (Card B only - the chart card) *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _buildInsightCard(
                        isAmharic: isAmharic,
                        change: DailyChange(
                          _totals.totalCount,
                          _yesterdayCount,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ***** 3. Recent Payment Messages *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: RecentMessagesSection(
                        isAmharic: isAmharic,
                        messages: _localMessages,
                        onChanged: () {
                          if (mounted) setState(() {});
                        },
                        onViewAll: widget.onGoToMessages,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ***** 4. Quick Actions *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.flash_on_rounded,
                            size: 17,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            isAmharic ? 'ፈጣን ምርጫዎች' : 'Quick Actions',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: HomeQuickActions(
                        isAmharic: isAmharic,
                        onGoToEmployees: widget.onGoToEmployees,
                        onGoToBanks: () {
                          if (_scrollController.hasClients) {
                            _scrollController.animateTo(
                              _scrollController.position.maxScrollExtent,
                              duration: const Duration(milliseconds: 500),
                              curve: Curves.easeInOut,
                            );
                          }
                        },
                        onGoToPremium: widget.onGoToPremium,
                        onGoToMessages: widget.onGoToMessages,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ***** 5. Employee Status *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: EmployeeStatusSection(
                        isAmharic: isAmharic,
                        employees: widget.employees,
                        onViewAll: widget.onGoToEmployees,
                        onAddEmployee: _onAddEmployeeFromHome,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ***** 6. Banks *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: BankChipsSection(
                        isAmharic: isAmharic,
                        isPremium: _entitlements.isPremium,
                        onPremiumTap: () {
                          // Show bottom sheet instead of going to full page
                          showUpgradeBottomSheet(
                            context: context,
                            isAmharic: isAmharic,
                            onSeePlans: () {
                              if (widget.onGoToPremium != null) {
                                widget.onGoToPremium!();
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ***** ቋሚ ክፍል (Fixed - scroll አይደረግበትም) *****
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFF1E88E5), // ብርሃን ያለው ሰማያዊ
                      const Color(0xFF1976D2), // Medium blue
                      const Color(0xFF1565C0), // Darker blue
                    ],
                    stops: [0.0, 0.5, 1.0],
                  ),
                  // ✅ Rounded bottom corners for smooth transition
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(32),
                    bottomRight: Radius.circular(32),
                  ),
                  // ✅ Enhanced shadow
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF1976D2).withValues(alpha: 0.30),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      // ── AppBar content (avatar, business name, bell, upgrade button) ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                        child: Row(
                          children: [
                            // Avatar - white glass effect with better size
                            Builder(
                              builder: (ctx) => GestureDetector(
                                onTap: widget.onOpenDrawer,
                                child: Container(
                                  width: _avatarSize,
                                  height: _avatarSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.white.withValues(
                                      alpha: 0.25,
                                    ),
                                    border: Border.all(
                                      color: AppColors.white.withValues(
                                        alpha: 0.40,
                                      ),
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.black.withValues(
                                          alpha: 0.08,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    initials,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.white,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: _avatarGap),
                            // Shop name on a soft pill, on the same line as the avatar
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.white.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.white.withValues(
                                        alpha: 0.24,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    widget.businessName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.white,
                                      fontSize: 15,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            // Notification bell: small circle, tap area a bit larger than it looks
                            GestureDetector(
                              key: const ValueKey('home_bell'),
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onShowAnnouncements,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(7, 6, 0, 6),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      width: 26,
                                      height: 26,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.white.withValues(
                                          alpha: 0.20,
                                        ),
                                        border: Border.all(
                                          color: AppColors.white.withValues(
                                            alpha: 0.30,
                                          ),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.notifications_none_rounded,
                                        color: AppColors.white,
                                        size: 14,
                                      ),
                                    ),
                                    if (widget.announcementCount > 0)
                                      Positioned(
                                        top: -3,
                                        right: -3,
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            minWidth: 16,
                                          ),
                                          height: 16,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          decoration: const BoxDecoration(
                                            color: AppColors.error,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            '${widget.announcementCount}',
                                            style: const TextStyle(
                                              color: AppColors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            // Premium badge: same gold hue, a little darker and smaller (icon only when premium)
                            if (!AppSession.ownerPlanChecking)
                            GestureDetector(
                              onTap: widget.onShowUpgradeTeaser,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                padding: EdgeInsets.symmetric(
                                  horizontal: _entitlements.isPremium ? 10 : 9,
                                  vertical: _entitlements.isPremium ? 8 : 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _darkGold,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _darkGold.withValues(alpha: 0.18),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                child: _entitlements.isPremium
                                    ? const Icon(
                                        Icons.star_rounded,
                                        color: AppColors.white,
                                        size: 16,
                                      )
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            color: AppColors.white,
                                            size: 12,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            isAmharic ? 'ያሳድጉ' : 'Upgrade',
                                            style: const TextStyle(
                                              color: AppColors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 10.5,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ── "3 stats" Analytics card content (seamlessly integrated) ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
                        child: _buildTodayStatsContent(
                          isAmharic: isAmharic,
                          totalIncoming: _totals.totalCount,
                          totalMinor: _totals.totalMinor,
                          forwardedCount: forwardedCount,
                          reviewCount: reviewCount,
                          notSharedCount: notSharedCount,
                          greeting: greeting,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Hangs on the bottom edge of the blue header (half on blue, half on white).
              Positioned(
                left: 0,
                right: 0,
                bottom: -8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [ConnectionBadge(isAmharic: isAmharic)],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Helper: Build the stats content (date + total + 3 stats) ──
  Widget _buildTodayStatsContent({
    required bool isAmharic,
    required int totalIncoming,
    required int totalMinor,
    required int forwardedCount,
    required int reviewCount,
    required int notSharedCount,
    required String greeting,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Row 1: greeting under the name (left) · date under "Upgrade" (right) ──
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: _avatarSize + _avatarGap),
                child: Text(
                  greeting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.white.withValues(alpha: 0.78),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // The date sits a little lower than the greeting line.
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: AppColors.white.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _getFormattedDate(),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.white.withValues(alpha: 0.92),
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // ── Row 2: big total + 3 stats (no dividers, equal-width columns) ──
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Total block
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  totalIncoming.toString(),
                  style: const TextStyle(
                    fontSize: 36,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isAmharic ? 'ጠቅላላ መልዕክቶች' : 'Total Messages',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.white.withValues(alpha: 0.65),
                    letterSpacing: 0.1,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _amountHidden
                          ? '•••• ${isAmharic ? 'ብር' : 'ETB'}'
                          : '${_formatMinor(totalMinor)} ${isAmharic ? 'ብር' : 'ETB'}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.white,
                      ),
                    ),
                    GestureDetector(
                      key: const ValueKey('home_amount_eye'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _amountHidden = !_amountHidden),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                        child: Icon(
                          _amountHidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 14,
                          color: AppColors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(width: 16),

            // 3 stat chips in equal-width Expanded columns (no dividers)
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: _StatChip(
                      icon: Icons.check_circle_outline_rounded,
                      value: forwardedCount,
                      label: isAmharic ? 'ተረጋግጧል' : 'Confirmed',
                      iconColor: AppColors.white,
                    ),
                  ),
                  Expanded(
                    child: _StatChip(
                      icon: Icons.error_outline_rounded,
                      value: reviewCount,
                      label: isAmharic ? 'ግምገማ' : 'Review',
                      iconColor: const Color(0xFFFFD27A),
                    ),
                  ),
                  Expanded(
                    child: _StatChip(
                      icon: Icons.remove_circle_outline_rounded,
                      value: notSharedCount,
                      label: isAmharic ? 'ያልተጋሩ' : 'Not shared',
                      iconColor: AppColors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Helper: "Shared with employees today: N / limit" (Task 4 B) ──
  Widget _buildSharedTodayLine({required bool isAmharic}) {
    final int limit = _entitlements.dailyPaymentLimit;
    final int? used = _sharedToday;
    final bool full = used != null && used >= limit;
    final Color tone = full ? AppColors.error : AppColors.greyDark;
    final String value = used == null ? '— / $limit' : '$used / $limit';
    final String? note = used == null
        ? (isAmharic ? 'አልታወቀም' : 'Unknown')
        : full
        ? (isAmharic ? 'ሞልቷል' : 'Full')
        : null;
    return Container(
      key: const ValueKey('home_shared_today'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: full ? AppColors.error : AppColors.greyLight),
      ),
      child: Row(
        children: [
          Icon(Icons.send_rounded, size: 16, color: tone),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isAmharic
                  ? 'ዛሬ ለሰራተኛ የተላኩ ክፍያዎች'
                  : 'Payments sent to employees today',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.greyDark,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: full ? AppColors.error : AppColors.black,
            ),
          ),
          if (note != null) ...[
            const SizedBox(width: 6),
            Text(
              note,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: tone,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Helper: Build the Insight card (today's payment messages vs yesterday, §7w) ──
  Widget _buildInsightCard({
    required bool isAmharic,
    required DailyChange change,
  }) {
    final int diff = change.diff;
    final bool isUp = diff > 0;
    final bool isDown = diff < 0;
    final String big = !change.known
        ? '—'
        : change.hasPercent
        ? '${change.percent > 0 ? '+' : ''}${change.percent}%'
        : (diff > 0 ? '+$diff' : '$diff');
    final String? badge = !change.known
        ? null
        : isUp
        ? (isAmharic ? 'ጨምሯል' : 'Increased')
        : isDown
        ? (isAmharic ? 'ቀንሷል' : 'Decreased')
        : (isAmharic ? 'እኩል' : 'Same');
    final String sub = !change.known
        ? (isAmharic ? 'ንጽጽር አልተገኘም' : 'Comparison unavailable')
        : (isAmharic
              ? 'ትናንት ${change.yesterday} · ዛሬ ${change.today}'
              : 'Yesterday ${change.yesterday} · Today ${change.today}');

    return GestureDetector(
      onTap: widget.onGoToMessages,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.greyLight),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.greyBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                isDown
                    ? Icons.trending_down_rounded
                    : (isUp
                          ? Icons.trending_up_rounded
                          : Icons.trending_flat_rounded),
                size: 22,
                color: AppColors.greyDark,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isAmharic ? 'የዛሬ የክፍያ መልዕክቶች' : "Today's payment messages",
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.greyDark,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        big,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.black,
                          height: 1.1,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.greyBackground,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.greyLight),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.greyDark,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyMedium,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (change.known) ...[
                  _buildSparkline(AppColors.greyMedium, change),
                  const SizedBox(height: 4),
                ],
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.blue,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Direction only (§7w): yesterday → today. Down if today is less, up if more,
  // flat if equal. Two real values, nothing stored, nothing extra read.
  Widget _buildSparkline(Color color, DailyChange change) {
    final int diff = change.diff;
    final List<double> points = diff > 0
        ? const [0.2, 0.85]
        : diff < 0
        ? const [0.85, 0.2]
        : const [0.5, 0.5];
    return CustomPaint(
      size: const Size(52, 22),
      painter: _SparklinePainter(points: points, color: color),
    );
  }

  // ── Ethiopian calendar helper ──
  String _getFormattedDate() => EthiopianDateFormatter.compact(
    DateTime.now(),
    isAmharic: widget.isAmharic,
  );

  // ── Helper: internet pill is now in the header row above ──
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatChip — compact icon + number + label
// ─────────────────────────────────────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  final Color iconColor;

  const _StatChip({
    required this.icon,
    required this.value,
    required this.label,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(height: 3),
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.white,
            height: 1.0,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w500,
            color: AppColors.white.withValues(alpha: 0.60),
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SparklinePainter — simple sparkline painter
// ─────────────────────────────────────────────────────────────────────────────
class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;

  _SparklinePainter({required this.points, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.90)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final path = Path();
    final fillPath = Path();
    final step = size.width / (points.length - 1);

    Offset? prev;
    for (int i = 0; i < points.length; i++) {
      final x = i * step;
      final y = size.height - (points[i] * size.height * 0.85 + 1);
      final pt = Offset(x, y);

      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, size.height);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        // smooth bezier
        final cp1 = Offset(prev!.dx + step * 0.5, prev.dy);
        final cp2 = Offset(pt.dx - step * 0.5, pt.dy);
        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
        fillPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
      }
      prev = pt;
    }

    fillPath.lineTo(prev!.dx, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    // dot at last visible point
    canvas.drawCircle(prev, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.color != color;
}

/// O125 review 4: a counter listener (owner Home, employee Home) starts only
/// when none is attached for this user + shop ([listening] false), and
/// after a failure only [retryGap] later ([sinceFailure] null = no failure).
/// So open / return / pull / «ላክ» may all ask: an attached listener is
/// never started twice and a refused one is not retried in a loop.
bool counterListenerMayStart({
  required bool listening,
  required Duration? sinceFailure,
  Duration retryGap = const Duration(seconds: 60),
}) {
  if (listening) return false;
  return sinceFailure == null || sinceFailure >= retryGap;
}

/// Task 4 B: today's count from the dailyCounters/offers document.
/// Missing document or an older day = 0 (nothing shared yet today).
/// Malformed fields = null ("unknown"), never a guessed number.
int? sharedTodayFromCounter({
  required bool exists,
  required Map<String, dynamic>? data,
  required int utcDay,
}) {
  if (!exists) return 0;
  final Object? day = data?['day'];
  final Object? count = data?['count'];
  if (day is! int || count is! int || count < 0) return null;
  if (day < utcDay) return 0;
  return count;
}
