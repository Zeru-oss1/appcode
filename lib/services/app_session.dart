// TODO: Replace SharedPreferences with Firebase Auth/Firestore later.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'payment_limit_service.dart';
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

  // ─── deleteAccount ────────────────────────────────────────────────────────
  /// Delete Account — ሁሉም local data ይሰረዛል (ወደ ቅድመ-ምዝገባ state ይመለሳል)।
  ///
  /// clearSession() ከሆነ PIN + phoneNumber ይቀራሉ (FLOW B — PinLoginScreen)
  /// deleteAccount() ከሆነ ሁሉም ይሰረዛል (FLOW A — LoginPage ከመጀመሪያ)
  ///
  /// TODO: Replace with Firebase Auth.currentUser.delete() + Firestore cleanup
  ///       when Firebase is connected.
  static Future<void> deleteAccount() async {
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
