import 'dart:async';

import '../employee_screens/employee_start_route.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/core/app_colors.dart';
import '../services/pin_service.dart';
import '../services/pin_security_service.dart';
import '../services/app_session.dart';
import '../services/firebase_service.dart';
import '../services/notification_listener_service.dart';
import '../services/owner_device_session_service.dart';
import '../services/input_validator.dart';
import '../services/profile_fields.dart';
import 'role_selection_page.dart';
import '../owner_screens/owner_main_screen.dart';
import '../owner_screens/owner_dashboard/owner_dashboard_page.dart';

/// Forgot PIN Recovery Screen (V1 with Firestore Verifier)
///
/// FLOW:
/// 1. User already authenticated via OTP (Firebase Auth)
/// 2. User enters NEW PIN (old PIN is lost/forgotten)
/// 3. Reset Firestore verifier with new PBKDF2 hash
/// 4. Save new PIN locally
/// 5. Navigate to existing account (Owner/Employee)
///
/// SECURITY:
/// - Requires Firebase authenticated user (request.auth.uid)
/// - Existing security record must exist
/// - Cannot reset another user's PIN
/// - Resets failedAttempts and lockout
///
/// V1 LIMITATION:
/// - OTP alone proves phone ownership (considered sufficient for V1)
/// - V2 should add additional verification (email, security questions, etc.)
class ForgotPinScreen extends StatefulWidget {
  final String language;
  final String phoneNumber;
  final Map<String, dynamic> userProfile;

  const ForgotPinScreen({
    super.key,
    required this.language,
    required this.phoneNumber,
    required this.userProfile,
  });

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  final List<TextEditingController> _controllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(4, (_) => FocusNode());

