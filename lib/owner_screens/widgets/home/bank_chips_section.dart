import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../bank_permission_tile.dart';

class BankChipsSection extends StatelessWidget {
  final bool isAmharic;
  final List<Map<String, dynamic>> banks;
  final void Function(int index, bool value) onBankToggle;
  final VoidCallback? onPremiumTap;

  const BankChipsSection({
    super.key,
    required this.isAmharic,
    required this.banks,
    required this.onBankToggle,
    this.onPremiumTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text(
            isAmharic ? 'የተገናኙ ባንኮች' : 'Connected Banks',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'የእነዚህ ባንኮች የክፍያ መልዕክት ለሰራተኛው ይተላለፋል'
                : "These banks' payment messages will be forwarded to your employee",
            style: const TextStyle(fontSize: 11.5, color: AppColors.greyDark),
          ),
          const SizedBox(height: 12),

          // Bank list — switch only
          ...List.generate(banks.length, (i) {
            final bank = banks[i];
            return BankPermissionTile(
              bankName: bank['name'],
              isFree: bank['isFree'] == true,
              isEnabled: bank['enabled'] == true,
              isAmharic: isAmharic,
              onChanged: (value) {
                if (bank['isFree'] != true) {
                  // Premium bank — open premium sheet
                  onPremiumTap?.call();
                } else {
                  onBankToggle(i, value);
                }
              },
            );
          }),
        ],
      ),
    );
  }
}
