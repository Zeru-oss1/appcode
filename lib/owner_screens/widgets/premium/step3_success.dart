import 'package:flutter/material.dart';
import 'premium_models.dart';

/// STEP 3: Verification / Success
class Step3Success extends StatefulWidget {
  final bool isAmharic;
  final VoidCallback onReturnHome;

  const Step3Success({
    super.key,
    required this.isAmharic,
    required this.onReturnHome,
  });

  @override
  State<Step3Success> createState() => _Step3SuccessState();
}

class _Step3SuccessState extends State<Step3Success>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _scale = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _contactSupport() {
    bool isAmharic = widget.isAmharic;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isAmharic ? 'ይህ ባህሪ በቅርቡ ይመጣል' : 'This feature is coming soon',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isAmharic = widget.isAmharic;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ScaleTransition(
            scale: _scale,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: PremiumColors.success.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: PremiumColors.success,
                size: 46,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            isAmharic ? 'ክፍያ ደርሶናል' : 'Payment Received',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: PremiumColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ክፍያዎ በግምገማ ላይ ነው። Premium በቅርቡ ይነቃል።'
                : 'Your payment is under review. Premium will be activated shortly.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: PremiumColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: widget.onReturnHome,
              style: ElevatedButton.styleFrom(
                backgroundColor: PremiumColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                isAmharic ? 'ወደ መነሻ ገፅ ተመለስ' : 'Return Home',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton(
              onPressed: _contactSupport,
              style: OutlinedButton.styleFrom(
                foregroundColor: PremiumColors.textPrimary,
                side: const BorderSide(color: PremiumColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                isAmharic ? 'ድጋፍ ያግኙ' : 'Contact Support',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
