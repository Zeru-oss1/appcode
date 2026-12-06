// TODO: Replace SharedPreferences with Firebase Auth/Firestore later.

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'employee_entitlement_scope.dart';
import 'employee_confirmed_history.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'entitlements_service.dart';
import 'firebase_service.dart' as fb;
import 'paybirr_id.dart';
import 'payment_limit_service.dart';
import '../models/entitlements.dart';
import 'owner_device_session_service.dart';
import 'payment_messages_service.dart';
import 'pin_service.dart';
import 'plan_hint.dart';

/// Result of [AppSession.signOutFully] (G1 / O12).
///
/// - firebaseSignedOut=false → nothing changed locally; the user is still signed in.
/// - firebaseSignedOut=true, localCleanupComplete=false → the user IS signed out and
///   capture is blocked (no auth → native gate fails closed); native scope cleanup is
///   retried on the next app start.
class FullSignOutResult {
  final bool firebaseSignedOut;
  final bool localCleanupComplete;

  const FullSignOutResult({
    required this.firebaseSignedOut,
    required this.localCleanupComplete,
  });
}

/// AppSession — single source of truth for all session/user data.
///
/// Pure data/service class — no BuildContext, Navigator, Widgets, or UI here.
class AppSession {
  AppSession._();

  // ─── SharedPreferences keys ────────────────────────────────────────────────
  static const keyLanguage = 'language';
  static const keyFullName = 'full_name';
  static const keyPhoneNumber = 'phone_number';
  static const keyAuthUid =
      'auth_uid'; // NEW: Firebase Auth UID (primary identifier)
  // PIN removed - now in secure storage (PinService)
  static const keyRole = 'role';
  static const keyBusinessName = 'business_name';
  static const keyBusinessId =
      'business_id'; // NEW: For Firebase tenant isolation
  static const keyUserPaybirrId = 'user_paybirr_id';
  static const keyUserPaybirrIdUid = 'user_paybirr_id_uid';
  static const keyShopPaybirrId = 'shop_paybirr_id';
  static const keyShopPaybirrIdUid = 'shop_paybirr_id_uid';
  static const keyShopPaybirrIdBusinessId = 'shop_paybirr_id_business_id';
  static const keyEmployeeName = 'employee_name';
  static const keyIsPremium = 'is_premium';
  static const keyShopSetupOpen = 'shop_setup_open';
  static const keySignedOutOnDevice = 'signed_out_on_device';
  static const keyEmployeeConfirmedUid = 'employee_confirmed_uid';
  static const keyEmployeeConfirmedShop = 'employee_confirmed_shop';
  static const keyEmployeePhoneSynced = 'employee_phone_synced_v1';
  static bool _trustedExitInProgress = false;
  /// True while UI is behind PIN from [lockApp] (not sign-out).
  static bool uiLocked = false;
  static String _employeeConfirmedUid = '';
  static String _employeeConfirmedShop = '';
  static String _employeePhoneSynced = '';

  // ─── In-memory session values ──────────────────────────────────────────────
  static String language = 'English';
  static String fullName = '';
  static String phoneNumber = '';
  static String authUid = ''; // NEW: Firebase Auth UID (primary identifier)
  // PIN removed - use PinService instead
  static String role = '';
  static String businessName = '';
  static String businessId = ''; // NEW: Cached business_id from Firestore
  // Bound to the exact uid (and businessId for shop ID) they were confirmed
  // for on the server — never returned for another account or shop.
  static String _userPaybirrId = '';
  static String _userPaybirrIdUid = '';
  static String _shopPaybirrId = '';
  static String _shopPaybirrIdUid = '';
  static String _shopPaybirrIdBusinessId = '';

  static String userPaybirrIdFor(String uid) =>
      uid.isNotEmpty &&
          _userPaybirrIdUid == uid &&
          PaybirrId.isValidUserId(_userPaybirrId)
      ? _userPaybirrId
      : '';

  static String shopPaybirrIdFor(String uid, String bid) =>
      uid.isNotEmpty &&
          bid.isNotEmpty &&
          _shopPaybirrIdUid == uid &&
          _shopPaybirrIdBusinessId == bid &&
          PaybirrId.isValidShopId(_shopPaybirrId)
      ? _shopPaybirrId
      : '';

