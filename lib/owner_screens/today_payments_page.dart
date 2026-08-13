import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import '../services/payment_limit_service.dart';
import '../services/payment_limit_exceeded_sheet.dart';
import 'payment_premium_page.dart';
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
  static const int _freePlanLimit = 2;
  static const int _premiumPlanLimit = 4;

  // ── PaymentLimitService — "ሰራተኛ ይመዝግቡ" limit check ────────
  final _limitService = PaymentLimitService();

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

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // ── "ሰራተኛ ይመዝግቡ" — limit check ──────────────────────────
  void _onAddEmployeeFromHome() {
    final int employeeCount = widget.employees.length;
    final bool isPremium = _limitService.isPremium;
    final bool limitReached =
        employeeCount >= (isPremium ? _premiumPlanLimit : _freePlanLimit);

    if (limitReached) {
      // Limit ሞልቷል — upgrade sheet ይከፈታል
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: employeeCount,
        limitCount: isPremium ? _premiumPlanLimit : _freePlanLimit,
        isPremium: isPremium,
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
    await Future.delayed(const Duration(seconds: 1));
    setState(() {});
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
                  onAddEmployee: _onAddEmployeeFromHome,
                ),
              ),
              const SizedBox(height: 16),

              // ***** 6. Banks *****
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BankChipsSection(
                  isAmharic: isAmharic,
                  isPremium: _limitService.isPremium,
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
