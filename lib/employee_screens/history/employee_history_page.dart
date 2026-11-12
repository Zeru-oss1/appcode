import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/core/app_colors.dart';
import '../shared_transaction_service.dart';
import '../employee_main_screen/offer_dialog.dart' show formatBirr;
import 'transaction_model.dart';
import 'transaction_detail_sheet.dart';

enum _DateRangeType { today, yesterday, thisWeek, thisMonth, custom }

class EmployeeHistoryScreen extends StatefulWidget {
  final bool isAmharic;

  /// Owner 2026-11-01: kept alive in an IndexedStack — refreshed each time it
  /// is shown, never reloaded while hidden.
  final bool isActive;
  const EmployeeHistoryScreen({super.key, required this.isAmharic, this.isActive = true});

  @override
  State<EmployeeHistoryScreen> createState() => _EmployeeHistoryScreenState();
}

class _EmployeeHistoryScreenState extends State<EmployeeHistoryScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final _transactionService = SharedTransactionService();
  List<TransactionModel> _allTransactions = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _amountVisible = true;

  String _searchQuery = '';
  Bank? _selectedBank;
  TransactionStatus? _selectedStatus;
  _DateRangeType _rangeType = _DateRangeType.today;
  DateTimeRange? _customRange;
  int _visibleCount = 20;

  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _loadData();
    _scrollController.addListener(_onScroll);
    _transactionService.revision.addListener(_onTransactionsChanged);
  }

  // A confirmation while History is on screen shows at once (2026-11-01).
  void _onTransactionsChanged() {
    if (widget.isActive) _loadData();
  }

  @override
  void didUpdateWidget(covariant EmployeeHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _loadData();
  }

  @override
  void dispose() {
    _transactionService.revision.removeListener(_onTransactionsChanged);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // O87(b) (2026-11-01): no fake 0.5 s wait — the list is in memory.
  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _allTransactions = _transactionService.toTransactionModels();
      _isLoading = false;
      _visibleCount = 20;
    });
  }

  Future<void> _onRefresh() => _loadData();

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _loadMore() {
    final filtered = _filteredTransactions();
    if (_isLoadingMore || _visibleCount >= filtered.length) return;
    setState(() => _isLoadingMore = true);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _visibleCount += 20;
        _isLoadingMore = false;
      });
    });
  }

  bool _isInSelectedRange(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_rangeType) {
      case _DateRangeType.today:
        return date.year == today.year &&
            date.month == today.month &&
            date.day == today.day;
      case _DateRangeType.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return date.year == y.year &&
            date.month == y.month &&
            date.day == y.day;
      case _DateRangeType.thisWeek:
        final start = today.subtract(Duration(days: today.weekday % 7));
        return !date.isBefore(start);
      case _DateRangeType.thisMonth:
        return date.year == today.year && date.month == today.month;
      case _DateRangeType.custom:
        if (_customRange == null) return true;
        final d = DateTime(date.year, date.month, date.day);
        return !d.isBefore(_customRange!.start) &&
            !d.isAfter(_customRange!.end);
    }
  }

  List<TransactionModel> _filteredTransactions() {
    return _allTransactions.where((t) {
      if (!_isInSelectedRange(t.dateTime)) return false;
      if (_selectedBank != null && t.bank != _selectedBank) return false;
      if (_selectedStatus != null && t.status != _selectedStatus) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return t.senderName.toLowerCase().contains(q) ||
            t.senderPhone.contains(q) ||
            formatBirr((t.amount * 100).round()).contains(q) ||
            t.refNumber.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  String _dateGroupLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return isAmharic ? 'ዛሬ' : 'Today';
    if (diff == 1) return isAmharic ? 'ትላንት' : 'Yesterday';
    if (diff <= 7) return isAmharic ? 'ያለፈው ሳምንት' : 'Last Week';
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> _openDatePicker() async {
    final selected = await showModalBottomSheet<_DateRangeType>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _DateFilterSheet(current: _rangeType, isAmharic: isAmharic),
    );
    if (selected == null || !mounted) return;
    if (selected == _DateRangeType.custom) {
      final now = DateTime.now();
      if (!mounted) return;
      final pickedDate = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(now.year - 1),
        lastDate: now,
        builder: (context, child) {
          return Theme(
            data: ThemeData.light().copyWith(
              colorScheme: const ColorScheme.light(
                primary: AppColors.blue,
                onPrimary: AppColors.white,
              ),
            ),
            child: child!,
          );
        },
      );
      if (pickedDate == null || !mounted) return;
      setState(() {
        _rangeType = _DateRangeType.custom;
        _customRange = DateTimeRange(start: pickedDate, end: pickedDate);
        _visibleCount = 20;
      });
    } else {
      setState(() {
        _rangeType = selected;
        _visibleCount = 20;
      });
    }
  }

  String _activeDateLabel() {
    switch (_rangeType) {
      case _DateRangeType.today:
        return isAmharic ? 'ዛሬ' : 'Today';
      case _DateRangeType.yesterday:
        return isAmharic ? 'ትላንት' : 'Yesterday';
      case _DateRangeType.thisWeek:
        return isAmharic ? 'ይህ ሳምንት' : 'This Week';
      case _DateRangeType.thisMonth:
        return isAmharic ? 'ይህ ወር' : 'This Month';
      case _DateRangeType.custom:
        if (_customRange != null) {
          final d = _customRange!.start;
          return '${d.day}/${d.month}/${d.year}';
        }
        return isAmharic ? 'ልዩ ቀን' : 'Custom';
    }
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
    final filtered = _filteredTransactions();
    final visible = filtered.take(_visibleCount).toList();
    final Map<String, List<TransactionModel>> grouped = {};
    for (final t in visible) {
      grouped.putIfAbsent(_dateGroupLabel(t.dateTime), () => []).add(t);
    }
    final List<dynamic> displayItems = [];
    grouped.forEach((label, items) {
      displayItems.add(label);
      displayItems.addAll(items);
    });
    final successful = filtered
        .where((t) => t.status == TransactionStatus.success)
        .toList();
    final totalIncome = successful.fold<double>(0, (s, t) => s + t.amount);
    final paymentCount = filtered.length;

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
            if (_isLoading)
              SliverFillRemaining(
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.blue,
                    strokeWidth: 2.5,
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: _buildSummaryCard(
                  totalIncome,
                  paymentCount,
                  successful.length,
                ),
              ),
              SliverToBoxAdapter(child: _buildSearchBar()),
              _buildStickyFilterChips(),
              if (visible.isEmpty)
                SliverFillRemaining(child: _buildEmptyState())
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final item = displayItems[index];
                    if (item is String) {
                      return _buildSectionHeader(item);
                    }
                    final t = item as TransactionModel;
                    return _buildTransactionCard(t);
                  }, childCount: displayItems.length),
                ),
              if (_isLoadingMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.blue,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ),
                ),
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
          onTap: _openDatePicker,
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

  Widget _buildSummaryCard(double total, int count, int successCount) {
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
                    Text(
                      isAmharic ? 'የዛሬ ጠቅላላ ገቢ' : 'Today\'s Total Income',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.white.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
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
                          '${formatBirr((total * 100).round())} ${isAmharic ? "ብር" : "ETB"}',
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
              label: isAmharic ? 'ጊዜው ያለፈበት' : 'Failed',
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
          onTap: () => TransactionDetailSheet.show(context, t, isAmharic),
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
                      '${formatBirr((t.amount * 100).round())} ${isAmharic ? "ብር" : "ETB"}',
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
        label = isAmharic ? 'ጊዜ ያለፈ' : 'Expired';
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

class _DateFilterSheet extends StatelessWidget {
  final _DateRangeType current;
  final bool isAmharic;
  const _DateFilterSheet({required this.current, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    final options = {
      _DateRangeType.today: isAmharic ? 'ዛሬ' : 'Today',
      _DateRangeType.yesterday: isAmharic ? 'ትላንት' : 'Yesterday',
      _DateRangeType.thisWeek: isAmharic ? 'ይህ ሳምንት' : 'This Week',
      _DateRangeType.thisMonth: isAmharic ? 'ይህ ወር' : 'This Month',
      _DateRangeType.custom: isAmharic ? 'ልዩ ቀን' : 'Custom Date',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.blue,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  isAmharic ? 'ቀን ይምረጡ' : 'Select Date Range',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.black,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...options.entries.map((e) {
              final isSelected = e.key == current;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Navigator.pop(context, e.key),
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.blue.withValues(alpha: 0.08)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _iconFor(e.key),
                          size: 18,
                          color: isSelected
                              ? AppColors.blue
                              : AppColors.greyMedium,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            e.value,
                            style: TextStyle(
                              fontSize: 14,
                              color: isSelected
                                  ? AppColors.blue
                                  : AppColors.black,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              color: AppColors.blue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check,
                              color: AppColors.white,
                              size: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(_DateRangeType type) {
    switch (type) {
      case _DateRangeType.today:
        return Icons.today_rounded;
      case _DateRangeType.yesterday:
        return Icons.history_rounded;
      case _DateRangeType.thisWeek:
        return Icons.view_week_rounded;
      case _DateRangeType.thisMonth:
        return Icons.calendar_view_month_rounded;
      case _DateRangeType.custom:
        return Icons.date_range_rounded;
    }
  }
}
