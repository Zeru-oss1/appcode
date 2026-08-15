import 'package:flutter/material.dart';

import '../owner_main_screen.dart';
import '../payment_premium_page.dart';
import '../../services/app_session.dart';
import '../../services/firebase_service.dart';
import '../../services/input_validator.dart';
import '../../services/payment_limit_service.dart';
import 'owner_dashboard_texts.dart';
import 'owner_employee/add_employee_button.dart';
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

  String _t(String key) => OwnerDashboardTexts.get(widget.language, key);

  @override
  void initState() {
    super.initState();
    _businessNameController = TextEditingController(text: widget.businessName);
    _employees.add({'controller': TextEditingController(), 'status': 'input'});
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    for (var emp in _employees) {
      (emp['controller'] as TextEditingController).dispose();
    }
    super.dispose();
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

  void _sendRequest(int index) {
    TextEditingController controller = _employees[index]['controller'];
    String phone = controller.text.trim();

    // Validate using InputValidator service
    if (!InputValidator.isValidEthiopianPhone(phone)) {
      _showSnack(_t('error_phone'));
      return;
    }

    // Clean phone for backend
    phone = InputValidator.cleanPhone(phone);

    FocusScope.of(context).unfocus();
    setState(() {
      _employees[index]['status'] = 'pending';
    });

    // TODO: ወደፊት Firebase Firestore ላይ pairing request document ይፈጠራል
  }

  void _cancelRequest(int index) {
    setState(() {
      _employees[index]['status'] = 'input';
    });
    // TODO: ወደፊት Firestore ላይ ያለውን pairing request ይሰርዛል
  }

  void _markConnectedForTesting(int index) {
    // ***** ለሙከራ ብቻ (TEMPORARY): Firebase ስናገናኝ ይህ በራሱ በ Firestore listener ይተካል *****
    setState(() {
      _employees[index]['status'] = 'connected';
    });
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
    final bName = _businessNameController.text.trim();

    // Sanitize business name before saving
    final sanitizedName = InputValidator.sanitizeBusinessName(bName);

    try {
      // Update businessName in Firestore
      final user = FirebaseService.currentUser;
      if (user != null) {
        await FirebaseService.updateUserProfile(
          userId: user.uid,
          updates: {'businessName': sanitizedName},
        );
      }

      // Save to AppSession (local storage)
      AppSession.businessName = sanitizedName;
      await AppSession.save();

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
      if (!mounted) return;
      _showSnack(
        widget.language == 'አማርኛ'
            ? 'ስህተት አጋጥሟል፣ እባክዎ እንደገና ይሞክሩ!'
            : 'Error occurred, please try again!',
      );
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
        backgroundColor: Colors.white,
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
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  child: Column(
                    children: [
                      BusinessNameCard(
                        controller: _businessNameController,
                        title: _t('business_name_title'),
                        hint: _t('business_name_hint'),
                      ),
                      const SizedBox(height: 18),
                      EmployeeSection(
                        employees: _employees,
                        t: _t,
                        onSendRequest: _sendRequest,
                        onCancelRequest: _cancelRequest,
                        onMarkConnectedForTesting: _markConnectedForTesting,
                      ),
                      const SizedBox(height: 14),
                      AddEmployeeButton(
                        label: _t('add_employee'),
                        onPressed: _addEmployeeSlot,
                      ),
                    ],
                  ),
                ),
              ),
              // ***** ከታች ቋሚ የሆነው "እሺ ቀጥል" ቁልፍ *****
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: ContinueButton(
                  label: _t('ok_continue'),
                  onPressed: _onContinuePressed,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
