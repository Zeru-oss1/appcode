import 'package:flutter/material.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';
import 'about_app_page.dart';
import 'installed_app_version.dart';

// ***** ስለ እና ህጋዊ መረጃ - Owner እና Employee ሁለቱም ይህን ይጠቀማሉ *****
//
// ሲነካ bottom sheet ይከፈታል — inside:
//   • ስለ አፕልኬሽኑ  → AboutAppPage ይከፍታል
//   • የግላዊነት ፖሊሲ → Navigator.pop (coming soon)
//   • አፑን ደረጃ ይስጡ → Navigator.pop (coming soon)
//   • አፑን አጋራ     → Navigator.pop (coming soon)
class SharedAboutLegalCard extends StatelessWidget {
  final bool isAmharic;
  final void Function(String amh, String eng) onComingSoon;

  const SharedAboutLegalCard({
    super.key,
    required this.isAmharic,
    required this.onComingSoon,
  });

  void _openAboutPage(BuildContext rootContext) {
    Navigator.push(
      rootContext,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: const Color(0xFF0052CC),
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              isAmharic ? 'ስለ አፑ' : 'About App',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          body: AboutAppPage(isAmharic: isAmharic),
        ),
      ),
    );
  }

  void _openSheet(BuildContext rootContext) {
    showModalBottomSheet(
      context: rootContext,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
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
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),
            // ስለ አፕልኬሽኑ
            FutureBuilder<String?>(
              future: InstalledAppVersion.value,
              builder: (_, snapshot) => SettingsTile(
                icon: Icons.info_outline_rounded,
                title: isAmharic ? 'ስለ አፕልኬሽኑ' : 'About Application',
                subtitle: InstalledAppVersion.label(snapshot, isAmharic),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _openAboutPage(rootContext);
                },
              ),
            ),
            // የግላዊነት ፖሊሲ — employee screen ላይ ነበር
            SettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: isAmharic ? 'የግላዊነት ፖሊሲ' : 'Privacy Policy',
              onTap: () => Navigator.pop(sheetCtx),
            ),
            // አፑን ደረጃ ይስጡ
            SettingsTile(
              icon: Icons.star_outline_rounded,
              title: isAmharic ? 'አፑን ደረጃ ይስጡ' : 'Rate Application',
              onTap: () => Navigator.pop(sheetCtx),
            ),
            // አፑን አጋራ
            SettingsTile(
              icon: Icons.share_outlined,
              title: isAmharic ? 'አፑን አጋራ' : 'Share Application',
              showDivider: false,
              onTap: () => Navigator.pop(sheetCtx),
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
        FutureBuilder<String?>(
          future: InstalledAppVersion.value,
          builder: (_, snapshot) => SettingsTile(
            icon: Icons.info_outline_rounded,
            title: isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
            subtitle: InstalledAppVersion.label(snapshot, isAmharic),
            showDivider: false,
            onTap: () => _openSheet(context),
          ),
        ),
      ],
    );
  }
}
