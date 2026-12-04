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
import '../../services/owner_device_session_service.dart';
import '../../services/sim_lock_service.dart';
import '../widgets/employees/invite_flow.dart';
import '../../auth_screens/role_selection_page.dart';
import '../../services/global_error_handler.dart';
import '../../services/input_validator.dart';
import 'owner_dashboard_texts.dart';
import 'owner_employee/employee_section.dart';
import 'widgets/business_name_card.dart';
import 'widgets/continue_button.dart';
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

  // §19: Back is asking the server whether the setup may be left.
  bool _leaving = false;
  // §19: rows of an earlier setup are restored once from the listener.
  bool _rowsRestored = false;

  bool get _isSkipSubmitting => _activeAction == _DashboardAction.skip;
  bool get _isContinueSubmitting =>
      _activeAction == _DashboardAction.continueSetup;

  /// True when no new action may start — one is already running, or we have
  /// already left this screen.
  bool get _isLocked => _activeAction != null || _hasNavigated || _leaving;

  String _t(String key) => OwnerDashboardTexts.get(widget.language, key);

  @override
  void initState() {
    super.initState();
    _premiumSessionGeneration = AppSession.scopeGeneration;
    _premiumSessionUid =
        FirebaseAuth.instance.currentUser?.uid ?? AppSession.authUid;
    _initScopedEntitlements();
    _businessNameController = TextEditingController(text: widget.businessName);
    _employees.add({'controller': TextEditingController(), 'status': 'input'});
    // Review §19: rows are restored only for a setup from an earlier visit;
    // a page opened without a shop never restores (its own first invite
    // would otherwise show twice).
    _rowsRestored = AppSession.businessId.isEmpty;
    _startListeningToConnections();
    unawaited(_resumeSetup());
  }

  /// §19: reopened with a shop from an earlier setup (swipe away, reboot,
  /// new login). The server decides: an employee joined meanwhile (or
  /// Continue/Skip on another phone) → the main screen after the same steps
  /// as Continue; the setup was left on another phone → only the name stays.
  /// Offline: nothing changes here; Back / Continue ask the server again.
  Future<void> _resumeSetup() async {
    final uid = FirebaseService.currentUserId;
    final businessId = AppSession.businessId;
    if (uid == null || businessId.isEmpty) return;
    final generation = AppSession.scopeGeneration;
    try {
      final shop = await FirebaseService.findOwnerShopOnServer(uid);
      if (!mounted ||
          shop.failed ||
          generation != AppSession.scopeGeneration ||
          FirebaseService.currentUserId != uid ||
          AppSession.businessId != businessId) {
        return;
      }
      if (shop.exists &&
          shop.businessId == businessId &&
          shop.state == ShopSetupState.active) {
        final name = InputValidator.sanitizeBusinessName(
          _businessNameController.text.trim().isEmpty
              ? shop.businessName
              : _businessNameController.text.trim(),
        );
        // Not while Back's dialog or another action is open (_isLocked).
        await _persistBusinessAndOpenMainScreen(
          action: _DashboardAction.continueSetup,
          sanitizedName: name,
        );
      } else if (!shop.exists || shop.state == ShopSetupState.abandoned) {
        AppSession.businessId = '';
        AppSession.shopSetupOpen = false;
        await AppSession.save();
      }
    } catch (e) {
      print('⚠️ [OwnerDashboard] setup resume failed: ${e.runtimeType}');
    }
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
            _restoreSetupRows(connections);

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

  /// §19: after a reopen the rows start empty; invitations of this setup
  /// shop (waiting or joined) come back once, each number only once.
  void _restoreSetupRows(List<Map<String, dynamic>> connections) {
    if (_rowsRestored) return;
    final businessId = AppSession.businessId;
    // An empty list may be an offline cache: wait for a real answer.
    if (businessId.isEmpty || connections.isEmpty) return;
    _rowsRestored = true;
    final shown = _employees
        .map((e) => e['phoneNumber'] as String?)
        .whereType<String>()
        .toSet();
    final restored = <Map<String, dynamic>>[];
    for (final c in connections) {
      final status = c['status'] as String?;
      final phone = c['employeePhoneNumber'] as String?;
      if (c['ownerBusinessId'] != businessId ||
          phone == null ||
          (status != 'pending' && status != 'accepted') ||
          !shown.add(phone)) {
        continue;
      }
      restored.add({
        'controller': TextEditingController(text: phoneDigitsOf(phone)),
        'status': status == 'accepted' ? 'connected' : 'pending',
        'requestId': c['id'],
        'phoneNumber': phone,
        if (c['employeeName'] != null) 'employeeName': c['employeeName'],
      });
    }
    if (restored.isEmpty) return;
    setState(() {
      // An untouched empty first row makes room for the restored ones.
      final first = _employees.isNotEmpty ? _employees.first : null;
      if (first != null &&
          first['status'] == 'input' &&
          first['phoneNumber'] == null &&
          (first['controller'] as TextEditingController).text.trim().isEmpty) {
        (first['controller'] as TextEditingController).dispose();
        _employees.removeAt(0);
      }
      _employees.insertAll(0, restored);
    });
  }

  void _showSnack(String message, {Color color = AppColors.black}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(color: Colors.white)),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  // ============================================================
  // ሎጂክ / STATE (Firebase Firestore ስናገናኝ የሚነካካው ሁሉ እዚህ ብቻ ነው)
  // ============================================================

  void _sendRequest(int index) async {
    final row = _employees[index];
    if (row['sending'] == true) return; // double tap: one request only
    final am = widget.language == 'አማርኛ';
    final TextEditingController controller = row['controller'];
    final businessName = InputValidator.sanitizeBusinessName(
      _businessNameController.text.trim(),
    );
    if (!InputValidator.isValidBusinessName(businessName)) {
      _showSnack(_t('error_business_name'));
      return;
    }
    FocusScope.of(context).unfocus();
    // Review §19: the number is known before the write, so the listener's
    // early (local) event matches this row instead of adding another.
    final typedPhone = normalizeInvitePhone(controller.text);
    setState(() {
      row['sending'] = true;
      if (typedPhone != null) row['phoneNumber'] = typedPhone;
    });

    InviteOutcome outcome;
    try {
      // Owner 2026-11-07: the same flow and answers as the employees page.
      // The shop is created first (createOwnerBusiness reuses an existing
      // one, so a retry never makes a second shop; it also makes the owner
      // role final). The typed number stays in the field on any failure.
      outcome = await sendEmployeeInvitation(
        isAmharic: am,
        rawPhone: controller.text,
        ownerName: widget.ownerName,
        shopName: businessName,
        resolveBusinessId: (uid, ownerPhone) async {
          // §19: the shop is created in setup (no payment work yet).
          final shop = await FirebaseService.createOwnerBusiness(
            ownerUid: uid,
            businessName: businessName,
            ownerPhoneNumber: ownerPhone,
            ownerName: widget.ownerName,
            activate: false,
          );
          AppSession.businessName = businessName;
          AppSession.businessId = shop.businessId;
          AppSession.shopSetupOpen = !shop.active;
          await AppSession.save();
          return shop.businessId;
        },
      );
    } on RoleLockException catch (e) {
      if (mounted) setState(() => row['sending'] = false);
      await _handleRoleLockFailure(e.choice);
      return;
    } on FirebaseException catch (e) {
      final network = e.code == 'unavailable' || e.code == 'deadline-exceeded';
      outcome = InviteOutcome.failed(
        network
            ? (am
                  ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
                  : 'Weak or no internet. Please check your network and try again.')
            : (am
                  ? 'ንግድዎን መመዝገብ አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
                  : 'Unable to register your business. Please try again.'),
      );
    } catch (e) {
      print('❌ [OwnerDashboard] invite failed: ${e.runtimeType}');
      outcome = InviteOutcome.failed(
        am
            ? 'ንግድዎን መመዝገብ አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
            : 'Unable to register your business. Please try again.',
      );
    }
    if (!mounted) return;
    final phone = normalizeInvitePhone(controller.text) ?? '';
    setState(() {
      row['sending'] = false;
      switch (outcome.kind) {
        case InviteKind.sent:
        case InviteKind.alreadyPending:
          row['status'] = 'pending';
          row['requestId'] = outcome.connectionId;
          row['phoneNumber'] = phone;
        case InviteKind.failed:
          row['status'] = 'input';
          // A write sent just before the network dropped can still arrive;
          // the listener then marks this row by phone.
          row['phoneNumber'] = phone;
      }
    });
    switch (outcome.kind) {
      case InviteKind.sent:
        _showSnack(inviteSentText(am), color: AppColors.success);
      case InviteKind.alreadyPending:
        _showSnack(inviteAlreadyPendingText(am), color: AppColors.pending);
      case InviteKind.failed:
        _showSnack(outcome.message);
    }
  }

  /// The role could not be made final at the shop step (owner 2026-11-07).
  Future<void> _handleRoleLockFailure(RoleChoice choice) async {
    if (!mounted) return;
    final am = widget.language == 'አማርኛ';
    switch (choice.state) {
      case RoleChoiceState.otherRole:
        // An accept landed first (another phone / delayed answer): this
        // number is an employee now. Explain, sign out, back to login.
        await GlobalErrorHandler.showRoleTakenDialog(
          context,
          choice.serverRole,
        );
        final result = await AppSession.signOutFully();
        if (!mounted || !result.firebaseSignedOut) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      case RoleChoiceState.network:
        _showSnack(
          am
              ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
              : 'Weak or no internet. Please check your network and try again.',
        );
      case RoleChoiceState.refused:
      case RoleChoiceState.saved:
        _showSnack(
          am
              ? 'ሱቁን መመዝገብ አልተቻለም (ኮድ ${choice.code})። እባክዎ ይህን ኮድ ለድጋፍ ይንገሩ።'
              : 'The shop could not be registered (code ${choice.code}). Please tell support this code.',
        );
    }
  }

  // Owner 2026-11-08: like "send", cancel waits for the server (spinner on
  // the card, row stays "pending"). The server change is all-or-nothing, so
  // a failed answer never hides a cancel that lands later.
  void _cancelRequest(int index) async {
    final row = _employees[index];
    if (row['cancelling'] == true) return; // double tap: one request only
    final requestId = row['requestId'];
    if (requestId == null) {
      setState(() {
        row['status'] = 'input';
      });
      return;
    }

    setState(() => row['cancelling'] = true);
    final success = await FirebaseService.cancelConnectionRequest(requestId);
    if (!mounted) return;
    setState(() => row['cancelling'] = false);

    if (success) {
      _showSnack(
        widget.language == 'አማርኛ' ? 'ጥያቄው ተሰርዟል' : 'Request cancelled',
        color: AppColors.success,
      );
      setState(() {
        row['status'] = 'input';
        row['requestId'] = null;
      });
    } else {
      // Not cancelled (or not confirmed): the row stays as the server has it.
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ጥያቄው አልተሰረዘም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
            : 'The request was not cancelled. Check your internet and try again.',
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

    // Owner 2026-11-08: a joined employee needs no warning; waiting
    // invitations get their own words (they move on to the Employees page —
    // the same server invitation, nothing is copied).
    final prompt = skipPrompt(
      anyConnected: _employees.any((e) => e['status'] == 'connected'),
      anyPending: _employees.any((e) => e['status'] == 'pending'),
    );
    if (prompt != SkipPrompt.none) {
      final waiting = prompt == SkipPrompt.invitesWaiting;
      final shouldSkipEmployeeSetup = await showSkipWarningDialog(
        context: context,
        title: _t(waiting ? 'skip_waiting_title' : 'skip_title'),
        message: _t(waiting ? 'skip_waiting_message' : 'skip_message'),
        backLabel: _t('skip_back'),
        continueLabel: _t('skip_continue'),
      );
      if (!mounted || !shouldSkipEmployeeSetup) return;
    }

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
      // §19: Continue/Skip makes the shop active (final).
      // PR 1: do NOT arm native capture inside createOwnerBusiness yet —
      // confirm active-device ownership via ensureActiveAfterOtpPin first.
      final shop = await FirebaseService.createOwnerBusiness(
        ownerUid: user.uid,
        businessName: sanitizedName,
        ownerPhoneNumber: ownerPhone,
        ownerName: widget.ownerName,
        activate: true,
        armNativeCapture: false,
      );
      final businessId = shop.businessId;

      // PR 1: if two phones entered setup concurrently and the other phone
      // already created/claimed the shop, confirm takeover before binding
      // native capture scope.
      if (!mounted) return;
      final activation = await OwnerDeviceSessionService.instance
          .ensureActiveAfterOtpPin(
            context,
            isAmharic: widget.language == 'አማርኛ',
            knownBusinessId: businessId,
          );
      if (!mounted) return;
      if (activation == OwnerActivationOutcome.cancelledSignedOut) {
        return;
      }
      if (activation == OwnerActivationOutcome.failed) {
        _showSnack(
          widget.language == 'አማርኛ'
              ? 'የመለያ ደህንነት ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
              : 'Could not verify active device. Check your internet and try again.',
        );
        return;
      }

      print('✅ [$logTag] Business ready');

      // Keep the typed business name for the next screen and the next launch.
      AppSession.businessName = sanitizedName;
      AppSession.businessId = businessId;
      AppSession.shopSetupOpen = false;
      await AppSession.save();

      // PR 2 SIM lock: a new owner's SIMs are registered once (an OTP login
      // already replaced the list before reaching shop setup).
      if (!mounted) return;
      await SimLockService.instance.prepareForCapture(
        context,
        afterOtp: false,
        isAmharic: widget.language == 'አማርኛ',
      );
      if (!mounted) return;

      // G1: bind UID-bound native capture scope before opening OwnerMainScreen.
      final bound = await AppSession.ensureOwnerCaptureScope();
      if (!mounted) return;
      if (!bound) {
        _showSnack(
          widget.language == 'አማርኛ'
              ? 'ክፍያ መቀበል መጀመር አልተቻለም። እባክዎ እንደገና ይሞክሩ።'
              : 'Payment capture could not be started. Please try again.',
        );
        return;
      }
      OwnerDeviceSessionService.instance.startWatchingActiveDevice();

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
    } on RoleLockException catch (e) {
      await _handleRoleLockFailure(e.choice);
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

  // ════════════════════════════════════════════════════════════
  // BACK — §19 (owner 2026-11-07)
  //
  // Identity is already established by Firebase Phone Auth, so Back never
  // walks into the OTP/login stack; it may only return to role choice, and
  // only while the setup is unfinished:
  //  · only a shop name typed → back at once (no warning);
  //  · an invitation is waiting → cancel it first;
  //  · an employee joined → the shop is approved, no way back;
  //  · a shop record exists, nobody waiting/joined → the server leaves the
  //    setup and releases the role in one step (no warning, owner
  //    2026-11-08; the spinner shows on the back button).
  // Not while a request, a cancel, Skip or Continue is running.
  // ════════════════════════════════════════════════════════════
  Future<void> _onBackPressed() async {
    if (_isLocked ||
        _employees.any(
          (e) => e['sending'] == true || e['cancelling'] == true,
        )) {
      return;
    }
    final am = widget.language == 'አማርኛ';
    final step = setupBackStep(
      shopCreated: AppSession.businessId.isNotEmpty,
      anyPending: _employees.any((e) => e['status'] == 'pending'),
      anyConnected: _employees.any((e) => e['status'] == 'connected'),
    );
    switch (step) {
      case SetupBackStep.leaveNow:
        // No shop yet: the phone forgets the unfinished owner choice too, so
        // a restart opens role choice (was: this page again). The server
        // role is checked on the role page.
        _hasNavigated = true;
        AppSession.role = '';
        AppSession.shopSetupOpen = false;
        try {
          await AppSession.save();
        } catch (e) {
          print('⚠️ [OwnerDashboard] role reset save failed: ${e.runtimeType}');
        }
        if (!mounted) return;
        _openRoleChoice();
        return;
      case SetupBackStep.cancelInvitesFirst:
        _showSnack(_t('back_cancel_first'), color: AppColors.pending);
        return;
      case SetupBackStep.shopApproved:
        _showSnack(_t('back_shop_approved'), color: AppColors.success);
        return;
      case SetupBackStep.confirmLeave:
        break;
    }

    final uid = FirebaseService.currentUserId;
    if (uid == null) return;
    final generation = AppSession.scopeGeneration;
    setState(() => _leaving = true);

    final answer = await FirebaseService.abandonOwnerSetup(uid);
    if (!mounted) return;
    if (generation != AppSession.scopeGeneration ||
        FirebaseService.currentUserId != uid) {
      setState(() => _leaving = false);
      return;
    }
    switch (answer) {
      case SetupLeave.done:
        // Server: shop left, role pending. The phone follows (a restart now
        // opens role choice, not this page).
        AppSession.businessId = '';
        AppSession.clearShopPaybirrId();
        AppSession.shopSetupOpen = false;
        AppSession.role = '';
        await AppSession.save();
        if (!mounted) return;
        _hasNavigated = true;
        _openRoleChoice();
        return;
      case SetupLeave.pendingInvites:
        _showSnack(_t('back_cancel_first'), color: AppColors.pending);
      case SetupLeave.active:
        _showSnack(_t('back_shop_approved'), color: AppColors.success);
      case SetupLeave.network:
        _showSnack(
          am
              ? 'ኢንተርኔት ደካማ ነው ወይም የለም። እባክዎ ኔትዎርክዎን አስተካክለው እንደገና ይሞክሩ።'
              : 'Weak or no internet. Please check your network and try again.',
        );
      case SetupLeave.refused:
        _showSnack(
          am
              ? 'መመለስ አልተቻለም (ኮድ B1)። እባክዎ ይህን ኮድ ለድጋፍ ይንገሩ።'
              : 'Could not go back (code B1). Please tell support this code.',
        );
    }
    setState(() => _leaving = false);
  }

  void _openRoleChoice() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => RoleSelectionPage(
          language: widget.language,
          fullName: widget.ownerName,
          phoneNumber: AppSession.phoneNumber,
        ),
      ),
      (route) => false,
    );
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
        await _onBackPressed();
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
                // Owner 2026-11-08: the same back button as the employee
                // connection page; it runs the same Back as the phone key.
                onBack: _onBackPressed,
                isBackLoading: _leaving,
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
