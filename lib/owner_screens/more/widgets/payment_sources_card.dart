import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/bank_filter_service.dart';
import 'settings_tile.dart';
import '../../widgets/premium/upgrade_bottom_sheet.dart';

class PaymentSourcesCard extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onGoToPremium;

  const PaymentSourcesCard({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    this.onGoToPremium,
  });

  void _openSourcesSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _BankSourcesSheet(
        isAmharic: isAmharic,
        isPremium: isPremium,
        onGoToPremium: onGoToPremium,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = BankFilterService();

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: service.banksStream,
      initialData: service.banks,
      builder: (context, snapshot) {
        final banks = snapshot.data ?? service.banks;
        final activeCount = banks
            .where((b) => b['enabled'] == true && (b['free'] == true || isPremium))
            .length;

        return MoreSectionCard(
          children: [
            SettingsTile(
              icon: Icons.account_balance_outlined,
              title: isAmharic ? 'የክፍያ መልዕክቶች ምንጮች' : 'Payment Message Sources',
              subtitle: isAmharic
                  ? '$activeCount ምንጮች ንቁ ናቸው'
                  : '$activeCount sources active',
              showDivider: false,
              onTap: () => _openSourcesSheet(context),
            ),
          ],
        );
      },
    );
  }
}

// ── Extracted sheet widget ───────────────────────────────────────────────────
class _BankSourcesSheet extends StatelessWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onGoToPremium;

  const _BankSourcesSheet({
    required this.isAmharic,
    required this.isPremium,
    this.onGoToPremium,
  });

  @override
  Widget build(BuildContext context) {
    final service = BankFilterService();

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: service.banksStream,
      initialData: service.banks,
      builder: (context, snapshot) {
        final banks = snapshot.data ?? service.banks;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.greyLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Text(
                isAmharic ? 'የክፍያ መልዕክቶች ምንጮች' : 'Payment Message Sources',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isAmharic
                    ? 'የትኞቹ ባንኮች መልዕክት እንዲልኩልዎት ይምረጡ'
                    : 'Choose which banks can send you messages',
                style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
              ),
              const SizedBox(height: 12),

              ...List.generate(banks.length, (i) {
                final b = banks[i];
                final key = b['key'] as String;
                final isFree = b['free'] == true;
                final locked = !isFree && !isPremium;
                final displayName = isAmharic
                    ? b['am'] as String
                    : b['en'] as String;

                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: locked ? AppColors.greyBackground : AppColors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.greyLight),
                  ),
                  child: locked
                      // ── Locked tile ──────────────────────────────────────
                      ? ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          title: Text(
                            displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: AppColors.greyMedium,
                            ),
                          ),
                          subtitle: Text(
                            isAmharic ? 'ፕሪሚየም ያስፈልጋል' : 'Premium required',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.greyDark,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.lock_rounded,
                            color: AppColors.greyMedium,
                            size: 20,
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            if (onGoToPremium != null) {
                              onGoToPremium!();
                            } else {
                              showUpgradeBottomSheet(
                                context: context,
                                isAmharic: isAmharic,
                                onSeePlans: () {},
                              );
                            }
                          },
                        )
                      // ── Unlocked switch tile ──────────────────────────────
                      : SwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          value: b['enabled'] == true,
                          activeColor: AppColors.blue,
                          onChanged: (v) => service.setBankEnabled(
                            key,
                            v,
                            isPremium: isPremium,
                          ),
                          title: Text(
                            displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: AppColors.black,
                            ),
                          ),
                          subtitle: Text(
                            isFree
                                ? (isAmharic ? 'ነፃ' : 'Free')
                                : (isAmharic ? 'ፕሪሚየም' : 'Premium'),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: isFree
                                  ? AppColors.greyDark
                                  : AppColors.blue,
                            ),
                          ),
                        ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
