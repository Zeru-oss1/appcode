import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pinput/pinput.dart';
import '../../core/core/app_colors.dart';
import '../../services/firebase_service.dart';
import '../../services/owner_device_session_service.dart';
import '../../services/sim_lock_service.dart';
import '../../services/pin_service.dart';
import '../../services/app_session.dart';
import '../../services/global_error_handler.dart';
import '../../services/profile_fields.dart';
import '../profile_setup_screen.dart';
import '../pin_login_screen.dart';
import 'existing_user_pin_screen.dart';
import '../forgot_pin_screen.dart';

class OTPVerificationScreen extends StatefulWidget {
  final String language;
  final String phoneNumber;
  final String verificationId;

  /// O14: reached from "Forgot PIN?" (see LoginPage.pinRecovery).
  final bool pinRecovery;

  const OTPVerificationScreen({
    super.key,
    required this.language,
    required this.phoneNumber,
    required this.verificationId,
    this.pinRecovery = false,
  });

  @override
  State<OTPVerificationScreen> createState() => _OTPVerificationScreenState();
}

class _OTPVerificationScreenState extends State<OTPVerificationScreen> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _isLoading = false;
  // Resend issues a new verification id; the old one no longer matches the
  // new SMS code (slow networks: the first code arrives late → resend).
  late String _verificationId = widget.verificationId;
  Timer? _timer;
  int _start = 60; // 60 seconds timer

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    setState(() {
      _start = 60;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_start == 0) {
        if (mounted) setState(() => timer.cancel());
      } else {
        if (mounted) setState(() => _start--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _verifyOTP(String otpCode) async {
    if (otpCode.length != 6) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Verify OTP with Firebase
      final userCredential = await FirebaseService.verifyOTP(
        verificationId: _verificationId,
        smsCode: otpCode,
      );

      // ✅ CRITICAL: Capture Firebase user.uid immediately after authentication
      if (userCredential?.user != null) {
        final authUid = userCredential!.user!.uid;
        print('✅ [OTP Verification] Firebase user.uid captured: $authUid');
        // Note: authUid will be saved in ProfileSetupScreen after profile completion
      }

      if (!mounted) return;
      _showSuccessAndNavigate();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _otpController.clear();
      });
      _showError(
        widget.language == 'አማርኛ'
            ? 'ያስገቡት ኮድ ትክክል አይደለም!'
            : 'Invalid verification code!',
      );
    }
  }

  void _resendCode() async {
    setState(() {
      _isLoading = true;
    });
    try {
      // Resend OTP via Firebase
      await FirebaseService.sendOTP(
        phoneNumber: widget.phoneNumber,
        onCodeSent: (newVerificationId) {
          if (!mounted) return;
          setState(() {
            _verificationId = newVerificationId;
            _isLoading = false;
            _otpController.clear();
          });
          _startTimer();
          _showSuccessSnackBar(
            widget.language == 'አማርኛ' ? 'ኮድ በድጋሚ ተልኳል!' : 'Code resent!',
          );
        },
        onError: (error) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
          });
          _showError(
            widget.language == 'አማርኛ' ? 'ስህተት አጋጥሟል' : 'Failed to resend',
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      _showError(widget.language == 'አማርኛ' ? 'ስህተት አጋጥሟል' : 'Failed to resend');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(color: AppColors.white)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _showSuccessAndNavigate() async {
    final isAmharic = widget.language == 'አማርኛ';

    // ════════════════════════════════════════════════════════════
    // CRITICAL: Detect New Device / Clear Storage scenario
    // ════════════════════════════════════════════════════════════

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showError(isAmharic ? 'ስህተት አጋጥሟል' : 'Authentication error');
      return;
    }
    // PR 2: real OTP for this uid → its next SIM registration replaces the list.
    await SimLockService.instance.noteOtpVerified(user.uid);

    // ════════════════════════════════════════════════════════════
    // ACCOUNT SWITCH DETECTION (Task 4: prevent cross-account mixing)
    // ════════════════════════════════════════════════════════════
    // If this DEVICE has cached local state for a DIFFERENT Firebase
    // account than the one that just completed real OTP verification,
    // wipe the OLD account's local state (PIN, authUid, phone, role,
    // businessId, businessName, employeeName) BEFORE doing anything
    // else. This is 100% local cleanup - Firestore/cloud data for the
    // old account is never touched.
    if (AppSession.authUid.isNotEmpty && AppSession.authUid != user.uid) {
      debugPrint(
        '🔁 [OTP] Different Firebase account detected on this device '
        '(cached=${AppSession.authUid}, new=${user.uid}) - clearing old '
        'account local state',
      );
      await AppSession.clearAccountScopedLocalState();
    }

    try {
      // Check if user profile exists in Firestore.
      // STRICT lookup: a Firestore error must NOT come back as `null`
      // (which would read as "no account") - it throws and is handled by
      // the fail-closed catch block below.
      final userProfile = await FirebaseService.getUserProfileStrict(user.uid);

      if (FirebaseService.isProfileComplete(userProfile)) {
        final profile = userProfile!;
        final isOwnerProfile =
            (profile['role'] as String?) == 'owner' ||
            AppSession.role == 'owner';
        if (isOwnerProfile) {
          // PR 1: record pending OTP activation BEFORE routing to ForgotPinScreen,
          // PinLoginScreen, or ExistingUserPinScreen so force-closing the app
          // mid-flow can never bypass takeover confirmation on next launch.
          await OwnerDeviceSessionService.instance.markPendingOtpActivation(
            user.uid,
          );
        }

        // O14: "Forgot PIN?" → straight to a new PIN, only for the SAME
        // account that was locked here (a different uid was cleared above
        // and takes the normal path). Back from there keeps the old PIN.
        if (widget.pinRecovery &&
            AppSession.authUid == user.uid &&
            FirebaseAuth.instance.currentUser?.uid == user.uid) {
          if (!mounted) return;
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => ForgotPinScreen(
                language: widget.language,
                phoneNumber: widget.phoneNumber,
                userProfile: profile,
              ),
            ),
          );
          return;
        }
        // ════════════════════════════════════════════════════════
        // CRITICAL: SAME TRUSTED DEVICE vs NEW DEVICE / CLEARED STORAGE
        // ════════════════════════════════════════════════════════
        // A Firestore profile existing only proves this PHONE NUMBER has
        // an account somewhere - it does NOT mean this DEVICE lost its
        // local PIN. Only route to the OLD-PIN recovery screen when the
        // local secure PIN is actually missing (new device / cleared
        // storage / different account just cleared above). Firebase
        // identity is already fully established at this point (OTP just
        // verified), so routing to PinLoginScreen here is NOT a security
        // bypass - it is a normal PIN-unlock for an already-authenticated
        // Firebase session, and hasPinForUid() re-confirms the local PIN
        // truly belongs to THIS uid (defense-in-depth).
        final hasLocalPin = await PinService.hasPinForUid(user.uid);
        final isSameLocalAccount =
            AppSession.phoneNumber.isNotEmpty &&
            AppSession.phoneNumber == widget.phoneNumber &&
            AppSession.authUid.isNotEmpty &&
            AppSession.authUid == user.uid;

        if (hasLocalPin && isSameLocalAccount) {
          debugPrint(
            '✅ [OTP] Same trusted device - local PIN unlock (no recovery)',
          );

          // Owner 2026-11-07: the server role decides, before the PIN
          // screen routes by the local one (a stale local role opened the
          // other role's screens). The other role's shop never carries over.
          final serverRole = ProfileFields.roleConflict(
            AppSession.role,
            profile['role'] as String?,
          );
          if (serverRole != null) {
            AppSession.role = serverRole;
            AppSession.businessId = '';
            AppSession.businessName = '';
            await AppSession.save();
            if (!mounted) return;
            await GlobalErrorHandler.showRoleTakenDialog(
              context,
              serverRole,
              justSignedIn: true,
            );
          }

          if (!mounted) return;

          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => PinLoginScreen(
                language: widget.language,
                fullName: AppSession.fullName,
                phoneNumber: widget.phoneNumber,
                onSuccess: () {},
                fromOtp: true,
              ),
            ),
          );
          return;
        }

        debugPrint(
          '✅ [OTP] Existing user, no local PIN for this account - OLD PIN recovery required',
        );

        // For owners, defer resuming native capture until ExistingUserPinScreen
        // verifies PIN and confirms active-device takeover.
        await AppSession.clearSignedOutOnDevice(
          resumeUid: isOwnerProfile ? null : user.uid,
        );
        if (!mounted) return;

        // Navigate to PIN verification screen
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ExistingUserPinScreen(
              language: widget.language,
              phoneNumber: widget.phoneNumber,
              userProfile: profile,
            ),
          ),
        );
        return;
      }

      // ════════════════════════════════════════════════════════
      // NEW USER, or an INCOMPLETE registration to be RESUMED
      // ════════════════════════════════════════════════════════
      // `userProfile == null`  → genuinely new user.
      // `userProfile != null` but incomplete → the user got a real OTP
      // before but abandoned onboarding before their profile was stored.
      // Firebase says "verified" yet the account is NOT complete, so they
      // are sent back through profile setup and the registration continues
      // from there. ProfileSetupScreen writes through
      // FirebaseService.createUserProfile(), which UPDATES the existing
      // `users/{uid}` document instead of creating a second one - so a
      // resumed registration can never produce duplicate records.
      debugPrint(
        userProfile == null
            ? '✅ [OTP] New user - proceeding to profile setup'
            : '⚠️ [OTP] Incomplete profile on Firebase - resuming registration',
      );

      await AppSession.clearSignedOutOnDevice(resumeUid: user.uid);
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ProfileSetupScreen(
            language: widget.language,
            phoneNumber: widget.phoneNumber,
          ),
        ),
      );
    } catch (e) {
      debugPrint('❌ [OTP] Error checking user profile: $e');

      // ════════════════════════════════════════════════════════
      // FAIL CLOSED (Rule 2): an unknown/error state while looking up
      // the profile must NEVER be classified as "new user". Doing so
      // could let a returning user's account be silently treated as
      // brand-new (e.g. temporary network failure). Show an error and
      // let the user retry instead of guessing.
      // ════════════════════════════════════════════════════════
      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      _showError(
        isAmharic
            ? 'መለያዎን ማረጋገጥ አልተቻለም። እባክዎ ግንኙነትዎን ያረጋግጡና እንደገና ይሞክሩ።'
            : 'Could not verify your account. Please check your connection and try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.language == 'አማርኛ';
    bool isExpired = _start == 0;

    String titleText = isAmharic ? 'የማረጋገጫ ኮድ' : 'Verification Code';
    String descText = isAmharic
        ? 'ወደ ሚከተለው ስልክ ቁጥር የተላከውን ባለ 6-አሃዝ ኮድ ያስገቡ፡'
        : 'Enter the 6-digit verification code sent to:';
    String editPhoneText = isAmharic ? 'ቀይር' : 'Edit';
    String verifyButtonText = isAmharic ? 'አረጋግጥ' : 'Verify';
    String resendText = isAmharic ? 'ደግመህ ላክ' : 'Resend Code';
    String waitText = isAmharic ? 'በ ' : 'Wait ';
    String secondsText = isAmharic ? ' ሰከንድ በኋላ ደግመው ይሞክሩ' : 's to resend';

    final defaultPinTheme = PinTheme(
      width: 50,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        color: AppColors.black,
        fontWeight: FontWeight.bold,
      ),
      decoration: BoxDecoration(
        color: AppColors.greyBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.greyLight, width: 1.5),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.blue, width: 2),
      borderRadius: BorderRadius.circular(12),
    );

    final submittedPinTheme = defaultPinTheme.copyDecorationWith(
      color: AppColors.white,
      border: Border.all(color: AppColors.blue, width: 1.5),
    );

    final errorPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.error, width: 1.5),
    );

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.black),
          onPressed: () {
            if (!_isLoading) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.message_rounded,
                    color: AppColors.blue,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  titleText,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  descText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.greyDark,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.phoneNumber,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        if (!_isLoading) Navigator.pop(context);
                      },
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Text(
                          editPhoneText,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.blue,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Pinput(
                    length: 6,
                    controller: _otpController,
                    focusNode: _focusNode,
                    autofocus: true,
                    defaultPinTheme: defaultPinTheme,
                    focusedPinTheme: focusedPinTheme,
                    submittedPinTheme: submittedPinTheme,
                    errorPinTheme: errorPinTheme,
                    pinputAutovalidateMode: PinputAutovalidateMode.onSubmit,
                    showCursor: true,
                    onCompleted: (pin) {
                      _verifyOTP(pin);
                    },
                  ),
                ),
                const SizedBox(height: 40),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            if (_otpController.text.length == 6) {
                              _verifyOTP(_otpController.text);
                            } else {
                              _showError(
                                isAmharic
                                    ? 'እባክዎ ትክክለኛ ኮድ ያስገቡ!'
                                    : 'Please enter a valid code!',
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.blue,
                      foregroundColor: AppColors.white,
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            verifyButtonText,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                if (isExpired)
                  TextButton(
                    onPressed: _isLoading ? null : _resendCode,
                    child: Text(
                      resendText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.blue,
                      ),
                    ),
                  )
                else
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.greyDark,
                      ),
                      children: [
                        TextSpan(text: waitText),
                        TextSpan(
                          text: '00:${_start.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.black,
                          ),
                        ),
                        TextSpan(text: secondsText),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
