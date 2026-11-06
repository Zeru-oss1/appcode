// R4 phone test 2026-11-06: Add employee waits for the invitation result,
// keeps the page open on a refusal, and closes only when it was sent.
// Owner 2026-11-06: owner-side codes never fall through as "sent".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/employees/add_employee_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/invite_messages.dart';
import 'package:paybirr/services/firebase_service.dart';

Future<void> _openPage(
  WidgetTester tester,
  Future<InviteOutcome> Function(Map<String, dynamic>) onSubmit,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => AddEmployeePage(
                    isAmharic: false,
                    ownerEnabledBanks: const ['Telebirr'],
                    onSubmit: onSubmit,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), 'Abebe');
  await tester.enterText(find.byType(TextField).at(2), '0911223344');
  await tester.tap(find.byType(Checkbox).first);
  await tester.pump();
}

void main() {
  testWidgets('Save shows loading, a refusal stays on the page in place', (
    tester,
  ) async {
    final reply = Completer<InviteOutcome>();
    var calls = 0;
    await _openPage(tester, (_) {
      calls++;
      return reply.future;
    });

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // A second tap while sending sends nothing.
    await tester.tap(find.byType(TextButton).last, warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);

    reply.complete(
      const InviteOutcome.failed('number refused', aboutPhone: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('number refused'), findsOneWidget);
    expect(find.byType(AddEmployeePage), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    // Editing the number clears the message; a retry is possible.
    await tester.enterText(find.byType(TextField).at(2), '0911223355');
    await tester.pump();
    expect(find.text('number refused'), findsNothing);
  });

  testWidgets('the page closes only when the invitation was sent', (
    tester,
  ) async {
    await _openPage(tester, (_) async => const InviteOutcome.sent());
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(AddEmployeePage), findsNothing);
  });

  test('every refusal code has an owner message; an invitation id is sent', () {
    for (final code in [
      null,
      FirebaseService.inviteSelfConnected,
      FirebaseService.inviteOtherConnected,
      FirebaseService.inviteNotEligible,
      FirebaseService.inviteTooMany,
      FirebaseService.inviteLookupLimit,
      FirebaseService.inviteCheckFailed,
      FirebaseService.inviteNetworkError,
      'SELF_CONNECTION',
    ]) {
      expect(inviteFailureText(code, true), isNotNull, reason: '$code');
      expect(inviteFailureText(code, false), isNotNull, reason: '$code');
    }
    expect(inviteFailureText('aB3xYz9connectionId', true), isNull);
  });

  test('owner-number message is neutral and coded', () {
    final am = inviteFailureText(FirebaseService.inviteNotEligible, true)!;
    final en = inviteFailureText(FirebaseService.inviteNotEligible, false)!;
    expect(am.text, contains('E2'));
    expect(en.text, contains('E2'));
    expect(en.text.toLowerCase(), isNot(contains('owner')));
    expect(am.text, isNot(contains('ባለቤት')));
    expect(am.aboutPhone, isTrue);
  });

  test('limit shows the minutes left; other refusals show their code', () {
    FirebaseService.lookupWaitMinutes = 23;
    expect(
      inviteFailureText(FirebaseService.inviteLookupLimit, true)!.text,
      contains('23'),
    );
    FirebaseService.inviteCheckCode = 'L2';
    final t = inviteFailureText(FirebaseService.inviteCheckFailed, true)!.text;
    expect(t, contains('L2'));
    expect(t, isNot(contains('ብዙ ስልክ ቁጥሮችን')));
  });
}
