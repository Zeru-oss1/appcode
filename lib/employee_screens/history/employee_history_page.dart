import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/core/app_colors.dart';
import '../../models/entitlements.dart';
import '../../owner_screens/widgets/messages/messages_day_picker.dart';
import '../../services/app_session.dart';
import '../../services/employee_confirmed_history.dart';
import '../../services/local_history_range.dart';
import '../shared_transaction_service.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;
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
  final _history = EmployeeConfirmedHistory.instance;
  late final String _screenUid;
  late final int _screenGeneration;
  Timer? _midnight;
  bool _retrying = false;

  EmployeeHistoryScope? get _scope {
    final scope = _history.scope;
    return scope != null && scope.uid == _screenUid && scope.generation == _screenGeneration
        ? scope : null;
  }
  bool _amountVisible = true;

  String _searchQuery = '';
  Bank? _selectedBank;
  TransactionStatus? _selectedStatus;
  DateTime? _selectedDay; // null follows Today across midnight
  int _visibleCount = 20;

  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _screenUid = AppSession.authUid;
    _screenGeneration = AppSession.scopeGeneration;
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    _scrollController.addListener(_onScroll);
    _transactionService.revision.addListener(_onTransactionsChanged);
  }

  void _onTransactionsChanged() {
    if (!mounted) return;
    setState(() {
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
      // Same existing invitation check, not a read of payment history.
      if (_scope == null) await AppSession.ensureEmployeeEntitlementScope();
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

  List<TransactionModel> _filteredTransactions(List<TransactionModel> day) {
    final q = _searchQuery.trim().toLowerCase();
    return day.where((t) {
      if (_selectedBank != null && t.bank != _selectedBank) return false;
      if (_selectedStatus != null && t.status != _selectedStatus) return false;
      return q.isEmpty || t.senderName.toLowerCase().contains(q) ||
          t.senderPhone.contains(q) || formatBirr(t.amountMinor).contains(q) ||
          t.refNumber.toLowerCase().contains(q);
    }).toList();
  }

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        isAmharic ? 'ይህ ቀን አሁን አይገኝም፤ እንደገና ይምረጡ'
            : 'This day is no longer available; please pick again',
      )));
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
      current: () => _history.isCurrent(scope)
          ? _transactionService.toTransactionModels(isAmharic: isAmharic)
              .where((t) => t.id == transaction.id).firstOrNull
          : null,
    );
  }

  String _bankName(Bank bank) {
    switch (bank) {
      case Bank.telebirr:
        return isAmharic ? 'ቴሌብር' : 'Telebirr';
      case Bank.cbe:
        return isAmharic ? 'ሲቢኢ' : 'CBE';
      case Bank.awash:
        return isAmharic ? 'አዋሽ' : 'Awash';
      case Bank.abyssinia:
        return isAmharic ? 'አቢሲኒያ' : 'Abyssinia';
      case Bank.boa:
        return isAmharic ? 'ቦአ' : 'BOA';
      case Bank.dashen:
        return isAmharic ? 'ዳሸን' : 'Dashen';
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = _activeDay(DateTime.now());
    final dayRows = _transactionsForDay(day);
    final visible = _filteredTransactions(dayRows).take(_visibleCount).toList();
    final totalIncome = employeeIncomeMinor(dayRows);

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
            if (_retrying || (_scope != null && _history.loading))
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
                    child: Text(isAmharic ? 'ዳግሚ ሞክር' : 'Retry'),
                  ),
                )),
              SliverToBoxAdapter(child: _buildSummaryCard(totalIncome, dayRows.length)),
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
    bool hasText = _searchController.text.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const Icon(
            Icons.search_rounded,
            color: AppColors.greyMedium,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() {
                _searchQuery = v;
                _visibleCount = 20;
              }),
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.black,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                hintText: isAmharic
                    ? 'በስም፣ በመጠን ወይም በስልክ ይፈልጉ'
                    : 'Search by name, amount or phone',
                hintStyle: const TextStyle(
                  fontSize: 13,
                  color: AppColors.greyMedium,
                  fontWeight: FontWeight.w400,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (hasText)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() {
                  _searchQuery = '';
                  _visibleCount = 20;
                });
              },
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.greyLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: AppColors.greyDark,
                ),
              ),
            )
          else
            const SizedBox(width: 16),
        ],
      ),
    );
  }

  Widget _buildStickyFilterChips() {
    return SliverAppBar(
      pinned: true,
      floating: false,
      automaticallyImplyLeading: false,
      toolbarHeight: 48,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: AppColors.black.withValues(alpha: 0.05),
      backgroundColor: AppColors.greyBackground,
      surfaceTintColor: AppColors.greyBackground,
      flexibleSpace: Container(
        color: AppColors.greyBackground,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            _buildFilterChip(
              label: isAmharic ? 'ሁሉም' : 'All',
              isSelected: _selectedStatus == null && _selectedBank == null,
              onTap: () => setState(() {
                _selectedStatus = null;
                _selectedBank = null;
                _visibleCount = 20;
              }),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: isAmharic ? 'ተሳክቷል' : 'Success',
              isSelected: _selectedStatus == TransactionStatus.success,
              onTap: () => setState(() {
                _selectedStatus = _selectedStatus == TransactionStatus.success
                    ? null
                    : TransactionStatus.success;
                _visibleCount = 20;
              }),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: isAmharic ? 'በመጠባበቅ' : 'Pending',
              isSelected: _selectedStatus == TransactionStatus.expired,
              onTap: () => setState(() {
                _selectedStatus = _selectedStatus == TransactionStatus.expired
                    ? null
                    : TransactionStatus.expired;
                _visibleCount = 20;
              }),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: isAmharic ? 'ጊዜው ያለፈበት' : TransactionStatus.failed.label(false),
              isSelected: _selectedStatus == TransactionStatus.failed,
              onTap: () => setState(() {
                _selectedStatus = _selectedStatus == TransactionStatus.failed
                    ? null
                    : TransactionStatus.failed;
                _visibleCount = 20;
              }),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: 'Telebirr',
              isSelected: _selectedBank == Bank.telebirr,
              onTap: () => setState(() {
                _selectedBank = _selectedBank == Bank.telebirr
                    ? null
                    : Bank.telebirr;
                _visibleCount = 20;
              }),
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: 'CBE',
              isSelected: _selectedBank == Bank.cbe,
              onTap: () => setState(() {
                _selectedBank = _selectedBank == Bank.cbe ? null : Bank.cbe;
                _visibleCount = 20;
              }),
            ),
          ],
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.blue : AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.blue : AppColors.greyLight,
            width: 1.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.blue.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? AppColors.white : AppColors.blue,
            letterSpacing: -0.1,
          ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => _openDetail(t),
          borderRadius: BorderRadius.circular(20),
          splashColor: AppColors.blue.withValues(alpha: 0.08),
          highlightColor: AppColors.blue.withValues(alpha: 0.04),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.greyLight, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.blue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.blue.withValues(alpha: 0.25),
                          width: 1.5,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          t.bank.shortCode,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.blue,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _bankName(t.bank),
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.senderName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.refNumber,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.greyMedium,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${formatBirr(t.amountMinor)} ${isAmharic ? "ብር" : "ETB"}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.blue,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('hh:mm a').format(t.dateTime),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.greyMedium,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildStatusChip(t.status),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(TransactionStatus status) {
    Color chipColor;
    String label;
    switch (status) {
      case TransactionStatus.success:
        chipColor = AppColors.blue;
        label = isAmharic ? 'ተሳክቷል' : 'Success';
        break;
      case TransactionStatus.expired:
        chipColor = AppColors.pending;
        label = isAmharic ? 'በመጠባበቅ' : 'Pending';
        break;
      case TransactionStatus.failed:
        chipColor = AppColors.error;
        label = isAmharic ? 'ጊዜ ያለፈ' : status.label(false);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: chipColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: chipColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: chipColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: chipColor,
            ),
          ),
        ],
      ),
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
