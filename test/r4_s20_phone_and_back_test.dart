import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/owner_dashboard/owner_employee/phone_input_formatter.dart';
import 'package:paybirr/owner_screens/owner_dashboard/widgets/header_bar.dart';
import 'package:paybirr/owner_screens/widgets/employees/invite_flow.dart';

/// §20 (owner phone test 2026-11-08).
void main() {
  group('setup page phone field (owner 2026-11-09: a typed 0 is shown)', () {
    test('a typed leading 0 stays visible, one 0 only', () {
      expect(displayPhoneDigits('0'), '0');
      expect(displayPhoneDigits('09'), '09');
      expect(displayPhoneDigits('0912345678'), '0912345678');
      expect(displayPhoneDigits('0712345678'), '0712345678');
      expect(displayPhoneDigits('00912345678'), '0912345678');
      expect(displayPhoneDigits('09123456789'), '0912345678');
    });
    test('a pasted or fully typed country code is dropped', () {
      expect(displayPhoneDigits('+251912345678'), '912345678');
      expect(displayPhoneDigits('251712345678'), '712345678');
    });
    test('9… and 7… stay as typed; never more than 9 digits', () {
      expect(displayPhoneDigits('912345678'), '912345678');
      expect(displayPhoneDigits('7123'), '7123');
      expect(displayPhoneDigits('9123456789'), '912345678');
    });
    test('what the field shows is sent as the same +251 number', () {
      expect(
        normalizeInvitePhone(displayPhoneDigits('0912345678')),
        '+251912345678',
      );
      expect(
        normalizeInvitePhone(displayPhoneDigits('0712345678')),
        '+251712345678',
      );
    });
  });

  group('the number sent to the server (unchanged for 9, now also 7)', () {
    test('every format of an Ethio telecom number is the same number', () {
      for (final raw in [
        '912345678',
        '0912345678',
        '+251912345678',
        '251912345678',
      ]) {
        expect(normalizeInvitePhone(raw), '+251912345678', reason: raw);
      }
    });
    test('every format of a Safaricom number is the same number', () {
      for (final raw in [
        '712345678',
        '0712345678',
        '+251712345678',
        '251712345678',
      ]) {
        expect(normalizeInvitePhone(raw), '+251712345678', reason: raw);
      }
    });
    test('other starts and wrong lengths are refused', () {
      expect(normalizeInvitePhone('812345678'), isNull);
      expect(normalizeInvitePhone('91234567'), isNull);
      expect(normalizeInvitePhone('0912345'), isNull);
    });
  });

  group('setup page back button (same as the employee page)', () {
    Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('shows the arrow and calls Back', (tester) async {
      var backs = 0;
      await tester.pumpWidget(
        wrap(
          HeaderBar(
            title: 'PayBirr',
            skipLabel: 'Skip',
            onSkip: () {},
            onBack: () => backs++,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      expect(backs, 1);
    });

    testWidgets('while Back asks the server: spinner, no second tap', (
      tester,
    ) async {
      var backs = 0;
      await tester.pumpWidget(
        wrap(
          HeaderBar(
            title: 'PayBirr',
            skipLabel: 'Skip',
            onSkip: () {},
            onBack: () => backs++,
            isBackLoading: true,
          ),
        ),
      );
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(IconButton));
      expect(backs, 0);
    });

    testWidgets('no back button when none is given (old use)', (tester) async {
      await tester.pumpWidget(
        wrap(HeaderBar(title: 'PayBirr', skipLabel: 'Skip', onSkip: () {})),
      );
      expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    });
  });
}
