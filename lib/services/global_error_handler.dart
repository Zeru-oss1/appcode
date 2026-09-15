import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'app_session.dart';
import '../auth_screens/role_selection_page.dart';

/// GLOBAL 403 ERROR HANDLER (CRITICAL - Rule 2: Fail Closed)
/// 
/// Purpose: Lazy validation via Firestore Security Rules
/// - Employee fired → 403 on any Firestore read
/// - Business deleted → 403 on payments collection
/// - User deactivated → 403 on user document
/// 
/// Action:
/// 1. Clear local cache (security wipe)
/// 2. Redirect to RoleSelectionPage (Profile + OTP complete, just role invalid)
/// 3. Show localized error message
class GlobalErrorHandler {
  GlobalErrorHandler._();

  static final GlobalErrorHandler instance = GlobalErrorHandler._();

  /// Check if error is a 403 permission-denied
  static bool isPermissionDenied(dynamic error) {
    if (error is FirebaseException) {
      return error.code == 'permission-denied';
    }
    return false;
  }

  /// Handle 403 error globally (CRITICAL - Security breach detected)
  /// 
  /// This means Firestore Rules blocked the user:
  /// - Employee was removed from business
  /// - Business was deleted
  /// - User was deactivated
  /// 
  /// Action: Wipe cache + redirect to RoleSelectionPage
  static Future<void> handle403Error(
    BuildContext context, {
    String? customMessage,
  }) async {
    debugPrint('🚨 [SECURITY] 403 Permission Denied - Lazy validation failed');

    final language = AppSession.language.isNotEmpty 
        ? AppSession.language 
        : 'English';
    final isAmharic = language == 'አማርኛ';

    // STEP 1: Clear role and business (keep profile + phone for recovery)
    // User will re-select role or reconnect to business
    final savedPhone = AppSession.phoneNumber;
    final savedName = AppSession.fullName;
    final savedAuthUid = AppSession.authUid;

    // Clear business-specific data (security wipe)
    AppSession.role = '';
    AppSession.businessId = '';
    AppSession.businessName = '';
    AppSession.employeeName = '';
    await AppSession.save();

    debugPrint('🧹 [SECURITY] Cleared role + business (kept profile for recovery)');

    // STEP 2: Show error dialog
    if (!context.mounted) return;

    final errorMessage = customMessage ??
        (isAmharic
            ? 'የእርስዎ መዳረሻ ተሰርዟል ወይም ንግዱ ተሰርዟል። እባክዎ እንደገና ይምረጡ።'
            : 'Your access has been revoked or the business was deleted. Please select your role again.');

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            Text(
              isAmharic ? 'መዳረሻ ተከልክሏል' : 'Access Denied',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          errorMessage,
          style: const TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              _navigateToRoleSelection(context, savedName, savedPhone);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
              foregroundColor: Colors.white,
            ),
            child: Text(
              isAmharic ? 'እሺ' : 'OK',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  /// Navigate to RoleSelectionPage (Profile + OTP complete, role invalid)
  static void _navigateToRoleSelection(
    BuildContext context,
    String fullName,
    String phoneNumber,
  ) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => RoleSelectionPage(
          language: AppSession.language,
          fullName: fullName,
          phoneNumber: phoneNumber,
        ),
      ),
      (route) => false,
    );
  }

  /// Wrap Firestore operations with 403 handling
  /// 
  /// Usage:
  /// ```dart
  /// final result = await GlobalErrorHandler.wrapFirestoreCall(
  ///   context,
  ///   () => FirebaseFirestore.instance.collection('businesses').doc(id).get(),
  /// );
  /// ```
  static Future<T?> wrapFirestoreCall<T>(
    BuildContext context,
    Future<T> Function() operation,
  ) async {
    try {
      return await operation();
    } catch (e) {
      if (isPermissionDenied(e)) {
        await handle403Error(context);
        return null;
      }
      rethrow;
    }
  }

  /// Check if user still has valid access (background validation)
  /// 
  /// Called silently after PIN login to verify server state
  /// Does NOT block UI, just logs and prepares for lazy 403
  static Future<bool> validateUserAccess(String userId) async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        debugPrint('⚠️ [BACKGROUND] User document missing');
        return false;
      }

      final userData = userDoc.data()!;
      final isActive = userData['isActive'] ?? true;

      if (!isActive) {
        debugPrint('⚠️ [BACKGROUND] User deactivated');
        return false;
      }

      debugPrint('✅ [BACKGROUND] User validation passed');
      return true;
    } catch (e) {
      if (isPermissionDenied(e)) {
        debugPrint('🚨 [BACKGROUND] 403 detected - lazy validation will trigger');
        return false;
      }

      // Network error - assume valid (fail open for offline)
      debugPrint('⚠️ [BACKGROUND] Validation error (offline?): $e');
      return true;
    }
  }

  /// Silent background sync after PIN login
  /// 
  /// Reconciles server state with local cache
  /// Updates UI dynamically if changes detected
  static Future<void> silentBackgroundSync(String userId) async {
    try {
      debugPrint('🔄 [BACKGROUND] Starting silent sync...');

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        debugPrint('⚠️ [BACKGROUND] User document missing - will trigger 403');
        return;
      }

      final serverData = userDoc.data()!;

      // Compare server vs local
      final serverRole = serverData['role'] ?? '';
      final serverBusinessId = serverData['businessId'] ?? '';
      final serverBusinessName = serverData['businessName'] ?? '';

      bool hasChanges = false;

      if (serverRole != AppSession.role) {
        debugPrint('🔄 [BACKGROUND] Role changed: ${AppSession.role} → $serverRole');
        AppSession.role = serverRole;
        hasChanges = true;
      }

      if (serverBusinessId != AppSession.businessId) {
        debugPrint('🔄 [BACKGROUND] BusinessId changed');
        AppSession.businessId = serverBusinessId;
        hasChanges = true;
      }

      if (serverBusinessName != AppSession.businessName) {
        debugPrint('🔄 [BACKGROUND] BusinessName changed');
        AppSession.businessName = serverBusinessName;
        hasChanges = true;
      }

      if (hasChanges) {
        await AppSession.save();
        debugPrint('✅ [BACKGROUND] Local cache updated from server');
      } else {
        debugPrint('✅ [BACKGROUND] Local cache in sync');
      }
    } catch (e) {
      if (isPermissionDenied(e)) {
        debugPrint('🚨 [BACKGROUND] 403 detected during sync');
        // Will be caught by lazy validation on next Firestore operation
      } else {
        debugPrint('⚠️ [BACKGROUND] Sync error: $e');
      }
    }
  }
}
