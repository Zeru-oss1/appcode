import 'package:flutter/material.dart';
import '../more_theme.dart';
import 'settings_tile.dart';

// ***** Security - "ደህንነት" ራሱ ብቻ ይታያል፤ ሲነካ PIN + Fingerprint በ sheet ይመጣሉ *****
class SecuritySettingsCard extends StatefulWidget {
  final bool isAmharic;
  const SecuritySettingsCard({super.key, required this.isAmharic});

  @override
  State<SecuritySettingsCard> createState() => _SecuritySettingsCardState();
}

class _SecuritySettingsCardState extends State<SecuritySettingsCard> {
  bool _pinLock = false;
  bool _fingerprint = false;

  void _openSecuritySheet() {
    final isAmharic = widget.isAmharic;
    showModalBottomSheet(
      context: context,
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
                isAmharic ? 'ደህንነት' : 'Security',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: _pinLock,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'የይለፍ ቁጥር (PIN)' : 'PIN Lock',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) => setSheetState(
                  () => setState(() {
                    _pinLock = v;
                    if (!v) _fingerprint = false;
                  }),
                ),
              ),
              SwitchListTile(
                value: _fingerprint,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'የጣት አሻራ' : 'Fingerprint',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: _pinLock
                        ? MoreTheme.textPrimary
                        : MoreTheme.textSecondary,
                  ),
                ),
                onChanged: _pinLock
                    ? (v) =>
                          setSheetState(() => setState(() => _fingerprint = v))
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;
    final statusText = _pinLock
        ? (isAmharic ? 'PIN ነቅቷል' : 'PIN enabled')
        : (isAmharic ? 'ጠፍቷል' : 'Off');
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.lock_outline_rounded,
          title: isAmharic ? 'ደህንነት' : 'Security',
          subtitle: statusText,
          showDivider: false,
          onTap: _openSecuritySheet,
        ),
      ],
    );
  }
}
