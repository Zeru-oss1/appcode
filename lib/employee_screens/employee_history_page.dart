import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import 'history/transaction_model.dart';
import 'history/history_summary_card.dart';
import 'history/history_search_filter_bar.dart';
import 'history/transaction_list_card.dart';
import 'history/transaction_detail_sheet.dart';
import 'history/history_states.dart';

enum _DateRangeType { today, yesterday, thisWeek, thisMonth, custom }

class EmployeeHistoryScreen extends StatefulWidget {
  final bool isAmharic;
  const EmployeeHistoryScreen({super.key, required this.isAmharic});

  @override
  State<EmployeeHistoryScreen> createState() => _EmployeeHistoryScreenState();
}

class _EmployeeHistoryScreenState extends State<EmployeeHistoryScreen> {
  final ScrollController _scrollController = ScrollController();
  List<TransactionModel> _allTransactions = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;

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
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _allTransactions = generateMockTransactions();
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
            t.amount.toStringAsFixed(0).contains(q) ||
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
    if (diff == 1) return isAmharic ? 'ትናንት' : 'Yesterday';
    if (diff <= 7) return isAmharic ? 'የባለፈው ሳምንት' : 'Last Week';
    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> _openDatePicker() async {
    final selected = await showModalBottomSheet<_DateRangeType>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _DateFilterSheet(current: _rangeType, isAmharic: isAmharic),
    );
    if (selected == null) return;
    if (selected == _DateRangeType.custom) {
      final now = DateTime.now();
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 1),
        lastDate: now,
      );
      if (range == null || !mounted) return;
      setState(() {
        _rangeType = _DateRangeType.custom;
        _customRange = range;
        _visibleCount = 20;
      });
    } else {
      setState(() {
        _rangeType = selected;
        _visibleCount = 20;
      });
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

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        foregroundColor: AppColors.black,
        title: Text(
          isAmharic ? 'የክፍያ ታሪክ' : 'Payment History',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.calendar_today_outlined,
              color: AppColors.blue,
            ),
            onPressed: _openDatePicker,
          ),
        ],
      ),
      body: _isLoading
          ? const SingleChildScrollView(
              padding: EdgeInsets.only(top: 12),
              child: HistorySkeletonList(itemCount: 6),
            )
          : RefreshIndicator(
              color: AppColors.blue,
              onRefresh: _onRefresh,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: HistorySummaryCard(
                      isAmharic: isAmharic,
                      transactions: filtered,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: HistorySearchBar(
                      isAmharic: isAmharic,
                      onChanged: (v) => setState(() {
                        _searchQuery = v;
                        _visibleCount = 20;
                      }),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: HistoryFilterHeaderDelegate(
                      child: HistoryFilterChips(
                        isAmharic: isAmharic,
                        selectedBank: _selectedBank,
                        selectedStatus: _selectedStatus,
                        onBankChanged: (v) => setState(() {
                          _selectedBank = v;
                          _visibleCount = 20;
                        }),
                        onStatusChanged: (v) => setState(() {
                          _selectedStatus = v;
                          _visibleCount = 20;
                        }),
                      ),
                    ),
                  ),
                  if (visible.isEmpty)
                    SliverToBoxAdapter(
                      child: EmptyHistoryState(isAmharic: isAmharic),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = displayItems[index];
                        if (item is String) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              item,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.greyDark,
                              ),
                            ),
                          );
                        }
                        final t = item as TransactionModel;
                        return TransactionListCard(
                          isAmharic: isAmharic,
                          transaction: t,
                          onTap: () => TransactionDetailSheet.show(
                            context,
                            t,
                            isAmharic,
                          ),
                        );
                      }, childCount: displayItems.length),
                    ),
                  if (_isLoadingMore)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.blue,
                          ),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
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
      _DateRangeType.yesterday: isAmharic ? 'ትናንት' : 'Yesterday',
      _DateRangeType.thisWeek: isAmharic ? 'የዚህ ሳምንት' : 'This Week',
      _DateRangeType.thisMonth: isAmharic ? 'የዚህ ወር' : 'This Month',
      _DateRangeType.custom: isAmharic ? 'የተለየ ቀን ይምረጡ' : 'Custom Date Range',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAmharic ? 'ቀን ይምረጡ' : 'Select Date',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.black,
              ),
            ),
            const SizedBox(height: 12),
            ...options.entries.map((e) {
              final isSelected = e.key == current;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  e.value,
                  style: TextStyle(
                    fontSize: 14,
                    color: isSelected ? AppColors.blue : AppColors.black,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                trailing: isSelected
                    ? const Icon(Icons.check, color: AppColors.blue)
                    : null,
                onTap: () => Navigator.pop(context, e.key),
              );
            }),
          ],
        ),
      ),
    );
  }
}
