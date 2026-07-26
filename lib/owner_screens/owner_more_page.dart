import 'package:flutter/material.dart';

import 'about_app_page.dart';
import '../more_page/more_theme.dart';
import '../more_page/widgets/settings_tile.dart';
import '../more_page/widgets/profile_section.dart';
import '../more_page/widgets/premium_status_card.dart';
import '../more_page/widgets/payment_sources_card.dart';
import '../more_page/widgets/security_settings_card.dart';
import '../more_page/widgets/notification_settings_card.dart';
import '../more_page/widgets/help_support_card.dart';
import '../more_page/widgets/about_legal_card.dart';
import '../more_page/widgets/account_settings_card.dart';
import '../more_page/widgets/donation_card.dart';
import '../more_page/widgets/logout_section.dart';

// ***** "ተጨማሪ" ገፅ - የአፑ Control Center *****
class OwnerMorePage extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final String ownerName;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToPremium;

  const OwnerMorePage({
    super.key,
    required this.isAmharic,
    required this.businessName,
    this.ownerName = 'ባለቤት',
    required this.currentLanguage,
    required this.onLanguageChanged,
    this.onGoToHome,
    this.onGoToPremium,
  });

  @override
  State<OwnerMorePage> createState() => _OwnerMorePageState();
}

class _OwnerMorePageState extends State<OwnerMorePage> {
  // TODO: Firebase ሲገናኝ የሚከተሉት ከ Firestore/Auth ይምጡ - ለሙከራ mock data ብቻ
  final bool _isPremiumUser = false;
  final int _premiumDaysLeft = 45;
  String _phoneNumber = '+251 91 234 5678';
  late String _ownerNameLocal;
  late String _businessNameLocal;

  @override
  void initState() {
    super.initState();
    _ownerNameLocal = widget.ownerName;
    _businessNameLocal = widget.businessName;
  }

  void _showComingSoon(String amharicText, String englishText) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.isAmharic ? amharicText : englishText),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showLanguageDialog() {
    final isAmharic = widget.isAmharic;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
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
              trailing: widget.currentLanguage == 'አማርኛ'
                  ? const Icon(Icons.check, color: MoreTheme.primary)
                  : null,
              onTap: () {
                widget.onLanguageChanged('አማርኛ');
                Navigator.pop(context);
              },
            ),
            ListTile(
              title: const Text('English'),
              trailing: widget.currentLanguage == 'English'
                  ? const Icon(Icons.check, color: MoreTheme.primary)
                  : null,
              onTap: () {
                widget.onLanguageChanged('English');
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openAboutPage() {
    final isAmharic = widget.isAmharic;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: MoreTheme.primary,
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

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;

    return Scaffold(
      backgroundColor: MoreTheme.pageBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Profile
              ProfileSection(
                ownerName: _ownerNameLocal,
                businessName: _businessNameLocal,
                phoneNumber: _phoneNumber,
                isAmharic: isAmharic,
                onProfileUpdated: (data) => setState(() {
                  _ownerNameLocal = data['name'] ?? _ownerNameLocal;
                  _businessNameLocal = data['business'] ?? _businessNameLocal;
                }),
              ),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 2. Premium
              PremiumStatusCard(
                isAmharic: isAmharic,
                isPremium: _isPremiumUser,
                daysLeft: _premiumDaysLeft,
                onTap: widget.onGoToPremium,
              ),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 3. Main Settings
              MoreSectionTitle(isAmharic ? 'ማስተካከያ' : 'Settings'),
              MoreSectionCard(
                children: [
                  SettingsTile(
                    icon: Icons.language_rounded,
                    title: isAmharic ? 'ቋንቋ' : 'Language',
                    subtitle: widget.currentLanguage,
                    showDivider: false,
                    onTap: _showLanguageDialog,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              PaymentSourcesCard(
                isAmharic: isAmharic,
                isPremium: _isPremiumUser,
                onGoToPremium: widget.onGoToPremium,
              ),
              const SizedBox(height: 12),
              SecuritySettingsCard(isAmharic: isAmharic),
              const SizedBox(height: 12),
              NotificationSettingsCard(isAmharic: isAmharic),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 4. Help & Support
              MoreSectionTitle(isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support'),
              HelpSupportCard(
                isAmharic: isAmharic,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 5. About & Legal
              MoreSectionTitle(isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal'),
              AboutLegalCard(
                isAmharic: isAmharic,
                onAboutTap: _openAboutPage,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 6. Account
              MoreSectionTitle(isAmharic ? 'አካውንት' : 'Account'),
              AccountSettingsCard(
                isAmharic: isAmharic,
                phoneNumber: _phoneNumber,
                onPhoneUpdated: (newPhone) =>
                    setState(() => _phoneNumber = newPhone),
              ),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 7. Buy me a coffee
              DonationCard(isAmharic: isAmharic),
              const SizedBox(height: MoreTheme.sectionSpacing),

              // 8. Logout
              LogoutSection(
                isAmharic: isAmharic,
                onLoggedOut: () {
                  // TODO: ወደፊት Firebase signOut() እዚህ ይገባል
                  _showComingSoon('ወጥተዋል (Demo)', 'Logged out (Demo)');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
