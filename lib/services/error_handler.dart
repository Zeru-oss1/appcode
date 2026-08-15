import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Centralized Error Handler Service
/// Handles all errors gracefully with user-friendly messages
class ErrorHandler {
  ErrorHandler._(); // Private constructor - static class only

  // ============================================
  // ERROR LOGGING
  // ============================================

  /// Log error for debugging
  /// In production: send to Firebase Crashlytics
  /// In development: print to console
  static void logError(
    String context,
    dynamic error, [
    StackTrace? stackTrace,
  ]) {
    if (kDebugMode) {
      // Development: print to console
      debugPrint('═══════════════════════════════════════');
      debugPrint('❌ ERROR in $context');
      debugPrint('Error: $error');
      if (stackTrace != null) {
        debugPrint('Stack trace:\n$stackTrace');
      }
      debugPrint('═══════════════════════════════════════');
    } else {
      // Production: would send to Firebase Crashlytics
      // TODO: FirebaseCrashlytics.instance.recordError(error, stackTrace);
    }
  }

  // ============================================
  // USER-FRIENDLY ERROR MESSAGES
  // ============================================

  /// Get user-friendly error message
  /// Converts technical errors to readable text
  static String getUserMessage(
    dynamic error,
    bool isAmharic, {
    String? context,
  }) {
    // Convert error to string
    final errorStr = error.toString().toLowerCase();

    // Firebase Auth errors
    if (errorStr.contains('invalid-verification-code')) {
      return isAmharic ? 'የተሳሳተ ማረጋገጫ ኮድ!' : 'Invalid verification code!';
    }
    if (errorStr.contains('session-expired')) {
      return isAmharic ? 'ክፍለ ጊዜ አልቋል! እንደገና ይሞክሩ።' : 'Session expired! Try again.';
    }
    if (errorStr.contains('too-many-requests')) {
      return isAmharic
          ? 'በጣም ብዙ ሙከራዎች! እባክዎ ቆይተው ይሞክሩ።'
          : 'Too many attempts! Please wait and try again.';
    }
    if (errorStr.contains('network')) {
      return isAmharic
          ? 'የኢንተርኔት ግንኙነት የለም! እባክዎ ኢንተርኔትዎን ያረጋግጡ።'
          : 'No internet connection! Please check your network.';
    }
    if (errorStr.contains('user-not-found')) {
      return isAmharic ? 'ተጠቃሚ አልተገኘም!' : 'User not found!';
    }
    if (errorStr.contains('invalid-phone-number')) {
      return isAmharic ? 'ልክ ያልሆነ ስልክ ቁጥር!' : 'Invalid phone number!';
    }

    // Firestore errors
    if (errorStr.contains('permission-denied')) {
      return isAmharic ? 'ፈቃድ የለዎትም!' : 'Permission denied!';
    }
    if (errorStr.contains('not-found')) {
      return isAmharic ? 'መረጃ አልተገኘም!' : 'Data not found!';
    }
    if (errorStr.contains('already-exists')) {
      return isAmharic ? 'መረጃው አስቀድሞ አለ!' : 'Data already exists!';
    }

    // Storage errors (PIN, session, etc.)
    if (errorStr.contains('secure storage') || errorStr.contains('pin')) {
      return isAmharic
          ? 'መረጃ ማስቀመጥ አልተቻለም! እባክዎ እንደገና ይሞክሩ።'
          : 'Failed to save data! Please try again.';
    }

    // Generic errors with context
    if (context != null) {
      return isAmharic
          ? '$context ላይ ስህተት ተፈጥሯል! እባክዎ እንደገና ይሞክሩ።'
          : 'Error in $context! Please try again.';
    }

    // Default fallback
    return isAmharic
        ? 'ስህተት ተፈጥሯል! እባክዎ እንደገና ይሞክሩ።'
        : 'An error occurred! Please try again.';
  }

  // ============================================
  // SNACKBAR HELPERS
  // ============================================

  /// Show error snackbar
  static void showErrorSnackbar(
    BuildContext context,
    dynamic error,
    bool isAmharic, {
    String? contextMessage,
  }) {
    // Log error
    logError(contextMessage ?? 'Unknown', error);

    // Show user-friendly message
    final message = getUserMessage(error, isAmharic, context: contextMessage);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.red[700],
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: isAmharic ? 'እሺ' : 'OK',
          textColor: Colors.white,
          onPressed: () {},
        ),
      ),
    );
  }

  /// Show success snackbar
  static void showSuccessSnackbar(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.green[700],
        behavior: SnackBarBehavior.floating,
        duration: duration,
      ),
    );
  }

  /// Show info snackbar
  static void showInfoSnackbar(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.blue[700],
        behavior: SnackBarBehavior.floating,
        duration: duration,
      ),
    );
  }

  // ============================================
  // ERROR DIALOG
  // ============================================

  /// Show error dialog (for critical errors)
  static Future<void> showErrorDialog(
    BuildContext context,
    dynamic error,
    bool isAmharic, {
    String? title,
    String? contextMessage,
    VoidCallback? onRetry,
  }) async {
    // Log error
    logError(contextMessage ?? 'Dialog Error', error);

    // Get user-friendly message
    final message = getUserMessage(error, isAmharic, context: contextMessage);

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(
          title ?? (isAmharic ? 'ስህተት' : 'Error'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(message),
        actions: [
          if (onRetry != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                onRetry();
              },
              child: Text(isAmharic ? 'እንደገና ሞክር' : 'Retry'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isAmharic ? 'እሺ' : 'OK'),
          ),
        ],
      ),
    );
  }

  // ============================================
  // TRY-CATCH WRAPPER
  // ============================================

  /// Safe execute - wraps async operations with error handling
  /// Returns true if successful, false if error occurred
  static Future<bool> safeExecute(
    BuildContext context,
    Future<void> Function() operation,
    bool isAmharic, {
    String? context,
    bool showSuccessMessage = false,
    String? successMessage,
  }) async {
    try {
      await operation();

      if (showSuccessMessage) {
        showSuccessSnackbar(
          context,
          successMessage ??
              (isAmharic ? 'ተሳክቷል!' : 'Success!'),
        );
      }

      return true;
    } catch (e, stackTrace) {
      logError(context ?? 'safeExecute', e, stackTrace);
      showErrorSnackbar(
        context,
        e,
        isAmharic,
        contextMessage: context,
      );
      return false;
    }
  }

  // ============================================
  // OFFLINE DETECTION
  // ============================================

  /// Check if error is network-related
  static bool isNetworkError(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    return errorStr.contains('network') ||
        errorStr.contains('socket') ||
        errorStr.contains('connection') ||
        errorStr.contains('timeout') ||
        errorStr.contains('failed host lookup');
  }

  /// Show offline message
  static void showOfflineMessage(BuildContext context, bool isAmharic) {
    showErrorSnackbar(
      context,
      'network-error',
      isAmharic,
      contextMessage: 'Network',
    );
  }

  // ============================================
  // VALIDATION ERROR HELPERS
  // ============================================

  /// Create validation error
  static Exception validationError(String message) {
    return Exception('Validation: $message');
  }

  /// Show validation error
  static void showValidationError(
    BuildContext context,
    String message,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.orange[700],
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
