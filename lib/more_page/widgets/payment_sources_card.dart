import 'package:flutter/material.dart';
import '../more_theme.dart';
import 'settings_tile.dart';
import '../../owner_screens/widgets/premium/upgrade_bottom_sheet.dart';

// ***** Payment Message Sources - Free ባንኮች ክፍት፣ Premium ባንኮች የተቆለፉ *****
class PaymentSourcesCard extends StatefulWidget {
  final bool isAmharic;
  final bool isPremium;
  final VoidCallback? onGoToPremium;

  const PaymentSourcesCard({
    super.key,
    required this.isAmharic,
    required this.isPremium,
    this.onGoToPremium,
  });

  @override
  State<PaymentSourcesCard> createState() => _PaymentSourcesCardState();
}

class _PaymentSourcesCardState extends State<PaymentSourcesCard> {
  // TODO: Firebase ሲገናኝ ይህን ከ Firestore ይተኩ (የተጠቃሚው ትክክለኛ ምርጫ)
  final Map<String, bool> _freeSources = {'Telebirr': true, 'CBE': true};
  final Map<String, bool> _premiumSourcesEnabled = {
    'Awash': false,
    'Dashen': false,
    'Abyssinia': false,
  };

  void _openSourcesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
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
              const SizedBox(height: 16),
              Text(
                widget.isAmharic
                    ? 'የክፍያ መልዕክቶች ምንጮች'
                    : 'Payment Message Sources',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.isAmharic
                    ? 'የትኞቹ ባንኮች መልዕክት እንዲልኩልዎት ይምረጡ'
                    : 'Choose which banks can send you messages',
                style: const TextStyle(
                  fontSize: 12,
                  color: MoreTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              ..._freeSources.keys.map(
                (bank) => SwitchListTile(
                  value: _freeSources[bank]!,
                  onChanged: (v) => setSheetState(
                    () => setState(() => _freeSources[bank] = v),
                  ),
                  activeThumbColor: MoreTheme.primary,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    bank,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    widget.isAmharic ? 'ነፃ' : 'Free',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: MoreTheme.textSecondary,
                    ),
                  ),
                ),
              ),
              ..._premiumSourcesEnabled.keys.map((bank) {
                final unlocked = widget.isPremium;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    bank,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    unlocked
                        ? (widget.isAmharic ? 'ፕሪሚየም' : 'Premium')
                        : (widget.isAmharic ? 'የተቆለፈ' : 'Locked'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: MoreTheme.textSecondary,
                    ),
                  ),
                  trailing: unlocked
                      ? Switch(
                          value: _premiumSourcesEnabled[bank]!,
                          activeThumbColor: MoreTheme.primary,
                          onChanged: (v) => setSheetState(
                            () => setState(
                              () => _premiumSourcesEnabled[bank] = v,
                            ),
                          ),
                        )
                      : const Icon(
                          Icons.lock_rounded,
                          color: MoreTheme.textSecondary,
                          size: 20,
                        ),
                  onTap: unlocked
                      ? null
                      : () {
                          Navigator.pop(context);
                          showUpgradeBottomSheet(
                            context: context,
                            isAmharic: widget.isAmharic,
                            onSeePlans: () => widget.onGoToPremium?.call(),
                          );
                        },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCount =
        _freeSources.values.where((v) => v).length +
        _premiumSourcesEnabled.values.where((v) => v).length;
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.account_balance_outlined,
          title: widget.isAmharic
              ? 'የክፍያ መልዕክቶች ምንጮች'
              : 'Payment Message Sources',
          subtitle: widget.isAmharic
              ? '$activeCount ምንጮች ንቁ ናቸው'
              : '$activeCount sources active',
          showDivider: false,
          onTap: _openSourcesSheet,
        ),
      ],
    );
  }
}
