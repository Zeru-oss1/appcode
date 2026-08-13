import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../../../services/bank_filter_service.dart';
import '../bank_permission_tile.dart';

class BankChipsSection extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onPremiumTap;

  const BankChipsSection({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    this.onPremiumTap,
  });

  @override
  Widget build(BuildContext context) {
    final service = BankFilterService();

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: service.banksStream,
      initialData: service.banks,
      builder: (context, snapshot) {
        final banks = snapshot.data ?? service.banks;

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
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.greyDark,
                ),
              ),
              const SizedBox(height: 12),
              ...List.generate(banks.length, (i) {
                final bank = banks[i];
                final key = bank['key'] as String;
                final isFree = bank['isFree'] == true || bank['free'] == true;
                final amName = bank['am'] as String?;
                final enName = bank['en'] as String?;

                return BankPermissionTile(
                  bankName: isAmharic ? (amName ?? key) : (enName ?? key),
                  amharicName: amName,
                  isFree: isFree,
                  isPremium: isPremium,
                  isEnabled: bank['enabled'] == true,
                  isAmharic: isAmharic,
                  onChanged: (v) =>
                      service.setBankEnabled(key, v, isPremium: isPremium),
                  onLockedTap: onPremiumTap,
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
