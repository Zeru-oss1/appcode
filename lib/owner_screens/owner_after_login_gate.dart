import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import '../services/app_session.dart';
import '../services/notification_listener_service.dart';
import '../services/owner_device_session_service.dart';
import '../services/sim_lock_service.dart';

/// PR 2 review B1/B2 (owner 2026-12-04): what runs right after the PIN, on
/// the owner's main screen — never on a PIN page:
/// 1. After a real OTP: «ይህን ስልክ ንቁ ማድረግ ይፈልጋሉ?» ([OwnerDeviceSessionService
///    .ensureActiveAfterOtpPin]). Until this phone is confirmed active,
///    [AppSession.ensureOwnerCaptureScope] refuses to bind, so this phone
///    neither reads nor shares payments. «ተወው» works offline (→ LoginPage);
///    «አዎ» without internet says «ኢንተርኔትዎን ያረጋግጡ» and costs no read.
/// 2. The SIM permission (Amharic explanation first). After OTP the stored
///    SIM list is replaced (native pending mark, `SimLock.register`).
/// 3. Capture bind + listener + active-device watcher.
class OwnerAfterLoginGate {
  OwnerAfterLoginGate._();

  static bool _running = false;
  static final Stopwatch _loginClock = Stopwatch();

  /// B3: PIN submitted → start of the login timing (debug log only).
  static void markLoginStart() {
    _loginClock
      ..reset()
      ..start();
  }

  /// B3: `[PERF] login step=… ms=…` — times only, no personal data.
  static void perf(String step) {
    if (!_loginClock.isRunning) return;
    debugPrint('[PERF] login step=$step ms=${_loginClock.elapsedMilliseconds}');
  }

  static bool _same(String uid) =>
      FirebaseAuth.instance.currentUser?.uid == uid &&
      AppSession.role == 'owner' &&
      !AppSession.signedOutOnDevice;

  /// Called from the owner main screen's first frame. One run at a time.
  static Future<void> run(
    BuildContext context, {
    required bool isAmharic,
  }) async {
    if (_running) return;
    _running = true;
    try {
      perf('dashboard_first_frame');
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isEmpty || !_same(uid)) return;
      final pending = await OwnerDeviceSessionService.instance
          .hasPendingOtpActivation(uid);
      if (!context.mounted || !_same(uid)) return;

      if (pending) {
        if (!await _activateThisPhone(context, isAmharic: isAmharic)) return;
        if (!context.mounted || !_same(uid)) return;
        perf('activation_done');
      }

      await SimLockService.instance.prepareForCapture(
        context,
        afterOtp: pending,
        isAmharic: isAmharic,
      );
      if (!context.mounted || !_same(uid)) return;
      perf('sim_ready');

      // A normal PIN unlock already bound capture before navigating; only the
      // OTP path binds here, after the phone was confirmed active.
      if (pending) {
        await _bindCapture(context, isAmharic: isAmharic, uid: uid);
        if (!context.mounted || !_same(uid)) return;
      }
      OwnerDeviceSessionService.instance.startWatchingActiveDevice();
      SimLockService.instance.notifyHealthChanged();
      perf('gate_done');
    } catch (e) {
      debugPrint('[AfterLogin] gate failed: ${e.runtimeType}');
    } finally {
      _running = false;
      _loginClock.stop();
    }
  }

  static Future<void> _bindCapture(
    BuildContext context, {
    required bool isAmharic,
    required String uid,
  }) async {
    final bound = await AppSession.ensureOwnerCaptureScope();
    if (!context.mounted || !_same(uid)) return;
    if (bound) {
      unawaited(
        NotificationListenerService.instance.initialize().catchError((
          Object e,
        ) {
          debugPrint('[AfterLogin] listener init failed: ${e.runtimeType}');
        }),
      );
      perf('capture_bound');
      return;
    }
    // Fail closed: capture stays off; the owner sees it and can retry.
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          content: Text(
            isAmharic
                ? 'ክፍያ መቀበል መጀመር አልተቻለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'
                : 'Payment capture could not be started. Check your internet and try again.',
          ),
          action: SnackBarAction(
            label: isAmharic ? 'እንደገና' : 'Retry',
            onPressed: () {
              if (!context.mounted || !_same(uid)) return;
              unawaited(_bindCapture(context, isAmharic: isAmharic, uid: uid));
            },
          ),
        ),
      );
  }

  /// true = this phone is now the active owner phone.
  static Future<bool> _activateThisPhone(
    BuildContext context, {
    required bool isAmharic,
  }) async {
    final outcome = await OwnerDeviceSessionService.instance
        .ensureActiveAfterOtpPin(
          context,
          isAmharic: isAmharic,
          knownBusinessId: AppSession.businessId,
        );
    if (outcome == OwnerActivationOutcome.proceed) return true;
    if (outcome == OwnerActivationOutcome.cancelledSignedOut) return false;
    if (!context.mounted) return false;
    // failed = the server could not be reached (before or after the choice).
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ActivatePhoneDialog(isAmharic: isAmharic),
    );
    return ok == true;
  }
}

