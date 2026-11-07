import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart'; // MethodChannel, PlatformException
import '../../models/entitlements.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;

import '../owner_main_screen.dart';
import '../../auth_screens/login/login_page.dart';
import '../payment_premium_page.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../services/entitlements_service.dart';
import '../../services/firebase_service.dart';
import '../widgets/employees/invite_messages.dart';
import '../../services/input_validator.dart';
import 'owner_dashboard_texts.dart';
import 'owner_employee/employee_section.dart';
import 'widgets/business_name_card.dart';
import 'widgets/continue_button.dart';
import 'widgets/exit_confirm_dialog.dart';
import 'widgets/header_bar.dart';
import 'widgets/premium_dialog.dart';
import 'widgets/skip_warning_dialog.dart';

/// የዳሽቦርዱ ሁለት የተለያዩ actions።
///
/// አንድ field ሁለቱንም ጥያቄዎች ይመልሳል፦ "አሁን የሚሰራ action አለ?" እና
/// "የትኛው ቁልፍ spinner ማሳየት አለበት?" — ስለዚህ Skip እና Continue
/// የloading state አይጋሩም።
enum _DashboardAction { skip, continueSetup }

class OwnerDashboardPage extends StatefulWidget {
  final String language;
  final String businessName;
  final String ownerName;

  const OwnerDashboardPage({
    super.key,
    required this.language,
    required this.ownerName,
    this.businessName = '',
  });

  @override
  State<OwnerDashboardPage> createState() => _OwnerDashboardPageState();
}

class _OwnerDashboardPageState extends State<OwnerDashboardPage> {
  final _entitlementsService = EntitlementsService();
  late final int _premiumSessionGeneration;
  late final String _premiumSessionUid;

  bool get _hasCurrentPremiumSession =>
      _premiumSessionUid.isNotEmpty &&
      _premiumSessionGeneration == AppSession.scopeGeneration &&
      AppSession.role == 'owner' &&
      AppSession.authUid == _premiumSessionUid &&
      FirebaseAuth.instance.currentUser?.uid == _premiumSessionUid;

  Entitlements get _scopedEntitlements {
    try {
      return _hasCurrentPremiumSession
          ? _entitlementsService.currentForBusiness(AppSession.businessId)
          : Entitlements.free;
    } catch (e) {
      debugPrint('[OwnerDashboardPage] entitlement read failed: ${e.runtimeType}');
      return Entitlements.free;
    }
  }

  void _initScopedEntitlements() {
    try {
      final businessId = AppSession.businessId.trim();
      if (_hasCurrentPremiumSession && businessId.isNotEmpty) {
        // Starts the shared listener; does not imply the grant has loaded.
        _entitlementsService.init(businessId);
      }
    } catch (e) {
      debugPrint('[OwnerDashboardPage] entitlement init failed: ${e.runtimeType}');
    }
  }

  late final TextEditingController _businessNameController;
  final List<Map<String, dynamic>> _employees = [];
  StreamSubscription<List<Map<String, dynamic>>>? _connectionSubscription;

  // ✅ Rule 24 & UI/UX: In-flight guard to prevent duplicate submissions.
  // Skip and Continue stay mutually exclusive, but each owns its own spinner
  // so pressing Skip never puts the Continue button into a loading state.
  _DashboardAction? _activeAction;

  // Set once navigation has been handed to the Navigator, so a late tap during
  // the route transition cannot push a second screen.
  bool _hasNavigated = false;

  bool get _isSkipSubmitting => _activeAction == _DashboardAction.skip;
  bool get _isContinueSubmitting =>
      _activeAction == _DashboardAction.continueSetup;

  /// True when no new action may start — one is already running, or we have
  /// already left this screen.
  bool get _isLocked => _activeAction != null || _hasNavigated;

  String _t(String key) => OwnerDashboardTexts.get(widget.language, key);

  @override
  void initState() {
    super.initState();
    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    _initScopedEntitlements();
    // Owner 2026-11-07: a new owner may invite from this page before ever
    // reaching OwnerMainScreen; mark the number here too (no-op once done).
    unawaited(FirebaseService.ensureOwnerPhoneEntry());
    _businessNameController = TextEditingController(text: widget.businessName);
    _employees.add({'controller': TextEditingController(), 'status': 'input'});
    _startListeningToConnections();
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    for (var emp in _employees) {
      (emp['controller'] as TextEditingController).dispose();
    }
    _connectionSubscription?.cancel();
    super.dispose();
  }

