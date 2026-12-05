import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth_screens/login/login_page.dart';
import '../core/core/app_colors.dart';
import 'app_session.dart';
import 'owner_device_session_service.dart'
    show appNavigatorKey, OwnerDeviceSessionService;
import 'pin_service.dart';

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
  // Exact stored notice (`uid` or `uid|auth_time`) being finished.
  String _noticeRaw = '';

  // A1: the account + auth_time proven by a real OTP in this process.
  String _otpProofUid = '';
  int? _otpProofAuthTime;

  /// True while a new-SIM sign-out was detected but has not finished on the
  /// Dart side. LoginPage then never takes the same-account PIN shortcut.
  bool forcedSignOutPending = false;

  /// B1: bumped after the after-login SIM step so the Home card re-checks.
  final ValueNotifier<int> healthChanges = ValueNotifier<int>(0);

  void notifyHealthChanged() => healthChanges.value++;

  void _resetNoticeState() {
    forcedSignOutPending = false;
    _noticeCleanupComplete = false;
    _noticeRaw = '';
  }

  /// Native → Dart: a new SIM was found while Flutter is on screen.
  void attachNativeHandler() {
    if (_handlerAttached) return;
    _handlerAttached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSimLockSignedOut') {
        final args = call.arguments;
        final raw = args is Map
            ? (args['notice'] as String? ?? args['uid'] as String? ?? '')
            : '';
        await _finishForNotice(raw, navigate: true);
      }
      return null;
    });
  }

  /// Real OTP just succeeded for [uid]: the stored SIM list is no longer
  /// trusted until the replacement is written (kept across app restarts, so
  /// a later role/shop setup or PIN unlock still replaces it).
  /// A1: a notice written for an older session can never sign this fresh OTP
  /// session out — it is cleared (best effort) and the in-memory guards end,
  /// even when the earlier cleanup could not be confirmed.
  Future<void> noteOtpVerified(String uid) async {
    _otpProofUid = uid;
    _otpProofAuthTime = await PinService.liveAuthTimeSeconds();
    try {
      final ok = await _channel.invokeMethod<bool>('markReplacePending', {
        'ownerUid': uid,
      });
      if (ok != true) debugPrint('[SimLock] pending mark not saved');
    } catch (e) {
      debugPrint('[SimLock] pending mark failed: ${e.runtimeType}');
    }
    final peek = await _peekNativeNotice();
    final raw = peek.raw;
    if (peek.confirmed && raw != null && !_noticeAppliesToLive(raw, uid)) {
      if (!await _clearNativeNotice(raw)) {
        debugPrint('[SimLock] old notice kept — it cannot affect this session');
      }
    }
    _resetNoticeState();
  }

  /// A1: does the stored notice still apply to the live session of [uid]?
  /// Native already signed that session out of Firebase, so a live session
  /// of the same account is normally a newer sign-in.
  bool _noticeAppliesToLiveWith(
    ForcedExitMarker m,
    String uid,
    int? storedSessionAuthTime,
  ) {
    if (m.uid != uid) return false;
    final proof = _otpProofUid == uid;
    return PinService.forcedExitApplies(
      markerAuthTime: m.authTime,
      storedSessionAuthTime: storedSessionAuthTime,
      otpProof: proof,
      liveAuthTime: proof ? _otpProofAuthTime : null,
    );
  }

  bool _noticeAppliesToLive(String raw, String uid) {
    final m = PinService.parseForcedExitMarker(raw);
    if (m == null) return false;
    // Only reached right after a real OTP (proof set above).
    return _noticeAppliesToLiveWith(m, uid, null);
  }

  /// The notice was stored without a time, or this process saw the OTP but
  /// could not read its time: the session times cannot order the two.
  bool _noticeTimeUnknown(ForcedExitMarker notice) =>
      notice.authTime == null ||
      (_otpProofUid == notice.uid && _otpProofAuthTime == null);

  /// Times unknown → the live SIM rule decides (native decision names).
  /// `SIGN_OUT_NEW_SIM` = a new SIM is in the phone now, so the exit still
  /// applies. An unreadable answer (null) counts the same (fail closed; OTP +
  /// PIN is always the way back). Any other name = the SIM list was already
  /// replaced by a newer OTP + PIN, so the notice is older than this session
  /// and must not sign it out (no login loop).
  static bool untimedNoticeApplies(String? liveDecision) =>
      liveDecision == null || liveDecision == 'SIGN_OUT_NEW_SIM';

  /// The native SIM rule for [uid]'s live session (no side effects, no SIM id);
  /// null when it could not be read.
  Future<String?> _liveDecision(String uid) async {
    try {
      final decision = await _channel.invokeMethod<String>('pinReturnDecision', {
        'ownerUid': uid,
      });
      return (decision == null || decision.isEmpty) ? null : decision;
    } catch (e) {
      debugPrint('[SimLock] notice decision failed: ${e.runtimeType}');
      return null;
    }
  }

  /// A confirmed absent notice has raw=null. A read error has confirmed=false,
  /// so it can never be mistaken for permission to acknowledge a forced exit.
  Future<({bool confirmed, String? raw})> _peekNativeNotice() async {
    try {
      final raw = await _channel.invokeMethod<String>('peekNotice');
      return (confirmed: true, raw: (raw == null || raw.isEmpty) ? null : raw);
    } catch (e) {
      debugPrint('[SimLock] notice read failed: ${e.runtimeType}');
      return (confirmed: false, raw: null);
    }
  }

  /// Compare-and-clear of the exact stored value (`uid` or `uid|auth_time`).
  Future<bool> _clearNativeNotice(String expectedRaw) async {
    try {
      final cleared = await _channel.invokeMethod<bool>('clearNotice', {
        'notice': expectedRaw,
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
    final raw = peek.raw;
    if (!peek.confirmed || raw == null) return false;
    return _finishForNotice(raw, navigate: false);
  }

  /// App resumed from background: a pending notice means sign-out happened.
  Future<void> checkOnResume() async {
    final peek = await _peekNativeNotice();
    final raw = peek.raw;
    if (peek.confirmed && raw != null) {
      await _finishForNotice(raw, navigate: true);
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
    String noticeRaw, {
    required bool navigate,
  }) async {
    if (_signOutRunning) return false;
    _signOutRunning = true;
    try {
      final notice = PinService.parseForcedExitMarker(noticeRaw);
      final noticeUid = notice?.uid ?? '';
      final current = FirebaseAuth.instance.currentUser?.uid;
      var staleForSameAccount = false;
      if (notice != null && current == noticeUid) {
        // A1: the same account signed in again (newer OTP + PIN session) —
        // the old notice must not sign it out again (no login loop).
        staleForSameAccount = !_noticeAppliesToLiveWith(
          notice,
          noticeUid,
          await PinService.otpPinSessionAuthTime(noticeUid),
        );
        // The same account is STILL signed in, so the native sign-out did not
        // take. When the times cannot order notice and session, the SIM rule
        // itself decides: a new SIM found now is never ignored.
        if (staleForSameAccount && _noticeTimeUnknown(notice)) {
          staleForSameAccount = !untimedNoticeApplies(
            await _liveDecision(noticeUid),
          );
        }
      }
      if (noticeUid.isEmpty ||
          (current != null && current != noticeUid) ||
          staleForSameAccount) {
        // A late callback/notice from an old account/session must never sign
        // out or navigate away from a newer one. Clearing is best-effort.
        debugPrint('[SimLock] stale notice (older account or session)');
        if (await _clearNativeNotice(noticeRaw) &&
            (_noticeRaw.isEmpty || _noticeRaw == noticeRaw)) {
          _resetNoticeState();
        } else if (staleForSameAccount) {
          // Kept on disk, but it can never apply to this session.
          _resetNoticeState();
        }
        return false;
      }
      forcedSignOutPending = true;
      _noticeRaw = noticeRaw;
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
        _noticeRaw.isEmpty ||
        FirebaseAuth.instance.currentUser != null) {
      return;
    }
    final noticeRaw = _noticeRaw;
    _clearingPresentedNotice = true;
    unawaited(() async {
      try {
        if (await _clearNativeNotice(noticeRaw) &&
            FirebaseAuth.instance.currentUser == null &&
            _noticeRaw == noticeRaw) {
          _resetNoticeState();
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

  /// B5 / A2: may [uid] come back with the PIN only (no OTP)?
  /// - after the owner's own «ውጣ» ([afterOwnExit]): only when the SIM check is
  ///   fully OK (permission, a finished registration, every current SIM
  ///   registered). No SIM / unreadable / no permission / new SIM → OTP.
  /// - App Lock: a new SIM still requires OTP (capture rules are unchanged).
  /// Any error → false (OTP). Employees have no SIM rule.
  Future<bool> allowsPinOnlyReturn(
    String uid, {
    required bool afterOwnExit,
  }) async {
    if (AppSession.role != 'owner') return true;
    if (uid.isEmpty) return false;
    String? decision;
    try {
      decision = await _channel.invokeMethod<String>('pinReturnDecision', {
        'ownerUid': uid,
      });
    } catch (e) {
      debugPrint('[SimLock] PIN return check failed: ${e.runtimeType}');
      return false;
    }
    if (decision == null || decision.isEmpty) return false;
    if (afterOwnExit) return decision == 'OK';
    return decision != 'SIGN_OUT_NEW_SIM';
  }

  /// Home health card. Permission granted (e.g. back from App Settings) but
  /// no confirmed list yet → registered here without a second tap (an
  /// existing or damaged list is never replaced without OTP). Unknown →
  /// noPermission (card shows).
  ///
  /// While the after-OTP activation question («ይህን ስልክ ንቁ አድርግ») is still
  /// open nothing is written here → notRegistered: natively a pending mark
  /// makes even a non-replacing call overwrite the owner's list. The list is
  /// written only by OwnerAfterLoginGate after the owner's answer.
  Future<SimLockHealth> healthForHomeCard() async {
    if (AppSession.role != 'owner') return SimLockHealth.ok;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isEmpty) return SimLockHealth.ok;
    var status = await _status(uid);
    if (status == null) return SimLockHealth.noPermission;
    if (!status.permission) return SimLockHealth.noPermission;
    if (status.registered) return SimLockHealth.ok;
    // Not answered yet (or «ተወው» is about to sign out): keep the old list.
    if (await OwnerDeviceSessionService.instance.hasPendingOtpActivation(uid)) {
      return SimLockHealth.notRegistered;
    }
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
