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
    test('open → verify; review → call owner; claimed by others → nothing', () {
      expect(offerHintFor([open], mayOverflow: false, requestOpen: true), OfferCardHint.open);
      expect(offerHintFor([review], mayOverflow: false, requestOpen: true), OfferCardHint.callOwner);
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