  /// ✅ NEW: Listen to connection updates in real-time
  void _startListeningToConnections() {
    final user = FirebaseService.currentUser;
    if (user == null) return;

    _connectionSubscription = FirebaseService.listenToOwnerConnections(user.uid)
        .listen(
          (connections) {
            if (!mounted) return;

            // Update employee status based on Firestore data
            for (var emp in _employees) {
              final phoneNumber = emp['phoneNumber'] as String?;
              if (phoneNumber == null) continue;

              // Find matching connection
              final connection = connections.firstWhere(
                (c) => c['employeePhoneNumber'] == phoneNumber,
                orElse: () => <String, dynamic>{},
              );

              if (connection.isNotEmpty) {
                final status = connection['status'] as String;
                final employeeName = connection['employeeName'] as String?;

                setState(() {
                  emp['requestId'] = connection['id'];

                  if (status == 'accepted' && employeeName != null) {
                    emp['status'] = 'connected';
                    emp['employeeName'] = employeeName; // ✅ Auto-fill name!
                  } else if (status == 'pending') {
                    emp['status'] = 'pending';
                  } else if (status == 'rejected' || status == 'cancelled') {
                    emp['status'] = 'input';
                    emp['requestId'] = null;
                  }
                });
              }
            }
          },
          onError: (error) {
            print('🔴 Firebase Stream Error: ${error.runtimeType}');
          },
        );
  }

