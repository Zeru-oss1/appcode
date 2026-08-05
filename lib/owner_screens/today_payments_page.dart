import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';

import 'widgets/home/system_health_card.dart';
import 'widgets/home/daily_insight_card.dart';
import 'widgets/home/quick_actions_row.dart';
import 'widgets/home/employee_status_section.dart';
import 'widgets/home/recent_messages_section.dart';
import 'widgets/home/bank_chips_section.dart';

class TodayPaymentsPage extends StatefulWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> employees; // shared from owner_main_screen
  final VoidCallback? onGoToEmployees;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  const TodayPaymentsPage({
    super.key,
    required this.isAmharic,
    required this.employees,
    this.onGoToEmployees,
    this.onGoToPremium,
    this.onGoToMessages,
  });

  @override
  State<TodayPaymentsPage> createState() => _TodayPaymentsPageState();
}

class _TodayPaymentsPageState extends State<TodayPaymentsPage> {
  static const Color textColor = AppColors.black;

  final ScrollController _scrollController = ScrollController();

  bool _notificationEnabled = true;
  bool _internetConnected = true;
  bool _backgroundRunning = false;

  final List<Map<String, dynamic>> _dummyMessages = [
    {
      'customerName': 'አበበ ከበደ',
      'amount': 450.0,
      'time': '10:42 ጠዋት',
      'bank': 'ቴሌብር',
      'status': 'forwarded',
      'employeeName': 'ሙሉጌታ አለሙ',
    },
    {
      'customerName': 'ሰላም ተስፋዬ',
      'amount': 1200.0,
      'time': '10:15 ጠዋት',
      'bank': 'CBE',
      'status': 'forwarded',
      'employeeName': 'ሙሉጌታ አለሙ',
    },
    {
      'customerName': 'ዳዊት ግርማ',
      'amount': 300.0,
      'time': '9:50 ጠዋት',
      'bank': 'ቴሌብር',
      'status': 'waiting',
      'employeeName': 'ማርያም ደምሴ',
    },
  ];

  final int _dailyChangePercent = 18;

  late List<Map<String, dynamic>> _banks;

  @override
  void initState() {
    super.initState();
    _banks = [
      {'name': 'ቴሌብር', 'isFree': true, 'enabled': true},
      {'name': 'CBE', 'isFree': true, 'enabled': true},
      {'name': 'Dashen Bank', 'isFree': false, 'enabled': false},
      {'name': 'Awash Bank', 'isFree': false, 'enabled': false},
      {'name': 'Abyssinia Bank', 'isFree': false, 'enabled': false},
    ];
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    await Future.delayed(const Duration(seconds: 1));
    setState(() {});
  }

  void _onBankToggle(int index, bool value) {
    setState(() {
      _banks[index]['enabled'] = value;
    });
  }

  void _onFixSystemHealthPressed() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.isAmharic
              ? 'Settings ገና አልተገናኘም'
              : 'Settings not connected yet',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;
    int forwardedCount = _dummyMessages
        .where((m) => m['status'] == 'forwarded')
        .length;
    int pendingMsgCount = _dummyMessages
        .where((m) => m['status'] == 'waiting')
        .length;
    int failedCount = _dummyMessages
        .where((m) => m['status'] == 'failed')
        .length;
    int onlineEmployeesCount = widget.employees
        .where((e) => e['isOnline'] == true)
        .length;

    return Container(
      color: AppColors.greyBackground,
      child: RefreshIndicator(
        color: AppColors.blue,
        backgroundColor: Colors.white,
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ***** 1. System Status Banner (conditional) *****
              SystemStatusBanner(
                notificationEnabled: _notificationEnabled,
                internetConnected: _internetConnected,
                backgroundRunning: _backgroundRunning,
                isAmharic: isAmharic,
                onFixPressed: _onFixSystemHealthPressed,
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: SizedBox(
                  height:
                      (!_notificationEnabled ||
                          !_internetConnected ||
                          !_backgroundRunning)
                      ? 12
                      : 8,
                ),
              ),

              // ***** 2. Today's Activity + Business Insight (unified card) *****
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TodayActivityCard(
                  isAmharic: isAmharic,
                  totalIncoming: _dummyMessages.length,
                  forwardedCount: forwardedCount,
                  pendingCount: pendingMsgCount,
                  failedCount: failedCount,
                  activeEmployeesCount: onlineEmployeesCount,
                  changePercent: _dailyChangePercent,
                  onInsightTap: widget.onGoToMessages,
                ),
              ),
              const SizedBox(height: 16),

              // ***** 3. Recent Payment Messages *****
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: RecentMessagesSection(
                  isAmharic: isAmharic,
                  messages: _dummyMessages,
                  onViewAll: widget.onGoToMessages,
                ),
              ),
              const SizedBox(height: 20),

              // ***** 4. Quick Actions *****
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  isAmharic ? 'ፈጣን ምርጫዎች' : 'Quick Actions',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HomeQuickActions(
                  isAmharic: isAmharic,
                  onGoToEmployees: widget.onGoToEmployees,
                  onGoToBanks: null,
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
                ),
              ),
              const SizedBox(height: 16),

              // ***** 6. Banks *****
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BankChipsSection(
                  isAmharic: isAmharic,
                  banks: _banks,
                  onBankToggle: _onBankToggle,
                  onPremiumTap: widget.onGoToPremium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
