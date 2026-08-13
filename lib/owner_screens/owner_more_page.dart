import 'dart:async';
import 'package:flutter/material.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/payment_limit_service.dart';
import '../shared/more/help/shared_help_support_card.dart';
import '../shared/more/about/shared_about_legal_card.dart';
import '../shared/more/security/shared_security_settings_card.dart';
import '../shared/more/sound/shared_sound_settings_card.dart';
import '../shared/more/language/shared_language_card.dart';
import 'more/widgets/settings_tile.dart';
import 'more/widgets/profile_section.dart';
import 'more/widgets/premium_status_card.dart';
import 'more/widgets/payment_sources_card.dart';
import 'more/widgets/account_settings_card.dart';
import 'more/widgets/donation_card.dart';
import 'more/widgets/logout_section.dart';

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
  // ── PaymentLimitService ──────────────────────────────────────
  final _limitService = PaymentLimitService();
  StreamSubscription<bool>? _premiumSub;

  bool _isPremiumUser = false;
  int _premiumDaysLeft = 0;

  // TODO: Replace with Firebase Auth / Firestore.
  // Phone number sourced from AppSession.
  late String _phoneNumber;
  late String _ownerNameLocal;
  late String _businessNameLocal;

  @override
  void initState() {
    super.initState();
    // TODO: Replace with Firebase Auth / Firestore.
    _ownerNameLocal = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : widget.ownerName;
    _businessNameLocal = AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : widget.businessName;
    _phoneNumber = AppSession.phoneNumber.isNotEmpty
        ? AppSession.phoneNumber
        : '+251 91 234 5678';

    // ── የፕሪሚየም ሁኔታ ከ PaymentLimitService ያንብብ ──────────────
    // Re-sync on every init to handle logout/login within same session.
    // TODO: Remove when Firebase is connected.
    PaymentLimitService().debugSetPremium(AppSession.isPremium);
    _isPremiumUser = _limitService.isPremium;
    _premiumDaysLeft = _calcDaysLeft();

    // Real-time stream — ፕሪሚየም ሲቀየር UI ወዲያውኑ ይዘምናል
    _premiumSub = _limitService.isPremiumStream.listen((isPremium) {
      if (mounted) {
        setState(() {
          _isPremiumUser = isPremium;
          _premiumDaysLeft = _calcDaysLeft();
        });
      }
    });
  }

  /// Firestore ላይ premiumExpiresAt ካለ ቀሪ ቀናት ያሰላል
  int _calcDaysLeft() {
    // TODO(Firebase): premiumExpiresAt ቀጥታ ከ Firestore doc ማንበብ ሲታከል
    // ዋጋውን ከ PaymentLimitService expose አድርጎ ማምጣት ይቻላል።
    // አሁን: isPremium = true ከሆነ 30 ቀን placeholder፣ false ከሆነ 0
    return _limitService.isPremium ? 30 : 0;
  }

  @override
  void dispose() {
    _premiumSub?.cancel();
    super.dispose();
  }

  void _showComingSoon(String amharicText, String englishText) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.isAmharic ? amharicText : englishText),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAmharic = widget.isAmharic;

    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProfileSection(
                ownerName: _ownerNameLocal,
                businessName: _businessNameLocal,
                phoneNumber: _phoneNumber,
                isAmharic: isAmharic,
                onProfileUpdated: (data) async {
                  setState(() {
                    _ownerNameLocal = data['name'] ?? _ownerNameLocal;
                    _businessNameLocal = data['business'] ?? _businessNameLocal;
                  });
                  // TODO: Replace with Firebase Auth / Firestore.
                  AppSession.fullName = _ownerNameLocal;
                  AppSession.businessName = _businessNameLocal;
                  await AppSession.save();
                },
              ),
              const SizedBox(height: 24),
              PremiumStatusCard(
                isAmharic: isAmharic,
                isPremium: _isPremiumUser,
                daysLeft: _premiumDaysLeft,
                onTap: widget.onGoToPremium,
              ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'ማስተካከያ' : 'Settings'),
              SharedLanguageCard(
                isAmharic: isAmharic,
                currentLanguage: widget.currentLanguage,
                onLanguageChanged: widget.onLanguageChanged,
              ),
              const SizedBox(height: 12),
              PaymentSourcesCard(
                isAmharic: isAmharic,
                isPremium: _isPremiumUser,
                onGoToPremium: widget.onGoToPremium,
              ),
              const SizedBox(height: 12),
              SharedSecuritySettingsCard(isAmharic: isAmharic),
              const SizedBox(height: 12),
              SharedSoundSettingsCard(isAmharic: isAmharic),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support'),
              SharedHelpSupportCard(
                isAmharic: isAmharic,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal'),
              SharedAboutLegalCard(
                isAmharic: isAmharic,
                onComingSoon: _showComingSoon,
              ),
              const SizedBox(height: 24),
              MoreSectionTitle(isAmharic ? 'አካውንት' : 'Account'),
              AccountSettingsCard(
                isAmharic: isAmharic,
                phoneNumber: _phoneNumber,
                onPhoneUpdated: (newPhone) async {
                  setState(() => _phoneNumber = newPhone);
                  // TODO: Replace with Firebase Auth / Firestore.
                  AppSession.phoneNumber = newPhone;
                  await AppSession.save();
                },
              ),
              const SizedBox(height: 24),
              DonationCard(isAmharic: isAmharic),
              const SizedBox(height: 24),
              // LogoutSection handles its own pushAndRemoveUntil internally.
              LogoutSection(isAmharic: isAmharic, onLoggedOut: () {}),
            ],
          ),
        ),
      ),
    );
  }
}