  void _showSnack(String message, {Color color = Colors.redAccent}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ============================================================
  // ሎጂክ / STATE (Firebase Firestore ስናገናኝ የሚነካካው ሁሉ እዚህ ብቻ ነው)
  // ============================================================

  void _sendRequest(int index) async {
    TextEditingController controller = _employees[index]['controller'];
    String phone = controller.text.trim();

    // Validate using InputValidator service
    if (!InputValidator.isValidEthiopianPhone(phone)) {
      _showSnack(_t('error_phone'));
      return;
    }

    // ✅ FIX: Format phone with +251 prefix for Firebase
    phone = InputValidator.formatPhoneInternational(phone);

    FocusScope.of(context).unfocus();
    setState(() {
      _employees[index]['status'] = 'pending';
    });

    // ✅ FIREBASE: Create connection request in Firestore
    final user = FirebaseService.currentUser;
    if (user == null) {
      _showSnack(
        widget.language == 'አማርኛ' ? 'እባክዎ እንደገና ይግቡ' : 'Please login again',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }

    final businessName = InputValidator.sanitizeBusinessName(
      _businessNameController.text.trim(),
    );
    if (!InputValidator.isValidBusinessName(businessName)) {
      _showSnack(_t('error_business_name'));
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }

    // ✅ READ-THROUGH CACHE: Resilient phone retrieval (Rule 24: Cost Control)
    // Step A → B → C fallback hierarchy with automatic caching
    print(
      '📞 [OwnerDashboard] Retrieving owner phone via read-through cache...',
    );
    final ownerPhone = await FirebaseService.getOwnerPhone(user.uid);

    if (ownerPhone == null || ownerPhone.isEmpty) {
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'የስልክ ቁጥር አልተገኘም'
            : 'Phone number not found',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }
    print('   ✅ Owner phone resolved');

    // An owner cannot invite themselves as an employee. Checked here (before
    // any Firestore writes) so the mistake is caught instantly; the service
    // layer repeats this check server-side as defense in depth.
    if (phone == ownerPhone) {
      if (!mounted) return;
      _showSnack(_t('error_self_connection'));
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }

    // A connection must always belong to a registered business. This creates
    // the business on the first employee request and reuses it thereafter.
    try {
      final businessId = await FirebaseService.createOwnerBusiness(
        ownerUid: user.uid,
        businessName: businessName,
        ownerPhoneNumber: ownerPhone,
      );
      AppSession.businessName = businessName;
      AppSession.businessId = businessId;
      await AppSession.save();
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ንግድዎን መመዝገብ አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
            : 'Unable to register your business. Please try again.',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }

    final requestId = await FirebaseService.createConnectionRequest(
      ownerUid: user.uid,
      ownerName: widget.ownerName,
      ownerBusinessName: businessName,
      ownerPhoneNumber: ownerPhone,
      employeePhoneNumber: phone,
    );

    // O107: no ids, names or phone numbers in logs.
    print('🔍 [OwnerDashboard] createConnectionRequest finished');

    if (requestId == null) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ'
            : 'An error occurred, please try again',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == FirebaseService.inviteSelfConnected) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ይህ ሰራተኛ አስቀድሞ ከእርስዎ ጋር ተገናኝቷል'
            : 'This employee is already connected to you',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == FirebaseService.inviteOtherConnected) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ይህ ሰራተኛ ከሌላ ባለቤት ጋር ተገናኝቷል'
            : 'This employee is already connected to another owner',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == FirebaseService.inviteTooMany) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ይህ ሰራተኛ ብዙ ግብዣዎች አሉት። ሰራተኛው የማይፈልጋቸውን ግብዣዎች ውድቅ እስኪያደርግ ይጠብቁ፣ ከዚያ እንደገና ይሞክሩ።'
            : 'This employee has too many invitations. Wait until the employee declines the ones not wanted, then try again.',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == FirebaseService.inviteLookupLimit ||
        requestId == FirebaseService.inviteCheckFailed ||
        requestId == FirebaseService.inviteNotEligible) {
      // Without these branches a new code fell into "request sent" below.
      if (!mounted) return;
      _showSnack(inviteFailureText(requestId, widget.language == 'አማርኛ')!.text);
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == FirebaseService.inviteNetworkError) {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
            : 'Weak or no internet. Please check your network and try again.',
      );
      setState(() {
        _employees[index]['status'] = 'input';
        // A write sent just before the network dropped can still arrive;
        // the listener then marks this row by phone.
        _employees[index]['phoneNumber'] = phone;
      });
    } else if (requestId == 'SELF_CONNECTION') {
      // Defense in depth: the service layer rejected a self-connection that
      // slipped past the client-side check above (e.g. a stale ownerPhone).
      if (!mounted) return;
      _showSnack(_t('error_self_connection'));
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else {
      // ✅ SUCCESS - Show confirmation message
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ጥያቄዎ ተልኳል፣ ሰራተኛዎ እስኪቀበል ይጠብቁ'
            : 'Request sent, waiting for employee to accept',
        color: AppColors.success, // Green success color
      );
      setState(() {
        _employees[index]['requestId'] = requestId;
        _employees[index]['phoneNumber'] = phone;
      });
    }
  }

  void _cancelRequest(int index) async {
    final requestId = _employees[index]['requestId'];
    if (requestId == null) {
      setState(() {
        _employees[index]['status'] = 'input';
      });
      return;
    }

    // ✅ FIREBASE: Cancel connection request in Firestore
    final success = await FirebaseService.cancelConnectionRequest(requestId);

    if (!mounted) return;

    if (success) {
      _showSnack(
        widget.language == 'አማርኛ' ? 'ጥያቄው ተሰርዟል' : 'Request cancelled',
      );
      setState(() {
        _employees[index]['status'] = 'input';
        _employees[index]['requestId'] = null;
      });
    } else {
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'መሰረዝ አልተሳካም፣ እባክዎ እንደገና ይሞክሩ'
            : 'Failed to cancel, please try again',
      );
    }
  }

  // O43 / D9: employee limit comes from Entitlements (Free 1 · Premium 2),
  // never from hardcoded numbers or the legacy PaymentLimitService flag.
  void _addEmployeeSlot() {
    _initScopedEntitlements();
    final limit = _scopedEntitlements.maxEmployees;

    if (_employees.length < limit) {
      setState(() {
        _employees.add({
          'controller': TextEditingController(),
          'status': 'input',
        });
      });
    } else {
      showPremiumDialog(
        context: context,
        title: _t('premium_title'),
        message: _t('premium_message'),
        laterLabel: _t('later'),
        subscribeLabel: _t('premium_subscribe'),
        onSubscribe: () {
          // Dialog ሲዘጋ ወደ Premium upgrade ፔጅ ይሄዳል
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PaymentPremiumPage(
                isAmharic: widget.language == 'አማርኛ',
                onFinished: () => Navigator.of(context).pop(),
              ),
            ),
          );
        },
      );
    }
  }

  // ════════════════════════════════════════════════════════════
  // SKIP ACTION — "ለጊዜው ዝለል"
  //
  // Skips the employee setup only. It MUST NOT call _onContinuePressed(),
  // MUST NOT run the Continue employee gate, and MUST NOT use the Continue
  // submission state.
  // ════════════════════════════════════════════════════════════
  Future<void> _onSkipPressed() async {
    if (_isLocked) return;

    final sanitizedName = _validatedBusinessName();
    if (sanitizedName == null) return;

    final shouldSkipEmployeeSetup = await showSkipWarningDialog(
      context: context,
      title: _t('skip_title'),
      message: _t('skip_message'),
      backLabel: _t('skip_back'),
      continueLabel: _t('skip_continue'),
    );

    if (!mounted || !shouldSkipEmployeeSetup) return;

    // Skip persists the business and goes straight to the main screen.
    await _persistBusinessAndOpenMainScreen(
      action: _DashboardAction.skip,
      sanitizedName: sanitizedName,
    );
  }

  // ════════════════════════════════════════════════════════════
  // CONTINUE ACTION — "እሺ ቀጥል"
  //
  // Requires a connected employee. It MUST NOT call _onSkipPressed().
  // ════════════════════════════════════════════════════════════
  Future<void> _onContinuePressed() async {
    if (_isLocked) return;

    final sanitizedName = _validatedBusinessName();
    if (sanitizedName == null) return;

    // Continue-only gate: at least one employee must have accepted the
    // connection request. Skip deliberately has no equivalent check.
    final hasConnectedEmployee = _employees.any(
      (employee) => employee['status'] == 'connected',
    );

    if (!hasConnectedEmployee) {
      _showSnack(_t('need_employee'));
      return;
    }

    await _persistBusinessAndOpenMainScreen(
      action: _DashboardAction.continueSetup,
      sanitizedName: sanitizedName,
    );
  }

  /// Trims, sanitizes and validates the typed business name.
  ///
  /// Returns `null` (after showing the matching error) when it is unusable, so
  /// both actions reject the same bad input in exactly the same way.
  String? _validatedBusinessName() {
    final typed = _businessNameController.text.trim();

    if (typed.isEmpty) {
      _showSnack(_t('error_business_name'));
      return null;
    }

    // Sanitize business name (XSS prevention)
    final sanitized = InputValidator.sanitizeBusinessName(typed);

    if (!InputValidator.isValidBusinessName(sanitized)) {
      _showSnack(_t('error_business_name_short'));
      return null;
    }

    return sanitized;
  }

  // ════════════════════════════════════════════════════════════
  // SHARED BUSINESS PERSISTENCE
  //
  // Called by _onSkipPressed() and _onContinuePressed(). The two action
  // handlers never call each other — they only share this helper.
  // ════════════════════════════════════════════════════════════
  /// Persists the business, mirrors the id to the native layer and opens the
  /// Owner Main Screen.
  ///
  /// [action] decides which button shows the spinner, so the two flows never
  /// bleed submission state into each other.
  Future<void> _persistBusinessAndOpenMainScreen({
    required _DashboardAction action,
    required String sanitizedName,
  }) async {
    if (_isLocked) return;

    final logTag = action == _DashboardAction.skip ? 'Skip' : 'Continue';

    setState(() {
      _activeAction = action;
    });

    try {
      final user = FirebaseService.currentUser;
      if (user == null) {
        if (mounted) {
          _showSnack(
            widget.language == 'አማርኛ' ? 'የተጠቃሚ መረጃ አልተገኘም' : 'User not found',
          );
        }
        return;
      }

      print('📞 [$logTag] Retrieving owner phone...');
      final ownerPhone = await FirebaseService.getOwnerPhone(user.uid);

      if (ownerPhone == null || ownerPhone.isEmpty) {
        if (mounted) {
          _showSnack(
            widget.language == 'አማርኛ'
                ? 'የስልክ ቁጥር አልተገኘም'
                : 'Phone number not found',
          );
        }
        return;
      }
      print('   ✅ Phone resolved');

      print('🏢 [$logTag] Creating business...');
      final businessId = await FirebaseService.createOwnerBusiness(
        ownerUid: user.uid,
        businessName: sanitizedName,
        ownerPhoneNumber: ownerPhone,
      );

      print('✅ [$logTag] Business ID: $businessId');

      // Keep the typed business name for the next screen and the next launch.
      AppSession.businessName = sanitizedName;
      AppSession.businessId = businessId;
      await AppSession.save();

      // Send to Native Kotlin (non-fatal)
      try {
        const platform = MethodChannel(
          'com.example.paybirr/notification_listener',
        );
        await platform.invokeMethod('setBusinessId', {
          'businessId': businessId,
        });
        print('   ✅ Native notified');
      } catch (e) {
        print('   ⚠️ Native notification failed: $e');
      }

      if (!mounted) return;

      // Latch before navigating so a tap during the route transition cannot
      // push a second Owner Main Screen.
      _hasNavigated = true;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => OwnerMainScreen(
            language: widget.language,
            businessName: sanitizedName,
            ownerName: widget.ownerName,
          ),
        ),
      );
    } on FirebaseException catch (e) {
      print('❌ [$logTag Firebase Error] ${e.code}');
      String errorMessage;
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        errorMessage = widget.language == 'አማርኛ'
            ? 'ኢንተርኔት ግንኙነት የለም። እባክዎ WiFi ወይም ሞባይል ዳታ ያብሩ።'
            : 'No internet connection. Please enable WiFi or mobile data.';
      } else if (e.code == 'permission-denied') {
        errorMessage = widget.language == 'አማርኛ'
            ? 'የመዳረሻ ችግር። እባክዎ እንደገና ይግቡ።'
            : 'Permission denied. Please sign in again.';
      } else {
        errorMessage = widget.language == 'አማርኛ'
            ? 'የFirebase ስህተት፡ ${e.code}'
            : 'Firebase error: ${e.code}';
      }
      if (mounted) _showSnack(errorMessage);
    } on PlatformException catch (e) {
      print('❌ [$logTag Platform Error] ${e.code}');
      if (mounted) {
        _showSnack(
          widget.language == 'አማርኛ'
              ? 'የስርዓት ችግር። እባክዎ እንደገና ይሞክሩ።'
              : 'System error. Please try again.',
        );
      }
    } catch (e) {
      print('❌ [$logTag Unexpected Error] ${e.runtimeType}');
      if (mounted) {
        _showSnack(
          widget.language == 'አማርኛ'
              ? 'ስህተት አጋጥሟል። እባክዎ ኢንተርኔት ግንኙነትዎን ያረጋግጡ።'
              : 'Error occurred. Please check your internet connection.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _activeAction = null;
        });
      }
    }
  }

  // ============================================================
  // UI / BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        // BACK AFTER OTP (business registration step).
        // Identity is already established by real Firebase Phone Auth, so
        // back must never walk into the OTP/login stack. Two cases:
        //
        //  1. Reached from RoleSelectionPage during onboarding (canPop) →
        //     go back one step to role selection, which is the only
        //     backwards move allowed after verification.
        //  2. Opened directly as the startup destination (main.dart routes
        //     an owner with no businessId here, nothing below on the
        //     stack) → offer to leave the app. On the next launch the user
        //     lands on LoginPage, enters the same number, and — being the
        //     same trusted device with a local PIN — unlocks with the PIN
        //     and is returned right here. No OTP is re-sent.
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
          return;
        }

        // Review 2026-11-07: closing the app here was a trap (every start
        // came back to this page). Offer a full sign-out to the login page.
        final am = widget.language == 'አማርኛ';
        final signOut = await showExitConfirmDialog(
          context: context,
          title: am
              ? 'ከአካውንቱ ወጥተው ወደ መግቢያ ገጽ መመለስ ይፈልጋሉ?'
              : 'Sign out and go back to the login page?',
          yesLabel: am ? 'አዎ፣ ውጣ' : 'Yes, sign out',
          noLabel: _t('exit_cancel'),
        );
        if (!signOut || !context.mounted) return;
        final result = await AppSession.signOutFully();
        if (!context.mounted) return;
        if (!result.firebaseSignedOut) {
          _showSnack(
            am
                ? 'መውጣት አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                : 'Could not sign out. Please try again.',
          );
          return;
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      },
      child: Scaffold(
        backgroundColor: AppColors.greyBackground,
        body: SafeArea(
          child: Column(
            children: [
              HeaderBar(
                title: _t('header_title'),
                onSkip: _onSkipPressed,
                skipLabel: _t('skip'),
                // ✅ Skip owns this spinner — never the Continue button's.
                isLoading: _isSkipSubmitting,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    children: [
                      BusinessNameCard(
                        controller: _businessNameController,
                        title: _t('business_name_title'),
                        hint: _t('business_name_hint'),
                      ),
                      const SizedBox(height: 20),
                      EmployeeSection(
                        employees: _employees,
                        t: _t,
                        onSendRequest: _sendRequest,
                        onCancelRequest: _cancelRequest,
                        onAddEmployee: _addEmployeeSlot,
                      ),
                    ],
                  ),
                ),
              ),
              // ***** ከታች ቋሚ የሆነው "እሺ ቀጥል" ቁልፍ *****
              Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: ContinueButton(
                  label: _t('ok_continue'),
                  onPressed: _onContinuePressed,
                  // ✅ Only the Continue flow drives this spinner.
                  isLoading: _isContinueSubmitting,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
