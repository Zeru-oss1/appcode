import 'package:flutter/material.dart';

class ShopPlanCard extends StatelessWidget {
  final bool isAmharic;
  final String businessName;
  final int employeeCount;
  final int employeeLimit;
  final bool isPremiumUser;
  final VoidCallback onUpgradeTap;

  const ShopPlanCard({
    super.key,
    required this.isAmharic,
    required this.businessName,
    required this.employeeCount,
    required this.employeeLimit,
    required this.isPremiumUser,
    required this.onUpgradeTap,
  });

  static const Color primaryColor = Color(0xFF0052CC);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isPremiumUser ? null : onUpgradeTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(
            0xFFF9FAFB,
          ), // ሙሉ ነጭ ያልሆነ (ትንሽ ጥቁር የተቀላቀለበት Off-white)
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.black.withValues(alpha: 0.1), // ስስ ጥቁር ቦርደር ዙሪያውን
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03), // በጣም ስስ ጥላ
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1), // ለብርሃን ጀርባ ተስማሚ እንዲሆን
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.storefront_rounded,
                color: primaryColor, // አይኮኑ ወደ ሰማያዊ ተቀይሯል
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    businessName,
                    style: const TextStyle(
                      color: Color(0xFF1E293B), // ወደ ጥቁር ተቀይሯል
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isAmharic
                        ? '$employeeCount / $employeeLimit ሰራተኞች'
                        : '$employeeCount / $employeeLimit employees',
                    style: TextStyle(
                      color: Colors.grey.shade700, // ወደ ደማቅ ግራጫ/ጥቁር ተቀይሯል
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // 1. የነፃ እና የፕሪሚየም ባጅ (Badge)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    gradient: isPremiumUser
                        ? const LinearGradient(
                            colors: [
                              Color(0xFFFBBF24),
                              Color(0xFFF59E0B),
                            ], // የወርቃማ ፕሪሚየም ከለር
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isPremiumUser
                        ? null
                        : const Color(0xFFF1F5F9), // ፅድት ያለ ግራጫ ለነፃ
                    borderRadius: BorderRadius.circular(20),
                    border: isPremiumUser
                        ? null
                        : Border.all(
                            color: Colors.grey.shade300,
                            width: 1,
                          ), // ለነፃ ስስ ቦርደር
                  ),
                  child: Text(
                    isPremiumUser
                        ? (isAmharic ? '⭐ ፕሪሚየም' : '⭐ Premium')
                        : (isAmharic ? 'ነፃ እቅድ' : 'Free Plan'),
                    style: TextStyle(
                      color: isPremiumUser
                          ? Colors.white
                          : Colors.grey.shade700,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      shadows: isPremiumUser
                          ? [
                              const Shadow(
                                color: Colors.black26,
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                  ),
                ),

                // 2. የ "ያሻሽሉ / Upgrade" በተን
                if (!isPremiumUser) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onUpgradeTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFF59E0B),
                            Color(0xFFD97706),
                          ], // ማራኪ የወርቅ/ብርቱካናማ ከለር ለ Upgrade
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.workspace_premium_rounded,
                            color: Colors.white,
                            size: 13,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isAmharic ? 'ያሻሽሉ' : 'Upgrade',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
