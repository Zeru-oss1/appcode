import '../employee_screens/employee_start_route.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/notification_listener_service.dart';
import '../services/owner_device_session_service.dart';
import '../services/pin_service.dart';
import '../services/pin_security_service.dart';
import '../services/global_error_handler.dart';
import '../owner_screens/owner_dashboard/widgets/exit_confirm_dialog.dart';
import '../owner_screens/owner_main_screen.dart';
import '../owner_screens/owner_after_login_gate.dart';
import '../owner_screens/owner_dashboard/owner_dashboard_page.dart';
import '../employee_screens/employee_connection/employee_connection_page.dart';
import 'role_selection_page.dart';
import 'login/login_page.dart';

/// PinLoginScreen is used in TWO contexts:
///
/// FLOW B — "ተመላሽ ተጠቃሚ" (app re-open or after logout):
///   Launched from main.dart when AppSession.hasSavedUser == true.
///   onSuccess is a no-op () {} — _navigateAfterLogin() handles everything
///   via AppSession.role → OwnerMainScreen or EmployeeMainScreen directly.
///
/// FLOW A test path (rare):
///   If role is still empty after ProfileSetupScreen (shouldn't normally happen),
///   _navigateAfterLogin() falls through to RoleSelectionPage as a safety net.
class PinLoginScreen extends StatefulWidget {
  final String language;
  final VoidCallback onSuccess;
  final VoidCallback? onForgotPin;
  final String fullName;
  final String phoneNumber;

  /// Start-up found an employee with no shop (main.dart): after the PIN go
  /// straight to the invitation page, not to an empty employee dashboard.
  final bool openEmployeeConnection;

  /// Start-up found an owner with no shop yet (main.dart): after the PIN go
  /// to the shop setup page (no capture scope exists before the shop).
  final bool openOwnerSetup;

  /// PR 1: true when navigated immediately from OTP verification on a device
  /// that still had a local PIN, so active-owner takeover check runs before
  /// capture resumes. False on normal offline-capable cold start / App Lock.
  final bool fromOtp;

  const PinLoginScreen({
    super.key,
    required this.language,
    required this.onSuccess,
    this.onForgotPin,
    this.fullName = '',
    this.phoneNumber = '',
    this.openEmployeeConnection = false,
    this.openOwnerSetup = false,
    this.fromOtp = false,
  });

  @override
  State<PinLoginScreen> createState() => _PinLoginScreenState();
}

