import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'app_session.dart';

/// Shared implementation behind the "🧪 Switch Account (Test)" drawer tile
/// (owner_drawer.dart and employee_drawer.dart).
///
/// This is a QA/testing affordance, not a user-facing feature — both call
/// sites are wrapped in `if (const bool.fromEnvironment('dart.vm.product')
/// == false)`, so it is compiled out of release builds.
///
/// It is deliberately STRONGER than Logout:
///
/// | Step                              | Logout | Switch Account (Test) |
/// |-----------------------------------|--------|-----------------------|
/// | Clear in-app session              | yes    | yes                   |
/// | Clear local PIN + account identity| no     | yes                   |
/// | Sign out of Firebase Auth         | no     | yes                   |
/// | Next launch asks for a real OTP   | no     | yes                   |
///
/// Logout keeps the Firebase session alive so a returning trusted device
/// can skip OTP (see LoginPage). Switch Account tears that down so the very
/// next login goes through real Firebase Phone Auth — which is the whole
/// point of the tile: log in as somebody else.
///
/// SCOPE — LOCAL ONLY. Nothing in Firestore is touched: the user profile,
/// business, payment history, connections and employee records all stay
/// exactly as they are. Switching accounts on a test device must never
/// destroy cloud data, and signing back in with the same phone number must
/// restore the same account.
class AccountSwitchService {
  const AccountSwitchService._();

  /// Tear down the current account on THIS DEVICE so another account can
  /// sign in with a real OTP.
  ///
  /// Order matters: local state is cleared BEFORE signing out, so that an
  /// interruption (crash/kill) can never leave a live Firebase session next
  /// to a half-cleared local account — the remaining state would still be
  /// rejected by the uid checks in LoginPage / OTPVerificationScreen, and
  /// the worst case is an extra OTP rather than a mixed-up account.
  static Future<void> switchAccount() async {
    // 1. Account-scoped local state: PIN (+ its owner uid binding),
    //    authUid, phone, role, businessId, businessName, employeeName.
    //
    //    NOTE: AppSession.clearSession() is deliberately NOT called here.
    //    Its only remaining effect is resetting `language`, which is a
    //    global/device setting and must survive an account switch.
    await AppSession.clearAccountScopedLocalState();

    // 2. Firebase Auth session — forces real Phone Auth on the next login.
    await FirebaseAuth.instance.signOut();

    debugPrint(
      '[AccountSwitchService] Test switch complete — local account state '
      'and Firebase Auth session cleared. Firestore data untouched.',
    );
  }
}
