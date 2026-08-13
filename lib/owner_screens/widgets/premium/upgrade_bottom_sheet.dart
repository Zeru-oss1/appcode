import 'package:flutter/material.dart';
import 'premium_models.dart';

/// ትንሽ teaser bottom sheet - ከHome ገፅ "⋮" ሶስት ነጥብ menu ወይም
/// ተጠቃሚው Limit ሲደርስ ይከፈታል። "See Plans" ሲነካ ወደ ሙሉ 3-Step Premium flow ይገባል።
Future<void> showUpgradeBottomSheet({
  required BuildContext context,
  required bool isAmharic,
  required VoidCallback onSeePlans,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: PremiumColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: PremiumColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isAmharic ? 'ወደ Premium ያሳድጉ' : 'Upgrade to Premium',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: PremiumColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ..._bullet(isAmharic ? 'እስከ 4 ሰራተኞች ጨምሩ' : 'Add up to 4 employees'),
          ..._bullet(isAmharic ? 'ሁሉንም ባንኮች ይጠቀሙ' : 'Use all supported banks'),
          ..._bullet(isAmharic ? 'ስማርት ሪፖርቶች' : 'Smart reports'),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                onSeePlans();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: PremiumColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                isAmharic ? 'ፕላኖችን ይመልከቱ' : 'See Plans',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

List<Widget> _bullet(String text) => [
  Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        const Icon(
          Icons.check_circle_rounded,
          size: 17,
          color: PremiumColors.success,
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(
            fontSize: 13.5,
            color: PremiumColors.textPrimary,
          ),
        ),
      ],
    ),
  ),
];