  /// Persists a server-confirmed user PayBirr ID only if [generation] and
  /// [uid] still match the active session. Does not call full [save()].
  static Future<void> cacheUserPaybirrId(
    String uid,
    String id, {
    required int generation,
  }) async {
    if (uid.isEmpty || !PaybirrId.isValidUserId(id)) return;
    if (generation != scopeGeneration || authUid != uid) return;
    if (_userPaybirrId == id && _userPaybirrIdUid == uid) return;
    _userPaybirrId = id;
    _userPaybirrIdUid = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != scopeGeneration || authUid != uid) return;
      await prefs.setString(keyUserPaybirrId, id);
      await prefs.setString(keyUserPaybirrIdUid, uid);
    } catch (e) {
      debugPrint('[AppSession] cacheUserPaybirrId failed: ${e.runtimeType}');
    }
  }

  /// Persists a server-confirmed shop PayBirr ID only if [generation], [uid],
  /// and [bid] still match the active session. Does not call full [save()].
  static Future<void> cacheShopPaybirrId(
    String uid,
    String bid,
    String id, {
    required int generation,
  }) async {
    if (uid.isEmpty || bid.isEmpty || !PaybirrId.isValidShopId(id)) return;
    if (generation != scopeGeneration ||
        authUid != uid ||
        businessId != bid) {
      return;
    }
    if (_shopPaybirrId == id &&
        _shopPaybirrIdUid == uid &&
        _shopPaybirrIdBusinessId == bid) {
      return;
    }
    _shopPaybirrId = id;
    _shopPaybirrIdUid = uid;
    _shopPaybirrIdBusinessId = bid;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != scopeGeneration ||
          authUid != uid ||
          businessId != bid) {
        return;
      }
      await prefs.setString(keyShopPaybirrId, id);
      await prefs.setString(keyShopPaybirrIdUid, uid);
      await prefs.setString(keyShopPaybirrIdBusinessId, bid);
    } catch (e) {
      debugPrint('[AppSession] cacheShopPaybirrId failed: ${e.runtimeType}');
    }
  }

  static void clearShopPaybirrId() {
    _shopPaybirrId = '';
    _shopPaybirrIdUid = '';
    _shopPaybirrIdBusinessId = '';
    unawaited(
      SharedPreferences.getInstance().then((prefs) async {
        await prefs.remove(keyShopPaybirrId);
        await prefs.remove(keyShopPaybirrIdUid);
        await prefs.remove(keyShopPaybirrIdBusinessId);
      }).catchError((Object e) {
        debugPrint('[AppSession] clearShopPaybirrId failed: ${e.runtimeType}');
      }),
    );
  }

  static void _clearAllPaybirrIdsMemory() {
    _userPaybirrId = '';
    _userPaybirrIdUid = '';
    _shopPaybirrId = '';
    _shopPaybirrIdUid = '';
    _shopPaybirrIdBusinessId = '';
  }
  /// §19: [businessId] names a shop still in setup (invitations only, no
  /// payment work). Cleared when the shop becomes active or is left.
  static bool shopSetupOpen = false;
  static bool signedOutOnDevice = false;
  static String employeeName = '';

  // Legacy default only; owner premium UI reads EntitlementsService.
  static bool isPremium = false;

  // ─── G1 / O12 capture scope ────────────────────────────────────────────────────
  /// Incremented on every identity teardown (full sign-out, account switch,
  /// account deletion). An async scope bind that started under an older value is
  /// stale and must not write anything (stale-callback protection).
  static int scopeGeneration = 0;

  static const MethodChannel _nativeChannel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );
  static const int _maxNativeCleanupAttempts = 3;
  static const MethodChannel _simLockChannel = MethodChannel(
    'com.example.paybirr/sim_lock',
  );
  static const Duration _scopeRecoveryTimeout = Duration(seconds: 10);

  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _employeeScopeSubscription;
  static Future<bool>? _employeeScopeBinding;
  static final _employeeScopeRetryWatch = Stopwatch();
  static const _employeeScopeRetryGap = Duration(seconds: 3);
  static const _employeeScopeLossGap = Duration(seconds: 30);
  static final _employeeScopeLossWatch = Stopwatch();
  static (String, int)? _employeeScopeLossKey;
  static fb.EmployeeConnectionCheck? _employeeConnectionResult;
  static Map<String, String>? _employeeOwnerContact;
  static String? _employeeScopeUid;
  static int _employeeScopeToken = 0;
  static String? _employeeScopeBusinessId;
  static int? _employeeScopeGeneration;
  static int? _employeeScopeDeniedGeneration;
  static final _employeeHistory = EmployeeConfirmedHistory.instance;
  static StreamSubscription<Entitlements>? _employeeHistoryPlanSubscription;

  static bool get employeeScopeDenied =>
      _employeeScopeDeniedGeneration == scopeGeneration;

  static void _rememberEmployeeConfirmedShop(String uid, String shop) {
    if (uid.isEmpty || shop.isEmpty) return;
    if (_employeeConfirmedUid == uid && _employeeConfirmedShop == shop) return;
    _employeeConfirmedUid = uid;
    _employeeConfirmedShop = shop;
    unawaited(
      SharedPreferences.getInstance().then((prefs) async {
        await prefs.setString(keyEmployeeConfirmedUid, uid);
        await prefs.setString(keyEmployeeConfirmedShop, shop);
      }).catchError((Object e) {
        debugPrint('[AppSession] confirmed shop save failed: ${e.runtimeType}');
      }),
    );
  }

  static void _clearEmployeeConfirmedShop() {
    _employeeConfirmedUid = '';
    _employeeConfirmedShop = '';
    _employeePhoneSynced = '';
    unawaited(
      SharedPreferences.getInstance().then((prefs) async {
        await prefs.remove(keyEmployeeConfirmedUid);
        await prefs.remove(keyEmployeeConfirmedShop);
        await prefs.remove(keyEmployeePhoneSynced);
      }).catchError((Object e) {
        debugPrint('[AppSession] confirmed shop clear failed: ${e.runtimeType}');
      }),
    );
  }

  static String _cachedEmployeeShopFor(String uid) {
    if (uid.isEmpty) return '';
    if (_employeeConfirmedUid == uid && _employeeConfirmedShop.isNotEmpty) {
      return _employeeConfirmedShop;
    }
    return EntitlementsService().rememberedEmployeeBusinessId(uid) ?? '';
  }

  /// Opens the employee's device-local confirmed history offline (read-only)
  /// for their last server-confirmed shop while online shop verification is
  /// unavailable or still running. Never grants requests or writes.
  static void ensureCachedEmployeeHistory() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null ||
        !_isCurrentEmployee(uid) ||
        uiLocked ||
        employeeScopeDenied ||
        employeeScopeIsLive) {
      return;
    }
    final shop = _cachedEmployeeShopFor(uid);
    if (shop.isEmpty) return;
    final plans = EntitlementsService();
    if (plans.hasTerminalPlanFailureFor(shop)) return;
    _employeeHistory.bindOffline(
      EmployeeHistoryScope(uid, shop, scopeGeneration, verified: false),
      authorized: () =>
          _isCurrentEmployee(uid) &&
          !uiLocked &&
          !employeeScopeDenied &&
          !plans.hasTerminalPlanFailureFor(shop),
    );
  }

  static void _denyEmployeeScope({bool revoked = false}) {
    _employeeScopeDeniedGeneration = scopeGeneration;
    // Only a confirmed revocation (or logout / account switch, which stop the
    // scope) clears the pause; an uncertain denial keeps the server's last word.
    if (!keepsPauseOnDeny(
      revoked: revoked,
      pausedKey: _employeePausedKey,
      scopeUid: _employeeScopeUid,
      generation: scopeGeneration,
    )) {
      _clearEmployeePaused();
    }
    EntitlementsService().forgetEmployeeHint();
    if (revoked) {
      _clearEmployeeConfirmedShop();
      unawaited(_employeeHistory.eraseDeviceHistory());
    }
  }

  /// O131: bumped when the live invitation listener says this employee's
  /// accepted invitation ended or is no longer his (removed by the owner,
  /// refused by the rules, stream closed). The employee screen then asks the
  /// server once and shows the notice — so a pull-to-refresh need not ask.
  static final ValueNotifier<int> employeeScopeLost = ValueNotifier<int>(0);

  /// Current server-confirmed shop ID for the signed-in employee, or `''`.
  /// Notifies eager tabs (e.g. `EmployeeMorePage` inside `IndexedStack`) as
  /// soon as the employee scope binds or drops.
  static final ValueNotifier<String> employeeBoundBusinessId =
      ValueNotifier<String>('');

  /// Step 7: the owner paused this employee (`isPaused == true` on his own
  /// connection document). Fed only by the server-confirmed first document
  /// and the existing live invitation listener — no extra read or listener —
  /// and back to `false` whenever the employee scope stops.
  static final ValueNotifier<bool> employeePaused = ValueNotifier<bool>(false);

  // Whose pause is shown: lets a re-bind of the same account keep it while
  // offline, but never another account or session generation.
  static (String, int)? _employeePausedKey;

  static void _clearEmployeePaused() {
    _employeePausedKey = null;
    if (employeePaused.value) employeePaused.value = false;
  }

  /// An uncertain denial keeps the pause only for the same account and
  /// session generation the pause was confirmed for.
  @visibleForTesting
  static bool keepsPauseOnDeny({
    required bool revoked,
    required (String, int)? pausedKey,
    required String? scopeUid,
    required int generation,
  }) =>
      !revoked &&
      pausedKey != null &&
      scopeUid != null &&
      pausedKey == (scopeUid, generation);

  /// Test seams: bind a paused scope for [uid] and run a denial.
  @visibleForTesting
  static void debugBindPausedScope(String uid) {
    _employeeScopeUid = uid;
    _employeePausedKey = (uid, scopeGeneration);
    employeePaused.value = true;
  }

  @visibleForTesting
  static void debugDenyEmployeeScope({bool revoked = false}) =>
      _denyEmployeeScope(revoked: revoked);

  @visibleForTesting
  static void debugStopEmployeeScope({bool keepPaused = false}) =>
      _stopEmployeeEntitlementScope(keepPaused: keepPaused);

  /// Same reading as firestore.rules: only a missing field or a bool `false`
  /// is "not paused"; `true`, null or any other value is paused.
  static bool pausedFromConnection(Map<String, dynamic>? data) =>
      data != null && data.containsKey('isPaused') && data['isPaused'] != false;

  /// Contact is derived from the same verified invitation as the employee
  /// scope; it is not a second cache or an authorization decision.
  static Map<String, String>? get employeeOwnerContact =>
      employeeScopeIsLive ? _employeeOwnerContact : null;

  static Future<fb.EmployeeConnectionCheck?> checkEmployeeConnection(String uid) async {
    if (!_isCurrentEmployee(uid)) return null;
    final pending = ensureEmployeeEntitlementScope();
    final token = _employeeScopeToken;
    await pending;
    return token == _employeeScopeToken && _isCurrentEmployee(uid)
        ? _employeeConnectionResult : null;
  }

  static bool _isCurrentEmployee(String uid) => uid.isNotEmpty &&
      !signedOutOnDevice && role == 'employee' && authUid == uid &&
      FirebaseAuth.instance.currentUser?.uid == uid;

  static void _publishEmployeeContact(
    EmployeeEntitlementScope scope,
    Map<String, dynamic> data,
  ) {
    String text(String key) => data[key] is String ? (data[key] as String).trim() : '';
    final contact = fb.EmployeeConnectionCheck(
      fb.EmployeeConnectionState.connected,
      ownerName: text('ownerName'),
      ownerPhoneNumber: text('ownerPhoneNumber'),
      ownerBusinessName: text('ownerBusinessName'),
    );
    _employeeConnectionResult = contact;
    final paused = pausedFromConnection(data);
    final pausedUid = _employeeScopeUid;
    _employeePausedKey =
        paused && pausedUid != null ? (pausedUid, scopeGeneration) : null;
    employeePaused.value = paused;
    _employeeOwnerContact = Map.unmodifiable({
      'ownerName': contact.ownerName,
      'ownerPhoneNumber': contact.ownerPhoneNumber,
      'ownerBusinessName': contact.ownerBusinessName,
      'connectionId': scope.connectionId,
      'ownerUid': scope.ownerUid,
      'ownerBusinessId': scope.businessId,
    });
  }

  /// O131: true while the invitation listener of the signed-in employee and
  /// his bound shop is attached. Only then is a removal told without a read.
  static bool get employeeScopeIsLive {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      return role == 'employee' &&
          uid != null &&
          _isCurrentEmployee(uid) &&
          _employeeScopeSubscription != null &&
          _employeeScopeUid == uid &&
          _employeeScopeGeneration == scopeGeneration &&
          businessId.isNotEmpty &&
          _employeeScopeBusinessId == businessId;
    } catch (e) {
      debugPrint('[AppSession] employee scope state failed: ${e.runtimeType}');
      return false;
    }
  }

  // The live invitation ended: stop first (so [employeeScopeIsLive] is
  // already false), then tell the employee screen.
  static void _employeeScopeEnded({bool revoked = false}) {
    final uid = _employeeScopeUid;
    final lossKey = uid == null ? null : (uid, scopeGeneration);
    final repeatedUncertainLoss = !revoked && lossKey != null &&
        lossKey == _employeeScopeLossKey && _employeeScopeLossWatch.isRunning &&
        _employeeScopeLossWatch.elapsed < _employeeScopeLossGap;
    // An uncertain loss (network, refused read) keeps the last server-confirmed
    // pause; a revoked invitation does not.
    _stopEmployeeEntitlementScope(keepPaused: !revoked);
    if (!revoked && lossKey != null) {
      _employeeScopeLossKey = lossKey;
      _employeeScopeLossWatch..reset()..start();
      if (repeatedUncertainLoss) {
        // If a server query succeeds but attaching the live watch keeps
        // failing, an automatic check must not start another read loop.
        _employeeScopeUid = lossKey.$1;
        _employeeScopeGeneration = lossKey.$2;
        _employeeScopeBinding = Future<bool>.value(false);
        _employeeScopeRetryWatch..reset()..start();
      }
    }
    if (revoked) {
      _clearEmployeeConfirmedShop();
      unawaited(_employeeHistory.eraseDeviceHistory());
    }
    EntitlementsService().stop();
    // O134: the invitation ended — its remembered plan must not show again.
    EntitlementsService().forgetEmployeeHint();
    employeeScopeLost.value++;
  }

  static void _stopEmployeeEntitlementScope({bool keepPaused = false}) {
    ++_employeeScopeToken;
    _employeeScopeBinding = null;
    _employeeScopeRetryWatch..stop()..reset();
    _employeeConnectionResult = null;
    _employeeOwnerContact = null;
    _employeeScopeUid = null;
    _employeeScopeBusinessId = null;
    _employeeScopeGeneration = null;
    final subscription = _employeeScopeSubscription;
    _employeeScopeSubscription = null;
    _employeeHistory.detach();
    final planSubscription = _employeeHistoryPlanSubscription;
    _employeeHistoryPlanSubscription = null;
    if (planSubscription != null) unawaited(_cancelEmployeeScopeSubscription(planSubscription));
    if (role == 'employee') businessId = '';
    if (employeeBoundBusinessId.value.isNotEmpty) {
      employeeBoundBusinessId.value = '';
    }
    if (!keepPaused) _clearEmployeePaused();
    if (subscription != null) {
      unawaited(_cancelEmployeeScopeSubscription(subscription));
    }
  }

  static Future<void> _cancelEmployeeScopeSubscription(
    StreamSubscription<dynamic> subscription,
  ) async {
    try {
      await subscription.cancel();
    } catch (e) {
      debugPrint('[AppSession] employee scope cancel failed: ${e.runtimeType}');
    }
  }

  /// Server-confirm the current employee's invitation before reading a plan.
  /// At most one bind is in flight; no payment polling or repeated profile writes.
  static Future<bool> ensureEmployeeEntitlementScope() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !_isCurrentEmployee(user.uid)) {
      return Future.value(false);
    }
    if (_employeeScopeUid == user.uid &&
        _employeeScopeGeneration == scopeGeneration) {
      final pending = _employeeScopeBinding;
      if (employeeScopeIsLive) return Future.value(true);
      // Concurrent callers share the in-flight answer. After failure, an
      // immediate second caller also gets that answer, not another server read.
      if (pending != null && (!_employeeScopeRetryWatch.isRunning ||
          _employeeScopeRetryWatch.elapsed < _employeeScopeRetryGap)) {
        return pending;
      }
    }
    _stopEmployeeEntitlementScope(
      keepPaused: _employeePausedKey == (user.uid, scopeGeneration),
    );
    final token = _employeeScopeToken;
    final generation = scopeGeneration;
    final uid = user.uid;
    final phone = user.phoneNumber ?? '';
    _employeeScopeUid = uid;
    _employeeScopeGeneration = generation;
    bool isCurrent() =>
        token == _employeeScopeToken &&
        generation == scopeGeneration &&
        _isCurrentEmployee(uid);
    final pending = _bindEmployeeEntitlementScope(uid, phone, isCurrent);
    _employeeScopeBinding = pending;
    // The implementation contains its failures; this continuation cannot throw.
    unawaited(
      pending.then((ready) {
        if (token != _employeeScopeToken) return;
        if (ready) {
          _employeeScopeBinding = null;
        } else {
          _employeeScopeRetryWatch..reset()..start();
        }
      }),
    );
    return pending;
  }

  static Future<bool> _bindEmployeeEntitlementScope(
    String uid,
    String phone,
    bool Function() isCurrent,
  ) async {
    try {
      final db = FirebaseFirestore.instance;
      final invitations = await db
          .collection('connections')
          .where('employeeUid', isEqualTo: uid)
          .where('status', isEqualTo: 'accepted')
          .limit(2)
          .get(const GetOptions(source: Source.server))
          .timeout(_scopeRecoveryTimeout);
      if (!isCurrent() || invitations.metadata.isFromCache ||
          invitations.metadata.hasPendingWrites) return false;
      final profileRef = db.collection('users').doc(uid);
      if (invitations.docs.isEmpty) {
        // A successful server answer with no accepted invitation is evidence
        // of no access. Keep the existing removed-vs-never-connected notice.
        _denyEmployeeScope(revoked: true);
        final profile = await profileRef
            .get(const GetOptions(source: Source.server))
            .timeout(_scopeRecoveryTimeout);
        if (!isCurrent() || profile.metadata.isFromCache ||
            profile.metadata.hasPendingWrites) return false;
        final owner = profile.data()?['connectedOwnerUid'];
        _employeeConnectionResult = fb.EmployeeConnectionCheck(
          owner is String && owner.trim().isNotEmpty
              ? fb.EmployeeConnectionState.removed
              : fb.EmployeeConnectionState.notConnected,
        );
        return false;
      }
      if (invitations.docs.length != 1) {
        _denyEmployeeScope();
        return false;
      }
      final doc = invitations.docs.single;
      final data = doc.data();
      final scope = EmployeeEntitlementScope.fromConnection(
        connectionId: doc.id,
        data: data,
        authUid: uid,
        verifiedPhone: phone,
      );
      if (scope == null) {
        _denyEmployeeScope();
        return false;
      }
      // Only a selector. Rules independently validate the live connection,
      // authenticated UID, OTP phone, business ID and actual business owner.
      final profile = await profileRef
          .get(const GetOptions(source: Source.server))
          .timeout(_scopeRecoveryTimeout);
      if (!isCurrent() || profile.metadata.isFromCache ||
          profile.metadata.hasPendingWrites) return false;
      final serverRole = profile.data()?['role'];
      if (serverRole != 'employee') {
        _denyEmployeeScope(revoked: !profile.exists ||
            serverRole == 'owner' || serverRole == 'pending');
        return false;
      }
      if (profile.data()?['entitlementConnectionId'] != scope.connectionId) {
        await profileRef
            .update({'entitlementConnectionId': scope.connectionId})
            .timeout(_scopeRecoveryTimeout);
      }
      if (!isCurrent()) return false;
      // O134: best-effort backfill, not part of the plan: it no longer holds
      // back the shop listener (same single read, one round trip sooner).
      unawaited(_ensureEmployeePhoneEntry(db, phone, scope, isCurrent));
      _employeeScopeDeniedGeneration = null;
      _employeeScopeBusinessId = scope.businessId;
      businessId = scope.businessId;
      employeeBoundBusinessId.value = scope.businessId;
      _rememberEmployeeConfirmedShop(uid, scope.businessId);
      // Memory-only: a restart must re-confirm the invitation, not trust prefs.
      _employeeScopeSubscription = doc.reference
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              if (!isCurrent() || snapshot.metadata.isFromCache ||
                  snapshot.metadata.hasPendingWrites) return;
              final liveData = snapshot.data();
              final current = EmployeeEntitlementScope.fromConnection(
                connectionId: snapshot.id,
                data: liveData,
                authUid: uid,
                verifiedPhone: phone,
              );
              if (current == null ||
                  current.businessId != scope.businessId ||
                  current.ownerUid != scope.ownerUid) {
                final status = liveData?['status'];
                // A failed or malformed check hides history. Only a clear
                // server result (ended invitation or changed shop) can erase it.
                _employeeScopeEnded(revoked: !snapshot.exists ||
                    status == 'removed' || status == 'cancelled' ||
                    status == 'rejected' || status == 'declined' || current != null);
              } else if (liveData != null) {
                _publishEmployeeContact(current, liveData);
              }
            },
            onError: (Object e) {
              if (!isCurrent()) return;
              debugPrint(
                '[AppSession] employee scope listener failed: ${e.runtimeType}',
              );
              _employeeScopeEnded(); // A refused read is not proof of revocation.
            },
            onDone: () {
              if (!isCurrent()) return;
              _employeeScopeEnded();
            },
          );
      _publishEmployeeContact(scope, data);
      // O134: this employee's server answers become the next open's hint.
      final plans = EntitlementsService();
      plans.init(scope.businessId, rememberForUid: uid);
      _employeeHistory.bind(
        EmployeeHistoryScope(uid, scope.businessId, scopeGeneration),
        authorized: () => isCurrent() && employeeScopeIsLive &&
            businessId == scope.businessId && !signedOutOnDevice && !uiLocked &&
            !plans.hasTerminalPlanFailureFor(scope.businessId),
        retentionPlan: () => plans.employeeHistoryRetentionPlan(uid, scope.businessId),
        confirmedRetentionPlan: () =>
            plans.employeeConfirmedRetentionPlan(uid, scope.businessId),
      );
      _employeeHistoryPlanSubscription = plans.stream.listen(
        (_) {
          if (isCurrent()) unawaited(_employeeHistory.refresh(planChanged: true));
        },
        onError: (Object e) =>
            debugPrint('[AppSession] history plan signal failed: ${e.runtimeType}'),
      );
      return isCurrent();
    } catch (e) {
      debugPrint('[AppSession] employee scope bind failed: ${e.runtimeType}');
      if (isCurrent()) {
        if (_employeeScopeSubscription != null) {
          // Unwind a partially installed binding without recursively retrying
          // it; the error is not a revocation, so the pause stays.
          _stopEmployeeEntitlementScope(
            keepPaused: _employeePausedKey == (uid, scopeGeneration),
          );
          EntitlementsService().stop();
        } else if (e is FirebaseException && e.code == 'permission-denied') {
          _denyEmployeeScope(); // Keep the encrypted file on an ambiguous error.
        }
      }
      return false;
    }
  }

  /// R4: employees who accepted before employeePhones existed get their
  /// entry here (one read per bind), so other owners see "already employed".
  /// Best effort: a failure never blocks the employee's own work.
  static Future<void> _ensureEmployeePhoneEntry(
    FirebaseFirestore db,
    String phone,
    EmployeeEntitlementScope scope,
    bool Function() isCurrent,
  ) async {
    if (phone.isEmpty) return;
    final syncKey = '${scope.ownerUid}|${scope.connectionId}|$phone';
    if (_employeePhoneSynced == syncKey) return;
    try {
      final entryRef = db.collection('employeePhones').doc(phone);
      final entry = await entryRef
          .get(const GetOptions(source: Source.server))
          .timeout(_scopeRecoveryTimeout);
      if (!isCurrent()) return;
      if (entry.data()?['connectionId'] != scope.connectionId) {
        await entryRef
            .set({
              'ownerUid': scope.ownerUid,
              'connectionId': scope.connectionId,
              'updatedAt': FieldValue.serverTimestamp(),
            })
            .timeout(_scopeRecoveryTimeout);
      }
      if (!isCurrent()) return;
      _employeePhoneSynced = syncKey;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(keyEmployeePhoneSynced, syncKey);
    } catch (e) {
      debugPrint('[AppSession] phone entry backfill failed: ${e.runtimeType}');
    }
  }

  // ─── hasSavedUser ─────────────────────────────────────────────────────────
  /// true = PIN + phoneNumber ሁለቱም ተቀምጠዋል → PinLoginScreen አሳይ (FLOW B)
  /// false = አዲስ ተጠቃሚ → LoginPage አሳይ (FLOW A)
  /// Now checks PinService for PIN existence
  static Future<bool> get hasSavedUser async {
    final hasPin = await PinService.hasPin();
    return hasPin && phoneNumber.isNotEmpty;
  }

  // ─── load ─────────────────────────────────────────────────────────────────
  // TODO: Replace with Firebase Auth / Firestore.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    language = prefs.getString(keyLanguage) ?? 'English';
    fullName = prefs.getString(keyFullName) ?? '';
    phoneNumber = prefs.getString(keyPhoneNumber) ?? '';
    authUid = prefs.getString(keyAuthUid) ?? '';
    // PIN removed - check PinService instead
    role = prefs.getString(keyRole) ?? '';
    businessName = prefs.getString(keyBusinessName) ?? '';
    businessId = prefs.getString(keyBusinessId) ?? '';
    _userPaybirrId = prefs.getString(keyUserPaybirrId) ?? '';
    _userPaybirrIdUid = prefs.getString(keyUserPaybirrIdUid) ?? '';
    _shopPaybirrId = prefs.getString(keyShopPaybirrId) ?? '';
    _shopPaybirrIdUid = prefs.getString(keyShopPaybirrIdUid) ?? '';
    _shopPaybirrIdBusinessId =
        prefs.getString(keyShopPaybirrIdBusinessId) ?? '';
    shopSetupOpen = prefs.getBool(keyShopSetupOpen) ?? false;
    signedOutOnDevice = prefs.getBool(keySignedOutOnDevice) ?? false;
    _employeeConfirmedUid = prefs.getString(keyEmployeeConfirmedUid) ?? '';
    _employeeConfirmedShop = prefs.getString(keyEmployeeConfirmedShop) ?? '';
    _employeePhoneSynced = prefs.getString(keyEmployeePhoneSynced) ?? '';
    employeeName = prefs.getString(keyEmployeeName) ?? '';
    isPremium = prefs.getBool(keyIsPremium) ?? isPremium;
    // O134: the last server-confirmed employee plan (display only; checked
    // against the signed-in uid before it is shown). Same prefs, no I/O.
    try {
      EntitlementsService().restoreHint(
        prefs.getString(PlanHintStore.key),
        ownerRaw: prefs.getString(PlanHintStore.ownerKey),
      );
    } catch (e) {
      debugPrint('[AppSession] plan hint restore failed: ${e.runtimeType}');
    }

    // TODO: Remove this block when Firebase is connected.
    if (isPremium) PaymentLimitService().debugSetPremium(true);

    final hasPin = await PinService.hasPin();
    debugPrint('─── AppSession.load() ───');
    debugPrint('  hasSavedUser : ${hasPin && phoneNumber.isNotEmpty}');
    debugPrint(
      '  phone : "$phoneNumber"  pin : "${hasPin ? '****' : 'EMPTY'}"',
    );
    debugPrint('  authUid : "$authUid"');
    debugPrint('  role : "$role"  business : "$businessName"');
    debugPrint('  businessId : "$businessId"');
    debugPrint('  isPremium : $isPremium');
    debugPrint('─────────────────────────');
  }

  // ─── save ─────────────────────────────────────────────────────────────────
  // TODO: Replace with Firebase Auth / Firestore.
  static Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(keyLanguage, language);
    await prefs.setString(keyFullName, fullName);
    await prefs.setString(keyPhoneNumber, phoneNumber);
    await prefs.setString(keyAuthUid, authUid);
    // PIN removed - use PinService.savePin() instead
    await prefs.setString(keyRole, role);
    await prefs.setString(keyBusinessName, businessName);
    await prefs.setString(keyBusinessId, businessId);
    await prefs.setBool(keyShopSetupOpen, shopSetupOpen);
    await prefs.setBool(keySignedOutOnDevice, signedOutOnDevice);
    await prefs.setString(keyEmployeeName, employeeName);
    await prefs.setBool(keyIsPremium, isPremium);

    // TODO: Remove when Firebase is connected.
    PaymentLimitService().debugSetPremium(isPremium);

    final hasPin = await PinService.hasPin();
    debugPrint(
      '[AppSession.save()] phone="$phoneNumber" authUid="$authUid" '
      'pin="${hasPin ? '****' : 'EMPTY'}" role="$role" '
      'business="$businessName" businessId="$businessId" isPremium=$isPremium',
    );
  }

  // ─── _stopPaymentListeners ────────────────────────────────────────────────
  /// ማንነት ሲፈርስ (logout · switch account · delete account) ንቁ የሆነው የ Firestore
  /// paymentEvents listener **ይቆም** — RDP-25 ④ · RUNTIME_DATA_POLICY §4.1።
  ///
  /// ያለበለዚያ ከወጡ በኋላ የአሮጌው ንግድ listener ይቀጥላል፦
  ///   - የአሮጌው ንግድ ክፍያ ወደ UI ሊመጣ ይችላል (stale / cross-identity)
  ///   - በየ snapshot Firestore read ይበላል → Spark 50k/ቀን quota (Rule 21)
  ///
  /// `stop()` ምን ያደርጋል፦ subscription cancel · cached messages clear ·
  /// generation++ (የዘገዩ callback ይወድቃሉ)። broadcast controller **አይዘጋም**፣
  /// ስለዚህ ዳግም ሲገቡ `init(businessId)` እንደገና ይጀምራል።
  ///
  /// try/catch ግዴታ ነው፦ listener teardown ቢወድቅ logout መቆም የለበትም።
  /// ባዶ catch የተከለከለ — ሁሌም log (Rule 8)። log ላይ payload/raw SMS አይገባም።
  static void _stopPaymentListeners(String reason) {
    _employeeScopeLossKey = null;
    _employeeScopeLossWatch..stop()..reset();
    _stopEmployeeEntitlementScope();
    OwnerDeviceSessionService.instance.stopWatching();
    try {
      PaymentMessagesService().stop();
      debugPrint('[AppSession] Firestore payment listener stopped — $reason');
    } catch (e) {
      debugPrint(
        '[AppSession] payment listener stop failed ($reason): ${e.runtimeType}',
      );
    }
    // A payment-message teardown failure must never skip entitlement reset.
    try {
      EntitlementsService().stop();
    } catch (e) {
      debugPrint(
        '[AppSession] entitlements stop failed ($reason): ${e.runtimeType}',
      );
    }
  }

  /// Non-authoritative owner UI state, scoped to the current signed-in shop.
  static EmployeePlanView get ownerPlanView {
    if (role != 'owner' || authUid.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != authUid) {
      return EmployeePlanView.checking;
    }
    return EntitlementsService().ownerPlanView(uid: authUid, businessId: businessId);
  }

  static bool get ownerPlanChecking =>
      ownerPlanView.state == PlanDisplayState.checking;

  static String ownerPlanCheckingLabel(bool isAmharic) => isAmharic
      ? 'የሱቁ ዕቅድ እየተረጋገጠ ነው…'
      : 'Checking the shop plan…';

  /// Keep one shop-plan listener for the signed-in owner. Starting it again
  /// for the same UID and shop is a no-op, including after app lock.
  static void ensureOwnerPlanListening() {
    if (role != 'owner' || authUid.isEmpty || businessId.isEmpty || shopSetupOpen ||
        FirebaseAuth.instance.currentUser?.uid != authUid) return;
    EntitlementsService().init(businessId, rememberForUid: authUid, forOwner: true);
  }

  static void _startPaymentListeners(String reason) {
    try {
      ensureOwnerPlanListening();
      debugPrint('[AppSession] ENTITLEMENTS_LISTENER_STARTED — $reason');
    } catch (e) {
      debugPrint(
        '[AppSession] entitlements listener start failed ($reason): '
        '${e.runtimeType}',
      );
    }
  }

  // ─── _clearNativeCaptureScope ────────────────────────────────────────────
  /// G1: cancels native sync work and removes the uid-bound native scope
  /// (business_id + business_owner_uid + scope_established_at) in one commit.
  /// Bounded retries. Returns true only when native confirmed the commit.
  /// Never deletes payment rows. Logs fixed codes only (no IDs).
  static Future<bool> _clearNativeCaptureScope(String reason) async {
    for (var attempt = 1; attempt <= _maxNativeCleanupAttempts; attempt++) {
      try {
        final cleared = await _nativeChannel.invokeMethod<bool>(
          'clearBusinessId',
        );
        if (cleared == true) {
          debugPrint('[AppSession] NATIVE_SCOPE_CLEARED reason=$reason');
          return true;
        }
        debugPrint(
          '[AppSession] NATIVE_SCOPE_CLEAR_NOT_COMMITTED reason=$reason '
          'attempt=$attempt',
        );
      } on PlatformException catch (e) {
        debugPrint(
          '[AppSession] NATIVE_SCOPE_CLEAR_FAILED reason=$reason '
          'attempt=$attempt code=${e.code}',
        );
      } catch (e) {
        debugPrint(
          '[AppSession] NATIVE_SCOPE_CLEAR_FAILED reason=$reason '
          'attempt=$attempt error=${e.runtimeType}',
        );
      }
    }
    return false;
  }

  static bool _isScopeBindCurrent(int generation, String uid) =>
      generation == scopeGeneration &&
      FirebaseAuth.instance.currentUser?.uid == uid;

  // ─── ownerNeedsSetup ──────────────────────────────────────────────────────
  /// §19: after a fresh login (OTP / new PIN) an owner's shop may still be
  /// in setup — then no profile pointer exists. true = open the setup page
  /// (shop in setup restored here, or no shop yet); false = active shop;
  /// null = the server could not be asked (caller stays fail-closed).
  static Future<bool?> ownerNeedsSetup() async {
    if (role != 'owner') return false;
    if (businessId.isNotEmpty) return shopSetupOpen;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final generation = scopeGeneration;
    final shop = await fb.FirebaseService.findOwnerShopOnServer(uid);
    if (!_isScopeBindCurrent(generation, uid) || shop.failed) return null;
    if (shop.exists && shop.state == fb.ShopSetupState.active) {
      // Kept, so the capture bind that follows needs no second read.
      businessId = shop.businessId;
      if (businessName.isEmpty) businessName = shop.businessName;
      shopSetupOpen = false;
      await save();
      return false;
    }
    if (shop.exists && shop.state == fb.ShopSetupState.setup) {
      businessId = shop.businessId;
      if (businessName.isEmpty) businessName = shop.businessName;
      shopSetupOpen = true;
    } else {
      shopSetupOpen = false;
    }
    await save();
    return true;
  }

  // ─── ensureOwnerCaptureScope ─────────────────────────────────────────────
  /// G1 / RDP-30: capture may resume only after login established a valid uid
  /// AND businessId. Binds the native scope to the CURRENT FirebaseAuth uid.
  ///
  /// - Not signed in, not an owner, or cached authUid of another account → false.
  /// - businessId missing (after full sign-out) → recovered once for this uid.
  /// - A sign-out / account change during any await makes the call stale → false,
  ///   nothing is written.
  /// After app-lock this is an idempotent re-bind (binding time is kept natively).
  static Future<bool> ensureOwnerCaptureScope() async {
    final generation = scopeGeneration;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || role != 'owner') {
      debugPrint(
        '[AppSession] CAPTURE_SCOPE_BIND_SKIPPED reason=NOT_OWNER_SESSION',
      );
      return false;
    }
    if (_trustedExitInProgress || signedOutOnDevice) return false;
    if (authUid.isNotEmpty && authUid != user.uid) {
      debugPrint(
        '[AppSession] CAPTURE_SCOPE_BIND_REJECTED reason=AUTH_UID_MISMATCH',
      );
      return false;
    }
    if (shopSetupOpen) {
      // §19: a shop in setup is no payment scope (callers open the setup).
      debugPrint('[AppSession] CAPTURE_SCOPE_BIND_SKIPPED reason=SHOP_SETUP');
      return false;
    }
    // PR 2 review B2: after a real OTP this phone neither reads nor shares
    // payments until the owner confirmed «ይህን ስልክ ንቁ አድርግ» (the
    // activation step clears this mark first). Fail closed.
    if (await OwnerDeviceSessionService.instance.hasPendingOtpActivation(
      user.uid,
    )) {
      debugPrint(
        '[AppSession] CAPTURE_SCOPE_BIND_SKIPPED reason=ACTIVATION_PENDING',
      );
      return false;
    }
    if (!_isScopeBindCurrent(generation, user.uid)) {
      debugPrint('[AppSession] CAPTURE_SCOPE_BIND_STALE stage=ACTIVATION');
      return false;
    }

    if (businessId.isEmpty) {
      String? recovered;
      try {
        recovered = await fb.FirebaseService.getUserBusinessId(
          user.uid,
        ).timeout(_scopeRecoveryTimeout);
      } catch (e) {
        debugPrint(
          '[AppSession] CAPTURE_SCOPE_RECOVERY_FAILED error=${e.runtimeType}',
        );
        return false;
      }
      if (_trustedExitInProgress || !_isScopeBindCurrent(generation, user.uid)) {
        debugPrint('[AppSession] CAPTURE_SCOPE_BIND_STALE stage=RECOVERY');
        return false;
      }
      if (recovered == null || recovered.isEmpty) {
        debugPrint(
          '[AppSession] CAPTURE_SCOPE_BIND_SKIPPED reason=NO_BUSINESS',
        );
        return false;
      }
      businessId = recovered;
      authUid = user.uid;
      await save();
    }

    if (_trustedExitInProgress || !_isScopeBindCurrent(generation, user.uid)) {
      debugPrint('[AppSession] CAPTURE_SCOPE_BIND_STALE stage=BEFORE_NATIVE');
      return false;
    }

    // O44: owner · uid · businessId · generation ሁሉም ተረጋግጠዋል → የ entitlements
    // listener ይጀምር። ከ native bind **ነጻ** ነው — entitlements የ Firestore ጉዳይ
    // ነው፣ native capture ቢወድቅም ባለቤቱ የከፈለው ገደብ መታየት አለበት።
    _startPaymentListeners('ensureOwnerCaptureScope()');

    try {
      final bound = await _nativeChannel.invokeMethod<bool>('setBusinessId', {
        'businessId': businessId,
        'ownerUid': user.uid,
      });
      if (_trustedExitInProgress || !_isScopeBindCurrent(generation, user.uid)) {
        debugPrint('[AppSession] CAPTURE_SCOPE_BIND_STALE stage=AFTER_NATIVE');
        if (FirebaseAuth.instance.currentUser == null) {
          await _clearNativeCaptureScope('ensureOwnerCaptureScope() stale');
        }
        return false;
      }
      debugPrint('[AppSession] CAPTURE_SCOPE_BOUND result=${bound == true}');
      return bound == true;
    } on PlatformException catch (e) {
      debugPrint('[AppSession] CAPTURE_SCOPE_BIND_FAILED code=${e.code}');
      return false;
    } catch (e) {
      debugPrint(
        '[AppSession] CAPTURE_SCOPE_BIND_FAILED error=${e.runtimeType}',
      );
      return false;
    }
  }

  /// True when this device holds a complete, UID-bound local PIN session for
  /// the live Firebase user so "Sign out completely" can return to LoginPage
  /// and let the same number re-enter via PIN while stopping capture.
  static Future<bool> canUseTrustedExit() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        user.uid != authUid ||
        fullName.isEmpty ||
        phoneNumber.isEmpty ||
        user.phoneNumber != phoneNumber ||
        (role != 'owner' && role != 'employee')) {
      return false;
    }
    try {
      return await PinService.hasPinForUid(user.uid);
    } catch (e) {
      debugPrint('[AppSession] trusted exit check failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Sign out on this device to LoginPage while keeping Firebase bound only
  /// for this account's local PIN shortcut. Stops owner capture and pending
  /// sync on this phone and persists [signedOutOnDevice] across restarts.
  static Future<bool> signOutToPin() async {
    if (_trustedExitInProgress) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        user.uid != authUid ||
        fullName.isEmpty ||
        phoneNumber.isEmpty ||
        user.phoneNumber != phoneNumber ||
        (role != 'owner' && role != 'employee')) {
      return false;
    }
    final uid = user.uid;
    final generation = scopeGeneration;
    final owner = role == 'owner';
    bool isCurrent() => generation == scopeGeneration && authUid == uid &&
        FirebaseAuth.instance.currentUser?.uid == uid;
    _trustedExitInProgress = true;
    try {
      if (!await PinService.hasPinForUid(uid) || !isCurrent()) return false;
      if (owner) {
        final paused = await _nativeChannel.invokeMethod<bool>(
          'pauseOwnerCapture',
          {'ownerUid': uid},
        );
        if (paused != true || !isCurrent()) return false;
      }
      final prefs = await SharedPreferences.getInstance();
      if (!isCurrent()) return false;
      await prefs.setBool(keySignedOutOnDevice, true);
      signedOutOnDevice = true;
      uiLocked = false;
      scopeGeneration++;
      _stopPaymentListeners('signOutToPin()');
      // Same account/shop display hints are deliberately kept.
      return true;
    } catch (e) {
      debugPrint('[AppSession] trusted exit failed: ${e.runtimeType}');
      return false;
    } finally {
      _trustedExitInProgress = false;
    }
  }

  /// Called after the existing secure PIN verifier (or Forgot PIN reset)
  /// succeeds for the live UID.
  static Future<bool> finishTrustedExitAfterPin(String verifiedUid) async {
    bool signedIn() => FirebaseAuth.instance.currentUser?.uid == verifiedUid &&
        (authUid.isEmpty || authUid == verifiedUid);
    if (!signedIn() || _trustedExitInProgress) return false;
    try {
      if (role == 'owner') {
        final resumed = await _nativeChannel.invokeMethod<bool>(
          'resumeOwnerCaptureAfterPin',
          {'ownerUid': verifiedUid},
        );
        if (resumed != true || !signedIn()) return false;
      }
      if (signedOutOnDevice) {
        final prefs = await SharedPreferences.getInstance();
        if (!signedIn()) return false;
        await prefs.setBool(keySignedOutOnDevice, false);
        signedOutOnDevice = false;
      }
      if (uiLocked) {
        uiLocked = false;
        _employeeHistory.notifyAccessChanged();
      }
      return signedIn();
    } catch (e) {
      debugPrint('[AppSession] trusted exit resume failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Clears [signedOutOnDevice] when real OTP verification or a signed-out
  /// startup establishes a fresh flow. When [resumeUid] is provided, replaces
  /// any CAPTURE_PAUSED sentinel with a timestamp watermark (keeping capture
  /// off until [ensureOwnerCaptureScope] binds a fresh scope).
  static Future<void> clearSignedOutOnDevice({String? resumeUid}) async {
    try {
      if (resumeUid != null &&
          resumeUid.isNotEmpty &&
          FirebaseAuth.instance.currentUser?.uid == resumeUid) {
        await _nativeChannel.invokeMethod<bool>(
          'resumeOwnerCaptureAfterPin',
          {'ownerUid': resumeUid},
        );
      }
    } catch (e) {
      debugPrint('[AppSession] capture watermark clear failed: ${e.runtimeType}');
    }
    signedOutOnDevice = false;
    if (uiLocked) {
      uiLocked = false;
      _employeeHistory.notifyAccessChanged();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(keySignedOutOnDevice);
    } catch (e) {
      debugPrint('[AppSession] signedOutOnDevice clear failed: ${e.runtimeType}');
    }
  }

  // ─── lockApp ──────────────────────────────────────────────────────────────
  /// G1 "🔒 አፑን ቆልፍ" — NOT a logout. Firebase session, uid-bound native scope,
  /// native capture, SQLite queue and sync worker all stay active. Only the UI
  /// Firestore listener stops; the PIN screen is shown next.
  static Future<void> lockApp() async {
    uiLocked = true;
    if (role == 'employee' && employeeScopeIsLive) {
      // Keep the employee's live invitation & plan listeners attached and
      // history loaded (hidden while uiLocked) so PIN unlock needs no repeat
      // server reads; revocation still arrives immediately on the listener.
      _employeeHistory.notifyAccessChanged();
      debugPrint('[AppSession.lockApp()] Employee UI locked — live scope kept');
      return;
    }
    if (role == 'owner' &&
        authUid.isNotEmpty &&
        businessId.isNotEmpty &&
        !shopSetupOpen &&
        FirebaseAuth.instance.currentUser?.uid == authUid) {
      // Keep the owner's single businesses/{bid} plan/disabledBanks listener
      // and active-device watcher attached across PIN lock so unlocking needs
      // zero repeat server reads and native capture gets live bank updates.
      try {
        PaymentMessagesService().stop();
      } catch (e) {
        debugPrint(
          '[AppSession] payment listener stop failed (lockApp()): '
          '${e.runtimeType}',
        );
      }
      ensureOwnerPlanListening();
      OwnerDeviceSessionService.instance.startWatchingActiveDevice();
      debugPrint(
        '[AppSession.lockApp()] Owner UI locked — plan listener and capture kept',
      );
      return;
    }
    _stopPaymentListeners('lockApp()');
    if (role == 'owner' && businessId.isNotEmpty) {
      OwnerDeviceSessionService.instance.startWatchingActiveDevice();
    }
    debugPrint('[AppSession.lockApp()] UI locked — session and capture kept');
  }

  // ─── leaveRemovedBusiness ─────────────────────────────────────────────────
  /// O60: the owner removed this employee. Firebase session, PIN and local
  /// rows stay; shop scope is dropped and the role becomes 'pending' so the
  /// next screen (and next login) is role selection (owner 2026-11-07).
  static Future<void> leaveRemovedBusiness() async {
    uiLocked = false;
    scopeGeneration++;
    _stopPaymentListeners('leaveRemovedBusiness()');
    _clearEmployeeConfirmedShop();
    final eraseHistory = _employeeHistory.eraseDeviceHistory();
    EntitlementsService().forgetHint();
    role = 'pending';
    businessId = '';
    businessName = '';
    clearShopPaybirrId();
    await eraseHistory;
    try {
      await save();
    } catch (e) {
      debugPrint(
        '[AppSession] leaveRemovedBusiness save failed: ${e.runtimeType}',
      );
    }
  }

  // ─── signOutFully ─────────────────────────────────────────────────────────
  /// G1 "🚪 ከአካውንት ሙሉ በሙሉ ውጣ" — real sign-out.
  ///
  /// 1. FirebaseAuth.signOut(). If it throws, NOTHING else changes.
  /// 2. scopeGeneration++ → in-flight binds become stale.
  /// 3. Dart Firestore listeners stopped and entitlements reset immediately.
  /// 4. Native: sync worker cancelled + uid-bound scope cleared (bounded retry).
  /// 5. In-memory + persisted businessId cleared. role / authUid / name / phone /
  ///    PIN are kept for same-uid routing after the next OTP.
  /// Local payment rows are never deleted, rewritten or uploaded here.
  /// When [clearRememberedPhone] is true (PR 1 device displacement or takeover
  /// cancel), native capture scope is cleared before/with Firebase sign-out and
  /// `phoneNumber` is removed so [LoginPage] opens blank and requires OTP.
  static Future<FullSignOutResult> signOutFully({
    bool clearRememberedPhone = false,
  }) async {
    var preClearedNative = false;
    if (clearRememberedPhone) {
      OwnerDeviceSessionService.instance.stopWatching();
      preClearedNative = await _clearNativeCaptureScope(
        'signOutFully(displaced)',
      );
    }
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint(
        '[AppSession] SIGN_OUT_FIREBASE_FAILED error=${e.runtimeType}',
      );
      return const FullSignOutResult(
        firebaseSignedOut: false,
        localCleanupComplete: false,
      );
    }

    uiLocked = false;
    scopeGeneration++;
    // Clear shared premium state before waiting for native cleanup.
    _stopPaymentListeners('signOutFully()');
    _clearEmployeeConfirmedShop();
    EntitlementsService().forgetHint();
    final nativeCleared =
        preClearedNative || await _clearNativeCaptureScope('signOutFully()');

    var prefsCleared = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      prefsCleared = await prefs.remove(keyBusinessId);
      prefsCleared = await prefs.remove(keyShopSetupOpen) && prefsCleared;
      prefsCleared = await prefs.remove(keySignedOutOnDevice) && prefsCleared;
      if (clearRememberedPhone) {
        prefsCleared = await prefs.remove(keyPhoneNumber) && prefsCleared;
        await OwnerDeviceSessionService.instance.clearPendingOtpActivation();
      }
      prefsCleared = await prefs.remove(keyUserPaybirrId) && prefsCleared;
      prefsCleared = await prefs.remove(keyUserPaybirrIdUid) && prefsCleared;
      prefsCleared = await prefs.remove(keyShopPaybirrId) && prefsCleared;
      prefsCleared = await prefs.remove(keyShopPaybirrIdUid) && prefsCleared;
      prefsCleared =
          await prefs.remove(keyShopPaybirrIdBusinessId) && prefsCleared;
    } catch (e) {
      prefsCleared = false;
      debugPrint(
        '[AppSession] SIGN_OUT_PREFS_CLEAR_FAILED error=${e.runtimeType}',
      );
    }
    businessId = '';
    _clearAllPaybirrIdsMemory();
    shopSetupOpen = false;
    signedOutOnDevice = false;
    if (clearRememberedPhone) {
      phoneNumber = '';
    }

    final complete = nativeCleared && prefsCleared;
    debugPrint(
      '[AppSession.signOutFully()] firebaseSignedOut=true '
      'localCleanupComplete=$complete',
    );
    return FullSignOutResult(
      firebaseSignedOut: true,
      localCleanupComplete: complete,
    );
  }

  // ─── retryNativeScopeCleanup ──────────────────────────────────────────────
  /// G1: safe, idempotent retry of native scope cleanup while signed out (e.g.
  /// on app start after a cleanup failure). Does nothing while a user is signed in.
  static Future<bool> retryNativeScopeCleanup() async {
    if (FirebaseAuth.instance.currentUser != null) return false;
    scopeGeneration++;
    return _clearNativeCaptureScope('retryNativeScopeCleanup()');
  }

  // ─── deleteAccount ────────────────────────────────────────────────────────
  /// Delete Account — ሁሉም local data ይሰረዛል (ወደ ቅድመ-ምዝገባ state ይመለሳል)।
  ///
  /// clearSession() ከሆነ PIN + phoneNumber ይቀራሉ (FLOW B — PinLoginScreen)
  /// deleteAccount() ከሆነ ሁሉም ይሰረዛል (FLOW A — LoginPage ከመጀመሪያ)
  ///
  /// TODO: Replace with Firebase Auth.currentUser.delete() + Firestore cleanup
  ///       when Firebase is connected.
  static Future<void> deleteAccount() async {
    // የአሮጌው ንግድ listener መጀመሪያ ይቆም — ከዚያ local data ይሰረዝ (§4.1 "መለያ መሰረዝ")
    uiLocked = false;
    _stopPaymentListeners('deleteAccount()');
    _clearEmployeeConfirmedShop();
    final eraseHistory = _employeeHistory.eraseDeviceHistory();
    EntitlementsService().forgetHint();

    // G1: invalidate in-flight binds, stop native capture scope + sync work.
    scopeGeneration++;
    final nativeCleared = await _clearNativeCaptureScope('deleteAccount()');
    final historyCleared = await eraseHistory;
    if (!nativeCleared) {
      debugPrint(
        '[AppSession.deleteAccount()] NATIVE_SCOPE_CLEANUP_INCOMPLETE',
      );
    }

    // PR 2 review: this account's on-phone SIM-lock list goes with it (other
    // accounts' lists and the payment history are not touched).
    if (authUid.isNotEmpty) {
      try {
        final simDeleted = await _simLockChannel.invokeMethod<bool>(
          'deleteForAccount',
          {'ownerUid': authUid},
        );
        if (simDeleted != true) {
          debugPrint('[AppSession.deleteAccount()] SIM_LOCK_DELETE_INCOMPLETE');
        }
      } catch (e) {
        debugPrint(
          '[AppSession.deleteAccount()] SIM_LOCK_DELETE_FAILED error=${e.runtimeType}',
        );
      }
    }

    final prefs = await SharedPreferences.getInstance();

    // ── ሁሉም fields ይሰረዛሉ ───────────────────────────────────────
    await prefs.clear(); // All SharedPreferences data removed

    // Delete PIN from secure storage
    await PinService.deletePin();

    // In-memory reset — back to defaults
    language = 'English';
    fullName = '';
    phoneNumber = '';
    authUid = '';
    // PIN removed - handled by PinService
    role = '';
    businessName = '';
    businessId = '';
    _clearAllPaybirrIdsMemory();
    shopSetupOpen = false;
    signedOutOnDevice = false;
    employeeName = '';
    isPremium = false;

    // Reset premium state
    PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.deleteAccount()] local session reset; '
      'historyCleared=$historyCleared',
    );
    final hasSaved = await hasSavedUser;
    debugPrint('  hasSavedUser after delete: $hasSaved'); // Should be false
  }

  // ─── clearAccountScopedLocalState ──────────────────────────────────────────
  /// Account Switching (SAME PHYSICAL DEVICE, DIFFERENT Firebase account).
  ///
  /// Called ONLY when a freshly OTP-verified Firebase UID does NOT match
  /// the UID currently cached in AppSession.authUid - i.e. a different
  /// person/account just logged in on this device than the one whose
  /// data is locally cached.
  ///
  /// Clears every ACCOUNT-SCOPED local field (identity, PIN, role,
  /// business, employee state) so the old account's local data can
  /// never be combined with the new account's session. Global/device
  /// settings (language) and payment-limit local flags (isPremium) are
  /// intentionally left untouched here - they are out of scope for this
  /// change.
  ///
  /// This is 100% LOCAL cleanup - no Firestore/Firebase cloud data
  /// (profile, business, payments, connections) is ever touched here.
  static Future<void> clearAccountScopedLocalState() async {
    // አዲስ Firebase account ገብቷል — የአሮጌው account listener ወዲያው ይቆም
    // (§4.1 "መለያ መቀየር")። የአሮጌው ንግድ ክፍያ ወደ አዲሱ session አይገባም።
    uiLocked = false;
    _stopPaymentListeners('clearAccountScopedLocalState()');
    _clearEmployeeConfirmedShop();
    final eraseHistory = _employeeHistory.eraseDeviceHistory();
    EntitlementsService().forgetHint();

    // G1: the old account's native capture scope must never serve the new uid.
    scopeGeneration++;
    final nativeCleared = await _clearNativeCaptureScope(
      'clearAccountScopedLocalState()',
    );
    if (!nativeCleared) {
      debugPrint(
        '[AppSession.clearAccountScopedLocalState()] '
        'NATIVE_SCOPE_CLEANUP_INCOMPLETE',
      );
    }

    await eraseHistory;
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove(keyFullName);
    await prefs.remove(keyPhoneNumber);
    await prefs.remove(keyAuthUid);
    await prefs.remove(keyRole);
    await prefs.remove(keyBusinessName);
    await prefs.remove(keyBusinessId);
    await prefs.remove(keyUserPaybirrId);
    await prefs.remove(keyUserPaybirrIdUid);
    await prefs.remove(keyShopPaybirrId);
    await prefs.remove(keyShopPaybirrIdUid);
    await prefs.remove(keyShopPaybirrIdBusinessId);
    await prefs.remove(keyShopSetupOpen);
    await prefs.remove(keySignedOutOnDevice);
    await prefs.remove(keyEmployeeName);

    // Delete the old account's local secure PIN - it must never be
    // usable to unlock a different Firebase account.
    await PinService.deletePin();

    fullName = '';
    phoneNumber = '';
    authUid = '';
    role = '';
    businessName = '';
    businessId = '';
    _clearAllPaybirrIdsMemory();
    shopSetupOpen = false;
    signedOutOnDevice = false;
    employeeName = '';

    debugPrint(
      '[AppSession.clearAccountScopedLocalState()] Different Firebase '
      'account detected on this device - old account local state '
      '(PIN, authUid, phone, role, businessId, businessName, '
      'employeeName) cleared. Cloud/Firestore data untouched.',
    );
  }

  // ─── clearSession ─────────────────────────────────────────────────────────
  /// Logout — session data ይሰርዛል ነገር ግን pin + phoneNumber + role ይቀራሉ።
  ///
  /// ለምን pin + phoneNumber አይሰረዝም?
  ///   Logout ማለት "ስልኩን ለሌላ ሰው ልስጥ" ሳይሆን "አሁን ከ session እወጣለሁ" ማለት ነው።
  ///   ዳግም app ሲከፈት PinLoginScreen ይታያል (FLOW B) — LoginPage አይደለም።
  ///   pin ቢጠፋ hasSavedUser=false ይሆናል → LoginPage → OTP → Profile setup
  ///   ይህ ስህተት ነው — ተጠቃሚው ቀድሞ ተመዝግቧል።
  ///
  /// TODO: Replace with Firebase Auth.signOut() when Firebase is connected.
  static Future<void> clearSession() async {
    // 🔴 G18 — መጀመሪያ listener ይቆም፣ ከዚያ session ይጠረግ (RDP-25 ④ · RDP-29 ②)።
    // ቅደም ተከተል አስፈላጊ ነው፦ ግማሽ የተጠረገ ማንነት ላይ callback መድረስ የለበትም።
    uiLocked = false;
    _stopPaymentListeners('clearSession() — logout');

    final prefs = await SharedPreferences.getInstance();

    // ── የሚሰረዙ fields (session-only data) ─────────────────────────
    // language, fullName, businessName, employeeName — ዳግም ሲገቡ ከ Firestore ይመጣሉ
    // isPremium — ዳግም ሲገቡ ከ Firestore ይነበባል
    // ── የማይሰረዙ fields ─────────────────────────────────────────────
    // pin, phoneNumber, role — ዳግም PinLoginScreen ለማሳየት ያስፈልጋሉ

    await prefs.remove(keyLanguage);
    // fullName, businessName, employeeName, phoneNumber, role, pin
    // are intentionally NOT removed — they are needed for PinLoginScreen (FLOW B)
    // and to restore UI after login without requiring Firebase.
    // TODO: Remove all prefs.remove() calls when Firebase is connected —
    //       FirebaseAuth.signOut() will be the only line needed.

    // In-memory reset — only language is reset.
    // pin, phoneNumber, role, fullName, businessName, employeeName all preserved
    // so PinLoginScreen and OwnerMainScreen/EmployeeMainScreen show correct data.
    language = 'English';
    // isPremium is intentionally NOT reset here for local testing.
    // Firebase will restore it from Firestore on next login automatically.
    // TODO: set isPremium = false here when Firebase is connected.

    // TODO: Remove when Firebase is connected.
    // isPremium is intentionally NOT cleared on logout for local testing —
    // Firebase will restore it from Firestore on next login automatically.
    // PaymentLimitService().debugSetPremium(false);

    debugPrint(
      '[AppSession.clearSession()] session cleared — '
      'pin + phone + role preserved for PinLoginScreen (FLOW B)',
    );
    debugPrint('  hasSavedUser after logout: $hasSavedUser');
  }
}
