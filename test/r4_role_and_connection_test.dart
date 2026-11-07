// Phone test 2026-11-07: an owner's phone was switched to employee screens
// silently, the decline button showed "Connecting…", and the invitation
// page had no way out. One number = one role (owner rule).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_connection/invitation_found_view.dart';
import 'package:paybirr/services/profile_fields.dart';

Widget _view({
  bool connecting = false,
  bool declining = false,
  VoidCallback? onConnect,
}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: InvitationFoundView(
        isAmharic: false,
        businessName: 'Shop',
        ownerName: 'Owner',
        ownerPhone: '+251911111111',
        invitationTime: 'just now',
        isConnecting: connecting,
        isDeclining: declining,
        onConnect: onConnect ?? () {},
        onDeclineConfirmed: () {},
      ),
    ),
  ),
);

void main() {
  group('ProfileFields.roleConflict', () {
    test('owner phone, employee on the server = conflict (the bug)', () {
      expect(ProfileFields.roleConflict('owner', 'employee'), 'employee');
      expect(ProfileFields.roleConflict('employee', 'owner'), 'owner');
    });

    test('same role, pending or unknown = no conflict (no session end)', () {
      expect(ProfileFields.roleConflict('owner', 'owner'), isNull);
      expect(ProfileFields.roleConflict('employee', 'employee'), isNull);
      // Removed employee (server pending) keeps the existing flow.
      expect(ProfileFields.roleConflict('employee', 'pending'), isNull);
      expect(ProfileFields.roleConflict('owner', 'pending'), isNull);
      expect(ProfileFields.roleConflict('owner', null), isNull);
      expect(ProfileFields.roleConflict('', 'owner'), isNull);
      expect(ProfileFields.roleConflict('pending', 'employee'), isNull);
    });
  });

  group('InvitationFoundView', () {
    testWidgets('declining shows its own spinner, not "Connecting…"', (
      tester,
    ) async {
      await tester.pumpWidget(_view(declining: true));
      expect(find.text('Declining...'), findsOneWidget);
      expect(find.text('Connecting...'), findsNothing);
      // Both buttons are locked while declining.
      final buttons = tester.widgetList<ButtonStyleButton>(
        find.byWidgetPredicate(
          (w) => w is ElevatedButton || w is OutlinedButton,
        ),
      );
      expect(buttons.every((b) => b.onPressed == null), isTrue);
    });

    testWidgets('connecting shows "Connecting…" only on accept', (
      tester,
    ) async {
      await tester.pumpWidget(_view(connecting: true));
      expect(find.text('Connecting...'), findsOneWidget);
      expect(find.text('Declining...'), findsNothing);
    });

    testWidgets('idle: both buttons can be tapped', (tester) async {
      await tester.pumpWidget(_view());
      final buttons = tester.widgetList<ButtonStyleButton>(
        find.byWidgetPredicate(
          (w) => w is ElevatedButton || w is OutlinedButton,
        ),
      );
      expect(buttons, isNotEmpty);
      expect(buttons.every((b) => b.onPressed != null), isTrue);
    });
  });

  group('accept warning (owner 2026-11-07)', () {
    testWidgets('names the shop; Back changes nothing', (tester) async {
      var connects = 0;
      await tester.pumpWidget(_view(onConnect: () => connects++));
      await tester.tap(find.text('🔗 Connect'));
      await tester.pumpAndSettle();
      expect(find.text('Connect with Shop?'), findsOneWidget);
      expect(
        find.textContaining('cannot change your role or shop yourself'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('connect_confirm_back')));
      await tester.pumpAndSettle();
      expect(connects, 0);
    });

    testWidgets('confirm connects once', (tester) async {
      var connects = 0;
      await tester.pumpWidget(_view(onConnect: () => connects++));
      await tester.tap(find.text('🔗 Connect'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('connect_confirm_ok')));
      await tester.pumpAndSettle();
      expect(connects, 1);
    });
  });
}
