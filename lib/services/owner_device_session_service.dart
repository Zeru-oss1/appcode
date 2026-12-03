import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import 'app_session.dart';
import 'firebase_service.dart';
import 'owner_sim_lock_service.dart';
import 'profile_fields.dart';

enum OwnerActivationOutcome { proceed, cancelledSignedOut, failed }

/// Resolved owner shop state used across OTP+PIN and Forgot-PIN recovery flows.
class ResolvedOwnerShop {
  final String businessId;
  final String businessName;
  final bool needsSetup;
  final bool failed;

  const ResolvedOwnerShop({
    required this.businessId,
    required this.businessName,
    required this.needsSetup,
    this.failed = false,
  });

  const ResolvedOwnerShop.failed()
    : businessId = '',
      businessName = '',
      needsSetup = false,
      failed = true;
}

/// Global navigator key so live owner displacement can route to [LoginPage]
/// cleanly even from nested owner pages or the PIN lock screen.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// PR 1 — Single Active Owner Device (foreground claim, migration backfill,
/// and real-time displacement watcher).
///
/// Stores active-device metadata exclusively on `_system/internal/owners/{uid}`
/// (never on `businesses/{id}`), keeping employee `hasOnly` rules intact and
/// hiding owner device metadata from employees.
class OwnerDeviceSessionService {
  OwnerDeviceSessionService._();

  static final OwnerDeviceSessionService instance =
      OwnerDeviceSessionService._();

  static const MethodChannel _encryptedPrefsChannel = MethodChannel(
    'com.example.paybirr/encrypted_prefs',
  );
  static const Duration _networkTimeout = Duration(seconds: 10);
  static const String _fallbackDeviceKeyPrefix = 'pb_fallback_owner_dev_';
  static const String _pendingOtpActivationUidKey =
      'pb_pending_owner_activation_uid';
  static final RegExp _deviceIdRegex = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _watchSub;
  String? _watchedUid;
  int? _watchedGeneration;
  bool _displacementRunning = false;
  bool _backfillAttemptedForWatch = false;
  bool _resumeCheckRunning = false;
  String? _pendingStartupDisplacedLabel;

  /// Returns and clears any displacement label recorded before [MaterialApp]
  /// finished mounting `appNavigatorKey`.
  String? consumePendingStartupDisplacedLabel() {
    final v = _pendingStartupDisplacedLabel;
    _pendingStartupDisplacedLabel = null;
    return v;
  }

