import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../owner_main_screen.dart';
import '../payment_premium_page.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../services/firebase_service.dart';
import '../../services/input_validator.dart';
import '../../services/payment_limit_service.dart';
import 'owner_dashboard_texts.dart';
import 'owner_employee/employee_section.dart';
import 'widgets/business_name_card.dart';
import 'widgets/continue_button.dart';
import 'widgets/exit_confirm_dialog.dart';
import 'widgets/header_bar.dart';
import 'widgets/premium_dialog.dart';
import 'widgets/skip_warning_dialog.dart';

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
  late final TextEditingController _businessNameController;
  final List<Map<String, dynamic>> _employees = [];
  StreamSubscription<List<Map<String, dynamic>>>? _connectionSubscription;

  // ✅ Rule 24 & UI/UX: In-flight guard to prevent duplicate submissions
  bool _isSubmitting = false;

  String _t(String key) => OwnerDashboardTexts.get(widget.language, key);

  @override
  void initState() {
    super.initState();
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
            print('🔴 Firebase Stream Error: $error');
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

    final businessName = _businessNameController.text.trim();
    if (businessName.isEmpty) {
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
    print('   ✅ Owner phone resolved: $ownerPhone');

    final requestId = await FirebaseService.createConnectionRequest(
      ownerUid: user.uid,
      ownerName: widget.ownerName,
      ownerBusinessName: businessName,
      ownerPhoneNumber: ownerPhone,
      employeePhoneNumber: phone,
    );

    print('🔍 [OwnerDashboard] createConnectionRequest returned: $requestId');
    print('   Owner UID: ${user.uid}');
    print('   Owner Name: ${widget.ownerName}');
    print('   Business: $businessName');
    print('   Owner Phone: $ownerPhone');
    print('   Employee Phone: $phone');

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
    } else if (requestId == 'ALREADY_CONNECTED') {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ይህ ሰራተኛ ከሌላ ባለቤት ጋር ተገናኝቷል'
            : 'This employee is already connected to another owner',
      );
      setState(() {
        _employees[index]['status'] = 'input';
      });
    } else if (requestId == 'PENDING_FROM_OTHER') {
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ይህ ሰራተኛ ከሌላ ባለቤት ጥያቄ አለው'
            : 'This employee has a pending request from another owner',
      );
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

  static const int _freePlanLimit = 2;
  static const int _premiumPlanLimit = 4;

  void _addEmployeeSlot() {
    final isPremium = PaymentLimitService().isPremium;
    final limit = isPremium ? _premiumPlanLimit : _freePlanLimit;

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

  void _onSkipPressed() {
    // ✅ Rule 24: Prevent skip action during submission
    if (_isSubmitting) return;

    final bName = _businessNameController.text.trim();

    if (bName.isEmpty) {
      _showSnack(_t('error_business_name'));
      return;
    }

    // Sanitize business name (XSS prevention)
    final sanitized = InputValidator.sanitizeBusinessName(bName);

    if (!InputValidator.isValidBusinessName(sanitized)) {
      _showSnack(_t('error_business_name_short'));
      return;
    }

    showSkipWarningDialog(
      context: context,
      title: _t('skip_title'),
      message: _t('skip_message'),
      backLabel: _t('skip_back'),
      continueLabel: _t('skip_continue'),
      onContinue: _goToMainScreen,
    );
  }

  void _onContinuePressed() {
    // ✅ Rule 24: Prevent action during submission
    if (_isSubmitting) return;

    final bName = _businessNameController.text.trim();

    if (bName.isEmpty) {
      _showSnack(_t('error_business_name'));
      return;
    }

    // Sanitize business name (XSS prevention)
    final sanitized = InputValidator.sanitizeBusinessName(bName);

    if (!InputValidator.isValidBusinessName(sanitized)) {
      _showSnack(_t('error_business_name_short'));
      return;
    }

    // TODO(Firebase): ሰራተኛ pairing ከ Firestore ሲጨመር hasEmployee check ወደዚህ ይመለሳል።
    // አሁን Firebase ስለሌለ — business name ካለ ቀጥታ ይሄዳል።
    _goToMainScreen();
  }

  void _goToMainScreen() async {
    // ✅ Rule 24 & UI/UX: Guard against duplicate submissions
    if (_isSubmitting) return;

    // CONTEXT: This is OwnerDashboardPage
    // user.uid = Owner's Firebase Auth UID (NOT employee)
    // getOwnerPhone(user.uid) correctly retrieves OWNER's phone

    final bName = _businessNameController.text.trim();

    // Sanitize business name before saving
    final sanitizedName = InputValidator.sanitizeBusinessName(bName);

    // Set submitting state before async work
    setState(() {
      _isSubmitting = true;
    });

    try {
      // Get current Firebase user
      final user = FirebaseService.currentUser;
      if (user == null) {
        if (mounted) {
          _showSnack(
            widget.language == 'አማርኛ' ? 'የተጠቃሚ መረጃ አልተገኘም' : 'User not found',
          );
        }
        return;
      }

      // ✅ READ-THROUGH CACHE: Resilient phone retrieval (Rule 24: Cost Control)
      print(
        '📞 [_goToMainScreen] Retrieving owner phone via read-through cache...',
      );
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
      print('   ✅ Owner phone resolved: $ownerPhone');

      // OFFLINE-FIRST: Create business document (IMMEDIATE, no blocking spinner)
      // Returns businessId instantly, Firestore queues write if offline
      print('🏢 Creating business document for owner: ${user.uid}');
      final businessId = await FirebaseService.createOwnerBusiness(
        ownerUid: user.uid,
        businessName: sanitizedName,
        ownerPhoneNumber: ownerPhone,
      );

      print('✅ Business created with ID: $businessId (OFFLINE-FIRST)');

      // Save to AppSession (local cache)
      AppSession.businessName = sanitizedName;
      AppSession.businessId = businessId; // Cache businessId
      await AppSession.save();

      // ✅ CRITICAL: Send businessId to Native Kotlin (Rule 2 & Sub-Task 1.4.4)
      // This enables background SMS processing via NotificationListenerService
      print('📱 Sending businessId to Native Kotlin: $businessId');
      try {
        const platform = MethodChannel('com.example.paybirr/native_payment');
        await platform.invokeMethod('setBusinessId', {
          'businessId': businessId,
        });
        print('   ✅ Native Kotlin businessId set successfully');
      } catch (e) {
        print('   ❌ Failed to set native businessId: $e');
        // Non-fatal - continue to main screen, but SMS won't work
      }

      if (!mounted) return;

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
    } catch (e) {
      print('❌ [_goToMainScreen] Error: $e');
      if (mounted) {
        _showSnack(
          widget.language == 'አማርኛ'
              ? 'ስህተት አጋጥሟል፣ እባክዎ እንደገና ይሞክሩ!'
              : 'Error occurred, please try again!',
        );
      }
    } finally {
      // ✅ Always reset submitting state, even on error or early return
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<bool> _onWillPop() {
    return showExitConfirmDialog(
      context: context,
      title: _t('exit_title'),
      yesLabel: _t('yes'),
      noLabel: _t('no'),
    );
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: AppColors.greyBackground,
        body: SafeArea(
          child: Column(
            children: [
              OwnerDashboardHeaderBar(
                onBack: () async {
                  if (await _onWillPop()) {
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                onSkip: _onSkipPressed,
                skipLabel: _t('skip'),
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
                  isLoading:
                      _isSubmitting, // ✅ Disable button during submission
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
