import 'package:flutter/foundation.dart'; // for debugPrint
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// PIN Service - Secure PIN storage & verification (V1 Free Tier)
///
/// SECURITY:
/// - Local secure storage (hardware-encrypted)
/// - NO plaintext PIN in Firestore
/// - NO server-side verification (requires paid Cloud Functions)
/// - Device-level throttling for brute-force protection
///
/// V1 LIMITATIONS:
/// - PIN verification is local only
/// - No cross-device attempt tracking
/// - Attacker with physical device access can attempt PINs
class PinService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const String _pinKey = 'user_pin_encrypted';
  static const String _attemptCountKey = 'pin_attempt_count';
  static const String _lockoutUntilKey = 'pin_lockout_until';

  // Progressive backoff delays (in seconds)
  static const List<int> _backoffDelays = [0, 1, 2, 5, 10, 30, 60];
  static const int _maxAttemptsBeforeLockout = 6;

  // ============================================
  // LOCAL STORAGE (Secure - Device only)
  // ============================================

  /// Save PIN securely on device
  static Future<void> savePin(String pin) async {
    try {
      // Save encrypted on device
      await _storage.write(key: _pinKey, value: pin);

      // Reset attempt counter
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);

      debugPrint('✅ PIN saved securely');
    } catch (e) {
      debugPrint('❌ Error saving PIN: $e');
      rethrow;
    }
  }

  /// Verify PIN locally with throttling
  static Future<PinVerificationResult> verifyPin(String inputPin) async {
    try {
      // Check if device is locked out
      final lockoutResult = await _checkLockout();
      if (!lockoutResult.isAllowed) {
        return PinVerificationResult(
          isValid: false,
          isLockedOut: true,
          remainingSeconds: lockoutResult.remainingSeconds,
        );
      }

      final storedPin = await _storage.read(key: _pinKey);

      if (storedPin == null) {
        debugPrint('⚠️ No PIN found');
        return PinVerificationResult(
          isValid: false,
          error: 'No PIN configured',
        );
      }

      final isValid = storedPin == inputPin;

      if (isValid) {
        // Success: Clear attempt counter
        await _storage.delete(key: _attemptCountKey);
        await _storage.delete(key: _lockoutUntilKey);
        debugPrint('✅ PIN verified');

        return PinVerificationResult(isValid: true);
      } else {
        // Failed: Increment attempt counter
        final attemptCount = await _incrementAttemptCount();
        debugPrint('❌ PIN incorrect (attempt $attemptCount)');

        // Calculate backoff
        final backoffSeconds = _getBackoffDelay(attemptCount);

        if (attemptCount >= _maxAttemptsBeforeLockout) {
          // Lock out device
          final lockoutUntil = DateTime.now().add(
            Duration(seconds: backoffSeconds),
          );
          await _storage.write(
            key: _lockoutUntilKey,
            value: lockoutUntil.millisecondsSinceEpoch.toString(),
          );

          return PinVerificationResult(
            isValid: false,
            isLockedOut: true,
            remainingSeconds: backoffSeconds,
            attemptCount: attemptCount,
          );
        }

        return PinVerificationResult(
          isValid: false,
          attemptCount: attemptCount,
          backoffSeconds: backoffSeconds,
        );
      }
    } catch (e) {
      debugPrint('❌ Error verifying PIN: $e');
      return PinVerificationResult(isValid: false, error: e.toString());
    }
  }

  /// Check if device is currently locked out
  static Future<LockoutCheckResult> _checkLockout() async {
    try {
      final lockoutUntilStr = await _storage.read(key: _lockoutUntilKey);
      if (lockoutUntilStr == null) {
        return LockoutCheckResult(isAllowed: true);
      }

      final lockoutUntil = DateTime.fromMillisecondsSinceEpoch(
        int.parse(lockoutUntilStr),
      );
      final now = DateTime.now();

      if (now.isBefore(lockoutUntil)) {
        final remaining = lockoutUntil.difference(now).inSeconds;
        return LockoutCheckResult(
          isAllowed: false,
          remainingSeconds: remaining,
        );
      }

      // Lockout expired, clear it
      await _storage.delete(key: _lockoutUntilKey);
      await _storage.delete(key: _attemptCountKey);

      return LockoutCheckResult(isAllowed: true);
    } catch (e) {
      debugPrint('❌ Error checking lockout: $e');
      // Fail open (allow attempt)
      return LockoutCheckResult(isAllowed: true);
    }
  }

  /// Increment attempt counter
  static Future<int> _incrementAttemptCount() async {
    try {
      final countStr = await _storage.read(key: _attemptCountKey);
      final count = (countStr != null) ? int.parse(countStr) : 0;
      final newCount = count + 1;

      await _storage.write(key: _attemptCountKey, value: newCount.toString());

      return newCount;
    } catch (e) {
      debugPrint('❌ Error incrementing attempt count: $e');
      return 1;
    }
  }

  /// Get backoff delay for attempt count
  static int _getBackoffDelay(int attemptCount) {
    if (attemptCount < _backoffDelays.length) {
      return _backoffDelays[attemptCount];
    }
    return _backoffDelays.last;
  }

  /// Check if PIN exists
  static Future<bool> hasPin() async {
    try {
      final pin = await _storage.read(key: _pinKey);
      return pin != null && pin.isNotEmpty;
    } catch (e) {
      debugPrint('❌ Error checking PIN: $e');
      return false;
    }
  }

  /// Delete PIN (logout/reset)
  static Future<void> deletePin() async {
    try {
      await _storage.delete(key: _pinKey);
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      debugPrint('✅ PIN deleted');
    } catch (e) {
      debugPrint('❌ Error deleting PIN: $e');
    }
  }

  /// Change PIN
  static Future<bool> changePin(String oldPin, String newPin) async {
    try {
      // Verify old PIN first
      final result = await verifyPin(oldPin);
      if (!result.isValid) {
        debugPrint('❌ Old PIN incorrect');
        return false;
      }

      // Save new PIN
      await savePin(newPin);
      debugPrint('✅ PIN changed successfully');
      return true;
    } catch (e) {
      debugPrint('❌ Error changing PIN: $e');
      return false;
    }
  }
}

/// Result of PIN verification
class PinVerificationResult {
  final bool isValid;
  final bool isLockedOut;
  final int? remainingSeconds;
  final int? attemptCount;
  final int? backoffSeconds;
  final String? error;

  PinVerificationResult({
    required this.isValid,
    this.isLockedOut = false,
    this.remainingSeconds,
    this.attemptCount,
    this.backoffSeconds,
    this.error,
  });
}

/// Result of lockout check
class LockoutCheckResult {
  final bool isAllowed;
  final int? remainingSeconds;

  LockoutCheckResult({required this.isAllowed, this.remainingSeconds});
}
