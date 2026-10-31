// Task 6 part B2-2: offer model, code normalization (same vectors as
// PaymentMatcherTest.kt), entry counter mirror of firestore.rules, card hint
// and the dialog's first line. Pure logic only — no Firebase instance.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart';
import 'package:paybirr/employee_screens/employee_main_screen/pending_payment.dart';
import 'package:paybirr/models/offer.dart';
import 'package:paybirr/services/offer_service.dart';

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
    test('same day +1; locked at 5 a day or 3 in a row', () {
      const c = EntryCounter(day: today, dayWrong: 4, streak: 2, lastRequestId: 'x', lastN: 1);
      final next = c.afterEntry(day: today, requestId: 'r1', n: 2)!;
      expect([next.dayWrong, next.streak, next.lastN], [5, 3, 2]);
      expect(next.afterEntry(day: today, requestId: 'r2', n: 1), isNull);
      const row = EntryCounter(day: today, dayWrong: 3, streak: 3, lastRequestId: 'x', lastN: 1);
      expect(row.afterEntry(day: today, requestId: 'r1', n: 1), isNull);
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
    test('next attempt number: 1, 2, then none', () {
      expect(OfferService.nextAttemptNumber({}), 1);
      expect(OfferService.nextAttemptNumber({'attempt1': '1641'}), 2);
      expect(OfferService.nextAttemptNumber({'attempt1': '1641', 'attempt2': '0000'}), isNull);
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
    test('owner 2026-10-30: an offer already tried gets only the new entry; a new offer gets both', () {
      expect(OfferService.claimOrderFor('x', 2, {'x'}), [2]);
      expect(OfferService.claimOrderFor('y', 2, {'x'}), [2, 1]);
      expect(OfferService.claimOrderFor('x', 1, {'x'}), [1]);
      expect(OfferService.claimOrderFor('x', 0, {'x'}), [2, 1]); // unknown → both
      expect(OfferService.claimOrderFor('x', 2, const {}), [2, 1]);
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
    test('claim order: the entry just written first, the other as fallback', () {
      expect(OfferService.claimOrder(1), [1, 2]);
      expect(OfferService.claimOrder(2), [2, 1]);
      expect(OfferService.claimOrder(0), [2, 1]);
    });
  });

  group('auto pop-up (owner 2026-10-27)', () {
    final open = Offer.fromMap('a', _offerMap())!;
    final review = Offer.fromMap('b', _offerMap(status: 'owner_review'))!;
    final claimed = Offer.fromMap('c', _offerMap(status: 'claimed'))!;
    final oneTap = Offer.fromMap('d', _offerMap(mode: 'one_tap'))!;
    test('a new open offer (LAST_FOUR or ONE_TAP) opens its request once', () {
      final r1 = _pending();
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownOfferIds: {}), r1);
      expect(autoOpenTarget([r1], [oneTap], mayOverflow: false, shownOfferIds: {}), r1);
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownOfferIds: {'a'}), isNull);
    });
    test('owner review, claimed, possible overflow or no open request → never', () {
      final r1 = _pending();
      expect(autoOpenTarget([r1], [review], mayOverflow: false, shownOfferIds: {}), isNull);
      expect(autoOpenTarget([r1], [claimed], mayOverflow: false, shownOfferIds: {}), isNull);
      expect(autoOpenTarget([r1], [open], mayOverflow: true, shownOfferIds: {}), isNull);
      expect(autoOpenTarget(<PendingPayment>[], [open], mayOverflow: false, shownOfferIds: {}), isNull);
    });
    test('only offers naming the request with its amount and bank; first open request wins', () {
      final r1 = _pending();
      final r2 = _pending(id: 'r2', queue: 2);
      final forR2 = Offer.fromMap('e', _offerMap(requests: ['r2']))!;
      expect(autoOpenTarget([r1], [forR2], mayOverflow: false, shownOfferIds: {}), isNull);
      expect(autoOpenTarget([r1, r2], [forR2], mayOverflow: false, shownOfferIds: {}), r2);
      expect(autoOpenTarget([r1, r2], [open, forR2], mayOverflow: false, shownOfferIds: {}), r1);
      expect(autoOpenTarget([r1], [open], mayOverflow: false, shownOfferIds: {}), r1);
      expect(autoOpenTarget([_pending(bank: 'cbe')], [open], mayOverflow: false, shownOfferIds: {}), isNull);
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
}
