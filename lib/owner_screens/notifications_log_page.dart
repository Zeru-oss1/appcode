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
import '../services/local_history_range.dart';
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
/// reopening shows the same data without re-reading it until invalidated.
/// Memory only; keyed by account + shop + session generation (sign-out → miss).
class _LogPageCache {
  _LogPageCache(this.key);
  final String key;
  OwnerLedgerPage? page;
  LocalHistoryRange? range;
  DateTime? nextCheckingChange;
  int revision = -1;
  DateTime? pageReadAt;
  final today = OwnerLedgerReadMemo<OwnerLedgerTotals>();
  final pickedDay = OwnerLedgerReadMemo<OwnerLedgerTotals>();
  // Review badge rows (newest _badgeLimit), independent of the list.
  final review = OwnerLedgerReadMemo<List<Map<String, dynamic>>>();

  void invalidate() {
    page = null;
    today.clear();
    pickedDay.clear();
    review.clear();
  }
  String filter = 'all';
  String search = '';
  DateTime? date;

  static _LogPageCache? _last;
  static String get currentKey =>
      '${AppSession.authUid}|${AppSession.businessId}|${AppSession.scopeGeneration}';
  static _LogPageCache? get current {
    if (_last?.key != currentKey) _last = null;
    return _last;
  }

  static _LogPageCache obtain() =>
      current ?? (_last = _LogPageCache(currentKey));
}