  final List<TextEditingController> _confirmControllers = List.generate(
    4,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _confirmFocusNodes = List.generate(
    4,
    (_) => FocusNode(),
  );

  bool _hasError = false;
  bool _isResetting = false;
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
    for (var controller in _confirmControllers) {
      controller.dispose();
    }
    for (var node in _confirmFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _onPinChanged(String value, int index, bool isConfirm) {
    final controllers = isConfirm ? _confirmControllers : _controllers;
    final focusNodes = isConfirm ? _confirmFocusNodes : _focusNodes;

    if (value.length == 1 && index < 3) {
      focusNodes[index + 1].requestFocus();
    }

    // Auto-submit when confirm PIN complete
    if (isConfirm && index == 3 && value.isNotEmpty) {
      final confirmPin = _confirmControllers.map((c) => c.text).join();
      if (confirmPin.length == 4) {
        _resetPin();
      }
    }
  }

  void _resetPin() async {
    if (_isResetting) return;

    final isAmharic = widget.language == 'አማርኛ';

    final pin = _controllers.map((c) => c.text).join();
    final confirmPin = _confirmControllers.map((c) => c.text).join();

    // Validate
    if (pin.length != 4) {
      setState(() {
        _hasError = true;
        _errorMessage = isAmharic ? '4 አሃዝ PIN ያስገቡ' : 'Enter 4-digit PIN';
      });
      return;
    }

    if (confirmPin.length != 4) {
      setState(() {
        _hasError = true;
        _errorMessage = isAmharic ? 'PIN ያረጋግጡ' : 'Confirm PIN';
      });
      return;
    }

    if (pin != confirmPin) {
      setState(() {
        _hasError = true;
        _errorMessage = isAmharic ? 'PIN አይገናኝም' : 'PINs do not match';
      });
      _clearFields();
      return;
    }

    // ════════════════════════════════════════════════════════════
    // WEAK PIN VALIDATION (same rule as Profile Setup / Create PIN /
    // Change PIN - Forgot PIN creates a NEW PIN, so it must go through
    // the exact same weak-PIN check, not just length/confirm matching).
    // ════════════════════════════════════════════════════════════
    if (InputValidator.isWeakPIN(pin)) {
      setState(() {
        _hasError = true;
        _errorMessage = InputValidator.weakPinMessage(isAmharic: isAmharic);
      });
      _clearFields();
      return;
    }

    setState(() {
      _isResetting = true;
      _hasError = false;
      _errorMessage = null;
    });

    // A sign-out / account change during any await makes this run stale.
    final generation = AppSession.scopeGeneration;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception(isAmharic ? 'መለያ አልተረጋገጠም' : 'Not authenticated');
      }
      final uid = user.uid;
      bool stillCurrent() =>
          generation == AppSession.scopeGeneration &&
          FirebaseAuth.instance.currentUser?.uid == uid;

      final profile = widget.userProfile;
      final sameAccount = AppSession.authUid == user.uid;
      final role = (profile['role'] as String?) ?? '';
      final isOwner = role == 'owner';
      final keepLocalShop = sameAccount && AppSession.role == role;
      var candidateBusinessId = isOwner
          ? ProfileFields.businessId(
              profile,
              fallback: keepLocalShop ? AppSession.businessId : '',
            )
          : (keepLocalShop ? AppSession.businessId : '');
      var candidateBusinessName = isOwner
          ? ProfileFields.nonEmptyOr(
              profile['businessName'],
              keepLocalShop ? AppSession.businessName : '',
            )
          : (keepLocalShop ? AppSession.businessName : '');
      var needsSetup = false;
      if (isOwner) {
        if (candidateBusinessId.isNotEmpty) {
          needsSetup = keepLocalShop ? AppSession.shopSetupOpen : false;
        } else {
          final shop = await FirebaseService.findOwnerShopOnServer(uid);
          if (!stillCurrent() || shop.failed) {
            throw Exception(
              isAmharic
                  ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                  : 'Could not verify active device. Check your internet and try again.',
            );
          }
          if (shop.exists && shop.state == ShopSetupState.active) {
            candidateBusinessId = shop.businessId;
            if (candidateBusinessName.isEmpty) {
              candidateBusinessName = shop.businessName;
            }
            needsSetup = false;
          } else {
            if (shop.exists && shop.state == ShopSetupState.setup) {
              candidateBusinessId = shop.businessId;
              if (candidateBusinessName.isEmpty) {
                candidateBusinessName = shop.businessName;
              }
            }
            needsSetup = true;
          }
        }

        // PR 1: ask takeover confirmation BEFORE mutating the shared server PIN
        // so tapping [ተወው] leaves the active phone's PIN untouched.
        if (!mounted) return;
        final outcome = await OwnerDeviceSessionService.instance
            .ensureActiveAfterOtpPin(
              context,
              isAmharic: isAmharic,
              knownBusinessId: needsSetup ? '' : candidateBusinessId,
            );
        if (!mounted) return;
        if (outcome == OwnerActivationOutcome.cancelledSignedOut) {
          setState(() => _isResetting = false);
          return;
        }
        if (outcome == OwnerActivationOutcome.failed) {
          throw Exception(
            isAmharic ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።' : 'Could not verify active device. Check your internet and try again.',
          );
        }
      }

      // O14: online only. The server is changed and read back first; the
      // phone saves the new PIN only after that proof. Otherwise the
      // phone PIN is untouched and the user is told.
      final changed = await PinSecurityService.changePinOnline(
        pin,
        uid: uid,
        isCurrent: stillCurrent,
      );
      // Signed out / another account during the wait → stop.
      if (!stillCurrent()) {
        throw Exception(isAmharic ? 'መለያ አልተረጋገጠም' : 'Not authenticated');
      }
      if (!changed) {
        throw Exception(
          isAmharic
              ? 'PIN አልተቀየረም። ኔትወርክዎን አረጋግጠው እንደገና ይሞክሩ።'
              : 'PIN was not changed. Check your network and try again.',
        );
      }

      // Load existing profile into AppSession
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
      // This flow already verified OTP and saved the new PIN for this UID.
      // An earlier trusted sign-out must not block capture after recovery.
      if (!stillCurrent() || !await AppSession.finishTrustedExitAfterPin(uid)) {
        throw Exception(
          isAmharic
              ? 'መለያውን መመለስ አልተቻለም። ደግመው ይሞክሩ።'
              : 'Could not resume the account. Please try again.',
        );
      }

      if (needsSetup) {
        if (!mounted) return;
        setState(() => _isResetting = false);
        _openOwnerSetup();
        return;
      }

      // G1 / RDP-30: bind the native capture scope to this uid + business.
      if (AppSession.role == 'owner') {
        final bound = await AppSession.ensureOwnerCaptureScope();
        if (!mounted) return;
        if (!bound) {
          // Fail closed: no owner navigation without a valid capture scope.
          // The new PIN is already saved; a retry repeats it safely.
          throw Exception(
            isAmharic
                ? 'ክፍያ መቀበል መጀመር አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                : 'Payment capture could not be started. Please try again.',
          );
        }
        unawaited(
          NotificationListenerService.instance.initialize().catchError((
            Object e,
          ) {
            debugPrint(
              '[ForgotPin] notification listener init failed: ${e.runtimeType}',
            );
          }),
        );
        OwnerDeviceSessionService.instance.startWatchingActiveDevice();
      }

      debugPrint('✅ [ForgotPin] PIN reset & account restored');
      debugPrint('   Role: ${AppSession.role}');

      if (!mounted) return;
      setState(() => _isResetting = false);

      // Navigate to Main Screen
      _navigateToMainScreen();
    } catch (e) {
      if (!mounted) return;
      // Own messages are shown; timeouts / Firebase errors are not (no
      // technical text on screen).
      final own = e.toString().startsWith('Exception: ');
      setState(() {
        _isResetting = false;
        _hasError = true;
        _errorMessage = own
            ? e.toString().replaceAll('Exception: ', '')
            : (isAmharic
                  ? 'PIN መቀየር አልተቻለም። ኔትወርክዎን አረጋግጠው እንደገና ይሞክሩ።'
                  : 'Could not reset PIN. Check your network and try again.');
      });
      _clearFields();
    }
  }

