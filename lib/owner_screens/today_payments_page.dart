import 'dart:async';
import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import '../services/payment_limit_service.dart';
import '../services/payment_limit_exceeded_sheet.dart';
import 'payment_premium_page.dart';
import 'widgets/home/status_indicators/internet_status_pill.dart';
import 'widgets/home/quick_actions_row.dart';
import 'widgets/home/employee_status_section.dart';
import 'widgets/home/recent_messages_section.dart';
import 'widgets/home/bank_chips_section.dart';
import '../services/payment_messages_service.dart';

class TodayPaymentsPage extends StatefulWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> employees; // shared from owner_main_screen
  final VoidCallback? onGoToEmployees;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;
  final String businessName;
  final String ownerName;
  final bool isPremium;
  final int announcementCount;
  final VoidCallback onShowAnnouncements;
  final VoidCallback onShowUpgradeTeaser;
  final VoidCallback onOpenDrawer;

  const TodayPaymentsPage({
    super.key,
    required this.isAmharic,
    required this.employees,
    this.onGoToEmployees,
    this.onGoToPremium,
    this.onGoToMessages,
    required this.businessName,
    required this.ownerName,
    required this.isPremium,
    required this.announcementCount,
    required this.onShowAnnouncements,
    required this.onShowUpgradeTeaser,
    required this.onOpenDrawer,
  });

  @override
  State<TodayPaymentsPage> createState() => _TodayPaymentsPageState();
}

class _StatusPillBase extends StatelessWidget {
  final bool isAmharic;
  final String text;
  final IconData icon;

  const _StatusPillBase({
    required this.isAmharic,
    required this.text,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.65),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: AppColors.white),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.white,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayPaymentsPageState extends State<TodayPaymentsPage>
    with SingleTickerProviderStateMixin {
  static const Color textColor = AppColors.black;
  static const int _freePlanLimit = 2;
  static const int _premiumPlanLimit = 4;

  // ── PaymentLimitService — "ሰራተኛ ይመዝግቡ" limit check ────────
  final _limitService = PaymentLimitService();

  final ScrollController _scrollController = ScrollController();

  final bool _notificationEnabled = false;
  bool? _internetConnected =
      null; // ✅ Testing: null=checking, false=no internet, true=connected
  final bool _backgroundRunning = false;

  // ✅ Animation controller for success banner auto-hide
  late AnimationController _successBannerController;
  Timer? _successBannerTimer;
  bool _showSuccessBanner = false;

  // _dummyMessages removed, using PaymentMessagesService

  final int _dailyChangePercent = 18;

  @override
  void initState() {
    super.initState();
    _successBannerController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    // ✅ Simulate connection check (replace with actual connectivity check)
    _checkInternetConnection();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _successBannerController.dispose();
    _successBannerTimer?.cancel();
    super.dispose();
  }

  // ✅ Simulate internet connection check
  void _checkInternetConnection() {
    // Start with checking state
    setState(() {
      _internetConnected = null;
    });

    // Simulate checking (replace with actual connectivity package)
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _internetConnected = true; // Connected!
        _showSuccessBanner = true;
      });

