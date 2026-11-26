import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

class PremiumStatusCard extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  // Null represents an explicit no-expiry plan, never an authorization flag.
  final int? daysLeft;
  // True during the final 24 hours before expiry so the card shows "Ends today"
  // instead of "0 days remaining".
  final bool endsToday;
  final VoidCallback? onTap;

  const PremiumStatusCard({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    required this.daysLeft,
    this.endsToday = false,
    this.onTap,
  });

  /// Display-only remaining-time label for the More page status card.
  /// Shows remaining days only, and "ዛሬ ያበቃል" / "Ends today" on the final day.
  static String formatRemainingLabel({
    required bool isAmharic,
    required int? daysLeft,
    bool endsToday = false,
  }) {
    if (daysLeft == null) {
      return isAmharic ? 'የማብቂያ ቀን የለውም' : 'No expiry date';
    }
    if (endsToday || daysLeft <= 0) {
      return isAmharic ? 'ዛሬ ያበቃል' : 'Ends today';
    }
    if (daysLeft == 1) {
      return isAmharic ? 'ቀሪ 1 ቀን' : '1 day remaining';
    }
    return isAmharic ? 'ቀሪ $daysLeft ቀናት' : '$daysLeft days remaining';
  }

  @override
  Widget build(BuildContext context) {
    if (isPremium) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.blue,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.star_rounded, color: Colors.amber, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAmharic ? 'አገልግሎቱ ንቁ ነው' : 'Plan Active',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatRemainingLabel(
                      isAmharic: isAmharic,
                      daysLeft: daysLeft,
                      endsToday: endsToday,
                    ),
                    style: TextStyle(
                      color: AppColors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.white),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                isAmharic ? 'እቅድ አስተዳድር' : 'Manage Plan',
                style: const TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isAmharic
                      ? 'ንግድዎን ወደ ላቀ ደረጃ ያሳድጉ'
                      : 'Take your business further',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                    color: AppColors.black,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ተጨማሪ ሰራተኞች፣ ተጨማሪ ባንኮችን ያገናኙ እና ሌሎች ጥቅሞችን ያግኙ'
                : 'More employees, connect more banks, and unlock other benefits',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.greyDark,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: onTap,
              icon: const Icon(
                Icons.star_rounded,
                size: 18,
                color: AppColors.white,
              ),
              label: Text(
                isAmharic ? 'ያሳድጉ' : 'Upgrade',
                style: const TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.premium,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
