import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart'; // For MethodChannel
import 'package:shared_preferences/shared_preferences.dart';

import '../models/entitlements.dart';
import '../owner_screens/widgets/employees/employee_field_limits.dart';
import 'app_session.dart'; // ✅ Import AppSession for phone retrieval
import 'owner_device_session_service.dart';
import 'paybirr_id.dart';
import 'shop_setup_state.dart';

export 'shop_setup_state.dart';

/// Firebase Service - የFirebase operations ሁሉ እዚህ ይገኛሉ
/// ይህ አዲስ file ነው - ምንም አያበላሽም
class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Task 9.5: technical state lives under `_system/internal/...` to keep
  // top-level Firebase Console collections focused on operational records.
  static DocumentReference<Map<String, dynamic>> _systemDoc(
    String subcollection,
    String docId,
  ) => _firestore
      .collection('_system')
      .doc('internal')
      .collection(subcollection)
      .doc(docId);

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
  static const int _maxPaybirrIdAttempts = 5;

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

  /// Set by [createConnectionRequest]: the id returned is this owner's
  /// invitation that was already waiting (no new one was created).
  static bool lastInviteExisting = false;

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
      final existing = await docRef
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);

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

        // Task 9.5 review #4: never couple support-ID assignment into profile
        // updates so another device's concurrent assignment cannot fail it.
        await docRef.update(updates).timeout(_connectionTimeout);
        print('✅ Existing user profile updated (resumed onboarding)');
        return true;
      }

      // Task 9.5 review #10: reserve the candidate PB-... ID atomically with
      // user creation; retry with a fresh candidate on reservation collision.
      for (var attempt = 0; attempt < _maxPaybirrIdAttempts; attempt++) {
        final candidate = PaybirrId.generateUserId();
        final batch = _firestore.batch();
        batch.set(docRef, {
          'fullName': fullName,
          'phoneNumber': phoneNumber,
          'role': role,
          'businessName': businessName,
          'paybirrId': candidate,
          'isActive': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        batch.set(_systemDoc('paybirrIds', candidate), {
          'kind': 'user',
          'targetId': userId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        try {
          await batch.commit().timeout(_connectionTimeout);
          return true;
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied' && e.code != 'already-exists') {
            rethrow;
          }
          final raced = await docRef
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (raced.exists) return true;
        }
      }
      // Fallback: never block account creation on support-ID exhaustion;
      // ensureUserPaybirrId will allocate one later.
      await docRef
          .set({
            'fullName': fullName,
            'phoneNumber': phoneNumber,
            'role': role,
            'businessName': businessName,
            'isActive': true,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_connectionTimeout);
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
  /// §19 (owner 2026-11-07): [activate] false = the setup page sends an
  /// invitation; the shop stays in setup, so no payment work starts (no
  /// native business id, no profile pointer). true = Continue/Skip: the shop
  /// becomes active. A shop the owner left is taken up again (one shop per
  /// owner, never a second one).
  static Future<OwnerShopResult> createOwnerBusiness({
    required String ownerUid,
    required String businessName,
    required String ownerPhoneNumber,
    String ownerName = '',
    required bool activate,
    bool armNativeCapture = true,
  }) async {
    // Owner 2026-11-07: the role becomes final here, before the shop.
    final lock = await lockOwnerRole(ownerUid);
    if (lock.state != RoleChoiceState.saved) throw RoleLockException(lock);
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
        final existing = existingBusinesses.docs.first;
        final existingBusinessId = existing.id;
        final ownerPointer = _systemDoc('owners', ownerUid);
        final ownerPointerSnapshot = await ownerPointer.get();

        // Recover the pointer if an earlier registration was interrupted
        // after the business document was confirmed.
        if (!ownerPointerSnapshot.exists) {
          final activeFields = await OwnerDeviceSessionService.instance
              .buildInitialPointerFields(ownerUid);
          await ownerPointer.set({
            'businessId': existingBusinessId,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            ...activeFields,
          });
        }

        final shopRef = existing.reference;
        final existingData = existing.data();
        final confirmedExisting =
            !existing.metadata.isFromCache &&
            !existing.metadata.hasPendingWrites;
        final existingShopId = confirmedExisting
            ? (existingData['paybirrId'] as String?)?.trim() ?? ''
            : '';
        final shopPaybirrId = PaybirrId.isValidShopId(existingShopId)
            ? existingShopId
            : await ensureShopPaybirrId(existingBusinessId, canBackfill: true);
        if (confirmedExisting) {
          final missingOwnerName =
              ((existingData['ownerName'] as String?) ?? '').trim().isEmpty;
          final missingOwnerPaybirrId = !PaybirrId.isValidUserId(
            (existingData['ownerPaybirrId'] as String?)?.trim(),
          );
          if (missingOwnerName || missingOwnerPaybirrId) {
            final ownerBackfill = <String, dynamic>{};
            if (missingOwnerName) {
              final candidateName =
                  (ownerName.trim().isNotEmpty
                          ? ownerName
                          : AppSession.fullName)
                      .trim();
              if (candidateName.length >= 2 && candidateName.length <= 50) {
                ownerBackfill['ownerName'] = candidateName;
              }
            }
            if (missingOwnerPaybirrId) {
              final confirmedOwnerId = await _readConfirmedUserPaybirrId(
                ownerUid,
                timeout: _connectionTimeout,
              );
              if (PaybirrId.isValidUserId(confirmedOwnerId)) {
                ownerBackfill['ownerPaybirrId'] = confirmedOwnerId;
              }
            }
            if (ownerBackfill.isNotEmpty) {
              ownerBackfill['updatedAt'] = FieldValue.serverTimestamp();
              try {
                await shopRef
                    .update(ownerBackfill)
                    .timeout(_connectionTimeout);
              } catch (e) {
                print(
                  '   ⚠️ Shop owner display backfill failed: ${e.runtimeType}',
                );
              }
            }
          }
        }
        var state = shopSetupStateOf(existingData);
        if (state == ShopSetupState.abandoned) {
          // The owner chose owner again after leaving the setup.
          await shopRef
              .update({
                'setupState': 'setup',
                'businessName': businessName,
                'updatedAt': FieldValue.serverTimestamp(),
              })
              .timeout(_connectionTimeout);
          state = ShopSetupState.setup;
        }
        if (state == ShopSetupState.setup && activate) {
          state = await _activateShop(shopRef);
        }
        if (state == ShopSetupState.active) {
          if (activate) {
            await _savePrimaryBusiness(
              ownerUid,
              existingBusinessId,
              businessName,
              shopPaybirrId: shopPaybirrId,
            );
          }
          if (armNativeCapture) {
            // Keep native payment processing in sync when the app recovers an
            // existing business instead of creating a new one.
            const platform = MethodChannel(
              'com.example.paybirr/notification_listener',
            );
            await platform.invokeMethod('setBusinessId', {
              'businessId': existingBusinessId,
            });
          }
        }

        print('   ✅ Reusing existing business ($state)');
        return OwnerShopResult(
          existingBusinessId,
          active: state == ShopSetupState.active,
        );
      }

      print('🏢 [ONLINE-GATED] Creating business document...');

      // Step 1: Generate client-side businessId (standard Firestore 20-char ID)
      final businessRef = _firestore.collection('businesses').doc();
      final businessId = businessRef.id; // 20 alphanumeric characters
      final resolvedOwnerName =
          (ownerName.trim().isNotEmpty ? ownerName : AppSession.fullName).trim();
      final ownerPaybirrId = await _readConfirmedUserPaybirrId(
        ownerUid,
        timeout: _connectionTimeout,
      );

      // Step 2: V1 FLAT SCHEMA - no ownerUidHistory, no branchCount
      final baseBusinessData = {
        'businessId': businessId,
        'ownerId': ownerUid,
        if (resolvedOwnerName.length >= 2 && resolvedOwnerName.length <= 50)
          'ownerName': resolvedOwnerName,
        if (PaybirrId.isValidUserId(ownerPaybirrId))
          'ownerPaybirrId': ownerPaybirrId,
        'ownerPhoneNumber': ownerPhoneNumber,
        'businessName': businessName,
        'isPremium': false,
        'setupState': activate ? 'active' : 'setup',
        'todayEventCount': 0,
        'todayEventDate': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Step 3: shop + owner pointer + PBS-... reservation in ONE batch.
      // Retries with a fresh candidate on reservation collision.
      print('   ⏳ Writing to Firestore (BLOCKING until server confirms)...');
      final pointerRef = _systemDoc('owners', ownerUid);
      final activePointerFields = await OwnerDeviceSessionService.instance
          .buildInitialPointerFields(ownerUid);
      var shopPaybirrId = '';
      var createdShop = false;
      for (var attempt = 0; attempt < _maxPaybirrIdAttempts; attempt++) {
        final candidate = PaybirrId.generateShopId();
        final batch = _firestore.batch();
        batch.set(businessRef, {...baseBusinessData, 'paybirrId': candidate});
        batch.set(pointerRef, {
          'businessId': businessId,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          ...activePointerFields,
        });
        batch.set(_systemDoc('paybirrIds', candidate), {
          'kind': 'shop',
          'targetId': businessId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        try {
          await batch.commit().timeout(_connectionTimeout);
          shopPaybirrId = candidate;
          createdShop = true;
          break;
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied' && e.code != 'already-exists') {
            rethrow;
          }
          final pointerSnap = await pointerRef
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (pointerSnap.exists) rethrow;
        }
      }
      if (!createdShop) {
        final batch = _firestore.batch();
        batch.set(businessRef, baseBusinessData);
        batch.set(pointerRef, {
          'businessId': businessId,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          ...activePointerFields,
        });
        await batch.commit().timeout(_connectionTimeout);
      }

      // Step 4: Verify server write (not from cache)
      final snapshot = await businessRef
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (snapshot.metadata.isFromCache ||
          snapshot.metadata.hasPendingWrites) {
        throw Exception(
          'Server confirmation failed - write may be cached/offline',
        );
      }
      final confirmedShopId =
          (snapshot.data()?['paybirrId'] as String?)?.trim() ?? '';
      shopPaybirrId = PaybirrId.isValidShopId(confirmedShopId)
          ? confirmedShopId
          : '';
      print('   ✅ Server confirmed business document created');

      if (!activate) {
        // §19: setup only — no payment scope until the shop is active.
        print('   🧩 Shop created in setup');
        return OwnerShopResult(businessId, active: false);
      }

      await _savePrimaryBusiness(
        ownerUid,
        businessId,
        businessName,
        shopPaybirrId: shopPaybirrId,
      );

      if (armNativeCapture) {
        // Step 7: ONLY NOW save to EncryptedSharedPreferences + arm SyncQueue
        print('   💾 Saving to local storage + arming SyncQueue...');
        const platform = MethodChannel(
          'com.example.paybirr/notification_listener',
        );
        await platform.invokeMethod('setBusinessId', {
          'businessId': businessId,
        });
        print('   ✅ Local storage saved + FirestoreSyncWorker scheduled');
      }

      print('   🎉 Business creation complete (ONLINE-GATED)');
      return OwnerShopResult(businessId, active: true);
    } catch (e) {
      print('   ❌ Error creating business: ${e.runtimeType}');
      rethrow;
    }
  }

  /// §19: setup -> active. An employee's accept may have done it already
  /// (the rules then refuse this write): re-read, active either way.
  static Future<ShopSetupState> _activateShop(
    DocumentReference<Map<String, dynamic>> shopRef,
  ) async {
    try {
      await shopRef
          .update({
            'setupState': 'active',
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_connectionTimeout);
      return ShopSetupState.active;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      final again = await shopRef
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      final state = shopSetupStateOf(again.data());
      if (state == ShopSetupState.active) return state;
      rethrow;
    }
  }

  /// Profile pointer for the active shop (best effort, as before §19).
  static Future<void> _savePrimaryBusiness(
    String ownerUid,
    String businessId,
    String businessName,
    {String shopPaybirrId = ''}
  ) async {
    try {
      final updates = <String, dynamic>{
        'businessId': businessId,
        'businessName': businessName,
        'primaryBusinessId': FieldValue.delete(),
        'connectedBusinessId': FieldValue.delete(),
        'shopPaybirrId': PaybirrId.isValidShopId(shopPaybirrId)
            ? shopPaybirrId
            : FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      await _firestore
          .collection('users')
          .doc(ownerUid)
          .update(updates)
          .timeout(_connectionTimeout);
    } catch (e) {
      print('   ⚠️ User profile update failed (non-critical): ${e.runtimeType}');
    }
  }

  /// §19: this owner's shop and its setup state, from the server only.
  /// [OwnerShopLookup.failed] on any error (offline, timeout): the caller
  /// must not decide anything from it.
  static Future<OwnerShopLookup> findOwnerShopOnServer(String ownerUid) async {
    if (ownerUid.trim().isEmpty) return const OwnerShopLookup.failed();
    try {
      final snapshot = await _firestore
          .collection('businesses')
          .where('ownerId', isEqualTo: ownerUid.trim())
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (snapshot.docs.isEmpty) return const OwnerShopLookup.none();
      final doc = snapshot.docs.first;
      final data = doc.data();
      return OwnerShopLookup(
        doc.id,
        (data['businessName'] as String? ?? '').trim(),
        shopSetupStateOf(data),
      );
    } catch (e) {
      print('❌ [findOwnerShopOnServer] failed: ${e.runtimeType}');
      return const OwnerShopLookup.failed();
    }
  }

  /// §19 (owner 2026-11-07): Back from an unfinished shop setup. The server
  /// decides: a waiting invitation must be cancelled first; an accepted
  /// employee (or Continue/Skip) made the shop final. Otherwise the shop is
  /// left and the role released in ONE batch (rules require both), so an
  /// accept and this Back can never both succeed. The Firebase account,
  /// old invitations (they stay cancelled/declined) and history are kept.
  static Future<SetupLeave> abandonOwnerSetup(String uid) async {
    try {
      final shops = await _firestore
          .collection('businesses')
          .where('ownerId', isEqualTo: uid)
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (shops.docs.isEmpty) {
        // No shop yet: only an unfinished role (as before §19).
        if (await _serverRole(uid) != 'owner') return SetupLeave.done;
        return await releaseUnfinishedRole(uid, 'owner')
            ? SetupLeave.done
            : SetupLeave.refused;
      }
      final shop = shops.docs.first;
      switch (shopSetupStateOf(shop.data())) {
        case ShopSetupState.active:
          return SetupLeave.active;
        case ShopSetupState.abandoned:
          // Left already (an earlier answer was lost): release the role if
          // that part is still open.
          if (await _serverRole(uid) != 'owner') return SetupLeave.done;
          return await releaseUnfinishedRole(uid, 'owner')
              ? SetupLeave.done
              : SetupLeave.refused;
        case ShopSetupState.setup:
          break;
      }

      final open = await _firestore
          .collection('connections')
          .where('ownerUid', isEqualTo: uid)
          .where('status', whereIn: ['pending', 'accepted'])
          .limit(connectionHistoryLimit)
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      var pending = false;
      for (final c in open.docs) {
        if (c.data()['ownerBusinessId'] != shop.id) continue;
        if (c.data()['status'] == 'accepted') return SetupLeave.active;
        pending = true;
      }
      if (pending) return SetupLeave.pendingInvites;

      final batch = _firestore.batch();
      batch.update(shop.reference, {
        'setupState': 'abandoned',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.update(_firestore.collection('users').doc(uid), {
        'role': 'pending',
        'connectedOwnerUid': FieldValue.delete(),
        'entitlementConnectionId': FieldValue.delete(),
        'businessId': FieldValue.delete(),
        'connectedBusinessId': FieldValue.delete(),
        'primaryBusinessId': FieldValue.delete(),
        'shopPaybirrId': FieldValue.delete(),
        'businessName': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final phone = currentUser?.phoneNumber ?? '';
      if (phone.isNotEmpty) {
        batch.delete(_firestore.collection('ownerPhones').doc(phone));
      }
      try {
        await batch.commit().timeout(_connectionTimeout);
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        // An accept (or Continue/Skip on another phone) landed first.
        final again = await shop.reference
            .get(const GetOptions(source: Source.server))
            .timeout(_connectionTimeout);
        return shopSetupStateOf(again.data()) == ShopSetupState.active
            ? SetupLeave.active
            : SetupLeave.refused;
      }
      print('   ✅ Shop setup left, role released');
      return SetupLeave.done;
    } on TimeoutException {
      return SetupLeave.network;
    } on FirebaseException catch (e) {
      print('❌ [abandonOwnerSetup] failed: ${e.code}');
      return _isNetworkError(e) ? SetupLeave.network : SetupLeave.refused;
    } catch (e) {
      print('❌ [abandonOwnerSetup] failed: ${e.runtimeType}');
      return SetupLeave.refused;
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

        if (querySnapshot.docs.isNotEmpty &&
            shopSetupStateOf(querySnapshot.docs.first.data()) !=
                ShopSetupState.active) {
          // §19: a shop in setup (or left) is not a payment scope.
          print('   [INFO] Shop not active yet');
          return null;
        }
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

  /// Trimmed [text]; null when nothing is left. Never shortened: a label
  /// over its limit is refused by [createConnectionRequest].
  static String? _trimmedLabel(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Create connection request (Owner adds employee)
  static Future<String?> createConnectionRequest({
    required String ownerUid,
    required String ownerName,
    required String ownerBusinessName,
    required String ownerPhoneNumber,
    required String employeePhoneNumber,
    String? employeeDisplayName,
    String? role,
  }) async {
    _inviteClock = Stopwatch()..start();
    lastInviteExisting = false;
    // Owner-typed labels (firestore.rules: name 1..40, role 1..30). Role is
    // omitted, never written empty or null. Reused pending invitations are
    // left as they are.
    final label = _trimmedLabel(employeeDisplayName);
    final roleLabel = _trimmedLabel(role);
    try {
      // Over the limit: refuse before any read or write, never cut the text.
      if ((label != null &&
              !employeeLabelFits(label, kEmployeeNameMaxLength)) ||
          (roleLabel != null &&
              !employeeLabelFits(roleLabel, kEmployeeRoleMaxLength))) {
        print('   ❌ Name or role is over its limit');
        return null;
      }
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
        lastInviteExisting = true;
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
      // Task 9.5 review #6: include only already server-confirmed IDs in the
      // invite path (read-only bounded by _step; never trigger writes/backfill).
      final ownerPaybirrId = await _readConfirmedUserPaybirrId(
        ownerUid,
        timeout: _step,
      );
      final shopPaybirrId = await _readConfirmedShopPaybirrId(
        ownerUid,
        ownerBusinessId,
        timeout: _step,
      );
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
          if (label != null) 'employeeDisplayName': label,
          if (roleLabel != null) 'role': roleLabel,
          // O52: lets the employee address this shop's paymentRequests;
          // firestore.rules requires it and verifies the caller owns it.
          'ownerBusinessId': ownerBusinessId,
          if (PaybirrId.isValidUserId(ownerPaybirrId))
            'ownerPaybirrId': ownerPaybirrId,
          if (PaybirrId.isValidShopId(shopPaybirrId))
            'shopPaybirrId': shopPaybirrId,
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
          _systemDoc('inviteSlots', '${employeePhoneNumber}_$slot'),
          marker,
        );
        // One open invitation per owner and phone (rules).
        batch.set(
          _systemDoc('inviteOwners', '${employeePhoneNumber}_$ownerUid'),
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
        // The same invitation sent at the same moment from another device
        // of this owner: that is "already waiting", not "too many".
        final landed = await _firestore
            .collection('connections')
            .where('ownerUid', isEqualTo: ownerUid)
            .where('employeePhoneNumber', isEqualTo: employeePhoneNumber)
            .where('status', isEqualTo: 'pending')
            .limit(1)
            .get(const GetOptions(source: Source.server))
            .timeout(_step);
        if (landed.docs.isNotEmpty) {
          lastInviteExisting = true;
          return landed.docs.first.id;
        }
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
    final ref = _systemDoc('lookupCounters', ownerUid);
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
          (await _systemDoc('lookupCounters', ownerUid)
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
    if (AppSession.role != 'owner' ||
        AppSession.businessId.isEmpty ||
        currentUserId != uid) {
      return false;
    }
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

  /// Owner 2026-11-07: one phone number = one account = one role. The role
  /// becomes final only when its step is complete — owner: the shop exists
  /// ([lockOwnerRole] inside [createOwnerBusiness]); employee: an invitation
  /// is accepted (accept batch). The role page only checks (no write), so
  /// back from the invitation page / shop setup can choose again.
  /// An unfinished final role (owner without shop, employee without shop)
  /// is released here; a finished one is never changed (rules decide).
  static Future<RoleChoice> checkRoleChoice(String uid, String role) async {
    final ref = _firestore.collection('users').doc(uid);
    try {
      final snap = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (!snap.exists) {
        return const RoleChoice(RoleChoiceState.refused, code: 'R2');
      }
      final serverRole = (snap.data()?['role'] as String?) ?? '';
      if (serverRole != 'owner' && serverRole != 'employee') {
        return const RoleChoice(RoleChoiceState.saved);
      }
      if (serverRole == role) return const RoleChoice(RoleChoiceState.saved);
      if (serverRole == 'owner') {
        // §19: an owner in shop setup may leave it (no waiting invitation,
        // nobody joined); an active shop keeps the owner role.
        switch (await abandonOwnerSetup(uid)) {
          case SetupLeave.done:
            return const RoleChoice(RoleChoiceState.saved);
          case SetupLeave.network:
            return const RoleChoice(RoleChoiceState.network);
          case SetupLeave.pendingInvites:
          case SetupLeave.active:
          case SetupLeave.refused:
            return const RoleChoice(
              RoleChoiceState.otherRole,
              serverRole: 'owner',
            );
        }
      }
      return await releaseUnfinishedRole(uid, serverRole)
          ? const RoleChoice(RoleChoiceState.saved)
          : RoleChoice(RoleChoiceState.otherRole, serverRole: serverRole);
    } on TimeoutException {
      return const RoleChoice(RoleChoiceState.network);
    } on FirebaseException catch (e) {
      print('❌ [checkRoleChoice] failed: ${e.code}');
      return _isNetworkError(e)
          ? const RoleChoice(RoleChoiceState.network)
          : const RoleChoice(RoleChoiceState.refused, code: 'R1');
    }
  }

  /// Unfinished role → 'pending'. Owner: only while no shop exists (rules:
  /// no owners/{uid}); the owner mark goes in the same batch. Employee: only
  /// without a live shop (rules: pointers must be stale or absent).
  /// false = refused (finished role); network errors propagate.
  static Future<bool> releaseUnfinishedRole(String uid, String serverRole) async {
    final ref = _firestore.collection('users').doc(uid);
    final batch = _firestore.batch();
    batch.update(ref, {
      'role': 'pending',
      'connectedOwnerUid': FieldValue.delete(),
      'entitlementConnectionId': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    final phone = currentUser?.phoneNumber ?? '';
    if (serverRole == 'owner' && phone.isNotEmpty) {
      batch.delete(_firestore.collection('ownerPhones').doc(phone));
    }
    try {
      await batch.commit().timeout(_connectionTimeout);
      print('   ✅ Unfinished role released');
      return true;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      return false;
    }
  }

  /// Shop creation step: role pending -> owner + owner mark in ONE batch,
  /// before the shop is written. Rules allow pending -> owner only, so an
  /// accept that landed first (role employee) makes this fail: never two
  /// roles, also with a delayed answer or two phones at once.
  static Future<RoleChoice> lockOwnerRole(String uid) async {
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
      final phone = currentUser?.phoneNumber ?? '';
      if (serverRole == 'employee') {
        return const RoleChoice(
          RoleChoiceState.otherRole,
          serverRole: 'employee',
        );
      }
      if (serverRole == 'owner' && phone.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(_ownerMarkKey(uid, phone)) == true) {
          return const RoleChoice(RoleChoiceState.saved); // already final
        }
      }
      final batch = _firestore.batch();
      if (serverRole != 'owner') {
        batch.update(ref, {
          'role': 'owner',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      if (phone.isNotEmpty) {
        batch.set(_firestore.collection('ownerPhones').doc(phone), {
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      try {
        await batch.commit().timeout(_connectionTimeout);
        if (phone.isNotEmpty) await _rememberOwnerMark(uid, phone);
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied' || serverRole == 'owner') rethrow;
        // Rules older than this app refuse the mark: save the role alone;
        // OwnerMainScreen adds the mark later (ensureOwnerPhoneEntry).
        await ref
            .update({'role': 'owner', 'updatedAt': FieldValue.serverTimestamp()})
            .timeout(_connectionTimeout);
      }
      return const RoleChoice(RoleChoiceState.saved);
    } on TimeoutException {
      return const RoleChoice(RoleChoiceState.network);
    } on FirebaseException catch (e) {
      print('❌ [lockOwnerRole] failed: ${e.code}');
      if (_isNetworkError(e)) return const RoleChoice(RoleChoiceState.network);
      if (e.code == 'permission-denied' && !legacyProfileSeen) {
        // An accept may have landed meanwhile (role employee now).
        try {
          final again = await ref
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (again.data()?['role'] == 'employee') {
            return const RoleChoice(
              RoleChoiceState.otherRole,
              serverRole: 'employee',
            );
          }
        } catch (_) {
          print('⚠️ [lockOwnerRole] re-read failed');
        }
      }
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
    if (user == null ||
        phone.isEmpty ||
        AppSession.role != 'owner' ||
        AppSession.businessId.isEmpty) {
      return; // the shop step writes the mark (lockOwnerRole)
    }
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

  static final Set<String> _employeeEntriesDone = <String>{};

  /// Owner 2026-11-07 (phone test): an employee who accepted before
  /// employeePhones existed — and never opened a newer app — looked free, so
  /// another owner's invitation said "sent". The shop owner writes the entry
  /// for his own accepted employee (rules: isOwnersEmployeeEntry). Once per
  /// invitation and install; best effort, never throws.
  static Future<void> ensureEmployeePhoneEntryAsOwner({
    required String connectionId,
    required String employeePhone,
  }) async {
    final uid = currentUserId;
    if (uid == null || connectionId.isEmpty || employeePhone.isEmpty) return;
    if (!_employeeEntriesDone.add(connectionId)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'employeeEntry_$connectionId';
      if (prefs.getBool(key) == true) return;
      await _firestore
          .collection('employeePhones')
          .doc(employeePhone)
          .set({
            'ownerUid': uid,
            'connectionId': connectionId,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_connectionTimeout);
      await prefs.setBool(key, true);
    } catch (e) {
      _employeeEntriesDone.remove(connectionId); // retried on the next load
      print('⚠️ [employeeEntry] backfill failed: ${e.runtimeType}');
    }
  }

  static final Set<String> _legacySlotsDone = <String>{};

  /// Review 2026-11-07: employees accepted before employee slots existed hold
  /// none, so the shop limit missed them. The owner claims a slot for each
  /// (rules: isOwnersLegacyEmployee). Slots are assigned in a fixed order
  /// (free numbers ascending, invitations sorted) so a repeat after a
  /// reinstall picks the same slot. Best effort, never throws.
  static Future<void> ensureLegacyEmployeeSlotsAsOwner({
    required String businessId,
    required List<String> legacyConnectionIds,
    required Set<int> usedSlots,
  }) async {
    if (currentUserId == null || businessId.isEmpty) return;
    final pending =
        legacyConnectionIds.where((id) => !_legacySlotsDone.contains(id)).toList()
          ..sort();
    if (pending.isEmpty) return;
    final maxSlots = Entitlements.premium().maxEmployees;
    final freeSlots = [
      for (var n = 1; n <= maxSlots; n++)
        if (!usedSlots.contains(n)) n,
    ];
    try {
      final prefs = await SharedPreferences.getInstance();
      for (var i = 0; i < pending.length && i < freeSlots.length; i++) {
        final connectionId = pending[i];
        // v2 (§19): v1 was saved also after a refusal, e.g. while the rules
        // without employeeSlots were still deployed, so the slot was never
        // written (owner's console 2026-11-07: no employeeSlots).
        final key = 'legacySlot_v2_$connectionId';
        _legacySlotsDone.add(connectionId);
        if (prefs.getBool(key) == true) continue;
        try {
          await _firestore
              .collection('businesses')
              .doc(businessId)
              .collection('employeeSlots')
              .doc('${freeSlots[i]}')
              .set({
                'connectionId': connectionId,
                'createdAt': FieldValue.serverTimestamp(),
              })
              .timeout(_connectionTimeout);
        } on FirebaseException catch (e) {
          // Refused: beyond the plan or held by another employee. Tried
          // again on the next app start, never marked done.
          if (e.code != 'permission-denied') rethrow;
          print('⚠️ [legacySlot] refused');
          continue;
        }
        await prefs.setBool(key, true);
      }
    } catch (e) {
      _legacySlotsDone.removeAll(pending); // retried on the next load
      print('⚠️ [legacySlot] backfill failed: ${e.runtimeType}');
    }
  }

  /// Cancel connection request (Owner cancels invitation).
  /// Owner 2026-11-08: a server-only transaction — never queued on the
  /// phone. Offline it changes nothing (a plain update was shown at once,
  /// reported "failed" after 8 s, and still landed when the network came
  /// back). Runs only on a `pending` invitation: one the employee accepted
  /// meanwhile is [ConnectionChange.stateChanged] and stays untouched.
  /// [ConnectionChange.saved] also covers "was cancelled / declined already".
  /// Safe to repeat.
  static Future<ConnectionChange> cancelConnectionRequest(String requestId) =>
      _changeConnectionOnServer(
        requestId,
        from: 'pending',
        to: 'cancelled',
        // Declined by the employee meanwhile: it is no longer waiting either.
        alsoDone: const {'rejected'},
        extra: {'respondedAt': FieldValue.serverTimestamp()},
      );

  /// Clear refusals never wrote anything. Anything else after the write was
  /// sent (timeout, lost connection) may have landed: unknown, not failed.
  static ConnectionChange _connectionChangeFromError(
    Object e, {
    required bool writeIssued,
  }) {
    if (e is FirebaseException) {
      switch (e.code) {
        case 'permission-denied':
        case 'not-found':
        case 'unauthenticated':
        case 'invalid-argument':
        case 'failed-precondition':
        case 'already-exists':
          return ConnectionChange.notSaved;
      }
    }
    if (e is TimeoutException) return ConnectionChange.unknown;
    return writeIssued ? ConnectionChange.unknown : ConnectionChange.notSaved;
  }

  /// Shared by cancel / remove: [from] → [to] in one server transaction.
  /// Only a row that is still [from] is changed.
  static Future<ConnectionChange> _changeConnectionOnServer(
    String connectionId,
    {
    required String from,
    required String to,
    required Map<String, Object> extra,
    Set<String> alsoDone = const {},
  }) async {
    final id = connectionId.trim();
    if (id.isEmpty) return ConnectionChange.notSaved;
    final ref = _firestore.collection('connections').doc(id);
    var writeIssued = false;
    try {
      return await _firestore
          .runTransaction<ConnectionChange>(
            (tx) async {
              final status = (await tx.get(ref)).data()?['status'];
              // An earlier try landed (or the same end was reached otherwise).
              if (status == to || alsoDone.contains(status)) {
                return ConnectionChange.saved;
              }
              // accepted / answered meanwhile: not the row the owner chose.
              if (status != from) return ConnectionChange.stateChanged;
              writeIssued = true;
              tx.update(ref, {'status': to, ...extra});
              return ConnectionChange.saved;
            },
            timeout: _connectionTimeout,
            maxAttempts: 1,
          )
          .timeout(_connectionTimeout + const Duration(seconds: 2));
    } catch (e) {
      print('❌ [connection $to] failed: ${e.runtimeType}');
      return _connectionChangeFromError(e, writeIssued: writeIssued);
    }
  }

  /// O60: owner removes an accepted employee. The connection becomes
  /// 'removed' (kept for history, never revived); the employee loses access
  /// at once because every rule re-checks status == 'accepted'.
  /// Task 9.5 schema cleanup: atomically marks the employee slot removed and
  /// clears shop display fields on `users/{employeeUid}` (leaving
  /// `connectedOwnerUid` / `entitlementConnectionId` until the employee taps OK
  /// on the removal notice). Falls back to connection-only removal on legacy
  /// docs so security revocation is never blocked.
  /// Runs only on an `accepted` employee: a row that is anything else by
  /// then (cancelled, never accepted) is [ConnectionChange.stateChanged].
  static Future<ConnectionChange> removeEmployeeConnection(
    String connectionId,
  ) async {
    final id = connectionId.trim();
    if (id.isEmpty) return ConnectionChange.notSaved;
    final connRef = _firestore.collection('connections').doc(id);
    var writeIssued = false;

    Future<ConnectionChange> runRemoval({
      required bool updateSlot,
      required bool clearUserShop,
    }) async {
      writeIssued = false; // each try stands alone (an earlier one was refused)
      return await _firestore
          .runTransaction<ConnectionChange>(
            (tx) async {
              final snap = await tx.get(connRef);
              final data = snap.data();
              final status = data?['status'];
              if (status == 'removed') return ConnectionChange.saved;
              if (status != 'accepted') return ConnectionChange.stateChanged;

              writeIssued = true;
              final now = FieldValue.serverTimestamp();
              tx.update(connRef, {'status': 'removed', 'removedAt': now});

              if (updateSlot) {
                final bid = (data?['ownerBusinessId'] as String? ?? '').trim();
                final rawSlot = data?['employeeSlot'];
                final slot = rawSlot is int ? rawSlot : null;
                if (bid.isNotEmpty && slot != null && slot >= 1) {
                  tx.update(
                    _firestore
                        .collection('businesses')
                        .doc(bid)
                        .collection('employeeSlots')
                        .doc('$slot'),
                    {'status': 'removed', 'removedAt': now},
                  );
                }
              }

              if (clearUserShop) {
                final empUid = (data?['employeeUid'] as String? ?? '').trim();
                if (empUid.isNotEmpty) {
                  tx.update(_firestore.collection('users').doc(empUid), {
                    'businessId': FieldValue.delete(),
                    'connectedBusinessId': FieldValue.delete(),
                    'primaryBusinessId': FieldValue.delete(),
                    'shopPaybirrId': FieldValue.delete(),
                    'businessName': FieldValue.delete(),
                    'updatedAt': now,
                  });
                }
              }
              return ConnectionChange.saved;
            },
            timeout: _connectionTimeout,
            maxAttempts: 1,
          )
          .timeout(_connectionTimeout + const Duration(seconds: 2));
    }

    try {
      return await runRemoval(updateSlot: true, clearUserShop: true);
    } on FirebaseException catch (e) {
      if (e.code != 'not-found' && e.code != 'permission-denied') {
        print('❌ [connection removed] failed: ${e.runtimeType}');
        return _connectionChangeFromError(e, writeIssued: writeIssued);
      }
      // Fallback 1: legacy/reused slot missing — still clear user shop fields.
      try {
        return await runRemoval(updateSlot: false, clearUserShop: true);
      } on FirebaseException catch (e2) {
        if (e2.code != 'not-found' && e2.code != 'permission-denied') {
          print('❌ [connection removed] fallback failed: ${e2.runtimeType}');
          return _connectionChangeFromError(e2, writeIssued: writeIssued);
        }
      } catch (e2) {
        print('❌ [connection removed] fallback failed: ${e2.runtimeType}');
        return _connectionChangeFromError(e2, writeIssued: writeIssued);
      }
      // Fallback 2: user profile missing/legacy — still mark healthy slot removed.
      try {
        return await runRemoval(updateSlot: true, clearUserShop: false);
      } on FirebaseException catch (e3) {
        if (e3.code != 'not-found' && e3.code != 'permission-denied') {
          print('❌ [connection removed] slot fallback failed: ${e3.runtimeType}');
          return _connectionChangeFromError(e3, writeIssued: writeIssued);
        }
      } catch (e3) {
        print('❌ [connection removed] slot fallback failed: ${e3.runtimeType}');
        return _connectionChangeFromError(e3, writeIssued: writeIssued);
      }
      // Fallback 3: connection-only removal (revokes access immediately).
      return _changeConnectionOnServer(
        connectionId,
        from: 'accepted',
        to: 'removed',
        extra: {'removedAt': FieldValue.serverTimestamp()},
      );
    } catch (e) {
      print('❌ [connection removed] failed: ${e.runtimeType}');
      return _connectionChangeFromError(e, writeIssued: writeIssued);
    }
  }

  /// Why a pause / resume must not be written to [data] (the connection as
  /// read inside the transaction); null = go ahead. [paused] is the value the
  /// owner asked for, never a toggle: a row that is not accepted, or already
  /// has that value (someone else changed it), is [ConnectionChange.stateChanged];
  /// another owner or shop is [ConnectionChange.notSaved].
  static ConnectionChange? pauseWriteRefusal(
    Map<String, dynamic>? data, {
    required String ownerUid,
    required String shopId,
    required bool paused,
  }) {
    if (data == null) return ConnectionChange.stateChanged;
    if (data['ownerUid'] != ownerUid || data['ownerBusinessId'] != shopId) {
      return ConnectionChange.notSaved;
    }
    if (data['status'] != 'accepted') return ConnectionChange.stateChanged;
    // Same reading as firestore.rules: missing or bool false = not paused, so
    // a legacy null / junk value counts as paused and the owner can resume it.
    final pausedNow =
        data.containsKey('isPaused') && data['isPaused'] != false;
    if (pausedNow == paused) {
      return ConnectionChange.stateChanged;
    }
    return null;
  }

  /// Owner pauses / resumes an accepted employee: writes only `isPaused`,
  /// to the explicit value [paused]. [shopId] is the connection's
  /// `ownerBusinessId` as the card showed it. A server transaction, so
  /// offline or slow network is never a success from the cache. No write is
  /// issued after the signed-in owner or the session generation changed. A
  /// change after the write was issued may still commit it; the result is
  /// then [ConnectionChange.unknown], never a success. The owner's
  /// connections listener delivers the new value to the list.
  static Future<ConnectionChange> setEmployeePaused(
    String connectionId,
    bool paused, {
    required String shopId,
  }) async {
    final id = connectionId.trim();
    final shop = shopId.trim();
    final uid = _auth.currentUser?.uid;
    final generation = AppSession.scopeGeneration;
    if (id.isEmpty ||
        shop.isEmpty ||
        uid == null ||
        uid.isEmpty ||
        AppSession.role != 'owner' ||
        (AppSession.businessId.trim().isNotEmpty &&
            AppSession.businessId.trim() != shop)) {
      return ConnectionChange.notSaved;
    }
    bool sameSession() =>
        _auth.currentUser?.uid == uid &&
        AppSession.scopeGeneration == generation;
    final ref = _firestore.collection('connections').doc(id);
    var writeIssued = false;
    try {
      final result = await _firestore
          .runTransaction<ConnectionChange>(
            (tx) async {
              final data = (await tx.get(ref)).data();
              if (!sameSession()) return ConnectionChange.notSaved;
              final refusal = pauseWriteRefusal(
                data,
                ownerUid: uid,
                shopId: shop,
                paused: paused,
              );
              if (refusal != null) return refusal;
              writeIssued = true;
              tx.update(ref, {'isPaused': paused});
              return ConnectionChange.saved;
            },
            timeout: _connectionTimeout,
            maxAttempts: 1,
          )
          .timeout(_connectionTimeout + const Duration(seconds: 2));
      // Written, but for an owner session that no longer exists: not a success.
      if (result == ConnectionChange.saved && !sameSession()) {
        return ConnectionChange.unknown;
      }
      return result;
    } catch (e) {
      print('❌ [connection paused] failed: ${e.runtimeType}');
      return _connectionChangeFromError(e, writeIssued: writeIssued);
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
            // Owner 2026-11-07: a removed employee has no role and chooses
            // again (role page right after the notice).
            'role': 'pending',
            'connectedOwnerUid': FieldValue.delete(),
            'entitlementConnectionId': FieldValue.delete(),
            'businessId': FieldValue.delete(),
            'primaryBusinessId': FieldValue.delete(),
            'connectedBusinessId': FieldValue.delete(),
            'shopPaybirrId': FieldValue.delete(),
            'businessName': FieldValue.delete(),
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
        // One number = one role: an owner account can never accept.
        if (employeeDoc.data()?['role'] == 'owner') {
          print('❌ Owner account cannot accept');
          return InviteAnswer.refused;
        }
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

      // Owner 2026-11-07: the shop's employee limit holds at accept time.
      // The batch claims employeeSlots/{n}; rules allow n <= the shop's
      // maxEmployees (from its plan) and refuse a slot held by another live
      // employee, so two people accepting at once cannot both pass.
      final businessId = (requestData['ownerBusinessId'] as String? ?? '')
          .trim();
      if (businessId.isEmpty) return InviteAnswer.refused;
      // Task 9.5 review #4: never assign a new user paybirrId inside the
      // accept batch — only mirror an already server-confirmed ID.
      final confirmedEmpDoc =
          employeeDoc.exists &&
          !employeeDoc.metadata.isFromCache &&
          !employeeDoc.metadata.hasPendingWrites;
      final employeePaybirrId = confirmedEmpDoc
          ? (employeeDoc.data()?['paybirrId'] as String? ?? '').trim()
          : '';
      final inviteShopPaybirrId =
          (requestData['shopPaybirrId'] as String? ?? '').trim();
      final inviteShopName =
          (requestData['ownerBusinessName'] as String? ?? '').trim();
      final maxSlots = Entitlements.premium().maxEmployees;
      for (var slot = 1; slot <= maxSlots; slot++) {
        // Invitation + own profile in one atomic batch. firestore.rules
        // (R4/O106) require the profile to point at exactly this invitation.
        final batch = _firestore.batch();
        batch.update(requestRef, {
          'employeeUid': employeeUid,
          'employeeName': employeeName,
          if (PaybirrId.isValidUserId(employeePaybirrId))
            'employeePaybirrId': employeePaybirrId,
          'status': 'accepted',
          'employeeSlot': slot,
          'respondedAt': FieldValue.serverTimestamp(),
        });
        // The owner's doc is not touched: employees may not write it, and
        // the app reads the connections collection instead.
        batch.update(employeeRef, {
          'connectedOwnerUid': ownerUid,
          'entitlementConnectionId': requestId,
          'businessId': businessId,
          'connectedBusinessId': FieldValue.delete(),
          'primaryBusinessId': FieldValue.delete(),
          'shopPaybirrId': PaybirrId.isValidShopId(inviteShopPaybirrId)
              ? inviteShopPaybirrId
              : FieldValue.delete(),
          if (inviteShopName.length >= 3 && inviteShopName.length <= 100)
            'businessName': inviteShopName,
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
        batch.set(
          _firestore
              .collection('businesses')
              .doc(businessId)
              .collection('employeeSlots')
              .doc('$slot'),
          {
            'connectionId': requestId,
            'employeeUid': employeeUid,
            'employeeName': employeeName,
            'employeePhoneNumber': invitedPhone,
            if (PaybirrId.isValidUserId(employeePaybirrId))
              'employeePaybirrId': employeePaybirrId,
            'status': 'active',
            'createdAt': FieldValue.serverTimestamp(),
          },
        );
        // §19: a shop still in setup becomes active with this accept. The
        // write also orders accept and the owner's Back: whichever lands
        // second is refused (a left shop can never be joined).
        batch.update(_firestore.collection('businesses').doc(businessId), {
          'setupState': 'active',
        });
        try {
          await batch.commit().timeout(_connectionTimeout);
          print('✅ Connection accepted successfully!');
          return InviteAnswer.done;
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied') rethrow;
          print('   Employee slot $slot refused');
        }
      }
      // Every slot refused. The invitation may have been accepted from this
      // account's other device, or answered/cancelled meanwhile: only a still
      // pending invitation means the shop is full. A refused read: the
      // invitation is no longer pending and not ours (rules) = gone.
      final DocumentSnapshot<Map<String, dynamic>> after;
      try {
        after = await requestRef
            .get(const GetOptions(source: Source.server))
            .timeout(_connectionTimeout);
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        return InviteAnswer.invitationGone;
      }
      final afterData = after.data();
      if (afterData == null) return InviteAnswer.invitationGone;
      if (afterData['status'] == 'accepted' &&
          afterData['employeeUid'] == employeeUid) {
        return InviteAnswer.done;
      }
      if (afterData['status'] != 'pending') return InviteAnswer.invitationGone;
      // §19: the owner left this shop's setup (Back) before the accept.
      // Readable for the invited phone only in that case (rules).
      try {
        final shop = await _firestore
            .collection('businesses')
            .doc(businessId)
            .get(const GetOptions(source: Source.server))
            .timeout(_connectionTimeout);
        if (shopSetupStateOf(shop.data()) == ShopSetupState.abandoned) {
          return InviteAnswer.shopClosed;
        }
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
      }
      return InviteAnswer.shopFull;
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

  /// Read-only server check for an already-confirmed user `PB-XXXX-XXXX` ID.
  static Future<String> _readConfirmedUserPaybirrId(
    String uid, {
    required Duration timeout,
  }) async {
    if (uid.isEmpty) return '';
    final cached = AppSession.userPaybirrIdFor(uid);
    if (cached.isNotEmpty) return cached;
    try {
      final snap = await _firestore
          .collection('users')
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(timeout);
      if (!snap.exists ||
          snap.metadata.isFromCache ||
          snap.metadata.hasPendingWrites) {
        return '';
      }
      final id = (snap.data()?['paybirrId'] as String? ?? '').trim();
      return PaybirrId.isValidUserId(id) ? id : '';
    } catch (e) {
      print('⚠️ [_readConfirmedUserPaybirrId] failed: ${e.runtimeType}');
      return '';
    }
  }

  /// Read-only server check for an already-confirmed shop `PBS-XXXX-XXXX` ID.
  static Future<String> _readConfirmedShopPaybirrId(
    String uid,
    String businessId, {
    required Duration timeout,
  }) async {
    if (businessId.isEmpty) return '';
    final cached = AppSession.shopPaybirrIdFor(uid, businessId);
    if (cached.isNotEmpty) return cached;
    try {
      final snap = await _firestore
          .collection('businesses')
          .doc(businessId)
          .get(const GetOptions(source: Source.server))
          .timeout(timeout);
      if (!snap.exists ||
          snap.metadata.isFromCache ||
          snap.metadata.hasPendingWrites) {
        return '';
      }
      final id = (snap.data()?['paybirrId'] as String? ?? '').trim();
      return PaybirrId.isValidShopId(id) ? id : '';
    } catch (e) {
      print('⚠️ [_readConfirmedShopPaybirrId] failed: ${e.runtimeType}');
      return '';
    }
  }

  /// Task 9.5 stage 2: reads or atomically reserves+backfills the signed-in
  /// user's permanent `PB-XXXX-XXXX` support ID. Returns only a server-confirmed
  /// value (never pending/cached), and never mutates [AppSession] directly.
  static Future<String> ensureUserPaybirrId(String uid) async {
    if (uid.isEmpty) return '';
    final cached = AppSession.userPaybirrIdFor(uid);
    if (cached.isNotEmpty) return cached;
    try {
      final ref = _firestore.collection('users').doc(uid);
      final snap = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (!snap.exists ||
          snap.metadata.isFromCache ||
          snap.metadata.hasPendingWrites) {
        return '';
      }
      final existing = (snap.data()?['paybirrId'] as String? ?? '').trim();
      if (PaybirrId.isValidUserId(existing)) return existing;
      if (_auth.currentUser?.uid != uid) return '';

      for (var attempt = 0; attempt < _maxPaybirrIdAttempts; attempt++) {
        final candidate = PaybirrId.generateUserId();
        final batch = _firestore.batch();
        batch.update(ref, {
          'paybirrId': candidate,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        batch.set(_systemDoc('paybirrIds', candidate), {
          'kind': 'user',
          'targetId': uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
        try {
          await batch.commit().timeout(_connectionTimeout);
          final confirmed = await ref
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (!confirmed.exists ||
              confirmed.metadata.isFromCache ||
              confirmed.metadata.hasPendingWrites) {
            return '';
          }
          final value = (confirmed.data()?['paybirrId'] as String? ?? '').trim();
          return PaybirrId.isValidUserId(value) ? value : '';
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied' && e.code != 'already-exists') {
            rethrow;
          }
          // Another device may have already assigned an ID; read it first.
          final raced = await ref
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (!raced.exists ||
              raced.metadata.isFromCache ||
              raced.metadata.hasPendingWrites) {
            return '';
          }
          final winner = (raced.data()?['paybirrId'] as String? ?? '').trim();
          if (PaybirrId.isValidUserId(winner)) return winner;
        }
      }
      return '';
    } catch (e) {
      print('⚠️ [ensureUserPaybirrId] failed: ${e.runtimeType}');
      return '';
    }
  }

  /// Task 9.5 stage 2: reads (and for owners, atomically reserves+backfills)
  /// the shop's permanent `PBS-XXXX-XXXX` support ID. Returns only a
  /// server-confirmed value, and never mutates [AppSession] directly.
  static Future<String> ensureShopPaybirrId(
    String businessId, {
    bool canBackfill = false,
  }) async {
    if (businessId.isEmpty) return '';
    final uid = _auth.currentUser?.uid ?? '';
    final cached = AppSession.shopPaybirrIdFor(uid, businessId);
    if (cached.isNotEmpty) return cached;
    try {
      final ref = _firestore.collection('businesses').doc(businessId);
      final snap = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(_connectionTimeout);
      if (!snap.exists ||
          snap.metadata.isFromCache ||
          snap.metadata.hasPendingWrites) {
        return '';
      }
      final data = snap.data() ?? const <String, dynamic>{};
      final existing = (data['paybirrId'] as String? ?? '').trim();
      if (PaybirrId.isValidShopId(existing)) return existing;
      if (!canBackfill || uid.isEmpty || data['ownerId'] != uid) return '';

      for (var attempt = 0; attempt < _maxPaybirrIdAttempts; attempt++) {
        final candidate = PaybirrId.generateShopId();
        final batch = _firestore.batch();
        batch.update(ref, {
          'paybirrId': candidate,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        batch.set(_systemDoc('paybirrIds', candidate), {
          'kind': 'shop',
          'targetId': businessId,
          'createdAt': FieldValue.serverTimestamp(),
        });
        try {
          await batch.commit().timeout(_connectionTimeout);
          final confirmed = await ref
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (!confirmed.exists ||
              confirmed.metadata.isFromCache ||
              confirmed.metadata.hasPendingWrites) {
            return '';
          }
          final value = (confirmed.data()?['paybirrId'] as String? ?? '').trim();
          if (!PaybirrId.isValidShopId(value)) return '';
          try {
            await _firestore
                .collection('users')
                .doc(uid)
                .update({
                  'businessId': businessId,
                  'primaryBusinessId': FieldValue.delete(),
                  'connectedBusinessId': FieldValue.delete(),
                  'shopPaybirrId': value,
                  'updatedAt': FieldValue.serverTimestamp(),
                })
                .timeout(_connectionTimeout);
          } catch (e) {
            print(
              '⚠️ [ensureShopPaybirrId] user mirror failed: ${e.runtimeType}',
            );
          }
          return value;
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied' && e.code != 'already-exists') {
            rethrow;
          }
          final raced = await ref
              .get(const GetOptions(source: Source.server))
              .timeout(_connectionTimeout);
          if (!raced.exists ||
              raced.metadata.isFromCache ||
              raced.metadata.hasPendingWrites) {
            return '';
          }
          final winner = (raced.data()?['paybirrId'] as String? ?? '').trim();
          if (PaybirrId.isValidShopId(winner)) return winner;
        }
      }
      return '';
    } catch (e) {
      print('⚠️ [ensureShopPaybirrId] failed: ${e.runtimeType}');
      return '';
    }
  }
}

enum EmployeeConnectionState { connected, removed, notConnected }

/// Result of an owner's change to a connection (cancel / remove / pause).
/// [saved] the server holds the change; [notSaved] refused or never sent;
/// [stateChanged] the row was no longer in the state the owner saw, so
/// nothing was written; [unknown] it may or may not have been written.
enum ConnectionChange { saved, notSaved, stateChanged, unknown }

enum _PhoneLookup { free, self, other, limit, notEligible, checkFailed }

enum _Count { ok, limit, denied }

enum RoleChoiceState { saved, otherRole, network, refused }

/// [FirebaseService.createOwnerBusiness] could not make the role final.
class RoleLockException implements Exception {
  const RoleLockException(this.choice);
  final RoleChoice choice;
}

/// [FirebaseService.checkRoleChoice] / [FirebaseService.lockOwnerRole] result. [serverRole] is set with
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
  /// Every employee slot of the shop is taken (or the accept was refused).
  shopFull,

  /// §19: the owner went back from this shop's setup (abandoned).
  shopClosed,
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

/// §19: [FirebaseService.createOwnerBusiness] result. [active] false = the
/// shop is still in setup (no payment work yet).
class OwnerShopResult {
  const OwnerShopResult(this.businessId, {required this.active});
  final String businessId;
  final bool active;
}

/// §19: [FirebaseService.findOwnerShopOnServer] result.
class OwnerShopLookup {
  const OwnerShopLookup(this.businessId, this.businessName, this.state)
    : failed = false;
  const OwnerShopLookup.none()
    : businessId = '',
      businessName = '',
      state = ShopSetupState.abandoned,
      failed = false;
  const OwnerShopLookup.failed()
    : businessId = '',
      businessName = '',
      state = ShopSetupState.abandoned,
      failed = true;
  final String businessId;
  final String businessName;
  final ShopSetupState state;

  /// Offline / timeout / refused: nothing is known.
  final bool failed;

  bool get exists => businessId.isNotEmpty;
}
