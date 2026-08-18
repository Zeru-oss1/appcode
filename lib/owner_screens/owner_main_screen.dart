import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/firebase_service.dart';
import '../services/payment_limit_service.dart';
import 'today_payments_page.dart';
import 'manage_employees_page.dart';
import 'payment_premium_page.dart';
import 'notifications_log_page.dart';
import 'owner_more_page.dart';
import 'widgets/owner_drawer.dart';
import 'widgets/premium/upgrade_bottom_sheet.dart';
import '../shared/more/help/shared_report_problem_sheet.dart';

class OwnerMainScreen extends StatefulWidget {
  final String language;
  final String businessName;
  final String ownerName;

  const OwnerMainScreen({
    super.key,
    required this.language,
    this.businessName = 'የቢዝነስ አካውንት',
    this.ownerName = 'ባለቤት',
  });

  @override
  State<OwnerMainScreen> createState() => _OwnerMainScreenState();
}

class _OwnerMainScreenState extends State<OwnerMainScreen> {
  int _selectedIndex = 0;
  late String _currentLanguage;

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color pageBgColor = AppColors.greyBackground;

  final int _announcementCount = 2;

  // ✅ GlobalKey for Scaffold to properly open drawer
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // ── PaymentLimitService ─────────────────────────────────────
  final _limitService = PaymentLimitService();
  StreamSubscription<bool>? _premiumSub;
  bool _isPremium = false;

  // ── Real employees from Firebase (replaced mock data) ─────────
  List<Map<String, dynamic>> _employees = [];
  StreamSubscription<QuerySnapshot>? _connectionsSubscription;

  @override
  void initState() {
    super.initState();
    _currentLanguage = AppSession.language.isNotEmpty
        ? AppSession.language
        : widget.language;

    // ── PaymentLimitService ─────────────────────────────────────
    // Re-sync premium state on every screen init
    PaymentLimitService().debugSetPremium(AppSession.isPremium);
    _isPremium = _limitService.isPremium;
    _premiumSub = _limitService.isPremiumStream.listen((val) {
      if (mounted) setState(() => _isPremium = val);
    });

    // ── Load real employees from Firebase ───────────────────────
    _loadConnectedEmployees();
  }

  /// ✅ NEW: Load connected employees from Firestore in real-time
  void _loadConnectedEmployees() {
    final currentUid = FirebaseService.currentUserId;
    if (currentUid == null) {
      print('❌ Cannot load employees: No user logged in');
      setState(() {
        _employees = [];
      });
      return;
    }

    print('🔄 Loading employees for owner: $currentUid');

    // Listen to real-time connection updates
    _connectionsSubscription = FirebaseFirestore.instance
        .collection('connections')
        .where('ownerUid', isEqualTo: currentUid)
        .snapshots()
        .listen(
          (snapshot) async {
            print('📡 Received ${snapshot.docs.length} connections');

            final List<Map<String, dynamic>> loadedEmployees = [];

            for (var connectionDoc in snapshot.docs) {
              final data = connectionDoc.data();
              final employeeUid = data['employeeUid'] as String?;
              final status = data['status'] as String?;
              final employeePhone = data['employeePhoneNumber'] as String?;

              // ✅ FIX: Handle pending connections which don't have an employeeUid yet
              if (status == 'pending') {
                loadedEmployees.add({
                  'id': connectionDoc.id, // Use connectionId as temporary ID
                  'name': '', // Will fall back to 'ስም በመጠበቅ ላይ' in UI
                  'phone': employeePhone ?? 'N/A',
                  'role': null,
                  'isPending': true,
                  'isOnline': false,
                  'isPaused': false,
                  'permissionType': 'all',
                  'allowedBanks': ['ቴሌብር', 'CBE'],
                  'workStartHour': 8,
                  'workStartMinute': 0,
                  'workEndHour': 17,
                  'workEndMinute': 0,
                  'todayMessageCount': 0,
                  'status': status,
                  'connectionId': connectionDoc.id,
                });
                print('✅ Loaded pending employee: $employeePhone');
                continue;
              }

              if (employeeUid == null) continue;

              // ✅ FIX: Use data from the connection document instead of fetching from 'users' collection.
              // Firestore rules prevent owners from reading employee user profiles directly.
              final employeeName = data['employeeName'] as String?;
              final fullName = employeeName ?? 'Unknown';
              final phoneNumber = employeePhone ?? 'N/A';

              // Build employee map
              loadedEmployees.add({
                'id': employeeUid,
                'name': fullName,
                'phone': phoneNumber,
                'role':
                    data['role']
                        as String?, // Don't hardcode 'ካሽዬር', let it be null if not set
                'isPending': false, // Since status is not pending
                'isOnline': false, // TODO: Add online status tracking
                'isPaused': false, // TODO: Add pause functionality
                'permissionType': 'all', // TODO: Load from settings
                'allowedBanks': ['ቴሌብር', 'CBE'], // TODO: Load from settings
                'workStartHour': 8, // TODO: Load from settings
                'workStartMinute': 0,
                'workEndHour': 17,
                'workEndMinute': 0,
                'todayMessageCount': 0, // TODO: Count from messages collection
                'status': status,
                'connectionId': connectionDoc.id,
              });

              print('✅ Loaded employee: $fullName ($status)');
            }

            if (mounted) {
              setState(() {
                _employees = loadedEmployees;
              });
            }

            print('✅ Total employees loaded: ${loadedEmployees.length}');
          },
          onError: (error) {
            print('❌ Error listening to connections: $error');
          },
        );
  }

