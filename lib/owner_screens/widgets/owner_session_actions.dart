import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/auth_screens/login/login_page.dart';
import 'package:paybirr/auth_screens/pin_login_screen.dart';

// G1 / O12 — the two session actions shared by owner/employee drawer & More:
//
// 1. Lock app ("አፑን ቆልፍ"): NOT a logout. Firebase session, uid-bound native
//    scope and payment capture stay active; only the UI is locked behind PIN.
// 2. Sign out completely ("ከአካውንት ሙሉ በሙሉ ውጣ"): stops owner capture, sync
//    workers and listeners, and routes to LoginPage. PR 2: the owner is fully
//    signed out (empty number box, OTP + PIN). An employee returning on this
//    phone with the same number still enters via PIN.
// O28: the employee uses the same two actions (forEmployee only changes the
// dialog wording; employees never capture payments).

/// 🔒 አፑን ቆልፍ — keeps session + capture. PR 2: the owner lands on LoginPage
/// with the masked number («ቀጥል» → PIN, no OTP); employees keep the PIN screen.
Future<void> lockOwnerApp(BuildContext context) async {
  await AppSession.lockApp();
  if (!context.mounted) return;
  final isOwner = AppSession.role == 'owner';
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(
      builder: (_) => isOwner
          ? const LoginPage(appLock: true)
          : PinLoginScreen(
              language: AppSession.language,
              fullName: AppSession.fullName,
              phoneNumber: AppSession.phoneNumber,
              onSuccess: () {},
            ),
    ),
    (route) => false,
  );
}

bool _signOutOpen = false;

/// 🚪 ከአካውንት ሙሉ በሙሉ ውጣ — confirmation, stop capture & listeners → LoginPage.
///
/// - Trusted device with UID-bound local PIN: pauses owner capture, persists
///   signedOutOnDevice, stops listeners, and navigates to LoginPage (same
///   phone re-enters via PIN; a different phone uses OTP + full local reset).
/// - Ineligible session (missing PIN / incomplete profile): falls back to
///   real FirebaseAuth.signOut() via [AppSession.signOutFully].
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
                    ? 'በዚህ ስልክ በተመሳሳይ ቁጥር ሲመለሱ በPIN መግባት ይችላሉ። ሌላ ቁጥር OTP ይጠይቃል።'
                    : 'Returning on this phone with the same number uses your PIN. Another number needs OTP.')
              : (isAmharic
                    ? 'ከወጡ በኋላ PayBirr በዚህ ስልክ አዲስ ክፍያዎችን አይመዘግብም። ተመልሰው ለመግባት ስልክ ቁጥርዎን ጽፈው በOTP + PIN ይገባሉ።'
                    : 'After signing out, PayBirr will not record new payments on this phone. To return, type your number and sign in with OTP + PIN.'),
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
    // PR 2: the owner's full sign-out is a real one (empty LoginPage, OTP + PIN).
    // Employees keep the trusted PIN return (decided separately).
    if (forEmployee && await AppSession.canUseTrustedExit()) {
      final exited = await AppSession.signOutToPin();
      if (!exited) {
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
      onSignedOut?.call();
      if (!context.mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
      return;
    }

    final result = await AppSession.signOutFully(
      clearRememberedPhone: !forEmployee,
    );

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
