import 'package:flutter/material.dart';
import 'premium_models.dart';

/// Benefits Section - Icon + Text List ብቻ (ካርድ የለም፣ Gradient የለም)
class PremiumBenefitsList extends StatelessWidget {
  final bool isAmharic;

  const PremiumBenefitsList({super.key, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    final items = isAmharic
        ? [
            'ተጨማሪ ሰራተኞች',
            'የተጨማሪ ባንኮች የክፍያ መልዕክት',
            'ፈጣን ድጋፍ',
            'ስማርት ሪፖርቶች',
            'ረዥም የክፍያ ታሪክ',
            'ቅድሚያ የሚሰጣቸው አፕዴቶች',
          ]
        : [
            'Add more employees',
            'morenSupported Banks',
            'Faster Support',
            'Smart Reports',
            'Extended Payment History',
            'Priority Updates',
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: items
          .map(
            (text) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: PremiumColors.success,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 14,
                        color: PremiumColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