class _NotificationsLogPageState extends State<NotificationsLogPage>
    with WidgetsBindingObserver {
  static const int _badgeLimit = 200;
  // The live page keeps its scroll position, but a disposed route must not
  // hold on to an arbitrarily large result list.
  static const int _maxRememberedRows = 300;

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
      !AppSession.signedOutOnDevice &&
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

  void _refreshEntitlements({bool failed = false, bool resetList = true}) {
    if (!mounted) return;
    final previousDays = _allowedDays;
    final previousFilter = _selectedFilter;
    if (_scopeKey != _LogPageCache.currentKey) {
      _entitlementStreamFailed = failed;
      unawaited(_reloadLedger());
      return;
    }
    setState(() {
      _entitlementStreamFailed = failed;
      _allowedDays = _entitlements.retentionDays;
      if (!_isStateFilter(_selectedFilter) &&
          !_entitlements.isBankAllowed(_selectedFilter)) {
        _selectedFilter = 'all';
      }
    });
    final dropped = _dropDayIfNotAllowed();
    if (resetList && (dropped || previousDays != _allowedDays || previousFilter != _selectedFilter)) {
      unawaited(_resetList());
    }
    if (failed || !_hasCurrentPremiumSession ||
        AppSession.ownerPlanView.state != PlanDisplayState.confirmed) return;
    final premium = AppSession.ownerPlanView.plan.isPremium;
    final upgraded = _lastConfirmedPremium == false && premium;
    _lastConfirmedPremium = premium;
    if (upgraded && widget.isActive) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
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

  late String _scopeKey;
  late int _allowedDays;

  bool _isDayAllowed(DateTime day) => LocalHistoryRange.retained(
    DateTime.now(),
    _entitlements.retentionDays,
  ).contains(LocalHistoryRange.day(day).start);

  LocalHistoryRange _listRange() {
    final day = _selectedDate;
    return day == null
        ? LocalHistoryRange.retained(DateTime.now(), _entitlements.retentionDays)
        : LocalHistoryRange.day(day);
  }

  bool _ownsScope(String key) => mounted &&
      key == _scopeKey && key == _LogPageCache.currentKey &&
      _hasCurrentPremiumSession &&
      AppSession.businessId.isNotEmpty;

  /// Task 10 Step 2: totals of the picked day (same rules as today's).
  /// null while no day is picked or while it could not be read.
  OwnerLedgerTotals? _dayTotals;
  LocalHistoryRange? _dayTotalsRange;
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
        unawaited(_reloadLedger());
      },
    );
  }

  /// A picked day the plan no longer allows (day passed, Premium ended) → all days.
  bool _dropDayIfNotAllowed() {
    final day = _selectedDate;
    if (day == null || _isDayAllowed(day)) return false;
    setState(() {
      _selectedDate = null;
      _dayTotals = null;
      _dayTotalsRange = null;
      _dayTotalsFailed = false;
      _dayTotalsSeq++;
    });
    return true;
  }

  Future<void> _loadDayTotals() async {
    final DateTime? day = _selectedDate;
    final int seq = ++_dayTotalsSeq;
    if (day == null) {
      if (mounted) {
        setState(() {
          _dayTotals = null;
          _dayTotalsRange = null;
          _dayTotalsFailed = false;
        });
      }
      return;
    }
    final key = _scopeKey;
    if (!_ownsScope(key)) return;
    final range = LocalHistoryRange.day(day);
    if (!range.sameBounds(_dayTotalsRange)) {
      setState(() {
        _dayTotals = null;
        _dayTotalsFailed = false;
        _dayTotalsRange = range;
      });
    }
    final now = DateTime.now();
    final revision = OwnerLocalLedgerService.revision;
    final t = await _readDayTotal(day, range, now, revision);
    // A newer pick, a closed page or another account wins.
    if (!_ownsScope(key) || seq != _dayTotalsSeq || _selectedDate != day ||
        revision != OwnerLocalLedgerService.revision) return;
    if (!_isDayAllowed(day) || !range.sameBounds(LocalHistoryRange.day(day))) {
      unawaited(_reloadLedger());
      return;
    }
    setState(() {
      _dayTotals = t;
      _dayTotalsFailed = t == null;
    });
    _scheduleTimers();
  }

  Future<OwnerLedgerTotals?> _readDayTotal(
    DateTime day, LocalHistoryRange range, DateTime now, int revision,
  ) {
    final cache = _LogPageCache.obtain();
    final slot = range.sameBounds(LocalHistoryRange.day(now)) ? cache.today : cache.pickedDay;
    final businessId = AppSession.businessId;
    return slot.read(
      key: ownerDayReadKey(revision, range),
      now: now,
      load: () => _ledger.dayTotals(day, expectedBusinessId: businessId),
      validUntil: (total) => total.nextCheckingChange,
    );
  }

  // Owner income = LOCAL ledger (phone SQLite). Zero Firestore reads.
  final OwnerLocalLedgerService _ledger = OwnerLocalLedgerService();
  List<Map<String, dynamic>> _localMessages = const [];
  OwnerLedgerTotals? _today;
  LocalHistoryRange? _todayRange;
  LocalHistoryRange? _pageRange;
  DateTime? _nextCheckingChange;
  int _pageRevision = -1;
  DateTime? _pageReadAt;
  OwnerLedgerCursor? _nextCursor;
  bool _listLoading = true;
  int _listSeq = 0;
  int _summarySeq = 0;
  ({int seq, int revision, LocalHistoryRange range})? _pageScan;
  Timer? _searchDebounce;
  bool _reloading = false;
  bool _reloadAgain = false;
  bool _forceReloadAgain = false;
  final _awayWatch = Stopwatch();
  DateTime? _awayAt;
  // If Android held a background change signal, don't trust the old picture
  // after a long pause. No polling: this check is on returning to the app.
  static const _unobservedRefreshGap = Duration(minutes: 5);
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
    _scopeKey = _LogPageCache.currentKey;
    _listenToEntitlements();
    _allowedDays = _entitlements.retentionDays;
    _scheduleMidnight();
    WidgetsBinding.instance.addObserver(this);
    final cached = _LogPageCache.current;
    if (cached != null && _ownsScope(_scopeKey)) {
      final now = DateTime.now();
      final revision = OwnerLocalLedgerService.revision;
      final today = LocalHistoryRange.day(now);
      _today = cached.today.current(ownerDayReadKey(revision, today), now);
      _todayRange = today;
      _reviewRows = cached.review.current(revision, now) ?? const [];
      if (_isStateFilter(cached.filter) || _entitlements.isBankAllowed(cached.filter)) {
        _selectedFilter = cached.filter;
      }
      _searchQuery = cached.search;
      _searchController.text = cached.search;
      final day = cached.date;
      if (day != null && _isDayAllowed(day)) _selectedDate = day;
      final picked = _selectedDate;
      if (picked != null) {
        final bounds = LocalHistoryRange.day(picked);
        _dayTotalsRange = bounds;
        final slot = bounds.sameBounds(today) ? cached.today : cached.pickedDay;
        _dayTotals = slot.current(ownerDayReadKey(revision, bounds), now);
      }
      final range = _listRange();
      final page = cached.page;
      final flip = cached.nextCheckingChange;
      final readAt = cached.pageReadAt;
      if (cached.revision == revision && range.sameBounds(cached.range) &&
          cached.filter == _selectedFilter && page != null && readAt != null &&
          !now.isBefore(readAt) && (flip == null || flip.isAfter(now))) {
        _localMessages = page.rows;
        _nextCursor = page.next;
        _pageRange = range;
        _pageRevision = revision;
        _pageReadAt = readAt;
        _nextCheckingChange = flip;
        _listLoading = false;
        _recompute();
      }
    }
    _ledgerChangeSub = OwnerLocalLedgerService.changes.listen(
      (_) {
        if (widget.isActive && _awayAt == null) unawaited(_reloadLedger());
      },
      onError: (Object e) {
        // ignore: avoid_print
        print('[NotificationsLogPage] ledger signal error: ${e.runtimeType}');
      },
    );
    unawaited(_reloadLedger());
    // Part C: no paymentEvents listener any more (payments are not uploaded);
    // the local ledger above is the only source (zero Firestore reads).
  }

  @override
  void didUpdateWidget(covariant NotificationsLogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_scopeKey != _LogPageCache.currentKey) {
      unawaited(_reloadLedger());
    } else {
      if (oldWidget.isAmharic != widget.isAmharic) _recompute();
      if (widget.isActive && !oldWidget.isActive) unawaited(_reloadLedger());
      if (!widget.isActive && oldWidget.isActive) _scheduleTimers();
    }
  }

  // The card/detail still show source time; only the list day uses capture time.
  void _recompute() {
    final out = <Object>[];
    DateTime? lastDay;
    final now = DateTime.now();
    for (final m in _localMessages) {
      if (!_matchesFilter(m, _selectedFilter)) continue;
      final at = DateTime.fromMillisecondsSinceEpoch(m['capturedAtMs'] as int);
      final day = LocalHistoryRange.day(at).start;
      if (day != lastDay) {
        out.add(historyDayLabel(day, now, isAmharic: widget.isAmharic));
        lastDay = day;
      }
      out.add(m);
    }
    _items = out;
  }

  void _scheduleTimers() {
    _flipTimer?.cancel();
    _flipTimer = null;
    if (!widget.isActive || _awayAt != null) {
      _agoTicker?.cancel();
      _agoTicker = null;
      return;
    }
    DateTime? flipAt;
    final summaryFlip = (_selectedDate == null ? _today : _dayTotals)?.nextCheckingChange;
    for (final t in [_nextCheckingChange, summaryFlip]) {
      if (t != null && (flipAt == null || t.isBefore(flipAt))) flipAt = t;
    }
    if (flipAt != null) {
      _flipTimer = Timer(
        flipAt.difference(DateTime.now()) + const Duration(seconds: 1), _reloadLedger,
      );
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
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (_awayAt == null) {
        _awayAt = DateTime.now();
        _awayWatch..reset()..start();
        _scheduleTimers();
      }
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    final awayAt = _awayAt;
    final quietTime = awayAt == null ? Duration.zero : now.difference(awayAt);
    final uncertain = quietTime.isNegative || quietTime >= _unobservedRefreshGap ||
        _awayWatch.elapsed >= _unobservedRefreshGap ||
        (quietTime - _awayWatch.elapsed).abs() >= const Duration(minutes: 1);
    _awayAt = null;
    _awayWatch..stop()..reset();
    _refreshEntitlements(resetList: false);
    // Dialogs and short returns don't discard valid rows or summaries. A
    // long pause/clock jump is one conservative local pass, never polling.
    if (uncertain) {
      _LogPageCache.current?.invalidate();
      _pageRevision = -1;
      _listSeq++;
      _summarySeq++;
      _dayTotalsSeq++;
    }
    if (widget.isActive) unawaited(_reloadLedger(force: uncertain));
  }

  bool _pageCurrent(DateTime now, int revision) {
    final readAt = _pageReadAt;
    final flip = _nextCheckingChange;
    return _pageRevision == revision && _listRange().sameBounds(_pageRange) &&
        readAt != null && !now.isBefore(readAt) && (flip == null || flip.isAfter(now));
  }

  Future<void> _reloadLedger({bool force = false}) async {
    if (!mounted) return;
    final key = _LogPageCache.currentKey;
    if (key != _scopeKey) {
      _scopeKey = key;
      _listSeq++;
      _dayTotalsSeq++;
      _searchDebounce?.cancel();
      _flipTimer?.cancel();
      _agoTicker?.cancel();
      _agoTicker = null;
      setState(() {
        _today = null;
        _todayRange = null;
        _todayTotalsFailed = false;
        _dayTotals = null;
        _dayTotalsRange = null;
        _dayTotalsFailed = false;
        _reviewRows = const [];
        _reviewSeenIds = const {};
        _localMessages = const [];
        _items = const [];
        _nextCursor = null;
        _pageRange = null;
        _pageRevision = -1;
        _pageReadAt = null;
        _nextCheckingChange = null;
        _listLoading = true;
        _listLoadFailed = false;
        _searchQuery = '';
        _searchController.clear();
        _selectedDate = null;
        _selectedFilter = 'all';
        _allowedDays = _entitlements.retentionDays;
      });
    }
    if (!_ownsScope(key)) {
      if (mounted) setState(() {
        _listLoading = false;
        _listLoadFailed = true;
        _todayTotalsFailed = true;
      });
      return;
    }
    if ((!widget.isActive || _awayAt != null) && !force) return;
    // Coalesce local signals. Search and paging never read the summaries.
    if (_reloading) {
      _reloadAgain = true;
      _forceReloadAgain = _forceReloadAgain || force;
      return;
    }
    _reloading = true;
    try {
      do {
        final refresh = force || _forceReloadAgain;
        _reloadAgain = false;
        _forceReloadAgain = false;
        force = false;
        if (refresh) _LogPageCache.current?.invalidate();
        _scheduleMidnight();
        final dropped = _dropDayIfNotAllowed();
        final now = DateTime.now();
        final revision = OwnerLocalLedgerService.revision;
        final scan = _pageScan;
        final alreadyScanning = scan != null && scan.seq == _listSeq &&
            scan.revision == revision && _listRange().sameBounds(scan.range);
        await Future.wait<void>([
          if (refresh || dropped || (!_pageCurrent(now, revision) &&
              !alreadyScanning && _searchDebounce?.isActive != true)) _resetList(),
          _loadSummaries(key),
          if (_selectedDate != null) _loadDayTotals(),
        ]);
      } while (_reloadAgain && _ownsScope(key) && widget.isActive && _awayAt == null);
    } finally {
      _reloading = false;
      if (_ownsScope(key)) _scheduleTimers();
      if (_reloadAgain && key != _LogPageCache.currentKey && mounted) {
        unawaited(_reloadLedger());
      }
    }
  }

  Future<void> _loadSummaries(String key) async {
    if (!_ownsScope(key)) return;
    final seq = ++_summarySeq;
    final businessId = AppSession.businessId;
    final now = DateTime.now();
    final range = LocalHistoryRange.day(now);
    if (!range.sameBounds(_todayRange)) {
      setState(() {
        _today = null;
        _todayRange = range;
        _todayTotalsFailed = false;
      });
    }
    final revision = OwnerLocalLedgerService.revision;
    final cache = _LogPageCache.obtain();
    final selected = _selectedDate;
    final showToday = selected == null || range.sameBounds(LocalHistoryRange.day(selected));
    try {
      final (today, badge, _) = await (
        showToday ? _readDayTotal(now, range, now, revision) :
            Future<OwnerLedgerTotals?>.value(cache.today.current(ownerDayReadKey(revision, range), now)),
        cache.review.read(key: revision, now: now, load: () => _ledger.recentIncomingOrNull(
          limit: _badgeLimit, expectedBusinessId: businessId,
        )),
        ReviewSeenService.isLoadedFor(businessId)
            ? Future<void>.value() : ReviewSeenService.load(businessId),
      ).wait;
      if (!_ownsScope(key) || seq != _summarySeq ||
          revision != OwnerLocalLedgerService.revision) return;
      if (!range.sameBounds(LocalHistoryRange.day(DateTime.now()))) {
        unawaited(_reloadLedger());
        return;
      }
      setState(() {
        if (showToday || _selectedDate != null) {
          _today = today;
          _todayTotalsFailed = showToday && today == null;
        }
        if (badge != null) _reviewRows = badge;
        _reviewSeenIds = ReviewSeenService.seenIdsFor(businessId);
      });
      _scheduleTimers();
    } catch (e) {
      debugPrint('[NotificationsLogPage] summary read failed: ${e.runtimeType}');
      if (_ownsScope(key) && seq == _summarySeq && showToday) {
        setState(() => _todayTotalsFailed = true);
      }
    }
  }

  Future<void> _resetList({bool debounce = false}) async {
    if (!mounted) return;
    _searchDebounce?.cancel();
    _flipTimer?.cancel();
    _agoTicker?.cancel();
    _agoTicker = null;
    final seq = ++_listSeq;
    setState(() {
      _localMessages = const [];
      _nextCursor = null;
      _pageRange = null;
      _pageRevision = -1;
      _pageReadAt = null;
      _nextCheckingChange = null;
      _listLoading = true;
      _listLoadFailed = false;
      _recompute();
    });
    if (!_ownsScope(_scopeKey)) {
      setState(() {
        _listLoading = false;
        _listLoadFailed = true;
      });
      return;
    }
    final cache = _LogPageCache.obtain();
    cache.filter = _selectedFilter;
    cache.search = _searchQuery;
    cache.date = _selectedDate;
    cache.page = null;
    if (debounce) {
      _searchDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted && widget.isActive && _awayAt == null && seq == _listSeq) {
          unawaited(_scanList(seq));
        }
      });
    } else {
      await _scanList(seq);
    }
  }

  Future<void> _scanList(int seq) async {
    final key = _scopeKey;
    bool currentSequence() => seq == _listSeq && _ownsScope(key);
    if (!currentSequence()) return;
    final businessId = AppSession.businessId;
    final range = _listRange();
    bool currentBounds() {
      final day = _selectedDate;
      return (day == null || _isDayAllowed(day)) && range.sameBounds(_listRange());
    }
    if (!currentBounds()) {
      unawaited(_reloadLedger());
      return;
    }
    final filter = _selectedFilter;
    final query = _searchQuery;
    final revision = OwnerLocalLedgerService.revision;
    final readAt = _pageReadAt ?? DateTime.now();
    // Never pass a cursor across midnight, a timezone change, retention
    // changes, or a revision that invalidated the already visible rows.
    if (_pageRange != null && (!range.sameBounds(_pageRange) || revision != _pageRevision)) {
      await _resetList();
      return;
    }
    var nextCheckingChange = _nextCheckingChange;
    final scan = (seq: seq, revision: revision, range: range);
    _pageScan = scan;
    OwnerLedgerPage? page;
    try {
      page = await scanOwnerLedgerPages(
        cursor: _nextCursor,
        read: (cursor) async {
          final raw = await _ledger.incomingPage(range: range, businessId: businessId, cursor: cursor);
          if (raw != null) {
            // Checking rows can become a match for the No request chip, even
            // when they did not match yet and so are not in the visible list.
            final now = DateTime.now();
            final delay = OwnerLocalLedgerService.nextCheckingFlip(raw.rows, now);
            final at = delay == null ? null : now.add(delay);
            final previous = nextCheckingChange;
            if (at != null && (previous == null || at.isBefore(previous))) nextCheckingChange = at;
          }
          return raw;
        },
        matches: (row) => _matchesFilter(row, filter) && ownerLedgerMatchesText(row, query),
        isCurrent: () => currentSequence() && currentBounds() &&
            revision == OwnerLocalLedgerService.revision,
        filtered: _usesListFilter,
      );
    } catch (e) {
      debugPrint('[NotificationsLogPage] page read failed: ${e.runtimeType}');
    } finally {
      if (_pageScan == scan) _pageScan = null;
    }
    if (!currentSequence()) return;
    if (!currentBounds() || revision != OwnerLocalLedgerService.revision) {
      unawaited(_reloadLedger());
      return;
    }
    final loaded = page;
    setState(() {
      _listLoading = false;
      _listLoadFailed = loaded == null;
      if (loaded != null) {
        _localMessages = [..._localMessages, ...loaded.rows];
        _nextCursor = loaded.next;
        _pageRange = range;
        _pageRevision = revision;
        _pageReadAt = readAt;
        _nextCheckingChange = nextCheckingChange;
        _recompute();
      }
    });
    if (loaded != null) {
      final cache = _LogPageCache.obtain();
      cache.page = _localMessages.length <= _maxRememberedRows
          ? (rows: _localMessages, next: _nextCursor) : null;
      cache.range = range;
      cache.nextCheckingChange = nextCheckingChange;
      cache.revision = revision;
      cache.pageReadAt = readAt;
      _scheduleTimers();
    }
  }

  bool get _usesListFilter => _searchQuery.trim().isNotEmpty || _selectedFilter != 'all';

  Future<void> _showMore() async {
    if (!_ownsScope(_scopeKey) || _listLoading ||
        (!_listLoadFailed && _nextCursor == null)) return;
    setState(() {
      _listLoading = true;
      _listLoadFailed = false;
    });
    await _scanList(++_listSeq);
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
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  static bool _matchesFilter(Map<String, dynamic> m, String filter) =>
      filter == 'all' ||
      (filter == 'confirmed' && m['ownerState'] == OwnerPaymentState.confirmed.name) ||
      (filter == 'review' && m['ownerState'] == OwnerPaymentState.review.name) ||
      (filter == 'noRequest' && m['ownerState'] == OwnerPaymentState.noRequest.name) ||
      (filter == 'pending' && (m['status'] == 'pending' || m['status'] == 'notforwarded')) ||
      (filter == 'forwarded' && m['status'] == 'forwarded') ||
      (!_isStateFilter(filter) && m['bank'] == filter);

  int get _pendingCount => _reviewRows.where((m) => _matchesFilter(m, 'pending')).length;
  // Task 10 Step 2: "needs review" chip badge.
  // Review-badge fix (owner 2026-11-14): only review rows not opened yet.
  // Owner phone test 2026-11-14 (#2): counted over [_reviewRows] (always the
  // newest _badgeLimit rows), not over the list's current page, so switching
  // chips no longer changes the number.
  List<Map<String, dynamic>> _reviewRows = const [];
  int get _reviewCount =>
      ReviewSeenService.unseenReviewCount(_reviewRows, _reviewSeenIds);
  // Starts from the in-memory copy so a tab switch does not flash the old count.
  Set<String> _reviewSeenIds =
      ReviewSeenService.seenIdsFor(AppSession.businessId);

  /// Totals the strip shows: the picked day's, or today's (unchanged).
  OwnerLedgerTotals get _stripTotals =>
      (_selectedDate == null ? _today : _dayTotals) ?? OwnerLedgerTotals.empty;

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
    final key = _scopeKey;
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
    if (!_ownsScope(key) || picked == null) return;
    if (!_isDayAllowed(picked)) {
      // Review 2026-11-13: midnight passed or Premium ended while the list was
      // open → say so instead of ignoring the tap, and refresh the labels.
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isAmharic
                  ? 'ይህ ቀን አሁን አይገኝም፤ እንደገና ይምረጡ'
                  : 'This day is no longer available; please pick again',
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
          ),
        );
      unawaited(_reloadLedger());
      return;
    }
    _selectDay(picked);
  }

  void _selectDay(DateTime? day) {
    final current = _selectedDate;
    if (day == null && current == null) return;
    if (day != null && current != null &&
        LocalHistoryRange.day(day).sameBounds(LocalHistoryRange.day(current))) return;
    setState(() {
      _selectedDate = day;
      _dayTotals = null;
      _dayTotalsRange = null;
      _dayTotalsFailed = false;
    });
    unawaited(_resetList());
    if (day == null) {
      _dayTotalsSeq++;
      unawaited(_loadSummaries(_scopeKey)); // Today was not needed while a past day was shown.
    } else {
      unawaited(_loadDayTotals());
    }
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
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              AppSession.ownerPlanCheckingLabel(widget.isAmharic),
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    final isPremium = _entitlements.isPremium;

    // ── Premium bank ስለሆነ እና user premium ያልሆነ ከሆነ ──
    if (!isFree && !isPremium) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.isAmharic
                  ? '${_bankService.displayName(bankKey, widget.isAmharic)} ን ለማጣራት እባክዎ የፕሪሚየም ተጠቃሚ ይሁኑ!'
                  : 'To filter by ${_bankService.displayName(bankKey, false)}, please upgrade to Premium!',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.white,
              ),
            ),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      return;
    }

    _selectFilter(bankKey);
  }

  void _selectFilter(String filter) {
    if (filter == _selectedFilter) return;
    _selectedFilter = filter;
    unawaited(_resetList());
  }

  void _onMessageAction(String id, String newStatus) {
    if (!_ownsScope(_scopeKey)) return;
    final isAmharic = widget.isAmharic;
    if (newStatus == 'forwarded') {
      // Forwarding to an employee is not built yet (Task 6/7).
      return;
    }
    OwnerLocalLedgerService.ignore(id);
    final int i = _localMessages.indexWhere((m) => m['id'] == id);
    if (i != -1) _localMessages[i]['status'] = 'ignored';
    setState(_recompute);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            newStatus == 'forwarded'
                ? (isAmharic ? 'የክፍያ መልዕክቱ ተላልፏል' : 'Payment message forwarded')
                : (isAmharic ? 'የክፍያ መልዕክቱ ችላ ተብሏል' : 'Payment message ignored'),
          ),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _openDetailSheet(Map<String, dynamic> message) {
    final key = _scopeKey;
    if (!_ownsScope(key)) return;
    if (ReviewSeenService.isReview(message)) {
      final Object? rawId = message['id'];
      final String id = rawId is String ? rawId : '';
      final String businessId = AppSession.businessId;
      unawaited(
        ReviewSeenService.markSeen(businessId, id).then((added) {
          if (added && _ownsScope(key)) {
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
      builder: (context) => _ownsScope(key)
          ? MessageDetailSheet(message: message, isAmharic: widget.isAmharic)
          : const SizedBox.shrink(),
    );
  }

  Future<void> _onRefresh() async {
    if (_hasCurrentPremiumSession && AppSession.businessId.isNotEmpty) {
      AppSession.ensureOwnerPlanListening();
      unawaited(_entitlementsService.ensureReady(AppSession.businessId));
    }
    await _reloadLedger(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;

    if (_scopeKey != _LogPageCache.currentKey || !_hasCurrentPremiumSession) {
      return const MessagesSkeletonLoading();
    }

    // §7t E5: no employee connected → one clear hint (unknown → nothing).
    final bool showConnectHint =
        widget.onGoToEmployees != null &&
        OwnerLocalLedgerService.hasConnectedEmployee == false;
    final canShowMore = _nextCursor != null && !_listLoading && !_listLoadFailed;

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
                          onTap: () => _selectDay(null),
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
                  onSearchChanged: (v) {
                    _searchQuery = v;
                    unawaited(_resetList(debounce: true));
                  },
                  selectedFilter: _selectedFilter,
                  pendingCount: _pendingCount,
                  bankFilters: bankFilters,
                  onFilterSelected: _selectFilter,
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
                incomeLoading: _selectedDate == null
                    ? _today == null && !_todayTotalsFailed
                    : _dayTotals == null && !_dayTotalsFailed,
                incomeUnknown: _selectedDate == null
                    ? _todayTotalsFailed
                    : _dayTotalsFailed,
              ),
            ),
          ),
          // ── Payment list ────────────────────────────────────────────────
          if (_items.isEmpty && !_listLoading && !_listLoadFailed && !canShowMore)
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
          if (_listLoading)
            const SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
          if (_listLoadFailed)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _LoadFailed(isAmharic: isAmharic, onRetry: _showMore),
              ),
            ),
          if (canShowMore)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  key: const ValueKey('messages_show_more'),
                  onPressed: _showMore,
                  child: Text(_usesListFilter
                      ? (isAmharic ? 'ተጨማሪ ፈልግ' : 'Search more')
                      : (isAmharic ? 'ተጨማሪ አሳይ' : 'Show more')),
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
