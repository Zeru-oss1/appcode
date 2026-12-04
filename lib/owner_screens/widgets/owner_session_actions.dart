import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/auth_screens/login/login_page.dart';

// G1 / O12 — the two session actions shared by owner/employee drawer & More:
//
// 1. Lock app ("አፑን ቆልፍ"): NOT a logout. Firebase session, uid-bound native
//    scope and payment capture stay active. PR 2: opens LoginPage with the own
//    number partly hidden; «ቀጥል» → PIN (no OTP).
// 2. Sign out completely ("ከአካውንት ሙሉ በሙሉ ውጣ"): PR 2 — always a real
//    sign-out: Firebase signOut, capture/sync/listeners stopped, Trusted
//    Session revoked, LoginPage blank → OTP + PIN to return.
// O28: the employee uses the same two actions (forEmployee only changes the
// dialog wording; employees never capture payments).

/// 🔒 አፑን ቆልፍ — keeps session + capture, shows LoginPage (masked number).
Future<void> lockOwnerApp(BuildContext context) async {
  await AppSession.lockApp();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginPage()),
    (route) => false,
  );
}

bool _signOutOpen = false;

/// 🚪 ከአካውንት ሙሉ በሙሉ ውጣ — confirmation → [AppSession.signOutFully] with
/// the remembered number cleared → blank LoginPage (OTP + PIN to return).
Future<void> confirmFullSignOut(
  BuildContext context, {
  required bool isAmharic,
  VoidCallback? onSignedOut,
  bool forEmployee = false,
}) async {
  if (_signOutOpen) return;
  _signOutOpen = true;
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'ከአካውንት ይውጡ?' : 'Sign out of your account?',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          forEmployee
              ? (isAmharic
                    ? 'ሲመለሱ ስልክ ቁጥርዎን አስገብተው በOTP + PIN መግባት ያስፈልግዎታል።'
                    : 'To come back you will need your phone number, an OTP and your PIN.')
              : (isAmharic
                    ? 'ከወጡ በኋላ PayBirr በዚህ ስልክ አዲስ ክፍያዎችን አይመዘግብም። ሲመለሱ ስልክ ቁጥርዎን አስገብተው በOTP + PIN መግባት ያስፈልግዎታል።'
                    : 'After signing out, PayBirr will not record new payments on this phone. To come back you will need your phone number, an OTP and your PIN.'),
          style: const TextStyle(fontSize: 14, color: AppColors.greyDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              isAmharic ? 'ይቅር' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              isAmharic ? 'ውጣ' : 'Sign out',
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final result = await AppSession.signOutFully(clearRememberedPhone: true);

    if (!result.firebaseSignedOut) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isAmharic
                  ? 'መውጣት አልተሳካም። እባክዎ እንደገና ይሞክሩ።'
                  : 'Sign out failed. Please try again.',
            ),
          ),
        );
      }
      return;
    }

    if (!result.localCleanupComplete && context.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'ወጥተዋል። የስልኩ ጽዳት አልተጠናቀቀም። ክፍያ መቀበል ዝግ ነው። PayBirr ሲከፈት እንደገና ይሞክራል።'
                : 'Signed out. Phone cleanup did not finish. Payment capture stays off; PayBirr retries on next start.',
          ),
        ),
      );
    }

    onSignedOut?.call();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  } finally {
    _signOutOpen = false;
  }
}
