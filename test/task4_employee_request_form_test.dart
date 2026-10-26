import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/pending_payment.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/models/payment_request.dart';
import 'package:paybirr/services/entitlements_service.dart';
import 'package:paybirr/services/input_validator.dart';

void main() {
  group('Employee limit (P7/P8) & Entitlements integration', () {
    final fixedNow = DateTime.utc(2026, 10, 15, 10, 0, 0);

    test('Free tier maxEmployees is 1 and dailyPaymentLimit is 20', () {
      final service = EntitlementsService();
      service.stop();
      expect(service.current.maxEmployees, 1);
      expect(service.current.dailyPaymentLimit, 20);
      expect(service.current.isPremium, isFalse);
    });

    test('Premium tier maxEmployees is 2 and dailyPaymentLimit is 50', () {
      final service = EntitlementsService();
      service.applyBusinessMapForTest(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': Timestamp.fromDate(
            fixedNow.add(const Duration(days: 30)),
          ),
        },
        now: fixedNow,
      );
      expect(service.current.maxEmployees, 2);
      expect(service.current.dailyPaymentLimit, 50);
      expect(service.current.isPremium, isTrue);
      service.stop();
    });

    test('Expired premium downgrades maxEmployees to 1 and dailyLimit to 20', () {
      final service = EntitlementsService();
      service.applyBusinessMapForTest(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': Timestamp.fromDate(
            fixedNow.subtract(const Duration(minutes: 1)),
          ),
        },
        now: fixedNow,
      );
      expect(service.current.maxEmployees, 1);
      expect(service.current.dailyPaymentLimit, 20);
      expect(service.current.isPremium, isFalse);
    });
  });

  group('Task 4 — Employee Payment Request Form rules (§5.5.2)', () {
    final created = DateTime.utc(2026, 10, 15, 10, 0, 0);

    test('PendingPayment stores integer amountMinor and defaults to 5-min life', () {
      final p = PendingPayment(
        id: 'req_1',
        amountMinor: 25050, // 250.50 ETB
        note: InputValidator.sanitizeText('<script>bad</script>አበበ ጫማ'),
        queueNumber: 1,
        createdAt: created,
        cashierId: 'emp_uid_1',
        cashierName: 'ሰራተኛ 1',
      );

      expect(p.amountMinor, 25050);
      expect(p.amount, 250.50);
      expect(p.expiresAt, created.add(const Duration(minutes: 5)));
      expect(p.note.contains('<script>'), isFalse);
      expect(p.note.contains('አበበ ጫማ'), isTrue);
    });

    test('Amount bounds enforce 10 ETB (1000 minor) to 50,000 ETB (5,000,000 minor)', () {
      expect(900 < PaymentRequest.minAmountMinor, isTrue); // 9 ETB rejected
      expect(1000 >= PaymentRequest.minAmountMinor, isTrue); // 10 ETB accepted
      expect(5000000 <= PaymentRequest.maxAmountMinor, isTrue); // 50,000 ETB accepted
      expect(5000100 > PaymentRequest.maxAmountMinor, isTrue); // 50,001 ETB rejected
    });

    test('Concurrent active request cap is 3 per employee in both tiers', () {
      expect(Entitlements.maxConcurrentActiveRequestsPerEmployee, 3);
    });
  });

  group(
    'Task 6 §3m — 5-minute life, server-counted +5 (max 2), +5/Cancel only (owner 2026-10-25)',
    () {
      final created = DateTime.utc(2026, 10, 16, 9, 0, 0);

      PendingPayment newRequest({int extensions = 0}) => PendingPayment(
        id: 'req_wait',
        amountMinor: 50000, // 500 ETB
        note: '',
        queueNumber: 1,
        createdAt: created,
        extensions: extensions,
        cashierId: 'emp_uid_1',
        cashierName: 'ሰራተኛ 1',
      );

      test('One clock: life is 5 min, +5 per server extension, cap 15', () {
        expect(newRequest().remainingAt(created), const Duration(minutes: 5));
        expect(
          newRequest(extensions: 1).expiresAt,
          created.add(const Duration(minutes: 10)),
        );
        expect(
          newRequest(extensions: 2).expiresAt,
          created.add(const Duration(minutes: 15)),
        );
        expect(
          newRequest(extensions: 7).expiresAt,
          created.add(const Duration(minutes: 15)),
        );
        expect(
          PaymentRequest.expiryFor(created, 2),
          created.add(const Duration(minutes: 15)),
        );
      });

      test('Life over → dialog moment; +5 applies only the server count', () {
        final p = newRequest();
        final atFive = created.add(const Duration(minutes: 5));
        expect(p.isLifeOverAt(atFive), isTrue);
        p.status = PendingPaymentStatus.awaitingDecision;
        expect(p.canExtend, isTrue);
        p.applyServerExtensions(1);
        expect(p.status, PendingPaymentStatus.waiting);
        expect(p.isLifeOverAt(atFive), isFalse);
        expect(p.remainingAt(atFive), const Duration(minutes: 5));
        p.applyServerExtensions(2);
        expect(p.canExtend, isFalse);
      });

      test('No answer: slot held only until expiry + 2 min grace', () {
        final p = newRequest();
        p.status = PendingPaymentStatus.awaitingDecision;
        expect(
          p.holdsActiveSlotAt(created.add(const Duration(minutes: 7))),
          isTrue,
        );
        expect(
          p.holdsActiveSlotAt(
            created.add(const Duration(minutes: 7, seconds: 1)),
          ),
          isFalse,
        );
        expect(
          p.isExpiredAt(created.add(const Duration(minutes: 7, seconds: 1))),
          isTrue,
        );
      });

      test('A +5 the server accepted wins over a local expiry; cancel stays', () {
        final p = newRequest();
        p.status = PendingPaymentStatus.expired;
        p.applyServerExtensions(1);
        expect(p.status, PendingPaymentStatus.waiting);
        expect(p.expiresAt, created.add(const Duration(minutes: 10)));
        final c = newRequest();
        c.cancelByEmployee();
        c.applyServerExtensions(1);
        expect(c.status, PendingPaymentStatus.cancelled);
        expect(c.extensions, 0);
      });

      test('Reopen during the 2-min grace still shows the request', () {
        final r = PaymentRequest.create(
          requestId: 'req_grace',
          businessId: 'shop',
          employeeId: 'emp_1',
          ownerId: 'own_1',
          amountMinor: 1500,
          createdAt: created,
        );
        final atGrace = created.add(const Duration(minutes: 6));
        expect(r.isActiveAt(atGrace), isFalse); // not matchable any more
        expect(r.isHeldAt(atGrace), isTrue); // but +5/cancel still possible
        expect(
          r.isHeldAt(created.add(const Duration(minutes: 7, seconds: 1))),
          isFalse,
        );
      });

      test('Cancelled request never comes back and frees its slot', () {
        final p = newRequest();
        p.status = PendingPaymentStatus.awaitingDecision;
        p.cancelByEmployee();
        expect(p.status, PendingPaymentStatus.cancelled);
        expect(p.canExtend, isFalse);
        expect(
          p.isLifeOverAt(created.add(const Duration(minutes: 6))),
          isFalse,
        );
        expect(p.holdsActiveSlotAt(created), isFalse);
        expect(p.status, PendingPaymentStatus.cancelled);
      });
    },
  );
}
