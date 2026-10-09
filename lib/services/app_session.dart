// TODO: Replace SharedPreferences with Firebase Auth/Firestore later.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'payment_limit_service.dart';
import 'payment_messages_service.dart';
import 'pin_service.dart';

/// AppSession — single source of truth for all session/user data.
///
/// Pure data/service class — no BuildContext, Navigator, Widgets, or UI here.
class AppSession {
  AppSession._();

  // ─── SharedPreferences keys ────────────────────────────────────────────────
  static const keyLanguage = 'language';
  static const keyFullName = 'full_name';
  static const keyPhoneNumber = 'phone_number';
  static const keyAuthUid =
      'auth_uid'; // NEW: Firebase Auth UID (primary identifier)
  // PIN removed - now in secure storage (PinService)
  static const keyRole = 'role';
  static const keyBusinessName = 'business_name';
  static const keyBusinessId =
      'business_id'; // NEW: For Firebase tenant isolation
  static const keyEmployeeName = 'employee_name';
  static const keyIsPremium = 'is_premium';

  // ─── In-memory session values ──────────────────────────────────────────────
  static String language = 'English';
  static String fullName = '';
  static String phoneNumber = '';
  static String authUid = ''; // NEW: Firebase Auth UID (primary identifier)
  // PIN removed - use PinService instead
  static String role = '';
  static String businessName = '';
  static String businessId = ''; // NEW: Cached business_id from Firestore
  static String employeeName = '';

  // TODO: Restore to false when Firebase is connected.
  // For local testing only — set true to see premium UI.
  static bool isPremium = true;

  // ─── hasSavedUser ─────────────────────────────────────────────────────────
  /// true = PIN + phoneNumber ሁለቱም ተቀምጠዋል → PinLoginScreen አሳይ (FLOW B)
  /// false = አዲስ ተጠቃሚ → LoginPage አሳይ (FLOW A)
  /// Now checks PinService for PIN existence
  static Future<bool> get hasSavedUser async {
    final hasPin = await PinService.hasPin();
    return hasPin && phoneNumber.isNotEmpty;
  }

  // ─── load ─────────────────────────────────────────────────────────────────
  // TODO: Replace with Firebase Auth / Firestore.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    language = prefs.getString(keyLanguage) ?? 'English';
    fullName = prefs.getString(keyFullName) ?? '';
    phoneNumber = prefs.getString(keyPhoneNumber) ?? '';
    authUid = prefs.getString(keyAuthUid) ?? '';
    // PIN removed - check PinService instead
    role = prefs.getString(keyRole) ?? '';
    businessName = prefs.getString(keyBusinessName) ?? '';
    businessId = prefs.getString(keyBusinessId) ?? '';
    employeeName = prefs.getString(keyEmployeeName) ?? '';
    isPremium = prefs.getBool(keyIsPremium) ?? isPremium;

    // TODO: Remove this block when Firebase is connected.
    if (isPremium) PaymentLimitService().debugSetPremium(true);

