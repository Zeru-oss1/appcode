import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// የገፁ ራስጌ፡ ተመለስ አዝራር + ሎጎ + "PayBirr" + "ለጊዜው ዝለል" አዝራር
class OwnerDashboardHeaderBar extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onSkip;
  final String skipLabel;

  const OwnerDashboardHeaderBar({
    super.key,
    required this.onBack,
    required this.onSkip,
    required this.skipLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // ✅ Back button with better styling
          Container(
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IconButton(
              icon: const Icon(
                Icons.arrow_back,
                color: AppColors.blue,
                size: 22,
              ),
              onPressed: onBack,
            ),
          ),
          const SizedBox(width: 10),
          Image.asset(
            'assets/logo.png',
            width: 32,
            height: 32,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 8),
          const Text(
            'PayBirr',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.blue,
            ),
          ),
          const Spacer(),
          _SkipButton(label: skipLabel, onTap: onSkip),
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SkipButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.blue,
      borderRadius: BorderRadius.circular(22),
      elevation: 2,
      shadowColor: AppColors.blue.withValues(alpha: 0.3),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_forward, color: AppColors.white, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}
