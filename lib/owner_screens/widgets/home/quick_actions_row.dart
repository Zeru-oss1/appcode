import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';

class HomeQuickActions extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback? onGoToEmployees;
  final VoidCallback? onGoToBanks;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  const HomeQuickActions({
    super.key,
    required this.isAmharic,
    this.onGoToEmployees,
    this.onGoToBanks,
    this.onGoToPremium,
    this.onGoToMessages,
  });

  Widget _tile({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool isPremiumTile = false,
  }) {
    // ✨ Updated colors using AppColors.premium
    final Color primaryColor = isPremiumTile
        ? AppColors.premium
        : AppColors.blue;
    final Color borderColor = isPremiumTile
        ? AppColors.premium.withValues(alpha: 0.35)
        : AppColors.greyLight.withValues(alpha: 0.8);
    final Color labelColor = isPremiumTile
        ? AppColors.premium
        : AppColors.black;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          splashColor: primaryColor.withValues(alpha: 0.12),
          highlightColor: primaryColor.withValues(alpha: 0.06),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: borderColor,
                    width: isPremiumTile ? 1.4 : 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(
                        alpha: isPremiumTile ? 0.10 : 0.04,
                      ),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                      spreadRadius: 0,
                    ),
                    BoxShadow(
                      color: AppColors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Icon Container with gradient and glow
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isPremiumTile
                              ? [
                                  AppColors.premiumLight,
                                  AppColors.premiumLight.withValues(
                                    alpha: 0.70,
                                  ),
                                ]
                              : [
                                  const Color(
                                    0xFF1E88E5,
                                  ).withValues(alpha: 0.14),
                                  const Color(
                                    0xFF1565C0,
                                  ).withValues(alpha: 0.06),
                                ],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: primaryColor.withValues(
                            alpha: isPremiumTile ? 0.40 : 0.15,
                          ),
                          width: isPremiumTile ? 1.5 : 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(
                              alpha: isPremiumTile ? 0.25 : 0.10,
                            ),
                            blurRadius: isPremiumTile ? 10 : 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(icon, color: primaryColor, size: 22),
                    ),
                    const SizedBox(height: 10),
                    // Label
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: labelColor,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // ✨ Mini "PRO" Badge with shine effect for Premium tile
              if (isPremiumTile)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      // ✨ Premium gradient using AppColors
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.premium,
                          AppColors.premium.withValues(alpha: 0.80),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: AppColors.white.withValues(alpha: 0.60),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.premium.withValues(alpha: 0.40),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.star, color: Colors.white, size: 8),
                        SizedBox(width: 2),
                        Text(
                          'PRO',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            shadows: [
                              Shadow(
                                color: Color(0x40000000),
                                offset: Offset(0, 0.5),
                                blurRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _tile(
          icon: Icons.person_add_alt_1_rounded,
          label: isAmharic ? 'ሰራተኛ ጨምር' : 'Add Employee',
          onTap: onGoToEmployees,
          isPremiumTile: false,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.account_balance_rounded,
          label: isAmharic ? 'ባንኮች' : 'Banks',
          onTap: onGoToBanks,
          isPremiumTile: false,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.workspace_premium_rounded,
          label: isAmharic ? 'ፕሪሚየም' : 'Premium',
          onTap: onGoToPremium,
          isPremiumTile: true,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.chat_bubble_rounded,
          label: isAmharic ? 'መልዕክቶች' : 'Messages',
          onTap: onGoToMessages,
          isPremiumTile: false,
        ),
      ],
    );
  }
}