class _PinLoginScreenState extends State<PinLoginScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());

  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    for (final node in _focusNodes) {
      node.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) c.dispose();
    for (final f in _focusNodes) f.dispose();
    super.dispose();
  }

  void _onDigitChanged(String value, int index) {
    if (_hasError) setState(() => _hasError = false);
    if (value.isNotEmpty && index < 3) {
      _focusNodes[index + 1].requestFocus();
    }
  }

  bool _verifyingPin = false;

  Future<void> _verifyPin(String pin) async {
    if (pin.length < 4 || _verifyingPin) return;
    _verifyingPin = true;
    try {
      await _verifyPinOnce(pin);
    } finally {
      _verifyingPin = false;
    }
  }

  Future<void> _verifyPinOnce(String pin) async {
    FocusScope.of(context).unfocus();
    // B3: debug timing only (`[PERF] login step=… ms=…`), no personal data.
    OwnerAfterLoginGate.markLoginStart();

    // ════════════════════════════════════════════════════════════
    // ACCOUNT BINDING GUARD (Rule 2: Fail Closed)
    // ════════════════════════════════════════════════════════════
    // The local PIN may only unlock the Firebase account it was created
    // for. Callers already clear the old account's PIN on an account
    // switch; this is the last line of defence in case some local cache
    // is ever out of sync — account B must never get in with account A's
    // PIN, role or businessId.
    final signedInUser = FirebaseAuth.instance.currentUser;
    final isAmharicMsg = widget.language == 'አማርኛ';
    if (signedInUser == null ||
        !await PinService.hasPinForUid(signedInUser.uid) ||
        (AppSession.authUid.isNotEmpty &&
            AppSession.authUid != signedInUser.uid)) {
      if (!mounted) return;
      _showError(
        isAmharicMsg
            ? 'እባክዎ በስልክ ቁጥርዎ እንደገና ይግቡ'
            : 'Please sign in again with your phone number',
      );
      return;
    }

    // PR 2 review: the persisted marker is UID-bound. Recover only THIS
    // account's interrupted exit; an older account's marker never signs out a
    // newer account. A1: a marker older than this session's OTP + PIN (or, on
    // the OTP path, older than the OTP just verified) never signs it out.
    final forcedExit = await PinService.forcedExitFor(
      signedInUser.uid,
      otpProof: widget.fromOtp,
    );
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != signedInUser.uid) {
      return;
    }
    if (forcedExit == ForcedExit.applies) {
      await _signOutAfterTooManyWrongPins(isAmharicMsg, signedInUser.uid);
      return;
    }
    if (forcedExit == ForcedExit.unknown && !widget.fromOtp) {
      // A2: "not known" is not "no marker" — PIN-only is refused; the phone
      // number + OTP (then this PIN) is the way in.
      _showError(
        isAmharicMsg
            ? 'እባክዎ በስልክ ቁጥርዎ እና በOTP እንደገና ይግቡ'
            : 'Please sign in again with your phone number and OTP',
      );
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
      return;
    }
    // A5: the wrong-PIN count belongs to this account (reset once if it was
    // counted for another account; never reset per attempt or by signing out).
    await PinService.bindAttemptsTo(signedInUser.uid);
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != signedInUser.uid) {
      return;
    }
    OwnerAfterLoginGate.perf('pin_checks_done');

    // Verify PIN using secure storage
    final result = await PinService.verifyPin(pin);

    // The fifth wrong PIN belongs to the account, not to this widget's
    // lifetime. Finish it even if the route was replaced while verifying;
    // the uid check still protects any newer account.
    if (!result.isValid &&
        PinService.shouldSignOutAfterWrongPin(result.attemptCount) &&
        FirebaseAuth.instance.currentUser?.uid == signedInUser.uid) {
      await _signOutAfterTooManyWrongPins(isAmharicMsg, signedInUser.uid);
      return;
    }
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != signedInUser.uid) {
      return;
    }
    if (result.isValid) {
      final wasUiLocked = AppSession.uiLocked;
      final resumed = await AppSession.finishTrustedExitAfterPin(signedInUser.uid);
      if (!mounted) return;
      if (!resumed) {
        _showError(isAmharicMsg
            ? 'መመለስ አልተቻለም። እባክዎ ደግመው ይሞክሩ።'
            : 'Could not resume. Please try again.');
        return;
      }
      // Call the external callback (no-op in FLOW B, fine either way).
      widget.onSuccess();

      // Owner phone test 2026-11-08: an owner without a local shop id (role
      // just taken from the server, or after sign-out) was sent to capture
      // and stuck on "capture could not be started" when the shop was still
      // in setup / did not exist. Ask the server once (only when the id is
      // missing): setup or no shop → setup page; active → main screen.
      var serverUnasked = false;
      if (AppSession.role == 'owner' &&
          !_opensOwnerSetup &&
          AppSession.businessId.isEmpty) {
        bool? needsSetup;
        try {
          needsSetup = await AppSession.ownerNeedsSetup();
        } catch (e) {
          debugPrint('⚠️ [PIN] shop state check failed: ${e.runtimeType}');
        }
        if (!mounted) return;
        // Offline: the capture bind below still tries this phone's own
        // saved shop (an active owner keeps working offline).
        serverUnasked = needsSetup == null;
        _forceOwnerSetup = needsSetup == true;
      }

      // G1 / RDP-30: owner capture resumes only with a uid-bound native scope.
      // After app-lock this is an idempotent local re-bind; after a full
      // sign-out + OTP it re-binds (recovering businessId once if needed).
      final mustVerifyOwnerActivation =
          AppSession.role == 'owner' &&
          (widget.fromOtp ||
              await OwnerDeviceSessionService.instance.hasPendingOtpActivation(
                signedInUser.uid,
              ));
      if (!mounted) return;
      // B2 (owner 2026-12-04): «ይህን ስልክ ንቁ ማድረግ ይፈልጋሉ?» is asked on the main
      // screen right after this PIN ([OwnerAfterLoginGate]); until it is
      // answered no capture scope can be bound (AppSession guard). A shop still
      // in setup keeps the question here: its setup page binds capture itself.
      if (mustVerifyOwnerActivation && _opensOwnerSetup) {
        final outcome = await OwnerDeviceSessionService.instance
            .ensureActiveAfterOtpPin(
              context,
              isAmharic: isAmharicMsg,
              knownBusinessId: '',
            );
        if (!mounted) return;
        if (outcome == OwnerActivationOutcome.cancelledSignedOut) {
          return;
        }
        if (outcome == OwnerActivationOutcome.failed) {
          _showError(
            isAmharicMsg
                ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                : 'Could not verify active device. Check your internet and try again.',
          );
          return;
        }
      }

      if (mustVerifyOwnerActivation &&
          !_opensOwnerSetup &&
          AppSession.businessId.isEmpty) {
        // The shop could not be read (offline): stay here, as before — the
        // main screen must not open without knowing setup vs active shop.
        _showError(
          isAmharicMsg
              ? 'ኢንተርኔት ደካማ ነው ወይም የለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
              : 'Weak or no internet. Check your internet and try again.',
        );
        return;
      }

      // B1: the SIM permission is asked on the main screen right after this
      // PIN (never on this page); the OTP replacement stays pending natively.
      if (AppSession.role == 'owner' &&
          !_opensOwnerSetup &&
          !mustVerifyOwnerActivation) {
        final bound = await AppSession.ensureOwnerCaptureScope();
        if (!mounted) return;
        if (!bound) {
          // Fail closed: no owner navigation without a valid capture scope.
          _showError(
            serverUnasked
                ? (isAmharicMsg
                      ? 'ኢንተርኔት ደካማ ነው ወይም የለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                      : 'Weak or no internet. Check your internet and try again.')
                : (isAmharicMsg
                      ? 'ክፍያ መቀበል መጀመር አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                      : 'Payment capture could not be started. Please try again.'),
          );
          return;
        }
        // Idempotent: ensures listener is attached even after a cold restart
        // that landed on LoginPage while signedOutOnDevice was true.
        unawaited(
          NotificationListenerService.instance.initialize().catchError((Object e) {
            debugPrint('[PIN] notification listener init failed: ${e.runtimeType}');
          }),
        );
        OwnerDeviceSessionService.instance.startWatchingActiveDevice();
      }
      OwnerAfterLoginGate.perf('pin_screen_done');

      // ════════════════════════════════════════════════════════════
      // CRITICAL: NAVIGATE IMMEDIATELY (Offline-First!)
      // ════════════════════════════════════════════════════════════
      // DO NOT await validation before navigation
      // User must see main screen instantly (0ms delay)
      // A fresh OTP + correct local PIN is the permitted re-entry after a
      // forced exit. Ordinary App Lock never clears that account marker.
      if (widget.fromOtp) {
        await PinService.completeOtpPinLogin(signedInUser.uid);
        if (!mounted ||
            FirebaseAuth.instance.currentUser?.uid != signedInUser.uid) {
          return;
        }
      }
      _navigateAfterLogin();

      // ════════════════════════════════════════════════════════════
      // BACKGROUND VALIDATION (Non-Blocking, Fire-and-Forget)
      // ════════════════════════════════════════════════════════════
      // This runs AFTER navigation, in the background
      // If offline → validation fails gracefully (no logout)
      // If 403/deactivated → show dialog and redirect
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        // Skip repeat users/{uid} read when unlocking an already live-verified
        // locked employee session (its invitation listener stayed attached).
        final reuseLiveEmployeeScope = wasUiLocked &&
            AppSession.role == 'employee' &&
            AppSession.employeeScopeIsLive;
        if (!reuseLiveEmployeeScope) {
          // Fire-and-forget (no await). The root navigator outlives this
          // screen (removed by the navigation above).
          _performBackgroundValidation(currentUser.uid, Navigator.of(context));
        }
        // O14: a PIN change not proven on the server is settled now (no
        // cost unless one is pending; never throws).
        unawaited(PinSecurityService.reconcileWithLocalPin(pin));
      }
    } else if (result.isLockedOut ||
        PinService.shouldSignOutAfterWrongPin(result.attemptCount)) {
      // PR 2: 5 wrong PINs in a row → full sign-out (OTP + PIN to return).
      await _signOutAfterTooManyWrongPins(isAmharicMsg, signedInUser.uid);
    } else {
      setState(() => _hasError = true);
      for (final c in _controllers) c.clear();
      _focusNodes[0].requestFocus();

      // Show backoff message if applicable
      if (result.backoffSeconds != null && result.backoffSeconds! > 0) {
        final isAmharic = widget.language == 'አማርኛ';
        _showError(
          isAmharic
              ? 'እባክዎ ${result.backoffSeconds} ሰከንድ ይጠብቁ'
              : 'Please wait ${result.backoffSeconds} seconds',
        );
      }
    }
  }

  Future<void> _signOutAfterTooManyWrongPins(
    bool isAmharic,
    String expectedUid,
  ) async {
    // Only the account whose PIN was entered here (a late answer never signs
    // out a different, newer account). Persist its UID before the first await.
    if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return;
    await PinService.markForcedSignOut(expectedUid);
    if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return;
    final res = await AppSession.signOutFully(clearRememberedPhone: true);
    // Reset only after BOTH Firebase sign-out and local cleanup. Otherwise the
    // UID marker survives and main.dart finishes the interrupted exit on start.
    if (res.firebaseSignedOut && res.localCleanupComplete) {
      await PinService.completeForcedSignOut(expectedUid);
    }
    if (!mounted) return;
    if (!res.firebaseSignedOut) {
      _showError(
        isAmharic
            ? 'መውጣት አልተሳካም። እባክዎ እንደገና ይሞክሩ።'
            : 'Sign out failed. Please try again.',
      );
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginPage(notice: LoginNotice.tooManyPinAttempts),
      ),
      (route) => false,
    );
  }

  bool _recoveryOpening = false;

  /// O14 / O22: "Forgot PIN?" → real OTP for THIS account → new PIN.
  /// The current PIN is NOT deleted first: a failed, slow or abandoned OTP
  /// leaves the user where they were. Capture keeps running (lock ≠ logout).
  Future<void> _onForgotPin(bool isAmharic) async {
    if (_recoveryOpening) return;
    _recoveryOpening = true;
    try {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isAmharic ? 'የሚስጥር ቁጥር ዳግም ማስጀመር' : 'Reset PIN'),
          content: Text(
            isAmharic
                ? 'አዲስ የሚስጥር ቁጥር ለማውጣት በስልክ ቁጥርዎ የማረጋገጫ ኮድ (OTP) ይላክልዎታል። መቀጠል ይፈልጋሉ?'
                : 'To set a new PIN, we will verify your phone number with an OTP code. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isAmharic ? 'አይ' : 'Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isAmharic ? 'አዎ፣ ቀጥል' : 'Continue'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const LoginPage(pinRecovery: true)),
      );
    } finally {
      _recoveryOpening = false;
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
          duration: const Duration(seconds: 3),
        ),
      );
  }

  /// Background validation (runs after navigation)
  /// NON-BLOCKING: Allows offline usage, only acts on critical errors
  void _performBackgroundValidation(String uid, NavigatorState navigator) async {
    try {
      debugPrint('🔄 [PIN] Background validation started (non-blocking)');

      final validation = await GlobalErrorHandler.mandatorySilentValidation(
        uid,
      );

      // A role conflict is handled through the root navigator: this screen
      // is already gone after navigation, so `mounted` never let it run.
      // Other results keep their earlier gate (unchanged behaviour).
      final roleConflict = validation.affectedUser == 'role';
      if (validation.requiresAction &&
          (roleConflict ? navigator.mounted : mounted) &&
          FirebaseAuth.instance.currentUser?.uid == uid) {
        // User already on main screen - show dialog before redirecting
        await GlobalErrorHandler.handleValidationResult(
          roleConflict ? navigator.context : context,
          validation,
        );
      } else if (validation.hasChanges) {
        debugPrint('✅ [PIN] Local cache updated silently');
      }
    } catch (e) {
      // CRITICAL: Don't crash or logout on network errors
      debugPrint('⚠️ [PIN] Background validation failed (offline?): $e');
      // User continues using app with local cache (offline-first)
    }
  }

  /// §19: an owner whose shop is still in setup goes back to the setup page
  /// (also when this screen was opened by the app lock / login page).
  bool get _opensOwnerSetup =>
      widget.openOwnerSetup ||
      _forceOwnerSetup ||
      (AppSession.role == 'owner' && AppSession.shopSetupOpen);

  /// Set when the server said: shop in setup, or no shop yet.
  bool _forceOwnerSetup = false;

  /// FLOW B routing — reads AppSession.role and navigates with pushAndRemoveUntil
  /// so the PIN screen (and everything behind it) is fully removed from the stack.
  void _navigateAfterLogin() {
    // TODO: Replace with Firebase Auth / Firestore.
    final role = AppSession.role;
    debugPrint('[PinLoginScreen._navigateAfterLogin] role="$role"');

    if (role == 'owner' && _opensOwnerSetup) {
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
    } else if (role == 'owner') {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => OwnerMainScreen(
            language: AppSession.language,
            businessName: AppSession.businessName.isNotEmpty
                ? AppSession.businessName
                : 'የቢዝነስ አካውንት',
            ownerName: AppSession.fullName.isNotEmpty
                ? AppSession.fullName
                : 'ባለቤት',
          ),
        ),
        (route) => false,
      );
    } else if (role == 'employee' && widget.openEmployeeConnection) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => EmployeeConnectionPage(
            language: AppSession.language,
            employeeName: AppSession.fullName.isNotEmpty
                ? AppSession.fullName
                : AppSession.employeeName,
            employeePhone: AppSession.phoneNumber,
          ),
        ),
        (route) => false,
      );
    } else if (role == 'employee') {
      unawaited(_openEmployeeStart());
    } else {
      // Safety net: role not yet saved (e.g. app killed mid FLOW A).
      // Send to RoleSelectionPage so user can pick their role again.
      debugPrint(
        '[PinLoginScreen._navigateAfterLogin] role empty → RoleSelectionPage (safety net)',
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

  Widget _buildPinBox(int index) {
    final isFocused = _focusNodes[index].hasFocus;
    return Container(
      width: 55,
      height: 55,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _hasError
              ? AppColors.error
              : (isFocused ? AppColors.blue : AppColors.greyLight),
          width: isFocused ? 2 : 1.5,
        ),
      ),
      child: Center(
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 1,
          obscureText: true,
          obscuringCharacter: '●',
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.blue,
          ),
          decoration: const InputDecoration(
            counterText: '',
            border: InputBorder.none,
          ),
          onChanged: (v) => _onDigitChanged(v, index),
        ),
      ),
    );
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

    // BACK ON THE PIN UNLOCK SCREEN.
    // This screen is reached by pushReplacement from LoginPage (same
    // trusted device, no OTP) or from OTP verification, so there is
    // normally nothing meaningful below it. Back offers to leave the app
    // rather than dropping the user onto a half-dismantled stack. Coming
    // back in lands on LoginPage → same phone → this screen again.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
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
      backgroundColor: AppColors.white,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              SizedBox(height: MediaQuery.of(context).size.height * 0.12),
              Image.asset(
                'assets/logo.png',
                width: 85,
                height: 85,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 20),
              Text(
                isAmharic ? 'ወደ መለያዎ ይግቡ' : 'Login to your account',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.blue,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isAmharic ? 'የሚስጥር ቁጥር ያስገቡ' : 'Enter PIN',
                style: const TextStyle(fontSize: 14, color: AppColors.greyDark),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(4, (i) => _buildPinBox(i)),
              ),
              if (_hasError) ...[
                const SizedBox(height: 12),
                Text(
                  isAmharic ? 'የተሳሳተ ሚስጥር ቁጥር' : 'Incorrect PIN',
                  style: const TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 32),
              // ── Login button ──────────────────────────────────────────
              Container(
                width: double.infinity,
                height: 55,
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blue.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        _verifyPin(_controllers.map((c) => c.text).join()),
                    child: Center(
                      child: Text(
                        isAmharic ? 'ይግቡ' : 'Login',
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // ── Forgot PIN ────────────────────────────────────────────
              TextButton(
                onPressed: () => _onForgotPin(isAmharic),
                child: Text(
                  isAmharic ? 'የሚስጥር ቁጥር ረስተዋል?' : 'Forgot PIN?',
                  style: const TextStyle(
                    color: AppColors.blue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
