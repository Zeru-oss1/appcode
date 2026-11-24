import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/entitlements.dart';

import '../core/core/app_colors.dart';
import '../services/bank_filter_service.dart';
import 'widgets/messages/messages_search_filter_section.dart';
import 'widgets/messages/messages_stats_strip.dart';
import 'widgets/messages/message_card.dart';
import 'widgets/messages/message_detail_sheet.dart';
import 'widgets/messages/messages_empty_and_loading.dart';
import 'widgets/messages/messages_day_picker.dart';
import 'payment_premium_page.dart';

import '../services/app_session.dart';
import '../services/entitlements_service.dart';
import '../services/plan_hint.dart';
import '../services/owner_local_ledger_service.dart';
import '../services/review_seen_service.dart';

class NotificationsLogPage extends StatefulWidget {
  final bool isAmharic;
  final VoidCallback? onGoToEmployees; // §7t E5: "connect your employee" banner

  final bool isActive;

  const NotificationsLogPage({
    super.key,
    required this.isAmharic,
    this.onGoToEmployees,
    this.isActive = true,
  });

  @override
  State<NotificationsLogPage> createState() => _NotificationsLogPageState();
}

/// §7t (owner point 3/4): what the page showed last time in THIS session, so
/// coming back from another tab shows it at once (and refreshes behind it).
/// Memory only; keyed by account + shop + session generation (sign-out → miss).
class _LogPageCache {
  _LogPageCache(this.key);
  final String key;
  List<Map<String, dynamic>> rows = const [];
  OwnerLedgerTotals today = OwnerLedgerTotals.empty;
  // Review badge rows (newest _maxRows), independent of the list's limit.
  List<Map<String, dynamic>> reviewRows = const [];
  int limit = _NotificationsLogPageState._pageSize;
  String filter = 'all';
  String search = '';
  DateTime? date;

  static _LogPageCache? _last;
  static String get currentKey =>
      '${AppSession.authUid}|${AppSession.businessId}|${AppSession.scopeGeneration}';
  static _LogPageCache? get current {
    final c = _last;
    return (c != null && c.key == currentKey) ? c : null;
  }

  static _LogPageCache obtain() =>
      current ?? (_last = _LogPageCache(currentKey));
}

