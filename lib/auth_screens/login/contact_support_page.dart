import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/core/app_colors.dart';

class ContactSupportPage extends StatelessWidget {
  final String language;

  const ContactSupportPage({super.key, required this.language});

  bool get _isAmharic => language == 'አማርኛ';

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      debugPrint('Could not launch $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = AppColors.blue;

    final String title = _isAmharic ? 'እኛን ያግኙን' : 'Contact Support';

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.blue,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.black,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isAmharic
                  ? 'ከእኛ ጋር ለመገናኘት አንዱን ይምረጡ'
                  : 'Choose one of the options below to reach us',
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.greyDark,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 30),

            _ContactOption(
              icon: Icons.email_outlined,
              label: 'Email',
              subtitle: 'support@paybirr.com',
              color: primary,
              onTap: () => _launch('mailto:support@paybirr.com'),
            ),
            const SizedBox(height: 16),

            _ContactOption(
              icon: Icons.send_rounded,
              label: 'Telegram',
              subtitle: 't.me/paybirr',
              color: const Color(0xFF229ED9),
              onTap: () => _launch('https://t.me/paybirr'),
            ),
            const SizedBox(height: 16),

            _ContactOption(
              icon: Icons.chat_rounded,
              label: 'WhatsApp',
              subtitle: '+251 000 000 000',
              color: const Color(0xFF25D366),
              onTap: () => _launch('https://wa.me/251000000000'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ContactOption({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.greyDark,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.blue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
