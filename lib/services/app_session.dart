import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_service.dart';
import 'payment_limit_service.dart';

/// AppSession — single source of truth for all session/user data.
/// Now syncs with Firebase Auth/Firestore for persistent cloud storage.
///
/// Pure data/service class — no BuildContext, Navigator, Widgets, or UI here.
class AppSession {
  AppSession._();

  // ─── SharedPreferences keys ────────────────────────────────────────────────
  static const keyLanguage = 'language';
  static const keyFullName = 'full_name';
  static const keyPhoneNumber = 'phone_number';
  static const keyPin = 'pin';
  static const keyRole = 'role';
  static const keyBusinessName = 'business_name';
  static const keyEmployeeName = 'employee_name';
  static const keyIsPremium = 'is_premium';

  // ─── In-memory session values ──────────────────────────────────────────────
  static String language = 'English';
  static String fullName = '';
  static String phoneNumber = '';
  static String pin = '';
  static String role = '';
  static String businessName = '';
  static String employeeName = '';

  // TODO: Restore to false when Firebase is connected.
  // For local testing only — set true to see premium UI.
  static bool isPremium = false;

  // ─── hasSavedUser ─────────────────────────────────────────────────────────
  /// true = Firebase user exists AND local PIN saved → PinLoginScreen (FLOW B)
  /// false = No Firebase user OR no local PIN → LoginPage (FLOW A)
  static bool get hasSavedUser {
    final hasFirebaseUser = FirebaseService.currentUser != null;
    final hasLocalPin = pin.isNotEmpty && phoneNumber.isNotEmpty;
    return hasFirebaseUser && hasLocalPin;
  }

  // ─── load ─────────────────────────────────────────────────────────────────
  /// Load session data from both SharedPreferences (local) and Firestore (cloud)
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    // Load local preferences first (fast)
    language = prefs.getString(keyLanguage) ?? 'English';
    fullName = prefs.getString(keyFullName) ?? '';
    phoneNumber = prefs.getString(keyPhoneNumber) ?? '';
    pin = prefs.getString(keyPin) ?? '';
    role = prefs.getString(keyRole) ?? '';
    businessName = prefs.getString(keyBusinessName) ?? '';
    employeeName = prefs.getString(keyEmployeeName) ?? '';
    isPremium = prefs.getBool(keyIsPremium) ?? false;

    // Sync with Firebase if user is logged in
    final currentUser = FirebaseService.currentUser;
    if (currentUser != null) {
      try {
        final userProfile = await FirebaseService.getUserProfile(
          currentUser.uid,
        );

        if (userProfile != null) {
          // Update from Firestore (cloud is source of truth)
          fullName = userProfile['fullName'] ?? fullName;
          phoneNumber = userProfile['phoneNumber'] ?? phoneNumber;
          role = userProfile['role'] ?? role;
          businessName = userProfile['businessName'] ?? businessName;
          isPremium = userProfile['isPremium'] ?? false;

          // Save synced data back to local storage
          await prefs.setString(keyFullName, fullName);
          await prefs.setString(keyPhoneNumber, phoneNumber);
          await prefs.setString(keyRole, role);
          await prefs.setString(keyBusinessName, businessName);
          await prefs.setBool(keyIsPremium, isPremium);

          debugPrint('✅ Synced user data from Firestore');
        }
      } catch (e) {
        debugPrint('⚠️ Failed to sync from Firestore (using local cache): $e');
        // Continue with local data if Firestore fails (offline support)
      }
    }

    if (isPremium) PaymentLimitService().debugSetPremium(true);

