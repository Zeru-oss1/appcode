import 'dart:async';
import '../../employee_screens/employee_start_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../services/owner_device_session_service.dart';
import '../../services/pin_service.dart';
import '../../services/pin_security_service.dart';
import 'login_page.dart';
import '../forgot_pin_screen.dart';
import '../role_selection_page.dart';
import '../../owner_screens/owner_main_screen.dart';
import '../../owner_screens/owner_dashboard/owner_dashboard_page.dart';

/// Existing User PIN Verification Screen (V1 with Firestore Verifier)
///
/// SCENARIOS:
/// 1. New Device - User has account but no local PIN
/// 2. Clear Storage - User cleared app data
///
/// FLOW:
/// Firebase Auth (OTP verified) → Enter OLD PIN → Verify against Firestore
/// → If correct, save locally → Navigate to existing account
///
/// V1 SECURITY:
/// - Firestore PBKDF2 verifier (per-user salt, 10K iterations)
/// - Server-side rate limiting (5 attempts, 15min lockout)
/// - Existing account/business preserved
///
/// V1 LIMITATION:
/// - Client has verifier parameters (offline brute-force theoretically possible)
/// - Mitigated by PBKDF2 cost + server attempt tracking
/// - V2 should use Cloud Functions for true server-side verification
class ExistingUserPinScreen extends StatefulWidget {
  final String language;
  final String phoneNumber;
  final Map<String, dynamic> userProfile;

  const ExistingUserPinScreen({
    super.key,
    required this.language,
    required this.phoneNumber,
    required this.userProfile,
  });

  @override
  State<ExistingUserPinScreen> createState() => _ExistingUserPinScreenState();
}

