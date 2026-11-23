import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/owner_local_ledger_service.dart';
import '../services/firebase_service.dart';
import '../models/entitlements.dart';
import '../services/entitlements_service.dart';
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

class _OwnerMainScreenState extends State<OwnerMainScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  // §7u: a tab is built the first time it is opened, then kept (scroll, filter and
  // loaded rows survive tab switches; nothing is rebuilt or re-read).
  final Set<int> _openedTabs = {0};
  late String _currentLanguage;

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color pageBgColor = AppColors.greyBackground;

  // No real announcements source yet: no red number on the bell (§7w).
  final int _announcementCount = 0;

  // ✅ GlobalKey for Scaffold to properly open drawer
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // ── EntitlementsService ─────────────────────────────────────
  final _entitlementsService = EntitlementsService();
  StreamSubscription<Entitlements>? _premiumSub;
  StreamSubscription<User?>? _premiumAuthSub;
  late final int _premiumSessionGeneration;
  late final String _premiumSessionUid;
  bool _isPremium = false;
  bool _planChecking = true;

  // ── Real employees from Firebase (replaced mock data) ─────────
  List<Map<String, dynamic>> _employees = [];
  StreamSubscription<QuerySnapshot>? _connectionsSubscription;
  // O66: false until the first server-confirmed (or non-empty) list.
  bool _employeesLoaded = false;
  // O66: listener error, or no server answer in time (offline). Add stays
  // blocked; the page offers pull-to-refresh.
  bool _employeesFailed = false;
  Timer? _employeesLoadTimer;
  static const Duration _employeesLoadTimeout = Duration(seconds: 12);

  @override
  void initState() {
    super.initState();
    _currentLanguage = AppSession.language.isNotEmpty
        ? AppSession.language
        : widget.language;

    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    WidgetsBinding.instance.addObserver(this);
    // Owner 2026-11-06: mark this number so it cannot be invited as an
    // employee (one write per install; no-op afterwards).
    unawaited(FirebaseService.ensureOwnerPhoneEntry());
    try {
      AppSession.ensureOwnerPlanListening();
      _refreshPremium(rebuild: false);
      // Never trust a queued payload: re-read the latest business-scoped value.
      // Keep listening while same-session business recovery is pending.
      _premiumSub = _entitlementsService.stream.listen(
        (_) => _refreshPremium(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[OwnerMainScreen] entitlements error: ${error.runtimeType}');
          _applyPremium(Entitlements.free);
        },
      );
      _premiumAuthSub = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _refreshPremium(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[OwnerMainScreen] auth error: ${error.runtimeType}');
          _applyPremium(Entitlements.free);
        },
      );
    } catch (e) {
      debugPrint('[OwnerMainScreen] premium init failed: ${e.runtimeType}');
      _applyPremium(Entitlements.free, rebuild: false);
    }
    // §7t: employee names from the phone cache at once (data off / slow load).
    unawaited(OwnerLocalLedgerService.loadEmployeeCache(AppSession.businessId));
    // ── Load real employees from Firebase ───────────────────────
    _loadConnectedEmployees();
  }

  /// O66: restart the listener (pull-to-refresh after a failed load).
  void _reloadEmployees() {
    _connectionsSubscription?.cancel();
    _connectionsSubscription = null;
    setState(() {
      _employeesLoaded = false;
      _employeesFailed = false;
    });
    _loadConnectedEmployees();
  }

  /// ✅ NEW: Load connected employees from Firestore in real-time
  void _loadConnectedEmployees() {
    final currentUid = FirebaseService.currentUserId;
    if (currentUid == null) {
      print('❌ Cannot load employees: No user logged in');
      setState(() {
        _employees = [];
        _employeesLoaded = true;
      });
      return;
    }

    print('🔄 Loading employees');
    _employeesLoadTimer?.cancel();
    _employeesLoadTimer = Timer(_employeesLoadTimeout, () {
      if (mounted && !_employeesLoaded) {
        setState(() => _employeesFailed = true);
      }
    });

    // Listen to real-time connection updates
    _connectionsSubscription = FirebaseFirestore.instance
        .collection('connections')
        .where('ownerUid', isEqualTo: currentUid)
        // R4: only rows this screen shows (others were skipped below anyway);
        // bounded so years of cancelled/removed rows cost no extra reads.
        .where('status', whereIn: ['pending', 'accepted'])
        .limit(FirebaseService.activeConnectionListLimit)
        // O66: metadata events tell when the cache was confirmed by the server.
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) async {
            // An empty cache is not "no employees": wait for the server.
            if (!_employeesLoaded &&
                snapshot.metadata.isFromCache &&
                snapshot.docs.isEmpty) {
              return;
            }
            print('📡 Received ${snapshot.docs.length} connections');

            final List<Map<String, dynamic>> loadedEmployees = [];
            final usedSlots = <int>{};
            final legacyConnectionIds = <String>[];
            var legacyBusinessId = '';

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
                  'todayMessageCount': 0,
                  'status': status,
                  'connectionId': connectionDoc.id,
                });
                print('✅ Loaded pending employee');
                continue;
              }

              // O60: removed / rejected / cancelled are not employees.
              if (status != 'accepted' || employeeUid == null) continue;
              if (employeePhone != null && !snapshot.metadata.isFromCache) {
                unawaited(
                  FirebaseService.ensureEmployeePhoneEntryAsOwner(
                    connectionId: connectionDoc.id,
                    employeePhone: employeePhone,
                  ),
                );
              }
              final slot = data['employeeSlot'];
              if (slot is int) {
                usedSlots.add(slot);
              } else if (data['ownerBusinessId'] is String) {
                legacyConnectionIds.add(connectionDoc.id);
                legacyBusinessId = data['ownerBusinessId'] as String;
              }

              // ✅ FIX: Use data from the connection document instead of fetching from 'users' collection.
              // Firestore rules prevent owners from reading employee user profiles directly.
              final employeeName = (data['employeeDisplayName'] ??
                  data['employeeName']) as String?;
              final fullName = employeeName ?? 'Unknown';
              final phoneNumber = employeePhone ?? 'N/A';

              // Build employee map
              loadedEmployees.add({
                'id': employeeUid,
                'name': fullName,
                for (final key in const [
                  'workStartHour', 'workStartMinute', 'workEndHour', 'workEndMinute',
                ])
                  if (data[key] is int) key: data[key],
                'phone': phoneNumber,
                'role':
                    data['role']
                        as String?, // Don't hardcode 'ካሽዬር', let it be null if not set
                'isPending': false, // Since status is not pending
                'isOnline': false, // TODO: Add online status tracking
                'isPaused': data['isPaused'] == true,
                'permissionType': 'all', // TODO: Load from settings
                'allowedBanks': _readAllowedBanks(data['allowedBanks']),
                'todayMessageCount': 0, // TODO: Count from messages collection
                'status': status,
                'connectionId': connectionDoc.id,
              });

              print('✅ Loaded employee ($status)');
            }

            // Only from a server answer: a partial cache could hide a slot.
            if (legacyConnectionIds.isNotEmpty &&
                !snapshot.metadata.isFromCache) {
              unawaited(
                FirebaseService.ensureLegacyEmployeeSlotsAsOwner(
                  businessId: legacyBusinessId,
                  legacyConnectionIds: legacyConnectionIds,
                  usedSlots: usedSlots,
                ),
              );
            }

            if (mounted) {
              _employeesLoadTimer?.cancel();
              setState(() {
                _employees = loadedEmployees;
                _employeesLoaded = true;
                _employeesFailed = false;
              });
              // §7t: names on payment cards + "connect your employee" hint.
              unawaited(
                OwnerLocalLedgerService.setEmployees(
                  AppSession.businessId,
                  loadedEmployees,
                ),
              );
            }

            print('✅ Total employees loaded: ${loadedEmployees.length}');
          },
          onError: (Object error) {
            print('❌ Error listening to connections: ${error.runtimeType}');
            _employeesLoadTimer?.cancel();
            // Unknown list ≠ empty list: keep Add blocked.
            if (mounted && !_employeesLoaded) {
              setState(() => _employeesFailed = true);
            }
          },
        );
  }

  // A surviving route must never adopt a different account/session's grant.
  bool get _hasCurrentPremiumSession =>
      _premiumSessionUid.isNotEmpty &&
      _premiumSessionGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'owner' &&
      AppSession.authUid == _premiumSessionUid &&
      FirebaseAuth.instance.currentUser?.uid == _premiumSessionUid;

  void _refreshPremium({bool rebuild = true}) {
    if (!mounted) return;
    try {
      final value = _hasCurrentPremiumSession
          ? AppSession.ownerPlanView.plan
          : Entitlements.free;
      _applyPremium(value,
          checking: !_hasCurrentPremiumSession || AppSession.ownerPlanChecking,
          rebuild: rebuild);
    } catch (e) {
      debugPrint('[OwnerMainScreen] premium refresh failed: ${e.runtimeType}');
      _applyPremium(Entitlements.free, rebuild: rebuild);
    }
  }

  void _applyPremium(Entitlements value, {bool checking = true, bool rebuild = true}) {
    if (!mounted) return;
    void update() {
      _isPremium = value.isPremium;
      _planChecking = checking;
    }
    if (rebuild && (_isPremium != value.isPremium || _planChecking != checking)) {
      setState(update);
    } else {
      update();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPremium();
  }

  List<String> _readAllowedBanks(Object? raw) {
    if (raw is List) {
      final parsed = [
        for (final item in raw)
          if (item is String && item.isNotEmpty) item,
      ];
      if (parsed.isNotEmpty) return parsed;
    }
    return ['ቴሌብር', 'CBE'];
  }

  Future<void> _cancelPremiumSubscription(
    StreamSubscription<dynamic>? subscription,
  ) async {
    try {
      await subscription?.cancel();
    } catch (e) {
      debugPrint('[OwnerMainScreen] premium cancel failed: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cancelPremiumSubscription(_premiumAuthSub));
    unawaited(_cancelPremiumSubscription(_premiumSub));
    _connectionsSubscription?.cancel(); // ✅ Clean up stream
    _employeesLoadTimer?.cancel();
    super.dispose();
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
      _openedTabs.add(index);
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

  Widget _navIcon(IconData icon, int index) {
    bool isSelected = _selectedIndex == index;
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 300),
      tween: Tween(begin: 0.0, end: isSelected ? 1.0 : 0.0),
      builder: (context, value, child) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: 12 + (6 * value),
            vertical: 6,
          ),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [
                      primaryColor.withValues(alpha: 0.15),
                      primaryColor.withValues(alpha: 0.08),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Transform.scale(
            scale: 0.95 + (0.05 * value),
            child: Icon(
              icon,
              size: 23 + (2 * value),
              color: isSelected ? primaryColor : AppColors.greyMedium,
            ),
          ),
        );
      },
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
        isLoading: !_employeesLoaded,
        loadFailed: _employeesFailed,
        onRetryLoad: _reloadEmployees,
        onGoToPremium: () => _openPremiumFlow(context),
        onGoToMessages: () => _onItemTapped(2),
      ),
      NotificationsLogPage(
        isAmharic: isAmharic,
        isActive: _selectedIndex == 2,
        onGoToEmployees: () => _onItemTapped(1),
      ),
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
                    planChecking: _planChecking,
                    onLogout:
                        () {}, // actual logout is handled inside the drawer tile
                    onGoToPremium: () => _showUpgradeTeaser(context),
                  )
                : null,

            body: IndexedStack(
              index: _selectedIndex,
              children: [
                for (int i = 0; i < pages.length; i++)
                  _openedTabs.contains(i) ? pages[i] : const SizedBox.shrink(),
              ],
            ),

            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: AppColors.white,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.blue.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                    spreadRadius: 0,
                  ),
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                    spreadRadius: 0,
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
