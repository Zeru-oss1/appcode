import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';

// ***** ድምፅ እና ቫይብሬሽን - Owner እና Employee ሁለቱም ይህን ይጠቀማሉ *****
//
// Employee version - Sound + Vibration switches only
class SharedSoundSettingsCard extends StatefulWidget {
  final bool isAmharic;
  const SharedSoundSettingsCard({super.key, required this.isAmharic});

  @override
  State<SharedSoundSettingsCard> createState() =>
      _SharedSoundSettingsCardState();
}

class _SharedSoundSettingsCardState extends State<SharedSoundSettingsCard> {
  bool _sound = true;
  bool _vibration = true;

  void _openSoundSheet() {
    final isAmharic = widget.isAmharic;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 12),

                  // Title
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    child: Text(
                      isAmharic ? 'ድምፅ እና ቫይብሬሽን' : 'Sound & Vibration',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                  ),

                  // Sound switch
                  ListTile(
                    leading: const Icon(
                      Icons.volume_up_outlined,
                      color: AppColors.blue,
                    ),
                    title: Text(isAmharic ? 'ድምፅ' : 'Sound'),
                    trailing: Switch(
                      value: _sound,
                      activeThumbColor: AppColors.blue,
                      onChanged: (v) {
                        setSheetState(() => _sound = v);
                        setState(() => _sound = v);
                      },
                    ),
                  ),

                  const Divider(height: 1, color: AppColors.greyLight),

                  // Vibration switch
                  ListTile(
                    leading: const Icon(
                      Icons.vibration_outlined,
                      color: AppColors.blue,
                    ),
                    title: Text(isAmharic ? 'ቫይብሬሽን' : 'Vibration'),
                    trailing: Switch(
                      value: _vibration,
                      activeThumbColor: AppColors.blue,
                      onChanged: (v) {
                        setSheetState(() => _vibration = v);
                        setState(() => _vibration = v);
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;
    final subtitle = _sound
        ? (isAmharic ? 'ንቁ' : 'On')
        : (isAmharic ? 'ጠፍቷል' : 'Off');

    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.volume_up_outlined,
          title: isAmharic ? 'ድምፅ' : 'Sound',
          subtitle: subtitle,
          showDivider: false,
          onTap: _openSoundSheet,
        ),
      ],
    );
  }
}
