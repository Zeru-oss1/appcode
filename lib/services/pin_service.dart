import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'; // for debugPrint
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PR 2 review A1/A2: what a forced-exit marker means for the live session.
/// none = no marker, another account's marker, or one a newer OTP+PIN
/// replaced · applies = this session must be signed out · unknown = storage
/// could not be read (PIN-only is refused; OTP + PIN still works).
enum ForcedExit { none, applies, unknown }

/// A forced-exit marker: the account and (when known) the Firebase
/// `auth_time` of the session it was written for.
typedef ForcedExitMarker = ({String uid, int? authTime});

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
  // PR 2 review A5: account the wrong-PIN count belongs to.
  static const String _attemptUidKey = 'pin_attempt_uid';
  // PR 2 review A1: `uid|auth_time` of the last session that passed OTP + PIN
  // on this phone (plain prefs: not secret, readable offline and fast).
  static const String _otpPinSessionKey = 'pb_otp_pin_session';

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
      if (ownerUid != null && ownerUid.isNotEmpty) {
        await _storage.write(key: _attemptUidKey, value: ownerUid);
      }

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
      // O159: an unreadable/unwritable count must never allow endless
      // guessing. Fail closed → the caller runs the 5th-PIN forced exit
      // (OTP + correct PIN is still the way back in).
      debugPrint('❌ Error incrementing attempt count: ${e.runtimeType}');
      return wrongPinsBeforeSignOut;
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

  /// A5: the wrong-PIN count belongs to ONE account. When it was counted for
  /// another uid it is reset once and taken over; it is never reset for the
  /// same uid here (signing out / locking never resets it either). A count
  /// without an owner (older build) is kept — fail closed.
  static Future<void> bindAttemptsTo(String uid) async {
    if (uid.isEmpty) return;
    try {
      final owner = await _storage.read(key: _attemptUidKey);
      if (owner == uid) return;
      if (owner != null && owner.isNotEmpty) {
        await _storage.delete(key: _attemptCountKey);
        await _storage.delete(key: _lockoutUntilKey);
      }
      await _storage.write(key: _attemptUidKey, value: uid);
    } catch (e) {
      debugPrint('❌ PIN attempt owner bind failed: ${e.runtimeType}');
    }
  }

  /// A1: `auth_time` (seconds) of the signed-in Firebase session. Uses the
  /// cached token (no network while it is valid); null when unavailable.
  static Future<int?> liveAuthTimeSeconds({
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      final token = await user.getIdTokenResult(false).timeout(timeout);
      final claim = token.claims?['auth_time'];
      if (claim is num && claim > 0) return claim.toInt();
      final at = token.authTime;
      if (at != null && at.millisecondsSinceEpoch > 0) {
        return at.millisecondsSinceEpoch ~/ 1000;
      }
      return null;
    } catch (e) {
      debugPrint('[PinService] auth time unavailable: ${e.runtimeType}');
      return null;
    }
  }

  /// A1: auth_time of the last OTP + PIN session of [uid] on this phone.
  static Future<int?> otpPinSessionAuthTime(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final m = parseForcedExitMarker(prefs.getString(_otpPinSessionKey));
      return m != null && m.uid == uid ? m.authTime : null;
    } catch (e) {
      debugPrint('[PinService] OTP session read failed: ${e.runtimeType}');
      return null;
    }
  }

  /// `uid` or `uid|authTime` → marker; empty/damaged → null.
  static ForcedExitMarker? parseForcedExitMarker(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final bar = raw.indexOf('|');
    if (bar < 0) return (uid: raw, authTime: null);
    final uid = raw.substring(0, bar);
    if (uid.isEmpty) return null;
    final t = int.tryParse(raw.substring(bar + 1));
    return (uid: uid, authTime: t != null && t > 0 ? t : null);
  }

  static String forcedExitMarkerValue(String uid, int? authTime) =>
      authTime == null || authTime <= 0 ? uid : '$uid|$authTime';

  /// A1 — the one rule for BOTH forced-exit markers (5th wrong PIN and the
  /// native "new SIM" notice), for the SAME uid only:
  /// - [otpProof] (a real OTP was just verified in this flow): the marker
  ///   applies only to a session that is not newer than it. A marker without
  ///   auth_time counts as written before this OTP. If the live session time
  ///   cannot be read, the OTP proof wins — OTP + PIN is always a way back.
  /// - otherwise (PIN-only, app start, resume): it applies unless a later
  ///   OTP + PIN session on this phone replaced it ([storedSessionAuthTime]).
  ///   A marker without auth_time was written while no such record existed,
  ///   so any record now is newer. No network is needed.
  static bool forcedExitApplies({
    required int? markerAuthTime,
    required int? storedSessionAuthTime,
    required bool otpProof,
    int? liveAuthTime,
  }) {
    if (otpProof) {
      if (markerAuthTime == null || liveAuthTime == null) return false;
      return liveAuthTime <= markerAuthTime;
    }
    if (storedSessionAuthTime != null &&
        (markerAuthTime == null || storedSessionAuthTime > markerAuthTime)) {
      return false;
    }
    return true;
  }

  /// Persist WHICH account (and which session) hit the limit BEFORE starting
  /// its forced sign-out. A late recovery therefore never signs out a newer
  /// account or a newer OTP + PIN session of the same account.
  static Future<void> markForcedSignOut(String uid) async {
    if (uid.isEmpty) return;
    final authTime =
        await liveAuthTimeSeconds() ?? await otpPinSessionAuthTime(uid);
    try {
      await _storage.write(
        key: _forcedSignOutUidKey,
        value: forcedExitMarkerValue(uid, authTime),
      );
    } catch (e) {
      // The immediate sign-out still runs; a storage failure must never keep
      // the suspicious session open. The in-memory PIN screens also retain it.
      debugPrint('❌ PIN forced-sign-out mark failed: ${e.runtimeType}');
    }
  }

  /// A2: ok=false = storage could not be read (never "no marker").
  /// The count+owner fallback upgrades the earlier PR 2 marker, which had no
  /// UID (no auth_time either: it counts as written before any later OTP).
  static Future<({bool ok, ForcedExitMarker? marker})>
  readForcedExitMarker() async {
    try {
      final raw = await _storage.read(key: _forcedSignOutUidKey);
      final marked = parseForcedExitMarker(raw);
      if (marked != null) return (ok: true, marker: marked);
      final count = int.tryParse(
        await _storage.read(key: _attemptCountKey) ?? '',
      );
      if (!shouldSignOutAfterWrongPin(count)) return (ok: true, marker: null);
      final ownerUid = await _storage.read(key: _pinOwnerUidKey);
      if (ownerUid == null || ownerUid.isEmpty) {
        return (ok: true, marker: null);
      }
      return (ok: true, marker: (uid: ownerUid, authTime: null));
    } catch (e) {
      debugPrint('❌ PIN forced-sign-out read failed: ${e.runtimeType}');
      return (ok: false, marker: null);
    }
  }

  /// UID whose forced sign-out still has a marker (null = none or unreadable).
  static Future<String?> pendingForcedSignOutUid() async =>
      (await readForcedExitMarker()).marker?.uid;

  /// A1/A2: does a forced exit apply to [uid]'s live session now?
  /// A marker that a newer OTP + PIN session replaced is removed here
  /// (best effort, only this marker; the counter belongs to the new session).
  static Future<ForcedExit> forcedExitFor(
    String uid, {
    required bool otpProof,
  }) async {
    if (uid.isEmpty) return ForcedExit.none;
    final read = await readForcedExitMarker();
    if (!read.ok) return ForcedExit.unknown;
    final m = read.marker;
    if (m == null || m.uid != uid) return ForcedExit.none;
    final applies = forcedExitApplies(
      markerAuthTime: m.authTime,
      storedSessionAuthTime: await otpPinSessionAuthTime(uid),
      otpProof: otpProof,
      liveAuthTime: otpProof ? await liveAuthTimeSeconds() : null,
    );
    if (applies) return ForcedExit.applies;
    debugPrint('[PinService] forced-exit marker older than this session');
    await _deleteMarkerOf(uid);
    return ForcedExit.none;
  }

  static Future<void> _deleteMarkerOf(String uid) async {
    try {
      final m = parseForcedExitMarker(
        await _storage.read(key: _forcedSignOutUidKey),
      );
      if (m != null && m.uid == uid) {
        await _storage.delete(key: _forcedSignOutUidKey);
      }
    } catch (e) {
      debugPrint('❌ PIN stale marker clear failed: ${e.runtimeType}');
    }
  }

  /// Called ONLY after Firebase sign-out and every local cleanup succeeded.
  /// The UID marker is deleted last, so any interruption leaves recovery armed.
  static Future<bool> completeForcedSignOut(String uid) async {
    if (uid.isEmpty) return false;
    try {
      final marked = parseForcedExitMarker(
        await _storage.read(key: _forcedSignOutUidKey),
      );
      if (marked != null && marked.uid != uid) return false;
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      if (marked != null) await _storage.delete(key: _forcedSignOutUidKey);
      return true;
    } catch (e) {
      debugPrint('❌ PIN forced-sign-out completion failed: ${e.runtimeType}');
      return false;
    }
  }

  /// A fresh OTP + correct PIN is the permitted re-entry after a forced exit.
  /// This is not used by ordinary App Lock or by a failed sign-out retry.
  /// A1: this session's auth_time is recorded FIRST (plain prefs), so even if
  /// the secure-storage marker cannot be deleted below, it can never sign
  /// this new session out again (no login loop, also offline / on restart).
  static Future<void> completeOtpPinLogin(String uid) async {
    if (uid.isEmpty) return;
    final authTime = await liveAuthTimeSeconds();
    if (authTime != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _otpPinSessionKey,
          forcedExitMarkerValue(uid, authTime),
        );
      } catch (e) {
        debugPrint('❌ PIN OTP session record failed: ${e.runtimeType}');
      }
    }
    try {
      final marked = parseForcedExitMarker(
        await _storage.read(key: _forcedSignOutUidKey),
      );
      // Counters go first and this account's UID marker goes last. Otherwise an
      // interruption after the marker delete could recreate the pending exit
      // from the old count+owner fallback on the next start.
      await _storage.delete(key: _attemptCountKey);
      await _storage.delete(key: _lockoutUntilKey);
      await _storage.write(key: _attemptUidKey, value: uid);
      if (marked?.uid == uid) await _storage.delete(key: _forcedSignOutUidKey);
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
      await _storage.delete(key: _attemptUidKey);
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
