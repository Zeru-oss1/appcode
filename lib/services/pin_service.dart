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
  static const String _pinOwnerUidKey = 'pin_owner_uid';
  static const String _attemptCountKey = 'pin_attempt_count';
  static const String _lockoutUntilKey = 'pin_lockout_until';
  // PR 2: account whose 5th-wrong-PIN forced sign-out still has to finish.
  static const String _forcedSignOutUidKey = 'pin_forced_sign_out_uid';
  // O14: uid whose PIN change was started but not yet proven on the server.
  static const String _serverSyncPendingKey = 'pin_server_sync_pending_uid';

  // Progressive backoff delays (in seconds)
  static const List<int> _backoffDelays = [0, 1, 2, 5, 10, 30, 60];
  static const int _maxAttemptsBeforeLockout = 6;

  /// PR 2 (owner 2026-12-04): the 5th wrong PIN in a row on a login PIN
  /// screen is a suspicious event → full sign-out (blank LoginPage, OTP + PIN).
  static const int wrongPinsBeforeSignOut = 5;

  static bool shouldSignOutAfterWrongPin(int? attemptCount) =>
      (attemptCount ?? 0) >= wrongPinsBeforeSignOut;

  // ============================================
  // LOCAL STORAGE (Secure - Device only)
  // ============================================

  /// Save PIN securely on device.
  ///
  /// [ownerUid] - the Firebase Auth UID this PIN belongs to (defense-in-
  /// depth account binding). Always pass this when the caller knows the
  /// authenticated UID (profile setup, PIN change, forgot-PIN reset,
  /// existing-account restore). Optional only for backward compatibility.
  static Future<void> savePin(String pin, {String? ownerUid}) async {
    try {
      // Save encrypted on device
      await _storage.write(key: _pinKey, value: pin);

      if (ownerUid != null && ownerUid.isNotEmpty) {
        await _storage.write(key: _pinOwnerUidKey, value: ownerUid);
      }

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

  /// PR 2: wrong PINs so far (persisted). At [wrongPinsBeforeSignOut] or more
  /// the session must be signed out even if the app was closed mid-exit.
  static Future<int> currentAttemptCount() async {
    try {
      final countStr = await _storage.read(key: _attemptCountKey);
      return countStr == null ? 0 : (int.tryParse(countStr) ?? 0);
    } catch (e) {
      debugPrint('❌ PIN attempt count read failed: ${e.runtimeType}');
      return 0;
    }
  }

  /// PR 2: after the forced sign-out the next OTP + PIN login starts from 0
  /// (OTP is required first, so this opens nothing by itself).
  static Future<void> resetAttemptCounter() async {
    try {
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
    } catch (e) {
      debugPrint('❌ PIN attempt counter reset failed: ${e.runtimeType}');
    }
  }

  /// Persist WHICH account hit the limit BEFORE starting its forced sign-out.
  /// A late start-up recovery therefore cannot sign out a newer account.
  static Future<void> markForcedSignOut(String uid) async {
    if (uid.isEmpty) return;
    try {
      await _storage.write(key: _forcedSignOutUidKey, value: uid);
    } catch (e) {
      // The immediate sign-out still runs; a storage failure must never keep
      // the suspicious session open. The in-memory PIN screens also retain it.
      debugPrint('❌ PIN forced-sign-out mark failed: ${e.runtimeType}');
    }
  }

  /// UID whose forced sign-out needs recovery. The count+owner fallback upgrades
  /// the earlier PR 2 marker, which had no UID, without guessing a newer account.
  static Future<String?> pendingForcedSignOutUid() async {
    try {
      final marked = await _storage.read(key: _forcedSignOutUidKey);
      if (marked != null && marked.isNotEmpty) return marked;
      final count = int.tryParse(
        await _storage.read(key: _attemptCountKey) ?? '',
      );
      if (!shouldSignOutAfterWrongPin(count)) return null;
      final ownerUid = await _storage.read(key: _pinOwnerUidKey);
      return ownerUid == null || ownerUid.isEmpty ? null : ownerUid;
    } catch (e) {
      debugPrint('❌ PIN forced-sign-out read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Called ONLY after Firebase sign-out and every local cleanup succeeded.
  /// The UID marker is deleted last, so any interruption leaves recovery armed.
  static Future<bool> completeForcedSignOut(String uid) async {
    if (uid.isEmpty) return false;
    try {
      final marked = await _storage.read(key: _forcedSignOutUidKey);
      if (marked != null && marked.isNotEmpty && marked != uid) return false;
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      if (marked == uid) await _storage.delete(key: _forcedSignOutUidKey);
      return true;
    } catch (e) {
      debugPrint('❌ PIN forced-sign-out completion failed: ${e.runtimeType}');
      return false;
    }
  }

  /// A fresh OTP + correct PIN is the permitted re-entry after a forced exit.
  /// This is not used by ordinary App Lock or by a failed sign-out retry.
  static Future<void> completeOtpPinLogin(String uid) async {
    if (uid.isEmpty) return;
    try {
      final marked = await _storage.read(key: _forcedSignOutUidKey);
      // Counters go first and this account's UID marker goes last. Otherwise an
      // interruption after the marker delete could recreate the pending exit
      // from the old count+owner fallback on the next start.
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      if (marked == uid) await _storage.delete(key: _forcedSignOutUidKey);
    } catch (e) {
      debugPrint('❌ PIN OTP re-entry reset failed: ${e.runtimeType}');
    }
  }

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

  /// DEFENSE-IN-DEPTH (Rule 2: Fail Closed): Check if a local PIN exists
  /// AND that it was saved for this exact Firebase UID.
  ///
  /// Protects against a different account's local PIN ever being reused
  /// after an account switch on the same device, even if some other
  /// local cache (AppSession) were ever out of sync.
  ///
  /// Backward compatible: PINs saved before this ownership binding
  /// existed have no recorded owner UID - those are still treated as
  /// valid (not locked out) until the next save/change/restore, which
  /// will record the owner UID going forward.
  static Future<bool> hasPinForUid(String uid) async {
    try {
      if (uid.isEmpty) return false;

      final pin = await _storage.read(key: _pinKey);
      if (pin == null || pin.isEmpty) return false;

      final ownerUid = await _storage.read(key: _pinOwnerUidKey);
      if (ownerUid == null || ownerUid.isEmpty) {
        // No owner recorded yet (legacy PIN) - fail open for compatibility.
        return true;
      }

      return ownerUid == uid;
    } catch (e) {
      debugPrint('❌ Error checking PIN ownership: $e');
      return false;
    }
  }

  /// O14: written BEFORE any server PIN write. Throws if it cannot be
  /// stored, so the change aborts before the server is touched.
  static Future<void> markServerSyncPending(String uid) async {
    await _storage.write(key: _serverSyncPendingKey, value: uid);
  }

  /// Read-only compare with the stored PIN (no attempt counting).
  static Future<bool> storedPinEquals(String pin) async {
    try {
      return pin.isNotEmpty && await _storage.read(key: _pinKey) == pin;
    } catch (e) {
      debugPrint('❌ PIN compare failed: ${e.runtimeType}');
      return false;
    }
  }

  static Future<bool> isServerSyncPending(String uid) async {
    try {
      return uid.isNotEmpty &&
          await _storage.read(key: _serverSyncPendingKey) == uid;
    } catch (e) {
      debugPrint('❌ PIN sync mark read failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Cleared only after a fresh server read proved the server holds the
  /// phone's PIN for [uid].
  static Future<void> clearServerSyncPending(String uid) async {
    try {
      if (await _storage.read(key: _serverSyncPendingKey) == uid) {
        await _storage.delete(key: _serverSyncPendingKey);
      }
    } catch (e) {
      debugPrint('❌ PIN sync mark clear failed: ${e.runtimeType}');
    }
  }

  /// Delete PIN (logout/reset)
  static Future<void> deletePin() async {
    try {
      await _storage.delete(key: _pinKey);
      await _storage.delete(key: _serverSyncPendingKey);
      await _storage.delete(key: _pinOwnerUidKey);
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      await _storage.delete(key: _forcedSignOutUidKey);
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
