import 'package:flutter/material.dart';
import 'settings_tile.dart';

// ***** About & Legal - "ስለ እና ህጋዊ" ራሱ ብቻ ይታያል፤ ሲነካ 5ቱ በ sheet ይመጣሉ *****
class AboutLegalCard extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onAboutTap;
  final void Function(String amh, String eng) onComingSoon;

  const AboutLegalCard({
    super.key,
    required this.isAmharic,
    required this.onAboutTap,
    required this.onComingSoon,
  });

  void _openAboutLegalSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => Padding(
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
              isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),
            SettingsTile(
              icon: Icons.info_outline_rounded,
              title: isAmharic ? 'ስለ አፕልኬሽኑ' : 'About Application',
              subtitle: isAmharic ? 'ስሪት 1.0.0' : 'Version 1.0.0',
              onTap: () {
                Navigator.pop(context);
                onAboutTap();
              },
            ),
            SettingsTile(
              icon: Icons.new_releases_outlined,
              title: isAmharic ? 'አዲስ ምን አለ' : "What's New",
              onTap: () {
                Navigator.pop(context);
                onComingSoon('የስሪት ማስታወሻዎች በቅርቡ', 'Release notes coming soon');
              },
            ),
            SettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: isAmharic ? 'የግላዊነት ፖሊሲ' : 'Privacy Policy',
              onTap: () {
                Navigator.pop(context);
                onComingSoon('የግላዊነት ፖሊሲ በቅርቡ', 'Privacy policy coming soon');
              },
            ),
            SettingsTile(
              icon: Icons.star_outline_rounded,
              title: isAmharic ? 'አፑን ደረጃ ይስጡ' : 'Rate Application',
              onTap: () {
                Navigator.pop(context);
                onComingSoon(
                  'አመሰግናለሁ! በቅርቡ ወደ Store ይወስዳል',
                  'Thanks! Store link coming soon',
                );
              },
            ),
            SettingsTile(
              icon: Icons.share_outlined,
              title: isAmharic ? 'አፑን አጋራ' : 'Share Application',
              showDivider: false,
              onTap: () {
                Navigator.pop(context);
                onComingSoon('የማጋራት ባህሪ በቅርቡ', 'Share feature coming soon');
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
          icon: Icons.info_outline_rounded,
          title: isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
          subtitle: isAmharic ? 'ስሪት 1.0.0' : 'Version 1.0.0',
          showDivider: false,
          onTap: () => _openAboutLegalSheet(context),
        ),
      ],
    );
  }
}
