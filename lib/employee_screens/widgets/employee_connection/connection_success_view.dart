import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';

// ***** State D: Success *****

class ConnectionSuccessView extends StatelessWidget {
  final bool isAmharic;
  final String businessName;
  final VoidCallback onGetStarted;

  const ConnectionSuccessView({
    super.key,
    required this.isAmharic,
    required this.businessName,
    required this.onGetStarted,
  });

  static const Color primaryColor = Color(0xFF1565C0);
  static const Color successColor = Color(0xFF16A34A);
  static const Color primaryText = Color(0xFF111827);
  static const Color secondaryText = Color(0xFF6B7280);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 400),
              curve: Curves.elasticOut,
              builder: (context, value, child) =>
                  Transform.scale(scale: value, child: child),
              child: Container(
                width: 90,
                height: 90,
                decoration: const BoxDecoration(
                  color: AppColors.blue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 48,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              isAmharic
                  ? 'በተሳካ ሁኔታ ከ$businessName ጋር ተገናኝተዋል'
                  : 'You\'re now connected with $businessName',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: primaryText,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isAmharic
                  ? 'ወደ ባለቤቱ የሚገቡ የሞባይል ባንኪንግ የደንበኞች ክፍያዎችን ማረጋገጥ ይችላሉ'
                  : 'You can verify customer mobile banking payments that are received by the owner.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: secondaryText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: onGetStarted,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  isAmharic ? ' ወደ ስራ ግባ' : ' Get started',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
