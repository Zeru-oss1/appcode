import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import 'app_session.dart';
import 'owner_device_session_service.dart' show appNavigatorKey;

/// PR 2: what the Home health card shows for the SIM lock.
enum SimLockHealth { ok, noPermission, notRegistered }

/// PR 2 — owner-only SIM lock (`subscriptionId`) bridge.
///
/// The decision itself runs natively (`SimLock.kt`), offline, before any bank
/// notification is read. This class only asks for READ_PHONE_STATE (owner
/// only, with the Amharic explanation first), registers the SIMs after OTP +
/// PIN (or once for existing owners after a PIN unlock), feeds the Home
/// health card, and finishes the clean sign-out when the native side found a
/// new SIM. Subscription ids never reach Dart, Firestore or logs.
class SimLockService {
  SimLockService._();
  static final SimLockService instance = SimLockService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/sim_lock',
  );

  static const String explanationAm =
      'ቢዝነስዎን ለመገንባት የሞባይል ባንኪንግ ክፍያዎች ለማረጋገጥ እና ለሰራተኛው ለማጋራት እባክዎ ፍቃድ ይስጡ።';
  static const String explanationEn =
      'To verify mobile banking payments for your business and share them with your employee, please allow this permission.';

  bool _handlerAttached = false;
  bool _askedThisRun = false;
  bool _signOutRunning = false;
  bool _noticeCleanupComplete = false;
  bool _clearingPresentedNotice = false;
  String _noticeUid = '';

  /// True while a new-SIM sign-out was detected but has not finished on the
  /// Dart side. LoginPage then never takes the same-account PIN shortcut.
  bool forcedSignOutPending = false;

  /// Native → Dart: a new SIM was found while Flutter is on screen.
  void attachNativeHandler() {
    if (_handlerAttached) return;
    _handlerAttached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSimLockSignedOut') {
        final args = call.arguments;
        final uid = args is Map ? (args['uid'] as String? ?? '') : '';
        await _finishForNotice(uid, navigate: true);
      }
      return null;
    });
  }

  /// Real OTP just succeeded for [uid]: the stored SIM list is no longer
  /// trusted until the replacement is written (kept across app restarts, so
  /// a later role/shop setup or PIN unlock still replaces it). A fresh OTP
  /// also ends any unfinished new-SIM sign-out of an earlier session.
  Future<void> noteOtpVerified(String uid) async {
    try {
      final ok = await _channel.invokeMethod<bool>('markReplacePending', {
        'ownerUid': uid,
      });
      if (ok != true) debugPrint('[SimLock] pending mark not saved');
    } catch (e) {
      debugPrint('[SimLock] pending mark failed: ${e.runtimeType}');
    }
    // A fresh OTP ends an earlier notice only when its forced cleanup had finished.
    // If storage cannot confirm the clear, the marker stays blocked for a later retry.
    if (!forcedSignOutPending || _noticeCleanupComplete) {
      final peek = await _peekNativeNotice();
      // A failed read is NOT proof that the notice is absent. Leave every
      // in-memory guard intact unless native storage answered definitely.
      if (!peek.confirmed) return;
      final noticeUid = peek.uid;
      final cleared = noticeUid == null || await _clearNativeNotice(noticeUid);
      if (cleared && (_noticeUid.isEmpty || _noticeUid == noticeUid)) {
        forcedSignOutPending = false;
        _noticeCleanupComplete = false;
        _noticeUid = '';
      }
    }
  }

  /// A confirmed absent notice has uid=null. A read error has confirmed=false,
  /// so it can never be mistaken for permission to acknowledge a forced exit.
  Future<({bool confirmed, String? uid})> _peekNativeNotice() async {
    try {
      final uid = await _channel.invokeMethod<String>('peekNotice');
      return (confirmed: true, uid: (uid == null || uid.isEmpty) ? null : uid);
    } catch (e) {
      debugPrint('[SimLock] notice read failed: ${e.runtimeType}');
      return (confirmed: false, uid: null);
    }
  }

  Future<bool> _clearNativeNotice(String expectedUid) async {
    try {
      final cleared = await _channel.invokeMethod<bool>('clearNotice', {
        'ownerUid': expectedUid,
      });
      return cleared == true;
    } catch (e) {
      debugPrint('[SimLock] notice clear failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Start-up: a pending notice → finish the sign-out before routing.
  /// Returns true when LoginPage must show the "new SIM" guidance.
  Future<bool> finishPendingSignOutAtStartup() async {
    final peek = await _peekNativeNotice();
    final uid = peek.uid;
    if (!peek.confirmed || uid == null) return false;
    return _finishForNotice(uid, navigate: false);
  }

  /// App resumed from background: a pending notice means sign-out happened.
  Future<void> checkOnResume() async {
    final peek = await _peekNativeNotice();
    final uid = peek.uid;
    if (peek.confirmed && uid != null) {
      await _finishForNotice(uid, navigate: true);
    }
  }

  /// Same clean exit as PR 1: blank LoginPage, Trusted Session revoked,
  /// OTP + PIN required. Local SQLite payments are not touched (G1).
  /// - The notice belongs to [noticeUid]; if a different account is signed in
  ///   now, the notice is stale and nobody is signed out.
  /// - LoginPage opens only after Firebase sign-out succeeded.
  /// - The notice is cleared only when sign-out AND cleanup both finished and
  ///   LoginPage reached its first usable frame, so interruption is retried.
  /// Returns true when the guidance should be shown.
  Future<bool> _finishForNotice(
    String noticeUid, {
    required bool navigate,
  }) async {
    if (_signOutRunning) return false;
    _signOutRunning = true;
    try {
      final current = FirebaseAuth.instance.currentUser?.uid;
      if (noticeUid.isEmpty || (current != null && current != noticeUid)) {
        // A late callback/notice from the old account must never sign out or
        // navigate away from a newer account. Clearing is best-effort and confirmed.
        debugPrint('[SimLock] stale notice for another account');
        if (await _clearNativeNotice(noticeUid) &&
            (_noticeUid.isEmpty || _noticeUid == noticeUid)) {
          forcedSignOutPending = false;
          _noticeCleanupComplete = false;
          _noticeUid = '';
        }
        return false;
      }
      forcedSignOutPending = true;
      _noticeUid = noticeUid;
      _noticeCleanupComplete = false;
      final res = await AppSession.signOutFully(clearRememberedPhone: true);
      if (!res.firebaseSignedOut) {
        debugPrint('[SimLock] sign-out failed — notice kept for retry');
        return false;
      }
      _noticeCleanupComplete = res.localCleanupComplete;
      if (!res.localCleanupComplete) {
        debugPrint('[SimLock] cleanup incomplete — notice kept for retry');
      }
      if (navigate) {
        final nav = appNavigatorKey.currentState;
        if (nav == null) {
          // No usable navigation yet: the durable notice survives. Start-up or
          // the next resume will route/retry instead of acknowledging it now.
          debugPrint('[SimLock] navigator unavailable — notice kept');
          return true;
        }
        nav.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const LoginPage(notice: LoginNotice.simChanged),
          ),
          (route) => false,
        );
      }
      // LoginPage acknowledges only after its first usable frame. Until then
      // the native UID notice survives process death, even when cleanup is done.
      return true;
    } catch (e) {
      debugPrint('[SimLock] sign-out failed: ${e.runtimeType}');
      return false;
    } finally {
      _signOutRunning = false;
    }
  }

  /// LoginPage calls this from its post-frame callback (not merely after a
  /// push() request). Only a finished sign-out + cleanup + usable LoginPage
  /// may acknowledge the native notice. A failed clear remains pending.
  void onLoginNoticePresented(LoginNotice notice) {
    if (notice != LoginNotice.simChanged ||
        !forcedSignOutPending ||
        !_noticeCleanupComplete ||
        _clearingPresentedNotice ||
        _noticeUid.isEmpty ||
        FirebaseAuth.instance.currentUser != null) {
      return;
    }
    final noticeUid = _noticeUid;
    _clearingPresentedNotice = true;
    unawaited(() async {
      try {
        if (await _clearNativeNotice(noticeUid) &&
            FirebaseAuth.instance.currentUser == null &&
            _noticeUid == noticeUid) {
          forcedSignOutPending = false;
          _noticeCleanupComplete = false;
          _noticeUid = '';
        }
      } finally {
        _clearingPresentedNotice = false;
      }
    }());
  }

  Future<({bool permission, bool registered})?> _status(String uid) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('getStatus', {
        'ownerUid': uid,
      });
      if (map == null) return null;
      return (
        permission: map['permission'] == true,
        registered: map['registered'] == true,
      );
    } catch (e) {
      debugPrint('[SimLock] status failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Home health card. Permission granted (e.g. back from App Settings) but
  /// no confirmed list yet → registered here without a second tap (an
  /// existing or damaged list is never replaced without OTP; an unfinished
  /// OTP replacement is finished). Unknown → noPermission (card shows).
  Future<SimLockHealth> healthForHomeCard() async {
    if (AppSession.role != 'owner') return SimLockHealth.ok;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return SimLockHealth.ok;
    var status = await _status(uid);
    if (status == null) return SimLockHealth.noPermission;
    if (!status.permission) return SimLockHealth.noPermission;
    if (status.registered) return SimLockHealth.ok;
    await _register(uid, replace: false);
    status = await _status(uid);
    if (status == null || !status.permission) return SimLockHealth.noPermission;
    return status.registered ? SimLockHealth.ok : SimLockHealth.notRegistered;
  }

  Future<String?> _register(String uid, {required bool replace}) async {
    if (FirebaseAuth.instance.currentUser?.uid != uid) return null;
    try {
      final code = await _channel.invokeMethod<String>('register', {
        'ownerUid': uid,
        'replace': replace,
      });
      debugPrint('[SimLock] register result=$code replace=$replace');
      return code;
    } catch (e) {
      debugPrint('[SimLock] register failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Called right before the owner's capture scope is bound.
  ///
  /// [afterOtp] = OTP + PIN login: the current SIMs replace the old list. A
  /// replacement left unfinished by an earlier OTP is finished the same way
  /// (kept natively). Without permission or a readable SIM the old list is
  /// removed and capture stays paused until it can be made. Otherwise (PIN
  /// unlock / migration) only a never-registered uid gets a list. Never
  /// blocks login.
  Future<void> prepareForCapture(
    BuildContext context, {
    required bool afterOtp,
    required bool isAmharic,
  }) async {
    if (AppSession.role != 'owner') return;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return;
    try {
      final status = await _status(uid);
      // Allowed and confirmed (nothing pending): nothing to do without OTP.
      if (!afterOtp &&
          status?.permission == true &&
          status?.registered == true) {
        return;
      }
      if (status?.permission != true &&
          (afterOtp || !_askedThisRun) &&
          context.mounted) {
        _askedThisRun = true;
        if (await _showExplanation(context, isAmharic)) {
          await _requestPermission();
        }
      }
      await _register(uid, replace: afterOtp);
    } catch (e) {
      debugPrint('[SimLock] prepare failed: ${e.runtimeType}');
    }
  }

  /// Home health card button.
  Future<void> fixFromHealthCard(
    BuildContext context, {
    required bool isAmharic,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty || AppSession.role != 'owner') return;
    try {
      final status = await _status(uid);
      if (status?.permission != true) {
        if (!context.mounted || !await _showExplanation(context, isAmharic)) {
          return;
        }
        final result = await _requestPermission();
        if (result == 'blocked') {
          await _channel.invokeMethod<bool>('openAppSettings');
          return;
        }
        if (result != 'granted') return;
      }
      await _register(uid, replace: false);
    } catch (e) {
      debugPrint('[SimLock] card fix failed: ${e.runtimeType}');
    }
  }

  Future<String> _requestPermission() async {
    try {
      return await _channel.invokeMethod<String>('requestPermission') ??
          'denied';
    } catch (e) {
      debugPrint('[SimLock] permission request failed: ${e.runtimeType}');
      return 'denied';
    }
  }

  Future<bool> _showExplanation(BuildContext context, bool isAmharic) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'ፍቃድ ያስፈልጋል' : 'Permission needed',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          isAmharic ? explanationAm : explanationEn,
          style: const TextStyle(fontSize: 14, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              isAmharic ? 'አሁን አይደለም' : 'Not now',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              isAmharic ? 'ፍቃድ ስጥ' : 'Allow',
              style: const TextStyle(
                color: AppColors.blue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }
}
