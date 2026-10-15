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

    test('PendingPayment stores integer amountMinor and defaults to 30-min TTL', () {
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
      expect(p.expiresAt, created.add(const Duration(minutes: 30)));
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
}
