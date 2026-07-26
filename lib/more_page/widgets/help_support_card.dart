import 'package:flutter/material.dart';
import 'settings_tile.dart';

// ***** Help & Support - FAQ/Guide/Video + "እኛን ያግኙን" (sheet) + Feedback (መጨረሻ) *****
class HelpSupportCard extends StatelessWidget {
  final bool isAmharic;
  final void Function(String amh, String eng) onComingSoon;

  const HelpSupportCard({
    super.key,
    required this.isAmharic,
    required this.onComingSoon,
  });

  void _openContactSheet(BuildContext context) {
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
              isAmharic ? 'እኛን ያግኙን' : 'Contact Us',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 10),
            SettingsTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'WhatsApp',
              subtitle: isAmharic ? 'ኦፊሴላዊ ድጋፍ' : 'Official Support',
              onTap: () {
                Navigator.pop(context);
                onComingSoon(
                  'WhatsApp ድጋፍ በቅርቡ',
                  'WhatsApp support coming soon',
                );
              },
            ),
            SettingsTile(
              icon: Icons.send_rounded,
              title: 'Telegram',
              subtitle: isAmharic ? 'ኦፊሴላዊ ቻናል' : 'Official Channel',
              onTap: () {
                Navigator.pop(context);
                onComingSoon(
                  'Telegram ቻናል በቅርቡ',
                  'Telegram channel coming soon',
                );
              },
            ),
            SettingsTile(
              icon: Icons.email_outlined,
              title: isAmharic ? 'ኢሜይል' : 'Email',
              subtitle: 'support@yourdomain.com',
              showDivider: false,
              onTap: () {
                Navigator.pop(context);
                onComingSoon('ኢሜይል ድጋፍ በቅርቡ', 'Email support coming soon');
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
          icon: Icons.quiz_outlined,
          title: isAmharic ? 'ተደጋጋሚ ጥያቄዎች' : 'FAQ',
          onTap: () => onComingSoon('FAQ በቅርቡ ይመጣል', 'FAQ coming soon'),
        ),
        SettingsTile(
          icon: Icons.menu_book_outlined,
          title: isAmharic ? 'የተጠቃሚ መመሪያ' : 'User Guide',
          onTap: () =>
              onComingSoon('የተጠቃሚ መመሪያ በቅርቡ ይመጣል', 'User guide coming soon'),
        ),
        SettingsTile(
          icon: Icons.play_circle_outline_rounded,
          title: isAmharic ? 'የቪዲዮ ትምህርት' : 'Video Tutorial',
          onTap: () => onComingSoon(
            'የቪዲዮ ትምህርት በቅርቡ ይመጣል',
            'Video tutorial coming soon',
          ),
        ),
        SettingsTile(
          icon: Icons.support_agent_outlined,
          title: isAmharic ? 'እኛን ያግኙን' : 'Contact Us',
          onTap: () => _openContactSheet(context),
        ),
        SettingsTile(
          icon: Icons.forum_outlined,
          title: isAmharic ? 'በአፑ ውስጥ ቻት' : 'In-App Chat',
          subtitle: isAmharic ? 'በቅርቡ ይመጣል' : 'Coming soon',
          enabled: false,
          showDivider: false,
          trailing: const SizedBox.shrink(),
        ),
      ],
    );
  }
}