  void _clearFields() {
    for (var controller in _controllers) {
      controller.clear();
    }
    for (var controller in _confirmControllers) {
      controller.clear();
    }
    // Fields are still disabled while a reset finishes; focus after rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes[0].requestFocus();
    });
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
      // Onboarding was never finished (role still 'pending' / empty).
      // The account is real and the PIN has just been re-established, so
      // resume at the step the user stopped at instead of dead-ending.
      debugPrint('[ForgotPin] Role not set ("$role") → RoleSelectionPage');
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
          onPressed: _isResetting ? null : () => Navigator.pop(context),
        ),
        title: Text(
          isAmharic ? 'PIN ይፍጠሩ' : 'Reset PIN',
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Keep the error and button above the keyboard on short screens.
              final errorMaxHeight = constraints.maxHeight * 0.4;
              final footerGap = _hasError && _errorMessage != null
                  ? ((constraints.maxHeight - errorMaxHeight - 50) / 3).clamp(
                      0.0,
                      16.0,
                    )
                  : 16.0;
              return Column(
                children: [
                  // Only the form scrolls; error + button stay pinned above the
                  // keyboard so they are always reachable.
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          const SizedBox(height: 20),
                          Text(
                            isAmharic
                                ? 'የመለያዎን ደህንነት ለመጠበቅ አዲስ 4 አሃዝ PIN ያዘጋጁ።'
                                : 'Create a new 4-digit PIN to secure your account.',
                            style: const TextStyle(
                              fontSize: 16,
                              color: Colors.black54,
                              height: 1.5,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 40),

                          // New PIN Entry
                          Text(
                            isAmharic ? 'አዲስ PIN' : 'New PIN',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: List.generate(
                              4,
                              (index) => _buildPinField(index, false),
                            ),
                          ),

                          const SizedBox(height: 32),

                          // Confirm PIN Entry
                          Text(
                            isAmharic ? 'PIN ያረጋግጡ' : 'Confirm PIN',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: List.generate(
                              4,
                              (index) => _buildPinField(index, true),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: footerGap),
                  // Error Message
                  if (_hasError && _errorMessage != null) ...[
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: errorMaxHeight),
                      child: SingleChildScrollView(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.greyLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                color: Colors.red.shade700,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: footerGap),
                  ],

                  // Reset Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isResetting ? null : _resetPin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.blue,
                        disabledBackgroundColor: Colors.grey.shade300,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isResetting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : Text(
                              isAmharic ? 'PIN ይቀይሩ' : 'Reset PIN',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  SizedBox(height: footerGap),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPinField(int index, bool isConfirm) {
    final controllers = isConfirm ? _confirmControllers : _controllers;
    final focusNodes = isConfirm ? _confirmFocusNodes : _focusNodes;

    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _hasError ? Colors.red : Colors.grey.shade300,
          width: 1.5,
        ),
      ),
      child: TextField(
        controller: controllers[index],
        focusNode: focusNodes[index],
        enabled: !_isResetting,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 1,
        obscureText: true,
        obscuringCharacter: '●',
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: AppColors.blue,
        ),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          border: InputBorder.none,
          counterText: '',
          contentPadding: EdgeInsets.zero,
        ),
        onChanged: (value) => _onPinChanged(value, index, isConfirm),
        onTap: () {
          if (_hasError) {
            setState(() {
              _hasError = false;
              _errorMessage = null;
            });
          }
        },
      ),
    );
  }
}
