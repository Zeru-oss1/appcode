import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/auth_screens/login/login_page.dart';
import 'package:paybirr/auth_screens/pin_login_screen.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/system_health_card.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/owner_sim_lock_service.dart';

/// PR 2 — App Lock masked number, security notices, SIM-lock health card and
/// the owner's wrong-PIN limit. The SIM rule itself is covered by the Kotlin
/// OwnerSimLockTest.
void main() {
  group('maskOwnerPhone', () {
    test('masks a +2519 number as 9******NN (after the +251 prefix)', () {
      expect(LoginPage.maskOwnerPhone('+251912345689'), '9******89');
    });

    test('never masks anything that is not a valid Ethiopian mobile', () {
      expect(LoginPage.maskOwnerPhone(''), isNull);
      expect(LoginPage.maskOwnerPhone('0912345689'), isNull);
      expect(LoginPage.maskOwnerPhone('+25191234568'), isNull);
      expect(LoginPage.maskOwnerPhone('+251812345689'), isNull);
    });
  });

  group('MaskedPhoneGuardFormatter', () {
    const masked = TextEditingValue(text: '9******89');

    test('any edit while masked clears the whole box', () {
      var unmasked = 0;
      var isMasked = true;
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => isMasked,
        onUnmask: () {
          unmasked++;
          isMasked = false;
        },
      );
      // Back (delete one char)
      expect(
        f.formatEditUpdate(masked, const TextEditingValue(text: '9******8')),
        TextEditingValue.empty,
      );
      expect(unmasked, 1);
    });

    test('typing or pasting into the masked box also clears it', () {
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => true,
        onUnmask: () {},
      );
      expect(
        f.formatEditUpdate(masked, const TextEditingValue(text: '9******891')),
        TextEditingValue.empty,
      );
      expect(
        f.formatEditUpdate(masked, const TextEditingValue(text: '*******')),
        TextEditingValue.empty,
      );
    });

    test('moving the cursor only does not clear the box', () {
      var unmasked = 0;
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => true,
        onUnmask: () => unmasked++,
      );
      const moved = TextEditingValue(
        text: '9******89',
        selection: TextSelection.collapsed(offset: 3),
      );
      expect(f.formatEditUpdate(masked, moved), moved);
      expect(unmasked, 0);
    });

    test('after unmasking, normal digits pass through', () {
      final f = MaskedPhoneGuardFormatter(
        isMasked: () => false,
        onUnmask: () {},
      );
      const typed = TextEditingValue(text: '9123');
      expect(f.formatEditUpdate(TextEditingValue.empty, typed), typed);
    });
  });

  group('LoginPage', () {
    late String savedPhone;
    setUp(() => savedPhone = AppSession.phoneNumber);
    tearDown(() => AppSession.phoneNumber = savedPhone);

    Future<void> pump(WidgetTester tester, LoginPage page) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pump();
    }

    String fieldText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('App Lock shows the masked number; Back clears it all', (
      tester,
    ) async {
      AppSession.phoneNumber = '+251912345689';
      await pump(tester, const LoginPage(appLock: true));
      expect(fieldText(tester), '9******89');
      expect(find.text('912345689'), findsNothing);

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(fieldText(tester), isEmpty);

      await tester.enterText(find.byType(TextField), '912345689');
      await tester.pump();
      expect(fieldText(tester), '912345689');
    });

    testWidgets('security sign-out: empty box and the SIM message', (
      tester,
    ) async {
      AppSession.phoneNumber = '+251912345689';
      await pump(
        tester,
        const LoginPage(
          appLock: true,
          securityNotice: LoginSecurityNotice.simChanged,
        ),
      );
      expect(fieldText(tester), isEmpty);
      expect(
        find.textContaining(
          RegExp('አዲስ መለያ ወይም ሲም ገብቷል|A new account or SIM was inserted'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('plain LoginPage never pre-fills a number', (tester) async {
      AppSession.phoneNumber = '+251912345689';
      await pump(tester, const LoginPage());
      expect(fieldText(tester), isEmpty);
    });
  });

  group('SystemStatusBanner SIM row', () {
    Future<void> pump(WidgetTester tester, {required bool needed}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemStatusBanner(
              notificationEnabled: true,
              backgroundRunning: true,
              isAmharic: true,
              onFixNotification: () {},
              onFixBackground: () {},
              simPermissionNeeded: needed,
              onFixSimPermission: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('shows the owner-approved button when capture is paused', (
      tester,
    ) async {
      await pump(tester, needed: true);
      expect(find.text('ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ'), findsOneWidget);
    });

    testWidgets('hidden when the SIM lock is fine', (tester) async {
      await pump(tester, needed: false);
      expect(find.text('ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ'), findsNothing);
    });
  });

  test('health card shows only for missing permission / not registered', () {
    expect(OwnerSimLockService.permissionNeededStatuses, {
      'no_permission',
      'not_registered',
    });
    expect(OwnerSimLockService.enrolNeededStatuses, {
      'grace',
      'not_registered',
    });
  });

  test('owner explanation text is the owner-approved wording', () {
    expect(
      OwnerSimLockService.explanationAm,
      'ቢዝነስዎን ለመገንባት የሞባይል ባንኪንግ ክፍያዎች ለማረጋገጥ እና ለሰራተኛው ለማጋራት እባክዎ ፍቃድ ይስጡ።',
    );
  });

  test('owner is signed out on the 4th wrong PIN', () {
    expect(PinLoginScreen.ownerWrongPinSignOutAttempts, 4);
  });
}