      // Show success banner then hide after 3 seconds
      _successBannerController.forward();
      _successBannerTimer = Timer(const Duration(seconds: 3), () {
        if (!mounted) return;
        _successBannerController.reverse().then((_) {
          if (mounted) {
            setState(() {
              _showSuccessBanner = false;
            });
          }
        });
      });
    });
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

    // ✅ Get messages from PaymentMessagesService
    final allMessages = PaymentMessagesService().messages;

    int forwardedCount = allMessages
        .where((m) => m['status'] == 'forwarded')
        .length;
    int pendingMsgCount = allMessages
        .where((m) => m['status'] == 'waiting')
        .length;
    int failedCount = allMessages.where((m) => m['status'] == 'failed').length;
    int onlineEmployeesCount = widget.employees
        .where((e) => e['isOnline'] == true)
        .length;

    final displayName = widget.ownerName.isNotEmpty ? widget.ownerName : 'ባለቤት';
    final initials = displayName.isNotEmpty
        ? displayName[0].toUpperCase()
        : '?';

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      body: Column(
        children: [
          // ***** ቋሚ ክፍል (Fixed - scroll አይደረግበትም) *****
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF1E88E5), // ብርሃን ያለው ሰማያዊ
                  const Color(0xFF1976D2), // Medium blue
                  const Color(0xFF1565C0), // Darker blue
                ],
                stops: [0.0, 0.5, 1.0],
              ),
              // ✅ Rounded bottom corners for smooth transition
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(32),
                bottomRight: Radius.circular(32),
              ),
              // ✅ Enhanced shadow
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1976D2).withValues(alpha: 0.30),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                  spreadRadius: 0,
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  // ── AppBar content (avatar, business name, bell, upgrade button) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        // Avatar - white glass effect with better size
                        Builder(
                          builder: (ctx) => GestureDetector(
                            onTap: widget.onOpenDrawer,
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.white.withValues(alpha: 0.25),
                                border: Border.all(
                                  color: AppColors.white.withValues(
                                    alpha: 0.40,
                                  ),
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.black.withValues(
                                      alpha: 0.08,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                initials,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Shop name + status pills
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                widget.businessName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.white,
                                  fontSize: 15,
                                  letterSpacing: 0.3,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (!_internetConnected ||
                                  !_backgroundRunning ||
                                  !_notificationEnabled ||
                                  (_internetConnected && _showSuccessBanner))
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 4,
                                    runSpacing: 4,
                                    children: [
                                      // Internet
                                      InternetStatusPill(
                                        status: _internetConnected,
                                        showConnected: _showSuccessBanner,
                                        connectedAnimation: _successBannerController,
                                        isAmharic: isAmharic,
                                      ),
                                      // Background (only shows if false)
                                      if (!_backgroundRunning)
                                        _StatusPillBase(
                                          isAmharic: isAmharic,
                                          text: isAmharic ? 'Background ቆሟል' : 'Bg Stopped',
                                          icon: Icons.sync_problem_rounded,
                                        ),
                                      // Notifications (only shows if false)
                                      if (!_notificationEnabled)
                                        _StatusPillBase(
                                          isAmharic: isAmharic,
                                          text: isAmharic ? 'Notification ጠፍቷል' : 'Notif Off',
                                          icon: Icons.notifications_off_rounded,
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // Notification bell - cleaner design
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.white.withValues(alpha: 0.20),
                                border: Border.all(
                                  color: AppColors.white.withValues(
                                    alpha: 0.30,
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                onPressed: widget.onShowAnnouncements,
                                icon: const Icon(
                                  Icons.notifications_none_rounded,
                                  color: AppColors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                            if (widget.announcementCount > 0)
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 18,
                                  ),
                                  height: 18,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: AppColors.error,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${widget.announcementCount}',
                                    style: const TextStyle(
                                      color: AppColors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        // Premium badge - keeps gold color for contrast
                        GestureDetector(
                          onTap: widget.onShowUpgradeTeaser,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            padding: EdgeInsets.symmetric(
                              horizontal: widget.isPremium ? 10 : 12,
                              vertical: widget.isPremium ? 8 : 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.premium,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.premium.withValues(
                                    alpha: 0.4,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: widget.isPremium
                                ? const Icon(
                                    Icons.star_rounded,
                                    color: AppColors.white,
                                    size: 16,
                                  )
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        color: AppColors.white,
                                        size: 14,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        isAmharic ? 'ያሳድጉ' : 'Upgrade',
                                        style: const TextStyle(
                                          color: AppColors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11.5,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── "3 stats" Analytics card content (seamlessly integrated) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: _buildTodayStatsContent(
                      isAmharic: isAmharic,
                      totalIncoming: allMessages.length,
                      forwardedCount: forwardedCount,
                      pendingCount: pendingMsgCount,
                      failedCount: failedCount,
                      activeEmployeesCount: onlineEmployeesCount,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ***** Scrollable section *****
          Expanded(
            child: RefreshIndicator(
              color: AppColors.blue,
              backgroundColor: Colors.white,
              onRefresh: _onRefresh,
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 90),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),

                    // ***** 2. Business Insight Card (Card B only - the chart card) *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _buildInsightCard(
                        isAmharic: isAmharic,
                        changePercent: _dailyChangePercent,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ***** 3. Recent Payment Messages *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: StreamBuilder<List<Map<String, dynamic>>>(
                        stream: PaymentMessagesService().messagesStream,
                        initialData: PaymentMessagesService().messages,
                        builder: (context, snapshot) {
                          final messages = snapshot.data ?? [];
                          return RecentMessagesSection(
                            isAmharic: isAmharic,
                            messages: messages,
                            onViewAll: widget.onGoToMessages,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ***** 4. Quick Actions *****
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.flash_on_rounded,
                            size: 17,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            isAmharic ? 'ፈጣን ምርጫዎች' : 'Quick Actions',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: HomeQuickActions(
                        isAmharic: isAmharic,
                        onGoToEmployees: widget.onGoToEmployees,
                        onGoToBanks: () {
                          if (_scrollController.hasClients) {
                            _scrollController.animateTo(
                              _scrollController.position.maxScrollExtent,
                              duration: const Duration(milliseconds: 500),
                              curve: Curves.easeInOut,
                            );
                          }
                        },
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
          ),
        ],
      ),
    );
  }

  // ── Helper: Build the "3 stats" content (date badge + total + 4 stats) ──
  Widget _buildTodayStatsContent({
    required bool isAmharic,
    required int totalIncoming,
    required int forwardedCount,
    required int pendingCount,
    required int failedCount,
    required int activeEmployeesCount,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Row 1: date badge + title badge (both same style) ──
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ✅ Calendar pill (date badge)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.white.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 11,
                    color: AppColors.white,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _getFormattedDate(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            // ✅ Title badge (matching style with date)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.white.withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
              child: Text(
                isAmharic ? 'የዛሬ እንቅስቃሴ' : "Today's Activity",
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.white,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // ── Row 2: big total + 4 stats (no dividers, equal-width columns) ──
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Total block
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  totalIncoming.toString(),
                  style: const TextStyle(
                    fontSize: 36,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isAmharic ? 'ጠቅላላ መልዕክቶች' : 'Total Messages',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.white.withValues(alpha: 0.65),
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),

            const SizedBox(width: 16),

            // ✅ 4 stat chips in equal-width Expanded columns (no dividers)
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: _StatChip(
                      icon: Icons.check_circle_rounded,
                      value: forwardedCount,
                      label: isAmharic ? 'ተላልፏ' : 'Fwd',
                      iconColor: AppColors.white,
                    ),
                  ),
                  Expanded(
                    child: _StatChip(
                      icon: Icons.hourglass_top_rounded,
                      value: pendingCount,
                      label: isAmharic ? 'ይጠበቃል' : 'Wait',
                      iconColor: AppColors.pending,
                    ),
                  ),
                  Expanded(
                    child: _StatChip(
                      icon: Icons.close_rounded,
                      value: failedCount,
                      label: isAmharic ? 'አልተላለፈም' : 'Failed',
                      iconColor: AppColors.error,
                    ),
                  ),
                  Expanded(
                    child: _StatChip(
                      icon: Icons.people_alt_rounded,
                      value: activeEmployeesCount,
                      label: isAmharic ? 'ሰራተኛ' : 'Staff',
                      iconColor: AppColors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Helper: Build the Insight card ──
  Widget _buildInsightCard({
    required bool isAmharic,
    required int changePercent,
  }) {
    final bool isUp = changePercent >= 0;
    final int pct = changePercent.abs();

    return GestureDetector(
      onTap: widget.onGoToMessages,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.greyLight),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // ── Trend icon — grey ─────────────────────────────────────────
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.greyBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                isUp ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                size: 22,
                color: AppColors.greyDark,
              ),
            ),
            const SizedBox(width: 14),

            // ── Text block ────────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Title
                  Text(
                    isAmharic ? 'የዛሬ የክፍያ መልዕክቶች' : "Today's payment messages",
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.greyDark,
                    ),
                  ),
                  const SizedBox(height: 5),
                  // Percent + "ጨምሯል/ቀንሷል" badge
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '${isUp ? '+' : '-'}$pct%',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.black,
                          height: 1.1,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.greyBackground,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.greyLight),
                        ),
                        child: Text(
                          isUp
                              ? (isAmharic ? 'ጨምሯል' : 'Increased')
                              : (isAmharic ? 'ቀንሷል' : 'Decreased'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.greyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isAmharic ? 'ከትናንት ጋር ሲነጻጸር' : 'Compared to yesterday',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyMedium,
                    ),
                  ),
                ],
              ),
            ),

            // ── Sparkline + blue chevron ──────────────────────────────────
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _buildSparkline(AppColors.greyMedium),
                const SizedBox(height: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.blue, // ✅ ቀስቷ ብቻ ሰማያዊ
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── Helper: Build sparkline ──
  Widget _buildSparkline(Color color) {
    return CustomPaint(
      size: const Size(52, 22),
      painter: _SparklinePainter(
        points: const [0.45, 0.38, 0.60, 0.50, 0.70, 0.62, 1.0],
        color: color,
      ),
    );
  }

  // ── Ethiopian calendar helper ──
  String _getFormattedDate() {
    final g = DateTime.now();
    final etMonthsAm = [
      'መስከረም',
      'ጥቅምት',
      'ህዳር',
      'ታህሳስ',
      'ጥር',
      'የካቲት',
      'መጋቢት',
      'ሚያዚያ',
      'ግንቦት',
      'ሰኔ',
      'ሐምሌ',
      'ነሐሴ',
      'ጳጉሜ',
    ];
    final etMonthsEn = [
      'Meskerm',
      'Tikimt',
      'Hidar',
      'Tahsas',
      'Tir',
      'Yekatit',
      'Megabit',
      'Miazia',
      'Ginbot',
      'Sene',
      'Hamle',
      'Nehase',
      'Pagume',
    ];
    final jdn = _toJDN(g.year, g.month, g.day);
    final etDate = _jdnToEthiopian(jdn);
    final mIdx = (etDate[1] - 1).clamp(0, 12);
    return widget.isAmharic
        ? '${etMonthsAm[mIdx]} ${etDate[2]}'
        : '${etMonthsEn[mIdx]} ${etDate[2]}';
  }

  int _toJDN(int y, int m, int d) {
    final a = (14 - m) ~/ 12;
    final yr = y + 4800 - a;
    final mo = m + 12 * a - 3;
    return d +
        (153 * mo + 2) ~/ 5 +
        365 * yr +
        yr ~/ 4 -
        yr ~/ 100 +
        yr ~/ 400 -
        32045;
  }

  List<int> _jdnToEthiopian(int jdn) {
    final r = (jdn - 1723856) % 1461;
    final n = r % 365 + 365 * (r ~/ 1460);
    final year = 4 * ((jdn - 1723856) ~/ 1461) + r ~/ 365 - r ~/ 1460;
    final month = n ~/ 30 + 1;
    final day = n % 30 + 1;
    return [year, month, day];
  }

  // ── Helper: internet pill is now in the header row above ──
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatChip — compact icon + number + label
// ─────────────────────────────────────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  final Color iconColor;

  const _StatChip({
    required this.icon,
    required this.value,
    required this.label,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: iconColor),
        const SizedBox(height: 3),
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.white,
            height: 1.0,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w500,
            color: AppColors.white.withValues(alpha: 0.60),
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SparklinePainter — simple sparkline painter
// ─────────────────────────────────────────────────────────────────────────────
class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;

  _SparklinePainter({required this.points, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.90)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final path = Path();
    final fillPath = Path();
    final step = size.width / (points.length - 1);

    Offset? prev;
    for (int i = 0; i < points.length; i++) {
      final x = i * step;
      final y = size.height - (points[i] * size.height * 0.85 + 1);
      final pt = Offset(x, y);

      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, size.height);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        // smooth bezier
        final cp1 = Offset(prev!.dx + step * 0.5, prev.dy);
        final cp2 = Offset(pt.dx - step * 0.5, pt.dy);
        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
        fillPath.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, pt.dx, pt.dy);
      }
      prev = pt;
    }

    fillPath.lineTo(prev!.dx, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    // dot at last visible point
    canvas.drawCircle(prev, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.color != color;
}
