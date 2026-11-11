// R4 phone test 2026-11-06: Add employee waits for the invitation result,
// keeps the page open on a refusal, and closes only when it was sent.
// Owner 2026-11-06: owner-side codes never fall through as "sent".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/employees/add_employee_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/invite_messages.dart';
import 'package:paybirr/owner_screens/widgets/employees/invite_flow.dart';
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
              await Navigator.push<InviteOutcome>(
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
    FirebaseService.lookupWaitMinutes = null;
    final noClock =
        inviteFailureText(FirebaseService.inviteLookupLimit, true)!.text;
    expect(noClock, contains('ብዙ ስልክ ቁጥሮችን'));
    expect(noClock, isNot(contains('null')));
    FirebaseService.inviteCheckCode = 'L2';
    final t = inviteFailureText(FirebaseService.inviteCheckFailed, true)!.text;
    expect(t, contains('L2'));
    expect(t, isNot(contains('ብዙ ስልክ ቁጥሮችን')));
  });

  // Main cause decision (reviewer 2026-11-06): limit vs other refusal must
  // not depend on the phone clock.
  group('lookupLimitState', () {
    final start = DateTime.utc(2026, 11, 6, 12, 0);

    test('full counter in its window = limit with minutes left', () {
      final s = FirebaseService.lookupLimitState(
        count: 5,
        windowStart: start,
        now: start.add(const Duration(minutes: 40)),
      );
      expect(s.limit, isTrue);
      expect(s.waitMinutes, 20);
      expect(
        FirebaseService.lookupLimitState(
          count: 5,
          windowStart: start,
          now: start.add(const Duration(minutes: 59, seconds: 30)),
        ).waitMinutes,
        1,
      );
    });

    test('phone clock 3 hours ahead: still the limit, no minute number', () {
      final s = FirebaseService.lookupLimitState(
        count: 5,
        windowStart: start,
        now: start.add(const Duration(hours: 3)),
      );
      expect(s.limit, isTrue);
      expect(s.waitMinutes, isNull);
    });

    test('phone clock behind the window start: limit, no minute number', () {
      final s = FirebaseService.lookupLimitState(
        count: 5,
        windowStart: start,
        now: start.subtract(const Duration(hours: 2)),
      );
      expect(s.limit, isTrue);
      expect(s.waitMinutes, isNull);
    });

    test('counter not full (or missing) = not the limit', () {
      for (final count in [0, 1, 4]) {
        final s = FirebaseService.lookupLimitState(
          count: count,
          windowStart: start,
          now: start,
        );
        expect(s.limit, isFalse, reason: 'count $count');
      }
      expect(
        FirebaseService.lookupLimitState(
          count: 0,
          windowStart: null,
          now: start,
        ).limit,
        isFalse,
      );
    });
  });

  test('refusal code: a known cause wins over a code', () {
    // Employee account: L2 even when the counter is unreadable (old rules).
    expect(FirebaseService.lookupRefusalCode('employee'), 'L2');
    expect(
      FirebaseService.lookupRefusalCode('employee', counterReadable: false),
      'L2',
    );
    for (final role in ['owner', 'pending', null]) {
      expect(
        FirebaseService.lookupRefusalCode(role, counterReadable: false),
        'L1',
        reason: '$role',
      );
    }
    expect(FirebaseService.lookupRefusalCode('owner'), 'L4');
    for (final role in ['pending', null, '']) {
      expect(FirebaseService.lookupRefusalCode(role), 'L5', reason: '$role');
    }
  });

  test('L2 is explained in plain words, not only a code', () {
    FirebaseService.inviteCheckCode = 'L2';
    final am = inviteFailureText(FirebaseService.inviteCheckFailed, true)!;
    final en = inviteFailureText(FirebaseService.inviteCheckFailed, false)!;
    expect(am.text, contains('በሰራተኛነት ተመዝግቧል'));
    expect(am.text, contains('ሰራተኛ ባለቤት መሆን ስለማይችል'));
    expect(en.text, contains('registered as an employee'));
    expect(am.aboutPhone, isFalse);
  });

  // Owner 2026-11-07: OwnerDashboardPage and the employees page use the same
  // sendEmployeeInvitation flow; these are its decisions.
  group('shared invite decisions (both pages)', () {
    test('09…, 9…, +2519… and 2519… are one number', () {
      for (final raw in [
        '0911223344',
        '911223344',
        '+251911223344',
        '251911223344',
        ' 0911 223 344 ',
      ]) {
        expect(normalizeInvitePhone(raw), '+251911223344', reason: raw);
      }
      for (final raw in ['', '091122334', '0811223344', 'abc', '+25191122334']) {
        expect(normalizeInvitePhone(raw), isNull, reason: raw);
      }
    });

    test('a new invitation id = sent; an existing one = already waiting', () {
      final sent = inviteOutcomeFor(
        'aB3xYz9connectionId1',
        existing: false,
        isAmharic: true,
      );
      expect(sent.kind, InviteKind.sent);
      expect(sent.connectionId, 'aB3xYz9connectionId1');
      final waiting = inviteOutcomeFor(
        'aB3xYz9connectionId1',
        existing: true,
        isAmharic: true,
      );
      expect(waiting.kind, InviteKind.alreadyPending);
      expect(inviteAlreadyPendingText(true), contains('በመጠባበቅ ላይ'));
    });

    test('codes, null and unknown answers are never "sent"', () {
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
        'SOME_NEW_CODE',
      ]) {
        final o = inviteOutcomeFor(code, existing: false, isAmharic: true);
        expect(o.kind, InviteKind.failed, reason: '$code');
        expect(o.message, isNotEmpty, reason: '$code');
      }
    });

    test('owner number = E2, the number field is marked', () {
      final o = inviteOutcomeFor(
        FirebaseService.inviteNotEligible,
        existing: false,
        isAmharic: true,
      );
      expect(o.message, 'ይህ ቁጥር እንደ ሰራተኛ ሊጋበዝ አይችልም (ኮድ E2)።');
      expect(o.aboutPhone, isTrue);
    });

    test('success text is the agreed sentence', () {
      expect(
        inviteSentText(true),
        'ግብዣ ተልኳል። ሰራተኛው PayBirr ከፍቶ እስኪቀበል በመጠባበቅ ላይ ይሆናል።',
      );
    });
  });
}
