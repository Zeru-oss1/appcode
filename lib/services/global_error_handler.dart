import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'app_session.dart';
import 'profile_fields.dart';
import 'firebase_service.dart';
import '../auth_screens/role_selection_page.dart';
import '../auth_screens/login/login_page.dart';

/// SMART 403 ERROR HANDLER (CRITICAL - Rule 2: Fail Closed)
///
/// Purpose: Targeted lazy validation via Firestore Security Rules
///
/// Strategy:
/// 1. Analyze 403 context (which collection/document?)
/// 2. Take targeted action (don't blindly wipe everything)
/// 3. Mandatory silent validation after PIN (1 read only)
///
/// 403 Types:
/// - businesses/{id}/payments → Employee fired (clear role+business)
/// - businesses/{id} → Business deleted (clear role+business)
/// - users/{uid} → User deactivated (full logout)
/// - Other → Technical error (retry, don't clear)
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

  /// SMART 403 Handler - Analyze context before clearing cache
  ///
  /// @param context - BuildContext for navigation
  /// @param error - The exception thrown
  /// @param operationPath - Optional: which Firestore path triggered 403
  static Future<void> handle403Error(
    BuildContext context, {
    dynamic error,
    String? operationPath,
    String? customMessage,
  }) async {
    debugPrint('🚨 [SECURITY] 403 Permission Denied');
    debugPrint('   Operation: ${operationPath ?? "unknown"}');

    final language = AppSession.language.isNotEmpty
        ? AppSession.language
        : 'English';
    final isAmharic = language == 'አማርኛ';

    // ════════════════════════════════════════════════════════════
    // STEP 1: Analyze 403 Type (Targeted Detection)
    // ════════════════════════════════════════════════════════════

    bool isEmployeeFired = false;
    bool isBusinessDeleted = false;
    bool isUserDeactivated = false;

    if (operationPath != null) {
      // Pattern: businesses/{id}/payments → Employee fired
      if (operationPath.contains('/payments')) {
        isEmployeeFired = true;
        debugPrint('   → Detected: Employee removed from business');
      }
      // Pattern: businesses/{id} → Business deleted
      else if (operationPath.contains('businesses/') &&
          !operationPath.contains('/')) {
        isBusinessDeleted = true;
        debugPrint('   → Detected: Business document deleted');
      }
      // Pattern: users/{uid} → User deactivated
      else if (operationPath.contains('users/')) {
        isUserDeactivated = true;
        debugPrint('   → Detected: User deactivated');
      }
    }

    // ════════════════════════════════════════════════════════════
    // STEP 2: Targeted Cache Clearing (Don't blindly wipe!)
    // ════════════════════════════════════════════════════════════

    if (isUserDeactivated) {
      // CRITICAL: User account issue → Full logout
      debugPrint('🧹 [SECURITY] Full logout (user deactivated)');
      await AppSession.deleteAccount();

      if (!context.mounted) return;

      await _showErrorDialog(
        context,
        isAmharic ? 'መለያዎ ተዘግቷል' : 'Account Deactivated',
        isAmharic
            ? 'የእርስዎ መለያ ተዘግቷል። ለበለጠ መረጃ ድጋፍን ያነጋግሩ።'
            : 'Your account has been deactivated. Please contact support.',
      );

      _navigateToLogin(context);
      return;
    }

    if (isEmployeeFired || isBusinessDeleted) {
      // Targeted: Clear role + business only (keep profile + phone)
      final savedPhone = AppSession.phoneNumber;
      final savedName = AppSession.fullName;
      final savedAuthUid = AppSession.authUid;

      AppSession.role = '';
      AppSession.businessId = '';
      AppSession.businessName = '';
      AppSession.employeeName = '';
      await AppSession.save();

      debugPrint('🧹 [SECURITY] Cleared role + business (kept profile)');

      if (!context.mounted) return;

      final errorMessage =
          customMessage ??
          (isEmployeeFired
              ? (isAmharic
                    ? 'ከንግዱ ተወግደዋል። እባክዎ ባለቤቱን ያነጋግሩ።'
                    : 'You have been removed from the business. Please contact the owner.')
              : (isAmharic
                    ? 'ንግዱ ተሰርዟል። እባክዎ ባለቤቱን ያነጋግሩ።'
                    : 'The business has been deleted. Please contact the owner.'));

      await _showErrorDialog(
        context,
        isAmharic ? 'መዳረሻ ተከልክሏል' : 'Access Denied',
        errorMessage,
      );

      _navigateToRoleSelection(context, savedName, savedPhone);
      return;
    }

    // ════════════════════════════════════════════════════════════
    // STEP 3: Unknown 403 (Technical Error - Don't Clear!)
    // ════════════════════════════════════════════════════════════

    debugPrint('⚠️ [SECURITY] Unknown 403 - possible technical error');

    if (!context.mounted) return;

    await _showErrorDialog(
      context,
      isAmharic ? 'የግንኙነት ስህተት' : 'Connection Error',
      customMessage ??
          (isAmharic
              ? 'የመዳረሻ ችግር አጋጥሟል። እባክዎ እንደገና ይሞክሩ።'
              : 'An access error occurred. Please try again.'),
    );
  }

  /// Show error dialog
  static Future<void> _showErrorDialog(
    BuildContext context,
    String title,
    String message,
  ) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 16, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
              foregroundColor: Colors.white,
            ),
            child: Text(
              AppSession.language == 'አማርኛ' ? 'እሺ' : 'OK',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  /// Navigate to RoleSelectionPage (Profile + OTP complete)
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

  /// Navigate to LoginPage (full logout)
  static void _navigateToLogin(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => const LoginPage()),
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
  ///   operationPath: 'businesses/$id',
  /// );
  /// ```
  static Future<T?> wrapFirestoreCall<T>(
    BuildContext context,
    Future<T> Function() operation, {
    String? operationPath,
  }) async {
    try {
      return await operation();
    } catch (e) {
      if (isPermissionDenied(e)) {
        await handle403Error(context, error: e, operationPath: operationPath);
        return null;
      }
      rethrow;
    }
  }

  /// ════════════════════════════════════════════════════════════
  /// MANDATORY: Silent Validation After PIN (1 Read Only!)
  /// ════════════════════════════════════════════════════════════
  ///
  /// Called after successful PIN login
  /// Verifies user still has valid access
  /// Updates local cache if server changed
  ///
  /// COST: 1 Firestore read (users/{uid} only)
  static Future<ValidationResult> mandatorySilentValidation(
    String userId,
  ) async {
    // O13: a sign-out / account change during the read makes it stale.
    final generation = AppSession.scopeGeneration;
    try {
      debugPrint('🔄 [MANDATORY] Silent validation started (1 read)');

      // Single Firestore read
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (!userDoc.exists) {
        debugPrint('❌ [MANDATORY] User document deleted');
        return ValidationResult(
          isValid: false,
          reason: 'USER_DELETED',
          requiresAction: true,
          affectedUser: 'self', // የራሱ account ተሰረዘ
        );
      }

      final serverData = userDoc.data()!;
      final localRole = AppSession.role;

      // Check isActive flag
      final isActive = serverData['isActive'] ?? true;
      if (!isActive) {
        debugPrint('❌ [MANDATORY] User deactivated (isActive=false)');

        // ════════════════════════════════════════════════════════════
        // CRITICAL LOGIC: Who was deactivated?
        // ════════════════════════════════════════════════════════════
        // 1. ባለቤት account deactivated:
        //    - ባለቤት → OTP (affectedUser='self')
        //    - ሰራተኛ → RoleSelection (affectedUser='owner')
        // 2. ሰራተኛ account deactivated:
        //    - ሰራተኛ → OTP (affectedUser='self')
        // ════════════════════════════════════════════════════════════

        if (localRole == 'owner') {
          // ባለቤት account deactivated → ባለቤት ወደ OTP
          return ValidationResult(
            isValid: false,
            reason: 'OWNER_DEACTIVATED',
            requiresAction: true,
            affectedUser: 'self',
          );
        } else if (localRole == 'employee') {
          // ሰራተኛ account deactivated → ሰራተኛ ወደ OTP
          return ValidationResult(
            isValid: false,
            reason: 'EMPLOYEE_DEACTIVATED',
            requiresAction: true,
            affectedUser: 'self',
          );
        }
      }

      // ════════════════════════════════════════════════════════════
      // Check if OWNER's account was deleted (affects employees)
      // ════════════════════════════════════════════════════════════

      final businessId = serverData['businessId'] ?? '';

      if (localRole == 'employee' && businessId.isNotEmpty) {
        // Check if business still exists
        try {
          final businessDoc = await FirebaseFirestore.instance
              .collection('businesses')
              .doc(businessId)
              .get();

          if (!businessDoc.exists) {
            debugPrint(
              '❌ [MANDATORY] Business deleted (owner account deleted)',
            );
            return ValidationResult(
              isValid: false,
              reason: 'BUSINESS_DELETED',
              requiresAction: true,
              affectedUser: 'owner', // ባለቤት business ሰረዘ
            );
          }
        } catch (e) {
          debugPrint('⚠️ [MANDATORY] Could not check business: $e');
        }
      }

      // ════════════════════════════════════════════════════════════
      // Compare server vs local (detect changes)
      // ════════════════════════════════════════════════════════════

      if (generation != AppSession.scopeGeneration ||
          FirebaseAuth.instance.currentUser?.uid != userId) {
        debugPrint('⚠️ [MANDATORY] Session changed during read - not applied');
        return ValidationResult(
          isValid: true,
          reason: null,
          requiresAction: false,
        );
      }

      // Owner 2026-11-07: this phone runs one role, the server holds the
      // other (e.g. an old role page ignored a refused write). Never switch
      // silently: the session ends with an explanation (handled below).
      final serverRole = serverData['role'] as String?;
      final conflict = ProfileFields.roleConflict(AppSession.role, serverRole);
      // Only a server answer may end the session; a cached copy changes
      // nothing (no silent switch either).
      if (conflict != null && userDoc.metadata.isFromCache) {
        return ValidationResult(isValid: true, requiresAction: false);
      }
      if (conflict != null) {
        debugPrint('❌ [MANDATORY] Role conflict: server=$conflict');
        return ValidationResult(
          isValid: false,
          reason: 'ROLE_CONFLICT',
          requiresAction: true,
          affectedUser: 'role',
          serverRole: conflict,
        );
      }
      // An owner whose role save never reached the server ('pending'):
      // pending -> owner is the same write the role page makes.
      var profile = serverData;
      final serverFinal = serverRole == 'owner' || serverRole == 'employee';
      final localFinal =
          AppSession.role == 'owner' || AppSession.role == 'employee';
      if (!serverFinal &&
          localFinal &&
          !(AppSession.role == 'owner' &&
              AppSession.businessId.isNotEmpty &&
              !AppSession.shopSetupOpen)) {
        // Owner 2026-11-07: the role is final only after the shop / accept
        // step; until then the server stays 'pending' by design. Keep the
        // local choice (was: switched to 'pending' underneath its screen).
        profile = {...serverData, 'role': AppSession.role};
      } else if (AppSession.role == 'owner' && serverRole == 'pending') {
        // A finished owner (shop exists) whose role write never landed.
        if (!await FirebaseService.restoreOwnerRole(userId)) {
          // Not repaired (offline / refused): change nothing now rather than
          // turn this owner session into 'pending' underneath its screens.
          return ValidationResult(isValid: true, requiresAction: false);
        }
        profile = {...serverData, 'role': 'owner'};
      }
      if (generation != AppSession.scopeGeneration ||
          FirebaseAuth.instance.currentUser?.uid != userId) {
        return ValidationResult(isValid: true, requiresAction: false);
      }

      // O13: owners hold `primaryBusinessId` (createOwnerBusiness); the old
      // `businessId` read was always empty and wiped the owner's shop. An
      // employee's shop lives on the accepted invitation, never here.
      final merged = ProfileFields.mergeServerProfile(
        profile,
        localRole: AppSession.role,
        localBusinessId: AppSession.businessId,
        localBusinessName: AppSession.businessName,
      );

      bool hasChanges = false;
      List<String> changes = [];

      if (merged.role != AppSession.role) {
        changes.add('role: ${AppSession.role} → ${merged.role}');
        AppSession.role = merged.role;
        hasChanges = true;
      }

      if (merged.businessId != AppSession.businessId) {
        changes.add('businessId changed');
        AppSession.businessId = merged.businessId;
        hasChanges = true;
      }

      if (merged.businessName != AppSession.businessName) {
        changes.add('businessName changed');
        AppSession.businessName = merged.businessName;
        hasChanges = true;
      }

      if (hasChanges) {
        await AppSession.save();
        debugPrint('✅ [MANDATORY] Local cache updated');
        for (var change in changes) {
          debugPrint('   - $change');
        }
      } else {
        debugPrint('✅ [MANDATORY] Local cache in sync');
      }

      return ValidationResult(
        isValid: true,
        reason: null,
        requiresAction: false,
        hasChanges: hasChanges,
      );
    } catch (e) {
      if (isPermissionDenied(e)) {
        debugPrint('❌ [MANDATORY] 403 during validation');
        return ValidationResult(
          isValid: false,
          reason: 'PERMISSION_DENIED',
          requiresAction: true,
          affectedUser: 'unknown',
        );
      }

      // Network error - fail open (don't block user)
      debugPrint('⚠️ [MANDATORY] Validation error (offline?): $e');
      return ValidationResult(
        isValid: true,
        reason: 'NETWORK_ERROR',
        requiresAction: false,
      );
    }
  }

  /// Owner 2026-11-07: one phone number = one role, said in plain words.
  static Future<void> showRoleTakenDialog(
    BuildContext context,
    String serverRole, {
    bool signOutFailed = false,
    bool justSignedIn = false,
  }) {
    final am = AppSession.language == 'አማርኛ';
    final asOwner = serverRole == 'owner';
    final body = am
        ? (asOwner
              ? 'ይህ ስልክ ቁጥር በባለቤትነት ተመዝግቧል። በህጉ መሰረት አንድ ስልክ ቁጥር አንድ ሚና ብቻ ነው፤ ስለዚህ በዚህ ቁጥር ሰራተኛ መሆን አይችሉም። በዚህ ቁጥር እንደ ባለቤት ይቀጥላሉ፤ ሰራተኛ ለመሆን ሌላ ስልክ ቁጥር ይጠቀሙ።'
              : 'ይህ ስልክ ቁጥር በሰራተኛነት ተመዝግቧል። በህጉ መሰረት አንድ ስልክ ቁጥር አንድ ሚና ብቻ ነው፤ ስለዚህ በዚህ ቁጥር ባለቤት መሆን አይችሉም። በዚህ ቁጥር እንደ ሰራተኛ ይቀጥላሉ፤ ሱቅ ለመክፈት ሌላ ስልክ ቁጥር ይጠቀሙ።')
        : (asOwner
              ? 'This phone number is registered as an owner. One number has one role only, so it cannot be an employee. You continue as the owner; use another number to work as an employee.'
              : 'This phone number is registered as an employee. One number has one role only, so it cannot be an owner. You continue as an employee; use another number to run a shop.');
    final extra = justSignedIn
        ? ''
        : signOutFailed
        ? (am
              ? '\n\nመውጣት አልተቻለም፤ ኢንተርኔት አረጋግጠው አፑን እንደገና ይክፈቱ።'
              : '\n\nSign-out failed; check the internet and open the app again.')
        : (am ? '\n\nእባክዎ እንደገና ይግቡ።' : '\n\nPlease sign in again.');
    return _showErrorDialog(
      context,
      am ? 'የመለያው ሚና አይዛመድም' : 'Account role does not match',
      body + extra,
    );
  }

  /// Handle validation result after PIN login
  /// Shows clear UI explanation before redirecting (Rule 15: Explicit Error States)
  static Future<void> handleValidationResult(
    BuildContext context,
    ValidationResult validation,
  ) async {
    if (!validation.isValid && validation.requiresAction) {
      final isAmharic = AppSession.language == 'አማርኛ';

      // Save profile before clearing
      final savedPhone = AppSession.phoneNumber;
      final savedName = AppSession.fullName;

      // ════════════════════════════════════════════════════════════
      // RULE 15: EXPLICIT ERROR STATES
      // Show clear explanation BEFORE redirecting
      // ════════════════════════════════════════════════════════════

      if (validation.affectedUser == 'self') {
        // የራሱ account ተሰረዘ ወይም deactivated → OTP
        debugPrint('🧹 [VALIDATION] Self account issue → Full logout');

        if (!context.mounted) return;

        // Show explanation FIRST
        await _showErrorDialog(
          context,
          isAmharic ? 'መለያዎ ተዘግቷል' : 'Account Deactivated',
          isAmharic
              ? 'የእርስዎ መለያ ተሰርዟል ወይም ተዘግቷል። እባክዎ እንደገና ይግቡ።'
              : 'Your account has been deleted or deactivated. Please login again.',
        );

        // THEN delete account and redirect
        await AppSession.deleteAccount();
        if (!context.mounted) return;
        _navigateToLogin(context);
      } else if (validation.affectedUser == 'owner') {
        // ባለቤት account ተሰረዘ (business deleted) → ሰራተኛ ወደ Role
        debugPrint('🧹 [VALIDATION] Owner deleted business → Clear role');

        if (!context.mounted) return;

        // Show explanation FIRST
        await _showErrorDialog(
          context,
          isAmharic ? 'ንግድ ተሰርዟል' : 'Business Deleted',
          isAmharic
              ? 'ባለቤቱ የንግድ መለያውን ሰርዟል። እባክዎ እንደገና role ይምረጡ።'
              : 'The owner has deleted the business. Please select your role again.',
        );

        // THEN clear business and redirect
        AppSession.role = '';
        AppSession.businessId = '';
        AppSession.businessName = '';
        await AppSession.save();

        if (!context.mounted) return;
        _navigateToRoleSelection(context, savedName, savedPhone);
      } else if (validation.affectedUser == 'role') {
        await _endRoleConflict(context, validation.serverRole ?? '');
      }
    }
  }
}

