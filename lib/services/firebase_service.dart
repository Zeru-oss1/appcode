import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart'; // For MethodChannel
import 'package:shared_preferences/shared_preferences.dart';

import '../models/entitlements.dart';
import 'app_session.dart'; // ✅ Import AppSession for phone retrieval

/// Firebase Service - የFirebase operations ሁሉ እዚህ ይገኛሉ
/// ይህ አዲስ file ነው - ምንም አያበላሽም
class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // R4: read caps for `connections` lists (Spark quota is shared by all
  // shops). Live rows (pending + accepted) never exceed the largest plan's
  // employee count; double it so a duplicate/legacy row cannot hide a real one.
  static int get activeConnectionListLimit =>
      Entitlements.premium().maxEmployees * 2;
  static const int connectionHistoryLimit = 10;
  // Owner 2026-11-06: an employee sees at most 3 open invitations; the same
  // 3 is enforced per phone by firestore.rules (inviteSlots 1..3).
  static const int maxOpenInvitations = 3;
  static const int invitationListLimit = maxOpenInvitations;
  static const Duration _connectionTimeout = Duration(seconds: 8);

  /// [createConnectionRequest] results besides an invitation id / null.
  /// O108: weak / missing network. A retry is safe: a write that landed
  /// meanwhile is found by check #2.
  static const String inviteNetworkError = 'NETWORK';
  static const String inviteSelfConnected = 'ALREADY_CONNECTED_SELF';
  static const String inviteOtherConnected = 'ALREADY_CONNECTED';
  static const String inviteTooMany = 'TOO_MANY_INVITES';
  static const String inviteLookupLimit = 'LOOKUP_LIMIT';
  // Owner 2026-11-06: the number belongs to a shop owner. The owner who typed
  // it gets a neutral coded message (E2), never "this is an owner".
  static const String inviteNotEligible = 'NOT_ELIGIBLE';
  // The server refused the check for a reason other than the limit; the
  // owner sees [inviteCheckCode] so a phone test can name the cause.
  static const String inviteCheckFailed = 'CHECK_FAILED';

  // Same numbers as the lookupCounters rules (5 numbers / 60 minutes).
  static const int _maxLookupsPerWindow = 5;
  static const Duration _lookupWindow = Duration(minutes: 60);

  /// Set with [inviteLookupLimit]: minutes until a new number can be checked;
  /// null = the phone clock disagrees with the server, so no number is shown.
  static int? lookupWaitMinutes;

  // The whole invite check ends within this (each step still ≤ 8 s): before,
  // 8 s per step could add up to about a minute of spinning on 2G.
  static const Duration _inviteBudget = Duration(seconds: 25);
  static Stopwatch? _inviteClock;

  /// Time limit for one step of the invite check (monotonic, not the phone
  /// clock). Budget used up → TimeoutException → "check your network".
  static Duration get _step {
    final clock = _inviteClock;
    if (clock == null) return _connectionTimeout;
    final left = _inviteBudget - clock.elapsed;
    if (left <= Duration.zero) throw TimeoutException('invite budget');
    return left < _connectionTimeout ? left : _connectionTimeout;
  }

  /// R4: what a refused count means, from the owner's own counter. The cause
  /// never uses the phone clock: the server already refused a new window, so
  /// a full counter means its window is still running on the server. Only
  /// the minutes use the phone clock, and a clock that disagrees gives null.
  static ({bool limit, int? waitMinutes}) lookupLimitState({
    required int count,
    required DateTime? windowStart,
    required DateTime now,
  }) {
    if (count < _maxLookupsPerWindow) return (limit: false, waitMinutes: null);
    if (windowStart == null) return (limit: true, waitMinutes: null);
    final left = windowStart.add(_lookupWindow).difference(now);
    if (left.isNegative || left > _lookupWindow) {
      return (limit: true, waitMinutes: null);
    }
    final minutes = (left.inSeconds + 59) ~/ 60; // round up
    return (limit: true, waitMinutes: minutes < 1 ? 1 : minutes);
  }

  /// Code for a refused count that is not the limit. A known cause wins:
  /// L2 = this account is an employee on the server (an employee cannot be
  /// an owner) · L1 = counter unreadable (rules older than this app) ·
  /// L4 = owner, cause unknown · L5 = no / unknown profile role.
  static String lookupRefusalCode(
    String? serverRole, {
    bool counterReadable = true,
  }) {
    if (serverRole == 'employee') return 'L2';
    if (!counterReadable) return 'L1';
    return serverRole == 'owner' ? 'L4' : 'L5';
  }

  /// Set with [inviteCheckFailed]: see [lookupRefusalCode]; L3 = the count
  /// was lost (another device or the window ended).
  static String inviteCheckCode = '';

  // Last number counted in lookupCounters (memory only, per account):
  // re-checking the same number does not spend another of the owner's lookups.
  static String? _lastCountedPhone;

  // Get current user
  static User? get currentUser => _auth.currentUser;
  static String? get currentUserId => _auth.currentUser?.uid;

  // ============================================
  // AUTHENTICATION METHODS
  // ============================================

  /// Send OTP to phone number
  ///
  /// PRODUCTION: Always uses real Firebase Phone Authentication.
  /// For testing without consuming real SMS quota, configure a
  /// "Phone numbers for testing" entry in the Firebase Console
  /// (Authentication -> Sign-in method -> Phone). Firebase will
  /// intercept that exact number/code server-side and still return
  /// a REAL, stable, deterministic UID through this same code path -
  /// no app-side test/anonymous-auth branching is needed or used.
  static Future<void> sendOTP({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String error) onError,
  }) async {
    try {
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
  ///
  /// PRODUCTION: Always performs a real Firebase Phone Auth credential
  /// exchange. This returns the SAME, stable Firebase UID for the same
  /// phone number every time (server-side, device-independent) - so
  /// Clear App Data / new device recovery can always find the existing
  /// `users/{uid}` profile. No anonymous-auth fallback is used here.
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
      rethrow; // Re-throw to show error to user
    }
  }

  /// Get current user's phone number
  static String? get currentUserPhoneNumber {
    final user = currentUser;
    if (user == null) return null;
    return user.phoneNumber;
  }

  /// Read-Through Cache for Owner Phone (Rule 24: Firebase Cost Control)
  ///
  /// Resilient phone retrieval with fallback hierarchy:
  /// Step A: currentUserPhoneNumber (test mode cache or Firebase Auth)
  /// Step B: AppSession.phoneNumber (in-memory cache)
  /// Step C: Firestore users doc (single read, then cache)
  ///
  /// Complies with Phase 1.4.10 (Decoupled Identity): ownerPhone is display-only
  static Future<String?> getOwnerPhone(String ownerUid) async {
    print('📞 [getOwnerPhone] Starting read-through cache');

    // Step A: Try Firebase currentUserPhoneNumber
    final fbPhone = currentUserPhoneNumber;
    if (fbPhone != null && fbPhone.isNotEmpty) {
      print('   ✅ Step A: Found in currentUserPhoneNumber');
      return fbPhone;
    }
    print('   ⚠️ Step A: currentUserPhoneNumber empty');

    // Step B: Try AppSession (in-memory cache)
    final sessionPhone = _getPhoneFromSession();
    if (sessionPhone != null && sessionPhone.isNotEmpty) {
      print('   ✅ Step B: Found in AppSession');
      return sessionPhone;
    }
    print('   ⚠️ Step B: AppSession.phoneNumber empty');

    // Step C: Fallback to Firestore users doc (SINGLE READ)
    print('   🌐 Step C: Reading from Firestore users doc...');
    try {
      final userDoc = await getUserProfile(ownerUid);
      final firestorePhone = userDoc?['phoneNumber'] as String?;

      if (firestorePhone != null && firestorePhone.isNotEmpty) {
        print('   ✅ Step C: Found in Firestore');

        // CACHE IMMEDIATELY to avoid future Firestore reads
        AppSession.phoneNumber = firestorePhone;
        await AppSession.save();
        print('   💾 Cached to AppSession for future use');

        return firestorePhone;
      } else {
        print('   ⚠️ Step C: Firestore phone is null/empty');
        return null;
      }
    } catch (e) {
      print('   ❌ Step C: Firestore read failed: ${e.runtimeType}');
      return null;
    }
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

  /// Create user profile.
  ///
  /// RESUME-SAFE (no duplicates): the document id is always the Firebase
  /// Auth UID, so a user can never end up with two profile documents. If
  /// the document already exists (user abandoned onboarding half-way and
  /// came back, or re-ran profile setup after a back-press), the existing
  /// document is UPDATED in place instead of being overwritten:
  ///   * `createdAt` and `phoneNumber` are preserved — `firestore.rules`
  ///     rejects an update that changes either of them.
  ///   * `role` is only written while it is still `pending`, so a finished
  ///     owner/employee is never demoted back to `pending`.
  ///   * `businessName` is only written when a value is actually supplied,
  ///     so an existing business name is never nulled out.
  static Future<bool> createUserProfile({
    required String userId,
    required String fullName,
    required String phoneNumber,
    required String role,
    String? businessName,
  }) async {
    try {
      final docRef = _firestore.collection('users').doc(userId);
      final existing = await docRef.get();

      if (existing.exists) {
        final data = existing.data() ?? const <String, dynamic>{};
        final existingRole = (data['role'] as String?) ?? '';

        final updates = <String, dynamic>{
          'fullName': fullName,
          'isActive': true,
          'updatedAt': FieldValue.serverTimestamp(),
        };

        if (existingRole.isEmpty || existingRole == 'pending') {
          updates['role'] = role;
        }
        if (businessName != null && businessName.isNotEmpty) {
          updates['businessName'] = businessName;
        }

        await docRef.update(updates);
        print('✅ Existing user profile updated (resumed onboarding)');
        return true;
      }

      await docRef.set({
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'role': role,
        'businessName': businessName,
        'isActive': true,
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

  /// Get user profile, FAILING CLOSED on error (Rule 2).
  ///
  /// [getUserProfile] swallows every Firestore error and returns `null`,
  /// which is indistinguishable from "this user has no profile". That is
  /// fine for callers that only want a best-effort cache refresh, but it is
  /// dangerous on the login path: a transient network/permission error
  /// would silently classify a RETURNING user as a brand-new one and send
  /// them into profile setup.
  ///
  /// This variant returns `null` ONLY when the document genuinely does not
  /// exist, and RETHROWS on any error so the caller can show a retry
  /// instead of guessing.
  static Future<Map<String, dynamic>?> getUserProfileStrict(
    String userId,
  ) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    if (!doc.exists) return null;
    return doc.data() as Map<String, dynamic>?;
  }

  /// Whether a Firestore profile represents a COMPLETED registration.
  ///
  /// A profile document is created by ProfileSetupScreen with
  /// `role: 'pending'`, so "the document exists" does NOT mean the user
  /// finished onboarding. Registration counts as passed only once the
  /// user's name is stored — that is the step that also creates the local
  /// PIN and the Firestore PIN verifier. Anything less is treated as an
  /// INCOMPLETE profile and resumed (never duplicated, never treated as a
  /// finished account).
  static bool isProfileComplete(Map<String, dynamic>? profile) {
    if (profile == null || profile.isEmpty) return false;
    final fullName = (profile['fullName'] as String?)?.trim() ?? '';
    return fullName.isNotEmpty;
  }

  /// ═══════════════════════════════════════════════════════════════
  /// SECURITY: Server-Side Validation (CRITICAL - Rule 2: Fail Closed)
  /// ═══════════════════════════════════════════════════════════════

  /// Validate user is still active and authorized
  /// Returns: {isValid: bool, reason: string?, profile: Map?}
  static Future<Map<String, dynamic>> validateUserStatus(String userId) async {
    try {
      // STEP 1: Check if user document exists
      final userDoc = await _firestore.collection('users').doc(userId).get();

      if (!userDoc.exists) {
        return {'isValid': false, 'reason': 'USER_DELETED', 'profile': null};
      }

      final userData = userDoc.data()!;

      // STEP 2: Check if user is active (not blocked/deleted)
      final isActive =
          userData['isActive'] ?? true; // Default true for backwards compat
      if (!isActive) {
        return {
          'isValid': false,
          'reason': 'USER_DEACTIVATED',
          'profile': null,
        };
      }

      // STEP 3: For employees, verify business still exists and they're still connected
      if (userData['role'] == 'employee') {
        final businessId = userData['businessId'] as String?;

        if (businessId == null || businessId.isEmpty) {
          return {
            'isValid': false,
            'reason': 'NO_BUSINESS_CONNECTION',
            'profile': userData,
          };
        }

        // Check if business still exists
        final businessDoc = await _firestore
            .collection('businesses')
            .doc(businessId)
            .get();

        if (!businessDoc.exists) {
          return {
            'isValid': false,
            'reason': 'BUSINESS_DELETED',
            'profile': userData,
          };
        }

        // Check if employee is still in business's employee list
        final businessData = businessDoc.data()!;
        final employees = (businessData['employees'] as List<dynamic>?) ?? [];
        final isStillEmployee = employees.any((emp) => emp['userId'] == userId);

        if (!isStillEmployee) {
          return {
            'isValid': false,
            'reason': 'EMPLOYEE_REMOVED',
            'profile': userData,
          };
        }
      }

      // STEP 4: For owners, verify business still exists
      if (userData['role'] == 'owner') {
        final businessId = userData['businessId'] as String?;

        if (businessId != null && businessId.isNotEmpty) {
          final businessDoc = await _firestore
              .collection('businesses')
              .doc(businessId)
              .get();

          if (!businessDoc.exists) {
            return {
              'isValid': false,
              'reason': 'BUSINESS_DELETED',
              'profile': userData,
            };
          }
        }
      }

      // ✅ All checks passed
      return {'isValid': true, 'reason': null, 'profile': userData};
    } catch (e) {
      print('❌ [SECURITY] validateUserStatus error: $e');

      // FAIL CLOSED: On network errors, return invalid
      return {'isValid': false, 'reason': 'NETWORK_ERROR', 'profile': null};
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
  // BUSINESS METHODS (DIRECTIVE 1: DECOUPLED BusinessId)
  // ============================================

  // ============================================
  // BUSINESS METHODS (OFFLINE-FIRST Architecture)
  // ============================================

  /// Create owner business document - STRICTLY ONLINE-GATED (Rule 26: Don't Overengineer V1)
  ///
  /// SIMPLIFIED Architecture (Server Authority):
  /// 1. Generate client-side businessId (Firestore auto-ID, 20 chars)
  /// 2. Write to Firestore and WAIT FOR SERVER CONFIRMATION
  /// 3. ONLY after server success: Save to EncryptedSharedPreferences
  /// 4. ONLY after local save: Arm the native SyncQueue
  ///
  /// V1 Schema (Flat):
  /// - businessId: Firestore auto-ID (20 alphanumeric)
  /// - ownerId: Current owner's auth.uid
  /// - No ownerUidHistory, no branchCount, no rollback logic
  ///
  /// Returns: businessId ONLY after server confirmation (BLOCKS on network)
  static Future<String> createOwnerBusiness({
    required String ownerUid,
    required String businessName,
    required String ownerPhoneNumber,
  }) async {
    try {
      // Registration can be reached from employee setup or either onboarding
      // action. Reuse an existing business so retries never create duplicates.
      // O69: server only. A cache fallback (offline / fresh install) would
      // return empty and create a second business for the same owner.
      final existingBusinesses = await _firestore
          .collection('businesses')
          .where('ownerId', isEqualTo: ownerUid)
          .limit(1)
          .get(const GetOptions(source: Source.server));

      if (existingBusinesses.docs.isNotEmpty) {
        final existingBusinessId = existingBusinesses.docs.first.id;
        final ownerPointer = _firestore.collection('owners').doc(ownerUid);
        final ownerPointerSnapshot = await ownerPointer.get();

        // Recover the pointer if an earlier registration was interrupted
        // after the business document was confirmed.
        if (!ownerPointerSnapshot.exists) {
          await ownerPointer.set({
            'businessId': existingBusinessId,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }

        // Keep native payment processing in sync when the app recovers an
        // existing business instead of creating a new one.
        const platform = MethodChannel(
          'com.example.paybirr/notification_listener',
        );
        await platform.invokeMethod('setBusinessId', {
          'businessId': existingBusinessId,
        });

        print('   ✅ Reusing existing business: $existingBusinessId');
        return existingBusinessId;
      }

      print('🏢 [ONLINE-GATED] Creating business document...');

      // Step 1: Generate client-side businessId (standard Firestore 20-char ID)
      final businessRef = _firestore.collection('businesses').doc();
      final businessId = businessRef.id; // 20 alphanumeric characters
      print('   📝 Generated businessId: $businessId');

      // Step 2: V1 FLAT SCHEMA - no ownerUidHistory, no branchCount
      final businessData = {
        'businessId': businessId,
        'ownerId': ownerUid,
        'ownerPhoneNumber': ownerPhoneNumber,
        'businessName': businessName,
        'isPremium': false,
        'todayEventCount': 0,
        'todayEventDate': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Step 3: Write to Firestore and WAIT FOR SERVER CONFIRMATION
      print('   ⏳ Writing to Firestore (BLOCKING until server confirms)...');
      await businessRef.set(businessData);

      // Step 4: Verify server write (not from cache)
      final snapshot = await businessRef.get();
      if (snapshot.metadata.isFromCache) {
        throw Exception(
          'Server confirmation failed - write may be cached/offline',
        );
      }
      print('   ✅ Server confirmed business document created');

      // Step 5: Write pointer document (owners/{ownerUid} → businessId)
      final pointerRef = _firestore.collection('owners').doc(ownerUid);
      await pointerRef.set({
        'businessId': businessId,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      print('   📍 Pointer document confirmed: owners/$ownerUid → $businessId');

      // Step 6: Update user profile (non-critical, best-effort)
      try {
        await _firestore.collection('users').doc(ownerUid).update({
          'primaryBusinessId': businessId,
          'businessName': businessName,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        print('   ⚠️ User profile update failed (non-critical): $e');
      }

      // Step 7: ONLY NOW save to EncryptedSharedPreferences + arm SyncQueue
      print('   💾 Saving to local storage + arming SyncQueue...');
      const platform = MethodChannel(
        'com.example.paybirr/notification_listener',
      );
      await platform.invokeMethod('setBusinessId', {'businessId': businessId});
      print('   ✅ Local storage saved + FirestoreSyncWorker scheduled');

      print('   🎉 Business creation complete (ONLINE-GATED)');
      return businessId;
    } catch (e) {
      print('   ❌ Error creating business: $e');
      rethrow;
    }
  }

  /// O69: this owner's business id from the server, read-only — never
  /// creates a business and never touches native capture. Null when not
  /// found or on any failure (offline, timeout); the caller fails closed.
  static Future<String?> findOwnerBusinessIdOnServer(String ownerUid) async {
    if (ownerUid.trim().isEmpty) return null;
    try {
      final snapshot = await _firestore
          .collection('businesses')
          .where('ownerId', isEqualTo: ownerUid.trim())
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      return snapshot.docs.isEmpty ? null : snapshot.docs.first.id;
    } catch (e) {
      print('❌ [findOwnerBusinessIdOnServer] failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Get user's businessId - DETERMINISTIC STATE (Rule 2: Fail Closed)
  ///
  /// Step 1: Read from EncryptedSharedPreferences (instant, zero network)
  /// Step 2: If empty, query Firestore: where('ownerId', isEqualTo: ownerUid).limit(1)
  /// Step 3: If offline and no local data, throw NETWORK_REQUIRED_FOR_RECOVERY
  ///
  /// Returns: businessId or null (NEVER generates temporary IDs)
  static Future<String?> getUserBusinessId(String ownerUid) async {
    try {
      // Step 1: LOCAL-FIRST (via MethodChannel)
      try {
        const platform = MethodChannel('com.example.paybirr/encrypted_prefs');
        final localBusinessId = await platform.invokeMethod<String>(
          'getPersistentBusinessId',
        );

        if (localBusinessId != null && localBusinessId.isNotEmpty) {
          print(
            '✅ [LOCAL-FIRST] businessId from EncryptedPrefs: $localBusinessId',
          );
          return localBusinessId;
        }
      } catch (e) {
        print('⚠️ EncryptedPrefs read failed: $e');
      }

      // Step 2: Simple deterministic Firestore query (NO pointer recovery)
      // Since creation is ONLINE-GATED, any business in Firestore is valid
      print('   [QUERY] Querying Firestore: where(ownerId == $ownerUid)...');
      try {
        final querySnapshot = await _firestore
            .collection('businesses')
            .where('ownerId', isEqualTo: ownerUid)
            .limit(1)
            .get();

        if (querySnapshot.docs.isNotEmpty) {
          final businessId = querySnapshot.docs.first.id;
          print('   [SUCCESS] Found businessId from Firestore: $businessId');

          // Save to local storage for next time
          try {
            const platform = MethodChannel(
              'com.example.paybirr/notification_listener',
            );
            await platform.invokeMethod('setBusinessId', {
              'businessId': businessId,
            });
            print('   [SAVED] To EncryptedPrefs + armed SyncQueue');
          } catch (e) {
            print('   [WARNING] Failed to save locally: $e');
          }

          return businessId;
        } else {
          print('   [INFO] No business found for owner (first-time user)');
          return null;
        }
      } on FirebaseException catch (e) {
        if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
          // Step 3: Network unavailable - BLOCK (Rule 2: Fail Closed)
          print('   [ERROR] Network unavailable - cannot recover businessId');
          throw Exception('NETWORK_REQUIRED_FOR_RECOVERY');
        }
        rethrow;
      }
    } catch (e) {
      print('❌ Error getting businessId: $e');
      rethrow;
    }
  }

  /// Check if business document exists (DEPRECATED - use getUserBusinessId)
  @Deprecated('Use getUserBusinessId instead for better offline support')
  static Future<bool> businessExists(String ownerUid) async {
    try {
      final doc = await _firestore.collection('businesses').doc(ownerUid).get();
      return doc.exists;
    } catch (e) {
      print('Error checking business existence: $e');
      return false;
    }
  }

  /// NEW: Check if specific businessId document exists (for retry window)
  /// Used by Kotlin SyncQueue to confirm genuine rejection vs ordering race
  ///
  /// Returns:
  /// - true: Document exists (not an orphan)
  /// - false: Document doesn't exist OR network error (safe default)
  static Future<bool> businessIdExists(String businessId) async {
    try {
      final doc = await _firestore
          .collection('businesses')
          .doc(businessId)
          .get();
      final exists = doc.exists;
      print('📍 businessIdExists($businessId): $exists');
      return exists;
    } catch (e) {
      print('⚠️ Error checking businessId existence: $e (defaulting to false)');
      return false; // Safe default: treat as orphan on error
    }
  }

  /// Get business document
  static Future<Map<String, dynamic>?> getBusiness(String businessId) async {
    try {
      DocumentSnapshot doc = await _firestore
          .collection('businesses')
          .doc(businessId)
          .get();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>?;
      }
      return null;
    } catch (e) {
      print('Error getting business: $e');
      return null;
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
    _inviteClock = Stopwatch()..start();
    try {
      // R4: no phone numbers or names in logs.
      print('🔥 [createConnectionRequest] Starting...');

      // ════════════════════════════════════════════════════
      // CRITICAL CHECK #0: Owner cannot connect to their own phone number
      // ════════════════════════════════════════════════════
      // Server-side guard (defense in depth) — the UI already blocks this,
      // but this keeps the invariant true even if called from elsewhere.
      if (employeePhoneNumber == ownerPhoneNumber) {
        print('   ❌ Owner attempted to connect to their own phone number');
        return 'SELF_CONNECTION';
      }

      // O52: an invitation without the shop id would leave the employee
      // unable to send payment requests, so fail before any write.
      final ownerBusinessId = AppSession.businessId.trim();
      if (ownerBusinessId.isEmpty) {
        print('   ❌ No businessId in session - invitation not created');
        return null;
      }

      // R4: firestore.rules let an owner read only his own invitations, so
      // both checks are scoped to this owner. Another shop's employee is
      // refused when he tries to accept (rules + acceptConnection).
      // Server only: a stale cache must not decide "no invitation yet".
      // ══════════════════════════════════════════════════════════════
      // CHECK #1: Employee already connected to THIS owner?
      // (own data, so it costs no lookup)
      // ══════════════════════════════════════════════════════════════
      print('   Check 1: Employee already connected?');
      final employeeConnected = await _firestore
          .collection('connections')
          .where('ownerUid', isEqualTo: ownerUid)
          .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
          .where('status', isEqualTo: 'accepted')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(_step);

      print('      Result: ${employeeConnected.docs.isNotEmpty}');
      if (employeeConnected.docs.isNotEmpty) {
        print('   ❌ Employee already connected to this owner');
        return inviteSelfConnected;
      }

      // ══════════════════════════════════════════════════════════════
      // CHECK #2: employed by another shop? One read of the phone's entry
      // (no other shop's invitation is read). Checked before re-sending an
      // own pending invitation: the phone may have joined another shop since.
      // Another owner's PENDING
      // invitation does not block: the employee declines the ones he does
      // not want and accepts one.
      // ══════════════════════════════════════════════════════════════
      print('   Check 2: Employed elsewhere?');
      switch (await _lookupEmployeePhone(ownerUid, employeePhoneNumber)) {
        case _PhoneLookup.limit:
          print('   ❌ Lookup limit reached');
          return inviteLookupLimit;
        case _PhoneLookup.self:
          return inviteSelfConnected;
        case _PhoneLookup.other:
          print('   ❌ Employee works for another owner');
          return inviteOtherConnected;
        case _PhoneLookup.notEligible:
          print('   ❌ Number cannot be an employee');
          return inviteNotEligible;
        case _PhoneLookup.checkFailed:
          print('   ❌ Lookup refused (code $inviteCheckCode)');
          return inviteCheckFailed;
        case _PhoneLookup.free:
          break;
      }

      // ══════════════════════════════════════════════════════════════
      // CHECK #3: Pending invitation from THIS owner? → resend = same doc
      // NOTE: We only check 'pending' status - cancelled/rejected are inactive
      // ══════════════════════════════════════════════════════════════
      print('   Check 3: Pending invitations?');
      final pendingInvitations = await _firestore
          .collection('connections')
          .where('ownerUid', isEqualTo: ownerUid)
          .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
          .where('status', isEqualTo: 'pending')
          .limit(5)
          .get(const GetOptions(source: Source.server))
          .timeout(_step);

      print('      Result: ${pendingInvitations.docs.length} pending');
      if (pendingInvitations.docs.isNotEmpty) {
        print('   ✅ Returning existing pending request');
        return pendingInvitations.docs.first.id;
      }

      // O56: a cancelled invitation is never revived. firestore.rules lets
      // the owner move it only pending → cancelled (terminal), so re-inviting
      // after a cancel always creates a fresh invitation below.

      // ══════════════════════════════════════════════════════════════
      // All checks passed → Create new request
      // ══════════════════════════════════════════════════════════════
      print('   Creating new connection document...');

      // ✅ PHASE 1.4.10: Decoupled Identity Architecture
      // Primary Key: ownerUid (Firebase Auth UID)
      // Display Attributes: ownerPhoneNumber, ownerName (non-authoritative)
      // Association Key: ownerUid → businessId (via businesses collection)
      // O108: bounded; a timeout does not cancel the queued write, so a
      // retry finds a landed invitation through check #2.
      // Owner 2026-11-06: the invitation claims one of the phone's 3 open-
      // invitation slots in the same batch; rules refuse a slot that is in use.
      final newRef = _firestore.collection('connections').doc();
      var created = false;
      for (var slot = 1; slot <= maxOpenInvitations && !created; slot++) {
        final batch = _firestore.batch();
        batch.set(newRef, {
          'ownerUid': ownerUid, // ← PRIMARY IDENTIFIER
          'ownerName': ownerName, // Display only
          'ownerBusinessName': ownerBusinessName, // Display only
          'ownerPhoneNumber':
              ownerPhoneNumber, // Display only (NOT used for auth)
          'employeePhoneNumber': employeePhoneNumber,
          // O52: lets the employee address this shop's paymentRequests;
          // firestore.rules requires it and verifies the caller owns it.
          'ownerBusinessId': ownerBusinessId,
          'inviteSlot': slot,
          'employeeUid': null,
          'employeeName': null,
          'status': 'pending',
          'requestedAt': FieldValue.serverTimestamp(),
          'respondedAt': null,
          'note': null,
        });
        final marker = {
          'connectionId': newRef.id,
          'createdAt': FieldValue.serverTimestamp(),
        };
        batch.set(
          _firestore
              .collection('inviteSlots')
              .doc('${employeePhoneNumber}_$slot'),
          marker,
        );
        // One open invitation per owner and phone (rules).
        batch.set(
          _firestore
              .collection('inviteOwners')
              .doc('${employeePhoneNumber}_$ownerUid'),
          marker,
        );
        try {
          await batch.commit().timeout(_step);
          created = true;
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied') rethrow;
          print('   Slot $slot in use');
        }
      }
      if (!created) {
        // Every refusal used to read as "too many invitations". The slots
        // also need the count to still cover this number (lookupCovers).
        if (!await _countStillCovers(ownerUid, employeePhoneNumber)) {
          _lastCountedPhone = null;
          inviteCheckCode = 'L3';
          print('   ❌ Count no longer covers this number');
          return inviteCheckFailed;
        }
        // The number became an owner's after the check (rules refuse it).
        if (await _isOwnerPhone(employeePhoneNumber)) {
          print('   ❌ Number cannot be an employee');
          return inviteNotEligible;
        }
        print('   ❌ Employee has too many open invitations');
        return inviteTooMany;
      }

      print('   ✅ Invitation created');
      return newRef.id;
    } on TimeoutException {
      print('   ⏳ [createConnectionRequest] network timeout');
      return inviteNetworkError;
    } on FirebaseException catch (e) {
      print('❌ [createConnectionRequest] failed: ${e.code}');
      return _isNetworkError(e) ? inviteNetworkError : null;
    } catch (e, stackTrace) {
      print('━━━━━━━━━━━━━━━━━━━━━━━━━━');
      print('❌ ERROR in createConnectionRequest:');
      print('   Type: ${e.runtimeType}');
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
    } finally {
      _inviteClock = null;
    }
  }

  /// R4 (owner 2026-11-06): is [phone] employed by a shop right now?
  /// Counts the number in lookupCounters first (rules: 5 numbers / 60 min),
  /// then reads employeePhones/{phone}. A refused read is either a stale
  /// entry (removed employee) or a lost count: deleting is allowed only for
  /// a stale entry, so that tells them apart. Network errors propagate.
  static Future<_PhoneLookup> _lookupEmployeePhone(
    String ownerUid,
    String phone,
  ) async {
    final entryRef = _firestore.collection('employeePhones').doc(phone);
    // null = refused: number not counted, or the entry is stale (= free).
    Future<_PhoneLookup?> readEntry() async {
      try {
        final entry = await entryRef
            .get(const GetOptions(source: Source.server))
            .timeout(_step);
        if (!entry.exists) return _PhoneLookup.free;
        return entry.data()?['ownerUid'] == ownerUid
            ? _PhoneLookup.self
            : _PhoneLookup.other;
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') return null;
        rethrow;
      }
    }

    final countedKey = '$ownerUid|$phone';
    _PhoneLookup? found;
    if (_lastCountedPhone == countedKey) found = await readEntry();
    if (found == null) {
      switch (await _countLookup(ownerUid, phone)) {
        case _Count.limit:
          return _PhoneLookup.limit;
        case _Count.denied:
          return _PhoneLookup.checkFailed;
        case _Count.ok:
          break;
      }
      _lastCountedPhone = countedKey;
      found = await readEntry();
    }
    if (found == null) {
      try {
        await entryRef.delete().timeout(_step);
        found = _PhoneLookup.free;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        print('   ⚠️ Phone entry refused after counting');
        _lastCountedPhone = null;
        inviteCheckCode = 'L3';
        return _PhoneLookup.checkFailed;
      }
    }
    if (found != _PhoneLookup.free) return found;
    // Only a free number costs this second read (same counted lookup).
    return await _isOwnerPhone(phone) ? _PhoneLookup.notEligible : found;
  }

  /// Owner 2026-11-06: an owner's number cannot be an employee (users rules
  /// refuse owner → employee, so such an invitation could never be accepted).
  /// A refused read (rules older than this app) does not block the invite:
  /// acceptance stays refused by the rules either way.
  static Future<bool> _isOwnerPhone(String phone) async {
    try {
      final mark = await _firestore
          .collection('ownerPhones')
          .doc(phone)
          .get(const GetOptions(source: Source.server))
          .timeout(_step);
      return mark.exists;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      print('   ⚠️ Owner-number check refused');
      return false;
    }
  }

  /// One more number in this owner's lookup window. A refusal is told apart
  /// from a full window by reading the owner's own counter: before this,
  /// every refusal (e.g. a server profile left at 'pending') read as "you
  /// tried many numbers" for a brand-new owner (phone test 2026-11-06).
  static Future<_Count> _countLookup(String ownerUid, String phone) async {
    final ref = _firestore.collection('lookupCounters').doc(ownerUid);
    if (await _tryCount(ref, phone)) return _Count.ok;

    var counterReadable = true;
    Map<String, dynamic>? counter;
    try {
      counter =
          (await ref
                  .get(const GetOptions(source: Source.server))
                  .timeout(_step))
              .data();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      counterReadable = false; // rules older than this app
    }
    if (counterReadable) {
      final start = counter?['windowStart'];
      final state = lookupLimitState(
        count: (counter?['count'] as num?)?.toInt() ?? 0,
        windowStart: start is Timestamp ? start.toDate() : null,
        now: DateTime.now(),
      );
      if (state.limit) {
        lookupWaitMinutes = state.waitMinutes;
        return _Count.limit;
      }
    }

    // Second read only when the counter does not explain the refusal. Also
    // read when the counter is unreadable: an employee account must be told
    // so in plain words, whatever rules are deployed (own profile is
    // readable under old rules too).
    final role = await _serverRole(ownerUid);
    if (role == 'pending' &&
        await _restoreOwnerRole(ownerUid) &&
        await _tryCount(ref, phone)) {
      return _Count.ok;
    }
    inviteCheckCode = lookupRefusalCode(role, counterReadable: counterReadable);
    return _Count.denied;
  }

  /// Increment, else start a new window; false = refused by the rules.
  static Future<bool> _tryCount(
    DocumentReference<Map<String, dynamic>> ref,
    String phone,
  ) async {
    try {
      await ref
          .update({'count': FieldValue.increment(1), 'phone': phone})
          .timeout(_step);
      return true;
    } on FirebaseException catch (e) {
      // not-found = first lookup; permission-denied = window over or full.
      if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
    }
    try {
      await ref
          .set({
            'count': 1,
            'phone': phone,
            'windowStart': FieldValue.serverTimestamp(),
          })
          .timeout(_step);
      return true;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return false;
      rethrow;
    }
  }

  /// Does the owner's counter still name [phone]? (No phone-clock window
  /// check: a wrong clock must not turn "too many invitations" into L3.)
  /// Unreadable counter = cannot tell → true (keep the old answer).
  static Future<bool> _countStillCovers(String ownerUid, String phone) async {
    try {
      final counter =
          (await _firestore
                  .collection('lookupCounters')
                  .doc(ownerUid)
                  .get(const GetOptions(source: Source.server))
                  .timeout(_step))
              .data();
      return counter?['phone'] == phone;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      return true;
    }
  }

  static Future<String?> _serverRole(String uid) async {
    final profile = await _firestore
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.server))
        .timeout(_step);
    return profile.data()?['role'] as String?;
  }

  /// The role save at sign-up was not checked before (role_selection_page),
  /// so a server profile could stay 'pending' while this phone runs as an
  /// owner; rules then refuse every owner-only write. pending → owner is the
  /// same write the role page makes. Only for the signed-in owner session.
  static Future<bool> _restoreOwnerRole(String uid) async {
    if (AppSession.role != 'owner' || currentUserId != uid) return false;
    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .update({'role': 'owner', 'updatedAt': FieldValue.serverTimestamp()})
          .timeout(_step);
      print('   ✅ Owner role restored on the server');
      // The start-up marker write was refused while the role was pending.
      unawaited(ensureOwnerPhoneEntry());
      return true;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      return false;
    }
  }

  /// Owner 2026-11-07: one phone number = one account = one role (owner or
  /// employee); a change needs account deletion (V2). The role is written
  /// only while the server profile is still 'pending'; an owner choice also
  /// marks the number in the same batch so it cannot be invited. Before,
  /// the role page wrote blindly and a refused write still let the phone
  /// run as an owner while the server said employee (phone test 2026-11-07).
  static Future<RoleChoice> chooseRole(String uid, String role) async {
    final ref = _firestore.collection('users').doc(uid);
    var legacyProfileSeen = false;
    try {
      final snap = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (!snap.exists) {
        return const RoleChoice(RoleChoiceState.refused, code: 'R2');
      }
      final serverRole = (snap.data()?['role'] as String?) ?? '';
      // users rules require createdAt to stay unchanged: a profile without
      // it (very old build) refuses every update — code R3, not R1.
      legacyProfileSeen = snap.data()?['createdAt'] == null;
      if (serverRole == 'owner' || serverRole == 'employee') {
        return serverRole == role
            ? const RoleChoice(RoleChoiceState.saved)
            : RoleChoice(RoleChoiceState.otherRole, serverRole: serverRole);
      }
      final phone = currentUser?.phoneNumber ?? '';
      final batch = _firestore.batch();
      batch.update(ref, {
        'role': role,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (role == 'owner' && phone.isNotEmpty) {
        batch.set(_firestore.collection('ownerPhones').doc(phone), {
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      try {
        await batch.commit().timeout(_connectionTimeout);
        if (role == 'owner' && phone.isNotEmpty) {
          await _rememberOwnerMark(uid, phone);
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' || role != 'owner') rethrow;
        // Rules older than this app refuse the marker: save the role alone;
        // the owner screens add the marker later (ensureOwnerPhoneEntry).
        await ref
            .update({'role': role, 'updatedAt': FieldValue.serverTimestamp()})
            .timeout(_connectionTimeout);
      }
      return const RoleChoice(RoleChoiceState.saved);
    } on TimeoutException {
      return const RoleChoice(RoleChoiceState.network);
    } on FirebaseException catch (e) {
      print('❌ [chooseRole] failed: ${e.code}');
      if (_isNetworkError(e)) return const RoleChoice(RoleChoiceState.network);
      return RoleChoice(
        RoleChoiceState.refused,
        code: legacyProfileSeen ? 'R3' : 'R1',
      );
    }
  }

  // v2: the marker no longer carries the owner's uid (rewritten once).
  static String _ownerMarkKey(String uid, String phone) =>
      'ownerPhoneMark_v2_${uid}_$phone';

  static Future<void> _rememberOwnerMark(String uid, String phone) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_ownerMarkKey(uid, phone), true);
    } catch (e) {
      print('⚠️ [ownerMark] flag not saved: ${e.runtimeType}');
    }
  }

  /// See [_restoreOwnerRole]; never throws (start-up repair, best effort).
  static Future<bool> restoreOwnerRole(String uid) async {
    try {
      return await _restoreOwnerRole(uid);
    } catch (e) {
      print('⚠️ [restoreOwnerRole] failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Owner 2026-11-06: marks this owner's number so another owner who types
  /// it is told it cannot be invited. One write per install and account;
  /// best effort (acceptance is refused by the rules anyway).
  static Future<void> ensureOwnerPhoneEntry() async {
    final user = currentUser;
    final phone = user?.phoneNumber ?? '';
    if (user == null || phone.isEmpty || AppSession.role != 'owner') return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _ownerMarkKey(user.uid, phone);
      if (prefs.getBool(key) == true) return;
      await _firestore
          .collection('ownerPhones')
          .doc(phone)
          .set({'updatedAt': FieldValue.serverTimestamp()})
          .timeout(_connectionTimeout);
      await prefs.setBool(key, true);
    } catch (e) {
      print('⚠️ [ensureOwnerPhoneEntry] failed: ${e.runtimeType}');
    }
  }

  /// Cancel connection request (Owner cancels invitation)
  static Future<bool> cancelConnectionRequest(String requestId) async {
    try {
      // Bounded like removeEmployeeConnection: offline, an unbounded await
      // never returns and the owner sees no result.
      await _firestore
          .collection('connections')
          .doc(requestId)
          .update({
            'status': 'cancelled',
            'respondedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 8));
      return true;
    } catch (e) {
      print('Error cancelling connection request: ${e.runtimeType}');
      return false;
    }
  }

  /// O60: owner removes an accepted employee. The connection becomes
  /// 'removed' (kept for history, never revived); the employee loses access
  /// at once because every rule re-checks status == 'accepted'.
  static Future<bool> removeEmployeeConnection(String connectionId) async {
    if (connectionId.trim().isEmpty) return false;
    try {
      await _firestore
          .collection('connections')
          .doc(connectionId.trim())
          .update({
            'status': 'removed',
            'removedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 8));
      return true;
    } catch (e) {
      print('❌ [removeEmployeeConnection] failed: ${e.runtimeType}');
      return false;
    }
  }

  /// O60: is this employee still connected? Server-only reads.
  /// [EmployeeConnectionState.removed] = was connected (profile still points
  /// at an owner) but no accepted invitation exists any more.
  /// Null on any failure, including offline: the caller changes nothing.
  static Future<EmployeeConnectionCheck?> checkEmployeeConnection(
    String employeeUid,
  ) async {
    if (employeeUid.isEmpty) return null;
    try {
      final snapshot = await _firestore
          .collection('connections')
          .where('employeeUid', isEqualTo: employeeUid)
          .where('status', isEqualTo: 'accepted')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      if (snapshot.docs.isNotEmpty) {
        final data = snapshot.docs.first.data();
        return EmployeeConnectionCheck(
          EmployeeConnectionState.connected,
          ownerName: (data['ownerName'] as String? ?? '').trim(),
          ownerPhoneNumber: (data['ownerPhoneNumber'] as String? ?? '').trim(),
          ownerBusinessName: (data['ownerBusinessName'] as String? ?? '')
              .trim(),
        );
      }
      // R4: "removed" = the profile still points at a shop that is no longer
      // live. An old 'removed' invitation alone is not enough: after leaving
      // (pointer cleared) it would show the notice again on every start.
      final profile = await _firestore
          .collection('users')
          .doc(employeeUid)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      final ownerUid = (profile.data()?['connectedOwnerUid'] as String? ?? '')
          .trim();
      return EmployeeConnectionCheck(
        ownerUid.isEmpty
            ? EmployeeConnectionState.notConnected
            : EmployeeConnectionState.removed,
      );
    } catch (e) {
      print('❌ [checkEmployeeConnection] failed: ${e.runtimeType}');
      return null;
    }
  }

  /// O60: after the owner removed this employee, the account stays but its
  /// role goes back to 'pending' and the shop pointers are dropped, so the
  /// user picks a role again and can accept a new invitation later.
  static Future<bool> leaveRemovedBusiness(String employeeUid) async {
    if (employeeUid.isEmpty) return false;
    try {
      await _firestore
          .collection('users')
          .doc(employeeUid)
          .update({
            // Owner 2026-11-07: one number = one role. A removed employee
            // stays an employee (was 'pending', which let him pick owner).
            'connectedOwnerUid': FieldValue.delete(),
            'entitlementConnectionId': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 8));
      return true;
    } catch (e) {
      print('❌ [leaveRemovedBusiness] failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Listen to connection requests for employee (real-time)
  static Stream<List<Map<String, dynamic>>> listenToConnectionRequests(
    String employeePhoneNumber,
  ) {
    // R4: rules allow this list only for the OTP-verified phone itself, so
    // prefer the signed-in number over a cached session copy.
    final verifiedPhone = currentUserPhoneNumber ?? '';
    final phone = verifiedPhone.isNotEmpty
        ? verifiedPhone
        : employeePhoneNumber;
    return _firestore
        .collection('connections')
        .where('employeePhoneNumber', isEqualTo: phone)
        .where('status', isEqualTo: 'pending')
        .orderBy('requestedAt', descending: true)
        .limit(invitationListLimit)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  /// Accept connection (Employee accepts invitation). The result says why,
  /// so the screen can tell the employee what to do; an accept that already
  /// landed on an earlier (timed-out) try counts as [InviteAnswer.done].
  static Future<InviteAnswer> acceptConnection({
    required String requestId,
    required String employeeUid,
    required String employeeName,
  }) async {
    try {
      // O107: no ids, names or phone numbers in logs.
      print('🔥 [acceptConnection] Starting...');
      final requestRef = _firestore.collection('connections').doc(requestId);
      // O108: server only + bounded - a cached "pending" must not decide.
      final requestDoc = await requestRef
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (!requestDoc.exists) {
        print('❌ Connection request not found');
        return InviteAnswer.invitationGone;
      }

      final requestData = requestDoc.data() ?? const <String, dynamic>{};
      final status = requestData['status'] as String? ?? '';
      final ownerUid = (requestData['ownerUid'] as String? ?? '').trim();
      final invitedPhone = (requestData['employeePhoneNumber'] as String? ?? '')
          .trim();

      // O108: an earlier accept whose answer was lost on a weak network has
      // already landed - that is a success, not "status is not pending".
      if (status == 'accepted' && requestData['employeeUid'] == employeeUid) {
        print('✅ Already accepted by this employee');
        return InviteAnswer.done;
      }
      if (status != 'pending' || ownerUid.isEmpty || invitedPhone.isEmpty) {
        print('❌ Cannot accept: status is $status (not pending)');
        return InviteAnswer.invitationGone; // cancelled / answered already
      }

      final employeeRef = _firestore.collection('users').doc(employeeUid);
      final employeeDoc = await employeeRef
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);

      if (!employeeDoc.exists) {
        // Should exist from profile setup; firestore.rules need it before
        // the accept batch (one-shop check reads it).
        print('⚠️ Employee document does not exist, creating it...');
        await employeeRef
            .set({
              'fullName': employeeName,
              'phoneNumber': currentUserPhoneNumber ?? '',
              'role': 'employee',
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_connectionTimeout);
      } else {
        final existingOwnerUid =
            (employeeDoc.data()?['connectedOwnerUid'] as String? ?? '').trim();
        if (existingOwnerUid.isNotEmpty) {
          // The pointer can be stale: removed by that owner, app reinstalled
          // before the notice was confirmed. Only a live shop blocks - also
          // of the same owner (no second live invitation). A stale pointer
          // is replaced by the batch below (firestore.rules R4/O106).
          final live = await _firestore
              .collection('connections')
              .where('employeeUid', isEqualTo: employeeUid)
              .where('status', isEqualTo: 'accepted')
              .limit(1)
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (live.docs.isNotEmpty) {
            final liveOwner = live.docs.first.data()['ownerUid'];
            print('❌ Employee already connected');
            return liveOwner == ownerUid
                ? InviteAnswer.sameShop
                : InviteAnswer.otherShop;
          }
        }
      }

      // Invitation + own profile in one atomic batch. firestore.rules
      // (R4/O106) require the profile to point at exactly this invitation.
      final batch = _firestore.batch();
      batch.update(requestRef, {
        'employeeUid': employeeUid,
        'employeeName': employeeName,
        'status': 'accepted',
        'respondedAt': FieldValue.serverTimestamp(),
      });
      // The owner's doc is not touched: employees may not write it, and the
      // app reads the connections collection instead.
      batch.update(employeeRef, {
        'connectedOwnerUid': ownerUid,
        'entitlementConnectionId': requestId,
        'role': 'employee',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      // R4: lets other owners see "already employed" without reading this
      // invitation (rules require it in the accept batch).
      batch.set(_firestore.collection('employeePhones').doc(invitedPhone), {
        'ownerUid': ownerUid,
        'connectionId': requestId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit().timeout(_connectionTimeout);
      print('✅ Connection accepted successfully!');
      return InviteAnswer.done;
    } on TimeoutException {
      print('⏳ [acceptConnection] network timeout');
      return InviteAnswer.network;
    } on FirebaseException catch (e) {
      print('❌ [acceptConnection] failed: ${e.code}');
      return _answerFor(e);
    } catch (e) {
      print('❌ [acceptConnection] failed: ${e.runtimeType}');
      return InviteAnswer.failed;
    }
  }

  static InviteAnswer _answerFor(FirebaseException e) {
    if (_isNetworkError(e)) return InviteAnswer.network;
    if (e.code == 'not-found') return InviteAnswer.invitationGone;
    // Rules said no; the reason stays internal (not shown to anyone).
    if (e.code == 'permission-denied') return InviteAnswer.refused;
    return InviteAnswer.failed;
  }

  /// Offline / server unreachable: the outcome is unknown, not refused.
  static bool _isNetworkError(FirebaseException e) =>
      e.code == 'unavailable' || e.code == 'deadline-exceeded';

  /// Reject connection (Employee declines invitation).
  static Future<InviteAnswer> rejectConnection(String requestId) async {
    try {
      final uid = currentUserId;
      if (uid == null) return InviteAnswer.failed;

      await _firestore
          .collection('connections')
          .doc(requestId)
          .update({
            'status': 'rejected',
            'employeeUid': uid, // Required by Firestore rules
            'respondedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_connectionTimeout);
      return InviteAnswer.done;
    } on TimeoutException {
      print('⏳ [rejectConnection] network timeout');
      return InviteAnswer.network;
    } on FirebaseException catch (e) {
      print('❌ [rejectConnection] failed: ${e.code}');
      return _answerFor(e);
    } catch (e) {
      print('❌ [rejectConnection] failed: ${e.runtimeType}');
      return InviteAnswer.failed;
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
        .limit(connectionHistoryLimit)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  /// Owner name/phone/shop from the invitation this employee accepted.
  /// The owner's `users` doc is not readable by employees, so the accepted
  /// `connections` doc is the source. Server-only on purpose: it doubles as
  /// the "is there real internet?" check before an employee request is queued.
  /// Returns null on any failure, including offline (fail closed).
  static Future<Map<String, String>?> getAcceptedOwnerContact(
    String employeeUid,
  ) async {
    if (employeeUid.isEmpty) return null;
    try {
      final snapshot = await _firestore
          .collection('connections')
          .where('employeeUid', isEqualTo: employeeUid)
          .where('status', isEqualTo: 'accepted')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      if (snapshot.docs.isEmpty) return null;
      final data = snapshot.docs.first.data();
      final ownerName = (data['ownerName'] as String? ?? '').trim();
      final ownerPhone = (data['ownerPhoneNumber'] as String? ?? '').trim();
      if (ownerName.isEmpty && ownerPhone.isEmpty) return null;
      return {
        'ownerName': ownerName,
        'ownerPhoneNumber': ownerPhone,
        'ownerBusinessName': (data['ownerBusinessName'] as String? ?? '')
            .trim(),
        // O52: needed to create/restore paymentRequests. Empty for invitations
        // sent before O52 (owner must re-invite).
        'connectionId': snapshot.docs.first.id,
        'ownerUid': (data['ownerUid'] as String? ?? '').trim(),
        'ownerBusinessId': (data['ownerBusinessId'] as String? ?? '').trim(),
      };
    } catch (e) {
      print('❌ [getAcceptedOwnerContact] failed: ${e.runtimeType}');
      return null;
    }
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

enum EmployeeConnectionState { connected, removed, notConnected }

enum _PhoneLookup { free, self, other, limit, notEligible, checkFailed }

enum _Count { ok, limit, denied }

enum RoleChoiceState { saved, otherRole, network, refused }

/// [FirebaseService.chooseRole] result. [serverRole] is set with
/// [RoleChoiceState.otherRole]; [code] with [RoleChoiceState.refused]
/// (R1 = server refused the write · R2 = no server profile).
class RoleChoice {
  const RoleChoice(this.state, {this.serverRole = '', this.code = ''});
  final RoleChoiceState state;
  final String serverRole;
  final String code;
}

/// R4/O108: how an employee's answer to an invitation ended.
enum InviteAnswer {
  done,
  network,
  otherShop,
  sameShop,
  invitationGone,
  refused,
  failed,
}

class EmployeeConnectionCheck {
  const EmployeeConnectionCheck(
    this.state, {
    this.ownerName = '',
    this.ownerPhoneNumber = '',
    this.ownerBusinessName = '',
  });

  final EmployeeConnectionState state;
  final String ownerName;
  final String ownerPhoneNumber;
  final String ownerBusinessName;

  /// Never empty for a connected employee: startup routing reads an empty
  /// `AppSession.businessName` as "not connected".
  String get shopLabel => ownerBusinessName.isNotEmpty
      ? ownerBusinessName
      : (ownerName.isNotEmpty ? ownerName : 'PayBirr');
}