  /// Marks that [uid] just completed OTP and still must pass
  /// [ensureActiveAfterOtpPin] before PIN unlock can resume capture (survives
  /// process death between OTP and PIN).
  Future<void> markPendingOtpActivation(String uid) async {
    if (uid.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingOtpActivationUidKey, uid.trim());
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] markPendingOtpActivation failed: ${e.runtimeType}',
      );
    }
  }

  Future<bool> hasPendingOtpActivation(String uid) async {
    if (uid.trim().isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_pendingOtpActivationUidKey) == uid.trim();
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] hasPendingOtpActivation failed: ${e.runtimeType}',
      );
      return false;
    }
  }

  Future<void> clearPendingOtpActivation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingOtpActivationUidKey);
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] clearPendingOtpActivation failed: ${e.runtimeType}',
      );
    }
  }

  /// Called when the app returns to foreground (e.g. tapping the background
  /// displacement notification while the Flutter engine is warm).
  Future<void> checkPendingNativeDisplacementOnResume() async {
    if (_resumeCheckRunning || _displacementRunning) return;
    _resumeCheckRunning = true;
    try {
      final label = await consumeNativeDisplacementNotice();
      if (label == null) return;
      await _handleForegroundDisplacement(label);
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] resume displacement check failed: ${e.runtimeType}',
      );
    } finally {
      _resumeCheckRunning = false;
    }
  }

  /// Pure helper (exposed for unit tests): true ONLY when the server's
  /// `activeOwnerAuthTime` is strictly newer than this token's `auth_time`.
  /// Never compares `deviceId` on equal `auth_time`, avoiding false
  /// self-displacement if a slow device ever hit a MethodChannel timeout.
  @visibleForTesting
  static bool isSessionDisplaced({
    required int? myAuthTimeSec,
    required String localDeviceId,
    required int? serverAuthTimeSec,
    required String serverDeviceId,
  }) {
    if (serverAuthTimeSec == null || serverAuthTimeSec <= 0) return false;
    if (myAuthTimeSec == null || myAuthTimeSec <= 0) return false;
    return myAuthTimeSec < serverAuthTimeSec;
  }

  @visibleForTesting
  static String sanitizeDeviceLabel(String? raw, {required bool isAmharic}) {
    final cleaned = (raw ?? '')
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      return isAmharic ? 'ሌላ ስልክ' : 'another phone';
    }
    return cleaned.length > 60 ? cleaned.substring(0, 60).trim() : cleaned;
  }

  DocumentReference<Map<String, dynamic>> _ownerPointerRef(String uid) =>
      FirebaseFirestore.instance
          .collection('_system')
          .doc('internal')
          .collection('owners')
          .doc(uid);

  /// Reads `(deviceId, deviceLabel)` from native Android `EncryptedPrefsManager`
  /// and caches `deviceId` in Dart `SharedPreferences` so slow Android Go
  /// timeouts always reuse the exact same ID.
  Future<({String deviceId, String deviceLabel})> getLocalDeviceIdentity(
    String uid,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_fallbackDeviceKeyPrefix$uid';
    final cachedId = (prefs.getString(key) ?? '').trim();
    try {
      final res = await _encryptedPrefsChannel
          .invokeMapMethod<String, dynamic>('getOwnerDeviceIdentity', {
            'uid': uid,
          })
          .timeout(const Duration(seconds: 4));
      final id = (res?['deviceId'] as String? ?? '').trim();
      final label = (res?['deviceLabel'] as String? ?? '').trim();
      if (_deviceIdRegex.hasMatch(id)) {
        if (cachedId != id) {
          await prefs.setString(key, id);
        }
        return (
          deviceId: id,
          deviceLabel: sanitizeDeviceLabel(label, isAmharic: false),
        );
      }
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] native identity fallback: ${e.runtimeType}',
      );
    }
    var saved = cachedId;
    if (!_deviceIdRegex.hasMatch(saved)) {
      final rng = Random.secure();
      final hex = List<String>.generate(
        28,
        (_) => rng.nextInt(16).toRadixString(16),
      ).join();
      saved = 'dev_$hex';
      await prefs.setString(key, saved);
    }
    return (deviceId: saved, deviceLabel: 'Android Phone');
  }

  /// Shared helper for `ExistingUserPinScreen` and `ForgotPinScreen` (Finding 9):
  /// resolves the owner's `businessId`, `businessName`, and `needsSetup` state
  /// from profile + server before asking for takeover confirmation.
  Future<ResolvedOwnerShop> resolveOwnerShopForLogin({
    required String uid,
    required Map<String, dynamic> profile,
    required bool keepLocalShop,
  }) async {
    var candidateBusinessId = ProfileFields.businessId(
      profile,
      fallback: keepLocalShop ? AppSession.businessId : '',
    );
    var candidateBusinessName = ProfileFields.nonEmptyOr(
      profile['businessName'],
      keepLocalShop ? AppSession.businessName : '',
    );
    if (candidateBusinessId.isNotEmpty) {
      return ResolvedOwnerShop(
        businessId: candidateBusinessId,
        businessName: candidateBusinessName,
        needsSetup: keepLocalShop ? AppSession.shopSetupOpen : false,
      );
    }
    final shop = await FirebaseService.findOwnerShopOnServer(uid);
    if (shop.failed) return const ResolvedOwnerShop.failed();
    if (shop.exists && shop.state == ShopSetupState.active) {
      candidateBusinessId = shop.businessId;
      if (candidateBusinessName.isEmpty) {
        candidateBusinessName = shop.businessName;
      }
      return ResolvedOwnerShop(
        businessId: candidateBusinessId,
        businessName: candidateBusinessName,
        needsSetup: false,
      );
    }
    if (shop.exists && shop.state == ShopSetupState.setup) {
      candidateBusinessId = shop.businessId;
      if (candidateBusinessName.isEmpty) {
        candidateBusinessName = shop.businessName;
      }
    }
    return ResolvedOwnerShop(
      businessId: candidateBusinessId,
      businessName: candidateBusinessName,
      needsSetup: true,
    );
  }

  /// Extracts Firebase ID token `auth_time` in integer Unix seconds.
  Future<int?> getTokenAuthTimeSeconds(
    User user, {
    bool forceRefresh = false,
  }) async {
    final token = await user
        .getIdTokenResult(forceRefresh)
        .timeout(_networkTimeout);
    final claimVal = token.claims?['auth_time'];
    if (claimVal is int && claimVal > 0) return claimVal;
    if (claimVal is num && claimVal > 0) return claimVal.toInt();
    final dt = token.authTime;
    if (dt != null) {
      final sec = dt.millisecondsSinceEpoch ~/ 1000;
      if (sec > 0) return sec;
    }
    return null;
  }

  /// Returns non-empty device label if native background `OfferPublisher`
  /// stopped capture due to takeover while the Flutter UI was closed.
  Future<String?> consumeNativeDisplacementNotice() async {
    try {
      final label = await _encryptedPrefsChannel
          .invokeMethod<String>('consumeDisplacementNotice')
          .timeout(const Duration(seconds: 3));
      final trimmed = (label ?? '').trim();
      return trimmed.isEmpty ? null : trimmed;
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] consumeDisplacementNotice skipped: ${e.runtimeType}',
      );
      return null;
    }
  }

  Future<void> clearNativeDisplacementNotice() async {
    try {
      await _encryptedPrefsChannel
          .invokeMethod<bool>('clearDisplacementNotice')
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] clearDisplacementNotice skipped: ${e.runtimeType}',
      );
    }
  }

  /// Builds the 4 active-owner fields for `FirebaseService.createOwnerBusiness`
  /// when creating a brand-new shop so single-device protection starts at once.
  Future<Map<String, dynamic>> buildInitialPointerFields(
    String ownerUid,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != ownerUid) return const {};
      final authTime = await getTokenAuthTimeSeconds(user, forceRefresh: false);
      if (authTime == null || authTime <= 0) return const {};
      final identity = await getLocalDeviceIdentity(ownerUid);
      return {
        'activeOwnerAuthTime': authTime,
        'activeOwnerDeviceId': identity.deviceId,
        'activeOwnerDeviceLabel': identity.deviceLabel,
        'activeOwnerActivatedAt': FieldValue.serverTimestamp(),
      };
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] initial pointer fields skipped: ${e.runtimeType}',
      );
      return const {};
    }
  }

  /// Requirement 3: called right after OTP + PIN succeeds for an owner.
  /// If another phone is currently active, asks for explicit confirmation.
  /// Choosing `[ተወው]` immediately runs `signOutFully(clearRememberedPhone: true)`
  /// without touching the existing active phone.
  Future<OwnerActivationOutcome> ensureActiveAfterOtpPin(
    BuildContext context, {
    required bool isAmharic,
    String knownBusinessId = '',
  }) async {
    final outcome = await _ensureActiveAfterOtpPin(
      context,
      isAmharic: isAmharic,
      knownBusinessId: knownBusinessId,
    );
    // PR 2: this phone is now the active owner phone → register its SIMs.
    if (outcome == OwnerActivationOutcome.proceed && context.mounted) {
      await OwnerSimLockService.instance.enrolAfterOtpPin(
        context,
        isAmharic: isAmharic,
      );
    }
    return outcome;
  }

  Future<OwnerActivationOutcome> _ensureActiveAfterOtpPin(
    BuildContext context, {
    required bool isAmharic,
    String knownBusinessId = '',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return OwnerActivationOutcome.failed;
    final uid = user.uid;

    try {
      final authTime = await getTokenAuthTimeSeconds(user, forceRefresh: true);
      if (authTime == null || authTime <= 0) {
        return OwnerActivationOutcome.failed;
      }
      final identity = await getLocalDeviceIdentity(uid);
      final ref = _ownerPointerRef(uid);
      final snap = await ref
          .get(const GetOptions(source: Source.server))
          .timeout(_networkTimeout);

      if (!snap.exists) {
        // Brand-new owner who has not created a shop yet: `createOwnerBusiness`
        // creates `_system/internal/owners/{uid}` atomically with the shop.
        if (knownBusinessId.trim().isEmpty) {
          await clearPendingOtpActivation();
          await clearNativeDisplacementNotice();
          return OwnerActivationOutcome.proceed;
        }
        // Legacy active shop missing its pointer document: create pointer +
        // active device fields together.
        await ref
            .set({
              'businessId': knownBusinessId.trim(),
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
              'activeOwnerAuthTime': authTime,
              'activeOwnerDeviceId': identity.deviceId,
              'activeOwnerDeviceLabel': identity.deviceLabel,
              'activeOwnerActivatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_networkTimeout);
        await clearPendingOtpActivation();
        await clearNativeDisplacementNotice();
        return OwnerActivationOutcome.proceed;
      }

      final data = snap.data() ?? const <String, dynamic>{};
      final prevAuthTime = (data['activeOwnerAuthTime'] as num?)?.toInt();
      final prevDeviceId = (data['activeOwnerDeviceId'] as String? ?? '')
          .trim();
      final prevLabel = sanitizeDeviceLabel(
        data['activeOwnerDeviceLabel'] as String?,
        isAmharic: isAmharic,
      );

      // Idempotent retry in the exact same OTP session on this exact phone.
      if (prevAuthTime == authTime && prevDeviceId == identity.deviceId) {
        await clearPendingOtpActivation();
        await clearNativeDisplacementNotice();
        return OwnerActivationOutcome.proceed;
      }

      // Check stale OTP BEFORE showing the confirmation dialog (Finding 10):
      // if another phone already completed a newer/same-second OTP, sign out
      // cleanly right away instead of asking the user to confirm first.
      if (prevAuthTime != null && authTime <= prevAuthTime) {
        await clearPendingOtpActivation();
        await AppSession.signOutFully(clearRememberedPhone: true);
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => LoginPage(displacedByDeviceLabel: prevLabel),
            ),
            (route) => false,
          );
        }
        return OwnerActivationOutcome.cancelledSignedOut;
      }

      final otherDeviceActive =
          prevAuthTime != null &&
          prevAuthTime > 0 &&
          prevDeviceId.isNotEmpty &&
          prevDeviceId != identity.deviceId;

      if (otherDeviceActive) {
        if (!context.mounted) return OwnerActivationOutcome.failed;
        final confirmed = await _showTakeoverConfirmDialog(
          context,
          deviceLabel: prevLabel,
          isAmharic: isAmharic,
        );
        if (!confirmed) {
          await clearPendingOtpActivation();
          await AppSession.signOutFully(clearRememberedPhone: true);
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginPage()),
              (route) => false,
            );
          }
          return OwnerActivationOutcome.cancelledSignedOut;
        }
      }

      try {
        await ref
            .update({
              'activeOwnerAuthTime': authTime,
              'activeOwnerDeviceId': identity.deviceId,
              'activeOwnerDeviceLabel': identity.deviceLabel,
              'activeOwnerActivatedAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_networkTimeout);
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') {
          // Another phone claimed with a newer OTP while the dialog was open.
          String winningLabel = prevLabel;
          try {
            final latest = await ref
                .get(const GetOptions(source: Source.server))
                .timeout(const Duration(seconds: 5));
            final latestAuth = (latest.data()?['activeOwnerAuthTime'] as num?)
                ?.toInt();
            if (latestAuth != null && latestAuth >= authTime) {
              winningLabel = sanitizeDeviceLabel(
                latest.data()?['activeOwnerDeviceLabel'] as String?,
                isAmharic: isAmharic,
              );
              await clearPendingOtpActivation();
              await AppSession.signOutFully(clearRememberedPhone: true);
              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) =>
                        LoginPage(displacedByDeviceLabel: winningLabel),
                  ),
                  (route) => false,
                );
              }
              return OwnerActivationOutcome.cancelledSignedOut;
            }
          } catch (reReadErr) {
            debugPrint(
              '[OwnerDeviceSession] race re-read failed: ${reReadErr.runtimeType}',
            );
          }
        }
        rethrow;
      }
      await clearPendingOtpActivation();
      await clearNativeDisplacementNotice();
      return OwnerActivationOutcome.proceed;
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] ensureActiveAfterOtpPin failed: ${e.runtimeType}',
      );
      return OwnerActivationOutcome.failed;
    }
  }

  Future<bool> _showTakeoverConfirmDialog(
    BuildContext context, {
    required String deviceLabel,
    required bool isAmharic,
  }) async {
    final choice = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'በሌላ ስልክ ገብተዋል' : 'Signed in on another phone',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          isAmharic
              ? 'አስቀድሞ በሌላ ስልክ ($deviceLabel) ላይ ገብተዋል። ይህን ስልክ ንቁ ማድረግ ይፈልጋሉ? ሌላው ስልክ ንቁነቱን ያጣል።'
              : 'You are already signed in on another phone ($deviceLabel). Make this phone active? The other phone will lose active access.',
          style: const TextStyle(fontSize: 14, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              isAmharic ? 'ተወው' : 'Cancel',
              style: const TextStyle(
                color: AppColors.greyDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              isAmharic ? 'ይህን ስልክ ንቁ አድርግ' : 'Activate this phone',
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return choice == true;
  }

  /// Attaches 1 real-time listener on `_system/internal/owners/{uid}` for the
  /// signed-in owner. Handles both:
  /// - Silent migration backfill for pre-existing shops without `activeOwnerAuthTime`.
  /// - Immediate capture stop + `signOutFully` + redirect to `LoginPage` when
  ///   another phone becomes active.
  void startWatchingActiveDevice() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        AppSession.signedOutOnDevice ||
        AppSession.role != 'owner' ||
        AppSession.businessId.isEmpty) {
      return;
    }
    final uid = user.uid;
    final generation = AppSession.scopeGeneration;
    if (_watchSub != null &&
        _watchedUid == uid &&
        _watchedGeneration == generation) {
      return;
    }
    stopWatching();
    _watchedUid = uid;
    _watchedGeneration = generation;
    _backfillAttemptedForWatch = false;

    _watchSub = _ownerPointerRef(uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snap) {
            unawaited(_onOwnerPointerSnapshot(snap, uid, generation));
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint(
              '[OwnerDeviceSession] watch error: ${error.runtimeType}',
            );
          },
        );
  }

  void stopWatching() {
    final sub = _watchSub;
    _watchSub = null;
    _watchedUid = null;
    _watchedGeneration = null;
    _backfillAttemptedForWatch = false;
    if (sub != null) {
      unawaited(
        sub.cancel().catchError((Object e) {
          debugPrint(
            '[OwnerDeviceSession] watch cancel error: ${e.runtimeType}',
          );
        }),
      );
    }
  }

  Future<void> _onOwnerPointerSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snap,
    String expectedUid,
    int expectedGeneration,
  ) async {
    if (_displacementRunning) return;
    if (AppSession.scopeGeneration != expectedGeneration) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != expectedUid || AppSession.role != 'owner') {
      return;
    }
    // Act only on server-confirmed snapshots so offline cache never triggers a
    // false sign-out or premature backfill.
    if (snap.metadata.isFromCache || snap.metadata.hasPendingWrites) return;

    final data = snap.data();
    final serverAuthTime = (data?['activeOwnerAuthTime'] as num?)?.toInt();
    final serverDeviceId = (data?['activeOwnerDeviceId'] as String? ?? '')
        .trim();

    // Migration backfill for pre-existing shops without activeOwnerAuthTime.
    if (serverAuthTime == null || serverAuthTime <= 0) {
      if (!_backfillAttemptedForWatch && AppSession.businessId.isNotEmpty) {
        _backfillAttemptedForWatch = true;
        await _backfillExistingOwnerIfUnset(
          user: user,
          pointerExists: snap.exists,
          businessId: AppSession.businessId,
        );
      }
      return;
    }

    try {
      final myAuthTime = await getTokenAuthTimeSeconds(
        user,
        forceRefresh: false,
      );
      final identity = await getLocalDeviceIdentity(expectedUid);
      if (AppSession.scopeGeneration != expectedGeneration) return;

      if (isSessionDisplaced(
        myAuthTimeSec: myAuthTime,
        localDeviceId: identity.deviceId,
        serverAuthTimeSec: serverAuthTime,
        serverDeviceId: serverDeviceId,
      )) {
        final isAmharic = AppSession.language != 'English';
        final label = sanitizeDeviceLabel(
          data?['activeOwnerDeviceLabel'] as String?,
          isAmharic: isAmharic,
        );
        await _handleForegroundDisplacement(label);
      }
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] snapshot check failed: ${e.runtimeType}',
      );
    }
  }

  Future<void> _backfillExistingOwnerIfUnset({
    required User user,
    required bool pointerExists,
    required String businessId,
  }) async {
    try {
      final authTime = await getTokenAuthTimeSeconds(user, forceRefresh: false);
      if (authTime == null || authTime <= 0) return;
      final identity = await getLocalDeviceIdentity(user.uid);
      final ref = _ownerPointerRef(user.uid);
      if (pointerExists) {
        await ref
            .update({
              'activeOwnerAuthTime': authTime,
              'activeOwnerDeviceId': identity.deviceId,
              'activeOwnerDeviceLabel': identity.deviceLabel,
              'activeOwnerActivatedAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_networkTimeout);
      } else {
        await ref
            .set({
              'businessId': businessId,
              'createdAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
              'activeOwnerAuthTime': authTime,
              'activeOwnerDeviceId': identity.deviceId,
              'activeOwnerDeviceLabel': identity.deviceLabel,
              'activeOwnerActivatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_networkTimeout);
      }
      debugPrint('[OwnerDeviceSession] backfilled activeOwnerAuthTime');
    } catch (e) {
      // Offline or raced with another phone's claim (snapshot listener will
      // immediately deliver the winning server document).
      debugPrint('[OwnerDeviceSession] backfill skipped: ${e.runtimeType}');
    }
  }

  Future<void> _handleForegroundDisplacement(String deviceLabel) async {
    if (_displacementRunning) return;
    _displacementRunning = true;
    try {
      stopWatching();
      await clearNativeDisplacementNotice();
      final res = await AppSession.signOutFully(clearRememberedPhone: true);
      if (!res.firebaseSignedOut) {
        debugPrint(
          '[OwnerDeviceSession] displacement signOutFully retry needed',
        );
      }
      final nav = appNavigatorKey.currentState;
      if (nav != null) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => LoginPage(displacedByDeviceLabel: deviceLabel),
          ),
          (route) => false,
        );
      } else {
        // MaterialApp has not mounted yet: keep the label so startup routing
        // opens LoginPage(displacedByDeviceLabel: deviceLabel) instead of a
        // plain LoginPage.
        _pendingStartupDisplacedLabel = deviceLabel;
      }
    } catch (e) {
      debugPrint(
        '[OwnerDeviceSession] foreground displacement failed: ${e.runtimeType}',
      );
    } finally {
      _displacementRunning = false;
    }
  }
}
