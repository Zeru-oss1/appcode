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

import '../services/payment_messages_service.dart';
import '../services/app_session.dart';
import '../services/entitlements_service.dart';
import '../services/owner_local_ledger_service.dart';

class NotificationsLogPage extends StatefulWidget {
  final bool isAmharic;

  const NotificationsLogPage({super.key, required this.isAmharic});

  @override
  State<NotificationsLogPage> createState() => _NotificationsLogPageState();
}

class _NotificationsLogPageState extends State<NotificationsLogPage>
    with WidgetsBindingObserver {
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
          ? _entitlementsService.currentForBusiness(AppSession.businessId)
          : Entitlements.free;
    } catch (e) {
      debugPrint('[NotificationsLogPage] entitlement read failed: ${e.runtimeType}');
      return Entitlements.free;
    }
  }

  void _initScopedEntitlements() {
    try {
      final businessId = AppSession.businessId.trim();
      if (_hasCurrentPremiumSession && businessId.isNotEmpty) {
        // Starts the shared listener; does not imply the grant has loaded.
        _entitlementsService.init(businessId);
      }
    } catch (e) {
      debugPrint('[NotificationsLogPage] entitlement init failed: ${e.runtimeType}');
    }
  }

  StreamSubscription<Entitlements>? _entitlementSub;
  StreamSubscription<User?>? _premiumAuthSub;
  bool _entitlementStreamFailed = false;
  bool _lastNotifiedPremium = false;

  Entitlements get _entitlements => _entitlementStreamFailed
      ? Entitlements.free
      : _scopedEntitlements;

  void _refreshEntitlements({bool failed = false}) {
    if (!mounted) return;
    setState(() {
      _entitlementStreamFailed = failed;
      if (_selectedFilter != 'all' &&
          _selectedFilter != 'pending' &&
          _selectedFilter != 'forwarded' &&
          !_entitlements.isBankAllowed(_selectedFilter)) {
        _selectedFilter = 'all';
      }
    });
    final premium = _entitlements.isPremium;
    final upgraded = !_lastNotifiedPremium && premium;
    _lastNotifiedPremium = premium;
    if (upgraded) {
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
    _initScopedEntitlements();
    try {
      _entitlementSub = _entitlementsService.stream.listen(
        // Ignore queued payloads; render the current session-scoped value.
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint('[NotificationsLogPage] entitlement stream failed: ${e.runtimeType}');
          _refreshEntitlements(failed: true);
        },
      );
      _premiumAuthSub = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _refreshEntitlements(),
        onError: (Object e) {
          debugPrint('[NotificationsLogPage] auth stream failed: ${e.runtimeType}');
          _refreshEntitlements(failed: true);
        },
      );
    } catch (e) {
      debugPrint('[NotificationsLogPage] entitlement setup failed: ${e.runtimeType}');
      _entitlementStreamFailed = true;
    }
  }

  Future<void> _cancelEntitlementSubscription(
    StreamSubscription<dynamic>? subscription,
  ) async {
    try {
      await subscription?.cancel();
    } catch (e) {
      debugPrint('[NotificationsLogPage] entitlement cancel failed: ${e.runtimeType}');
    }
  }

  // Owner income = LOCAL ledger (phone SQLite). Zero Firestore reads.
  final OwnerLocalLedgerService _ledger = OwnerLocalLedgerService();
  List<Map<String, dynamic>> _localMessages = const [];
  bool _reloading = false;
  StreamSubscription<List<Map<String, dynamic>>>? _msgSub;
  StreamSubscription<void>? _ledgerChangeSub;
  Timer? _minuteTimer; // re-evaluates the pending window (pending -> not forwarded)

  @override
  void initState() {
    super.initState();
    _listenToEntitlements();
    WidgetsBinding.instance.addObserver(this);
    _reloadLedger();
    _minuteTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _reloadLedger(),
    );
    _ledgerChangeSub = OwnerLocalLedgerService.changes.listen(
      (_) => _reloadLedger(),
      onError: (Object e) {
        // ignore: avoid_print
        print('[NotificationsLogPage] ledger signal error: ${e.runtimeType}');
      },
    );
    // A Firestore tick means a sync finished -> sync status may have changed.
    _msgSub = PaymentMessagesService().messagesStream.listen(
      (_) => _reloadLedger(),
      onError: (Object e) {
        // ignore: avoid_print
        print('[NotificationsLogPage] stream error: ${e.runtimeType}');
      },
    );
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _isLoading = false);
    });

    // D16: start Firestore listener on the correct subcollection.
    // init() is idempotent — safe to call on every page open.
    // Fail-closed: if businessId is empty, emits [] and does nothing.
    PaymentMessagesService().init(AppSession.businessId);

  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _initScopedEntitlements();
      _refreshEntitlements();
      _reloadLedger();
    }
  }

  Future<void> _reloadLedger() async {
    if (_reloading) return;
    _reloading = true;
    try {
      final list = await _ledger.recentIncoming(limit: 200);
      if (!mounted) return;
      setState(() => _localMessages = list);
    } catch (e) {
      // ignore: avoid_print
      print('[NotificationsLogPage] reload error: ${e.runtimeType}');
    } finally {
      _reloading = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cancelEntitlementSubscription(_entitlementSub));
    unawaited(_cancelEntitlementSubscription(_premiumAuthSub));
    // The shared EntitlementsService is owned by AppSession, not this route.
    _msgSub?.cancel();
    _ledgerChangeSub?.cancel();
    _minuteTimer?.cancel();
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

      final matchesFilter =
          _selectedFilter == 'all' ||
          (_selectedFilter == 'pending' &&
              (m['status'] == 'pending' || m['status'] == 'notforwarded')) ||
          (_selectedFilter == 'forwarded' && m['status'] == 'forwarded') ||
          (_selectedFilter != 'all' &&
              _selectedFilter != 'pending' &&
              _selectedFilter != 'forwarded' &&
              m['bank'] == _selectedFilter);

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

  Map<String, List<Map<String, dynamic>>> get _groupedMessages {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var m in _filteredMessages) {
      final label = widget.isAmharic 
          ? (m['dateLabelAm'] ?? m['dateLabel'] ?? 'ዛሬ')
          : (m['dateLabelEn'] ?? m['dateLabel'] ?? 'Today');
      grouped.putIfAbsent(label, () => []).add(m);
    }
    return grouped;
  }

  bool _isToday(DateTime? d) {
    if (d == null) return false;
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  Iterable<Map<String, dynamic>> get _todayMessages =>
      _messages.where((m) => _isToday(m['dateTime'] as DateTime?));

  // Chip badge: everything not yet forwarded (all loaded days).
  int get _pendingCount =>
      _messages
          .where((m) => m['status'] == 'pending' || m['status'] == 'notforwarded')
          .length;
  // Strip (today): counts + SUM in integer minor units (Rule 5).
  int get _todayPendingCount =>
      _todayMessages
          .where((m) => m['status'] == 'pending' || m['status'] == 'notforwarded')
          .length;
  int get _forwardedCount =>
      _todayMessages.where((m) => m['status'] == 'forwarded').length;
  double get _totalIncome {
    int minor = 0;
    for (final m in _todayMessages) {
      minor += (m['amountMinor'] as num?)?.toInt() ?? 0;
    }
    return minor / 100.0;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: AppColors.blue),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  void _onBankFilterTap(String bankKey, bool isFree) {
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

    setState(() => _selectedFilter = bankKey);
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
    setState(() {});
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      builder: (context) =>
          MessageDetailSheet(message: message, isAmharic: widget.isAmharic),
    );
  }

  Future<void> _onRefresh() async {
    await _reloadLedger();
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;
    final grouped = _groupedMessages;

    if (_isLoading) return const MessagesSkeletonLoading();

    return RefreshIndicator(
      color: AppColors.blue,
      backgroundColor: AppColors.white,
      onRefresh: _onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                      onTap: () => setState(() => _selectedDate = null),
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
                              '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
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

            // ── Search + Filter chips ───────────────────────────────────────
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: _bankService.banksStream,
              initialData: _bankService.banks,
              builder: (context, snapshot) {
                final bankFilters = snapshot.data ?? _bankService.banks;

                return MessagesSearchFilterSection(
                  isAmharic: isAmharic,
                  searchController: _searchController,
                  onSearchChanged: (v) => setState(() => _searchQuery = v),
                  selectedFilter: _selectedFilter,
                  pendingCount: _pendingCount,
                  bankFilters: bankFilters,
                  onFilterSelected: (f) => setState(() => _selectedFilter = f),
                  onBankFilterTap: _onBankFilterTap,
                  isPremium: _entitlements.isPremium,
                );
              },
            ),

            // ── Summary card ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: MessagesStatsStrip(
                isAmharic: isAmharic,
                totalIncome: _totalIncome,
                forwardedCount: _forwardedCount,
                pendingCount: _todayPendingCount,
                isAmountHidden: _isAmountHidden,
                onToggleHidden: () =>
                    setState(() => _isAmountHidden = !_isAmountHidden),
              ),
            ),
            const SizedBox(height: 10),

            // ── Payment list ────────────────────────────────────────────────
            if (grouped.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: MessagesEmptyState(
                  isAmharic: isAmharic,
                  onRefresh: _onRefresh,
                ),
              )
            else
              ...grouped.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DateDivider(label: entry.key),
                      const SizedBox(height: 10),
                      ...entry.value.map(
                        (m) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: MessageCard(
                            message: m,
                            isAmharic: isAmharic,
                            onTap: () => _openDetailSheet(m),
                            onForward: () =>
                                _onMessageAction(m['id'], 'forwarded'),
                            onIgnore: () =>
                                _onMessageAction(m['id'], 'ignored'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                );
              }),
          ],
        ),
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
