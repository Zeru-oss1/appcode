import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/internet_connection_monitor.dart';
import 'widgets/employee_internet_pill.dart';
import '../auth_screens/role_selection_page.dart';
import '../services/firebase_service.dart';
import 'drawer/employee_drawer.dart';
import 'employee_connection/employee_connection_page.dart';
import 'employee_main_screen/employee_home_tab.dart';
import 'history/employee_history_page.dart';
import 'more/employee_more_page.dart';
import '../shared/more/help/shared_report_problem_sheet.dart';

class EmployeeMainScreen extends StatefulWidget {
  final String language;
  final String businessName;
  final String employeeName;
  final String employeePhone;

  const EmployeeMainScreen({
    super.key,
    required this.language,
    required this.businessName,
    required this.employeeName,
    required this.employeePhone,
  });

  @override
  State<EmployeeMainScreen> createState() => _EmployeeMainScreenState();
}

class _EmployeeMainScreenState extends State<EmployeeMainScreen>
    with WidgetsBindingObserver {
  late String _currentLanguage;
  int _selectedIndex = 0;
  bool _homeAttention = false;

  final _internetMonitor = InternetConnectionMonitor();

  // O60: from the accepted invitation; never placeholder names.
  late String _shopName;
  // Phone test 2026-11-07: with no known shop the bar said "Connected with
  // <placeholder>" until the check moved on — only say it once confirmed.
  bool _shopConfirmed = AppSession.businessName.isNotEmpty;
  String _ownerName = '';
  String _ownerPhone = '';
  bool _leaving = false;
  bool _noticeOpen = false;
  bool _checking = false;
  bool _checkAgain = false;
  DateTime? _lastCheck;

  @override
  void initState() {
    super.initState();
    _internetMonitor.start();
    _currentLanguage = widget.language;
    _shopName = widget.businessName;
    WidgetsBinding.instance.addObserver(this);
    AppSession.employeeScopeLost.addListener(_onEmployeeScopeLost);
    AppSession.ensureCachedEmployeeHistory();
    unawaited(_checkConnection());
  }

  @override
  void dispose() {
    _internetMonitor.dispose();
    WidgetsBinding.instance.removeObserver(this);
    AppSession.employeeScopeLost.removeListener(_onEmployeeScopeLost);
    super.dispose();
  }

  /// O131: the invitation listener (AppSession) saw this employee's
  /// invitation end → one server check now, so a removed employee is told at
  /// once and a pull-to-refresh need not ask the server every time.
  void _onEmployeeScopeLost() {
    if (!mounted) return;
    if (_checking) {
      // A check is running (its answer may be older than the signal).
      _checkAgain = true;
      return;
    }
    unawaited(_checkConnection());
  }

  /// O61: an app that stayed open (or in the background) while the owner
  /// removed this employee checks again when it comes back to the front.
  /// O131 (owner 2026-11-19: «አዲስ ነገር ከሌለ ባያነብስ»): only while the
  /// invitation listener is NOT attached. With it attached nothing is read
  /// on return — Firestore reconnects the listener and a removal that
  /// happened meanwhile arrives through [_onEmployeeScopeLost].
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (AppSession.employeeScopeIsLive) return;
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last).inSeconds < 30) return;
    unawaited(_checkConnection());
  }

  /// Owner 2026-11-08: a removed employee is told on pull-to-refresh or when
  /// the server refuses a request too (was: only on open / return to the
  /// app). At most one check per 10 s (1–2 server reads each).
  /// O131 (owner 2026-11-19): the Home calls this on a pull only while the
  /// invitation listener is NOT attached; with it attached a removal is
  /// told by [_onEmployeeScopeLost] at once, without a read per pull.
  void _checkConnectionOnUserAction() {
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last).inSeconds < 10) return;
    unawaited(_checkConnection());
  }

  /// O60: one server check on open. Removed by the owner → notice + role
  /// selection. Offline / failure → nothing changes (rules still deny any
  /// request without an accepted invitation).
  Future<void> _checkConnection() async {
    if (_checking || _noticeOpen) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final generation = AppSession.scopeGeneration;
    _checking = true;
    // The dashboard, Home and History share the same scoped invitation check.
    EmployeeConnectionCheck? result;
    try {
      result = await AppSession.checkEmployeeConnection(uid);
    } catch (e) {
      debugPrint('[EmployeeMainScreen] connection check failed: ${e.runtimeType}');
    } finally {
      _checking = false;
    }
    _lastCheck = DateTime.now();
    debugPrint('[EmployeeMainScreen] connection check: ${result?.state.name}');
    // O131: an "invitation ended" signal came while this check was running.
    if (_checkAgain) {
      _checkAgain = false;
      if (mounted) unawaited(Future<void>(() => _checkConnection()));
      return; // A lost-scope signal invalidated the previous answer.
    }
    if (!mounted || result == null) return;
    // Non-nullable copy: safe to use inside the setState closure below.
    final EmployeeConnectionCheck check = result;
    if (uid != FirebaseAuth.instance.currentUser?.uid ||
        uid != AppSession.authUid || generation != AppSession.scopeGeneration ||
        AppSession.signedOutOnDevice) return;
    switch (check.state) {
      case EmployeeConnectionState.connected:
        setState(() {
          _shopConfirmed = true;
          if (check.ownerBusinessName.isNotEmpty) {
            _shopName = check.ownerBusinessName;
          }
          _ownerName = check.ownerName;
          _ownerPhone = check.ownerPhoneNumber;
        });
        // Self-heal: an empty local shop name sends the next cold start to
        // EmployeeConnectionPage.
        if (AppSession.businessName.isEmpty) {
          AppSession.businessName = check.shopLabel;
          try {
            await AppSession.save();
          } catch (e) {
            debugPrint(
              '[EmployeeMainScreen] shop name save failed: ${e.runtimeType}',
            );
          }
        }
      case EmployeeConnectionState.removed:
        await _showRemovedNotice(uid);
      case EmployeeConnectionState.notConnected:
        // Never connected (e.g. let through offline at startup): wait for
        // an invitation instead of showing the dashboard.
        if (!mounted || _leaving || _noticeOpen) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => EmployeeConnectionPage(
              language: _currentLanguage,
              employeeName: AppSession.fullName.isNotEmpty
                  ? AppSession.fullName
                  : widget.employeeName,
              employeePhone: AppSession.phoneNumber.isNotEmpty
                  ? AppSession.phoneNumber
                  : widget.employeePhone,
            ),
          ),
          (route) => false,
        );
    }
  }

  Future<void> _showRemovedNotice(String uid) async {
    if (_noticeOpen) return;
    _noticeOpen = true;
    final isAmharic = _currentLanguage == 'አማርኛ';
    // O70: the flag must reset even if the dialog throws, or the notice
    // never shows again this session.
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              backgroundColor: AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Text(
                isAmharic
                    ? 'ከንግዱ ጋር ያለዎት ግንኙነት ተቋርጧል'
                    : 'Your connection to the business has ended',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              content: Text(
                isAmharic
                    ? 'የንግዱ ባለቤት ከሰራተኞች ዝርዝር አስወግደዎታል። እንደገና ለመስራት ባለቤቱ አዲስ ግብዣ እንዲልክልዎ ይጠይቁ።'
                    : 'The business owner has removed you from the team. To work again, ask the owner to send you a new invitation.',
                style: const TextStyle(fontSize: 14, height: 1.45),
              ),
              actions: [
                ElevatedButton(
                  key: const ValueKey('removed_notice_ok'),
                  onPressed: _leaving
                      ? null
                      : () async {
                          setDialogState(() => _leaving = true);
                          final left = await _leaveRemovedBusiness(uid);
                          if (!left && ctx.mounted) {
                            setDialogState(() => _leaving = false);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
                  ),
                  child: Text(isAmharic ? 'እሺ' : 'OK'),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      debugPrint(
        '[EmployeeMainScreen] removed notice failed: ${e.runtimeType}',
      );
    } finally {
      _noticeOpen = false;
    }
  }

  /// Firestore first (role → pending); local session only after it succeeds.
  Future<bool> _leaveRemovedBusiness(String uid) async {
    final isAmharic = _currentLanguage == 'አማርኛ';
    final ok = await FirebaseService.leaveRemovedBusiness(uid);
    if (!mounted) return false;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'አልተሳካም። ኢንተርኔት አረጋግጠው እሺን እንደገና ይጫኑ።'
                : 'Failed. Check the internet and tap OK again.',
          ),
        ),
      );
      return false;
    }
    await AppSession.leaveRemovedBusiness();
    if (!mounted) return true;
    // Owner 2026-11-07: a removed employee has no role: choose again now.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => RoleSelectionPage(
          language: _currentLanguage,
          fullName: AppSession.fullName.isNotEmpty
              ? AppSession.fullName
              : widget.employeeName,
          phoneNumber: AppSession.phoneNumber.isNotEmpty
              ? AppSession.phoneNumber
              : widget.employeePhone,
        ),
      ),
      (route) => false,
    );
    return true;
  }

  Future<bool> _onWillPop() async {
    bool isAmharic = _currentLanguage == 'አማርኛ';
    return (await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            title: Text(
              isAmharic ? 'ከአፕሊኬሽኑ መውጣት ይፈልጋሉ?' : 'Exit the Application?',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isAmharic ? 'አይ' : 'No',
                  style: const TextStyle(color: Colors.grey, fontSize: 16),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(
                  isAmharic ? 'አዎ' : 'Yes',
                  style: const TextStyle(
                    color: Colors.red,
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

  @override
  Widget build(BuildContext context) {
    bool isAmharic = _currentLanguage == 'አማርኛ';

    final pages = [
      EmployeeHomeTab(
        employeeName: widget.employeeName,
        employeePhone: widget.employeePhone,
        isAmharic: isAmharic,
        onNavigateToHistory: () => setState(() => _selectedIndex = 1),
        isActive: _selectedIndex == 0,
        onAttentionChanged: (v) {
          if (mounted && v != _homeAttention) setState(() => _homeAttention = v);
        },
        onRequestShow: () {
          if (mounted) setState(() => _selectedIndex = 0);
        },
        onConnectionCheck: _checkConnectionOnUserAction,
      ),
      EmployeeHistoryScreen(isAmharic: isAmharic, isActive: _selectedIndex == 1),
      EmployeeMorePage(
        internetMonitor: _internetMonitor,
        isAmharic: isAmharic,
        currentLanguage: _currentLanguage,
        onLanguageChanged: (lang) => setState(() => _currentLanguage = lang),
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.white,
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
        appBar: _selectedIndex == 0
            ? AppBar(
                backgroundColor: AppColors.blue,
                elevation: 0,
                leading: Builder(
                  builder: (context) => Padding(
                    padding: const EdgeInsets.all(10.0),
                    child: GestureDetector(
                      onTap: () => Scaffold.of(context).openDrawer(),
                      child: const CircleAvatar(
                        backgroundColor: Colors.white,
                        child: Icon(
                          Icons.badge,
                          color: AppColors.blue,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
                title: Text(
                  _shopName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontSize: 18,
                  ),
                ),
                actions: [
                  EmployeeInternetPill(
                    monitor: _internetMonitor,
                    isAmharic: isAmharic,
                  ),
                ],
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(30),
                  child: Container(
                    width: double.infinity,
                    color: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle,
                          color: AppColors.blue,
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          !_shopConfirmed
                              ? (isAmharic ? 'በማረጋገጥ ላይ...' : 'Checking...')
                              : (isAmharic
                                    ? 'ከ$_shopName ጋር ተገናኝቷል'
                                    : 'Connected with $_shopName'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : null,
        drawer: EmployeeDrawer(
          fullName: widget.employeeName,
          phoneNumber: widget.employeePhone,
          shopName: _shopName,
          ownerName: _ownerName.isNotEmpty ? _ownerName : '—',
          ownerPhone: _ownerPhone.isNotEmpty ? _ownerPhone : '—',
          onNavigateToMore: () => setState(() => _selectedIndex = 2),
          isAmharic: isAmharic,
          onResync: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isAmharic ? 'መረጃ እየታደሰ ነው...' : 'Resyncing data...',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
        ),
        // Owner 2026-11-01 (§7l): tabs stay alive — switching never restarts
        // the requests (numbers, failed/cancelling cards, listener).
        body: IndexedStack(index: _selectedIndex, children: pages),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: (i) => setState(() => _selectedIndex = i),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppColors.blue,
          unselectedItemColor: AppColors.greyMedium,
          selectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
          items: [
            BottomNavigationBarItem(
              // A payment waits for verification on Home (shown elsewhere).
              icon: Badge(
                isLabelVisible: _homeAttention && _selectedIndex != 0,
                backgroundColor: Colors.orange.shade800,
                child: const Icon(Icons.home_filled),
              ),
              label: isAmharic ? 'ዋና ገፅ' : 'Home',
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.history),
              label: isAmharic ? 'ታሪክ' : 'History',
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.more_horiz),
              label: isAmharic ? 'ተጨማሪ' : 'More',
            ),
          ],
        ),
      ),
    );
  }
}
