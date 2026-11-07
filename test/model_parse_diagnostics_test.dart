import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/models/claim.dart';
import 'package:paybirr/models/payment_event.dart';
import 'package:paybirr/models/payment_request.dart';

// O45: debug-only, reason-code-only parse diagnostics. Return values unchanged.
void main() {
  late DebugPrintCallback originalDebugPrint;
  late List<String> logs;

  setUp(() {
    originalDebugPrint = debugPrint;
    logs = <String>[];
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
  });

  tearDown(() {
    debugPrint = originalDebugPrint;
  });

  const secrets = <String>[
    'Abebe Kebede',
    '0911223344',
    'REF_SECRET_123',
    'BIZ_SECRET_456',
    'EMP_SECRET_789',
    'OWN_SECRET_000',
    '7777',
    '1700000000000',
  ];

  void expectOnlyCode(String line) {
    expect(logs, <String>[line]);
    for (final s in secrets) {
      expect(logs.single.contains(s), isFalse, reason: 'log leaked data');
    }
  }

  Map<String, dynamic> eventData() => <String, dynamic>{
        'eventId': 'REF_SECRET_123',
        'referenceId': 'REF_SECRET_123',
        'businessId': 'BIZ_SECRET_456',
        'provider': 'telebirr',
        'senderName': 'Abebe Kebede',
        'senderAccount': '0911****44',
        'amountMinor': 7777,
        'createdAt': 1700000000000,
      };

  Map<String, dynamic> requestData() => <String, dynamic>{
        'requestId': 'REF_SECRET_123',
        'businessId': 'BIZ_SECRET_456',
        'employeeId': 'EMP_SECRET_789',
        'ownerId': 'OWN_SECRET_000',
        'amountMinor': 7777,
        'senderName': 'Abebe Kebede',
        'note': '0911223344',
        'createdAt': 1700000000000,
      };

  Map<String, dynamic> claimData() => <String, dynamic>{
        'claimId': 'CLAIM_REF_SECRET_123',
        'businessId': 'BIZ_SECRET_456',
        'requestId': 'REF_SECRET_123',
        'eventId': 'REF_SECRET_123',
        'employeeId': 'EMP_SECRET_789',
        'ownerId': 'OWN_SECRET_000',
        'amountMinor': 7777,
        'confidence': 0.9,
        'createdAt': 1700000000000,
      };

  group('PaymentEvent diagnostics', () {
    test('valid data parses unchanged and logs nothing', () {
      final e = PaymentEvent.fromFirestoreMap('REF_SECRET_123', eventData());
      expect(e, isNotNull);
      expect(e!.eventId, 'REF_SECRET_123');
      expect(e.amountMinor, 7777);
      expect(e.provider, 'telebirr');
      expect(e.senderName, 'Abebe Kebede');
      expect(e.senderAccountMasked, '0911****44');
      expect(e.syncStatus, 'synced');
      expect(logs, isEmpty);
    });

    test('null data is normal: null, no log', () {
      expect(PaymentEvent.fromFirestoreMap('x', null), isNull);
      expect(logs, isEmpty);
    });

    test('non-int amount -> invalid_amount_type', () {
      final d = eventData()..['amountMinor'] = 77.77;
      expect(PaymentEvent.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentEvent] rejected: invalid_amount_type');
    });

    test('doc id differs from event id -> event_id_mismatch', () {
      expect(PaymentEvent.fromFirestoreMap('OTHER', eventData()), isNull);
      expectOnlyCode('[PaymentEvent] rejected: event_id_mismatch');
    });

    test('missing createdAt -> missing_created_at', () {
      final d = eventData()..remove('createdAt');
      expect(PaymentEvent.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentEvent] rejected: missing_created_at');
    });

    test('isValid failure -> invalid_model', () {
      final d = eventData()..['amountMinor'] = 999;
      expect(PaymentEvent.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentEvent] rejected: invalid_model');
    });

    test('thrown parse error -> parse_exception without exception text', () {
      final d = eventData()..['senderName'] = 12345;
      expect(PaymentEvent.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentEvent] rejected: parse_exception');
    });
  });

  group('PaymentRequest diagnostics', () {
    test('valid data parses unchanged and logs nothing', () {
      final r =
          PaymentRequest.fromFirestoreMap('REF_SECRET_123', requestData());
      expect(r, isNotNull);
      expect(r!.requestId, 'REF_SECRET_123');
      expect(r.amountMinor, 7777);
      expect(r.status, PaymentRequestStatus.expired);
      expect(r.extensions, 0);
      expect(logs, isEmpty);
    });

    test('null data is normal: null, no log', () {
      expect(PaymentRequest.fromFirestoreMap('x', null), isNull);
      expect(logs, isEmpty);
    });

    test('non-int amount -> invalid_amount_type', () {
      final d = requestData()..['amountMinor'] = '7777';
      expect(PaymentRequest.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentRequest] rejected: invalid_amount_type');
    });

    test('missing createdAt -> missing_created_at', () {
      final d = requestData()..remove('createdAt');
      expect(PaymentRequest.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentRequest] rejected: missing_created_at');
    });

    test('isValid failure -> invalid_model', () {
      final d = requestData()..['employeeId'] = '';
      expect(PaymentRequest.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentRequest] rejected: invalid_model');
    });

    test('thrown parse error -> parse_exception without exception text', () {
      final d = requestData()..['senderName'] = 12345;
      expect(PaymentRequest.fromFirestoreMap('REF_SECRET_123', d), isNull);
      expectOnlyCode('[PaymentRequest] rejected: parse_exception');
    });
  });

  group('Claim diagnostics', () {
    test('valid data parses unchanged and logs nothing', () {
      final c = Claim.fromFirestoreMap('CLAIM_REF_SECRET_123', claimData());
      expect(c, isNotNull);
      expect(c!.claimId, 'CLAIM_REF_SECRET_123');
      expect(c.amountMinor, 7777);
      expect(c.confidence, 0.9);
      expect(c.status, ClaimStatus.rejected);
      expect(logs, isEmpty);
    });

    test('null data is normal: null, no log', () {
      expect(Claim.fromFirestoreMap('x', null), isNull);
      expect(logs, isEmpty);
    });

    test('non-int amount -> invalid_amount_type', () {
      final d = claimData()..['amountMinor'] = 77.77;
      expect(Claim.fromFirestoreMap('CLAIM_REF_SECRET_123', d), isNull);
      expectOnlyCode('[Claim] rejected: invalid_amount_type');
    });

    test('missing createdAt -> missing_created_at', () {
      final d = claimData()..remove('createdAt');
      expect(Claim.fromFirestoreMap('CLAIM_REF_SECRET_123', d), isNull);
      expectOnlyCode('[Claim] rejected: missing_created_at');
    });

    test('isValid failure -> invalid_model', () {
      final d = claimData()..['confidence'] = 2.0;
      expect(Claim.fromFirestoreMap('CLAIM_REF_SECRET_123', d), isNull);
      expectOnlyCode('[Claim] rejected: invalid_model');
    });

    test('thrown parse error -> parse_exception without exception text', () {
      final d = claimData()..['businessId'] = 12345;
      expect(Claim.fromFirestoreMap('CLAIM_REF_SECRET_123', d), isNull);
      expectOnlyCode('[Claim] rejected: parse_exception');
    });
  });

  // Static text check only; it does not prove release-build behavior.
  test('every debugPrint in the three models is inside a kDebugMode guard', () {
    for (final path in const [
      'lib/models/payment_event.dart',
      'lib/models/payment_request.dart',
      'lib/models/claim.dart',
    ]) {
      final lines = File(path).readAsLinesSync();
      var calls = 0;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('debugPrint(')) continue;
        calls++;
        expect(lines[i].contains('if (kDebugMode) debugPrint('), isTrue,
            reason: '$path:${i + 1} debugPrint is not kDebugMode-guarded');
      }
      expect(calls, 1, reason: '$path should have a single guarded call site');
    }
  });
}
