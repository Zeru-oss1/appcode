import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import 'employee_more_profile_card.dart';
import 'employee_more_section.dart';
import 'employee_more_tile.dart';
import 'employee_more_sheets.dart';
import 'employee_more_dialogs.dart';

class EmployeeMorePage extends StatefulWidget {
  // ከላይኛው ኮድ የመጡት የቋንቋ መቀበያዎች
  final bool isAmharic;
  final String currentLanguage;
  final ValueChanged<String> onLanguageChanged;

  const EmployeeMorePage({
    super.key,
    required this.isAmharic,
    required this.currentLanguage,
    required this.onLanguageChanged,
  });

  @override
  State<EmployeeMorePage> createState() => _EmployeeMorePageState();
}

class _EmployeeMorePageState extends State<EmployeeMorePage> {
  bool _fingerprintEnabled = false;
  bool _autoLockEnabled = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;

  final String _fullName = 'አበበ ተስፋዬ';
  final String _phoneNumber = '+251 91 234 5678';
  final String _shopName = 'አቢሲኒያ ንግድ';
  final bool _isOnline = true;
  final String _lastSyncLabel = 'ከ30 ሰከንድ በፊት';

  // ከላይኛው ኮድ የመጣው የቋንቋ መምረጫ Dialog
  void _showLanguageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(
          widget.isAmharic ? 'ቋንቋ ይምረጡ' : 'Choose Language',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('አማርኛ'),
              trailing: widget.currentLanguage == 'አማርኛ'
                  ? const Icon(Icons.check, color: Color(0xFF0052CC))
                  : null,
              onTap: () {
                widget.onLanguageChanged('አማርኛ');
                Navigator.pop(context);
              },
            ),
            ListTile(
              title: const Text('English'),
              trailing: widget.currentLanguage == 'English'
                  ? const Icon(Icons.check, color: Color(0xFF0052CC))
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
            isOnline: _isOnline,
            lastSyncLabel: _lastSyncLabel,
          ),
          const SizedBox(height: 20),
          // የቋንቋ ክፍል
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.language,
                title: widget.isAmharic ? 'ቋንቋ' : 'Language',
                subtitle: widget.currentLanguage,
                onTap: () => _showLanguageDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // ደህንነት
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.lock_outline,
                title: widget.isAmharic ? 'ደህንነት' : 'Security',
                subtitle: widget.isAmharic
                    ? 'የደህንነት አማራጮችን እዚህ ይክፈቱ'
                    : 'Manage security options',
                onTap: () => showSecurityOptionsSheet(
                  context,
                  isAmharic: widget.isAmharic,
                  fingerprintEnabled: _fingerprintEnabled,
                  onFingerprintChanged: (val) =>
                      setState(() => _fingerprintEnabled = val),
                  autoLockEnabled: _autoLockEnabled,
                  onAutoLockChanged: (val) =>
                      setState(() => _autoLockEnabled = val),
                ),
              ),
            ],
          ),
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
          // ማሳወቂያ
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.volume_up_outlined,
                title: widget.isAmharic ? 'ድምፅ' : 'Sound',
                subtitle: widget.isAmharic ? 'የድምፅ እና ቫይብሬሽን ማስተካከያ' : 'Manage sound & vibration',
                onTap: () => showSoundOptionsSheet(
                  context,
                  isAmharic: widget.isAmharic,
                  soundEnabled: _soundEnabled,
                  onSoundChanged: (val) => setState(() => _soundEnabled = val),
                  vibrationEnabled: _vibrationEnabled,
                  onVibrationChanged: (val) => setState(() => _vibrationEnabled = val),
                ),
              ),
            ],
          ),
          // እገዛ
          EmployeeMoreSection(
            label: widget.isAmharic ? 'እገዛ' : 'Help',
            tiles: [
              EmployeeMoreTile(
                icon: Icons.menu_book_outlined,
                title: widget.isAmharic ? 'አጠቃቀም መመሪያ' : 'User Guide',
                onTap: () {},
              ),
              EmployeeMoreTile(
                icon: Icons.support_agent_outlined,
                title: 'Contact Support',
                onTap: () => showContactSupportSheet(context),
              ),
              EmployeeMoreTile(
                icon: Icons.feedback_outlined,
                title: widget.isAmharic ? 'አስተያየት ይስጡን' : 'Give Feedback',
                subtitle: widget.isAmharic
                    ? 'ያጋጠመዎትን ችግር ያሳውቁን'
                    : 'Let us know if you faced any issues',
                onTap: () => showFeedbackSheet(
                  context,
                  employeeId: 'TODO_employeeId',
                  employeeName: _fullName,
                  shopId: 'TODO_shopId',
                  shopName: _shopName,
                  phoneNumber: _phoneNumber,
                ),
              ),
              EmployeeMoreTile(
                icon: Icons.help_outline,
                title: 'FAQ',
                subtitle: widget.isAmharic
                    ? 'በብዛት የሚጠየቁ ጥያቄዎች'
                    : 'Frequently Asked Questions',
                onTap: () {},
              ),
            ],
          ),
          // ስለ አፑ
          EmployeeMoreSection(
            label: widget.isAmharic ? 'ስለ' : 'About',
            tiles: [
              EmployeeMoreTile(
                icon: Icons.info_outline,
                title: 'PayBirr',
                trailingType: EmployeeMoreTileTrailing.text,
                trailingText: 'v1.0.0',
                onTap: () {},
              ),
              EmployeeMoreTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy Policy',
                onTap: () {},
              ),
            ],
          ),
          // የአካውንት አስተዳደር
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.person_outline,
                title: widget.isAmharic ? 'የአካውንት አስተዳደር' : 'Account Management',
                subtitle: widget.isAmharic ? 'ስልክ ቁጥር መቀየር እና አካውንት ማጥፋት' : 'Manage your account',
                onTap: () => showAccountManagementSheet(context, isAmharic: widget.isAmharic),
              ),
            ],
          ),
          // መውጫ
          EmployeeMoreSection(
            tiles: [
              EmployeeMoreTile(
                icon: Icons.logout,
                title: 'Logout',
                isDanger: true,
                trailingType: EmployeeMoreTileTrailing.none,
                onTap: () =>
                    showLogoutConfirmDialog(context, onConfirmed: () {}),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
