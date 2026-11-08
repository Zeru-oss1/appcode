import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

/// Simple header bar for owner dashboard - title + skip button
class HeaderBar extends StatelessWidget {
  final String title;
  final VoidCallback onSkip;
  final String skipLabel;

  /// Skip-only in-flight state. The Skip button must never rely on the
  /// Continue button's spinner, so it renders (and blocks taps with) its own.
  final bool isLoading;

  /// Owner 2026-11-08: the same back button as the employee connection page
  /// (`connection_top_bar.dart`). Hidden when null.
  final VoidCallback? onBack;

  /// Back is asking the server: a small spinner instead of the arrow.
  final bool isBackLoading;

  const HeaderBar({
    super.key,
    required this.title,
    required this.onSkip,
    required this.skipLabel,
    this.isLoading = false,
    this.onBack,
    this.isBackLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(onBack == null ? 16 : 4, 12, 16, 12),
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
          if (onBack != null)
            IconButton(
              onPressed: isBackLoading ? null : onBack,
              icon: isBackLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.blue,
                      ),
                    )
                  : const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: AppColors.black, // = connection bar 0xFF111827
                      size: 20,
                    ),
            ),
          Image.asset(
            'assets/logo.png',
            width: 32,
            height: 32,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.blue,
            ),
          ),
          const Spacer(),
          Material(
            color: isLoading
                ? AppColors.blue.withValues(alpha: 0.5)
                : AppColors.blue,
            borderRadius: BorderRadius.circular(22),
            elevation: isLoading ? 0 : 2,
            shadowColor: AppColors.blue.withValues(alpha: 0.3),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: isLoading ? null : onSkip,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      skipLabel,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Same footprint either way, so the header never jumps.
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: isLoading
                          ? const CircularProgressIndicator(
                              color: AppColors.white,
                              strokeWidth: 2,
                            )
                          : const Icon(
                              Icons.arrow_forward,
                              color: AppColors.white,
                              size: 16,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
