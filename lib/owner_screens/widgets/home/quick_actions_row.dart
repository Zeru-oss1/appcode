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
    Color? iconColor,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.greyLight.withValues(alpha: 0.6),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.blue.withValues(alpha: 0.04),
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
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        (iconColor ?? AppColors.blue).withValues(alpha: 0.12),
                        (iconColor ?? AppColors.blue).withValues(alpha: 0.06),
                      ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (iconColor ?? AppColors.blue).withValues(
                          alpha: 0.15,
                        ),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    color: iconColor ?? AppColors.blue,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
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
          iconColor: AppColors.blue,
        ),
        const SizedBox(width: 12),
        _tile(
          icon: Icons.account_balance_wallet_rounded,
          label: isAmharic ? 'ባንኮች' : 'Banks',
          onTap: onGoToBanks,
          iconColor: const Color(0xFF10B981),
        ),
        const SizedBox(width: 12),
        _tile(
          icon: Icons.workspace_premium_rounded,
          label: isAmharic ? 'ፕሪሚየም' : 'Premium',
          onTap: onGoToPremium,
          iconColor: AppColors.premium,
        ),
        const SizedBox(width: 12),
        _tile(
          icon: Icons.chat_bubble_rounded,
          label: isAmharic ? 'መልዕክቶች' : 'Messages',
          onTap: onGoToMessages,
          iconColor: const Color(0xFF8B5CF6),
        ),
      ],
    );
  }
}
