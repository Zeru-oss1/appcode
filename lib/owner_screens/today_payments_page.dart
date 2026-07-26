import 'package:flutter/material.dart';

import 'widgets/home/system_health_card.dart';
import 'widgets/home/daily_insight_card.dart';
import 'widgets/home/quick_actions_row.dart';
import 'widgets/home/employee_status_section.dart';
import 'widgets/home/recent_messages_section.dart';
import 'widgets/home/bank_chips_section.dart';

class TodayPaymentsPage extends StatefulWidget {
  final bool isAmharic;
  final VoidCallback? onGoToEmployees;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  const TodayPaymentsPage({
    super.key,
    required this.isAmharic,
    this.onGoToEmployees,
    this.onGoToPremium,
    this.onGoToMessages,
  });

  @override
  State<TodayPaymentsPage> createState() => _TodayPaymentsPageState();
}

class _TodayPaymentsPageState extends State<TodayPaymentsPage> {
  // Brand Colors - Premium Fintech Style
  static const Color primaryColor = Color(0xFF0052CC);
  static const Color secondaryColor = Color(0xFF00A6FF);
  static const Color backgroundColor = Color(
    0xFFF8FAFC,
  ); // Soft SaaS background
  static const Color textColor = Color(0xFF1E293B); // Dark navy

  final ScrollController _scrollController = ScrollController();

  final bool _isNotificationListenerActive = true;
  final bool _isInternetConnected = true;
  final bool _isBackgroundServiceActive = true;

  final int _pendingEmployeeRequests = 2;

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

  final List<Map<String, dynamic>> _employees = [
    {
      'name': 'ሙሉጌታ አለሙ',
      'status': 'online',
      'lastActiveMinutesAgo': 0,
      'todayCount': 2,
    },
    {
      'name': 'ማርያም ደምሴ',
      'status': 'offline',
      'lastActiveMinutesAgo': 45,
      'todayCount': 1,
    },
    {
      'name': 'ዳዊት',
      'status': 'waiting',
      'lastActiveMinutesAgo': null,
      'todayCount': 0,
    },
  ];

  final int _dailyChangePercent = 18;
  final bool _isPremiumUser = false;

  bool _showAllBanks = false;
  late List<Map<String, dynamic>> _banks;

  @override
  void initState() {
    super.initState();
    _banks = [
      {'name': 'ቴሌብር', 'isFree': true, 'enabled': true},
      {'name': 'CBE', 'isFree': true, 'enabled': true},
      {'name': 'ዳሸን (Dashen)', 'isFree': false, 'enabled': false},
      {'name': 'አዋሽ (Awash)', 'isFree': false, 'enabled': false},
      {'name': 'አቢሲንያ (BOA)', 'isFree': false, 'enabled': false},
      {'name': 'ኦሮሚያ ህብረት ስራ (Coop)', 'isFree': false, 'enabled': false},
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
    bool isFree = _banks[index]['isFree'];
    bool isAmharic = widget.isAmharic;

    if (!isFree && !_isPremiumUser) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? '${_banks[index]['name']} ን ለማስተላለፍ እባክዎ የፕሪሚየም ተጠቃሚ ይሁኑ!'
                : 'To forward ${_banks[index]['name']}, please upgrade to Premium!',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFFDC2626),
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
      _banks[index]['enabled'] = value;
    });
  }

  void _revealBanksAndScroll() {
    setState(() => _showAllBanks = true);
    Future.delayed(const Duration(milliseconds: 250), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onFixSystemHealthPressed() {
    bool isAmharic = widget.isAmharic;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isAmharic ? 'ይህ ባህሪ በቅርቡ ይመጣል' : 'This feature is coming soon',
        ),
        behavior: SnackBarBehavior.floating,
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
    int onlineEmployeesCount = _employees
        .where((e) => e['status'] == 'online')
        .length;

    return Container(
      color: backgroundColor, // Soft professional background applied
      child: RefreshIndicator(
        color: primaryColor,
        backgroundColor: Colors.white,
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ***** 1. System Health *****
              SystemHealthCard(
                isAmharic: isAmharic,
                isNotificationListenerActive: _isNotificationListenerActive,
                isInternetConnected: _isInternetConnected,
                isBackgroundServiceActive: _isBackgroundServiceActive,
                onFixPressed: _onFixSystemHealthPressed,
              ),
              const SizedBox(height: 14),

              // ***** 2. Today's Activity *****
              TodayActivityCard(
                isAmharic: isAmharic,
                totalIncoming: _dummyMessages.length,
                forwardedCount: forwardedCount,
                pendingCount: pendingMsgCount,
                activeEmployeesCount: onlineEmployeesCount,
                changePercent: _dailyChangePercent,
              ),
              const SizedBox(height: 14),

              // ***** 3. Recent Payment Messages *****
              RecentMessagesSection(
                isAmharic: isAmharic,
                messages: _dummyMessages,
                onViewAll: widget.onGoToMessages,
              ),
              const SizedBox(height: 20),
              // ***** 4. Quick Actions *****
              Text(
                isAmharic ? 'ፈጣን ምርጫዎች' : 'Quick Actions',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 12),
              HomeQuickActions(
                isAmharic: isAmharic,
                onGoToEmployees: widget.onGoToEmployees,
                onGoToBanks: _revealBanksAndScroll,
                onGoToPremium: widget.onGoToPremium,
                onGoToMessages: widget.onGoToMessages,
              ),
              const SizedBox(height: 16),

              // ***** Pending employee connection banner *****
              if (_pendingEmployeeRequests > 0)
                GestureDetector(
                  onTap: widget.onGoToEmployees,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB), // Soft Amber background
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFDE68A), // Subtle border
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.person_add_alt_1,
                            color: Color(0xFFD97706), // Professional amber icon
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isAmharic
                                ? '$_pendingEmployeeRequests ሰራተኛ(ዎች) ማጽደቅ እየጠበቁ ነው'
                                : '$_pendingEmployeeRequests employee(s) waiting for approval',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(
                                0xFFB45309,
                              ), // Darker amber for readability
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: Color(0xFFD97706),
                        ),
                      ],
                    ),
                  ),
                ),

              // ***** 5. Employee Status *****
              // "My employees" section made slightly more compact through the wrapper
              Transform.scale(
                scale: 0.98, // Subtly reduces the visual weight of this section
                alignment: Alignment.centerLeft,
                child: EmployeeStatusSection(
                  isAmharic: isAmharic,
                  employees: _employees,
                  onViewAll: widget.onGoToEmployees,
                ),
              ),
              const SizedBox(height: 16),

              // ***** 6. Banks *****
              BankChipsSection(
                isAmharic: isAmharic,
                banks: _banks,
                showAll: _showAllBanks,
                onToggleShowAll: () =>
                    setState(() => _showAllBanks = !_showAllBanks),
                onBankToggle: _onBankToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