bool _roleConflictRunning = false;

/// Owner 2026-11-07: this phone ran a role the server does not hold. Sign
/// out FIRST (stops owner capture, G1), then explain, then login. Only after
/// a real sign-out is the server role kept locally for the next PIN login.
Future<void> _endRoleConflict(BuildContext context, String serverRole) async {
  if (_roleConflictRunning) return; // overlapping validations
  _roleConflictRunning = true;
  try {
    final result = await AppSession.signOutFully();
    if (!result.firebaseSignedOut) {
      // Nothing changed; the next validation tries again.
      if (!context.mounted) return;
      await GlobalErrorHandler.showRoleTakenDialog(
        context,
        serverRole,
        signOutFailed: true,
      );
      return;
    }
    // The other role's shop must not carry over (it showed the owner's own
    // shop as "connected" on the employee screen).
    AppSession.role = serverRole;
    AppSession.businessId = '';
    AppSession.businessName = '';
    await AppSession.save();
    if (!context.mounted) return;
    await GlobalErrorHandler.showRoleTakenDialog(context, serverRole);
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  } catch (e) {
    debugPrint('[VALIDATION] role conflict handling failed: ${e.runtimeType}');
  } finally {
    _roleConflictRunning = false;
  }
}

/// Validation result from mandatory silent check
class ValidationResult {
  final bool isValid;
  final String? reason;
  final bool requiresAction;
  final bool hasChanges;
  final String? affectedUser; // 'self', 'owner', 'role', 'unknown'
  final String? serverRole; // with affectedUser 'role'

  ValidationResult({
    required this.isValid,
    this.reason,
    required this.requiresAction,
    this.hasChanges = false,
    this.affectedUser,
    this.serverRole,
  });
}
