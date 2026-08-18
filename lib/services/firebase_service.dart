import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'app_session.dart'; // ✅ Import AppSession for phone retrieval

/// Firebase Service - የFirebase operations ሁሉ እዚህ ይገኛሉ
/// ይህ አዲስ file ነው - ምንም አያበላሽም
class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  static User? get currentUser => _auth.currentUser;
  static String? get currentUserId => _auth.currentUser?.uid;

  // ============================================
  // AUTHENTICATION METHODS
  // ============================================

  // Test mode configuration
  static const bool _isTestMode = true; // Set to false for production
  static const Map<String, String> _testPhoneNumbers = {
    '+251963971641': '123456', // Employee test number
    '+251964971641': '123456', // Owner test number
  };

  /// Send OTP to phone number
  static Future<void> sendOTP({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String error) onError,
  }) async {
    try {
      // Test mode: skip real SMS for test numbers
      if (_isTestMode && _testPhoneNumbers.containsKey(phoneNumber)) {
        // Fake verificationId for test mode
        final fakeVerificationId =
            'test_${DateTime.now().millisecondsSinceEpoch}';
        onCodeSent(fakeVerificationId);
        return;
      }

      // Real Firebase OTP
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _auth.signInWithCredential(credential);
        },
        verificationFailed: (FirebaseAuthException e) {
          onError(e.message ?? 'Verification failed');
        },
        codeSent: (String verificationId, int? resendToken) {
          onCodeSent(verificationId);
        },
        codeAutoRetrievalTimeout: (String verificationId) {},
        timeout: const Duration(seconds: 60),
      );
    } catch (e) {
      onError(e.toString());
    }
  }

  /// Verify OTP code
  static Future<UserCredential?> verifyOTP({
    required String verificationId,
    required String smsCode,
  }) async {
    try {
      // Test mode: check test phone numbers
      if (_isTestMode && verificationId.startsWith('test_')) {
        // Find the test phone that matches the code
        for (var entry in _testPhoneNumbers.entries) {
          if (entry.value == smsCode) {
            // Test mode: Sign in anonymously to create a Firebase user
            // This creates a temporary user that can be used for Firestore
            final userCredential = await _auth.signInAnonymously();
            print(
              '✅ Test mode: Signed in anonymously - ${userCredential.user?.uid}',
            );

            // ✅ CRITICAL FIX: Store test phone number for later use
            // Anonymous auth doesn't have phoneNumber, so we cache it
            _testModePhoneNumber = entry.key;
            print('   Cached test phone: $_testModePhoneNumber');

            return userCredential;
          }
        }
        throw Exception('Invalid test code');
      }

      // Real Firebase verification
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      return await _auth.signInWithCredential(credential);
    } catch (e) {
      print('Error verifying OTP: $e');
      rethrow; // Re-throw to show error to user
    }
  }

  // ✅ NEW: Store test mode phone number (anonymous auth has no phone)
  static String? _testModePhoneNumber;

  /// Get current user's phone number (handles test mode)
  static String? get currentUserPhoneNumber {
    final user = currentUser;
    if (user == null) return null;

    // Test mode: return cached phone (if available)
    if (_isTestMode && user.phoneNumber == null) {
      // CRITICAL FIX: If cache is empty, try getting from AppSession
      if (_testModePhoneNumber == null || _testModePhoneNumber!.isEmpty) {
        // Import AppSession dynamically to avoid circular dependency
        try {
          // Try to get phone from AppSession (saved during login)
          final sessionPhone = _getPhoneFromSession();
          if (sessionPhone != null && sessionPhone.isNotEmpty) {
            _testModePhoneNumber = sessionPhone;
            print('✅ Retrieved phone from AppSession: $_testModePhoneNumber');
          }
        } catch (e) {
          print('⚠️ Could not retrieve phone from AppSession: $e');
        }
      }
      return _testModePhoneNumber;
    }

    // Production: return real phone
    return user.phoneNumber;
  }

  /// Helper: Get phone from AppSession
  static String? _getPhoneFromSession() {
    final phone = AppSession.phoneNumber;
    return (phone.isEmpty) ? null : phone;
  }

  /// Sign out
  static Future<void> signOut() async {
    await _auth.signOut();
  }

  // ============================================
  // USER PROFILE METHODS
  // ============================================

  /// Create user profile
  static Future<bool> createUserProfile({
    required String userId,
    required String fullName,
    required String phoneNumber,
    required String role,
    String? businessName,
  }) async {
    try {
      await _firestore.collection('users').doc(userId).set({
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'role': role,
        'businessName': businessName,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error creating user profile: $e');
      return false;
    }
  }

  /// Get user profile
  static Future<Map<String, dynamic>?> getUserProfile(String userId) async {
    try {
      DocumentSnapshot doc = await _firestore
          .collection('users')
          .doc(userId)
          .get();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      print('Error getting user profile: $e');
      return null;
    }
  }

  /// Update user profile
  static Future<bool> updateUserProfile({
    required String userId,
    Map<String, dynamic>? updates,
  }) async {
    try {
      if (updates != null) {
        updates['updatedAt'] = FieldValue.serverTimestamp();
        await _firestore.collection('users').doc(userId).update(updates);
      }
      return true;
    } catch (e) {
      print('Error updating user profile: $e');
      return false;
    }
  }

  // ============================================
  // CONNECTION METHODS (PHASE 2)
  // ============================================

  /// Create connection request (Owner adds employee)
  static Future<String?> createConnectionRequest({
    required String ownerUid,
    required String ownerName,
    required String ownerBusinessName,
    required String ownerPhoneNumber,
    required String employeePhoneNumber,
  }) async {
    try {
      print('🔥 [createConnectionRequest] Starting...');
      print('   ownerUid: $ownerUid');
      print('   ownerName: $ownerName');
      print('   businessName: $ownerBusinessName');
      print('   employeePhone: $employeePhoneNumber');

      // ══════════════════════════════════════════════════════════════
      // CRITICAL CHECK #1: Employee already connected to ANY owner?
      // ══════════════════════════════════════════════════════════════
      print('   Check 1: Employee already connected?');
      final employeeConnected = await _firestore
          .collection('connections')
          .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
          .where('status', isEqualTo: 'accepted')
          .limit(1)
          .get();

      print('      Result: ${employeeConnected.docs.isNotEmpty}');
      if (employeeConnected.docs.isNotEmpty) {
        // Employee already has an owner!
        print('   ❌ Employee already connected to another owner');
        return 'ALREADY_CONNECTED'; // Special return value
      }

      // ══════════════════════════════════════════════════════════════
      // CRITICAL CHECK #2: Employee has pending invitation from ANY owner?
      // ══════════════════════════════════════════════════════════════
      print('   Check 2: Pending invitations?');
      final pendingInvitations = await _firestore
          .collection('connections')
          .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
          .where('status', isEqualTo: 'pending')
          .get();

      print('      Result: ${pendingInvitations.docs.length} pending');
      if (pendingInvitations.docs.isNotEmpty) {
        // Check if it's from the SAME owner (can resend)
        final existingFromThisOwner = pendingInvitations.docs.firstWhere(
          (doc) => doc.data()['ownerUid'] == ownerUid,
          orElse: () => pendingInvitations.docs.first,
        );

        if (existingFromThisOwner.data()['ownerUid'] == ownerUid) {
          // Same owner resending → Return existing request
          print(
            '   ✅ Returning existing request from same owner: ${existingFromThisOwner.id}',
          );
          return existingFromThisOwner.id;
        } else {
          // Different owner has pending invitation!
          print('   ❌ Employee has pending invitation from another owner');
          return 'PENDING_FROM_OTHER'; // Special return value
        }
      }

      // ══════════════════════════════════════════════════════════════
      // All checks passed → Create new request
      // ══════════════════════════════════════════════════════════════
      print('   Creating new connection document...');
      final docRef = await _firestore.collection('connections').add({
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'ownerBusinessName': ownerBusinessName,
        'ownerPhoneNumber': ownerPhoneNumber,
        'employeePhoneNumber': employeePhoneNumber,
        'employeeUid': null,
        'employeeName': null,
        'status': 'pending',
        'requestedAt': FieldValue.serverTimestamp(),
        'respondedAt': null,
        'note': null,
      });

      print('   ✅ Success! Document ID: ${docRef.id}');
      return docRef.id;
    } catch (e, stackTrace) {
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━');
      print('❌ ERROR in createConnectionRequest:');
      print('   Type: ${e.runtimeType}');
      print('   Message: $e');
      if (e.toString().contains('PERMISSION_DENIED')) {
        print('   🔴 FIRESTORE RULES BLOCKING!');
        print(
          '   → Go to: https://console.firebase.google.com/project/paybirr-e2f5b/firestore/rules',
        );
        print('   → Click "Publish" button to activate new rules');
      }
      print('   Stack trace:');
      print('   ${stackTrace.toString().split('\n').take(5).join('\n   ')}');
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━');
      return null;
    }
  }

  /// Cancel connection request (Owner cancels invitation)
  static Future<bool> cancelConnectionRequest(String requestId) async {
    try {
      await _firestore.collection('connections').doc(requestId).update({
        'status': 'cancelled',
        'respondedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error cancelling connection request: $e');
      return false;
    }
  }

  /// Listen to connection requests for employee (real-time)
  static Stream<List<Map<String, dynamic>>> listenToConnectionRequests(
    String employeePhoneNumber,
  ) {
    return _firestore
        .collection('connections')
        .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
        .where('status', isEqualTo: 'pending')
        .orderBy('requestedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  /// Accept connection (Employee accepts invitation)
  static Future<bool> acceptConnection({
    required String requestId,
    required String employeeUid,
    required String employeeName,
  }) async {
    try {
      print('🔥 [acceptConnection] Starting...');
      print('   requestId: $requestId');
      print('   employeeUid: $employeeUid');
      print('   employeeName: $employeeName');

      // Get the connection request
      final requestDoc = await _firestore
          .collection('connections')
          .doc(requestId)
          .get();

      if (!requestDoc.exists) {
        print('❌ Connection request not found');
        return false;
      }

      final requestData = requestDoc.data() as Map<String, dynamic>;
      final status = requestData['status'] as String;
      print('   Current status: $status');

      // ══════════════════════════════════════════════════════════════
      // CRITICAL CHECK: Status must be 'pending'!
      // ══════════════════════════════════════════════════════════════
      if (status != 'pending') {
        print('❌ Cannot accept: status is $status (not pending)');
        return false; // Owner cancelled or already accepted/rejected
      }

      final ownerUid = requestData['ownerUid'] as String;
      print('   ownerUid: $ownerUid');

      // ══════════════════════════════════════════════════════════════
      // ✅ CRITICAL: Ensure employee document exists before updating
      // ══════════════════════════════════════════════════════════════
      final employeeDoc = await _firestore
          .collection('users')
          .doc(employeeUid)
          .get();

      if (!employeeDoc.exists) {
        print('⚠️ Employee document does not exist, creating it...');
        // Create employee document (should have been created in profile setup, but safety check)
        await _firestore.collection('users').doc(employeeUid).set({
          'fullName': employeeName,
          'phoneNumber': currentUserPhoneNumber ?? '',
          'role': 'employee',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        print('   ✓ Employee document created');
      } else {
        // Check if already connected to another owner
        final employeeData = employeeDoc.data() as Map<String, dynamic>;
        final existingOwnerUid = employeeData['connectedOwnerUid'] as String?;
        print('   Employee existing owner: $existingOwnerUid');

        if (existingOwnerUid != null) {
          print('❌ Employee already connected to another owner');
          return false; // Prevent multiple connections
        }
      }

      print('   Creating batch write...');
      // Start a batch write for atomic updates
      final batch = _firestore.batch();

      // 1. Update connection request
      batch.update(requestDoc.reference, {
        'employeeUid': employeeUid,
        'employeeName': employeeName,
        'status': 'accepted',
        'respondedAt': FieldValue.serverTimestamp(),
      });
      print('   ✓ Batch 1: Update connection');

      // 2. Update owner's document (add employee to connectedEmployees array)
      // THIS WILL FAIL DUE TO FIRESTORE SECURITY RULES! Employee cannot modify owner's doc.
      // We don't use this field anyway, we query connections collection directly.
      print('   ✓ Batch 2: Skipped (Not allowed to edit owner doc)');

      // 3. Update employee's document (set connectedOwnerUid)
      final employeeRef = _firestore.collection('users').doc(employeeUid);
      batch.update(employeeRef, {
        'connectedOwnerUid': ownerUid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      print('   ✓ Batch 3: Update employee');

      // Commit all changes atomically
      print('   Committing batch...');
      await batch.commit();
      print('✅ Connection accepted successfully!');
      return true;
    } catch (e) {
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━');
      print('❌ ERROR in acceptConnection:');
      print('   Type: ${e.runtimeType}');
      print('   Message: $e');
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━');
      return false;
    }
  }

  /// Reject connection (Employee declines invitation)
  static Future<bool> rejectConnection(String requestId) async {
    try {
      final uid = currentUserId;
      if (uid == null) return false;

      await _firestore.collection('connections').doc(requestId).update({
        'status': 'rejected',
        'employeeUid': uid, // Required by Firestore rules
        'respondedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error rejecting connection: $e');
      return false;
    }
  }

  /// Listen to connection status for owner (real-time)
  static Stream<List<Map<String, dynamic>>> listenToOwnerConnections(
    String ownerUid,
  ) {
    return _firestore
        .collection('connections')
        .where('ownerUid', isEqualTo: ownerUid)
        .orderBy('requestedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  /// Get employee's connected owner info
  static Future<Map<String, dynamic>?> getConnectedOwnerInfo(
    String employeeUid,
  ) async {
    try {
      // Get employee document
      final employeeDoc = await _firestore
          .collection('users')
          .doc(employeeUid)
          .get();

      if (!employeeDoc.exists) return null;

      final employeeData = employeeDoc.data() as Map<String, dynamic>;
      final ownerUid = employeeData['connectedOwnerUid'] as String?;

      if (ownerUid == null) return null;

      // Get owner document
      final ownerDoc = await _firestore.collection('users').doc(ownerUid).get();

      if (!ownerDoc.exists) return null;

      final ownerData = ownerDoc.data() as Map<String, dynamic>;
      // ✅ IMPORTANT: Include UID in returned data!
      ownerData['uid'] = ownerUid;

      return ownerData;
    } catch (e) {
      print('Error getting connected owner info: $e');
      return null;
    }
  }
}
