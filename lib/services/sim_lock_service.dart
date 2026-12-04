import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import 'app_session.dart';
import 'owner_device_session_service.dart' show appNavigatorKey;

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

  /// Native → Dart: a new SIM was found while Flutter is on screen.
  void attachNativeHandler() {
    if (_handlerAttached) return;
    _handlerAttached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSimLockSignedOut') {
        await consumeNativeNotice();
        await finishSignOutAndShowLogin();
      }
      return null;
    });
  }

  /// True once after the native side signed out because of a new SIM.
  Future<bool> consumeNativeNotice() async {
    try {
      return await _channel.invokeMethod<bool>('consumeNotice') == true;
    } catch (e) {
      debugPrint('[SimLock] notice read failed: ${e.runtimeType}');
      return false;
    }
  }

  /// App resumed from background: a pending notice means sign-out happened.
  Future<void> checkOnResume() async {
    if (await consumeNativeNotice()) {
      await finishSignOutAndShowLogin();
    }
  }

  /// Same clean exit as PR 1: blank LoginPage, Trusted Session revoked,
  /// OTP + PIN required. Local SQLite payments are not touched (G1).
  Future<void> finishSignOutAndShowLogin() async {
    if (_signOutRunning) return;
    _signOutRunning = true;
    try {
      final res = await AppSession.signOutFully(clearRememberedPhone: true);
      if (!res.localCleanupComplete) {
        debugPrint('[SimLock] sign-out cleanup incomplete (retried on start)');
      }
      appNavigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginPage(notice: LoginNotice.simChanged),
        ),
        (route) => false,
      );
    } catch (e) {
      debugPrint('[SimLock] sign-out failed: ${e.runtimeType}');
    } finally {
      _signOutRunning = false;
    }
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

  /// Home health card: true when capture is paused for a missing permission
  /// or a missing SIM registration (unknown → true, fail closed).
  Future<bool> needsAttention() async {
    if (AppSession.role != 'owner') return false;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return false;
    final status = await _status(uid);
    if (status == null) return true;
    return !status.permission || !status.registered;
  }

  /// Called right before the owner's capture scope is bound.
  ///
  /// [afterOtp] = OTP + PIN login: the current SIMs replace the old list
  /// (permission refused → old list removed; capture stays paused until it is
  /// granted). Otherwise (PIN unlock / migration) a missing list is created
  /// once; an existing list never changes without OTP. Never blocks login.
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
      if (status?.permission != true &&
          (afterOtp || !_askedThisRun) &&
          context.mounted) {
        _askedThisRun = true;
        if (await _showExplanation(context, isAmharic)) {
          await _requestPermission();
        }
      }
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      final code = await _channel.invokeMethod<String>('register', {
        'ownerUid': uid,
        'replace': afterOtp,
      });
      debugPrint('[SimLock] register result=$code afterOtp=$afterOtp');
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
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      final code = await _channel.invokeMethod<String>('register', {
        'ownerUid': uid,
        'replace': false,
      });
      debugPrint('[SimLock] card register result=$code');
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
