import 'package:flutter/material.dart';
import '../../../core/core/app_colors.dart';
import '../../../services/app_session.dart';
import '../../../auth_screens/pin_login_screen.dart';

// ***** Logout - Full Width Outlined, Red Border/Text *****
class LogoutSection extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onLoggedOut;

  const LogoutSection({
    super.key,
    required this.isAmharic,
    required this.onLoggedOut,
  });

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(
          isAmharic ? 'ከአካውንቱ መውጣት ይፈልጋሉ?' : 'Log out of your account?',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              isAmharic ? 'ይቅር' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context); // close dialog
              onLoggedOut();
              // TODO: Replace with Firebase Auth / Firestore.
              await AppSession.clearSession();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => PinLoginScreen(
                      language: AppSession.language,
                      onSuccess: () {},
                    ),
                  ),
                  (route) => false,
                );
              }
            },
            child: Text(
              isAmharic ? 'ውጣ' : 'Log out',
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: () => _confirmLogout(context),
        icon: const Icon(
          Icons.logout_rounded,
          color: AppColors.error,
          size: 18,
        ),
        label: Text(
          isAmharic ? 'ከአካውንት ውጣ' : 'Log out',
          style: const TextStyle(
            color: AppColors.error,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.error),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
