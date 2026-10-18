import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

class PremiumStatusCard extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  // Null represents an explicit no-expiry plan, never an authorization flag.
  final int? daysLeft;
  final VoidCallback? onTap;

  const PremiumStatusCard({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    required this.daysLeft,
    this.onTap,
  });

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
                    daysLeft == null
                        ? (isAmharic ? 'የማብቂያ ቀን የለውም' : 'No expiry date')
                        : (isAmharic
                              ? 'ቀሪ $daysLeft ቀናት'
                              : '$daysLeft days remaining'),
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
                ? 'ከ2 በላይ ሰራተኞች፣ ተጨማሪ ባንኮችን ያገናኙ እና ሌሎች ጥቅሞችን ያግኙ'
                : 'Add more than 2 employees, connect more banks, and unlock other benefits',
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
                isAmharic ? 'ያሳድጉ ' : 'Upgrade ',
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
