import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/auth_screens/login/login_page.dart';
import 'package:paybirr/services/sim_lock_service.dart';

// G1 / O12 — the two session actions shared by owner/employee drawer & More:
//
// 1. Lock app ("አፑን ቆልፍ"): NOT a logout. Firebase session, uid-bound native
//    scope and payment capture stay active. PR 2: opens LoginPage with the own
//    number partly hidden; «ቀጥል» → PIN (no OTP).
// 2. Sign out completely ("ከአካውንት ሙሉ በሙሉ ውጣ"): capture/sync/listeners
//    stop; LoginPage opens blank. PR 2 review B5 (owner 2026-12-04, owner AND
//    employee): the user's OWN sign-out returns with the same number + PIN
//    (trusted exit, as before PR 2) when this phone still holds the account's
//    PIN and — for an owner — the SIM check is fully OK. Otherwise (and after
//    any forced exit: new SIM, 5 wrong PINs, other phone) → OTP + PIN.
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

/// 🚪 ከአካውንት ሙሉ በሙሉ ውጣ — confirmation → trusted exit ([AppSession
/// .signOutToPin]) when allowed, else [AppSession.signOutFully] with the
/// remembered number cleared. Either way a blank LoginPage opens. The wrong-PIN
/// counter is never reset by signing out.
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
                    ? 'ከወጡ በኋላ PayBirr በዚህ ስልክ አዲስ ክፍያዎችን አይመዘግብም። በዚህ ስልክ በተመሳሳይ ቁጥርና ሲም ሲመለሱ በPIN መግባት ይችላሉ፤ ሲም ከተቀየረ OTP ይጠየቃል።'
                    : 'After signing out, PayBirr will not record new payments on this phone. Returning on this phone with the same number and SIM uses your PIN; a changed SIM needs OTP.'),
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
    // B5: the user's own sign-out on a trusted phone keeps the account's PIN
    // shortcut (signedOutOnDevice; capture paused, listeners stopped). The SIM
    // rule is checked again when they come back (LoginPage).
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (await AppSession.canUseTrustedExit() &&
        await SimLockService.instance.allowsPinOnlyReturn(
          uid,
          afterOwnExit: true,
        )) {
      final exited = await AppSession.signOutToPin();
      if (exited) {
        onSignedOut?.call();
        if (!context.mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
        return;
      }
      // Could not pause capture safely → fall through to the full sign-out.
      debugPrint('[SignOut] trusted exit failed → full sign-out');
    }
    if (!context.mounted) return;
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
