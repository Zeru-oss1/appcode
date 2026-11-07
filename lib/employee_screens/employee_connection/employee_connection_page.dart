import 'dart:async';
import 'package:flutter/material.dart';

import '../employee_main_screen.dart';
import '../../services/app_session.dart';
import '../../services/firebase_service.dart';
import '../../auth_screens/role_selection_page.dart';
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
  // Decline shows its own spinner; it used to light up "Connecting…".
  bool _declining = false;
  // O108: invitation whose accept was sent but not confirmed (weak network).
  String? _unconfirmedAcceptId;
  // R4: all open invitations (up to 3); one is shown at a time.
  List<Map<String, dynamic>> _invitations = const [];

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
            _invitations = invitations;
            // R4: never swap the invitation being answered or already
            // accepted (several owners may invite the same employee).
            if (_isProcessing ||
                _screenState == _ScreenState.connecting ||
                _screenState == _ScreenState.permission ||
                _screenState == _ScreenState.success) {
              return;
            }
            // O108: the invitation left the pending list right after an
            // unconfirmed accept - ask the server whether it landed.
            final unconfirmed = _unconfirmedAcceptId;
            if (unconfirmed != null &&
                _currentInvitation?['id'] == unconfirmed &&
                !invitations.any((i) => i['id'] == unconfirmed)) {
              _handleConnect();
              return;
            }
            _showNextInvitation();
          },
          onError: (error) {
            print('🔴 Firebase Stream Error: ${error.runtimeType}');
            if (!mounted) return;
            setState(() => _screenState = _ScreenState.offline);
          },
        );
  }

  /// Keep the shown invitation while it is still open, else show the next
  /// one, else wait.
  void _showNextInvitation({String? skipId}) {
    final open = _invitations.where((i) => i['id'] != skipId).toList();
    final currentId = _currentInvitation?['id'];
    final keep = open.where((i) => i['id'] == currentId).toList();
    setState(() {
      _currentInvitation = keep.isNotEmpty
          ? keep.first
          : (open.isNotEmpty ? open.first : null);
      _screenState = _currentInvitation == null
          ? _ScreenState.waiting
          : _ScreenState.invitationFound;
    });
  }

  void _handleRefresh() {
    // O108: an unconfirmed accept may have landed while the invitation
    // already left the list - ask the server before clearing it.
    final unconfirmed = _unconfirmedAcceptId;
    if (unconfirmed != null &&
        !_isProcessing &&
        _currentInvitation?['id'] == unconfirmed) {
      _handleConnect();
      return;
    }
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
    final invitation = _currentInvitation!;
    final requestId = invitation['id'] as String;
    final answer = await FirebaseService.acceptConnection(
      requestId: requestId,
      employeeUid: user.uid,
      employeeName: widget.employeeName,
    );

    if (!mounted) return;
    // Signed out / another account while waiting: change nothing.
    if (FirebaseService.currentUserId != user.uid) return;

    // O108: after a network failure the accept may still land; a retry or
    // refresh asks again first (an accept that landed counts as done).
    _unconfirmedAcceptId = answer == InviteAnswer.network ? requestId : null;

    if (answer == InviteAnswer.done) {
      // Save business name to session
      AppSession.businessName = invitation['ownerBusinessName'] ?? '';
      AppSession.employeeName = widget.employeeName;
      AppSession.role = 'employee';
      // ✅ authUid is already set in ProfileSetupScreen, preserve it here
      await AppSession.save();

      setState(() {
        _isProcessing = false;
        _screenState = _ScreenState.permission;
      });
      return;
    }

    _showError(_answerMessage(answer, accepting: true));
    _isProcessing = false;
    if (answer == InviteAnswer.invitationGone) {
      // Cancelled by the owner meanwhile: show the next one or wait.
      _showNextInvitation(skipId: requestId);
    } else {
      setState(() => _screenState = _ScreenState.invitationFound);
    }
  }

  /// R4/O108: one clear sentence per reason. Rule details stay internal.
  String _answerMessage(InviteAnswer answer, {required bool accepting}) {
    final am = _currentLanguage == 'አማርኛ';
    switch (answer) {
      case InviteAnswer.network:
        return am
            ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
            : 'Weak or no internet. Please check your network and try again.';
      case InviteAnswer.otherShop:
        return am
            ? 'ከሌላ ሱቅ ጋር አስቀድመው ተገናኝተዋል። ይህን ግብዣ ለመቀበል የቀድሞው ባለቤት ከሰራተኞቹ ዝርዝር ማስወገድ አለበት።'
            : 'You are already connected to another shop. To accept this invitation, that owner must first remove you from their team.';
      case InviteAnswer.sameShop:
        return am
            ? 'ከዚህ ሱቅ ጋር አስቀድመው ተገናኝተዋል። አፑን ዘግተው እንደገና ይክፈቱ።'
            : 'You are already connected to this shop. Close and reopen the app.';
      case InviteAnswer.invitationGone:
        return am
            ? 'ይህ ግብዣ ተሰርዟል። ባለቤቱ አዲስ ግብዣ እንዲልክልዎ ይጠይቁ።'
            : 'This invitation was cancelled. Ask the owner to send a new one.';
      case InviteAnswer.shopFull:
        return am
            ? 'ይህ ሱቅ የሰራተኛ ገደቡ ሞልቷል፣ ስለዚህ ግብዣውን መቀበል አልተቻለም። ባለቤቱን ያነጋግሩ።'
            : 'This shop has reached its employee limit, so the invitation cannot be accepted. Contact the owner.';
      case InviteAnswer.shopClosed:
        // §19 (owner wording): the owner left this shop's setup.
        return am
            ? 'የዚህ ንግድ ሰራተኛ መሆን አይችሉም። እባክዎ ባለቤቱን ያነጋግሩ።'
            : 'You cannot become an employee of this business. Please contact the owner.';
      case InviteAnswer.refused:
        return am
            ? 'ይህን ግብዣ መቀበል አልተቻለም። ባለቤቱ አዲስ ግብዣ እንዲልክልዎ ይጠይቁ።'
            : 'This invitation cannot be accepted. Ask the owner to send a new one.';
      case InviteAnswer.done:
      case InviteAnswer.failed:
        return accepting
            ? (am
                  ? 'ግንኙነት መፍጠር አልተሳካም፣ እባክዎ እንደገና ይሞክሩ'
                  : 'Failed to connect, please try again')
            : (am
                  ? 'መሰረዝ አልተሳካም፣ እባክዎ እንደገና ይሞክሩ'
                  : 'Failed to decline, please try again');
    }
  }

  void _handleDeclineConfirmed() async {
    if (_isProcessing || _currentInvitation == null) return;

    setState(() {
      _isProcessing = true;
      _declining = true;
    });

    final declinedId = _currentInvitation!['id'] as String;
    final answer = await FirebaseService.rejectConnection(declinedId);

    if (!mounted) return;

    // Declined, or already cancelled by the owner: either way it is gone;
    // show the next open invitation, if any.
    if (answer == InviteAnswer.done || answer == InviteAnswer.invitationGone) {
      _isProcessing = false;
      _declining = false;
      _showNextInvitation(skipId: declinedId);
      return;
    }
    _showError(_answerMessage(answer, accepting: false));
    setState(() {
      _isProcessing = false;
      _declining = false;
    });
  }

  /// Owner 2026-11-07: until an invitation is accepted the role is not
  /// final, so back returns to role choice (was: closed the app — a trap).
  /// Not while an accept is unconfirmed: it may still land (then the number
  /// is an employee and the rules refuse any owner step anyway).
  void _backToRoleChoice(bool isAmharic) {
    if (_isProcessing) return;
    if (_unconfirmedAcceptId != null) {
      _showError(
        isAmharic
            ? 'ግብዣውን መቀበልዎ ገና አልተረጋገጠም። ኢንተርኔት ሲመለስ ገጹን ያድሱ።'
            : 'Your acceptance is not confirmed yet. Refresh when the internet is back.',
      );
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => RoleSelectionPage(
          language: _currentLanguage,
          fullName: widget.employeeName,
          phoneNumber: widget.employeePhone,
        ),
      ),
      (route) => false,
    );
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

        if (_isProcessing || _unconfirmedAcceptId != null) {
          _backToRoleChoice(isAmharic);
          return;
        }
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
          return;
        }
        _backToRoleChoice(isAmharic);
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
          isConnecting: _screenState == _ScreenState.connecting,
          isDeclining: _declining,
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
