import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';

// ***** ቋንቋ - Owner እና Employee ሁለቱም ይህን ይጠቀማሉ *****
class SharedLanguageCard extends StatelessWidget {
  final bool isAmharic;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;

  const SharedLanguageCard({
    super.key,
    required this.isAmharic,
    required this.currentLanguage,
    required this.onLanguageChanged,
  });

  void _showLanguageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(
          isAmharic ? 'ቋንቋ ይምረጡ' : 'Choose Language',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('አማርኛ'),
              trailing: currentLanguage == 'አማርኛ'
                  ? const Icon(Icons.check, color: AppColors.blue)
                  : null,
              onTap: () {
                onLanguageChanged('አማርኛ');
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              title: const Text('English'),
              trailing: currentLanguage == 'English'
                  ? const Icon(Icons.check, color: AppColors.blue)
                  : null,
              onTap: () {
                onLanguageChanged('English');
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.language_rounded,
          title: isAmharic ? 'ቋንቋ' : 'Language',
          subtitle: currentLanguage,
          showDivider: false,
          onTap: () => _showLanguageDialog(context),
        ),
      ],
    );
  }
}