    final hasPin = await PinService.hasPin();
    debugPrint('─── AppSession.load() ───');
    debugPrint('  hasSavedUser : ${hasPin && phoneNumber.isNotEmpty}');
    debugPrint(
      '  phone : "$phoneNumber"  pin : "${hasPin ? '****' : 'EMPTY'}"',
    );
    debugPrint('  authUid : "$authUid"');
    debugPrint('  role : "$role"  business : "$businessName"');
    debugPrint('  businessId : "$businessId"');
    debugPrint('  isPremium : $isPremium');
    debugPrint('─────────────────────────');
  }

  // ─── save ─────────────────────────────────────────────────────────────────
  // TODO: Replace with Firebase Auth / Firestore.
  static Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(keyLanguage, language);
    await prefs.setString(keyFullName, fullName);
    await prefs.setString(keyPhoneNumber, phoneNumber);
    await prefs.setString(keyAuthUid, authUid);
    // PIN removed - use PinService.savePin() instead
    await prefs.setString(keyRole, role);
    await prefs.setString(keyBusinessName, businessName);
    await prefs.setString(keyBusinessId, businessId);
    await prefs.setString(keyEmployeeName, employeeName);
    await prefs.setBool(keyIsPremium, isPremium);

    // TODO: Remove when Firebase is connected.
    PaymentLimitService().debugSetPremium(isPremium);

    final hasPin = await PinService.hasPin();
    debugPrint(
      '[AppSession.save()] phone="$phoneNumber" authUid="$authUid" '
      'pin="${hasPin ? '****' : 'EMPTY'}" role="$role" '
      'business="$businessName" businessId="$businessId" isPremium=$isPremium',
    );
  }

  // ─── _stopPaymentListeners ────────────────────────────────────────────────
  /// ማንነት ሲፈርስ (logout · switch account · delete account) ንቁ የሆነው የ Firestore
  /// paymentEvents listener **ይቆም** — RDP-25 ④ · RUNTIME_DATA_POLICY §4.1።
  ///
  /// ያለበለዚያ ከወጡ በኋላ የአሮጌው ንግድ listener ይቀጥላል፦
  ///   - የአሮጌው ንግድ ክፍያ ወደ UI ሊመጣ ይችላል (stale / cross-identity)
  ///   - በየ snapshot Firestore read ይበላል → Spark 50k/ቀን quota (Rule 21)
  ///
  /// `stop()` ምን ያደርጋል፦ subscription cancel · cached messages clear ·
  /// generation++ (የዘገዩ callback ይወድቃሉ)። broadcast controller **አይዘጋም**፣
  /// ስለዚህ ዳግም ሲገቡ `init(businessId)` እንደገና ይጀምራል።
  ///
  /// try/catch ግዴታ ነው፦ listener teardown ቢወድቅ logout መቆም የለበትም።
  /// ባዶ catch የተከለከለ — ሁሌም log (Rule 8)። log ላይ payload/raw SMS አይገባም።
  static void _stopPaymentListeners(String reason) {
    try {
      PaymentMessagesService().stop();
      debugPrint('[AppSession] Firestore payment listener stopped — $reason');
    } catch (e) {
      debugPrint(
        '[AppSession] payment listener stop failed ($reason): ${e.runtimeType}',
      );
    }
  }

  // ─── deleteAccount ────────────────────────────────────────────────────────
  /// Delete Account — ሁሉም local data ይሰረዛል (ወደ ቅድመ-ምዝገባ state ይመለሳል)।
  ///
  /// clearSession() ከሆነ PIN + phoneNumber ይቀራሉ (FLOW B — PinLoginScreen)
  /// deleteAccount() ከሆነ ሁሉም ይሰረዛል (FLOW A — LoginPage ከመጀመሪያ)
  ///
  /// TODO: Replace with Firebase Auth.currentUser.delete() + Firestore cleanup
  ///       when Firebase is connected.
  static Future<void> deleteAccount() async {
    // የአሮጌው ንግድ listener መጀመሪያ ይቆም — ከዚያ local data ይሰረዝ (§4.1 "መለያ መሰረዝ")
    _stopPaymentListeners('deleteAccount()');

    final prefs = await SharedPreferences.getInstance();

    // ── ሁሉም fields ይሰረዛሉ ───────────────────────────────────────
    await prefs.clear(); // All SharedPreferences data removed

    // Delete PIN from secure storage
    await PinService.deletePin();

    // In-memory reset — back to defaults
    language = 'English';
    fullName = '';
    phoneNumber = '';
    authUid = '';
    // PIN removed - handled by PinService
    role = '';
    businessName = '';
    employeeName = '';
    isPremium = false;

    // Reset premium state
    PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.deleteAccount()] ALL data deleted — '
      'app returns to fresh install state (FLOW A — LoginPage)',
    );
    final hasSaved = await hasSavedUser;
    debugPrint('  hasSavedUser after delete: $hasSaved'); // Should be false
  }

  // ─── clearAccountScopedLocalState ──────────────────────────────────────────
  /// Account Switching (SAME PHYSICAL DEVICE, DIFFERENT Firebase account).
  ///
  /// Called ONLY when a freshly OTP-verified Firebase UID does NOT match
  /// the UID currently cached in AppSession.authUid - i.e. a different
  /// person/account just logged in on this device than the one whose
  /// data is locally cached.
  ///
  /// Clears every ACCOUNT-SCOPED local field (identity, PIN, role,
  /// business, employee state) so the old account's local data can
  /// never be combined with the new account's session. Global/device
  /// settings (language) and payment-limit local flags (isPremium) are
  /// intentionally left untouched here - they are out of scope for this
  /// change.
  ///
  /// This is 100% LOCAL cleanup - no Firestore/Firebase cloud data
  /// (profile, business, payments, connections) is ever touched here.
  static Future<void> clearAccountScopedLocalState() async {
    // አዲስ Firebase account ገብቷል — የአሮጌው account listener ወዲያው ይቆም
    // (§4.1 "መለያ መቀየር")። የአሮጌው ንግድ ክፍያ ወደ አዲሱ session አይገባም።
    _stopPaymentListeners('clearAccountScopedLocalState()');

    final prefs = await SharedPreferences.getInstance();

    await prefs.remove(keyFullName);
    await prefs.remove(keyPhoneNumber);
    await prefs.remove(keyAuthUid);
    await prefs.remove(keyRole);
    await prefs.remove(keyBusinessName);
    await prefs.remove(keyBusinessId);
    await prefs.remove(keyEmployeeName);

    // Delete the old account's local secure PIN - it must never be
    // usable to unlock a different Firebase account.
    await PinService.deletePin();

    fullName = '';
    phoneNumber = '';
    authUid = '';
    role = '';
    businessName = '';
    businessId = '';
    employeeName = '';

    debugPrint(
      '[AppSession.clearAccountScopedLocalState()] Different Firebase '
      'account detected on this device - old account local state '
      '(PIN, authUid, phone, role, businessId, businessName, '
      'employeeName) cleared. Cloud/Firestore data untouched.',
    );
  }

  // ─── clearSession ─────────────────────────────────────────────────────────
  /// Logout — session data ይሰርዛል ነገር ግን pin + phoneNumber + role ይቀራሉ።
  ///
  /// ለምን pin + phoneNumber አይሰረዝም?
  ///   Logout ማለት "ስልኩን ለሌላ ሰው ልስጥ" ሳይሆን "አሁን ከ session እወጣለሁ" ማለት ነው።
  ///   ዳግም app ሲከፈት PinLoginScreen ይታያል (FLOW B) — LoginPage አይደለም።
  ///   pin ቢጠፋ hasSavedUser=false ይሆናል → LoginPage → OTP → Profile setup
  ///   ይህ ስህተት ነው — ተጠቃሚው ቀድሞ ተመዝግቧል።
  ///
  /// TODO: Replace with Firebase Auth.signOut() when Firebase is connected.
  static Future<void> clearSession() async {
    // 🔴 G18 — መጀመሪያ listener ይቆም፣ ከዚያ session ይጠረግ (RDP-25 ④ · RDP-29 ②)።
    // ቅደም ተከተል አስፈላጊ ነው፦ ግማሽ የተጠረገ ማንነት ላይ callback መድረስ የለበትም።
    _stopPaymentListeners('clearSession() — logout');

    final prefs = await SharedPreferences.getInstance();

    // ── የሚሰረዙ fields (session-only data) ─────────────────────────
    // language, fullName, businessName, employeeName — ዳግም ሲገቡ ከ Firestore ይመጣሉ
    // isPremium — ዳግም ሲገቡ ከ Firestore ይነበባል
    // ── የማይሰረዙ fields ─────────────────────────────────────────────
    // pin, phoneNumber, role — ዳግም PinLoginScreen ለማሳየት ያስፈልጋሉ

    await prefs.remove(keyLanguage);
    // fullName, businessName, employeeName, phoneNumber, role, pin
    // are intentionally NOT removed — they are needed for PinLoginScreen (FLOW B)
    // and to restore UI after login without requiring Firebase.
    // TODO: Remove all prefs.remove() calls when Firebase is connected —
    //       FirebaseAuth.signOut() will be the only line needed.

    // In-memory reset — only language is reset.
    // pin, phoneNumber, role, fullName, businessName, employeeName all preserved
    // so PinLoginScreen and OwnerMainScreen/EmployeeMainScreen show correct data.
    language = 'English';
    // isPremium is intentionally NOT reset here for local testing.
    // Firebase will restore it from Firestore on next login automatically.
    // TODO: set isPremium = false here when Firebase is connected.

    // TODO: Remove when Firebase is connected.
    // isPremium is intentionally NOT cleared on logout for local testing —
    // Firebase will restore it from Firestore on next login automatically.
    // PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.clearSession()] session cleared — '
      'pin + phone + role preserved for PinLoginScreen (FLOW B)',
    );
    debugPrint('  hasSavedUser after logout: $hasSavedUser');
  }
}
