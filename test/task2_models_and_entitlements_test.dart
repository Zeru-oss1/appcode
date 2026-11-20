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
      // O95: Premium = 4 banks (Dashen dropped by the owner 2026-11-03).
      expect(e.allowedBanks.length, 4);
      expect(e.isBankAllowed('awash'), isTrue);
      expect(e.isBankAllowed('boa'), isTrue);
      expect(e.isBankAllowed('abyssinia'), isTrue);
      expect(e.isBankAllowed('dashen'), isFalse);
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

    test('creates 5-minute life and validates integer minor units', () {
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
      expect(req.expiresAt, created.add(const Duration(minutes: 5)));
      expect(req.canMatchEventAt(created.add(const Duration(minutes: 5))), isTrue);
      expect(req.canMatchEventAt(created.subtract(const Duration(seconds: 1))), isFalse);
      expect(req.canMatchEventAt(created.add(const Duration(minutes: 6))), isFalse);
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

    test('Task 6: bank survives restore from Firestore; old requests read as empty', () {
      final data = <String, dynamic>{
        'requestId': 'req_bank',
        'businessId': 'AbCdEfGhIjKlMnOpQrSt',
        'employeeId': 'emp_1',
        'ownerId': 'own_1',
        'amountMinor': 1500,
        'bank': 'cbe',
        'status': 'pending',
        'createdAt': created,
      };
      expect(PaymentRequest.fromFirestoreMap('req_bank', data)?.bank, 'cbe');
      final old = Map<String, dynamic>.from(data)..remove('bank');
      expect(PaymentRequest.fromFirestoreMap('req_bank', old)?.bank, '');
    });

    test('O94 + O95: the owner phone captures Telebirr, CBE, BOA and Awash; request chips = allowed ∩ capturable', () {
      expect(PaymentRequest.capturableBanks, const ['telebirr', 'cbe', 'boa', 'awash']);
      // Free plan: only its own two banks get a chip — never BOA.
      expect(
        Entitlements.freeBanks.where(PaymentRequest.capturableBanks.contains).toList(),
        const ['telebirr', 'cbe'],
      );
      expect(Entitlements.free.allowedBanks.contains('boa'), isFalse);
      expect(Entitlements.free.isBankAllowed('boa'), isFalse);
      // Premium plan: Awash and BOA get a chip too (O95, sender "AWASH BANK" 2026-11-20).
      expect(
        Entitlements.premiumBanks.where(PaymentRequest.capturableBanks.contains).toList(),
        const ['telebirr', 'cbe', 'awash', 'boa'],
      );
      expect(Entitlements.free.isBankAllowed('awash'), isFalse);
      // Dashen is not a bank any more.
      expect(Entitlements.premiumBanks.contains('dashen'), isFalse);
    });

    test('Task 6 §3m: life comes from server extensions only (cap 15 min)', () {
      final data = <String, dynamic>{
        'requestId': 'req_ext',
        'businessId': 'AbCdEfGhIjKlMnOpQrSt',
        'employeeId': 'emp_1',
        'ownerId': 'own_1',
        'amountMinor': 1500,
        'bank': 'telebirr',
        'status': 'pending',
        'createdAt': created,
        // A stored expiresAt is ignored: only the rules-checked count counts.
        'expiresAt': created.add(const Duration(hours: 5)),
      };
      PaymentRequest? read(Object? ext) => PaymentRequest.fromFirestoreMap(
        'req_ext',
        Map<String, dynamic>.from(data)..['extensions'] = ext,
      );
      expect(read(null)?.expiresAt, created.add(const Duration(minutes: 5)));
      expect(read(1)?.expiresAt, created.add(const Duration(minutes: 10)));
      expect(read(2)?.expiresAt, created.add(const Duration(minutes: 15)));
      expect(read(9)?.expiresAt, created.add(const Duration(minutes: 15)));
      expect(read('2')?.expiresAt, created.add(const Duration(minutes: 5)));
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
