import 'package:flutter/material.dart';
import '../../../owner_screens/more/widgets/settings_tile.dart';

// ***** እገዛ እና ድጋፍ - Owner እና Employee ሁለቱም ይህን ይጠቀማሉ *****
//
// [onContactTap]  — null ከሆነ built-in contact sheet ይከፈታል
// [onFeedbackTap] — null ከሆነ built-in feedback form sheet ይከፈታል
class SharedHelpSupportCard extends StatelessWidget {
  final bool isAmharic;
  final void Function(String amh, String eng) onComingSoon;
  final VoidCallback? onContactTap;
  final VoidCallback? onFeedbackTap;

  const SharedHelpSupportCard({
    super.key,
    required this.isAmharic,
    required this.onComingSoon,
    this.onContactTap,
    this.onFeedbackTap,
  });

  void _openContactSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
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
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isAmharic ? 'ድጋፍ ያግኙ' : 'Contact Us',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF111827),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.email_outlined,
                    color: Color(0xFF0052CC),
                  ),
                  title: const Text('Email'),
                  subtitle: const Text('support@paybirr.com'),
                  onTap: () => Navigator.pop(ctx),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.send_rounded,
                    color: Color(0xFF0052CC),
                  ),
                  title: const Text('Telegram'),
                  subtitle: const Text('@paybirr_support'),
                  onTap: () => Navigator.pop(ctx),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.chat_outlined,
                    color: Color(0xFF0052CC),
                  ),
                  title: const Text('WhatsApp'),
                  subtitle: const Text('+251 900 000 000'),
                  onTap: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openFeedbackSheet(BuildContext context) {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAmharic ? 'አስተያየትዎን ይላኩልን' : 'Send Feedback',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isAmharic
                    ? 'ያጋጠምዎትን ችግር ወይም ማሻሻያ ሃሳብ ይፃፉልን። አስተያየትዎ PayBirrን ለማሻሻል ይረዳናል።'
                    : 'Write about any issue or improvement idea. Your feedback helps us improve PayBirr.',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF6B7280),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: isAmharic ? 'አስተያየትዎን እዚህ ይፃፉ...' : 'Write here...',
                  filled: true,
                  fillColor: const Color(0xFFF3F4F6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.all(14),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: Text(isAmharic ? 'ላክ' : 'Send'),
                  onPressed: () {
                    if (controller.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAmharic
                              ? '✅ አስተያየትዎን ስለላኩልን እናመሰግናለን።'
                              : '✅ Thank you for your feedback.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MoreSectionCard(
      children: [
        SettingsTile(
          icon: Icons.quiz_outlined,
          title: isAmharic ? 'ተደጋጋሚ ጥያቄዎች (FAQ)' : 'FAQ',
          subtitle: isAmharic
              ? 'በብዛት የሚጠየቁ ጥያቄዎች'
              : 'Frequently Asked Questions',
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
          onTap: () => onContactTap != null
              ? onContactTap!()
              : _openContactSheet(context),
        ),
        SettingsTile(
          icon: Icons.feedback_outlined,
          title: isAmharic ? 'አስተያየት ይስጡን' : 'Give Feedback',
          subtitle: isAmharic
              ? 'ያጋጠምዎትን ችግር ያሳውቁን'
              : 'Let us know if you faced any issues',
          onTap: () => onFeedbackTap != null
              ? onFeedbackTap!()
              : _openFeedbackSheet(context),
        ),
        // "በአፑ ውስጥ ቻት" ተወግዷል — employee screen ላይ የለም
      ],
    );
  }
}
