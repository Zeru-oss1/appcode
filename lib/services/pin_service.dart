import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

/// PIN Service - Secure PIN storage & verification
/// Uses Flutter Secure Storage (hardware-encrypted)
class PinService {
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock,
    ),
  );

  static const String _pinKey = 'user_pin_encrypted';
  static const String _pinHashKey = 'user_pin_hash';

  // ============================================
  // LOCAL STORAGE (Secure - Device only)
  // ============================================

  /// Save PIN securely on device
  static Future<void> savePin(String pin) async {
    try {
      // Save encrypted on device
      await _storage.write(key: _pinKey, value: pin);
      
      // Also save hash for backup verification
      final hash = _generatePinHash(pin);
      await _storage.write(key: _pinHashKey, value: hash);
      
      print('✅ PIN saved securely');
    } catch (e) {
      print('❌ Error saving PIN: $e');
      rethrow;
    }
  }

  /// Verify PIN locally
  static Future<bool> verifyPin(String inputPin) async {
    try {
      final storedPin = await _storage.read(key: _pinKey);
      
      if (storedPin == null) {
        print('⚠️ No PIN found');
        return false;
      }
      
      final isValid = storedPin == inputPin;
      print(isValid ? '✅ PIN verified' : '❌ PIN incorrect');
      return isValid;
    } catch (e) {
      print('❌ Error verifying PIN: $e');
      return false;
    }
  }

  /// Check if PIN exists
  static Future<bool> hasPin() async {
    try {
      final pin = await _storage.read(key: _pinKey);
      return pin != null && pin.isNotEmpty;
    } catch (e) {
      print('❌ Error checking PIN: $e');
      return false;
    }
  }

  /// Delete PIN (logout/reset)
  static Future<void> deletePin() async {
    try {
      await _storage.delete(key: _pinKey);
      await _storage.delete(key: _pinHashKey);
      print('✅ PIN deleted');
    } catch (e) {
      print('❌ Error deleting PIN: $e');
    }
  }

  /// Change PIN
  static Future<bool> changePin(String oldPin, String newPin) async {
    try {
      // Verify old PIN first
      final isValid = await verifyPin(oldPin);
      if (!isValid) {
        print('❌ Old PIN incorrect');
        return false;
      }
      
      // Save new PIN
      await savePin(newPin);
      print('✅ PIN changed successfully');
      return true;
    } catch (e) {
      print('❌ Error changing PIN: $e');
      return false;
    }
  }

  // ============================================
  // HASH GENERATION (For Firebase backup)
  // ============================================

  /// Generate SHA-256 hash of PIN
  static String _generatePinHash(String pin) {
    // Add salt for extra security
    final salt = 'paybirr_secure_salt_2026';
    final combined = '$pin$salt';
    final bytes = utf8.encode(combined);
    final hash = sha256.convert(bytes);
    return hash.toString();
  }

  /// Get PIN hash (for Firebase storage)
  static Future<String?> getPinHash() async {
    try {
      return await _storage.read(key: _pinHashKey);
    } catch (e) {
      print('❌ Error getting PIN hash: $e');
      return null;
    }
  }

  /// Verify PIN against hash (for account recovery)
  static Future<bool> verifyPinHash(String inputPin, String storedHash) async {
    final inputHash = _generatePinHash(inputPin);
    return inputHash == storedHash;
  }

  // ============================================
  // MIGRATION (Convert old plain-text PINs)
  // ============================================

  /// Migrate PIN from SharedPreferences to Secure Storage
  static Future<void> migratePinFromSharedPreferences(String oldPin) async {
    try {
      await savePin(oldPin);
      print('✅ PIN migrated to secure storage');
    } catch (e) {
      print('❌ Error migrating PIN: $e');
    }
  }
}
