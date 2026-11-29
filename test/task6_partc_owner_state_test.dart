// Part C (owner D5b + O98, 2026-11-03): the owner screen shows the real Task 6
// state of each payment, read from native SQLite (match_status, offer_state).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

void main() {
  OwnerPaymentState s(String? match, String? offer, {bool young = false}) =>
      OwnerLocalLedgerService.ownerStateOf(
        matchStatus: match,
        offerState: offer,
        young: young,
      );

  group('ownerStateOf', () {
    test('an employee confirmed it / it was shown to an employee', () {
      expect(s('one_tap', 'claimed'), OwnerPaymentState.confirmed);
      expect(s('last_four', 'open'), OwnerPaymentState.sent);
      expect(s('last_four', 'published'), OwnerPaymentState.sent);
    });

    test('owner review states', () {
      // §7t: 'expired' = nobody confirmed it in time (owner phone, server time).
      // §8a: 'not_mine' = the employee sent it back (local state, owner phone).
      for (final o in ['owner_review', 'not_mine', 'wrong_digits', 'no_code', 'overflow', 'denied', 'failed', 'expired']) {
        expect(s('last_four', o), OwnerPaymentState.review, reason: o);
      }
      expect(s('conflict', null), OwnerPaymentState.review);
      expect(s('suspect', null), OwnerPaymentState.review);
    });

    test('no request only after the 2-minute window (O91 may still take it)', () {
      for (final m in ['none', 'late', 'legacy']) {
        expect(s(m, null, young: true), OwnerPaymentState.checking, reason: m);
        expect(s(m, null), OwnerPaymentState.noRequest, reason: m);
      }
      // O147: ineligible (<10 ETB / >50,000 ETB / unmatchable) is noRequest at once.
      expect(s('ineligible', null, young: true), OwnerPaymentState.noRequest);
      expect(s('ineligible', null), OwnerPaymentState.noRequest);
      expect(s('last_four', 'late', young: true), OwnerPaymentState.checking);
      expect(s('last_four', 'late'), OwnerPaymentState.noRequest);
    });

    test('undecided or still sending is never called sent or "no request"', () {
      expect(s(null, null), OwnerPaymentState.checking);
      expect(s('retry', null), OwnerPaymentState.checking);
      expect(s('one_tap', null), OwnerPaymentState.checking);
      expect(s('last_four', 'retry'), OwnerPaymentState.checking);
      expect(s('something_new', null), OwnerPaymentState.checking);
    });
  });

  test('UI status: sent·confirmed / waiting·review / no request', () {
    String ui(OwnerPaymentState x) => OwnerLocalLedgerService.uiStatusOf(x);
    expect(ui(OwnerPaymentState.confirmed), 'forwarded');
    expect(ui(OwnerPaymentState.sent), 'forwarded');
    expect(ui(OwnerPaymentState.checking), 'pending');
    expect(ui(OwnerPaymentState.review), 'pending');
    expect(ui(OwnerPaymentState.noRequest), 'notforwarded');
  });

  test('labels: both languages, every one says the payment was received or sent', () {
    for (final x in OwnerPaymentState.values) {
      final am = OwnerLocalLedgerService.stateLabel(x, isAmharic: true);
      expect(am, isNotEmpty);
      // Owner 2026-11-03: no inner reason (time, code, quota…) on the screen.
      for (final hidden in ['ቀን', 'ሰዓት', 'ኮድ', 'ሰርቨር']) {
        expect(am.contains(hidden), isFalse, reason: '$x: $hidden');
      }
      expect(OwnerLocalLedgerService.stateLabel(x, isAmharic: false), isNotEmpty);
    }
  });

  group('§7u owner wording (2026-11-04): confirmed / needs review / quiet', () {
    String am(
      OwnerPaymentState x, {
      String? by,
      List<String> to = const [],
      int count = 0,
      bool? has,
    }) => OwnerLocalLedgerService.stateLabel(
      x,
      isAmharic: true,
      confirmedBy: by,
      offeredTo: to,
      employeeCount: count,
      hasEmployee: has,
    );

    test('confirmed: by name, or without a known name', () {
      expect(am(OwnerPaymentState.confirmed, by: 'አበበ'), '✅ ተረጋግጧል · በአበበ');
      expect(am(OwnerPaymentState.confirmed), '✅ ተረጋግጧል');
    });

    test('offered (§7v): never "checking"; names only with two employees', () {
      const one = '⏳ ለሰራተኛ ቀርቧል · ማረጋገጫ በመጠበቅ ላይ';
      expect(am(OwnerPaymentState.sent, to: ['አበበ'], count: 1), one);
      expect(am(OwnerPaymentState.sent), one);
      expect(
        am(OwnerPaymentState.sent, to: ['አበበ'], count: 2),
        '⏳ ለአበበ ቀርቧል · ማረጋገጫ በመጠበቅ ላይ',
      );
      expect(
        am(OwnerPaymentState.sent, to: ['አበበ', 'ካሳ'], count: 2),
        '⏳ ለአበበ እና ለካሳ ቀርቧል · ማረጋገጫ በመጠበቅ ላይ',
      );
      expect(am(OwnerPaymentState.sent), isNot(am(OwnerPaymentState.checking)));
    });

    test('checking / review / not shared; no status line when no employee', () {
      // §8b (owner phone test): the checking text is back beside [አቋርጥ].
      expect(am(OwnerPaymentState.checking), 'ጥያቄ በመፈተሽ ላይ…');
      expect(am(OwnerPaymentState.checking, has: true), 'ጥያቄ በመፈተሽ ላይ…');
      expect(am(OwnerPaymentState.review), '⚠️ ግምገማ የሚፈልግ');
      // §8b: no request found says so; stopped by the owner stays plain "not shared".
      expect(am(OwnerPaymentState.noRequest), 'ያልተጋራ · ጥያቄ ያልተገኘለት');
      expect(am(OwnerPaymentState.noRequest, has: true), 'ያልተጋራ · ጥያቄ ያልተገኘለት');
      expect(
        OwnerLocalLedgerService.stateLabel(OwnerPaymentState.noRequest, isAmharic: true, skipped: true),
        'ያልተጋራ',
      );
      expect(
        OwnerLocalLedgerService.stateLabel(OwnerPaymentState.noRequest, isAmharic: false),
        'Not shared · no request found',
      );
      expect(
        OwnerLocalLedgerService.stateLabel(OwnerPaymentState.noRequest, isAmharic: false, skipped: true),
        'Not shared',
      );
      expect(am(OwnerPaymentState.noRequest, has: false), '');
      expect(
        OwnerLocalLedgerService.stateLabel(OwnerPaymentState.noRequest, isAmharic: true, hasEmployee: false, skipped: true),
        '',
      );
      expect(am(OwnerPaymentState.checking, has: false), '');
    });
  });

  group('§7u [ዝለል]', () {
    test('skipped is "not shared" at once, even while young', () {
      expect(s('skipped', null, young: true), OwnerPaymentState.noRequest);
      expect(s('skipped', null), OwnerPaymentState.noRequest);
      expect(s('retry', null, young: true), OwnerPaymentState.checking);
    });

    bool can(String? match, String? offer, {bool? has}) =>
        OwnerLocalLedgerService.canSkipRow(
          matchStatus: match,
          offerState: offer,
          state: s(match, offer, young: true),
          hasEmployee: has,
        );

    test('offered only while still being checked and not offered yet', () {
      for (final m in [null, 'retry', 'none', 'late']) {
        expect(can(m, null), isTrue, reason: '$m');
      }
      // O147: ineligible is immediately noRequest, so [አቋርጥ] is not shown.
      expect(can('ineligible', null), isFalse);
      expect(can('none', null, has: true), isTrue);
      expect(can('none', null, has: false), isFalse);
      expect(can('one_tap', null), isFalse);
      expect(can('last_four', 'open'), isFalse);
      expect(can('conflict', null), isFalse);
      expect(can('skipped', null), isFalse);
      expect(can('none', 'open'), isFalse);
    });

    test('a skipped row never reads as in progress for the ago label', () {
      final five = DateTime.now().subtract(const Duration(minutes: 1));
      expect(agoLabel({'ownerState': 'noRequest', 'dateTime': five}, true), isNull);
    });
  });

  group('§7w daily change: today vs yesterday (whole days, counts)', () {
    test('percent when yesterday had payments, rounded, signed', () {
      expect(const DailyChange(15, 10).percent, 50);
      expect(const DailyChange(5, 10).percent, -50);
      expect(const DailyChange(1, 3).percent, -67);
      expect(const DailyChange(10, 10).percent, 0);
      expect(const DailyChange(15, 10).hasPercent, isTrue);
    });

    test('yesterday 0: no percent, the difference is today\'s count', () {
      const c = DailyChange(4, 0);
      expect(c.hasPercent, isFalse);
      expect(c.diff, 4);
      expect(const DailyChange(0, 0).diff, 0);
    });

    test('unknown yesterday is never treated as 0', () {
      const c = DailyChange(4, null);
      expect(c.known, isFalse);
      expect(c.hasPercent, isFalse);
    });
  });

  test('E3: "ከX ደቂቃ በፊት" only while in progress, never on old/finished rows', () {
    final five = DateTime.now().subtract(const Duration(minutes: 5));
    expect(agoLabel({'ownerState': 'checking', 'dateTime': five}, true), 'ከ5 ደቂቃ በፊት');
    expect(agoLabel({'ownerState': 'sent', 'dateTime': five}, true), 'ከ5 ደቂቃ በፊት');
    for (final s in ['confirmed', 'review', 'noRequest']) {
      expect(agoLabel({'ownerState': s, 'dateTime': five}, true), isNull, reason: s);
    }
  });

  test('candidate employees come from match_candidates, once each, in order', () {
    expect(
      OwnerLocalLedgerService.candidateEmployees('r1:e1,r2:e2,r3:e1'),
      ['e1', 'e2'],
    );
    expect(OwnerLocalLedgerService.candidateEmployees(null), isEmpty);
    expect(OwnerLocalLedgerService.candidateEmployees('broken,r9:'), isEmpty);
  });

  test('§7t point 2: one timer to the earliest "looking for a request" flip', () {
    final now = DateTime(2026, 11, 3, 12, 0, 0);
    Map<String, dynamic> row(String state, bool young, Duration ago) => {
      'ownerState': state,
      'young': young,
      'capturedAtMs': now.subtract(ago).millisecondsSinceEpoch,
    };
    expect(
      OwnerLocalLedgerService.nextCheckingFlip([
        row('checking', true, const Duration(seconds: 30)),
        row('checking', true, const Duration(seconds: 90)),
        row('sent', true, const Duration(seconds: 100)),
        row('checking', false, const Duration(minutes: 5)),
      ], now),
      const Duration(seconds: 90),
    );
    expect(
      OwnerLocalLedgerService.nextCheckingFlip([row('noRequest', false, const Duration(minutes: 3))], now),
      isNull,
    );
  });

  test('checking window = PaymentMatcher.GRACE_BEFORE_REQUEST_MS (3 min, §8b)', () {
    expect(OwnerLocalLedgerService.checkingWindow, const Duration(minutes: 3));
  });

  group('O92 (owner D6): ❌ የእኔ አይደለም asks once', () {
    Future<bool?> ask(WidgetTester tester, String key) async {
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  answer = await confirmRejectOneTap(context, true),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('ይህ ክፍያ የእርስዎ ደንበኛ አይደለም? ለባለቤቱ ይላካል'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('go back = nothing is sent', (tester) async {
      expect(await ask(tester, 'offer_reject_cancel'), isFalse);
    });

    testWidgets('yes = send to the owner', (tester) async {
      expect(await ask(tester, 'offer_reject_confirm'), isTrue);
    });
  });
}
