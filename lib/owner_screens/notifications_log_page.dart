import 'package:flutter/material.dart';

import '../core/core/app_colors.dart';
import '../services/bank_filter_service.dart';
import 'widgets/messages/messages_search_filter_section.dart';
import 'widgets/messages/messages_stats_strip.dart';
import 'widgets/messages/message_card.dart';
import 'widgets/messages/message_detail_sheet.dart';
import 'widgets/messages/messages_empty_and_loading.dart';
import '../services/payment_limit_service.dart';

class NotificationsLogPage extends StatefulWidget {
  final bool isAmharic;

  const NotificationsLogPage({super.key, required this.isAmharic});

  @override
  State<NotificationsLogPage> createState() => _NotificationsLogPageState();
}

class _NotificationsLogPageState extends State<NotificationsLogPage> {
  bool _isLoading = true;
  bool _isAmountHidden = false;
  String _searchQuery = '';
  String _selectedFilter = 'all';
  DateTime? _selectedDate;

  final TextEditingController _searchController = TextEditingController();
  final _bankService = BankFilterService();
  final _limitService = PaymentLimitService();

  late List<Map<String, dynamic>> _messages;

  @override
  void initState() {
    super.initState();
    _messages = _buildDummyMessages();
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _buildDummyMessages() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final todayLabel = widget.isAmharic ? 'ዛሬ' : 'Today';
    final yesterdayLabel = widget.isAmharic ? 'ትናንት' : 'Yesterday';

    return [
      {
        'id': '1',
        'customerName': 'አበበ ከበደ',
        'customerPhone': '0912 34 56 78',
        'amount': 450.0,
        'bank': 'ቴሌብር',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '10:42 ጠዋት',
        'dateTime': today.add(const Duration(hours: 10, minutes: 42)),
        'dateLabel': todayLabel,
        'referenceNumber': 'TB-994827',
        'rawSms':
            'ውድ ደንበኛ፣ ብር 450.00 ከአበበ ከበደ ደርሶዎታል። የአካውንት ቀሪ ሂሳብ ብር 12,450.00። አመሰግናለን።',
      },
      {
        'id': '2',
        'customerName': 'ሰላም ተስፋዬ',
        'customerPhone': '0922 11 22 33',
        'amount': 1200.0,
        'bank': 'CBE',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '10:15 ጠዋት',
        'dateTime': today.add(const Duration(hours: 10, minutes: 15)),
        'dateLabel': todayLabel,
        'referenceNumber': 'CBE-118820',
        'rawSms':
            'Dear Customer, ETB 1,200.00 has been credited to your account by ሰላም ተስፋዬ. Available balance ETB 34,120.00.',
      },
      {
        'id': '3',
        'customerName': 'ዳዊት ግርማ',
        'customerPhone': '0933 44 55 66',
        'amount': 5300.0,
        'bank': 'ቴሌብር',
        'status': 'pending',
        'employeeName': 'ማርያም ደምሴ',
        'time': '9:50 ጠዋት',
        'dateTime': today.add(const Duration(hours: 9, minutes: 50)),
        'dateLabel': todayLabel,
        'referenceNumber': 'TB-994811',
        'rawSms':
            'ውድ ደንበኛ፣ ብር 5,300.00 ከዳዊት ግርማ ደርሶዎታል። የአካውንት ቀሪ ሂሳብ ብር 20,750.00። አመሰግናለን።',
      },
      {
        'id': '4',
        'customerName': 'ሔኖክ ተስፋ',
        'customerPhone': '0944 22 33 44',
        'amount': 220.0,
        'bank': 'CBE',
        'status': 'ignored',
        'employeeName': 'ማርያም ደምሴ',
        'time': '8:05 ጠዋት',
        'dateTime': today.add(const Duration(hours: 8, minutes: 5)),
        'dateLabel': todayLabel,
        'referenceNumber': 'CBE-118750',
        'rawSms':
            'Dear Customer, ETB 220.00 has been credited to your account by ሔኖክ ተስፋ. Available balance ETB 33,100.00.',
      },
      {
        'id': '5',
        'customerName': 'ፍሬሕይወት ታደሰ',
        'customerPhone': '0955 66 77 88',
        'amount': 800.0,
        'bank': 'CBE',
        'status': 'forwarded',
        'employeeName': 'ሙሉጌታ አለሙ',
        'time': '4:10 ከሰዓት',
        'dateTime': yesterday.add(const Duration(hours: 16, minutes: 10)),
        'dateLabel': yesterdayLabel,
        'referenceNumber': 'CBE-118600',
        'rawSms':
            'Dear Customer, ETB 800.00 has been credited to your account by ፍሬሕይወት ታደሰ. Available balance ETB 32,300.00.',
      },
    ];
  }

  List<Map<String, dynamic>> get _filteredMessages {
    return _messages.where((m) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          m['customerName'].toString().contains(_searchQuery) ||
          m['employeeName'].toString().contains(_searchQuery) ||
          m['amount'].toString().contains(_searchQuery);

      final matchesFilter =
          _selectedFilter == 'all' ||
          (_selectedFilter == 'pending' && m['status'] == 'pending') ||
          (_selectedFilter == 'forwarded' && m['status'] == 'forwarded') ||
          (_selectedFilter != 'all' &&
              _selectedFilter != 'pending' &&
              _selectedFilter != 'forwarded' &&
              m['bank'] == _selectedFilter);

      final DateTime msgDate = m['dateTime'];
      final matchesDate =
          _selectedDate == null ||
          (msgDate.year == _selectedDate!.year &&
              msgDate.month == _selectedDate!.month &&
              msgDate.day == _selectedDate!.day);

      return matchesSearch && matchesFilter && matchesDate;
    }).toList();
  }

  Map<String, List<Map<String, dynamic>>> get _groupedMessages {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var m in _filteredMessages) {
      grouped.putIfAbsent(m['dateLabel'], () => []).add(m);
    }
    return grouped;
  }

  int get _pendingCount =>
      _messages.where((m) => m['status'] == 'pending').length;
  int get _forwardedCount =>
      _messages.where((m) => m['status'] == 'forwarded').length;
  double get _totalIncome => _messages
      .where((m) => m['status'] != 'ignored')
      .fold(0.0, (sum, m) => sum + (m['amount'] as double));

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
    final isPremium = _limitService.isPremium;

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
    setState(() {
      final index = _messages.indexWhere((m) => m['id'] == id);
      if (index != -1) _messages[index]['status'] = newStatus;
    });
    final isAmharic = widget.isAmharic;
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
    await Future.delayed(const Duration(milliseconds: 800));
    setState(() {});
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
                pendingCount: _pendingCount,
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
