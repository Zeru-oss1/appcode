import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Test fake of the native Firebase core. firebase_core brings the package
// along (it is not a direct dependency of the app).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:paybirr/auth_screens/login/masked_phone.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/system_health_card.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/owner_device_session_service.dart';
import 'package:paybirr/services/pin_service.dart';
import 'package:paybirr/services/sim_lock_service.dart';
// Compile coverage for every file PR 2 touched (import only, nothing runs).
import 'package:paybirr/auth_screens/login/login_page.dart';
import 'package:paybirr/auth_screens/pin_login_screen.dart';
import 'package:paybirr/auth_screens/login/existing_user_pin_screen.dart';
import 'package:paybirr/auth_screens/forgot_pin_screen.dart';
import 'package:paybirr/owner_screens/widgets/owner_session_actions.dart';
import 'package:paybirr/owner_screens/today_payments_page.dart';
import 'package:paybirr/owner_screens/owner_dashboard/owner_dashboard_page.dart';
import 'package:paybirr/owner_screens/owner_after_login_gate.dart';
import 'package:paybirr/auth_screens/login/otp_verification_screen.dart';
import 'package:paybirr/main.dart' as app;

void main() {
  // The sim_lock MethodChannel and the fake Firebase core need it.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PR 2 — masked own number on LoginPage (App Lock)', () {
    test('starts with 9 after +251 and hides the middle', () {
      expect(maskedLockedPhone('+251912345689'), '9** *** *89');
    });

    test('Safaricom 7… number is masked the same way', () {
      expect(maskedLockedPhone('+251712345634'), '7** *** *34');
    });

    test('no full number → no mask (blank box)', () {
      expect(maskedLockedPhone(''), isNull);
      expect(maskedLockedPhone('+25191234568'), isNull);
      expect(maskedLockedPhone('0912345689'), isNull);
      expect(maskedLockedPhone('+251812345689'), isNull);
      expect(maskedLockedPhone('+25191234568a'), isNull);
    });

    test('mask never shows more than the first and last two digits', () {
      final masked = maskedLockedPhone('+251912345689')!;
      expect(masked.replaceAll(RegExp(r'[^0-9]'), ''), '989');
    });
  });

  group('PR 2 — MaskedPhoneGuardFormatter', () {
    TextEditingValue v(String t) => TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );

    test('Back on the mask clears the whole box', () {
      var masked = true;
      var cleared = 0;
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => masked,
        onCleared: () {
          masked = false;
          cleared++;
        },
      );
      final out = f.formatEditUpdate(v('9** *** *89'), v('9** *** *8'));
      expect(out.text, isEmpty);
      expect(cleared, 1);
      expect(masked, isFalse);
    });

    test('typing or pasting on the mask also clears it (no * survives)', () {
      var masked = true;
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => masked,
        onCleared: () => masked = false,
      );
      expect(f.formatEditUpdate(v('9** *** *89'), v('9** *** *895')).text, '');
      masked = true;
      expect(f.formatEditUpdate(v('9** *** *89'), v('0911223344')).text, '');
    });

    test('a tap (selection only) keeps the mask', () {
      var cleared = false;
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => true,
        onCleared: () => cleared = true,
      );
      final old = v('9** *** *89');
      final tap = old.copyWith(
        selection: const TextSelection.collapsed(offset: 2),
      );
      expect(f.formatEditUpdate(old, tap), tap);
      expect(cleared, isFalse);
    });

    test('after the mask is gone digits pass through unchanged', () {
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => false,
        onCleared: () => fail('must not clear'),
      );
      expect(f.formatEditUpdate(v('091'), v('0912')).text, '0912');
    });

    test('digits-only filter after the guard never lets * in', () {
      expect(
        FilteringTextInputFormatter.digitsOnly
            .formatEditUpdate(v(''), v('9**12'))
            .text,
        '912',
      );
    });
  });

  group('PR 2 — 5 wrong PINs → full sign-out', () {
    test('threshold is 5', () {
      expect(PinService.wrongPinsBeforeSignOut, 5);
    });

    test('1–4 wrong PINs keep the user on the PIN screen', () {
      for (final n in [null, 0, 1, 2, 3, 4]) {
        expect(PinService.shouldSignOutAfterWrongPin(n), isFalse, reason: '$n');
      }
    });

    test('the 5th (and any later) wrong PIN signs out', () {
      expect(PinService.shouldSignOutAfterWrongPin(5), isTrue);
      expect(PinService.shouldSignOutAfterWrongPin(6), isTrue);
    });
  });

  group('PR 2 — SIM permission texts', () {
    test('owner explanation text is the agreed Amharic sentence', () {
      expect(
        SimLockService.explanationAm,
        'ቢዝነስዎን ለመገንባት የሞባይል ባንኪንግ ክፍያዎች ለማረጋገጥ እና ለሰራተኛው ለማጋራት እባክዎ ፍቃድ ይስጡ።',
      );
    });

    test('LoginPage notices exist for forced sign-outs', () {
      expect(LoginNotice.values, contains(LoginNotice.simChanged));
      expect(LoginNotice.values, contains(LoginNotice.tooManyPinAttempts));
    });
  });

  group('PR 2 — Home health card SIM row', () {
    Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

    testWidgets('missing SIM permission shows warning + agreed button', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SystemStatusBanner(
            notificationEnabled: true,
            backgroundRunning: true,
            isAmharic: true,
            onFixNotification: () {},
            onFixBackground: () {},
            simLockReady: false,
            onFixSimLock: () => taps++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // B4: the long reason is in the warning; the button says only «ፍቃድ ስጥ».
      expect(find.text(simPermissionWarningAm), findsOneWidget);
      expect(
        simPermissionWarningAm,
        contains('ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ'),
      );
      final button = find.text('ፍቃድ ስጥ');
      expect(button, findsOneWidget);
      await tester.tap(button);
      expect(taps, 1);
    });

    testWidgets('SIM ready (or unknown) shows no SIM row', (tester) async {
      for (final ready in <bool?>[true, null]) {
        await tester.pumpWidget(
          host(
            SystemStatusBanner(
              notificationEnabled: true,
              backgroundRunning: true,
              isAmharic: true,
              onFixNotification: () {},
              onFixBackground: () {},
              simLockReady: ready,
              onFixSimLock: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(simPermissionWarningAm), findsNothing);
        expect(find.text('ፍቃድ ስጥ'), findsNothing);
      }
    });

    testWidgets('permission there but SIM not registered → own text', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          SystemStatusBanner(
            notificationEnabled: true,
            backgroundRunning: true,
            isAmharic: true,
            onFixNotification: () {},
            onFixBackground: () {},
            simLockReady: false,
            simPermissionMissing: false,
            onFixSimLock: () => taps++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('የዚህ ስልክ ሲም ገና አልተመዘገበም (ሲም አልተገኘም) — ክፍያ ማንበብና ማጋራት ቆሟል'),
        findsOneWidget,
      );
      expect(find.text(simPermissionWarningAm), findsNothing);
      await tester.tap(find.text('ሲሙን መዝግብ'));
      expect(taps, 1);
    });

    testWidgets('all three issues can show together', (tester) async {
      await tester.pumpWidget(
        host(
          SystemStatusBanner(
            notificationEnabled: false,
            backgroundRunning: false,
            isAmharic: false,
            onFixNotification: () {},
            onFixBackground: () {},
            simLockReady: false,
            onFixSimLock: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      // B4: SIM, notification and battery share one layout and one label.
      expect(find.text('Allow'), findsNWidgets(3));
      expect(find.text(simPermissionWarningEn), findsOneWidget);
    });

    testWidgets('small screen (320×568), Amharic and English: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final am in [true, false]) {
        for (final permissionMissing in [true, false]) {
          await tester.pumpWidget(
            host(
              SystemStatusBanner(
                notificationEnabled: false,
                backgroundRunning: false,
                isAmharic: am,
                onFixNotification: () {},
                onFixBackground: () {},
                simLockReady: false,
                simPermissionMissing: permissionMissing,
                onFixSimLock: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('PR 2 — UID-bound forced PIN recovery', () {
    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
    });

    test('another UID cannot finish the persisted forced exit', () async {
      await PinService.markForcedSignOut('uidA');
      expect(await PinService.pendingForcedSignOutUid(), 'uidA');

      expect(await PinService.completeForcedSignOut('uidB'), isFalse);
      expect(await PinService.pendingForcedSignOutUid(), 'uidA');
      expect(await PinService.completeForcedSignOut('uidA'), isTrue);
      expect(await PinService.pendingForcedSignOutUid(), isNull);
    });

    test('OTP + PIN re-entry clears only the same UID marker', () async {
      await PinService.savePin('2580', ownerUid: 'uidA');
      await PinService.markForcedSignOut('uidA');

      await PinService.completeOtpPinLogin('uidB');
      expect(await PinService.pendingForcedSignOutUid(), 'uidA');
      await PinService.completeOtpPinLogin('uidA');
      expect(await PinService.pendingForcedSignOutUid(), isNull);
      expect(await PinService.currentAttemptCount(), 0);
    });

    test('the old count+owner fallback is recovered and reset', () async {
      await PinService.savePin('2580', ownerUid: 'uidA');
      for (var n = 0; n < PinService.wrongPinsBeforeSignOut; n++) {
        await PinService.verifyPin('0000');
      }
      expect(await PinService.currentAttemptCount(), 5);
      expect(await PinService.pendingForcedSignOutUid(), 'uidA');

      await PinService.completeOtpPinLogin('uidA');
      expect(await PinService.currentAttemptCount(), 0);
      expect(await PinService.pendingForcedSignOutUid(), isNull);
    });
  });

  group('PR 2 review A1 — an old forced-exit marker never traps a new login', () {
    bool applies({
      int? marker,
      int? stored,
      bool otp = false,
      int? live,
    }) => PinService.forcedExitApplies(
      markerAuthTime: marker,
      storedSessionAuthTime: stored,
      otpProof: otp,
      liveAuthTime: live,
    );

    test('same session (restart, no OTP) → still signed out', () {
      expect(applies(marker: 100, stored: 100), isTrue);
      expect(applies(marker: 100), isTrue);
      expect(applies(), isTrue); // older build: no time, no record
    });

    test('a newer OTP + PIN session is never signed out (offline too)', () {
      expect(applies(marker: 100, stored: 200), isFalse);
      // marker without auth_time = written before any later OTP + PIN
      expect(applies(stored: 200), isFalse);
    });

    test('right after a real OTP: only a marker of THIS session applies', () {
      expect(applies(marker: 100, otp: true, live: 200), isFalse);
      expect(applies(marker: 200, otp: true, live: 200), isTrue);
      expect(applies(otp: true, live: 200), isFalse); // no time = before OTP
      expect(applies(marker: 100, otp: true), isFalse); // OTP proof wins
    });

    test('marker value keeps uid and auth_time', () {
      expect(PinService.forcedExitMarkerValue('uidA', 1700), 'uidA|1700');
      expect(PinService.forcedExitMarkerValue('uidA', null), 'uidA');
      expect(PinService.parseForcedExitMarker('uidA|1700'), (
        uid: 'uidA',
        authTime: 1700,
      ));
      expect(PinService.parseForcedExitMarker('uidA'), (
        uid: 'uidA',
        authTime: null,
      ));
      expect(PinService.parseForcedExitMarker('|5'), isNull);
      expect(PinService.parseForcedExitMarker(''), isNull);
    });

    test('stored newer OTP + PIN session → marker ignored and removed', () async {
      FlutterSecureStorage.setMockInitialValues({
        'pin_forced_sign_out_uid': 'uidA|100',
      });
      SharedPreferences.setMockInitialValues({
        'pb_otp_pin_session': 'uidA|200',
      });
      expect(
        await PinService.forcedExitFor('uidA', otpProof: false),
        ForcedExit.none,
      );
      expect(await PinService.pendingForcedSignOutUid(), isNull);
    });

    test('same session still pending → applies; another uid → none', () async {
      FlutterSecureStorage.setMockInitialValues({
        'pin_forced_sign_out_uid': 'uidA|100',
      });
      SharedPreferences.setMockInitialValues({
        'pb_otp_pin_session': 'uidA|100',
      });
      expect(
        await PinService.forcedExitFor('uidA', otpProof: false),
        ForcedExit.applies,
      );
      expect(
        await PinService.forcedExitFor('uidB', otpProof: false),
        ForcedExit.none,
      );
      expect(await PinService.pendingForcedSignOutUid(), 'uidA');
    });
  });

  group('PR 2 review A1 — SIM notice without a time', () {
    // The same account is still signed in and the times cannot say which
    // session is newer: the native SIM rule decides.
    test('a new SIM now (or an unreadable answer) still signs out', () {
      expect(SimLockService.untimedNoticeApplies('SIGN_OUT_NEW_SIM'), isTrue);
      expect(SimLockService.untimedNoticeApplies(null), isTrue);
    });

    test('any other SIM rule name = older notice (no login loop)', () {
      for (final name in [
        'OK',
        'PAUSE_NO_PERMISSION',
        'PAUSE_REGISTRATION_UNREADABLE',
        'PAUSE_REGISTRATION_PENDING',
        'PAUSE_NOT_REGISTERED',
        'PAUSE_UNREADABLE',
        'PAUSE_NO_SIM',
      ]) {
        expect(SimLockService.untimedNoticeApplies(name), isFalse, reason: name);
      }
    });
  });

  group('PR 2 review A5 — the wrong-PIN count belongs to one account', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('another account\'s count is reset ONCE, then counts normally', () async {
      FlutterSecureStorage.setMockInitialValues({
        'user_pin_encrypted': '2580',
        'pin_attempt_count': '3',
        'pin_attempt_uid': 'uidA',
      });
      await PinService.bindAttemptsTo('uidB');
      expect(await PinService.currentAttemptCount(), 0);
      for (var n = 0; n < 4; n++) {
        await PinService.verifyPin('0000');
        await PinService.bindAttemptsTo('uidB'); // every attempt: no reset
      }
      expect(await PinService.currentAttemptCount(), 4);
      final fifth = await PinService.verifyPin('0000');
      expect(PinService.shouldSignOutAfterWrongPin(fifth.attemptCount), isTrue);
    });

    test('a count without an owner (older build) is kept — fail closed', () async {
      FlutterSecureStorage.setMockInitialValues({'pin_attempt_count': '4'});
      await PinService.bindAttemptsTo('uidA');
      expect(await PinService.currentAttemptCount(), 4);
    });
  });

  group('PR 2 review — Home card waits for the owner answer', () {
    const simLockChannel = MethodChannel('com.example.paybirr/sim_lock');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // What the native side holds for uidA, mirroring SimLock.kt.
    late List<String> storedList;
    late bool nativePending;
    late bool nativePermission;
    late List<MethodCall> calls;

    // What the Home card asks.
    Future<SimLockHealth> card() => SimLockService.instance.healthForHomeCard();

    Iterable<MethodCall> get registers =>
        calls.where((c) => c.method == 'register');

    // OTP + PIN just succeeded for uidA (otp_verification_screen.dart): both
    // pending marks are written by the real code, the native one through
    // `markReplacePending`.
    Future<void> otpJustPassed() async {
      await SimLockService.instance.noteOtpVerified('uidA');
      await OwnerDeviceSessionService.instance.markPendingOtpActivation('uidA');
    }

    setUpAll(() async {
      TestFirebaseCoreHostApi.setUp(_FakeCoreApi());
      await Firebase.initializeApp();
      expect(FirebaseAuth.instance.currentUser?.uid, 'uidA');
    });

    tearDownAll(() {
      TestFirebaseCoreHostApi.setUp(null);
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppSession.role = 'owner';
      // A phone that already had the owner's SIM list.
      storedList = ['old-sim'];
      nativePending = false;
      nativePermission = true;
      calls = [];
      messenger.setMockMethodCallHandler(simLockChannel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'getStatus':
            // SimLock.isRegistered: a list AND no pending mark.
            return {
              'permission': nativePermission,
              'registered': storedList.isNotEmpty && !nativePending,
            };
          case 'markReplacePending':
            nativePending = true;
            return true;
          case 'register':
            // SimLock.register: effectiveReplace = replace || pending.
            final replace = (call.arguments as Map)['replace'] == true;
            if (!nativePermission) {
              if (replace || nativePending) {
                storedList = []; // old list removed, mark stays
              }
              return 'NO_PERMISSION';
            }
            if (!replace && !nativePending && storedList.isNotEmpty) {
              return 'ALREADY';
            }
            storedList = ['sim-new'];
            nativePending = false;
            return 'REGISTERED';
        }
        return null;
      });
    });

    tearDown(() async {
      messenger.setMockMethodCallHandler(simLockChannel, null);
      AppSession.role = '';
      await OwnerDeviceSessionService.instance.clearPendingOtpActivation();
    });

    test('pending activation: no registration, old list stays', () async {
      await otpJustPassed();

      expect(await card(), SimLockHealth.notRegistered);
      expect(registers, isEmpty);
      // «ተወው» only signs out, so the old list must still be on record.
      expect(storedList, ['old-sim']);
      expect(nativePending, isTrue);
      // Asked again (resume / re-check) → still nothing.
      expect(await card(), SimLockHealth.notRegistered);
      expect(registers, isEmpty);
    });

    test('pending kept on disk (app restarted) also blocks', () async {
      await OwnerDeviceSessionService.instance.clearPendingOtpActivation();
      // Only the stored mark is read (no in-memory copy in this process);
      // the native mark is still there too.
      SharedPreferences.setMockInitialValues({
        'pb_pending_owner_activation_uid': 'uidA',
      });
      nativePending = true;

      expect(await card(), SimLockHealth.notRegistered);
      expect(registers, isEmpty);
      expect(storedList, ['old-sim']);
    });

    test('pending + no permission: permission card, no write', () async {
      await otpJustPassed();
      nativePermission = false;

      expect(await card(), SimLockHealth.noPermission);
      expect(registers, isEmpty);
      expect(storedList, ['old-sim']);
    });

    test('after «ንቁ አድርጅ» the card is ok again (no own write)', () async {
      await otpJustPassed();
      expect(await card(), SimLockHealth.notRegistered);

      // OwnerAfterLoginGate after the answer: the mark is gone and
      // prepareForCapture(afterOtp: true) has written the list.
      await OwnerDeviceSessionService.instance.clearPendingOtpActivation();
      storedList = ['sim-new'];
      nativePending = false;

      expect(await card(), SimLockHealth.ok);
      expect(registers, isEmpty);
    });

    test('control: no pending, card registers by itself', () async {
      // Back from Settings: permission granted now, never registered.
      storedList = [];

      expect(await card(), SimLockHealth.ok);
      expect(registers, hasLength(1));
      expect(
        registers.single.arguments,
        {'ownerUid': 'uidA', 'replace': false},
      );
      expect(storedList, ['sim-new']);
    });

    test('a pending mark of another account does not block', () async {
      // Permission just granted, never registered.
      storedList = [];
      await OwnerDeviceSessionService.instance.markPendingOtpActivation('uidB');

      expect(await card(), SimLockHealth.ok);
      expect(registers, hasLength(1));
    });

    test('control: other answers unchanged, nothing written', () async {
      expect(await card(), SimLockHealth.ok); // registered list
      expect(registers, isEmpty);

      nativePermission = false;
      expect(await card(), SimLockHealth.noPermission);

      calls.clear();
      AppSession.role = 'employee';
      expect(await card(), SimLockHealth.ok);
      expect(calls, isEmpty);
    });
  });

  test('compile coverage references', () {
    expect(LoginPage, isNotNull);
    expect(PinLoginScreen, isNotNull);
    expect(ExistingUserPinScreen, isNotNull);
    expect(ForgotPinScreen, isNotNull);
    expect(lockOwnerApp, isNotNull);
    expect(TodayPaymentsPage, isNotNull);
    expect(OwnerDashboardPage, isNotNull);
    expect(OTPVerificationScreen, isNotNull);
    expect(SimLockHealth.values.length, 3);
    expect(OwnerAfterLoginGate.run, isNotNull);
    expect(app.PayBirrApp, isNotNull);
  });
}

/// Test-only stand-in for the native Firebase core of this file: one default
/// app whose Firebase Auth user is `uidA`.
class _FakeCoreApi implements TestFirebaseCoreHostApi {
  CoreFirebaseOptions _options() {
    return CoreFirebaseOptions(
      apiKey: 'test',
      appId: 'test',
      messagingSenderId: 'test',
      projectId: 'test',
    );
  }

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async {
    return CoreInitializeResponse(
      name: appName,
      options: initializeAppRequest,
      pluginConstants: {},
    );
  }

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    return [
      // What the native side answers at start-up: the signed-in user inside
      // the firebase_auth plugin constants (the same shape as on a phone).
      CoreInitializeResponse(
        name: defaultFirebaseAppName,
        options: _options(),
        pluginConstants: {
          'plugins.flutter.io/firebase_auth': {
            // InternalUserInfo order: uid … lastSignInTimestamp, then the
            // list of providers (empty here).
            'APP_CURRENT_USER': [
              [
                'uidA',
                null,
                null,
                null,
                null,
                false,
                false,
                null,
                null,
                null,
                null,
                null,
              ],
              <Object?>[],
            ],
            'APP_LANGUAGE_CODE': 'en',
          },
        },
      ),
    ];
  }

  @override
  Future<CoreFirebaseOptions> optionsFromResource() async => _options();
}
