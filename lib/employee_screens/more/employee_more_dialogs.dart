import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../services/app_session.dart';
import '../../auth_screens/login/login_page.dart';

void showAccountPhoneChangeDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('ስልክ ቁጥር መቀየር'),
      content: const Text(
        'የሰራተኛ መለያ ስልክ ቁጥር በባለቤቱ ወይም በPayBirr ድጋፍ ብቻ ሊቀየር ይችላል።',
        style: TextStyle(fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ዝጋ', style: TextStyle(color: AppColors.greyDark)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'ድጋፍ ያግኙ',
            style: TextStyle(
              color: AppColors.blue,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

void showDeleteAccountDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('አካውንት ማጥፋት'),
      content: const Text(
        'የሰራተኛ መለያ በቀጥታ ሊጠፋ አይችልም። ከንግድ ባለቤትዎ ወይም ከPayBirr ድጋፍ ጋር ይገናኙ።',
        style: TextStyle(fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ዝጋ', style: TextStyle(color: AppColors.greyDark)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'ድጋፍ ያግኙ',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}

void showLogoutConfirmDialog(
  BuildContext context, {
  required VoidCallback onConfirmed,
}) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('ከአካውንትዎ መውጣት ይፈልጋሉ?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '✖ ሰርዝ',
            style: TextStyle(color: AppColors.greyDark),
          ),
        ),
        TextButton(
          onPressed: () async {
            Navigator.pop(context); // close dialog
            onConfirmed();
            // SAME-DEVICE SESSION LOCK: Firebase Auth stays signed in so a
            // returning trusted device can skip OTP. Route through
            // LoginPage (phone number entry) - it detects the same
            // trusted account/device and skips straight to PinLoginScreen
            // without sending a real OTP.
            await AppSession.clearSession();
            if (context.mounted) {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
            }
          },
          child: const Text(
            '✅ አዎ፣ ውጣ',
            style: TextStyle(
              color: AppColors.error,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
}
