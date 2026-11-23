import 'dart:io';
import 'package:flutter/material.dart';
import 'widgets/premium/premium_models.dart';
import 'widgets/premium/premium_step_header.dart';
import 'widgets/premium/premium_sticky_button.dart';
import 'widgets/premium/step1_choose_plan.dart';
import 'widgets/premium/step2_payment.dart';
import 'widgets/premium/step3_success.dart';

/// Premium Upgrade Flow - 3 Step (Choose Plan → Payment → Verification)
/// FinTech SaaS ንድፍ (Stripe / Revolut / Wise ስታይል)።
/// Firebase ገና ስላልተገናኘ dummy data ብቻ ጥቅም ላይ ውሏል።
class PaymentPremiumPage extends StatefulWidget {
  final bool isAmharic;

  /// STEP 3 (Success) ላይ "ወደ መነሻ ገፅ ተመለስ" ሲነካ ይጠራል።
  /// ካልተሰጠ ገፁ በቀላሉ ራሱን ይዘጋል (Navigator.pop)።
  final VoidCallback? onFinished;

  const PaymentPremiumPage({
    super.key,
    required this.isAmharic,
    this.onFinished,
  });

  @override
  State<PaymentPremiumPage> createState() => _PaymentPremiumPageState();
}

class _PaymentPremiumPageState extends State<PaymentPremiumPage> {
  int _currentStep =
      0; // 0 = Choose Plan, 1 = Payment, 2 = Verification/Success
  String? _selectedPlanId;
  File? _screenshot;
  bool _isSubmitting = false;

  late final List<PremiumPlan> _plans = dummyPremiumPlans(widget.isAmharic);
  late final List<BankAccount> _accounts = dummyBankAccounts();

  void _goToStep(int step) => setState(() => _currentStep = step);

  Future<void> _submitPayment() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    // TODO: ወደፊት Firebase ላይ screenshot upload እና payment record መፍጠር እዚህ ይገባል
    // ⚠️ Mock — እስካሁን ምንም አይላክም። ክፍያው በእጅ ስለሚረጋገጥ «ክፍያ ደርሶናል» አንልም፤
    // «በማረጋገጥ ላይ» የሚል መልዕክት ብቻ እናሳያለን።
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    await _showVerifyingDialog();
    if (!mounted) return;
    _handleReturnHome();
  }

  /// «ላክ» ከተነካ በኋላ የሚታይ መልዕክት። ክፍያው በእጅ ስለሚረጋገጥ ውጤቱ ወዲያው አይታወቅም።
  Future<void> _showVerifyingDialog() {
    final bool isAmharic = widget.isAmharic;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: PremiumColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(
          Icons.hourglass_top_rounded,
          color: PremiumColors.warning,
          size: 44,
        ),
        title: Text(
          isAmharic ? 'በማረጋገጥ ላይ' : 'Verifying your payment',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: PremiumColors.textPrimary,
          ),
        ),
        content: Text(
          isAmharic
              ? 'እባክዎ በትዕግስት ይጠብቁ። አንዳንድ ጊዜ እስከ 24 ሰዓት ሊወስድ ይችላል። ገጹን ቢዘጉትም ውጤቱን እናሳውቅዎታለን።'
              : 'Please wait patiently. This can sometimes take up to 24 hours. Even if you close this page, we will let you know the result.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: PremiumColors.textSecondary,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: PremiumColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                isAmharic ? 'እሺ' : 'OK',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleReturnHome() {
    if (widget.onFinished != null) {
      widget.onFinished!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Widget _buildStickyArea() {
    bool isAmharic = widget.isAmharic;
    if (_currentStep == 0) {
      return PremiumStickyButton(
        label: isAmharic ? 'ቀጥል' : 'Continue',
        enabled: _selectedPlanId != null,
        onPressed: () => _goToStep(1),
      );
    }
    if (_currentStep == 1) {
      return PremiumStickyButton(
        label: isAmharic ? 'ላክ' : 'Submit',
        enabled: _screenshot != null,
        isLoading: _isSubmitting,
        onPressed: _submitPayment,
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;

    return Scaffold(
      backgroundColor: PremiumColors.background,
      appBar: AppBar(
        backgroundColor: PremiumColors.background,
        elevation: 0,
        centerTitle: false,
        automaticallyImplyLeading: false,
        iconTheme: const IconThemeData(color: PremiumColors.textPrimary),
        leading: _currentStep < 2
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
                onPressed: () {
                  if (_currentStep == 1) {
                    _goToStep(0);
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
              )
            : null,
        title: const Text(
          'Premium',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: PremiumColors.textPrimary,
            fontSize: 17,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_currentStep < 2)
              PremiumStepHeader(
                currentStep: _currentStep,
                isAmharic: isAmharic,
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.04, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(_currentStep),
                  child: _currentStep == 0
                      ? Step1ChoosePlan(
                          isAmharic: isAmharic,
                          plans: _plans,
                          selectedPlanId: _selectedPlanId,
                          onPlanSelected: (id) =>
                              setState(() => _selectedPlanId = id),
                        )
                      : _currentStep == 1
                      ? Step2Payment(
                          isAmharic: isAmharic,
                          accounts: _accounts,
                          screenshot: _screenshot,
                          onScreenshotChanged: (f) =>
                              setState(() => _screenshot = f),
                        )
                      : Step3Success(
                          isAmharic: isAmharic,
                          onReturnHome: _handleReturnHome,
                        ),
                ),
              ),
            ),
            _buildStickyArea(),
          ],
        ),
      ),
    );
  }
}
