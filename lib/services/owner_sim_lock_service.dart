import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import 'app_session.dart';
import 'owner_device_session_service.dart' show appNavigatorKey;

/// PR 2 — owner SIM lock bridge (Android `subscriptionId`, owner phones only).
///
/// The SIM rule itself runs natively (OwnerSimLock.kt) with no network. This
/// side asks for the phone permission, enrols the owner's SIMs after OTP + PIN
/// (or on the next PIN unlock for owners from before this version) and finishes
/// a native "new SIM" sign-out in Dart (`signOutFully(clearRememberedPhone: true)`
/// → empty LoginPage). Subscription IDs never leave the phone.
class OwnerSimLockService {
  OwnerSimLockService._();
  static final OwnerSimLockService instance = OwnerSimLockService._();

  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/owner_sim_lock',
  );

  /// Native statuses where capture/sharing stay stopped until the owner allows
  /// the permission (health-card warning).
  static const Set<String> permissionNeededStatuses = {
    'no_permission',
    'not_registered',
  };

  /// Statuses where this owner still has to enrol (asked on PIN unlock).
  static const Set<String> enrolNeededStatuses = {'grace', 'not_registered'};

  /// Exact owner-approved explanation shown before Android's permission dialog.
  static const String explanationAm =
      'ቢዝነስዎን ለመገንባት የሞባይል ባንኪንግ ክፍያዎች ለማረጋገጥ እና ለሰራተኛው ለማጋራት እባክዎ ፍቃድ ይስጡ።';
  static const String explanationEn =
      'To grow your business, please allow PayBirr to verify mobile banking payments and share them with your employee.';

  bool _handlerBound = false;
  bool _signOutRunning = false;
  bool _enrolRunning = false;
  bool _pendingStartupNotice = false;

  /// Native push while the app is on screen (new SIM → already signed out natively).
  void bindNativeEvents() {
    if (_handlerBound) return;
    _handlerBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSimLockSignedOut') {
        await handleNativeSignOutNotice();
      }
      return null;
    });
  }

  /// Enforces the SIM rule for [uid] now and returns the native status
  /// ('allow', 'grace', 'no_permission', 'not_registered', 'no_sim',
  /// 'read_failed', 'signed_out') or 'unknown' when the bridge failed.
  Future<String> check(String uid) async {
    if (uid.isEmpty) return 'unknown';
    try {
      return await _channel.invokeMethod<String>('check', {'uid': uid}) ??
          'unknown';
    } catch (e) {
      debugPrint('[OwnerSimLock] check failed: ${e.runtimeType}');
      return 'unknown';
    }
  }

  Future<bool> hasPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermission') == true;
    } catch (e) {
      debugPrint('[OwnerSimLock] hasPermission failed: ${e.runtimeType}');
      return false;
    }
  }

  /// 'granted', 'denied' or 'blocked' ("don't ask again" — only Settings can fix it).
  Future<String> requestPermission() async {
    try {
      return await _channel.invokeMethod<String>('requestPermission') ??
          'denied';
    } catch (e) {
      debugPrint('[OwnerSimLock] requestPermission failed: ${e.runtimeType}');
      return 'denied';
    }
  }

  Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod<bool>('openAppSettings');
    } catch (e) {
      debugPrint('[OwnerSimLock] openAppSettings failed: ${e.runtimeType}');
    }
  }

  Future<String> _register(String uid) async {
    try {
      return await _channel.invokeMethod<String>('register', {'uid': uid}) ??
          'failed';
    } catch (e) {
      debugPrint('[OwnerSimLock] register failed: ${e.runtimeType}');
      return 'failed';
    }
  }

  Future<void> _markRequired(String uid) async {
    try {
      await _channel.invokeMethod<bool>('markRequired', {'uid': uid});
    } catch (e) {
      debugPrint('[OwnerSimLock] markRequired failed: ${e.runtimeType}');
    }
  }

  Future<bool> _consumeSignOutNotice() async {
    try {
      return await _channel.invokeMethod<bool>('consumeSignOutNotice') == true;
    } catch (e) {
      debugPrint('[OwnerSimLock] consume notice failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Cold start (before runApp): enforce now, then finish a native SIM
  /// sign-out in Dart. True → startup must show LoginPage(simChanged).
  Future<bool> checkAtStartup() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && AppSession.role == 'owner') {
      await check(user.uid);
    }
    if (!await _consumeSignOutNotice()) return false;
    await AppSession.signOutFully(clearRememberedPhone: true);
    return true;
  }

  /// Read once by startup routing when a SIM sign-out finished before the
  /// navigator existed.
  bool consumePendingStartupNotice() {
    final pending = _pendingStartupNotice;
    _pendingStartupNotice = false;
    return pending;
  }

  /// App back on screen: enforce, then finish any native SIM sign-out.
  Future<void> checkOnResume() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && AppSession.role == 'owner') {
      await check(user.uid);
    }
    await handleNativeSignOutNotice();
  }

  /// Native side already stopped capture and signed Firebase out. Clean the
  /// Dart session exactly like PR 1 and show the empty LoginPage.
  Future<void> handleNativeSignOutNotice() async {
    if (_signOutRunning) return;
    _signOutRunning = true;
    try {
      if (!await _consumeSignOutNotice()) return;
      final res = await AppSession.signOutFully(clearRememberedPhone: true);
      if (!res.firebaseSignedOut) {
        debugPrint('[OwnerSimLock] signOutFully needs a retry');
      }
      final nav = appNavigatorKey.currentState;
      if (nav != null) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) =>
                const LoginPage(securityNotice: LoginSecurityNotice.simChanged),
          ),
          (route) => false,
        );
      } else {
        _pendingStartupNotice = true;
      }
    } catch (e) {
      debugPrint('[OwnerSimLock] sign-out handling failed: ${e.runtimeType}');
    } finally {
      _signOutRunning = false;
    }
  }

  /// Right after OTP + PIN activation (PR 1 `ensureActiveAfterOtpPin` proceed):
  /// explain → Android permission → register this phone's SIMs. Declined →
  /// capture stays stopped until the owner allows it.
  Future<void> enrolAfterOtpPin(
    BuildContext context, {
    required bool isAmharic,
  }) => _enrol(context, isAmharic: isAmharic, onlyIfNeeded: false);

  /// PIN unlock: only for owners not enrolled yet (from before this version or
  /// declined earlier). Android keeps a granted permission across app updates,
  /// so an enrolled owner is never asked again.
  Future<void> enrolIfNeededOnPin(
    BuildContext context, {
    required bool isAmharic,
  }) => _enrol(context, isAmharic: isAmharic, onlyIfNeeded: true);

  Future<void> _enrol(
    BuildContext context, {
    required bool isAmharic,
    required bool onlyIfNeeded,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    // After OTP the caller (PR 1 activation) is owner-only; a fresh owner's
    // cached role may not be written yet.
    if (uid.isEmpty || _enrolRunning) return;
    if (onlyIfNeeded && AppSession.role != 'owner') return;
    _enrolRunning = true;
    try {
      if (onlyIfNeeded && !enrolNeededStatuses.contains(await check(uid))) {
        return;
      }
      var granted = await hasPermission();
      if (!granted) {
        if (!context.mounted) return;
        await _showExplanation(context, isAmharic: isAmharic);
        granted = await requestPermission() == 'granted';
      }
      if (!granted) {
        await _markRequired(uid);
        return;
      }
      final result = await _register(uid);
      if (result != 'registered' && result != 'unsupported') {
        await _markRequired(uid);
      }
    } finally {
      _enrolRunning = false;
    }
  }

  Future<void> _showExplanation(
    BuildContext context, {
    required bool isAmharic,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          isAmharic ? 'የሲም ፍቃድ' : 'SIM permission',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          isAmharic ? explanationAm : explanationEn,
          style: const TextStyle(fontSize: 14, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.blue),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              isAmharic ? 'ቀጥል' : 'Continue',
              style: const TextStyle(color: AppColors.white),
            ),
          ),
        ],
      ),
    );
  }
}
