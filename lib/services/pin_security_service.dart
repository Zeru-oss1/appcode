import 'dart:math';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pointycastle/export.dart';
import 'dart:convert';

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
