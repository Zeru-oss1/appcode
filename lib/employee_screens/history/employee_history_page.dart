import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../models/entitlements.dart';
import '../../owner_screens/widgets/messages/messages_day_picker.dart';
import '../../services/app_session.dart';
import '../../services/bank_filter_service.dart';
import '../../services/employee_confirmed_history.dart';
import '../../services/entitlements_service.dart';
import '../../services/local_history_range.dart';
import '../../services/plan_hint.dart';
import '../shared_transaction_service.dart';
import '../employee_main_screen/employee_payment_card.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;
import '../employee_main_screen/payment_input_section.dart';
import 'transaction_model.dart';
import 'transaction_detail_sheet.dart';

class EmployeeHistoryScreen extends StatefulWidget {
  final bool isAmharic;

  /// Owner 2026-11-01: kept alive in an IndexedStack — refreshed each time it
  /// is shown, never reloaded while hidden.
  final bool isActive;
  const EmployeeHistoryScreen({super.key, required this.isAmharic, this.isActive = true});

  @override
  State<EmployeeHistoryScreen> createState() => _EmployeeHistoryScreenState();
}

class _EmployeeHistoryScreenState extends State<EmployeeHistoryScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final _transactionService = SharedTransactionService();
  final _bankService = BankFilterService();
  final _entitlementsService = EntitlementsService();
  final _history = EmployeeConfirmedHistory.instance;
  late final String _screenUid;
  late final int _screenGeneration;
  StreamSubscription<Entitlements>? _entitlementSub;
  Timer? _midnight;
  bool _retrying = false;

  EmployeeHistoryScope? get _scope {
    final scope = _history.scope;
    return scope != null && scope.uid == _screenUid && scope.generation == _screenGeneration
        ? scope : null;
  }
  bool _amountVisible = true;

  String _searchQuery = '';
  String _selectedFilter = 'all';
  DateTime? _selectedDay; // null follows Today across midnight
  int _visibleCount = 20;

  bool get isAmharic => widget.isAmharic;

  static bool _isStateFilter(String filter) =>
      filter == 'all' ||
      filter == 'success' ||
      filter == 'expired';

  EmployeePlanView get _planView => _transactionService.historyPlanView;

  @override
  void initState() {
    super.initState();
    _screenUid = AppSession.authUid;
    _screenGeneration = AppSession.scopeGeneration;
    AppSession.ensureCachedEmployeeHistory();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    _scrollController.addListener(_onScroll);
    _transactionService.revision.addListener(_onTransactionsChanged);
    // Reuse the existing in-memory EntitlementsService broadcast stream (0 extra Firestore reads).
    _entitlementSub = _entitlementsService.stream.listen(
      (_) => _onTransactionsChanged(),
      onError: (Object e) => debugPrint(
        '[EmployeeHistoryScreen] entitlement stream failed: ${e.runtimeType}',
      ),
    );
  }

  void _onTransactionsChanged() {
    if (!mounted) return;
    setState(() {
      final plan = _transactionService.historyDisplayPlan;
      if (!_isStateFilter(_selectedFilter) && !plan.isBankAllowed(_selectedFilter)) {
        _selectedFilter = 'all';
        _visibleCount = 20;
      }
      final picked = _selectedDay;
      if (picked != null && !_allowedRange(DateTime.now()).contains(LocalHistoryRange.day(picked).start)) {
        _selectedDay = null;
        _visibleCount = 20;
      }
    });
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    _midnight = Timer(untilNextLocalMidnight(DateTime.now()), _onDateChanged);
  }

  void _onDateChanged() {
    if (!mounted) return;
    _scheduleMidnight();
    _onTransactionsChanged();
    if (_scope != null) unawaited(_history.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onDateChanged();
  }

  @override
  void didUpdateWidget(covariant EmployeeHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && _scope != null) {
      unawaited(_history.refresh());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    unawaited(_entitlementSub?.cancel());
    _transactionService.revision.removeListener(_onTransactionsChanged);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    if (_retrying || _screenUid != AppSession.authUid ||
        _screenGeneration != AppSession.scopeGeneration) return;
    setState(() => _retrying = true);
    try {
      AppSession.ensureCachedEmployeeHistory();
      // Same existing invitation check, not a read of payment history.
      if (_scope == null || !_scope!.verified) {
        await AppSession.ensureEmployeeEntitlementScope();
      }
      if (mounted && _scope != null) await _history.refresh();
    } catch (e) {
      debugPrint('[EmployeeHistoryScreen] refresh failed: ${e.runtimeType}');
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  LocalHistoryRange _allowedRange(DateTime now) => LocalHistoryRange.retained(
    now, _transactionService.historyDisplayPlan.retentionDays,
  );

  DateTime _activeDay(DateTime now) {
    final picked = _selectedDay;
    return picked != null && _allowedRange(now).contains(LocalHistoryRange.day(picked).start) ? picked : now;
  }

  List<TransactionModel> _transactionsForDay(DateTime day) => _scope == null
      ? const []
      : employeeTransactionsForDay(_transactionService.toTransactionModels(isAmharic: isAmharic), day);

  List<TransactionModel> _filteredTransactions(List<TransactionModel> day) =>
      filterEmployeeTransactions(
        day,
        filter: _selectedFilter,
        query: _searchQuery,
      );

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 200) return;
    final day = _transactionsForDay(_activeDay(DateTime.now()));
    if (_visibleCount < _filteredTransactions(day).length) {
      setState(() => _visibleCount += 20);
    }
  }

  Future<void> _openDatePicker() async {
    final scope = _scope;
    if (scope == null) return;
    final selected = await showHistoryDayPicker(
      context,
      isAmharic: isAmharic,
      allowedDays: _transactionService.historyDisplayPlan.retentionDays,
      premiumDays: Entitlements.premium().retentionDays,
      selected: _activeDay(DateTime.now()),
    );
    if (!mounted || !_history.isCurrent(scope) || selected == null) return;
    final now = DateTime.now();
    if (!_allowedRange(now).contains(selected)) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text(
            isAmharic ? 'ይህ ቀን አሁን አይገኝም፤ እንደገና ይምረጡ'
                : 'This day is no longer available; please pick again',
          ),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    setState(() {
      _selectedDay = LocalHistoryRange.day(now).contains(selected) ? null : selected;
      _visibleCount = 20;
    });
  }

  String _activeDateLabel() {
    final now = DateTime.now();
    return historyDayShortLabel(_activeDay(now), now, isAmharic: isAmharic);
  }

  String _incomeTitle() {
    final day = _activeDateLabel();
    return isAmharic ? 'የ$day ጠቅላላ ገቢ' : "$day's Total Income";
  }

  void _openDetail(TransactionModel transaction) {
    final scope = _scope;
    if (scope == null) return;
    TransactionDetailSheet.show(
      context, transaction, isAmharic,
      changes: _transactionService.revision,
      current: () => _history.sameOwnerScope(scope)
          ? _transactionService.toTransactionModels(isAmharic: isAmharic)
              .where((t) => t.id == transaction.id).firstOrNull
          : null,
    );
  }

  void _selectFilter(String filter) {
    if (_selectedFilter == filter) return;
    setState(() {
      _selectedFilter = filter;
      _visibleCount = 20;
    });
  }

  void _onBankFilterTap(String bankKey, bool isFree) {
    if (isFree) {
      _selectFilter(bankKey);
      return;
    }
    final view = _planView;
    if (view.state == PlanDisplayState.checking) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(PaymentInputSection.checkingBankMessage(isAmharic)),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    if (!view.plan.isBankAllowed(bankKey)) {
      final code = bankKey == 'Abyssinia' ? 'boa' : bankKey.toLowerCase();
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(PaymentInputSection.lockedBankMessage(code, isAmharic)),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    _selectFilter(bankKey);
  }

  @override
  Widget build(BuildContext context) {
    final day = _activeDay(DateTime.now());
    final dayRows = _transactionsForDay(day);
    final visible = _filteredTransactions(dayRows).take(_visibleCount).toList();
    final totalIncome = employeeIncomeMinor(dayRows);
    final paidCount = dayRows.where((t) => t.status == TransactionStatus.success).length;

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: _onRefresh,
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(),
            if ((_retrying && _scope == null) || (_scope != null && _history.loading))
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.blue,
                    strokeWidth: 2.5,
                  ),
                ),
              )
            else if (_scope == null || _history.loadFailed)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_scope == null
                        ? (isAmharic ? 'ታሪክን ለማየት የመደብር መግቢያዎን ያረጋግጡ' : 'Verify your shop to see history')
                        : (isAmharic ? 'ታሪክን ማግኘት አልተቻለም' : 'Could not load history')),
                    TextButton(onPressed: _onRefresh, child: Text(isAmharic ? 'ድጋሚ ሞክር' : 'Retry')),
                  ],
                )),
              )
            else ...[
              if (_history.writeFailed)
                SliverToBoxAdapter(child: ListTile(
                  title: Text(isAmharic
                      ? 'የታሪክ ለውጡ ገና አልተቀመጠም'
                      : 'History changes have not been saved'),
                  trailing: TextButton(
                    onPressed: _onRefresh,
                    child: Text(isAmharic ? 'ድጋሚ ሞክር' : 'Retry'),
                  ),
                )),
              SliverToBoxAdapter(child: _buildSummaryCard(totalIncome, paidCount)),
              SliverToBoxAdapter(child: _buildSearchBar()),
              _buildStickyFilterChips(),
              if (visible.isEmpty)
                SliverFillRemaining(child: _buildEmptyState())
              else ...[
                SliverToBoxAdapter(child: _buildSectionHeader(historyDayLabel(
                  day, DateTime.now(), isAmharic: isAmharic,
                ))),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, index) => _buildTransactionCard(visible[index]),
                    childCount: visible.length,
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return SliverAppBar(
      pinned: true,
      floating: false,
      elevation: 0,
      shadowColor: AppColors.black.withValues(alpha: 0.06),
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      expandedHeight: 0,
      titleSpacing: 20,
      title: Text(
        isAmharic ? 'የክፍያ መልዕክቶች' : 'Payment Messages',
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.black,
          letterSpacing: -0.3,
        ),
      ),
      actions: [
        GestureDetector(
          onTap: _scope == null ? null : _openDatePicker,
          child: Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.blue,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppColors.blue.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  color: AppColors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  _activeDateLabel(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(int totalMinor, int count) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.blue, AppColors.blue.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -20,
            right: -20,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            bottom: -10,
            right: 60,
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _incomeTitle(),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.white.withValues(alpha: 0.85),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _amountVisible = !_amountVisible),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _amountVisible
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          color: AppColors.white,
                          size: 17,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, animation) {
                    return FadeTransition(opacity: animation, child: child);
                  },
                  child: _amountVisible
                      ? Text(
                          '${formatBirr(totalMinor)} ${isAmharic ? "ብር" : "ETB"}',
                          key: const ValueKey('visible'),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                            letterSpacing: -0.8,
                          ),
                        )
                      : Text(
                          '••••• ${isAmharic ? "ብር" : "ETB"}',
                          key: const ValueKey('hidden'),
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: AppColors.white,
                            letterSpacing: 4,
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: AppColors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '$count ${isAmharic ? "ክፍያዎች" : "Payments"}',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.white.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.greyLight),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (v) => setState(() {
            _searchQuery = v;
            _visibleCount = 20;
          }),
          style: const TextStyle(fontSize: 14, color: AppColors.black),
          decoration: InputDecoration(
            hintText: isAmharic
                ? 'በስም ወይም በመጠን ይፈልጉ'
                : 'Search by name or amount',
            hintStyle: const TextStyle(
              color: AppColors.greyMedium,
              fontSize: 13.5,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppColors.blue,
              size: 20,
            ),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.greyMedium,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _visibleCount = 20;
                      });
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 13,
              horizontal: 4,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStickyFilterChips() {
    final planView = _planView;
    final bankFilters = _bankService.banks;
    return SliverAppBar(
      pinned: true,
      floating: false,
      automaticallyImplyLeading: false,
      toolbarHeight: 48,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: AppColors.black.withValues(alpha: 0.05),
      backgroundColor: AppColors.white,
      surfaceTintColor: AppColors.white,
      flexibleSpace: Container(
        color: AppColors.white,
        alignment: Alignment.center,
        child: SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _buildFilterChip(
                label: isAmharic ? 'ሁሉም' : 'All',
                isSelected: _selectedFilter == 'all',
                onTap: () => _selectFilter('all'),
              ),
              _buildFilterChip(
                label: isAmharic ? 'ተሳክቷል' : 'Success',
                isSelected: _selectedFilter == 'success',
                onTap: () => _selectFilter('success'),
              ),
              _buildFilterChip(
                label: isAmharic
                    ? 'ጊዜው ያለፈበት'
                    : TransactionStatus.failed.label(false),
                isSelected: _selectedFilter == 'expired',
                onTap: () => _selectFilter('expired'),
              ),
              for (final bank in bankFilters)
                _buildBankFilterChip(
                  bankKey: bank['key'] as String,
                  displayName: isAmharic
                      ? (bank['am'] as String? ?? bank['key'] as String)
                      : (bank['en'] as String? ?? bank['key'] as String),
                  isFree: bank['free'] == true || bank['isFree'] == true,
                  planView: planView,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.greyBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.white : AppColors.greyDark,
            fontWeight: FontWeight.w600,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  Widget _buildBankFilterChip({
    required String bankKey,
    required String displayName,
    required bool isFree,
    required EmployeePlanView planView,
  }) {
    final isSelected = _selectedFilter == bankKey;
    final isChecking = !isFree && planView.state == PlanDisplayState.checking;
    final isLocked = !isFree &&
        !isChecking &&
        !planView.plan.isBankAllowed(bankKey);

    return GestureDetector(
      onTap: () => _onBankFilterTap(bankKey, isFree),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.greyBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLocked || isChecking) ...[
              Icon(
                isLocked ? Icons.lock_rounded : Icons.hourglass_top_rounded,
                size: 11,
                color: isSelected ? AppColors.white : AppColors.greyDark,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              displayName,
              style: TextStyle(
                color: isSelected
                    ? AppColors.white
                    : ((isLocked || isChecking)
                          ? AppColors.greyDark
                          : AppColors.blue),
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String label) {
    return Container(
      color: AppColors.greyBackground,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: AppColors.blue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.greyDark,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard(TransactionModel t) {
    return EmployeePaymentCard(
      senderName: t.senderName,
      refNumber: t.refNumber,
      amount: t.amount,
      amountMinor: t.amountMinor,
      time: formatEmployeeCardTime(t.dateTime, isAmharic: isAmharic),
      bankType: employeeBankBadgeLabel(t.bank),
      isAmharic: isAmharic,
      status: t.status,
      horizontalMargin: 16,
      onTap: () => _openDetail(t),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              size: 36,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isAmharic ? 'ምንም ክፍያ የለም' : 'No Payments Found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.greyDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isAmharic
                ? 'በዚህ ቀን ክልል ውስጥ ክፍያ የለም'
                : 'No payments in this date range',
            style: const TextStyle(fontSize: 13, color: AppColors.greyMedium),
          ),
        ],
      ),
    );
  }
}
