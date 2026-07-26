import 'package:flutter/material.dart';
import 'settings_tile.dart';
import '../more_theme.dart';
import '../dialogs/pin_verify_dialog.dart';
import '../dialogs/change_phone_sheet.dart';
import '../dialogs/delete_account_dialog.dart';

// ***** Account: Change Phone + Delete Account (ሁለቱም በ PIN/Biometric ይጠበቃሉ) *****
class AccountSettingsCard extends StatelessWidget {
  final bool isAmharic;
  final String phoneNumber;
  final ValueChanged<String> onPhoneUpdated;

  const AccountSettingsCard({
    super.key,
    required this.isAmharic,
    required this.phoneNumber,
    required this.onPhoneUpdated,
  });

  Future<void> _handleChangePhone(BuildContext context) async {
    final verified = await showPinVerifyDialog(context, isAmharic: isAmharic);
    if (!verified || !context.mounted) return;
    showChangePhoneSheet(
      context,
      isAmharic: isAmharic,
      currentPhone: phoneNumber,
      onPhoneUpdated: onPhoneUpdated,
    );
  }

  Future<void> _handleDeleteAccount(BuildContext context) async {
    final verified = await showPinVerifyDialog(context, isAmharic: isAmharic);
    if (!verified || !context.mounted) return;
    showDeleteAccountDialog(
      context,
      isAmharic: isAmharic,
      onConfirmed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAmharic
                  ? 'የማጥፋት ጥያቄዎ ተቀብሏል (Demo)'
                  : 'Deletion request received (Demo)',
            ),
            behavior: SnackBarBehavior.floating,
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
          icon: Icons.phone_android_rounded,
          title: isAmharic ? 'ስልክ ቁጥር ቀይር' : 'Change Phone Number',
          subtitle: phoneNumber,
          onTap: () => _handleChangePhone(context),
        ),
        SettingsTile(
          icon: Icons.delete_outline_rounded,
          iconColor: MoreTheme.danger,
          title: isAmharic ? 'አካውንት አጥፋ' : 'Delete Account',
          showDivider: false,
          onTap: () => _handleDeleteAccount(context),
        ),
      ],
    );
  }
}
