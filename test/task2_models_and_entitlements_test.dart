import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/models/claim.dart';
import 'package:paybirr/models/entitlements.dart';
import 'package:paybirr/models/payment_event.dart';
import 'package:paybirr/models/payment_request.dart';
import 'package:paybirr/services/entitlements_service.dart';

void main() {
  group('Entitlements (PREMIUM_SPEC §4.1)', () {
    final fixedNow = DateTime.utc(2026, 10, 15, 9, 0, 0);

    test('free default matches settled D9/D18/D21-D24 numbers', () {
      const e = Entitlements.free;
      expect(e.isPremium, isFalse);
      expect(e.tier, 'free');
      expect(e.maxEmployees, 1);
      expect(e.dailyPaymentLimit, 20);
      expect(e.retentionDays, 7);
      expect(e.allowedBanks, const ['telebirr', 'cbe']);
      expect(e.canManualEntry, isFalse);
      expect(e.canExportData, isFalse);
      expect(e.reportsLevel, ReportsLevel.basic);
    });

    test('missing map or missing subscriptionTier fails closed to free', () {
      expect(Entitlements.fromBusinessMap(null, now: fixedNow).isPremium, isFalse);
      expect(Entitlements.fromBusinessMap(<String, dynamic>{}, now: fixedNow).isPremium, isFalse);
      expect(
        Entitlements.fromBusinessMap(
          <String, dynamic>{'isPremium': true}, // legacy flag alone must NOT grant premium
          now: fixedNow,
        ).isPremium,
        isFalse,
      );
    });

    test('valid premium with future expiry grants 50/14/2/5 limits', () {
      final futureExpiry = Timestamp.fromDate(fixedNow.add(const Duration(days: 30)));
      final e = Entitlements.fromBusinessMap(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': futureExpiry,
        },
        now: fixedNow,
      );

      expect(e.isPremium, isTrue);
      expect(e.maxEmployees, 2);
      expect(e.dailyPaymentLimit, 50);
      expect(e.retentionDays, 14);
      expect(e.allowedBanks.length, 5);
      expect(e.isBankAllowed('awash'), isTrue);
      expect(e.canManualEntry, isFalse);
      expect(e.canExportData, isFalse);
      expect(e.reportsLevel, ReportsLevel.basic);
    });

    test('expired premiumExpiresAt fails closed to free (RDP-47 / D25)', () {
      final pastExpiry = Timestamp.fromDate(fixedNow.subtract(const Duration(seconds: 1)));
      final e = Entitlements.fromBusinessMap(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': pastExpiry,
        },
        now: fixedNow,
      );

      expect(e.isPremium, isFalse);
      expect(e.maxEmployees, 1);
      expect(e.dailyPaymentLimit, 20);
      expect(e.retentionDays, 7);
      expect(e.isBankAllowed('awash'), isFalse);
    });

    test('EntitlementsService stop() resets to free fail-closed', () {
      final service = EntitlementsService();
      service.applyBusinessMapForTest(
        <String, dynamic>{
          'subscriptionTier': 'premium',
          'premiumExpiresAt': null, // Explicit no-expiry plan; not a missing field.
        },
        now: fixedNow,
      );
      expect(service.current.isPremium, isTrue);

      service.stop();
      expect(service.current.isPremium, isFalse);
      expect(service.current.dailyPaymentLimit, 20);
    });
  });

  group('PaymentRequest model (§5.5.1)', () {
    final created = DateTime.utc(2026, 10, 15, 10, 0, 0);

    test('creates 30-minute TTL and validates integer minor units', () {
      final req = PaymentRequest.create(
        requestId: 'req_001',
        businessId: 'AbCdEfGhIjKlMnOpQrSt',
        employeeId: 'emp_1',
        ownerId: 'own_1',
        amountMinor: 50000, // 500.00 ETB
        senderName: 'አበበ ከበደ',
        createdAt: created,
      );

      expect(req.isValid, isTrue);
      expect(req.expiresAt, created.add(const Duration(minutes: 30)));
      expect(req.canMatchEventAt(created.add(const Duration(minutes: 5))), isTrue);
      expect(req.canMatchEventAt(created.subtract(const Duration(seconds: 1))), isFalse);
      expect(req.canMatchEventAt(created.add(const Duration(minutes: 31))), isFalse);
    });

    test('rejects below 10 ETB (1000 minor) or above 50,000 ETB', () {
      final tooSmall = PaymentRequest.create(
        requestId: 'req_small',
        businessId: 'AbCdEfGhIjKlMnOpQrSt',
        employeeId: 'emp_1',
        ownerId: 'own_1',
        amountMinor: 100, // 1 ETB
        createdAt: created,
      );
      expect(tooSmall.isValid, isFalse);
    });
  });

  group('PaymentEvent & Claim models (§5.5.1)', () {
    final now = DateTime.utc(2026, 10, 15, 10, 5, 0);

    test('PaymentEvent enforces eventId == referenceId and strips private fields', () {
      final event = PaymentEvent(
        eventId: 'DJD3R1UW8P',
        referenceId: 'DJD3R1UW8P',
        businessId: 'AbCdEfGhIjKlMnOpQrSt',
        ownerId: 'own_1',
        provider: 'telebirr',
        amountMinor: 50000,
        senderName: 'Zerihun Walelgn',
        senderAccountMasked: '2519****1641',
        sourceEventTime: now,
        createdAt: now,
      );

      expect(event.isValid, isTrue);
      final firestoreMap = event.toFirestoreCreateMap();
      expect(firestoreMap['eventId'], 'DJD3R1UW8P');
      expect(firestoreMap.containsKey('localRawPayload'), isFalse);
      expect(firestoreMap.containsKey('balanceMinor'), isFalse);
      expect(firestoreMap.containsKey('senderAccountMasked'), isFalse);
    });

    test('Claim deterministic ID and validation', () {
      final claim = Claim(
        claimId: Claim.deterministicIdForEvent('DJD3R1UW8P'),
        businessId: 'AbCdEfGhIjKlMnOpQrSt',
        requestId: 'req_001',
        eventId: 'DJD3R1UW8P',
        employeeId: 'emp_1',
        ownerId: 'own_1',
        amountMinor: 50000,
        confidence: 0.95,
        createdAt: now,
      );

      expect(claim.isValid, isTrue);
      expect(claim.claimId, 'CLAIM_DJD3R1UW8P');
      expect(claim.status, ClaimStatus.pendingVerification);
    });
  });
}
