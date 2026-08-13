import 'package:flutter/material.dart';

import '../employee_main_screen.dart';
import '../../services/app_session.dart';
import 'connection_top_bar.dart';
import 'waiting_invitation_view.dart';
import 'invitation_found_view.dart';
import 'notification_permission_view.dart';
import '../widgets/employee_connection/connection_success_view.dart';

// ***** Employee Handshake / Connection Screen *****
// Firebase ገና ስላልተገናኘ ሁሉም State-ዎች በ Mock Data ይሰራሉ
// States: Waiting -> Offline / Expired -> Invitation Found -> Connecting ->
//         Notification Permission -> Success

enum _ScreenState {
  waiting,
  offline,
  expired,
  invitationFound,
  connecting,
  permission,
  success,
}

class EmployeeConnectionPage extends StatefulWidget {
  final String language;
  final String employeeName;
  final String employeePhone;

  const EmployeeConnectionPage({
    super.key,
    required this.language,
    required this.employeeName,
    required this.employeePhone,
  });

  @override
  State<EmployeeConnectionPage> createState() => _EmployeeConnectionPageState();
}

class _EmployeeConnectionPageState extends State<EmployeeConnectionPage> {
  late String _currentLanguage;

  // ============================================================
  // 🧪 MOCK DATA - Firebase ሲገናኝ እነዚህ በ Firestore Stream ይተካሉ
  // ============================================================
  static const bool _mockIsOffline = false;
  static const bool _mockInvitationFound = true;
  static const bool _mockInvitationExpired = false;

  static const String _mockBusinessName = 'ዛኪር ንግድ';
  static const String _mockOwnerName = 'ዛኪር መሐመድ';
  static const String _mockOwnerPhone = '+251911223344';
  static const String _mockInvitationTime = '2 ደቂቃ በፊት';
  // ============================================================

  late _ScreenState _screenState;

  @override
  void initState() {
    super.initState();
    _currentLanguage = widget.language;
    _screenState = _resolveInitialState();
  }

  _ScreenState _resolveInitialState() {
    if (_mockIsOffline) return _ScreenState.offline;
    if (_mockInvitationExpired) return _ScreenState.expired;
    if (_mockInvitationFound) return _ScreenState.invitationFound;
    return _ScreenState.waiting;
  }

  void _handleRefresh() =>
      setState(() => _screenState = _resolveInitialState());

  void _handleConnect() {
    setState(() => _screenState = _ScreenState.connecting);
    // TODO: ወደፊት Firebase pairing document እዚህ ላይ ይዘምናል
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() => _screenState = _ScreenState.permission);
    });
  }

  void _handleDeclineConfirmed() {
    // TODO: ወደፊት Firestore ላይ ያለውን Invitation Delete ማድረግ
    setState(() => _screenState = _ScreenState.waiting);
  }

  void _handlePermissionContinue() {
    // TODO: ወደፊት Native Notification Permission Dialog እዚህ ይከፈታል
    // TODO: ወደፊት FCM Token Save ወደ Firebase ይደረጋል
    setState(() => _screenState = _ScreenState.success);
  }

  // FLOW A employee final step:
  // Save session data (await!) then navigate to EmployeeMainScreen.
  // pushAndRemoveUntil removes the entire FLOW A stack so back button
  // cannot return to ConnectionPage or RoleSelectionPage.
  Future<void> _handleGetStarted() async {
    // TODO: Replace with Firebase Auth / Firestore.
    AppSession.businessName = _mockBusinessName;
    AppSession.employeeName = widget.employeeName;
    AppSession.role = 'employee';
    // Always await save() before navigating — ensures FLOW B works correctly.
    await AppSession.save();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => EmployeeMainScreen(
          language: _currentLanguage,
          employeeName: widget.employeeName,
          employeePhone: widget.employeePhone,
          businessName: _mockBusinessName,
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = _currentLanguage == 'አማርኛ';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: ConnectionTopBar(
        onBackPressed: () {
          // Once connecting/permission/success — back is disabled.
          if (_screenState == _ScreenState.connecting ||
              _screenState == _ScreenState.permission ||
              _screenState == _ScreenState.success) {
            return;
          }
          Navigator.of(context).maybePop();
        },
        currentLanguage: _currentLanguage,
        onLanguageChanged: (v) => setState(() => _currentLanguage = v),
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: _buildCurrentState(isAmharic),
        ),
      ),
    );
  }

  Widget _buildCurrentState(bool isAmharic) {
    switch (_screenState) {
      case _ScreenState.offline:
        return WaitingInvitationView(
          key: const ValueKey('offline'),
          isAmharic: isAmharic,
          subState: WaitingSubState.offline,
          employeePhone: widget.employeePhone,
          isOnline: false,
          onRefresh: _handleRefresh,
        );
      case _ScreenState.expired:
        return WaitingInvitationView(
          key: const ValueKey('expired'),
          isAmharic: isAmharic,
          subState: WaitingSubState.expired,
          employeePhone: widget.employeePhone,
          isOnline: true,
          onRefresh: _handleRefresh,
        );
      case _ScreenState.waiting:
        return WaitingInvitationView(
          key: const ValueKey('waiting'),
          isAmharic: isAmharic,
          subState: WaitingSubState.waiting,
          employeePhone: widget.employeePhone,
          isOnline: true,
          onRefresh: _handleRefresh,
        );
      case _ScreenState.invitationFound:
      case _ScreenState.connecting:
        return InvitationFoundView(
          key: const ValueKey('invitationFound'),
          isAmharic: isAmharic,
          businessName: _mockBusinessName,
          ownerName: _mockOwnerName,
          ownerPhone: _mockOwnerPhone,
          invitationTime: _mockInvitationTime,
          isConnecting: _screenState == _ScreenState.connecting,
          onConnect: _handleConnect,
          onDeclineConfirmed: _handleDeclineConfirmed,
        );
      case _ScreenState.permission:
        return NotificationPermissionView(
          key: const ValueKey('permission'),
          isAmharic: isAmharic,
          onContinue: _handlePermissionContinue,
        );
      case _ScreenState.success:
        return ConnectionSuccessView(
          key: const ValueKey('success'),
          isAmharic: isAmharic,
          businessName: _mockBusinessName,
          onGetStarted: _handleGetStarted,
        );
    }
  }
}
