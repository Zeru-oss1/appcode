import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../employee_main_screen.dart';
import '../../services/app_session.dart';
import '../../services/firebase_service.dart';
import '../../owner_screens/owner_dashboard/widgets/exit_confirm_dialog.dart';
import 'connection_top_bar.dart';
import 'waiting_invitation_view.dart';
import 'invitation_found_view.dart';
import 'notification_permission_view.dart';
import '../widgets/employee_connection/connection_success_view.dart';

// ***** Employee Handshake / Connection Screen *****
// Real-time Firebase Stream for connection invitations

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
  late _ScreenState _screenState;

  // Firebase stream
  StreamSubscription<List<Map<String, dynamic>>>? _connectionSubscription;
  Map<String, dynamic>? _currentInvitation;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _currentLanguage = widget.language;
    _screenState = _ScreenState.waiting;
    _startListeningForInvitations();
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    super.dispose();
  }

  /// Start listening for connection invitations
  void _startListeningForInvitations() {
    _connectionSubscription =
        FirebaseService.listenToConnectionRequests(widget.employeePhone).listen(
          (invitations) {
            if (!mounted) return;

            if (invitations.isNotEmpty) {
              // Found invitation
              final invitation = invitations.first;
              setState(() {
                _currentInvitation = invitation;
                _screenState = _ScreenState.invitationFound;
              });
            } else {
              // No invitations
              if (_screenState != _ScreenState.connecting &&
                  _screenState != _ScreenState.permission &&
                  _screenState != _ScreenState.success) {
                setState(() {
                  _currentInvitation = null;
                  _screenState = _ScreenState.waiting;
                });
              }
            }
          },
          onError: (error) {
            print('🔴 Firebase Stream Error: $error');
            if (!mounted) return;
            setState(() => _screenState = _ScreenState.offline);
          },
        );
  }

  void _handleRefresh() {
    // Restart stream listener
    _connectionSubscription?.cancel();
    setState(() {
      _screenState = _ScreenState.waiting;
      _currentInvitation = null;
    });
    _startListeningForInvitations();
  }

  void _handleConnect() async {
    if (_isProcessing || _currentInvitation == null) return;

    setState(() {
      _isProcessing = true;
      _screenState = _ScreenState.connecting;
    });

    // Get current user
    final user = FirebaseService.currentUser;
    if (user == null) {
      if (!mounted) return;
      _showError(
        _currentLanguage == 'አማርኛ' ? 'እባክዎ እንደገና ይግቡ' : 'Please login again',
      );
      setState(() {
        _isProcessing = false;
        _screenState = _ScreenState.invitationFound;
      });
      return;
    }

    // Accept connection in Firestore
    final success = await FirebaseService.acceptConnection(
      requestId: _currentInvitation!['id'],
      employeeUid: user.uid,
      employeeName: widget.employeeName,
    );

    if (!mounted) return;

    if (success) {
      // Save business name to session
      AppSession.businessName = _currentInvitation!['ownerBusinessName'] ?? '';
      AppSession.employeeName = widget.employeeName;
      AppSession.role = 'employee';
      // ✅ authUid is already set in ProfileSetupScreen, preserve it here
      await AppSession.save();

      setState(() {
        _isProcessing = false;
        _screenState = _ScreenState.permission;
      });
    } else {
      _showError(
        _currentLanguage == 'አማርኛ'
            ? 'ግንኙነት መፍጠር አልተሳካም፣ እባክዎ እንደገና ይሞክሩ'
            : 'Failed to connect, please try again',
      );
      setState(() {
        _isProcessing = false;
        _screenState = _ScreenState.invitationFound;
      });
    }
  }

  void _handleDeclineConfirmed() async {
    if (_isProcessing || _currentInvitation == null) return;

    setState(() => _isProcessing = true);

    final success = await FirebaseService.rejectConnection(
      _currentInvitation!['id'],
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _isProcessing = false;
        _currentInvitation = null;
        _screenState = _ScreenState.waiting;
      });
    } else {
      _showError(
        _currentLanguage == 'አማርኛ'
            ? 'መሰረዝ አልተሳካም፣ እባክዎ እንደገና ይሞክሩ'
            : 'Failed to decline, please try again',
      );
      setState(() => _isProcessing = false);
    }
  }

  void _handlePermissionContinue() {
    // TODO: Native notification permission request (Phase 3)
    // TODO: FCM token save (Phase 3)
    setState(() => _screenState = _ScreenState.success);
  }

  Future<void> _handleGetStarted() async {
    if (!mounted) return;

    final businessName = _currentInvitation?['ownerBusinessName'] ?? '';

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => EmployeeMainScreen(
          language: _currentLanguage,
          employeeName: widget.employeeName,
          employeePhone: widget.employeePhone,
          businessName: businessName,
        ),
      ),
      (route) => false,
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  String _getInvitationTimeAgo() {
    if (_currentInvitation == null) return '';

    final requestedAt = _currentInvitation!['requestedAt'];
    if (requestedAt == null) return '';

    try {
      final timestamp = requestedAt as dynamic;
      final DateTime time = timestamp.toDate();
      final now = DateTime.now();
      final difference = now.difference(time);

      if (difference.inMinutes < 1) {
        return _currentLanguage == 'አማርኛ' ? 'አሁን' : 'just now';
      } else if (difference.inMinutes < 60) {
        return _currentLanguage == 'አማርኛ'
            ? '${difference.inMinutes} ደቂቃ በፊት'
            : '${difference.inMinutes} min ago';
      } else if (difference.inHours < 24) {
        return _currentLanguage == 'አማርኛ'
            ? '${difference.inHours} ሰዓት በፊት'
            : '${difference.inHours} hr ago';
      } else {
        return _currentLanguage == 'አማርኛ'
            ? '${difference.inDays} ቀን በፊት'
            : '${difference.inDays} day ago';
      }
    } catch (e) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = _currentLanguage == 'አማርኛ';

    // BACK AFTER OTP (employee connection step).
    // Identity is already established by real Firebase Phone Auth, so the
    // system back button must never walk into the OTP/login stack. It
    // mirrors the AppBar arrow below:
    //   * blocked entirely while connecting/permission/success,
    //   * otherwise one step back to RoleSelectionPage when this page was
    //     pushed during onboarding (canPop),
    //   * otherwise (opened directly as the startup destination) offer to
    //     leave the app. The next launch goes LoginPage → same phone →
    //     local PIN → right back here, with no OTP re-sent.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        if (_screenState == _ScreenState.connecting ||
            _screenState == _ScreenState.permission ||
            _screenState == _ScreenState.success) {
          return;
        }

        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
          return;
        }

        final shouldExit = await showExitConfirmDialog(
          context: context,
          title: isAmharic ? 'መውጣት ይፈልጋሉ?' : 'Do you want to exit?',
          yesLabel: isAmharic ? 'አዎ' : 'Yes',
          noLabel: isAmharic ? 'አይ' : 'No',
        );
        if (shouldExit) SystemNavigator.pop();
      },
      child: _buildScaffold(isAmharic),
    );
  }

  Widget _buildScaffold(bool isAmharic) {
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
        if (_currentInvitation == null) {
          return WaitingInvitationView(
            key: const ValueKey('loading'),
            isAmharic: isAmharic,
            subState: WaitingSubState.waiting,
            employeePhone: widget.employeePhone,
            isOnline: true,
            onRefresh: _handleRefresh,
          );
        }
        return InvitationFoundView(
          key: const ValueKey('invitationFound'),
          isAmharic: isAmharic,
          businessName: _currentInvitation!['ownerBusinessName'] ?? '',
          ownerName: _currentInvitation!['ownerName'] ?? '',
          ownerPhone: _currentInvitation!['ownerPhoneNumber'] ?? '',
          invitationTime: _getInvitationTimeAgo(),
          isConnecting:
              _screenState == _ScreenState.connecting || _isProcessing,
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
          businessName: _currentInvitation?['ownerBusinessName'] ?? '',
          onGetStarted: _handleGetStarted,
        );
    }
  }
}
