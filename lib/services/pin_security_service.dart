import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pointycastle/export.dart';
import 'dart:convert';
import 'pin_service.dart';

/// PIN Security Service - Firestore-based verifier with PBKDF2
///
/// V1 ARCHITECTURE (Firebase Spark/Free):
/// - Per-user salt (32 bytes random)
/// - PBKDF2-HMAC-SHA256 (10,000 iterations)
/// - Firestore verifier storage (user_security/{uid})
/// - Server-enforced rate limiting (failedAttempts counter)
/// - Recovery flow (OTP → verify → new verifier)
///
/// V1 LIMITATION:
/// Client has access to verifier parameters. Offline brute-force is
/// theoretically possible but mitigated by:
/// - 10,000 PBKDF2 iterations (~100ms per attempt on mobile)
/// - Per-user unique salt (no rainbow tables)
/// - Server-side attempt tracking
///
/// V2 UPGRADE PATH:
/// Replace with Cloud Functions backend for true server-side verification.
class PinSecurityService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  // PBKDF2 parameters
  static const int _iterations = 10000;
  static const int _saltBytes = 32;
  static const int _keyLength = 32;

  // Rate limiting
  static const int _maxAttempts = 5;
  static const int _lockoutMinutes = 15;

  /// Generate cryptographically secure random salt
  static Uint8List _generateSalt() {
    final random = Random.secure();
    final salt = Uint8List(_saltBytes);
    for (int i = 0; i < _saltBytes; i++) {
      salt[i] = random.nextInt(256);
    }
    return salt;
  }

  /// Compute PBKDF2 verifier from PIN and salt
  static Uint8List _computePBKDF2(String pin, Uint8List salt) {
    final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    pbkdf2.init(Pbkdf2Parameters(salt, _iterations, _keyLength));
    return pbkdf2.process(Uint8List.fromList(utf8.encode(pin)));
  }

  /// Convert bytes to base64 for Firestore storage
  static String _toBase64(Uint8List bytes) {
    return base64.encode(bytes);
  }

  /// Convert base64 from Firestore to bytes
  static Uint8List _fromBase64(String base64String) {
    return base64.decode(base64String);
  }

  // ═══════════════════════════════════════════════════════════════
  // CREATE SECURITY RECORD (Profile Setup / PIN Change)
  // ═══════════════════════════════════════════════════════════════

  /// Create Firestore security record for authenticated user
  /// Called after PIN is saved locally during profile setup
  static Future<void> createSecurityRecord(String pin) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User not authenticated');
    }

    // Generate unique salt for this user
    final salt = _generateSalt();

    // Compute PBKDF2 verifier
    final verifier = _computePBKDF2(pin, salt);

    // Store in Firestore (user_security/{uid})
    await _firestore.collection('user_security').doc(user.uid).set({
      'verifier': _toBase64(verifier),
      'salt': _toBase64(salt),
      'algorithm': 'PBKDF2-HMAC-SHA256',
      'iterations': _iterations,
      'failedAttempts': 0,
      'lockoutUntil': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    print('✅ Security record created for UID: ${user.uid}');
  }

  // ═══════════════════════════════════════════════════════════════
  // VERIFY PIN AGAINST FIRESTORE (Clear Storage / New Device)
  // ═══════════════════════════════════════════════════════════════

  /// Verify PIN against Firestore verifier with rate limiting
  /// Returns: {success: bool, reason: string?, remainingAttempts: int?}
  static Future<Map<String, dynamic>> verifyPinAgainstFirestore(
    String pin,
  ) async {
    final user = _auth.currentUser;
    if (user == null) {
      return {
        'success': false,
        'reason': 'NOT_AUTHENTICATED',
      };
    }

    try {
      // Use transaction for atomic read-modify-write
      return await _firestore.runTransaction<Map<String, dynamic>>(
        (transaction) async {
          final securityRef = _firestore
              .collection('user_security')
              .doc(user.uid);

          final securityDoc = await transaction.get(securityRef);

          if (!securityDoc.exists) {
            return {
              'success': false,
              'reason': 'NO_SECURITY_RECORD',
            };
          }

          final data = securityDoc.data()!;

          // Check lockout
          final lockoutUntil = data['lockoutUntil'] as Timestamp?;
          if (lockoutUntil != null) {
            final now = DateTime.now();
            final lockoutTime = lockoutUntil.toDate();

            if (now.isBefore(lockoutTime)) {
              final remainingMinutes = lockoutTime.difference(now).inMinutes;
              return {
                'success': false,
                'reason': 'LOCKED_OUT',
                'remainingMinutes': remainingMinutes,
              };
            }

            // Lockout expired, clear it
            transaction.update(securityRef, {
              'lockoutUntil': null,
              'failedAttempts': 0,
            });
          }

          // Retrieve verifier parameters
          final storedVerifier = _fromBase64(data['verifier'] as String);
          final salt = _fromBase64(data['salt'] as String);

          // Compute verifier from input PIN
          final inputVerifier = _computePBKDF2(pin, salt);

          // Constant-time comparison to prevent timing attacks
          final isValid = _constantTimeEquals(storedVerifier, inputVerifier);

          if (isValid) {
            // Success: Reset failed attempts
            transaction.update(securityRef, {
              'failedAttempts': 0,
              'lockoutUntil': null,
              'updatedAt': FieldValue.serverTimestamp(),
            });

            return {'success': true};
          } else {
            // Failed: Increment attempts
            final failedAttempts = (data['failedAttempts'] as int? ?? 0) + 1;

            if (failedAttempts >= _maxAttempts) {
              // Lock out
              final lockoutUntil = DateTime.now().add(
                Duration(minutes: _lockoutMinutes),
              );

              transaction.update(securityRef, {
                'failedAttempts': failedAttempts,
                'lockoutUntil': Timestamp.fromDate(lockoutUntil),
                'updatedAt': FieldValue.serverTimestamp(),
              });

              return {
                'success': false,
                'reason': 'TOO_MANY_ATTEMPTS',
                'lockoutMinutes': _lockoutMinutes,
              };
            } else {
              // Increment counter
              transaction.update(securityRef, {
                'failedAttempts': failedAttempts,
                'updatedAt': FieldValue.serverTimestamp(),
              });

              return {
                'success': false,
                'reason': 'INCORRECT_PIN',
                'remainingAttempts': _maxAttempts - failedAttempts,
              };
            }
          }
        },
      );
    } catch (e) {
      print('❌ Error verifying PIN: $e');
      return {
        'success': false,
        'reason': 'VERIFICATION_ERROR',
        'error': e.toString(),
      };
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // O14: ONLINE-ONLY PIN CHANGE + SERVER/PHONE RECONCILIATION
  // ═══════════════════════════════════════════════════════════════
  //
  // A plain update() is queued offline and may reach the server hours
  // later, leaving server PIN ≠ phone PIN. A transaction is never queued:
  // offline it fails. Its answer can still be lost on a dropping network,
  // so the server is read back. Callers mark the change pending on the
  // phone first; the mark is cleared only when a server read proves the
  // server holds the phone's PIN. Until then, the next successful unlock
  // brings the server back to the phone's PIN ([reconcileWithLocalPin]).

  static const Duration _writeTimeout = Duration(seconds: 15);
  static const Duration _readTimeout = Duration(seconds: 10);

  // Every change / reconcile runs one at a time, reserved synchronously.
  static Future<void> _queue = Future<void>.value();
  // A transaction keeps running after the Dart timeout and may still
  // commit. No write starts and no mark is cleared while one is open.
  static Future<void>? _lastWrite;
  static int _openWrites = 0;

  static Future<T> _serialized<T>(Future<T> Function() op) {
    final result = _queue.then((_) => op());
    _queue = result.then<void>(
      (_) {},
      onError: (Object e) => print('⚠️ PIN_SYNC_STEP_FAILED ${e.runtimeType}'),
    );
    return result;
  }

  static Future<bool> _previousWriteSettled() async {
    final previous = _lastWrite;
    if (previous == null) return true;
    try {
      await previous.timeout(_writeTimeout);
      return true;
    } on TimeoutException {
      return false;
    }
  }

  static Future<Uint8List> _derive(String pin, Uint8List salt) =>
      // PBKDF2 off the UI thread (weak phones).
      Isolate.run(() => _computePBKDF2(pin, salt));

  /// Starts an online-only verifier write (creates the record for legacy
  /// accounts). Its answer is NOT trusted: callers prove the result with a
  /// fresh server read. false = nothing was started.
  static Future<bool> _writeVerifier(String pin, String uid) async {
    if (!await _previousWriteSettled()) return false;
    if (_auth.currentUser?.uid != uid) return false;

    final salt = _generateSalt();
    final verifier = await _derive(pin, salt);
    final ref = _firestore.collection('user_security').doc(uid);

    _openWrites++;
    final write = _firestore
        .runTransaction<void>((tx) async {
          final snap = await tx.get(ref);
          if (snap.exists) {
            tx.update(ref, {
              'verifier': _toBase64(verifier),
              'salt': _toBase64(salt),
              'failedAttempts': 0,
              'lockoutUntil': null,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          } else {
            tx.set(ref, {
              'verifier': _toBase64(verifier),
              'salt': _toBase64(salt),
              'algorithm': 'PBKDF2-HMAC-SHA256',
              'iterations': _iterations,
              'failedAttempts': 0,
              'lockoutUntil': null,
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        })
        .then<void>(
          (_) {},
          onError: (Object e) =>
              print('⚠️ PIN_SERVER_WRITE_FAILED ${e.runtimeType}'),
        )
        .whenComplete(() => _openWrites--);
    _lastWrite = write;
    try {
      await write.timeout(_writeTimeout);
    } on TimeoutException {
      print('⚠️ PIN_SERVER_WRITE_TIMEOUT');
    }
    return true;
  }

  /// Fresh server read (never cache): true = server holds [pin],
  /// false = it holds another PIN / no record, null = unknown (offline).
  static Future<bool?> serverMatches(String pin, {required String uid}) async {
    try {
      final snap = await _firestore
          .collection('user_security')
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(_readTimeout);
      final data = snap.data();
      if (!snap.exists || data == null) return false;
      final stored = _fromBase64(data['verifier'] as String);
      final salt = _fromBase64(data['salt'] as String);
      return _constantTimeEquals(stored, await _derive(pin, salt));
    } catch (e) {
      print('⚠️ PIN_SERVER_READ_FAILED ${e.runtimeType}');
      return null;
    }
  }

  /// Proof: the server holds [pin] and no other write can still land.
  static Future<bool> _proven(String pin, String uid) async =>
      await serverMatches(pin, uid: uid) == true && _openWrites == 0;

  /// O14 PIN change (Change PIN / Forgot PIN). Online only.
  ///
  /// 1. phone records "change pending" (throws if it cannot → nothing sent)
  /// 2. server write (transaction: never queued offline)
  /// 3. fresh server read must show the new PIN
  /// 4. only then the phone saves it, and the mark is cleared.
  ///
  /// true = server AND phone hold [pin]. false = the phone PIN is
  /// unchanged (tell the user); if the server took it anyway, the mark
  /// makes the next unlock restore the phone's PIN on the server.
  static Future<bool> changePinOnline(
    String pin, {
    required String uid,
    required bool Function() isCurrent,
  }) => _serialized(() async {
    if (!isCurrent()) return false;
    await PinService.markServerSyncPending(uid);
    if (!await _writeVerifier(pin, uid)) return false;
    if (!await _proven(pin, uid) || !isCurrent()) return false;
    await PinService.savePin(pin, ownerUid: uid);
    await PinService.clearServerSyncPending(uid);
    return true;
  });

  /// After a successful LOCAL unlock with [pin] (the user knows it): if a
  /// change was not proven, make the server hold the phone's PIN. No
  /// Firestore cost unless a change is pending. Never throws.
  static Future<void> reconcileWithLocalPin(String pin) => _serialized(
    () async {
      try {
        final uid = _auth.currentUser?.uid;
        if (uid == null || !await PinService.isServerSyncPending(uid)) return;
        // The phone PIN changed since this unlock → that change owns the sync.
        if (!await PinService.storedPinEquals(pin)) return;
        if (!await _previousWriteSettled()) return;
        final holds = await serverMatches(pin, uid: uid);
        if (holds == null) return; // offline: next unlock tries again
        if (holds) {
          if (_openWrites == 0 && _auth.currentUser?.uid == uid) {
            await PinService.clearServerSyncPending(uid);
          }
          return;
        }
        if (!await _writeVerifier(pin, uid)) return;
        if (await _proven(pin, uid) && _auth.currentUser?.uid == uid) {
          await PinService.clearServerSyncPending(uid);
        }
      } catch (e) {
        print('⚠️ PIN_RECONCILE_FAILED ${e.runtimeType}');
      }
    },
  );

  /// Constant-time byte array comparison (prevent timing attacks)
  static bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;

    int result = 0;
    for (int i = 0; i < a.length; i++) {
      result |= a[i] ^ b[i];
    }
    return result == 0;
  }

  // ═══════════════════════════════════════════════════════════════
  // FORGOT PIN RECOVERY
  // ═══════════════════════════════════════════════════════════════

  /// Check if security record exists for authenticated user
  static Future<bool> hasSecurityRecord() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    try {
      final doc = await _firestore
          .collection('user_security')
          .doc(user.uid)
          .get();
      return doc.exists;
    } catch (e) {
      print('❌ Error checking security record: $e');
      return false;
    }
  }

  /// Reset PIN verifier (Forgot PIN recovery)
  /// Requires: Firebase authenticated user (OTP verified)
  /// Creates new verifier, resets attempts/lockout
  static Future<void> resetPinVerifier(String newPin) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User not authenticated');
    }

    // Check if security record exists
    final securityDoc = await _firestore
        .collection('user_security')
        .doc(user.uid)
        .get();

    if (!securityDoc.exists) {
      throw Exception('No security record found');
    }

    // Generate new salt and verifier
    final salt = _generateSalt();
    final verifier = _computePBKDF2(newPin, salt);

    // Update security record (atomic)
    await _firestore.collection('user_security').doc(user.uid).update({
      'verifier': _toBase64(verifier),
      'salt': _toBase64(salt),
      'failedAttempts': 0,
      'lockoutUntil': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    print('✅ PIN verifier reset for UID: ${user.uid}');
  }

  // ═══════════════════════════════════════════════════════════════
  // DIAGNOSTICS
  // ═══════════════════════════════════════════════════════════════

  /// Get security status for authenticated user (for debugging)
  static Future<Map<String, dynamic>?> getSecurityStatus() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final doc = await _firestore
          .collection('user_security')
          .doc(user.uid)
          .get();

      if (!doc.exists) return null;

      final data = doc.data()!;

      return {
        'hasVerifier': true,
        'algorithm': data['algorithm'],
        'iterations': data['iterations'],
        'failedAttempts': data['failedAttempts'],
        'isLockedOut': data['lockoutUntil'] != null,
        'lockoutUntil': data['lockoutUntil']?.toDate().toIso8601String(),
      };
    } catch (e) {
      print('❌ Error getting security status: $e');
      return null;
    }
  }
}
