import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/auth_screens/login/masked_phone.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/system_health_card.dart';
import 'package:paybirr/services/pin_service.dart';
import 'package:paybirr/services/sim_lock_service.dart';
// Compile coverage for every file PR 2 touched (no Firebase is started).
import 'package:paybirr/auth_screens/login/login_page.dart';
import 'package:paybirr/auth_screens/pin_login_screen.dart';
import 'package:paybirr/auth_screens/login/existing_user_pin_screen.dart';
import 'package:paybirr/auth_screens/forgot_pin_screen.dart';
import 'package:paybirr/owner_screens/widgets/owner_session_actions.dart';
import 'package:paybirr/owner_screens/today_payments_page.dart';
import 'package:paybirr/owner_screens/owner_dashboard/owner_dashboard_page.dart';
import 'package:paybirr/auth_screens/login/otp_verification_screen.dart';
import 'package:paybirr/main.dart' as app;

void main() {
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
      expect(
        find.text('የሲም ፍቃድ ስለሌለ ክፍያ ማንበብና ለሰራተኛው ማጋራት ቆሟል'),
        findsOneWidget,
      );
      final button = find.text('ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ');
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
        expect(find.text('ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ'), findsNothing);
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
      expect(find.text('የሲም ፍቃድ ስለሌለ ክፍያ ማንበብና ለሰራተኛው ማጋራት ቆሟል'), findsNothing);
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
      expect(find.text('Fix'), findsNWidgets(2));
      expect(
        find.text('Allow to detect payments and confirm them to your employee'),
        findsOneWidget,
      );
    });
  });

  group('PR 2 — UID-bound forced PIN recovery', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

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
    expect(app.PayBirrApp, isNotNull);
  });
}
