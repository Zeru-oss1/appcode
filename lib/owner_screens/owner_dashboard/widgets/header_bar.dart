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
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: AppColors.blue),
            onPressed: onBack,
          ),
          const SizedBox(width: 4),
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
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}
