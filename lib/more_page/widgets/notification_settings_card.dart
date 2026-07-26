import 'package:flutter/material.dart';
import '../more_theme.dart';
import 'settings_tile.dart';

// ***** ማሳወቂያ - "ድምፅ" ራሱ ብቻ ይታያል፤ ሲነካ 5ቱም toggle-ዎች በ sheet ይመጣሉ *****
class NotificationSettingsCard extends StatefulWidget {
  final bool isAmharic;
  const NotificationSettingsCard({super.key, required this.isAmharic});

  @override
  State<NotificationSettingsCard> createState() =>
      _NotificationSettingsCardState();
}

class _NotificationSettingsCardState extends State<NotificationSettingsCard> {
  bool _sound = true;
  bool _vibration = true;
  bool _newPayment = true;
  bool _pendingApproval = true;
  bool _employeeActivity = true;

  void _openSoundSheet() {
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
                isAmharic ? 'ድምፅ እና ማሳወቂያ' : 'Sound & Notifications',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isAmharic
                    ? 'የስልክዎን ነባሪ ድምፅ ይጠቀማል'
                    : "Uses your phone's default sound",
                style: const TextStyle(
                  fontSize: 12,
                  color: MoreTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                value: _sound,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'ድምፅ' : 'Sound',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) =>
                    setSheetState(() => setState(() => _sound = v)),
              ),
              SwitchListTile(
                value: _vibration,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'ንዝረት (Vibration)' : 'Vibration',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) =>
                    setSheetState(() => setState(() => _vibration = v)),
              ),
              SwitchListTile(
                value: _newPayment,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'አዲስ ክፍያ' : 'New Payment',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) =>
                    setSheetState(() => setState(() => _newPayment = v)),
              ),
              SwitchListTile(
                value: _pendingApproval,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'ማረጋገጫ በመጠባበቅ ላይ' : 'Pending Approval',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) =>
                    setSheetState(() => setState(() => _pendingApproval = v)),
              ),
              SwitchListTile(
                value: _employeeActivity,
                activeThumbColor: MoreTheme.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isAmharic ? 'የሰራተኛ እንቅስቃሴ' : 'Employee Activity',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                onChanged: (v) =>
                    setSheetState(() => setState(() => _employeeActivity = v)),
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
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.volume_up_outlined,
          title: isAmharic ? 'ድምፅ' : 'Sound',
          subtitle: _sound
              ? (isAmharic ? 'ንቁ' : 'On')
              : (isAmharic ? 'ጠፍቷል' : 'Off'),
          showDivider: false,
          onTap: _openSoundSheet,
        ),
      ],
    );
  }
}