  @override
  void dispose() {
    _premiumSub?.cancel();
    _connectionsSubscription?.cancel(); // ✅ Clean up stream
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openPremiumFlow(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentPremiumPage(
          isAmharic: _currentLanguage == 'አማርኛ',
          onFinished: () {
            Navigator.of(context).pop();
            _onItemTapped(0);
          },
        ),
      ),
    );
  }

  void _showUpgradeTeaser(BuildContext context) {
    showUpgradeBottomSheet(
      context: context,
      isAmharic: _currentLanguage == 'አማርኛ',
      onSeePlans: () => _openPremiumFlow(context),
    );
  }

  Future<bool> _onWillPop() async {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    return (await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            title: Text(
              isAmharic ? 'ከአፕሊኬሽኑ መውጣት ይፈልጋሉ?' : 'Exit the Application?',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.black,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isAmharic ? 'አይ' : 'No',
                  style: const TextStyle(
                    color: AppColors.greyDark,
                    fontSize: 16,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  isAmharic ? 'አዎ' : 'Yes',
                  style: const TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
        )) ??
        false;
  }

  void _showReportSheet(bool isAmharic) {
    showReportProblemSheet(context, isAmharic: isAmharic);
  }

  // No longer used - AppBar is built directly in TodayPaymentsPage
  // Kept for reference in case other tabs need it
  PreferredSizeWidget _buildHomeAppBar(BuildContext context, bool isAmharic) {
    // TODO: Replace with Firebase Auth / Firestore.
    final displayName = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : widget.ownerName;
    final initials = displayName.isNotEmpty
        ? displayName[0].toUpperCase()
        : '?';
    return PreferredSize(
      preferredSize: const Size.fromHeight(72),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(
            bottom: BorderSide(color: AppColors.greyDark, width: 0.5),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
            child: Row(
              children: [
                // Avatar
                Builder(
                  builder: (ctx) => GestureDetector(
                    onTap: () => Scaffold.of(ctx).openDrawer(),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.blue.withValues(alpha: 0.10),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initials,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Shop name
                Expanded(
                  child: Text(
                    // TODO: Replace with Firebase Auth / Firestore.
                    AppSession.businessName.isNotEmpty
                        ? AppSession.businessName
                        : widget.businessName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                      fontSize: 17,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Notification bell
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.greyBackground,
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => _showAppAnnouncements(context),
                        icon: const Icon(
                          Icons.notifications_none_rounded,
                          color: AppColors.black,
                          size: 22,
                        ),
                      ),
                    ),
                    if (_announcementCount > 0)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 17,
                          height: 17,
                          decoration: const BoxDecoration(
                            color: AppColors.error,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$_announcementCount',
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
                const SizedBox(width: 8),
                // Premium badge — ሁኔታ ላይ ተመስርቶ ይቀያየራል
                GestureDetector(
                  onTap: () => _showUpgradeTeaser(context),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: EdgeInsets.symmetric(
                      horizontal: _isPremium ? 8 : 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.premium,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: _isPremium
                        // ── ፕሪሚየም: ★ icon ብቻ ──
                        ? const Icon(
                            Icons.star_rounded,
                            color: AppColors.white,
                            size: 16,
                          )
                        // ── ነፃ: icon + "ያሳድጉ" ──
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
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navIcon(IconData icon, int index) {
    bool isSelected = _selectedIndex == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isSelected
            ? primaryColor.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(icon, size: isSelected ? 25 : 23),
    );
  }

  void _showAppAnnouncements(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _AnnouncementsPage(
          isAmharic: isAmharic,
          announcementTileBuilder: _announcementTile,
        ),
      ),
    );
  }

  Widget _announcementTile({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: pageBgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: primaryColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.greyDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';

    // TODO: Replace with Firebase Auth / Firestore.
    final displayOwnerName = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : widget.ownerName;
    final displayBusinessName = AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : widget.businessName;

    // Pass the exact same _employees instance to both pages — no copies.
    final List<Widget> pages = [
      TodayPaymentsPage(
        isAmharic: isAmharic,
        employees: _employees,
        onGoToEmployees: () => _onItemTapped(1),
        onGoToPremium: () => _openPremiumFlow(context),
        onGoToMessages: () => _onItemTapped(2),
        businessName: displayBusinessName,
        ownerName: displayOwnerName,
        isPremium: _isPremium,
        announcementCount: _announcementCount,
        onShowAnnouncements: () => _showAppAnnouncements(context),
        onShowUpgradeTeaser: () => _showUpgradeTeaser(context),
        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      ManageEmployeesPage(
        isAmharic: isAmharic,
        businessName: displayBusinessName,
        employees: _employees,
        onGoToPremium: () => _openPremiumFlow(context),
        onGoToMessages: () => _onItemTapped(2),
      ),
      NotificationsLogPage(isAmharic: isAmharic),
      OwnerMorePage(
        isAmharic: isAmharic,
        businessName: displayBusinessName,
        ownerName: displayOwnerName,
        currentLanguage: _currentLanguage,
        onLanguageChanged: (lang) {
          // TODO: Replace with Firebase Auth / Firestore.
          AppSession.language = lang;
          AppSession.save();
          setState(() => _currentLanguage = lang);
        },
        onGoToHome: () => _onItemTapped(0),
        onGoToPremium: () => _openPremiumFlow(context),
      ),
    ];

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Stack(
        children: [
          Scaffold(
            key: _scaffoldKey,
            backgroundColor: pageBgColor,
            // ✅ Disable drawer swipe gesture to prevent white edge affordance
            drawerEnableOpenDragGesture: false,
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            floatingActionButton: _selectedIndex == 0
                ? FloatingActionButton.extended(
                    onPressed: () => _showReportSheet(isAmharic),
                    backgroundColor: AppColors.white,
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                      side: BorderSide(color: AppColors.greyLight, width: 1.5),
                    ),
                    icon: const Icon(
                      Icons.flag_outlined,
                      color: AppColors.greyDark,
                      size: 18,
                    ),
                    label: Text(
                      isAmharic ? 'ችግሮችን ያሳውቁን' : 'Report a Problem',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greyDark,
                      ),
                    ),
                  )
                : null,
            appBar: _selectedIndex != 0
                ? AppBar(
                    backgroundColor: AppColors.white,
                    elevation: 1,
                    shadowColor: AppColors.black.withValues(alpha: 0.08),
                    centerTitle: true,
                    automaticallyImplyLeading: false,
                    iconTheme: const IconThemeData(color: primaryColor),
                    title: Text(
                      _selectedIndex == 1
                          ? (isAmharic ? 'ሰራተኞች ማስተዳደሪያ' : 'Manage Employees')
                          : (_selectedIndex == 2
                                ? (isAmharic
                                      ? 'የክፍያ መልዕክቶች'
                                      : 'Payment Messages')
                                : (isAmharic ? 'ተጨማሪ' : 'More')),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: primaryColor,
                        fontSize: 19,
                      ),
                    ),
                  )
                : null,

            drawer: _selectedIndex == 0
                ? buildOwnerDrawer(
                    context: context,
                    isAmharic: isAmharic,
                    ownerName: displayOwnerName,
                    businessName: displayBusinessName,
                    isPremium: _isPremium,
                    onLogout:
                        () {}, // actual logout is handled inside the drawer tile
                    onGoToPremium: () => _showUpgradeTeaser(context),
                  )
                : null,

            body: pages[_selectedIndex],

            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: AppColors.white,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: BottomNavigationBar(
                currentIndex: _selectedIndex,
                onTap: _onItemTapped,
                type: BottomNavigationBarType.fixed,
                backgroundColor: AppColors.white,
                selectedItemColor: primaryColor,
                unselectedItemColor: AppColors.greyMedium,
                selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.normal,
                  fontSize: 11,
                ),
                elevation: 0,
                items: [
                  BottomNavigationBarItem(
                    icon: _navIcon(Icons.home_filled, 0),
                    label: isAmharic ? 'ዋና ገፅ' : 'Home',
                  ),
                  BottomNavigationBarItem(
                    icon: _navIcon(Icons.people_alt_rounded, 1),
                    label: isAmharic ? 'ሰራተኞች' : 'Employees',
                  ),
                  BottomNavigationBarItem(
                    icon: _navIcon(Icons.chat_bubble_rounded, 2),
                    label: isAmharic ? 'መልዕክቶች' : 'Messages',
                  ),
                  BottomNavigationBarItem(
                    icon: _navIcon(Icons.grid_view_rounded, 3),
                    label: isAmharic ? 'ተጨማሪ' : 'More',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Announcements full page
// ─────────────────────────────────────────────────────────────────────────────
class _AnnouncementsPage extends StatelessWidget {
  final bool isAmharic;
  final Widget Function({
    required IconData icon,
    required String title,
    required String subtitle,
  })
  announcementTileBuilder;

  const _AnnouncementsPage({
    required this.isAmharic,
    required this.announcementTileBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.black,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          isAmharic ? 'የአፑ ማሳወቂያዎች' : 'App Announcements',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 17,
            color: AppColors.black,
          ),
        ),
        centerTitle: true,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.greyLight),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          announcementTileBuilder(
            icon: Icons.rocket_launch_outlined,
            title: isAmharic ? 'PayBirr ተሻሽሏል!' : 'PayBirr has been updated!',
            subtitle: isAmharic
                ? 'አዲስ ገፅታዎችን ይመልከቱ'
                : 'Check out the new features',
          ),
          announcementTileBuilder(
            icon: Icons.campaign_outlined,
            title: isAmharic ? 'እንኳን ደህና መጡ' : 'Welcome to PayBirr',
            subtitle: isAmharic
                ? 'የክፍያ ማሳወቂያዎን ማስተዳደር ጀምረዋል'
                : "You've started managing your payment notifications",
          ),
        ],
      ),
    );
  }
}