/// «ይህን ስልክ ንቁ ማድረግ ይፈልጋሉ?» when the server could not be asked.
/// - «ተወው»: full sign-out → LoginPage (works without internet).
/// - «ይህን ስልክ ንቁ አድርግ»: only with a network; one attempt at a time, so
///   repeated taps never add reads. Without a network nothing is sent and
///   «እባክዎ ኢንተርኔትዎን ያረጋግጡ» is shown. A connectivity listener (no
///   Firestore cost) updates that line when the network comes back.
class _ActivatePhoneDialog extends StatefulWidget {
  final bool isAmharic;

  const _ActivatePhoneDialog({required this.isAmharic});

  @override
  State<_ActivatePhoneDialog> createState() => _ActivatePhoneDialogState();
}

class _ActivatePhoneDialogState extends State<_ActivatePhoneDialog> {
  bool _busy = false;
  bool _noInternet = false;
  String? _error;
  StreamSubscription<List<ConnectivityResult>>? _netSub;

  bool get _am => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    try {
      _netSub = Connectivity().onConnectivityChanged.listen(
        (results) {
          if (!mounted) return;
          final online = results.any((r) => r != ConnectivityResult.none);
          setState(() {
            _noInternet = !online;
            if (online && _error == _checkInternetText) _error = null;
          });
        },
        onError: (Object e) {
          debugPrint('[AfterLogin] connectivity error: ${e.runtimeType}');
        },
      );
    } catch (e) {
      debugPrint('[AfterLogin] connectivity listen failed: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    unawaited(
      _netSub?.cancel().catchError((Object e) {
        debugPrint('[AfterLogin] connectivity cancel failed: ${e.runtimeType}');
      }),
    );
    super.dispose();
  }

  String get _checkInternetText =>
      _am ? 'እባክዎ ኢንተርኔትዎን ያረጋግጡ።' : 'Please check your internet.';

  Future<bool> _hasNetwork() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (e) {
      debugPrint('[AfterLogin] connectivity read failed: ${e.runtimeType}');
      return true; // unknown → let the real request decide
    }
  }

  Future<void> _activate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (!await _hasNetwork()) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _noInternet = true;
        _error = _checkInternetText;
      });
      return;
    }
    if (!mounted) return;
    final outcome = await OwnerDeviceSessionService.instance
        .ensureActiveAfterOtpPin(
          context,
          isAmharic: _am,
          knownBusinessId: AppSession.businessId,
          takeoverAlreadyConfirmed: true,
        );
    if (!mounted) return;
    if (outcome == OwnerActivationOutcome.proceed) {
      Navigator.of(context).pop(true);
      return;
    }
    if (outcome == OwnerActivationOutcome.cancelledSignedOut) {
      // Another phone won with a newer OTP: LoginPage already replaced
      // every route (this dialog included).
      return;
    }
    setState(() {
      _busy = false;
      _error = _checkInternetText;
    });
  }

  Future<void> _leave() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await AppSession.signOutFully(clearRememberedPhone: true);
    if (!mounted) return;
    if (!res.firebaseSignedOut) {
      setState(() {
        _busy = false;
        _error = _am
            ? 'መውጣት አልተሳካም። እባክዎ እንደገና ይሞክሩ።'
            : 'Sign out failed. Please try again.';
      });
      return;
    }
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error ?? (_noInternet ? _checkInternetText : null);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          _am ? 'ይህን ስልክ ንቁ ማድረግ ይፈልጋሉ?' : 'Make this phone active?',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _am
                  ? 'ይህ ስልክ ንቁ እስኪሆን ድረስ ክፍያ አያነብም፣ ለሰራተኛውም አያጋራም። ሌላ ስልክ ንቁ ከሆነ ንቁነቱን ያጣል።'
                  : 'Until this phone is active it does not read or share payments. Another active phone will lose active access.',
              style: const TextStyle(fontSize: 14, height: 1.45),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(
                error,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : _leave,
            child: Text(
              _am ? 'ተወው' : 'Cancel',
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
            onPressed: _busy ? null : _activate,
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.white,
                    ),
                  )
                : Text(
                    _am ? 'ይህን ስልክ ንቁ አድርግ' : 'Activate this phone',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