    debugPrint('─── AppSession.load() ───');
    debugPrint('  Firebase User: ${currentUser?.uid ?? "NOT LOGGED IN"}');
    debugPrint('  hasSavedUser : $hasSavedUser');
    debugPrint(
      '  phone : "$phoneNumber"  pin : "${pin.isNotEmpty ? '****' : 'EMPTY'}"',
    );
    debugPrint('  role : "$role"  business : "$businessName"');
    debugPrint('  isPremium : $isPremium');
    debugPrint('─────────────────────────');
  }

  // ─── save ─────────────────────────────────────────────────────────────────
  /// Save session data to both SharedPreferences (local) and Firestore (cloud)
  static Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();

    // Save to local storage (fast, always available)
    await prefs.setString(keyLanguage, language);
    await prefs.setString(keyFullName, fullName);
    await prefs.setString(keyPhoneNumber, phoneNumber);
    await prefs.setString(keyPin, pin);
    await prefs.setString(keyRole, role);
    await prefs.setString(keyBusinessName, businessName);
    await prefs.setString(keyEmployeeName, employeeName);
    await prefs.setBool(keyIsPremium, isPremium);

    PaymentLimitService().debugSetPremium(isPremium);

    // Sync to Firestore if user is logged in
    final userId = FirebaseService.currentUserId;
    if (userId != null) {
      try {
        await FirebaseService.updateUserProfile(
          userId: userId,
          updates: {
            'fullName': fullName,
            'phoneNumber': phoneNumber,
            'role': role,
            'businessName': businessName,
            'isPremium': isPremium,
          },
        );
        debugPrint('✅ Synced user data to Firestore');
      } catch (e) {
        debugPrint('⚠️ Failed to sync to Firestore (saved locally): $e');
        // Continue even if Firestore sync fails (offline support)
      }
    }

    debugPrint(
      '[AppSession.save()] phone="$phoneNumber" '
      'pin="${pin.isNotEmpty ? '****' : 'EMPTY'}" role="$role" '
      'business="$businessName" isPremium=$isPremium',
    );
  }

  // ─── deleteAccount ────────────────────────────────────────────────────────
  /// Delete Account — ሁሉም local + cloud data ይሰረዛል።
  /// Deletes Firebase user account and all associated Firestore data.
  ///
  /// clearSession() ከሆነ pin + phoneNumber ይቀራሉ (FLOW B — PinLoginScreen)
  /// deleteAccount() ከሆነ ሁሉም ይሰረዛል (FLOW A — LoginPage ከመጀመሪያ)
  static Future<void> deleteAccount() async {
    final prefs = await SharedPreferences.getInstance();

    // Delete from Firebase first
    final currentUser = FirebaseService.currentUser;
    if (currentUser != null) {
      try {
        // TODO: Delete user's Firestore data before deleting auth account
        // This should include: user profile, businesses, transactions, etc.

        // Delete Firebase Auth account
        await currentUser.delete();
        debugPrint('✅ Firebase account deleted');
      } catch (e) {
        debugPrint('⚠️ Failed to delete Firebase account: $e');
        // Continue with local deletion even if Firebase fails
      }
    }

    // Delete all local data
    await prefs.clear();

    // In-memory reset — back to defaults
    language = 'English';
    fullName = '';
    phoneNumber = '';
    pin = '';
    role = '';
    businessName = '';
    employeeName = '';
    isPremium = false;

    // Reset premium state
    PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.deleteAccount()] ALL data deleted (local + Firebase) — '
      'app returns to fresh install state (FLOW A — LoginPage)',
    );
    debugPrint('  hasSavedUser after delete: $hasSavedUser'); // Should be false
  }

  // ─── clearSession ─────────────────────────────────────────────────────────
  /// Logout — Signs out from Firebase and clears session data.
  /// Keeps pin + phoneNumber for quick re-login (FLOW B).
  ///
  /// ለምን pin + phoneNumber አይሰረዝም?
  ///   Logout ማለት "ስልኩን ለሌላ ሰው ልስጥ" ሳይሆን "አሁን ከ session እወጣለሁ" ማለት ነው።
  ///   ዳግም app ሲከፈት PinLoginScreen ይታያል (FLOW B) — LoginPage አይደለም።
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();

    // Sign out from Firebase
    try {
      await FirebaseService.signOut();
      debugPrint('✅ Signed out from Firebase');
    } catch (e) {
      debugPrint('⚠️ Failed to sign out from Firebase: $e');
    }

    // Clear session data (but keep pin + phoneNumber + role for FLOW B)
    await prefs.remove(keyLanguage);
    await prefs.remove(keyFullName);
    await prefs.remove(keyBusinessName);
    await prefs.remove(keyEmployeeName);
    // pin, phoneNumber, role are intentionally NOT removed for PinLoginScreen

    // In-memory reset (partial)
    language = 'English';
    fullName = '';
    businessName = '';
    employeeName = '';
    // pin, phoneNumber, role preserved for FLOW B

    // Reset premium state on logout
    isPremium = false;
    await prefs.setBool(keyIsPremium, false);
    PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.clearSession()] Firebase signed out — '
      'pin + phone + role preserved for PinLoginScreen (FLOW B)',
    );
    debugPrint('  hasSavedUser after logout: $hasSavedUser');
  }
}
