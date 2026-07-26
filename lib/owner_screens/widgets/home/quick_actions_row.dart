import 'package:flutter/material.dart';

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

  static const Color primaryColor = Color(0xFF0052CC);
  static const Color secondaryColor = Color(0xFF009B8C);
  static const Color goldColor = Color(0xFFCA8A04);
  static const Color successColor = Color(0xFF16A34A);

  Widget _tile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E7EB)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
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
          color: secondaryColor,
          onTap: onGoToEmployees,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.account_balance_rounded,
          label: isAmharic ? 'ባንኮች' : 'Banks',
          color: primaryColor,
          onTap: onGoToBanks,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.workspace_premium_rounded,
          label: isAmharic ? 'ፕሪሚየም' : 'Premium',
          color: goldColor,
          onTap: onGoToPremium,
        ),
        const SizedBox(width: 10),
        _tile(
          icon: Icons.forum_rounded,
          label: isAmharic ? 'መልዕክቶች' : 'Messages',
          color: successColor,
          onTap: onGoToMessages,
        ),
      ],
    );
  }
}
