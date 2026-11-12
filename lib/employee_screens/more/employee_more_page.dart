import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../services/internet_connection_monitor.dart';
import '../../shared/more/help/shared_help_support_card.dart';
import '../../shared/more/about/shared_about_legal_card.dart';
import '../../shared/more/security/shared_security_settings_card.dart';
import '../../shared/more/sound/shared_sound_settings_card.dart';
import '../../shared/more/language/shared_language_card.dart';
import 'employee_more_profile_card.dart';
import 'employee_more_section.dart';
import 'employee_more_tile.dart';
import '../../owner_screens/widgets/owner_session_actions.dart';
import 'employee_more_sheets.dart';

class EmployeeMorePage extends StatefulWidget {
  // ከላይኛው ኮድ የመጡት የቋንቋ መቀበያዎች
  final bool isAmharic;
  final InternetConnectionMonitor internetMonitor;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;

  const EmployeeMorePage({
    super.key,
    required this.isAmharic,
    required this.internetMonitor,
    required this.currentLanguage,
    required this.onLanguageChanged,
  });

  @override
  State<EmployeeMorePage> createState() => _EmployeeMorePageState();
}

class _EmployeeMorePageState extends State<EmployeeMorePage> {
  // TODO: Replace with Firebase Auth / Firestore.
  // Profile data sourced from AppSession.
  late String _fullName;
  late String _phoneNumber;

  // Shop name: will come from AppSession.businessName once employee is connected.
  // TODO: Replace with Firebase Auth / Firestore.
  late String _shopName;

  final String _lastSyncLabel = 'ከ30 ሰከንድ በፊት';

  @override
  void initState() {
    super.initState();
    // TODO: Replace with Firebase Auth / Firestore.
    _fullName = AppSession.fullName.isNotEmpty
        ? AppSession.fullName
        : (AppSession.employeeName.isNotEmpty
              ? AppSession.employeeName
              : 'አበበ ተስፋዬ');
    _phoneNumber = AppSession.phoneNumber.isNotEmpty
        ? AppSession.phoneNumber
        : '+251 91 234 5678';
    _shopName = AppSession.businessName.isNotEmpty
        ? AppSession.businessName
        : 'አቢሲኒያ ንግድ';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: Text(
          widget.isAmharic ? 'ተጨማሪ' : 'More',
          style: const TextStyle(
            color: AppColors.black,
            fontWeight: FontWeight.bold,
            fontSize: 19,
          ),
        ),
        centerTitle: false,
        backgroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // የፕሮፋይል ካርድ
          EmployeeMoreProfileCard(
            fullName: _fullName,
            phoneNumber: _phoneNumber,
            internetMonitor: widget.internetMonitor,
            lastSyncLabel: _lastSyncLabel,
            isAmharic: widget.isAmharic,
          ),
          const SizedBox(height: 20),
          // የቋንቋ ክፍል — shared with Owner
          SharedLanguageCard(
            isAmharic: widget.isAmharic,
            currentLanguage: widget.currentLanguage,
            onLanguageChanged: widget.onLanguageChanged,
          ),
          const SizedBox(height: 20),
          // ደህንነት — shared with Owner
          SharedSecuritySettingsCard(isAmharic: widget.isAmharic),
          // ገጽታ
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.dark_mode_outlined,
                title: widget.isAmharic ? 'ገፅታ' : 'Theme',
                subtitle: widget.isAmharic ? 'በቅርቡ ይመጣል' : 'Coming soon',
                onTap: null,
              ),
            ],
          ),
          // ድምፅ — shared with Owner
          SharedSoundSettingsCard(isAmharic: widget.isAmharic),
          // እገዛ እና ድጋፍ — shared with Owner
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              widget.isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: AppColors.greyDark,
              ),
            ),
          ),
          SharedHelpSupportCard(
            isAmharic: widget.isAmharic,
            onComingSoon: (amh, eng) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(widget.isAmharic ? amh : eng),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          // ስለ እና ህጋዊ መረጃ — shared with Owner
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              widget.isAmharic ? 'ስለ እና ህጋዊ መረጃ' : 'About & Legal',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: AppColors.greyDark,
              ),
            ),
          ),
          SharedAboutLegalCard(
            isAmharic: widget.isAmharic,
            onComingSoon: (amh, eng) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(widget.isAmharic ? amh : eng),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          // የአካውንት አስተዳደር
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.person_outline,
                title: widget.isAmharic
                    ? 'የአካውንት አስተዳደር'
                    : 'Account Management',
                subtitle: widget.isAmharic
                    ? 'ስልክ ቁጥር መቀየር እና አካውንት ማጥፋት'
                    : 'Manage your account',
                onTap: () => showAccountManagementSheet(
                  context,
                  isAmharic: widget.isAmharic,
                ),
              ),
            ],
          ),
          // O28: same two session actions as the owner (G1)
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.lock_outline_rounded,
                title: widget.isAmharic ? 'አፑን ቆልፍ' : 'Lock app',
                subtitle: widget.isAmharic
                    ? 'ወደ አፑ ለመመለስ PIN ያስፈልጋል።'
                    : 'Your PIN is needed to return.',
                trailingType: EmployeeMoreTileTrailing.none,
                onTap: () => lockOwnerApp(context),
              ),
              EmployeeMoreTile(
                icon: Icons.logout_rounded,
                title: widget.isAmharic
                    ? 'ከአካውንት ሙሉ በሙሉ ውጣ'
                    : 'Sign out completely',
                subtitle: widget.isAmharic
                    ? 'ለመመለስ OTP ያስፈልጋል።'
                    : 'OTP is needed to return.',
                isDanger: true,
                trailingType: EmployeeMoreTileTrailing.none,
                onTap: () => confirmFullSignOut(
                  context,
                  isAmharic: widget.isAmharic,
                  forEmployee: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
