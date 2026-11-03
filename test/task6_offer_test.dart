// Task 6 part B2-2: offer model, code normalization (same vectors as
// PaymentMatcherTest.kt), entry counter mirror of firestore.rules, card hint
// and the dialog's first line. Pure logic only — no Firebase instance.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart';
import 'package:paybirr/employee_screens/employee_main_screen/pending_payment.dart';
import 'package:paybirr/models/offer.dart';
import 'package:paybirr/services/offer_service.dart';
import 'package:paybirr/services/payment_request_service.dart';

Map<String, dynamic> _offerMap({
  String mode = 'last_four',
  String status = 'open',
  String kind = 'phone',
  Object amount = 50000,
  List<String> requests = const ['r1'],
  String? payerName,
  String? reviewReason,
}) => {
  'amountMinor': amount,
  'bank': 'telebirr',
  'paidAt': Timestamp.fromMillisecondsSinceEpoch(1793040000000),
  'mode': mode,
  'codeKind': kind,
  'candidateRequestIds': requests,
  'candidateEmployeeIds': ['e1'],
  'status': status,
  if (payerName != null) 'payerName': payerName,
  if (reviewReason != null) 'reviewReason': reviewReason,
};

PendingPayment _pending({
  String id = 'r1',
  int amountMinor = 50000,
  String note = 'ጫማ',
  int queue = 1,
  String bank = 'telebirr',
}) => PendingPayment(
  id: id,
  businessId: 'shop',
  amountMinor: amountMinor,
  note: note,
  bank: bank,
  queueNumber: queue,
  createdAt: DateTime.utc(2026, 10, 26, 10),
  cashierId: 'e1',
  cashierName: 'Abebe',
);

