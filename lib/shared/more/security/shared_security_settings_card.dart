import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';
import 'change_pin_page.dart';

// ***** ደህንነት - Owner እና Employee ሁለቱም ይህን ይጠቀማሉ *****
//
// Employee version — ፍጹም ተመሳሳይ:
//   • የሚስጥር ቁጥር መቀየሪያ (Change PIN)
//   • የጣት አሻራ (Fingerprint)
//   • Auto-Lock timeout selector (5/10/30 min / Never)

enum AutoLockTimeout { fiveMinutes, tenMinutes, thirtyMinutes, never }

extension AutoLockTimeoutX on AutoLockTimeout {
  String label(bool isAmharic) {
    switch (this) {
      case AutoLockTimeout.fiveMinutes:
        return isAmharic ? '5 ደቂቃ' : '5 min';
      case AutoLockTimeout.tenMinutes:
        return isAmharic ? '10 ደቂቃ' : '10 min';
      case AutoLockTimeout.thirtyMinutes:
        return isAmharic ? '30 ደቂቃ' : '30 min';
      case AutoLockTimeout.never:
        return isAmharic ? 'በጭራሽ' : 'Never';
    }
  }
}

class SharedSecuritySettingsCard extends StatefulWidget {
  final bool isAmharic;

  const SharedSecuritySettingsCard({super.key, required this.isAmharic});

  @override
  State<SharedSecuritySettingsCard> createState() =>
      _SharedSecuritySettingsCardState();
}

class _SharedSecuritySettingsCardState
    extends State<SharedSecuritySettingsCard> {
  bool _fingerprint = false;
  AutoLockTimeout _autoLock = AutoLockTimeout.fiveMinutes;

  void _openSecuritySheet() {
    final isAmharic = widget.isAmharic;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle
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
                const SizedBox(height: 18),

                // Title
                Text(
                  isAmharic ? 'ደህንነት' : 'Security',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: AppColors.black,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isAmharic
                      ? 'አፑን ሳይጠቀሙ ሲቀሩ ራሱ ይቆልፋል'
                      : 'App locks automatically when not in use',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.greyDark,
                  ),
                ),
                const SizedBox(height: 12),

                // Change PIN tile
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.lock_outline,
                    color: AppColors.blue,
                  ),
                  title: Text(
                    isAmharic ? 'ሚስጥር ቁጥር መቀየሪያ' : 'Change PIN',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.black,
                    ),
                  ),
                  subtitle: Text(
                    isAmharic
                        ? 'የአፑን መክፈቻ ሚስጥር ቁጥር ይቀይሩ'
                        : 'Change app opening PIN',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.greyDark,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.greyDark,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ChangePinPage(isAmharic: widget.isAmharic),
                      ),
                    );
                  },
                ),

                const Divider(height: 1, color: AppColors.greyLight),

                // Fingerprint switch
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(
                    Icons.fingerprint_rounded,
                    color: AppColors.blue,
                    size: 22,
                  ),
                  title: Text(
                    isAmharic ? 'የጣት አሻራ' : 'Fingerprint',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: AppColors.black,
                    ),
                  ),
                  value: _fingerprint,
                  activeThumbColor: AppColors.blue,
                  inactiveThumbColor: AppColors.greyMedium,
                  inactiveTrackColor: AppColors.greyLight,
                  onChanged: (v) {
                    setModalState(() => _fingerprint = v);
                    setState(() => _fingerprint = v);
                  },
                ),

                const Divider(height: 1, color: AppColors.greyLight),
                const SizedBox(height: 16),

                // Auto-Lock label
                Row(
                  children: [
                    const Icon(
                      Icons.lock_clock_outlined,
                      size: 16,
                      color: AppColors.greyDark,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isAmharic ? 'ቆልፍ (ከስንት ደቂቃ በኋላ)' : 'Auto-Lock After',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Timeout selector
                Row(
                  children: AutoLockTimeout.values.map((t) {
                    final isSelected = t == _autoLock;
                    final isNever = t == AutoLockTimeout.never;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => setModalState(() {
                            _autoLock = t;
                            setState(() => _autoLock = t);
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppColors.blue
                                  : AppColors.greyBackground,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? AppColors.blue
                                    : AppColors.greyLight,
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isNever
                                      ? Icons.lock_open_outlined
                                      : Icons.lock_outline_rounded,
                                  size: 14,
                                  color: isSelected
                                      ? AppColors.white
                                      : AppColors.greyDark,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  t.label(isAmharic),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? AppColors.white
                                        : AppColors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.lock_outline_rounded,
          title: isAmharic ? 'ደህንነት' : 'Security',
          subtitle: isAmharic
              ? 'የደህንነት አማራጮችን እዚህ ይክፈቱ'
              : 'Manage security options',
          showDivider: false,
          onTap: _openSecuritySheet,
        ),
      ],
    );
  }
}
