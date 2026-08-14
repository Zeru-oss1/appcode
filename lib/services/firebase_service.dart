import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Firebase Service - የFirebase operations ሁሉ እዚህ ይገኛሉ
class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  static User? get currentUser => _auth.currentUser;
  static String? get currentUserId => _auth.currentUser?.uid;

  // ============================================
  // AUTHENTICATION METHODS
  // ============================================

  /// Send OTP to phone number
  static Future<void> sendOTP({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String error) onError,
  }) async {
    try {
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
      PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      return await _auth.signInWithCredential(credential);
    } catch (e) {
      print('Error verifying OTP: $e');
      return null;
    }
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
    required String role, // 'owner' or 'employee'
    String? businessName,
    String? profileImageUrl,
  }) async {
    try {
      await _firestore.collection('users').doc(userId).set({
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'role': role,
        'businessName': businessName,
        'profileImageUrl': profileImageUrl,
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
      DocumentSnapshot doc =
          await _firestore.collection('users').doc(userId).get();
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
  // BUSINESS METHODS (FOR OWNERS)
  // ============================================

  /// Create business
  static Future<String?> createBusiness({
    required String ownerId,
    required String businessName,
    String? businessType,
    String? logoUrl,
  }) async {
    try {
      DocumentReference docRef = await _firestore.collection('businesses').add({
        'ownerId': ownerId,
        'businessName': businessName,
        'businessType': businessType,
        'logoUrl': logoUrl,
        'employees': [],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (e) {
      print('Error creating business: $e');
      return null;
    }
  }

  /// Get business by owner ID
  static Future<Map<String, dynamic>?> getBusinessByOwnerId(
      String ownerId) async {
    try {
      QuerySnapshot querySnapshot = await _firestore
          .collection('businesses')
          .where('ownerId', isEqualTo: ownerId)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        return {
          'id': querySnapshot.docs.first.id,
          ...querySnapshot.docs.first.data() as Map<String, dynamic>
        };
      }
      return null;
    } catch (e) {
      print('Error getting business: $e');
      return null;
    }
  }

  /// Update business
  static Future<bool> updateBusiness({
    required String businessId,
    required Map<String, dynamic> updates,
  }) async {
    try {
      updates['updatedAt'] = FieldValue.serverTimestamp();
      await _firestore.collection('businesses').doc(businessId).update(updates);
      return true;
    } catch (e) {
      print('Error updating business: $e');
      return false;
    }
  }

  // ============================================
  // EMPLOYEE METHODS
  // ============================================

  /// Add employee
  static Future<String?> addEmployee({
    required String businessOwnerId,
    required String businessId,
    required String employeeId,
    required String employeeName,
    required String employeePhone,
  }) async {
    try {
      // Add to employees collection
      DocumentReference docRef = await _firestore.collection('employees').add({
        'businessOwnerId': businessOwnerId,
        'businessId': businessId,
        'employeeId': employeeId,
        'employeeName': employeeName,
        'employeePhone': employeePhone,
        'status': 'active',
        'joinedAt': FieldValue.serverTimestamp(),
      });

      // Update business employees list
      await _firestore.collection('businesses').doc(businessId).update({
        'employees': FieldValue.arrayUnion([employeeId]),
      });

      return docRef.id;
    } catch (e) {
      print('Error adding employee: $e');
      return null;
    }
  }

  /// Get employees for a business
  static Stream<QuerySnapshot> getEmployees(String businessId) {
    return _firestore
        .collection('employees')
        .where('businessId', isEqualTo: businessId)
        .where('status', isEqualTo: 'active')
        .snapshots();
  }

  /// Remove employee
  static Future<bool> removeEmployee({
    required String employeeDocId,
    required String businessId,
    required String employeeId,
  }) async {
    try {
      // Update employee status
      await _firestore.collection('employees').doc(employeeDocId).update({
        'status': 'removed',
        'removedAt': FieldValue.serverTimestamp(),
      });

      // Remove from business employees list
      await _firestore.collection('businesses').doc(businessId).update({
        'employees': FieldValue.arrayRemove([employeeId]),
      });

      return true;
    } catch (e) {
      print('Error removing employee: $e');
      return false;
    }
  }

  // ============================================
  // TRANSACTION METHODS
  // ============================================

  /// Create transaction
  static Future<String?> createTransaction({
    required String employeeId,
    required String businessOwnerId,
    required String businessId,
    required double amount,
    required String paymentMethod,
    String? employeeName,
    String? notes,
  }) async {
    try {
      DocumentReference docRef =
          await _firestore.collection('transactions').add({
        'employeeId': employeeId,
        'businessOwnerId': businessOwnerId,
        'businessId': businessId,
        'employeeName': employeeName,
        'amount': amount,
        'paymentMethod': paymentMethod,
        'notes': notes,
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (e) {
      print('Error creating transaction: $e');
      return null;
    }
  }

  /// Get transactions for employee
  static Stream<QuerySnapshot> getEmployeeTransactions(String employeeId) {
    return _firestore
        .collection('transactions')
        .where('employeeId', isEqualTo: employeeId)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  /// Get transactions for business owner
  static Stream<QuerySnapshot> getOwnerTransactions(String ownerId) {
    return _firestore
        .collection('transactions')
        .where('businessOwnerId', isEqualTo: ownerId)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  /// Get today's transactions for owner
  static Stream<QuerySnapshot> getTodayTransactions(String ownerId) {
    DateTime now = DateTime.now();
    DateTime startOfDay = DateTime(now.year, now.month, now.day);

    return _firestore
        .collection('transactions')
        .where('businessOwnerId', isEqualTo: ownerId)
        .where('timestamp', isGreaterThanOrEqualTo: startOfDay)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  /// Update transaction status
  static Future<bool> updateTransactionStatus({
    required String transactionId,
    required String status, // 'approved', 'rejected', 'completed'
  }) async {
    try {
      await _firestore.collection('transactions').doc(transactionId).update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error updating transaction status: $e');
      return false;
    }
  }

  // ============================================
  // PAYMENT SOURCES METHODS
  // ============================================

  /// Add payment source
  static Future<String?> addPaymentSource({
    required String businessOwnerId,
    required String bankName,
    required String accountNumber,
    required String accountHolderName,
    bool isDefault = false,
  }) async {
    try {
      DocumentReference docRef =
          await _firestore.collection('paymentSources').add({
        'businessOwnerId': businessOwnerId,
        'bankName': bankName,
        'accountNumber': accountNumber,
        'accountHolderName': accountHolderName,
        'isDefault': isDefault,
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (e) {
      print('Error adding payment source: $e');
      return null;
    }
  }

  /// Get payment sources
  static Stream<QuerySnapshot> getPaymentSources(String businessOwnerId) {
    return _firestore
        .collection('paymentSources')
        .where('businessOwnerId', isEqualTo: businessOwnerId)
        .where('isActive', isEqualTo: true)
        .snapshots();
  }

  /// Delete payment source
  static Future<bool> deletePaymentSource(String sourceId) async {
    try {
      await _firestore.collection('paymentSources').doc(sourceId).update({
        'isActive': false,
        'deletedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error deleting payment source: $e');
      return false;
    }
  }

  // ============================================
  // NOTIFICATIONS METHODS
  // ============================================

  /// Create notification
  static Future<String?> createNotification({
    required String userId,
    required String title,
    required String message,
    String? type,
    Map<String, dynamic>? data,
  }) async {
    try {
      DocumentReference docRef =
          await _firestore.collection('notifications').add({
        'userId': userId,
        'title': title,
        'message': message,
        'type': type,
        'data': data,
        'isRead': false,
        'timestamp': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (e) {
      print('Error creating notification: $e');
      return null;
    }
  }

  /// Get notifications for user
  static Stream<QuerySnapshot> getNotifications(String userId) {
    return _firestore
        .collection('notifications')
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots();
  }

  /// Mark notification as read
  static Future<bool> markNotificationAsRead(String notificationId) async {
    try {
      await _firestore
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': true});
      return true;
    } catch (e) {
      print('Error marking notification as read: $e');
      return false;
    }
  }

  /// Get unread notification count
  static Stream<QuerySnapshot> getUnreadNotificationsCount(String userId) {
    return _firestore
        .collection('notifications')
        .where('userId', isEqualTo: userId)
        .where('isRead', isEqualTo: false)
        .snapshots();
  }

  // ============================================
  // CONNECTION REQUEST METHODS
  // ============================================

  /// Create connection request
  static Future<String?> createConnectionRequest({
    required String employeeId,
    required String businessCode,
  }) async {
    try {
      // First find business by code
      QuerySnapshot businessQuery = await _firestore
          .collection('businesses')
          .where('businessCode', isEqualTo: businessCode)
          .limit(1)
          .get();

      if (businessQuery.docs.isEmpty) {
        return null; // Business not found
      }

      String businessId = businessQuery.docs.first.id;
      String businessOwnerId =
          businessQuery.docs.first.get('ownerId') as String;

      // Create connection request
      DocumentReference docRef =
          await _firestore.collection('connectionRequests').add({
        'employeeId': employeeId,
        'businessId': businessId,
        'businessOwnerId': businessOwnerId,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      return docRef.id;
    } catch (e) {
      print('Error creating connection request: $e');
      return null;
    }
  }

  /// Get connection requests for business owner
  static Stream<QuerySnapshot> getConnectionRequests(String businessOwnerId) {
    return _firestore
        .collection('connectionRequests')
        .where('businessOwnerId', isEqualTo: businessOwnerId)
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  /// Update connection request status
  static Future<bool> updateConnectionRequestStatus({
    required String requestId,
    required String status, // 'approved' or 'rejected'
  }) async {
    try {
      await _firestore
          .collection('connectionRequests')
          .doc(requestId)
          .update({
        'status': status,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      print('Error updating connection request: $e');
      return false;
    }
  }
}