class _ExistingUserPinScreenState extends State<ExistingUserPinScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());

  bool _hasError = false;
  bool _isVerifying = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _focusNodes[0].requestFocus();
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _onPinChanged(String value, int index) {
    if (value.length == 1 && index < 3) {
      _focusNodes[index + 1].requestFocus();
    }

    // Auto-verify when all 4 digits entered
    if (index == 3 && value.isNotEmpty) {
      final pin = _controllers.map((c) => c.text).join();
      if (pin.length == 4) {
        _verifyPin(pin);
      }
    }
  }

  void _verifyPin(String pin) async {
    if (_isVerifying) return;

    setState(() {
      _isVerifying = true;
      _hasError = false;
      _errorMessage = null;
    });

    try {
      final isAmharic = widget.language == 'አማርኛ';

      // ════════════════════════════════════════════════════════════
      // V1: VERIFY AGAINST FIRESTORE VERIFIER
      // ════════════════════════════════════════════════════════════
      // User enters OLD PIN (from previous device)
      // Verify against PBKDF2 verifier in user_security/{uid}
      // Server-enforced rate limiting (5 attempts, 15min lockout)

      // O14: the account verified below must still be the signed-in one.
      final expectedUid = FirebaseAuth.instance.currentUser?.uid;
      if (expectedUid == null || expectedUid.isEmpty) {
        throw Exception('User not authenticated');
      }
      // A server-PIN 5th attempt also survives process death. Finish its
      // persisted exit before allowing another server verification attempt.
      // A1: this screen always follows a real OTP — a marker older than that
      // OTP never signs this new session out (no login loop). A2: an
      // unreadable marker does not block OTP + PIN (the server still counts).
      final forcedExit = await PinService.forcedExitFor(
        expectedUid,
        otpProof: true,
      );
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != expectedUid) {
        if (mounted) setState(() => _isVerifying = false);
        return;
      }
      if (forcedExit == ForcedExit.applies) {
        await _signOutAfterTooManyWrongPins(isAmharic, expectedUid);
        return;
      }
      final result = await PinSecurityService.verifyPinAgainstFirestore(pin);

      if (!result['success']) {
        final reason = result['reason'] as String?;

        // PR 2: the 5th wrong PIN → full sign-out (OTP + PIN to return).
        if (reason == 'TOO_MANY_ATTEMPTS') {
          // The decision belongs to the verified account, not to this route's
          // lifetime: even an unmounted screen must finish the same-uid exit.
          if (FirebaseAuth.instance.currentUser?.uid != expectedUid) {
            if (mounted) setState(() => _isVerifying = false);
            return;
          }
          await _signOutAfterTooManyWrongPins(isAmharic, expectedUid);
          return;
        }

        if (reason == 'LOCKED_OUT') {
          final remainingMinutes = result['remainingMinutes'] as int? ?? 15;
          throw Exception(
            isAmharic
                ? 'በጣም ብዙ ጊዜ የተሳሳተ PIN አስገብተዋል። እባክዎ በ$remainingMinutes ደቂቃዎች ይሞክሩ።'
                : 'Too many incorrect attempts. Please try again in $remainingMinutes minutes.',
          );
        } else if (reason == 'INCORRECT_PIN') {
          final remainingAttempts = result['remainingAttempts'] as int? ?? 0;
          throw Exception(
            isAmharic
                ? 'የተሳሳተ PIN። የቀሩ ሙከራዎች: $remainingAttempts'
                : 'Incorrect PIN. Remaining attempts: $remainingAttempts',
          );
        } else if (reason == 'NO_SECURITY_RECORD') {
          throw Exception(
            isAmharic
                ? 'የደህንነት መዝገብ አልተገኘም። እባክዎ "Forgot PIN" ይጫኑ።'
                : 'No security record found. Please use "Forgot PIN".',
          );
        } else {
          throw Exception(
            isAmharic
                ? 'PIN ማረጋገጥ አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                : 'PIN verification failed. Please try again.',
          );
        }
      }

      // ✅ PIN VERIFIED - Save locally and restore account
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != expectedUid) {
        throw Exception('User not authenticated');
      }

      final profile = widget.userProfile;
      // O14: local shop values may fill gaps only for this same account.
      final sameAccount = AppSession.authUid == user.uid;
      final role = (profile['role'] as String?) ?? '';
      final isOwner = role == 'owner';
      // Review 2026-11-07: shop values belong to one role; an employee
      // never takes the profile's (old owner) shop name.
      final keepLocalShop = sameAccount && AppSession.role == role;
      var candidateBusinessId = keepLocalShop ? AppSession.businessId : '';
      var candidateBusinessName = keepLocalShop ? AppSession.businessName : '';
      var needsSetup = false;
      if (isOwner) {
        final resolved = await OwnerDeviceSessionService.instance
            .resolveOwnerShopForLogin(
              uid: user.uid,
              profile: profile,
              keepLocalShop: keepLocalShop,
            );
        if (resolved.failed) {
          setState(() {
            _isVerifying = false;
            _hasError = true;
            _errorMessage = isAmharic
                ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                : 'Could not verify active device. Check your internet and try again.';
          });
          return;
        }
        candidateBusinessId = resolved.businessId;
        candidateBusinessName = resolved.businessName;
        needsSetup = resolved.needsSetup;

        // PR 1: confirm takeover and claim `_system/internal/owners/{uid}`.
        // B2 (owner 2026-12-04): asked on the main screen right after this
        // PIN ([OwnerAfterLoginGate]). The persisted pending-activation mark
        // (set at OTP) keeps capture unbound until «አዎ» (AppSession guard),
        // also after the app is closed mid-way. A shop still in setup keeps
        // the question here: its setup page binds capture itself.
        if (needsSetup) {
          if (!mounted) return;
          final outcome = await OwnerDeviceSessionService.instance
              .ensureActiveAfterOtpPin(
                context,
                isAmharic: isAmharic,
                knownBusinessId: '',
              );
          if (!mounted) return;
          if (outcome == OwnerActivationOutcome.cancelledSignedOut) {
            return;
          }
          if (outcome == OwnerActivationOutcome.failed) {
            setState(() {
              _isVerifying = false;
              _hasError = true;
              _errorMessage = isAmharic
                  ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                  : 'Could not verify active device. Check your internet and try again.';
            });
            return;
          }
        }
      }

      await PinService.savePin(pin, ownerUid: user.uid);
      AppSession.language = widget.language;
      AppSession.fullName = profile['fullName'] ?? '';
      AppSession.phoneNumber = widget.phoneNumber;
      AppSession.authUid = user.uid;
      AppSession.role = role;
      AppSession.businessId = candidateBusinessId;
      AppSession.businessName = candidateBusinessName;
      AppSession.shopSetupOpen =
          isOwner && needsSetup && candidateBusinessId.isNotEmpty;
      AppSession.employeeName = profile['employeeName'] ?? '';

      await AppSession.save();

      // B1: the SIM permission is asked on the main screen right after this
      // PIN; the OTP replacement of the SIM list stays pending natively.

      // This restore screen is entered after a real OTP; the correct server
      // PIN above completes the permitted OTP + PIN re-entry for this uid.
      await PinService.completeOtpPinLogin(user.uid);
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != user.uid) return;

      // §19: a shop still in setup (or none yet) reopens the setup page;
      // no payment scope is bound for it.
      if (needsSetup) {
        if (!mounted) return;
        setState(() => _isVerifying = false);
        _openOwnerSetup();
        return;
      }

      // G1 / RDP-30: the native capture scope is bound by the main screen
      // after «ይህን ስልክ ንቁ አድርግ» (B2); never here, before that answer.
      if (AppSession.role == 'owner' &&
          !await OwnerDeviceSessionService.instance.hasPendingOtpActivation(
            user.uid,
          )) {
        if (!mounted) return;
        final bound = await AppSession.ensureOwnerCaptureScope();
        if (!mounted) return;
        if (!bound) {
          // Fail closed: no owner navigation without a valid capture scope.
          setState(() {
            _isVerifying = false;
            _hasError = true;
            _errorMessage = isAmharic
                ? 'ክፍያ መቀበል መጀመር አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                : 'Payment capture could not be started. Please try again.';
          });
          return;
        }
        OwnerDeviceSessionService.instance.startWatchingActiveDevice();
      }

      debugPrint(
        '✅ [ExistingUserPin] PIN verified & local credential restored',
      );
      debugPrint('   Role: ${AppSession.role}');
      debugPrint('   BusinessID: ${AppSession.businessId}');

      if (!mounted) return;
      setState(() => _isVerifying = false);

      // Navigate to Main Screen
      _navigateToMainScreen();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifying = false;
        _hasError = true;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
      _clearPinFields();
    }
  }

  Future<void> _signOutAfterTooManyWrongPins(
    bool isAmharic,
    String expectedUid,
  ) async {
    // Bind the durable marker to the account whose server PIN was tested.
    // Recheck after the secure-storage await: a late answer cannot affect B.
    if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return;
    await PinService.markForcedSignOut(expectedUid);
    if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return;
    final res = await AppSession.signOutFully(clearRememberedPhone: true);
    if (res.firebaseSignedOut && res.localCleanupComplete) {
      await PinService.completeForcedSignOut(expectedUid);
    }
    if (!mounted) return;
    if (!res.firebaseSignedOut) {
      setState(() {
        _isVerifying = false;
        _hasError = true;
        _errorMessage = isAmharic
            ? 'መውጣት አልተሳካም። እባክዎ እንደገና ይሞክሩ።'
            : 'Sign out failed. Please try again.';
      });
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginPage(notice: LoginNotice.tooManyPinAttempts),
      ),
      (route) => false,
    );
  }

  void _clearPinFields() {
    for (var controller in _controllers) {
      controller.clear();
    }
    _focusNodes[0].requestFocus();
  }

  void _openOwnerSetup() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => OwnerDashboardPage(
          language: AppSession.language.isEmpty
              ? 'English'
              : AppSession.language,
          ownerName: AppSession.fullName.isEmpty
              ? 'Owner'
              : AppSession.fullName,
          businessName: AppSession.businessName,
        ),
      ),
      (route) => false,
    );
  }

  void _navigateToMainScreen() {
    final role = AppSession.role;

    if (role == 'owner') {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => OwnerMainScreen(
            language: AppSession.language,
            businessName: AppSession.businessName.isNotEmpty
                ? AppSession.businessName
                : 'የቢዝነስ አካውንት',
            ownerName: AppSession.fullName,
          ),
        ),
        (route) => false,
      );
    } else if (role == 'employee') {
      unawaited(_openEmployeeStart());
    } else {
      // Onboarding was never finished on the old device (role is still
      // 'pending' / empty). The account IS real and the OLD PIN has just
      // been proven, so drop the user back at the step they stopped at
      // rather than dead-ending on a pop() to the login stack.
      debugPrint(
        '[ExistingUserPin] Role not set ("$role") → RoleSelectionPage (resume)',
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => RoleSelectionPage(
            language: AppSession.language,
            fullName: AppSession.fullName,
            phoneNumber: AppSession.phoneNumber,
          ),
        ),
        (route) => false,
      );
    }
  }

  /// Owner 2026-11-07: no shop → straight to the invitation page (the main
  /// screen used to flash first).
  Future<void> _openEmployeeStart() async {
    final page = await employeeStartPage(language: AppSession.language);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => page),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.language == 'አማርኛ';

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: _isVerifying ? null : () => Navigator.pop(context),
        ),
        title: Text(
          isAmharic ? 'PIN ያስገቡ' : 'Enter Your PIN',
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _isVerifying
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ForgotPinScreen(
                          language: widget.language,
                          phoneNumber: widget.phoneNumber,
                          userProfile: widget.userProfile,
                        ),
                      ),
                    );
                  },
            child: Text(
              isAmharic ? 'የይለፍ ቃል ረሳሁ' : 'Forgot PIN',
              style: TextStyle(
                color: _isVerifying ? Colors.grey : AppColors.blue,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      // FIX: RenderFlex overflow (◢◤ hazard-stripe artifact) when the
      // keyboard opens. The Column below uses a Spacer() to push the info
      // box to the bottom, which needs a bounded height ancestor. Wrapping
      // it in SingleChildScrollView + ConstrainedBox(minHeight) + 
      // IntrinsicHeight keeps the original "info box pinned to bottom"
      // look when there's room, but allows scrolling instead of
      // overflowing once the keyboard (or an error/loading widget) makes
      // the content taller than the viewport.
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 48,
                ),
                child: IntrinsicHeight(
                  child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 40),

              // Lock Icon
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.blue.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_outline,
                  size: 64,
                  color: AppColors.blue,
                ),
              ),

              const SizedBox(height: 32),

              // Title
              Text(
                isAmharic ? 'እንኳን ደህና መጡ!' : 'Welcome Back!',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.black,
                ),
              ),

              const SizedBox(height: 12),

              // Subtitle
              Text(
                isAmharic
                    ? 'የእርስዎን መለያ ለመመለስ የቀድሞ PIN ያስገቡ'
                    : 'Enter your previous PIN to restore your account',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: AppColors.greyDark,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 48),

              // PIN Input Fields
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  return Container(
                    width: 60,
                    height: 60,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextField(
                      controller: _controllers[index],
                      focusNode: _focusNodes[index],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      maxLength: 1,
                      obscureText: true,
                      enabled: !_isVerifying,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.blue,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        filled: true,
                        fillColor: _hasError
                            ? AppColors.error.withOpacity(0.1)
                            : AppColors.blue.withOpacity(0.05),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: _hasError
                                ? AppColors.error
                                : AppColors.blue.withOpacity(0.3),
                            width: 2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.blue,
                            width: 2,
                          ),
                        ),
                      ),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (value) => _onPinChanged(value, index),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 24),

              // Error Message
              if (_hasError && _errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.error,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Loading Indicator
              if (_isVerifying)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(),
                ),

              const Spacer(),

              // Info Box
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.blue.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.blue.withOpacity(0.2),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: AppColors.blue.withOpacity(0.7),
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isAmharic
                            ? 'ይህ የእርስዎ ቀደም ያለ መለያ ነው። ቀድሞ የነበረውን PIN ያስገቡ።'
                            : 'This is your existing account. Enter the PIN you created before.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.greyDark,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