void main() {
  group('normalizeEntry = PaymentMatcher.normalizeEntry (Kotlin)', () {
    test('phone: exactly 4 digits, spaces around ignored, no lookalikes', () {
      const k = OfferCodeKind.phone;
      expect(Offer.normalizeEntry('1001', k), '1001');
      expect(Offer.normalizeEntry(' 1001 ', k), '1001');
      expect(Offer.normalizeEntry('I00I', k), isNull); // no I≡1
      expect(Offer.normalizeEntry('1OO1', k), isNull); // no O≡0
      expect(Offer.normalizeEntry('101', k), isNull);
      expect(Offer.normalizeEntry('10011', k), isNull);
      expect(Offer.normalizeEntry(null, k), isNull);
      expect(Offer.normalizeEntry('١٢٣٤', k), isNull); // non-ASCII digits
    });
    test('reference: exactly 2 letters/digits, upper-cased, no lookalikes', () {
      const k = OfferCodeKind.reference;
      expect(Offer.normalizeEntry('xq', k), 'XQ');
      expect(Offer.normalizeEntry(' XQ ', k), 'XQ');
      expect(Offer.normalizeEntry('8p', k), '8P');
      expect(Offer.normalizeEntry('9XQ', k), isNull);
      expect(Offer.normalizeEntry('X', k), isNull);
      expect(Offer.normalizeEntry('X-', k), isNull);
      expect(Offer.normalizeEntry('ሀለ', k), isNull);
      expect(Offer.normalizeEntry('si', k), 'SI');
      expect(Offer.normalizeEntry('S1', k), 'S1'); // stays S1, never SI
    });
  });

  group('Offer.fromMap', () {
    test('reads a valid offer; payer name only when present', () {
      final o = Offer.fromMap('id', _offerMap(mode: 'one_tap', payerName: ' ABEBE '))!;
      expect(o.mode, OfferMode.oneTap);
      expect(o.codeKind, OfferCodeKind.phone);
      expect(o.status, OfferStatus.open);
      expect(o.amountMinor, 50000);
      expect(o.payerName, 'ABEBE');
      expect(o.namesRequest('r1'), isTrue);
      expect(o.namesRequest('r2'), isFalse);
      expect(Offer.fromMap('id', _offerMap())!.payerName, isNull);
    });
    test('malformed → null (never shown as claimable)', () {
      expect(Offer.fromMap('id', null), isNull);
      expect(Offer.fromMap('id', _offerMap(amount: 500.0)), isNull);
      expect(Offer.fromMap('id', _offerMap(mode: 'name')), isNull);
      expect(Offer.fromMap('id', _offerMap(kind: 'name')), isNull);
    });
    test('status mapping; unknown status is not open', () {
      expect(Offer.fromMap('id', _offerMap(status: 'claimed'))!.status, OfferStatus.claimed);
      expect(Offer.fromMap('id', _offerMap(status: 'owner_review'))!.status, OfferStatus.ownerReview);
      expect(Offer.fromMap('id', _offerMap(status: 'weird'))!.isOpen, isFalse);
    });
  });

  group('EntryCounter mirrors firestore.rules', () {
    const today = 20387;
    test('first entry ever / new day → 1, 1', () {
      final a = EntryCounter.empty.afterEntry(day: today, requestId: 'r1', n: 1)!;
      expect([a.day, a.dayWrong, a.streak, a.lastN], [today, 1, 1, 1]);
      expect(a.lastRequestId, 'r1');
      const old = EntryCounter(day: today - 1, dayWrong: 5, streak: 3, lastRequestId: 'x', lastN: 1);
      final b = old.afterEntry(day: today, requestId: 'r1', n: 1)!;
      expect([b.dayWrong, b.streak], [1, 1]);
    });
    // Owner 2026-11-01 (§7l): widened from 5 / 3.
    test('same day +1; locked at 10 a day or 6 in a row (= firestore.rules)', () {
      expect([OfferService.maxWrongPerDay, OfferService.maxWrongInARow, OfferService.maxEntriesPerRequest], [10, 6, 3]);
      const c = EntryCounter(day: today, dayWrong: 9, streak: 2, lastRequestId: 'x', lastN: 1);
      final next = c.afterEntry(day: today, requestId: 'r1', n: 3)!;
      expect([next.dayWrong, next.streak, next.lastN], [10, 3, 3]);
      expect(next.afterEntry(day: today, requestId: 'r2', n: 1), isNull);
      const row = EntryCounter(day: today, dayWrong: 6, streak: 6, lastRequestId: 'x', lastN: 1);
      expect(row.afterEntry(day: today, requestId: 'r1', n: 1), isNull);
      const notYet = EntryCounter(day: today, dayWrong: 5, streak: 5, lastRequestId: 'x', lastN: 1);
      expect(notYet.afterEntry(day: today, requestId: 'r1', n: 1), isNotNull);
      // Review 2026-11-01: a 2-character reference entry keeps 5 / 3.
      expect(notYet.afterEntry(day: today, requestId: 'r1', n: 1, reference: true), isNull);
      const row3 = EntryCounter(day: today, dayWrong: 3, streak: 3, lastRequestId: 'x', lastN: 1);
      expect(row3.afterEntry(day: today, requestId: 'r1', n: 1, reference: true), isNull);
      expect(row3.afterEntry(day: today, requestId: 'r1', n: 1), isNotNull);
    });
    test('settledOfferId is carried, as the rules require', () {
      const c = EntryCounter(day: today, dayWrong: 1, streak: 0, lastRequestId: 'x', lastN: 1, settledOfferId: 'o');
      expect(c.afterEntry(day: today, requestId: 'r1', n: 1)!.settledOfferId, 'o');
    });
    test('R8 refund: one dayWrong only for an entry made today; streak 0 only for the latest entry', () {
      const c = EntryCounter(day: today, dayWrong: 3, streak: 2, lastRequestId: 'r1', lastN: 2);
      final latest = c.afterRefund(today: today, entryDay: today, requestId: 'r1', n: 2);
      expect([latest.dayWrong, latest.streak], [2, 0]);
      final older = c.afterRefund(today: today, entryDay: today, requestId: 'r1', n: 1);
      expect([older.dayWrong, older.streak], [2, 2]);
      final yesterday = c.afterRefund(today: today, entryDay: today - 1, requestId: 'r1', n: 2);
      expect([yesterday.dayWrong, yesterday.streak], [3, 0]);
    });
    test('next attempt number: 1, 2, 3, then none (owner 2026-11-01)', () {
      expect(OfferService.nextAttemptNumber({}), 1);
      expect(OfferService.nextAttemptNumber({'attempt1': '1641'}), 2);
      expect(OfferService.nextAttemptNumber({'attempt1': '1641', 'attempt2': '0000'}), 3);
      expect(
        OfferService.nextAttemptNumber({'attempt1': '1641', 'attempt2': '0000', 'attempt3': '1111'}),
        isNull,
      );
    });
    test('UTC day = request.time day in the rules (03:00 Ethiopian time)', () {
      expect(OfferService.utcDay(DateTime.utc(2026, 10, 26, 23, 59, 59)), OfferService.utcDay(DateTime.utc(2026, 10, 26)));
      expect(OfferService.utcDay(DateTime.utc(2026, 10, 27)), OfferService.utcDay(DateTime.utc(2026, 10, 26)) + 1);
    });
  });

  group('card hint (R7)', () {
    final open = Offer.fromMap('a', _offerMap())!;
    final review = Offer.fromMap('b', _offerMap(status: 'owner_review'))!;
    final claimed = Offer.fromMap('c', _offerMap(status: 'claimed'))!;
    test('open → verify; review → owner review (request stops); claimed by others → nothing', () {
      expect(offerHintFor([open], mayOverflow: false, requestOpen: true), OfferCardHint.open);
      expect(offerHintFor([review], mayOverflow: false, requestOpen: true), OfferCardHint.ownerReview);
      expect(offerHintFor([claimed], mayOverflow: false, requestOpen: true), OfferCardHint.none);
      expect(offerHintFor([], mayOverflow: false, requestOpen: true), OfferCardHint.none);
    });
    test('10 results (possible overflow) → call owner; closed request → nothing', () {
      expect(offerHintFor([open], mayOverflow: true, requestOpen: true), OfferCardHint.callOwner);
      expect(offerHintFor([open], mayOverflow: false, requestOpen: false), OfferCardHint.none);
    });
    test('only offers naming this request with its amount and bank', () {
      final other = Offer.fromMap('d', _offerMap(requests: ['r2']))!;
      final amount = Offer.fromMap('e', _offerMap(amount: 60000))!;
      expect(offersForRequest([open, other, amount], _pending()).map((o) => o.id), ['a']);
      expect(offersForRequest([open], _pending(bank: 'cbe')), isEmpty);
    });
  });

  group('card hint fixes (owner phone test 2026-10-28)', () {
    final open = Offer.fromMap('a', _offerMap())!;
    final notMine = Offer.fromMap(
      'b',
      _offerMap(mode: 'one_tap', status: 'owner_review', reviewReason: 'not_mine'),
    )!;
    final equalCode = Offer.fromMap(
      'c',
      _offerMap(status: 'owner_review', reviewReason: 'equal_code'),
    )!;
    test('reviewReason is read', () {
      expect(notMine.reviewReason, Offer.reasonNotMine);
      expect(open.reviewReason, isNull);
    });
    test('own ❌ not mine → no call-owner button: the request keeps waiting', () {
      expect(offerHintFor([notMine], mayOverflow: false, requestOpen: true), OfferCardHint.none);
      // A later real offer for the same request still opens.
      expect(offerHintFor([notMine, open], mayOverflow: false, requestOpen: true), OfferCardHint.open);
    });
    test('other owner-review reasons (or none) still → owner review (fail closed)', () {
      expect(offerHintFor([equalCode], mayOverflow: false, requestOpen: true), OfferCardHint.ownerReview);
      expect(offerHintFor([notMine, equalCode], mayOverflow: false, requestOpen: true), OfferCardHint.ownerReview);
    });
    test('a failed request stops: no timer dialog, no +5, holds no slot (owner 2026-10-29)', () {
      final p = _pending();
      final now = DateTime.utc(2026, 10, 26, 10, 2);
      expect(p.holdsActiveSlotAt(now), isTrue);
      expect(p.markVerificationFailed(now), isTrue);
      expect(p.verificationFailed, isTrue);
      expect(p.verificationFailedAt, now);
      expect(p.canExtend, isFalse);
      expect(p.holdsActiveSlotAt(now), isFalse);
      // Life over later: still no [+5 / cancel] dialog for it.
      expect(p.isLifeOverAt(DateTime.utc(2026, 10, 26, 10, 6)), isFalse);
      // A late server +5 reply never revives it.
      p.applyServerExtensions(1);
      expect(p.extensions, 0);
      // Marked once only.
      expect(p.markVerificationFailed(now.add(const Duration(minutes: 1))), isFalse);
      expect(p.verificationFailedAt, now);
    });
    test('confirmed or cancelled requests never become failed', () {
      final now = DateTime.utc(2026, 10, 26, 10, 2);
      final confirmed = _pending()..status = PendingPaymentStatus.confirmed;
      expect(confirmed.markVerificationFailed(now), isFalse);
      final cancelled = _pending()..cancelByEmployee();
      expect(cancelled.markVerificationFailed(now), isFalse);
    });
    test('owner 2026-10-30: a "cancelling" request stops: no +5, no dialog, holds no slot', () {
      final p = _pending()..cancelPendingOffline = true;
      final now = DateTime.utc(2026, 10, 26, 10, 2);
      expect(p.canExtend, isFalse);
      expect(p.holdsActiveSlotAt(now), isFalse);
      expect(p.isLifeOverAt(DateTime.utc(2026, 10, 26, 10, 6)), isFalse);
      p.applyServerExtensions(1);
      expect(p.extensions, 0);
    });
  });

  group('owner 2026-10-31 (§7k): typed number, chosen payment, no silent claim', () {
    Offer o(String id, {String kind = 'phone', String status = 'open', String mode = 'last_four', int minute = 0}) =>
        Offer.fromMap(id, {
          ..._offerMap(kind: kind, status: status, mode: mode),
          'paidAt': Timestamp.fromMillisecondsSinceEpoch(1793040000000 + minute * 60000),
        })!;

    test('a number already saved on the request is reused (no new try), as the rules pick it', () {
      expect(OfferService.savedEntryNumber(['1641', null], '1641'), 1);
      expect(OfferService.savedEntryNumber(['0000', '1641'], '1641'), 2);
      // Both equal (older app): the rules settle attempt2 → so does the phone.
      expect(OfferService.savedEntryNumber(['1641', '1641'], '1641'), 2);
      expect(OfferService.savedEntryNumber([null, null], '1641'), isNull);
      expect(OfferService.savedEntryNumber(['2222', null], '1641'), isNull);
    });

    test('saved entries are read as typed (normalized by the rules), unused = null', () {
      expect(OfferService.savedAttempts({'attempt1': '1641'}), ['1641', null, null]);
      expect(OfferService.savedAttempts({'attempt1': 5, 'attempt2': '8P'}), [null, '8P', null]);
      expect(OfferService.savedAttempts({}), [null, null, null]);
      expect(OfferService.savedAttempts({'attempt3': '2222'}), [null, null, '2222']);
      expect(OfferService.savedEntryNumber(['0000', '1111', '1641'], '1641'), 3);
    });

    test('the chosen payment is tried first, then the other open ones of the same kind', () {
      final a = o('a'), b = o('b'), c = o('c'), ref = o('r', kind: 'reference');
      final review = o('x', status: 'owner_review'), oneTap = o('t', mode: 'one_tap');
      final open = [a, b, c, ref, review, oneTap];
      expect(OfferService.claimTargets(open, 'b', OfferCodeKind.phone).map((x) => x.id), ['b', 'a', 'c']);
      expect(OfferService.claimTargets(open, null, OfferCodeKind.phone).map((x) => x.id), ['a', 'b', 'c']);
      expect(OfferService.claimTargets(open, 'r', OfferCodeKind.reference).map((x) => x.id), ['r']);
    });

    test('a payment that refused this number is not asked again; a NEW payment is', () {
      final a = o('a'), b = o('b');
      expect(OfferService.claimTargets([a, b], 'a', OfferCodeKind.phone, refused: {'a'}).map((x) => x.id), ['b']);
      // Every open payment refused it → nothing to send (no server call, no try).
      expect(OfferService.claimTargets([a, b], 'a', OfferCodeKind.phone, refused: {'a', 'b'}), isEmpty);
    });

    test('near the UTC day change (03:00) a refusal is not taken as a wrong number', () {
      expect(OfferService.nearUtcDayChange(DateTime.utc(2026, 10, 31, 0, 1)), isTrue);
      expect(OfferService.nearUtcDayChange(DateTime.utc(2026, 10, 30, 23, 59)), isTrue);
      expect(OfferService.nearUtcDayChange(DateTime.utc(2026, 10, 31, 0, 3)), isFalse);
      expect(OfferService.nearUtcDayChange(DateTime.utc(2026, 10, 31, 12)), isFalse);
    });

    test('list numbers follow the order the customers paid in', () {
      final late = o('late', minute: 5), early = o('early', minute: 1);
      expect(numberedOffers([late, early]).map((x) => x.id), ['early', 'late']);
    });

    test('showNames is read; missing → false (no names for a single payment)', () {
      expect(Offer.fromMap('a', {..._offerMap(), 'showNames': true})!.showNames, isTrue);
      expect(Offer.fromMap('a', _offerMap())!.showNames, isFalse);
      expect(Offer.fromMap('a', {..._offerMap(), 'showNames': 'yes'})!.showNames, isFalse);
    });

    test('300 ብር itself needs the code (ONE_TAP only below it, = Kotlin + rules)', () {
      expect(Offer.oneTapBelowAmountMinor, 30000);
      expect(30000 >= Offer.oneTapBelowAmountMinor, isTrue);
      expect(30001 >= Offer.oneTapBelowAmountMinor, isTrue);
      expect(29999 >= Offer.oneTapBelowAmountMinor, isFalse);
    });

    test('✕ pressed: the card stays as "cancelling" — no +5, no dialog, no slot', () {
      final p = _pending()..cancelRequested = true;
      final now = DateTime.utc(2026, 10, 26, 10, 2);
      expect(p.canExtend, isFalse);
      expect(p.holdsActiveSlotAt(now), isFalse);
      expect(p.isLifeOverAt(DateTime.utc(2026, 10, 26, 10, 6)), isFalse);
      expect(p.status, PendingPaymentStatus.waiting); // not cancelled until the server says so
      p.cancelRequested = false; // [መልስ]
      expect(p.canExtend, isTrue);
      expect(p.holdsActiveSlotAt(now), isTrue);
    });

    test('a request the server already confirmed is never shown as cancelled', () {
      final p = _pending()..status = PendingPaymentStatus.confirmed;
      p.cancelByEmployee();
      expect(p.status, PendingPaymentStatus.confirmed);
      expect(PaymentRequestCancelResult.values, contains(PaymentRequestCancelResult.confirmed));
    });
  });

  group('auto pop-up (owner 2026-10-27)', () {
    final open = Offer.fromMap('a', _offerMap())!;
    final review = Offer.fromMap('b', _offerMap(status: 'owner_review'))!;
    final claimed = Offer.fromMap('c', _offerMap(status: 'claimed'))!;
    final oneTap = Offer.fromMap('d', _offerMap(mode: 'one_tap'))!;
    test('a new open offer (LAST_FOUR or ONE_TAP) opens its request once', () {
      final r1 = _pending();
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownKeys: {}), r1);
      expect(autoOpenTarget([r1], [oneTap], mayOverflow: false, shownKeys: {}), r1);
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownKeys: {offerShownKey(open, r1)}), isNull);
    });
    test('owner review, claimed, possible overflow or no open request → never', () {
      final r1 = _pending();
      expect(autoOpenTarget([r1], [review], mayOverflow: false, shownKeys: {}), isNull);
      expect(autoOpenTarget([r1], [claimed], mayOverflow: false, shownKeys: {}), isNull);
      expect(autoOpenTarget([r1], [open], mayOverflow: true, shownKeys: {}), isNull);
      expect(autoOpenTarget(<PendingPayment>[], [open], mayOverflow: false, shownKeys: {}), isNull);
    });
    test('only offers naming the request with its amount and bank; first open request wins', () {
      final r1 = _pending();
      final r2 = _pending(id: 'r2', queue: 2);
      final forR2 = Offer.fromMap('e', _offerMap(requests: ['r2']))!;
      expect(autoOpenTarget([r1], [forR2], mayOverflow: false, shownKeys: {}), isNull);
      expect(autoOpenTarget([r1, r2], [forR2], mayOverflow: false, shownKeys: {}), r2);
      expect(autoOpenTarget([r1, r2], [open, forR2], mayOverflow: false, shownKeys: {}), r1);
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownKeys: {}), r1);
      expect(autoOpenTarget([_pending(bank: 'cbe')], [open], mayOverflow: false, shownKeys: {}), isNull);
    });
  });

  group('dialog first line (owner 2026-10-26)', () {
    test('#1 · 500 ብር · ቴሌብር (ጫማ)', () {
      expect(offerRequestLine(_pending(), true), '#1 · 500 ብር · ቴሌብር (ጫማ)');
    });
    test('no note, cents, multi-line note cut to one line', () {
      expect(offerRequestLine(_pending(note: ''), true), '#1 · 500 ብር · ቴሌብር');
      expect(offerRequestLine(_pending(amountMinor: 1050, note: '', queue: 3), false), '#3 · 10.50 ETB · telebirr');
      expect(offerRequestLine(_pending(note: 'ጫማ\nቀይ'), true), '#1 · 500 ብር · ቴሌብር (ጫማ ቀይ)');
    });
  });

  group('owner 2026-11-01 (§7l): list completeness, live window, time-up card', () {
    final t = DateTime.utc(2026, 11, 1, 10);

    test('10 offers: complete for a request created after the oldest listed one only', () {
      expect(OfferService.listComplete(mayOverflow: false, oldestListed: null, requestCreatedAt: t), isTrue);
      expect(
        OfferService.listComplete(
          mayOverflow: true,
          oldestListed: t.subtract(const Duration(minutes: 3)),
          requestCreatedAt: t,
        ),
        isTrue,
      );
      expect(
        OfferService.listComplete(
          mayOverflow: true,
          oldestListed: t.add(const Duration(minutes: 1)),
          requestCreatedAt: t,
        ),
        isFalse,
      );
      // Unknown oldest → fail closed (call owner).
      expect(OfferService.listComplete(mayOverflow: true, oldestListed: null, requestCreatedAt: t), isFalse);
    });

    test('auto pop-up skips only the request whose list may be cut off', () {
      final a = _pending(id: 'r1'), b = _pending(id: 'r2', queue: 2);
      final offers = [
        Offer.fromMap('x', _offerMap(requests: const ['r1']))!,
        Offer.fromMap('y', _offerMap(requests: const ['r2']))!,
      ];
      expect(
        autoOpenTarget([a, b], offers, mayOverflow: true, shownKeys: {}, listCompleteFor: (p) => p.id == 'r2'),
        b,
      );
      expect(autoOpenTarget([a, b], offers, mayOverflow: true, shownKeys: {}), isNull);
    });

    test('entries/claims are refused after expiry + grace (said so, never "no internet")', () {
      final created = Timestamp.fromDate(t);
      expect(OfferService.requestLiveAt({'createdAt': created}, t.add(const Duration(minutes: 7))), isTrue);
      expect(OfferService.requestLiveAt({'createdAt': created}, t.add(const Duration(minutes: 7, seconds: 1))), isFalse);
      expect(
        OfferService.requestLiveAt({'createdAt': created, 'extensions': 2}, t.add(const Duration(minutes: 16))),
        isTrue,
      );
      expect(OfferService.requestLiveAt({}, t), isTrue); // unknown → the rules decide
    });

    test('[ዝጋ] at the last reminder cancels nothing: no +5, no new reminder, slot held, card 5 min', () {
      final p = _pending();
      final closedAt = p.expiresAt;
      p.timeUpAt = closedAt;
      expect(p.isTimeUp, isTrue);
      expect(p.canExtend, isFalse);
      expect(p.isLifeOverAt(closedAt.add(const Duration(seconds: 5))), isFalse);
      expect(p.holdsActiveSlotAt(closedAt.add(const Duration(minutes: 1))), isTrue); // server grace
      expect(p.status, PendingPaymentStatus.waiting); // not cancelled
      expect(p.timeUpCardUntil(const Duration(minutes: 5)), closedAt.add(const Duration(minutes: 5)));
    });

    test('a failed card says why', () {
      final p = _pending();
      expect(p.markVerificationFailed(t, VerificationFailReason.locked), isTrue);
      expect(p.failReason, VerificationFailReason.locked);
    });

    test('sameCode / createdAt are read from the offer', () {
      final o = Offer.fromMap('a', {
        ..._offerMap(),
        'sameCode': true,
        'createdAt': Timestamp.fromDate(t),
      })!;
      expect(o.sameCode, isTrue);
      expect(o.createdAt!.isAtSameMomentAs(t), isTrue);
      expect(Offer.fromMap('b', _offerMap())!.sameCode, isFalse);
    });
  });

  group('§7n (owner 2026-11-01/11-02): verify window, one card per payment, equal-digit groups, queue order', () {
    // _pending(): created 2026-10-26 10:00 UTC → expires 10:05, + grace 10:07.
    Offer offerAt(String id, DateTime created, {List<String> requests = const ['r1'], String status = 'open',
        bool sameCode = false, String? key, int amount = 50000}) =>
        Offer.fromMap(id, {
          ..._offerMap(requests: requests, status: status, amount: amount),
          'createdAt': Timestamp.fromDate(created),
          if (sameCode) 'sameCode': true,
          if (key != null) 'sameCodeKey': key,
        })!;
    DateTime at(int h, int m) => DateTime.utc(2026, 10, 26, h, m);

    test('a payment arriving at minute 4 can be verified for 10 min (to 10:14), not only to 10:07', () {
      final p = _pending();
      final o = offerAt('a', at(10, 4));
      expect(claimableUntil(o, p).millisecondsSinceEpoch, at(10, 14).millisecondsSinceEpoch);
      expect(offerClaimableAt(o, p, at(10, 13)), isTrue);
      expect(offerClaimableAt(o, p, DateTime.utc(2026, 10, 26, 10, 14, 1)), isFalse);
      // An early payment keeps the request's own (longer) time.
      final early = offerAt('b', at(9, 50));
      expect(claimableUntil(early, p).millisecondsSinceEpoch, at(10, 7).millisecondsSinceEpoch);
    });

    test('a second payment gets its own 10 minutes; the card shows the later end', () {
      final p = _pending();
      final offers = [offerAt('a', at(10, 2)), offerAt('b', at(10, 6))];
      expect(verifyUntil(offers, p, at(10, 8))!.millisecondsSinceEpoch, at(10, 16).millisecondsSinceEpoch);
      expect(verifyUntil(offers, p, at(10, 17)), isNull);
      expect(liveOffersFor(offers, p, at(10, 13)).map((o) => o.id), ['b']);
    });

    test('a taken or reviewed payment does not count as verifiable', () {
      final p = _pending();
      expect(verifyUntil([offerAt('a', at(10, 4), status: 'claimed')], p, at(10, 8)), isNull);
      expect(verifyUntil([offerAt('a', at(10, 4), status: 'owner_review')], p, at(10, 8)), isNull);
    });

    // Owner 2026-11-02 (phone test) replaces D2: cards lit ≤ open payments.
    test('3 equal requests, 1 payment naming all three → ONE card lights (the oldest request)', () {
      final r1 = _pending(id: 'r1', queue: 1), r2 = _pending(id: 'r2', queue: 2), r3 = _pending(id: 'r3', queue: 3);
      final offers = [offerAt('a', at(10, 3), requests: const ['r1', 'r2', 'r3'])];
      expect(assignOffersToRequests([r3, r2, r1], offers, at(10, 4)), {'r1': 'a'});
    });

    test('2 payments → 2 cards, 3 payments → 3 cards, each payment on one card only', () {
      final rs = [for (var i = 1; i <= 3; i++) _pending(id: 'r$i', queue: i)];
      const all = ['r1', 'r2', 'r3'];
      final two = [offerAt('a', at(10, 3), requests: all), offerAt('b', at(10, 3), requests: all)];
      final lit2 = assignOffersToRequests(rs, two, at(10, 4));
      expect(lit2.keys.toSet(), {'r1', 'r2'});
      expect(lit2.values.toSet(), {'a', 'b'});
      final three = [...two, offerAt('c', at(10, 3), requests: all)];
      final lit3 = assignOffersToRequests(rs, three, at(10, 4));
      expect(lit3.length, 3);
      expect(lit3.values.toSet(), {'a', 'b', 'c'});
    });

    test('a request made after the payment is not lit by that old payment', () {
      final r1 = _pending(id: 'r1', queue: 1), r2 = _pending(id: 'r2', queue: 2);
      final offers = [offerAt('a', at(10, 3), requests: const ['r1'])];
      expect(assignOffersToRequests([r1, r2], offers, at(10, 4)), {'r1': 'a'});
      // r1 gone (cancelled / confirmed elsewhere): r2 cannot take a payment that does not name it.
      expect(assignOffersToRequests([r2], offers, at(10, 4)), isEmpty);
    });

    test('an earlier request moves to its other payment so a later one gets a card too', () {
      final r1 = _pending(id: 'r1', queue: 1), r2 = _pending(id: 'r2', queue: 2);
      final offers = [
        offerAt('a', at(10, 3), requests: const ['r1', 'r2']),
        offerAt('b', at(10, 3), requests: const ['r1']),
      ];
      expect(assignOffersToRequests([r1, r2], offers, at(10, 4)), {'r1': 'b', 'r2': 'a'});
    });

    test('taken, reviewed, expired or other-amount payments light nothing', () {
      final r1 = _pending(id: 'r1', queue: 1);
      final other = _pending(id: 'r9', queue: 2, amountMinor: 60000);
      expect(assignOffersToRequests([r1], [offerAt('a', at(10, 3), status: 'claimed')], at(10, 4)), isEmpty);
      expect(assignOffersToRequests([r1], [offerAt('a', at(10, 3), status: 'owner_review')], at(10, 4)), isEmpty);
      expect(assignOffersToRequests([r1], [offerAt('a', at(10, 3))], at(10, 14)), isEmpty); // window over
      expect(
        assignOffersToRequests([other], [offerAt('a', at(10, 3), requests: const ['r9'])], at(10, 4)),
        isEmpty,
      );
    });

    test('queue: open cards newest first, never behind a final card; numbers never change', () {
      PendingPayment card(int n, {bool past = false}) =>
          _pending(id: 'q$n', queue: n)..pastSince = past ? at(10, 1) : null;
      final queue = [card(3), card(2), card(1), card(0, past: true)];
      expect(activeInsertIndex(queue, card(4)), 0); // a new request: always in front
      expect(activeInsertIndex([card(3), card(1), card(0, past: true)], card(2)), 1); // restored #2
      expect(activeInsertIndex([card(0, past: true)], card(5)), 0);
      expect(activeInsertIndex(<PendingPayment>[], card(1)), 0);
      expect(activeInsertIndex([card(2), card(1)], card(0)), 2);
    });

    test('equal-digit warning only for 2+ OPEN payments of one group; a stale single flag warns nobody', () {
      final t = at(10, 3);
      expect(sameCodeGroups([offerAt('a', t, sameCode: true, key: 'k1'), offerAt('b', t)]), isEmpty);
      expect(sameCodeGroups([offerAt('a', t, sameCode: true, key: 'k1'), offerAt('b', t, sameCode: true, key: 'k2')]), isEmpty);
      expect(
        sameCodeGroups([
          offerAt('a', t, sameCode: true, key: 'k1'),
          offerAt('b', t),
          offerAt('c', t, sameCode: true, key: 'k1'),
        ]),
        [
          [1, 3],
        ],
      );
      expect(
        sameCodeGroups([offerAt('a', t, sameCode: true, key: 'k1'), offerAt('c', t, sameCode: true, key: 'k1', status: 'claimed')]),
        isEmpty,
      );
    });

    test('final cards: confirmed stays 10 min, failed / time over 15 min; none holds a slot', () {
      final c = _pending()..status = PendingPaymentStatus.confirmed;
      expect(c.pastStay, const Duration(minutes: 10));
      expect(c.holdsActiveSlotAt(at(10, 1)), isFalse);
      final e = _pending()..status = PendingPaymentStatus.expired;
      expect(e.pastStay, const Duration(minutes: 15));
      expect(e.holdsActiveSlotAt(at(10, 1)), isFalse);
      final f = _pending();
      f.markVerificationFailed(at(10, 1));
      expect(f.pastStay, const Duration(minutes: 15));
      expect(f.holdsActiveSlotAt(at(10, 1)), isFalse);
    });

    test('offer verify end: published + 10 min (paidAt if unknown); service check matches', () {
      final o = offerAt('a', at(10, 4));
      expect(o.verifyEndsAt!.millisecondsSinceEpoch, at(10, 14).millisecondsSinceEpoch);
      expect(OfferService.offerVerifiableAt(o, at(10, 14)), isTrue);
      expect(OfferService.offerVerifiableAt(o, DateTime.utc(2026, 10, 26, 10, 14, 1)), isFalse);
      expect(OfferService.offerVerifiableAt(null, at(10, 5)), isFalse);
      expect(Offer.verifyWindow, const Duration(minutes: 10));
    });
  });

  group('part 2 (owner 2026-11-03)', () {
    test('O91: a payment shown for #1 still pops up once for #2 it was added to', () {
      final r1 = _pending(id: 'r1'), r2 = _pending(id: 'r2', queue: 2);
      final b = Offer.fromMap('b', _offerMap(requests: const ['r1', 'r2']))!;
      expect(autoOpenTarget([r2], [b], mayOverflow: false, shownKeys: {offerShownKey(b, r1)}), r2);
      expect(autoOpenTarget([r2], [b], mayOverflow: false, shownKeys: {offerShownKey(b, r2)}), isNull);
      expect(offerShownKey(b, r1), isNot(offerShownKey(b, r2)));
    });

    test('O85: the receipt is read only in the shape the rules allow', () {
      final full = OfferReceipt.fromMap({
        'refTail': 'UW8P',
        'reference': 'DJD3R1UW8P',
        'payerName': ' ZERIHUN WALELGN ',
        'payerAccount': '2519****7951',
      })!;
      expect(full.reference, 'DJD3R1UW8P');
      expect(full.payerName, 'ZERIHUN WALELGN');
      expect(full.payerAccount, '2519****7951');
      final old = OfferReceipt.fromMap({'refTail': 'UW8P'})!; // older owner app
      expect([old.reference, old.payerName, old.payerAccount], [null, null, null]);
      expect(OfferReceipt.fromMap({'refTail': 'uw8p'}), isNull);
      expect(OfferReceipt.fromMap(null), isNull);
      final bad = OfferReceipt.fromMap({'refTail': 'UW8P', 'payerAccount': '0911227951', 'reference': 'A-B'})!;
      expect([bad.payerAccount, bad.reference], [null, null]); // unmasked / odd → never shown
    });

    test('issue 3: a slot this phone believes taken is tried last; unknown keeps 1, 2, 3', () {
      expect(PaymentRequestService.slotOrderForTest('shop', 'u', {}), [1, 2, 3]);
      PaymentRequestService.rememberSlotForTest('shop', 'u', 'reqA', 'u_1');
      PaymentRequestService.rememberSlotForTest('shop', 'u', 'reqB', 'u_2');
      expect(PaymentRequestService.slotOrderForTest('shop', 'u', {'reqA'}), [2, 3, 1]);
      expect(PaymentRequestService.slotOrderForTest('shop', 'u', {'reqA', 'reqB'}), [3, 1, 2]);
      expect(PaymentRequestService.slotOrderForTest('other', 'u', {'reqA'}), [1, 2, 3]); // other shop
      PaymentRequestService.rememberSlotForTest('shop', 'u', 'reqC', 'x_3'); // not his slot: ignored
      expect(PaymentRequestService.slotOrderForTest('shop', 'u', {'reqC'}), [1, 2, 3]);
    });
  });
}
