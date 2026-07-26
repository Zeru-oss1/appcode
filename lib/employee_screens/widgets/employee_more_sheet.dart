import 'package:flutter/material.dart';
import '../../shared_widgets/more_menu_tile.dart';
import '../../owner_screens/about_app_page.dart';

void showEmployeeMoreSheet(
  BuildContext context, {
  required String currentLanguage,
  required ValueChanged<String> onLanguageChanged,
}) {
  String selected = currentLanguage;

  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        bool isAmharic = selected == 'አማርኛ';
        return Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAmharic ? 'ተጨማሪ' : 'More',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          onLanguageChanged('አማርኛ');
                          setSheetState(() => selected = 'አማርኛ');
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selected == 'አማርኛ'
                              ? const Color(0xFF0052CC)
                              : Colors.white,
                          side: const BorderSide(color: Color(0xFF0052CC)),
                        ),
                        child: Text(
                          'አማርኛ',
                          style: TextStyle(
                            color: selected == 'አማርኛ'
                                ? Colors.white
                                : const Color(0xFF0052CC),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          onLanguageChanged('English');
                          setSheetState(() => selected = 'English');
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: selected == 'English'
                              ? const Color(0xFF0052CC)
                              : Colors.white,
                          side: const BorderSide(color: Color(0xFF0052CC)),
                        ),
                        child: Text(
                          'English',
                          style: TextStyle(
                            color: selected == 'English'
                                ? Colors.white
                                : const Color(0xFF0052CC),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                MoreMenuTile(
                  icon: Icons.notifications_active_outlined,
                  title: isAmharic ? 'የኖቲፊኬሽን ድምፅ' : 'Notification Sound',
                  onTap: () => Navigator.pop(context),
                ),
                MoreMenuTile(
                  icon: Icons.coffee,
                  title: isAmharic ? 'ቡና ይግዙልኝ' : 'Buy me a coffee',
                  onTap: () => Navigator.pop(context),
                ),
                MoreMenuTile(
                  icon: Icons.privacy_tip_outlined,
                  title: isAmharic ? 'የግላዊነት መመሪያ' : 'Privacy Policy',
                  onTap: () => Navigator.pop(context),
                ),
                MoreMenuTile(
                  icon: Icons.help_outline,
                  title: isAmharic ? 'እገዛ' : 'Help',
                  onTap: () => Navigator.pop(context),
                ),
                MoreMenuTile(
                  icon: Icons.feedback_outlined,
                  title: isAmharic ? 'አስተያየት ይስጡ' : 'Feedback',
                  onTap: () => Navigator.pop(context),
                ),
                MoreMenuTile(
                  icon: Icons.info_outline,
                  title: isAmharic ? 'ስለ አፑ' : 'About App',
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            AboutAppPage(isAmharic: isAmharic),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
