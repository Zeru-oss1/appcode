import 'package:flutter/material.dart';
import '../more_theme.dart';

// ***** Section 2: Premium - Free/Active ሁለት ሁኔታዎች *****
class PremiumStatusCard extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final int daysLeft;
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
        padding: const EdgeInsets.all(MoreTheme.cardPadding),
        decoration: BoxDecoration(
          color: MoreTheme.primary,
          borderRadius: BorderRadius.circular(MoreTheme.cardRadius),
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
                    isAmharic ? 'ፕሪሚየም ንቁ ነው' : 'Premium Active',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isAmharic ? 'ቀሪ $daysLeft ቀናት' : '$daysLeft days remaining',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.white),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MoreTheme.buttonRadius),
                ),
              ),
              child: Text(
                isAmharic ? 'እቅድ አስተዳድር' : 'Manage Plan',
                style: const TextStyle(
                  color: Colors.white,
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
      padding: const EdgeInsets.all(MoreTheme.cardPadding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(MoreTheme.cardRadius),
        border: Border.all(color: MoreTheme.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: MoreTheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: MoreTheme.primary,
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
                    color: MoreTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isAmharic
                ? 'ከ2 በላይ ሰራተኞች፣ ተጨማሪ ባንኮችን የክፍያ መልዕክቶች ማጋራት እና ሌሎች ጥቅሞችን ያግኙ'
                : 'Add more than 2 employees, connect more banks, and unlock other benefits',
            style: const TextStyle(
              fontSize: 12.5,
              color: MoreTheme.textSecondary,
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
                Icons.workspace_premium_rounded,
                size: 18,
                color: Colors.white,
              ),
              label: Text(
                isAmharic ? 'ወደ ፕሪሚየም አሳድግ' : 'Upgrade to Premium',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: MoreTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(MoreTheme.buttonRadius),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