class _NotificationsLogPageState extends State<NotificationsLogPage>
    with WidgetsBindingObserver {
  // §7u (owner 2026-11-04): rows are read 15 at a time (Rule 9); "show more" adds 15, up to
  // 200. A filter / search / date reads up to 200 so it can see older rows (it only filters
  // the rows already loaded); clearing them goes back to 15.
  static const int _pageSize = 15;
  static const int _maxRows = 200;

  bool _isLoading = true;
  bool _isAmountHidden = false;
  String _searchQuery = '';
  String _selectedFilter = 'all';
  DateTime? _selectedDate;

  final TextEditingController _searchController = TextEditingController();
  final _bankService = BankFilterService();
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
        '[NotificationsLogPage] entitlement read failed: ${e.runtimeType}',
      );
      return Entitlements.free;
    }
  }

  StreamSubscription<Entitlements>? _entitlementSub;
  StreamSubscription<User?>? _premiumAuthSub;
  bool _entitlementStreamFailed = false;
  bool? _lastConfirmedPremium;

  Entitlements get _entitlements =>
      _entitlementStreamFailed ? Entitlements.free : _scopedEntitlements;

  void _refreshEntitlements({bool failed = false}) {
    if (!mounted) return;
    bool dropped = false;
    setState(() {
      _entitlementStreamFailed = failed;
      if (!_isStateFilter(_selectedFilter) &&
          !_entitlements.isBankAllowed(_selectedFilter)) {
        _selectedFilter = 'all';
        _recompute();
        _syncLimitToFilters();
      }
      // Task 10 Step 2: a day outside the plan's history days (e.g. Premium
      // ended) is no longer pickable → back to all days.
      final d = _selectedDate;
      if (d != null && !_isDayAllowed(d)) {
        _selectedDate = null;
        _dayTotals = null;
        _dayTotalsFailed = false;
        _dayTotalsSeq++; // a late read of the dropped day is ignored
        _recompute();
        dropped = true;
      }
    });
    if (dropped) _syncLimitToFilters();
    if (failed || !_hasCurrentPremiumSession ||
        AppSession.ownerPlanView.state != PlanDisplayState.confirmed) return;
    final premium = AppSession.ownerPlanView.plan.isPremium;
    final upgraded = _lastConfirmedPremium == false && premium;
    _lastConfirmedPremium = premium;
    if (upgraded && widget.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isAmharic
                ? '🎉 አገልግሎቱ ንቁ ነው! ባንኮቹን ያብሩ'
                : '🎉 Premium active! Turn on banks',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _listenToEntitlements() {
    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    final initialPlan = AppSession.ownerPlanView;
    if (_hasCurrentPremiumSession && initialPlan.state == PlanDisplayState.confirmed) {
      _lastConfirmedPremium = initialPlan.plan.isPremium;
    }
    try {
      _entitlementSub = _entitlementsService.stream.listen(
        // Ignore queued payloads; render the current session-scoped value.
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint(
            '[NotificationsLogPage] entitlement stream failed: ${e.runtimeType}',
          );
          _refreshEntitlements(failed: true);
        },
      );
      _premiumAuthSub = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint(
            '[NotificationsLogPage] auth stream failed: ${e.runtimeType}',
          );
          _refreshEntitlements(failed: true);
        },
      );
    } catch (e) {
      debugPrint(
        '[NotificationsLogPage] entitlement setup failed: ${e.runtimeType}',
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
        '[NotificationsLogPage] entitlement cancel failed: ${e.runtimeType}',
      );
    }
  }

  /// Status chips (not banks). Task 10 Step 2 owner-state values + the old ones.
  static bool _isStateFilter(String f) =>
      f == 'all' ||
      f == 'confirmed' ||
      f == 'review' ||
      f == 'noRequest' ||
      f == 'pending' ||
      f == 'forwarded';

  /// Task 10 Step 2: days the plan allows = `Entitlements.retentionDays`
  /// (Rule 13 — read, never hardcoded). Today is day 1.
  bool _isDayAllowed(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    // Calendar days in UTC so a clock change never shifts the count.
    final int back = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
    return back >= 0 && back < _entitlements.retentionDays;
  }

  /// Task 10 Step 2: totals of the picked day (same rules as today's).
  /// null while no day is picked or while it could not be read.
  OwnerLedgerTotals? _dayTotals;
  bool _dayTotalsFailed = false; // owner 2026-11-13: only a real failed read
  int _dayTotalsSeq = 0;

  /// Owner 2026-11-13: the local list read itself failed (not "empty").
  bool _listLoadFailed = false;

  /// Review 2026-11-13: today's totals read failed → the strip says
  /// "Could not load", never a fake 0 (no day picked).
  bool _todayTotalsFailed = false;

  /// Owner 2026-11-13 (market risk): the day changes at midnight while the
  /// page is open → re-read so "ዛሬ/ትናንት" and the allowed days move on.
  Timer? _midnightTimer;

  void _scheduleMidnight() {
    _midnightTimer?.cancel();
    _midnightTimer = Timer(
      untilNextLocalMidnight(DateTime.now()) + const Duration(seconds: 2),
      () {
        if (!mounted) return;
        _dropDayIfNotAllowed();
        _reloadLedger();
      },
    );
  }

  /// A picked day the plan no longer allows (day passed, Premium ended) → all days.
  void _dropDayIfNotAllowed() {
    final d = _selectedDate;
    if (d == null || _isDayAllowed(d)) return;
    setState(() {
      _selectedDate = null;
      _dayTotals = null;
      _dayTotalsFailed = false;
      _dayTotalsSeq++; // a late read of the dropped day is ignored
      _recompute();
    });
    _syncLimitToFilters();
  }

  Future<void> _loadDayTotals() async {
    final DateTime? day = _selectedDate;
    final int seq = ++_dayTotalsSeq;
    if (day == null) {
      if (mounted) {
        setState(() {
          _dayTotals = null;
          _dayTotalsFailed = false;
        });
      }
      return;
    }
    final String key = _LogPageCache.currentKey;
    final OwnerLedgerTotals? t = await _ledger.dayTotals(day);
    // A newer pick, a closed page or another account wins.
    if (!mounted || seq != _dayTotalsSeq || key != _LogPageCache.currentKey) {
      return;
    }
    setState(() {
      _dayTotals = t;
      _dayTotalsFailed = t == null;
    });
  }

  // Owner income = LOCAL ledger (phone SQLite). Zero Firestore reads.
  final OwnerLocalLedgerService _ledger = OwnerLocalLedgerService();
  List<Map<String, dynamic>> _localMessages = const [];
  OwnerLedgerTotals _today = OwnerLedgerTotals.empty;
  int _limit = _pageSize;
  bool _reloading = false;
  bool _reloadAgain = false;
  StreamSubscription<void>? _ledgerChangeSub;
  // §7t point 2: ONE timer to the moment a "looking for a request" row turns
  // "no request" (no SQLite write happens then), not a reload every minute.
  Timer? _flipTimer;
  // "ከX ደቂቃ በፊት" only: repaints (no read) while a row is still in progress.
  Timer? _agoTicker;
  // §7t: flat, already filtered + grouped list for the lazy SliverList.
  List<Object> _items = const [];

  @override
  void initState() {
    super.initState();
    _listenToEntitlements();
    WidgetsBinding.instance.addObserver(this);
    final cached = _LogPageCache.current;
    if (cached != null) {
      _localMessages = cached.rows;
      _today = cached.today;
      _reviewRows = cached.reviewRows;
      _limit = cached.limit;
      _selectedFilter = cached.filter;
      _searchQuery = cached.search;
      _searchController.text = cached.search;
      _selectedDate = cached.date;
      _isLoading = false;
      _recompute();
    }
    _reloadLedger();
    if (_selectedDate != null) unawaited(_loadDayTotals());
    _ledgerChangeSub = OwnerLocalLedgerService.changes.listen(
      (_) => _reloadLedger(),
      onError: (Object e) {
        // ignore: avoid_print
        print('[NotificationsLogPage] ledger signal error: ${e.runtimeType}');
      },
    );
    // Part C: no paymentEvents listener any more (payments are not uploaded);
    // the local ledger above is the only source (zero Firestore reads).
  }

  @override
  void didUpdateWidget(covariant NotificationsLogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Date group labels are language-specific.
    if (oldWidget.isAmharic != widget.isAmharic) _recompute();
  }

  /// Filter + search + date + grouping, once per change (not on every frame).
  void _recompute() {
    final out = <Object>[];
    String? lastLabel;
    for (final m in _filteredMessages) {
      final String label = widget.isAmharic
          ? (m['dateLabelAm'] ?? m['dateLabel'] ?? 'ዛሬ')
          : (m['dateLabelEn'] ?? m['dateLabel'] ?? 'Today');
      if (label != lastLabel) {
        out.add(label);
        lastLabel = label;
      }
      out.add(m);
    }
    _items = out;
    final c = _LogPageCache.obtain();
    c.filter = _selectedFilter;
    c.search = _searchQuery;
    c.date = _selectedDate;
  }

  void _scheduleTimers() {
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshEntitlements();
      _dropDayIfNotAllowed(); // clock / timezone / date changed while away
      _reloadLedger();
    }
  }

  Future<void> _reloadLedger() async {
    // A signal during a read is not lost: one more read follows (bounded).
    if (_reloading) {
      _reloadAgain = true;
      return;
    }
    _reloading = true;
    final String key = _LogPageCache.currentKey;
    try {
      do {
        _reloadAgain = false;
        // Review 2026-11-14 (Gemini #1): one snapshot of _limit per read, so a
        // chip tap during the read cannot mix 15-row and 200-row results.
        final int limit = _limit;
        // Review 2026-11-14 (Gemini #3): on the first open the seen list is
        // read together with the rows, so the badge never flashes 7 → 2.
        final String businessId = AppSession.businessId;
        final Future<void>? seenLoad =
            ReviewSeenService.isLoadedFor(businessId)
            ? null
            : ReviewSeenService.load(businessId);
        final results = await Future.wait<Object>([
          _ledger
              .recentIncomingOrNull(limit: limit)
              .then<Object>((v) => v ?? const _ReadFailed()),
          _ledger.todayTotalsOrNull().then<Object>(
            (v) => v ?? const _ReadFailed(),
          ),
          // Owner phone test 2026-11-14 (#2): the badge must not depend on how
          // many rows the list loaded (15 on «ሁሉም», 200 with a chip), so it
          // always reads the same newest _maxRows rows. Local SQLite only.
          if (limit < _maxRows)
            _ledger
                .recentIncomingOrNull(limit: _maxRows)
                .then<Object>((v) => v ?? const _ReadFailed()),
        ]);
        if (seenLoad != null) await seenLoad;
        // Rule 4.5: the page or the account may have changed while we waited.
        if (!mounted || key != _LogPageCache.currentKey) return;
        _scheduleMidnight();
        // Review 2026-11-13: today's totals are judged on their own read; a
        // failed read is "Could not load", never a fake 0.
        final Object todayResult = results[1];
        final bool todayFailed = todayResult is _ReadFailed;
        // A picked day re-reads its totals on every reload (also on retry
        // after a failed list read), so it never stays on "…".
        if (_selectedDate != null) unawaited(_loadDayTotals());
        if (results[0] is _ReadFailed) {
          // Owner 2026-11-13: a failed local read says so; old rows are not
          // shown as if they were current, and nothing shows a fake 0.
          _flipTimer?.cancel();
          _flipTimer = null;
          _agoTicker?.cancel();
          _agoTicker = null;
          setState(() {
            _listLoadFailed = true;
            _isLoading = false;
            _localMessages = const [];
            _reviewSeenIds = ReviewSeenService.seenIdsFor(businessId);
            _todayTotalsFailed = todayFailed;
            if (!todayFailed) _today = todayResult as OwnerLedgerTotals;
            _recompute();
          });
          continue;
        }
        final list = results[0] as List<Map<String, dynamic>>;
        // Badge rows: the full read when the list already has _maxRows, else
        // the separate read; a failed badge read keeps the last good rows.
        final Object badgeResult = results.length > 2 ? results[2] : list;
        final List<Map<String, dynamic>> badgeRows =
            ReviewSeenService.badgeRowsAfterReload(
              badgeRead: badgeResult is List<Map<String, dynamic>>
                  ? badgeResult
                  : null,
              listRows: list,
              previous: _reviewRows,
            );
        setState(() {
          _listLoadFailed = false;
          _localMessages = list;
          _reviewRows = badgeRows;
          _reviewSeenIds = ReviewSeenService.seenIdsFor(businessId);
          _todayTotalsFailed = todayFailed;
          if (!todayFailed) _today = todayResult as OwnerLedgerTotals;
          _isLoading = false;
          _recompute();
        });
        final c = _LogPageCache.obtain();
        c.rows = list;
        c.reviewRows = badgeRows;
        if (!todayFailed) c.today = todayResult as OwnerLedgerTotals;
        c.limit = limit;
        _scheduleTimers();
      } while (_reloadAgain && mounted);
    } catch (e) {
      // ignore: avoid_print
      print('[NotificationsLogPage] reload error: ${e.runtimeType}');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _listLoadFailed = true;
        });
      }
    } finally {
      _reloading = false;
    }
  }

  void _syncLimitToFilters() {
    final bool active =
        _selectedFilter != 'all' ||
        _searchQuery.isNotEmpty ||
        _selectedDate != null;
    final int want = active ? _maxRows : _pageSize;
    if (_limit == want) return;
    if (!active && _limit <= _pageSize) return;
    _limit = want;
    unawaited(_reloadLedger());
  }

  void _showMore() {
    if (_limit >= _maxRows) return;
    _limit = (_limit + _pageSize).clamp(_pageSize, _maxRows);
    _reloadLedger();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cancelEntitlementSubscription(_entitlementSub));
    unawaited(_cancelEntitlementSubscription(_premiumAuthSub));
    // The shared EntitlementsService is owned by AppSession, not this route.
    _ledgerChangeSub?.cancel();
    _flipTimer?.cancel();
    _agoTicker?.cancel();
    _midnightTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _messages => _localMessages;

  List<Map<String, dynamic>> get _filteredMessages {
    return _messages.where((m) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          m['customerName'].toString().contains(_searchQuery) ||
          m['employeeName'].toString().contains(_searchQuery) ||
          m['amount'].toString().contains(_searchQuery);

      // Task 10 Step 2: owner-state chips. "checking"/"sent" have no chip of
      // their own; they show under "all" only (owner decision 2026-11-13).
      final matchesFilter =
          _selectedFilter == 'all' ||
          (_selectedFilter == 'confirmed' &&
              m['ownerState'] == OwnerPaymentState.confirmed.name) ||
          (_selectedFilter == 'review' &&
              m['ownerState'] == OwnerPaymentState.review.name) ||
          (_selectedFilter == 'noRequest' &&
              m['ownerState'] == OwnerPaymentState.noRequest.name) ||
          (_selectedFilter == 'pending' &&
              (m['status'] == 'pending' || m['status'] == 'notforwarded')) ||
          (_selectedFilter == 'forwarded' && m['status'] == 'forwarded') ||
          (!_isStateFilter(_selectedFilter) && m['bank'] == _selectedFilter);

      final DateTime? msgDate = m['dateTime'] as DateTime?;
      final matchesDate =
          _selectedDate == null ||
          (msgDate != null &&
              msgDate.year == _selectedDate!.year &&
              msgDate.month == _selectedDate!.month &&
              msgDate.day == _selectedDate!.day);

      return matchesSearch && matchesFilter && matchesDate;
    }).toList();
  }

  // Chip badge: everything not yet forwarded (all loaded days).
  int get _pendingCount => _messages
      .where((m) => m['status'] == 'pending' || m['status'] == 'notforwarded')
      .length;
  // Task 10 Step 2: "needs review" chip badge.
  // Review-badge fix (owner 2026-11-14): only review rows not opened yet.
  // Owner phone test 2026-11-14 (#2): counted over [_reviewRows] (always the
  // newest _maxRows rows), not over the list's current page, so switching
  // chips no longer changes the number.
  List<Map<String, dynamic>> _reviewRows = const [];
  int get _reviewCount =>
      ReviewSeenService.unseenReviewCount(_reviewRows, _reviewSeenIds);
  // Starts from the in-memory copy so a tab switch does not flash the old count.
  Set<String> _reviewSeenIds =
      ReviewSeenService.seenIdsFor(AppSession.businessId);

  /// Totals the strip shows: the picked day's, or today's (unchanged).
  OwnerLedgerTotals get _stripTotals =>
      _selectedDate == null ? _today : (_dayTotals ?? OwnerLedgerTotals.empty);

  // Strip (today): from the native day totals (all of today, not only the
  // loaded page); SUM stays integer minor units until display (Rule 5).
  int get _todayPendingCount =>
      _stripTotals.waitingCount + _stripTotals.reviewCount;
  int get _forwardedCount => _stripTotals.confirmedCount;
  double get _totalIncome => _stripTotals.totalMinor / 100.0;

  /// Task 10 Step 2: Ethiopian-calendar day list (was a Gregorian
  /// showDatePicker from 2024). Allowed days = `Entitlements.retentionDays`;
  /// the extra Premium days are listed locked.
  Future<void> _pickDate() async {
    final DateTime? picked = await showHistoryDayPicker(
      context,
      isAmharic: widget.isAmharic,
      allowedDays: _entitlements.retentionDays,
      premiumDays: Entitlements.premium().retentionDays,
      selected: _selectedDate,
      // Retention R2: «አሳድግ» only for this owner's own session and only once
      // the plan is known (never offered while it is still being checked).
      onUpgrade: _hasCurrentPremiumSession && !AppSession.ownerPlanChecking
          ? _openPremiumFromDayPicker
          : null,
    );
    if (!mounted || picked == null) return;
    if (!_isDayAllowed(picked)) {
      // Review 2026-11-13: midnight passed or Premium ended while the list was
      // open → say so instead of ignoring the tap, and refresh the labels.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isAmharic
                ? 'ይህ ቀን አሁን አይገኝም፤ እንደገና ይምረጡ'
                : 'This day is no longer available; please pick again',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      unawaited(_reloadLedger());
      return;
    }
    setState(() {
      _selectedDate = picked;
      _dayTotals = null;
      _dayTotalsFailed = false;
      _recompute();
    });
    _syncLimitToFilters();
    unawaited(_loadDayTotals());
  }

  /// Retention R2 (owner 2026-11-24): «አሳድግ» on the day list opens the same
  /// Premium page as the Home employee-limit sheet. The page closes itself.
  void _openPremiumFromDayPicker() {
    if (!mounted) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PaymentPremiumPage(isAmharic: widget.isAmharic),
        ),
      ),
    );
  }

  /// null = the strip's old "today" title (no day picked, or today picked).
  String? _stripTitle(bool isAmharic) {
    final DateTime? d = _selectedDate;
    if (d == null) return null;
    final now = DateTime.now();
    if (DateTime(d.year, d.month, d.day) ==
        DateTime(now.year, now.month, now.day)) {
      return null;
    }
    final String day = historyDayShortLabel(d, now, isAmharic: isAmharic);
    return isAmharic ? 'የ$day ጠቅላላ ገቢ' : '$day Total Income';
  }

  void _onBankFilterTap(String bankKey, bool isFree) {
    if (!isFree && AppSession.ownerPlanChecking) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppSession.ownerPlanCheckingLabel(widget.isAmharic)),
      ));
      return;
    }
    final isPremium = _entitlements.isPremium;

    // ── Premium bank ስለሆነ እና user premium ያልሆነ ከሆነ ──
    if (!isFree && !isPremium) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isAmharic
                ? '${_bankService.displayName(bankKey, widget.isAmharic)} ን ለማጣራት እባክዎ የፕሪሚየም ተጠቃሚ ይሁኑ!'
                : 'To filter by ${_bankService.displayName(bankKey, false)}, please upgrade to Premium!',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.white,
            ),
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(20),
        ),
      );
      return;
    }

    setState(() {
      _selectedFilter = bankKey;
      _recompute();
      _syncLimitToFilters();
    });
  }

  void _onMessageAction(String id, String newStatus) {
    final isAmharic = widget.isAmharic;
    if (newStatus == 'forwarded') {
      // Forwarding to an employee is not built yet (Task 6/7).
      return;
    }
    OwnerLocalLedgerService.ignore(id);
    final int i = _localMessages.indexWhere((m) => m['id'] == id);
    if (i != -1) _localMessages[i]['status'] = 'ignored';
    setState(_recompute);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          newStatus == 'forwarded'
              ? (isAmharic ? 'የክፍያ መልዕክቱ ተላልፏል' : 'Payment message forwarded')
              : (isAmharic ? 'የክፍያ መልዕክቱ ችላ ተብሏል' : 'Payment message ignored'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openDetailSheet(Map<String, dynamic> message) {
    if (ReviewSeenService.isReview(message)) {
      final Object? rawId = message['id'];
      final String id = rawId is String ? rawId : '';
      final String key = _LogPageCache.currentKey;
      final String businessId = AppSession.businessId;
      unawaited(
        ReviewSeenService.markSeen(businessId, id).then((added) {
          if (added && mounted && key == _LogPageCache.currentKey) {
            setState(
              () => _reviewSeenIds = ReviewSeenService.seenIdsFor(businessId),
            );
          }
        }),
      );
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      builder: (context) =>
          MessageDetailSheet(message: message, isAmharic: widget.isAmharic),
    );
  }

  Future<void> _onRefresh() async {
    if (_hasCurrentPremiumSession && AppSession.businessId.isNotEmpty) {
      AppSession.ensureOwnerPlanListening();
      unawaited(_entitlementsService.ensureReady(AppSession.businessId));
    }
    await _reloadLedger();
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;

    if (_isLoading) return const MessagesSkeletonLoading();

    // §7t E5: no employee connected → one clear hint (unknown → nothing).
    final bool showConnectHint =
        widget.onGoToEmployees != null &&
        OwnerLocalLedgerService.hasConnectedEmployee == false;
    final bool canShowMore =
        _localMessages.length >= _limit && _limit < _maxRows;

    return RefreshIndicator(
      color: AppColors.blue,
      backgroundColor: AppColors.white,
      onRefresh: _onRefresh,
      // §7t point 3/4: lazy list (only visible cards are built) and the scroll
      // position survives a tab switch (PageStorageKey).
      child: CustomScrollView(
        key: const PageStorageKey<String>('owner_payment_messages_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child:
                // ── Compact header ──────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isAmharic
                              ? 'የደረሱ የክፍያ መልዕክቶችን ይከታተሉ'
                              : 'Track your received payment messages',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.greyDark,
                          ),
                        ),
                      ),
                      // Date chip (if selected)
                      if (_selectedDate != null)
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedDate = null;
                              _recompute();
                            });
                            _syncLimitToFilters();
                            unawaited(_loadDayTotals());
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  historyDayShortLabel(
                                    _selectedDate!,
                                    DateTime.now(),
                                    isAmharic: isAmharic,
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.blue,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: AppColors.blue,
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Calendar icon button
                      IconButton(
                        onPressed: _pickDate,
                        icon: const Icon(
                          Icons.calendar_month_rounded,
                          color: AppColors.blue,
                          size: 22,
                        ),
                        tooltip: isAmharic ? 'ቀን ምረጥ' : 'Pick date',
                      ),
                    ],
                  ),
                ),
          ),
          if (showConnectHint)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Material(
                  color: AppColors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: const ValueKey('messages_connect_employee_hint'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onGoToEmployees,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Text(
                        isAmharic ? '💡 ክፍያዎች ለሰራተኛዎ እንዲደርሱ ሰራተኛዎን ያገናኙ →' : '💡 Connect your employee so payments reach them →',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // ── Search + Filter chips ───────────────────────────────────────
          SliverToBoxAdapter(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _bankService.banksStream,
              initialData: _bankService.banks,
              builder: (context, snapshot) {
                final bankFilters = snapshot.data ?? _bankService.banks;

                return MessagesSearchFilterSection(
                  isAmharic: isAmharic,
                  searchController: _searchController,
                  onSearchChanged: (v) => setState(() {
                    _searchQuery = v;
                    _recompute();
                    _syncLimitToFilters();
                  }),
                  selectedFilter: _selectedFilter,
                  pendingCount: _pendingCount,
                  bankFilters: bankFilters,
                  onFilterSelected: (f) => setState(() {
                    _selectedFilter = f;
                    _recompute();
                    _syncLimitToFilters();
                  }),
                  onBankFilterTap: _onBankFilterTap,
                  isPremium: _entitlements.isPremium,
                  ownerStateChips: true,
                  reviewCount: _reviewCount,
                );
              },
            ),
          ),
          if (AppSession.ownerPlanChecking)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(AppSession.ownerPlanCheckingLabel(isAmharic)),
              ),
            ),
          // ── Summary card ────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: MessagesStatsStrip(
                isAmharic: isAmharic,
                totalIncome: _totalIncome,
                forwardedCount: _forwardedCount,
                pendingCount: _todayPendingCount,
                isAmountHidden: _isAmountHidden,
                onToggleHidden: () =>
                    setState(() => _isAmountHidden = !_isAmountHidden),
                incomeTitle: _stripTitle(isAmharic),
                // Owner 2026-11-13: loading → "…", failed read → "ማግኘት
                // አልተቻለም"; an empty day is a real 0. Never a fake 0.
                incomeLoading:
                    _selectedDate != null &&
                    _dayTotals == null &&
                    !_dayTotalsFailed,
                incomeUnknown: _selectedDate == null
                    ? _todayTotalsFailed
                    : _dayTotalsFailed,
              ),
            ),
          ),
          // ── Payment list ────────────────────────────────────────────────
          if (_listLoadFailed)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: _LoadFailed(isAmharic: isAmharic, onRetry: _onRefresh),
              ),
            )
          else if (_items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 50),
                child: MessagesEmptyState(
                  isAmharic: isAmharic,
                  onRefresh: _onRefresh,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, i) {
                  final item = _items[i];
                  if (item is String) {
                    return Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 6, bottom: 10),
                      child: _DateDivider(label: item),
                    );
                  }
                  final m = item as Map<String, dynamic>;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MessageCard(
                      message: m,
                      isAmharic: isAmharic,
                      onTap: () => _openDetailSheet(m),
                      onForward: () => _onMessageAction(m['id'], 'forwarded'),
                      onIgnore: () => _onMessageAction(m['id'], 'ignored'),
                      // §7u: one tap; the change signal re-reads the list (§7v feedback).
                      onSkip: () => unawaited(
                        skipPaymentWithFeedback(
                          context,
                          (m['id'] as String?) ?? '',
                          isAmharic,
                        ),
                      ),
                    ),
                  );
                }, childCount: _items.length),
              ),
            ),
          if (canShowMore && !_listLoadFailed)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  key: const ValueKey('messages_show_more'),
                  onPressed: _reloading ? null : _showMore,
                  child: Text(isAmharic ? 'ተጨማሪ አሳይ' : 'Show more'),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  final String label;
  const _DateDivider({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Divider(color: AppColors.greyLight, thickness: 1),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.greyDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Expanded(
          child: Divider(color: AppColors.greyLight, thickness: 1),
        ),
      ],
    );
  }
}

/// Marker: the local list read failed (distinct from an empty list).
class _ReadFailed {
  const _ReadFailed();
}

/// Owner 2026-11-13: shown ONLY when the local read really failed.
class _LoadFailed extends StatelessWidget {
  final bool isAmharic;
  final Future<void> Function() onRetry;
  const _LoadFailed({required this.isAmharic, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('messages_load_failed'),
      children: [
        Text(
          isAmharic ? 'ማግኘት አልተቻለም' : 'Could not load',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.greyDark,
          ),
        ),
        TextButton(
          onPressed: onRetry,
          child: Text(isAmharic ? 'እንደገና ይሞክሩ' : 'Try again'),
        ),
      ],
    );
  }
}
