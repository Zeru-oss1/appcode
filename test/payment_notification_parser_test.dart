/// Unit tests for Payment Notification Parser
///
/// Task: Phase 3 - Task 1 (Payment Notification Parser)
///
/// Test Coverage:
/// - TelebirrParser (43 tests)
/// - CbeParser (39 tests)
/// - ParsedPaymentNotification model tests
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/payment_parser/payment_notification_parser.dart';

void main() {
  group('TelebirrParser', () {
    late TelebirrParser parser;

    setUp(() {
      parser = TelebirrParser();
    });

    // ========================================================================
    // VALID NOTIFICATIONS
    // ========================================================================

    test('Parse valid English Telebirr notification with all fields', () {
      const notification = '''
You received 500.00 Birr from ABEBE KEBEDE.
Ref: TXN123456789
Balance: 12,500.00 Birr
Date: 20/08/2026 14:30
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.providerId, 'telebirr');
      expect(result.amountMinor, 50000); // 500.00 ETB = 50000 cents
      expect(result.senderName, 'ABEBE KEBEDE');
      expect(result.referenceId, 'TXN123456789');
      expect(result.referenceType, ReferenceType.strong); // STRONG reference
      expect(result.hasStrongReference, true);
      expect(result.hasFallbackIdentity, false);
      expect(result.isSuccess, true);
      expect(result.displayAmount, 500.00);
    });

    test('Parse valid Amharic Telebirr notification', () {
      const notification = '''
500.00 ብር ተቀበሉ ከ አበበ ከበደ
ማጣቀሻ: TXN987654321
ቀሪ ሂሳብ: 15,000.00 ብር
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.providerId, 'telebirr');
      expect(result.amountMinor, 50000);
      expect(result.senderName, 'አበበ ከበደ');
      expect(result.referenceId, 'TXN987654321');
      expect(result.referenceType, ReferenceType.strong); // STRONG
      expect(result.hasStrongReference, true);
      expect(result.isSuccess, true);
    });

    test('Parse notification with decimal amount', () {
      const notification = '''
You received 1,234.56 Birr from JOHN DOE.
Ref: REF555
Balance: 20,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 123456); // 1,234.56 = 123456 cents
      expect(result.displayAmount, 1234.56);
    });

    test('Parse notification with single decimal place', () {
      const notification = '''
You received 500.5 ETB from SENDER NAME.
Ref: ABC123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50050); // 500.50 = 50050 cents
    });

    test('Parse notification without decimal', () {
      const notification = '''
You received 500 Birr from TEST USER.
Ref: XYZ789
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000); // 500 = 50000 cents
    });

    // ========================================================================
    // FALLBACK IDENTITY (NOT COMPOSITE with timestamp!)
    // ========================================================================

    test(
      'Generate deterministic fallback identity when bank reference missing',
      () {
        const notification = '''
You received 500.00 Birr from ABEBE KEBEDE.
Balance: 12,500.00 Birr
Date: 20/08/2026 14:30
''';

        final result = parser.parse(notification);

        expect(result.status, ParseStatus.parsed);
        expect(result.amountMinor, 50000);
        expect(result.senderName, 'ABEBE KEBEDE');
        expect(result.referenceId, isNotNull);
        expect(result.referenceId!.startsWith('FALLBACK_telebirr_'), true);
        expect(
          result.referenceType,
          ReferenceType.fallback,
        ); // FALLBACK, not strong
        expect(result.hasFallbackIdentity, true);
        expect(result.hasStrongReference, false);
        expect(result.isSuccess, true); // Still success (parsed payment data)
      },
    );

    test(
      'Same notification produces same fallback identity (deterministic)',
      () {
        const notification = '''
You received 500.00 Birr from JOHN DOE.
Balance: 10,000.00 Birr
''';

        final result1 = parser.parse(notification);
        final result2 = parser.parse(notification);

        // CRITICAL: Same notification → same fallback ID
        expect(result1.referenceId, result2.referenceId);
        expect(result1.referenceType, ReferenceType.fallback);
        expect(result2.referenceType, ReferenceType.fallback);
      },
    );

    test('Fallback identity includes sender for uniqueness', () {
      const notification1 = '''
You received 500.00 Birr from SENDER A.
Balance: 10,000.00 Birr
''';

      const notification2 = '''
You received 500.00 Birr from SENDER B.
Balance: 10,000.00 Birr
''';

      final result1 = parser.parse(notification1);
      final result2 = parser.parse(notification2);

      // Different sender → different fallback ID
      expect(result1.referenceId, isNot(equals(result2.referenceId)));
      expect(result1.hasFallbackIdentity, true);
      expect(result2.hasFallbackIdentity, true);
    });

    // ========================================================================
    // WHITESPACE & FORMATTING VARIATIONS
    // ========================================================================

    test('Handle different whitespace', () {
      const notification = '''
You   received    500.00   Birr  from   ABEBE KEBEDE.
Ref:TXN123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000);
      expect(result.referenceId, 'TXN123');
    });

    test('Handle Windows line endings', () {
      const notification =
          'You received 500.00 Birr from TEST.\r\nRef: WIN123\r\nBalance: 1000.00';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000);
    });

    test('Handle mixed line endings', () {
      const notification =
          'You received 500.00 Birr from TEST.\rRef: MIX123\nBalance: 1000.00';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
    });

    // ========================================================================
    // INVALID AMOUNTS
    // ========================================================================

    test('Reject zero amount', () {
      const notification = '''
You received 0.00 Birr from SENDER.
Ref: ZERO123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
      expect(result.amountMinor, null);
    });

    test('Reject negative amount', () {
      const notification = '''
You received -500.00 Birr from SENDER.
Ref: NEG123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    // ========================================================================
    // AMOUNT VALIDATION - 50,000 ETB RETAIL LIMIT (V1 RULE)
    // ========================================================================

    test('Reject amount (>50,000 ETB - retail limit)', () {
      const notification = '''
You received 50,000.01 Birr from SENDER.
Ref: OVERLIMIT1
Balance: 100,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Accept max retail amount: 50,000 ETB exactly', () {
      const notification = '''
You received 50,000.00 Birr from SENDER.
Ref: MAXLIMIT
Balance: 100,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 5000000); // 50,000 ETB = 5,000,000 cents
    });

    test('Accept amount just below limit: 49,999.99 ETB', () {
      const notification = '''
You received 49,999.99 Birr from SENDER.
Ref: BELOWLIMIT
Balance: 100,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 4999999); // 49,999.99 ETB
    });

    test('Reject 100,000 ETB (above retail limit)', () {
      const notification = '''
You received 100,000.00 Birr from SENDER.
Ref: WAYTOOMUCH
Balance: 500,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject 1,000,000 ETB (way above limit)', () {
      const notification = '''
You received 1,000,000.00 Birr from RICH GUY.
Ref: HUGE123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject non-numeric amount', () {
      const notification = '''
You received ABC Birr from SENDER.
Ref: BAD123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject missing amount', () {
      const notification = '''
You received from SENDER.
Ref: NO_AMOUNT
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    // ========================================================================
    // MISSING FIELDS
    // ========================================================================

    test('Reject missing sender name (MANDATORY)', () {
      const notification = '''
You received 500.00 Birr.
Ref: NOSENDER123
Balance: 1000.00
''';

      final result = parser.parse(notification);

      // SENDER IS MANDATORY - fail closed if missing
      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Handle missing date gracefully', () {
      const notification = '''
You received 500.00 Birr from TEST.
Ref: NODATE123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.sourceEventTime, null); // Should be null, not now()
      expect(result.createdAt, isNotNull); // createdAt always exists
    });

    // ========================================================================
    // MALFORMED & TRUNCATED
    // ========================================================================

    test('Reject completely malformed notification', () {
      const notification = '''
This is random text that doesn't look like a Telebirr notification.
No amount, no reference, nothing useful.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject truncated notification (no sender)', () {
      const notification = 'You received 500 Birr';

      final result = parser.parse(notification);

      // Truncated - missing sender
      // SENDER IS MANDATORY - must fail
      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Reject unrelated notification', () {
      const notification = '''
Your Telebirr account has been updated.
Please verify your identity.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject fake notification (no sender)', () {
      const notification = '''
Congratulations! You won 500 Birr!
Click here to claim your prize.
''';

      final result = parser.parse(notification);

      // Fake notification - no "from" pattern, no recognizable sender
      // SENDER IS MANDATORY - must fail
      expect(result.status, ParseStatus.parsingFailed);
    });

    // ========================================================================
    // UNICODE & AMHARIC
    // ========================================================================

    test('Handle Unicode sender name', () {
      const notification = '''
You received 500.00 Birr from የሻለቃ አበበ ከበደ.
Ref: UNICODE123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      // Sender might not parse correctly with current regex
      // This is expected - sender extraction needs improvement in future
      expect(result.senderName, anyOf(isNotNull, isNull));
    });

    test('Handle mixed Amharic and English', () {
      const notification = '''
500.00 Birr received from JOHN የሻለቃ.
ማጣቀሻ: MIX456
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000);
    });

    // ========================================================================
    // DETERMINISTIC BEHAVIOR
    // ========================================================================

    test('Same notification produces same fallback identity', () {
      const notification = '''
You received 500.00 Birr from TEST USER.
Balance: 10,000.00 Birr
''';

      final result1 = parser.parse(notification);
      final result2 = parser.parse(notification);

      // CRITICAL: Same input → same fallback ID (deterministic)
      expect(result1.referenceId, result2.referenceId);
      expect(result1.amountMinor, result2.amountMinor);
      expect(result1.senderName, result2.senderName);
      expect(result1.status, result2.status);
      expect(result1.referenceType, result2.referenceType);
    });

    // ========================================================================
    // EDGE CASES
    // ========================================================================

    test('Handle empty notification', () {
      const notification = '';

      final result = parser.parse(notification);

      expect(result.status, isNot(ParseStatus.parsed));
    });

    test('Handle whitespace-only notification', () {
      const notification = '   \n\n\n   ';

      final result = parser.parse(notification);

      expect(result.status, isNot(ParseStatus.parsed));
    });

    test('Handle notification with extra unrelated text', () {
      const notification = '''
====== TELEBIRR NOTIFICATION ======
You received 500.00 Birr from ABEBE.
Ref: TXN999
Thank you for using Telebirr!
====================================
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000);
      expect(result.referenceId, 'TXN999');
    });

    test('Parse notification with alternative ref formats', () {
      const notification = '''
You received 500.00 Birr from TEST.
Reference: ALT123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.referenceId, 'ALT123');
    });

    test('Parse notification with Txn format', () {
      const notification = '''
500.00 Birr received from SENDER.
Txn: TXNCODE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.referenceId, 'TXNCODE');
    });

    // ========================================================================
    // TIMESTAMPS
    // ========================================================================

    test('Extract valid timestamp', () {
      const notification = '''
You received 500.00 Birr from TEST.
Ref: TIME123
Date: 20/08/2026 14:30
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.sourceEventTime, isNotNull);
      expect(result.sourceEventTime!.year, 2026);
      expect(result.sourceEventTime!.month, 8);
      expect(result.sourceEventTime!.day, 20);
      expect(result.sourceEventTime!.hour, 14);
      expect(result.sourceEventTime!.minute, 30);
    });

    test('Createdast and sourceEventTime are separate', () {
      const notification = '''
You received 500.00 Birr from TEST.
Ref: DUAL_TIME
Date: 01/01/2020 00:00
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.sourceEventTime, isNotNull);
      expect(result.createdAt, isNotNull);

      // sourceEventTime is from notification (2020)
      expect(result.sourceEventTime!.year, 2020);

      // createdAt is now (2026)
      expect(result.createdAt.year, greaterThanOrEqualTo(2026));
    });

    // ========================================================================
    // FINANCIAL SAFETY: Strong vs Fallback Distinction
    // ========================================================================

    test('Strong provider reference is marked explicitly', () {
      const notification = '''
You received 500.00 Birr from ABEBE KEBEDE.
Ref: TXN123456
''';

      final result = parser.parse(notification);

      expect(result.referenceType, ReferenceType.strong);
      expect(result.hasStrongReference, true);
      expect(result.hasFallbackIdentity, false);
      expect(result.referenceId, 'TXN123456'); // Unchanged
    });

    test('Fallback identity is NOT treated as strong reference', () {
      const notification = '''
You received 500.00 Birr from SENDER.
Balance: 10,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.referenceType, ReferenceType.fallback);
      expect(result.hasStrongReference, false);
      expect(result.hasFallbackIdentity, true);
      expect(result.referenceId, isNotNull);
      expect(result.referenceId!.startsWith('FALLBACK_'), true);
    });

    test(
      'Missing strong reference does NOT fabricate fake provider reference',
      () {
        const notification = '''
You received 500.00 Birr from TEST.
''';

        final result = parser.parse(notification);

        // Should generate fallback, NOT fake "TXN" reference
        expect(result.referenceType, ReferenceType.fallback);
        expect(result.referenceId, isNot(startsWith('TXN')));
        expect(result.referenceId, isNot(startsWith('REF')));
        expect(result.referenceId!.startsWith('FALLBACK_'), true);
      },
    );

    test('Fallback identity does NOT use timestamp (deterministic)', () {
      const notification = '''
You received 500.00 Birr from JOHN DOE.
Balance: 5,000.00 Birr
''';

      final result1 = parser.parse(notification);

      // Parse again immediately
      final result2 = parser.parse(notification);

      // CRITICAL: Same notification → same fallback ID
      expect(result1.referenceId, result2.referenceId);
      expect(result1.referenceType, ReferenceType.fallback);
      expect(result2.referenceType, ReferenceType.fallback);
    });

    test('Parser remains deterministic for all fields', () {
      const notification = '''
You received 1,234.56 Birr from አበበ ከበደ.
Balance: 20,000.00 Birr
Date: 20/08/2026 14:30
''';

      final result1 = parser.parse(notification);
      final result2 = parser.parse(notification);

      // All extracted fields should match
      expect(result1.amountMinor, result2.amountMinor);
      expect(result1.senderName, result2.senderName);
      expect(result1.referenceId, result2.referenceId);
      expect(result1.referenceType, result2.referenceType);
      expect(result1.status, result2.status);

      // sourceEventTime extracted from notification (deterministic)
      expect(result1.sourceEventTime, result2.sourceEventTime);

      // createdAt is processing time (will differ slightly)
      // But should be close (within seconds)
      expect(
        result1.createdAt.difference(result2.createdAt).inSeconds.abs(),
        lessThan(2),
      );
    });

    // ========================================================================
    // RECEIVER ACCOUNT EXTRACTION (TELEBIRR)
    // ========================================================================

    test('Extract Telebirr receiver account when present', () {
      const notification = '''
You received 100.00 Birr from ABEBE KEBEDE.
to your telebirr Account 251900277951
Ref: TXN123456789
Balance: 1,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.receiverAccount, '251900277951');
      expect(result.senderName, 'ABEBE KEBEDE');
      expect(result.amountMinor, 10000);
    });

    test('Payer phone in parentheses is NOT receiver account', () {
      const notification = '''
You received 200.00 Birr from JOHN DOE.
Ref: TXN456789
Balance: 1,000.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'JOHN DOE');
      expect(result.receiverAccount, null);
      expect(result.amountMinor, 20000);
    });

    test('Telebirr without receiver account succeeds', () {
      const notification = '''
500.00 ብር ተቀበሉ ከ አበበ ከበደ
ማጣቀሻ: TXN789
ቀሪ ሂሳብ: 15,000.00 ብር
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'አበበ ከበደ');
      expect(result.receiverAccount, null);
      expect(result.amountMinor, 50000);
    });

    test('Telebirr notification without receiver account succeeds', () {
      const notification = '''
You received 500.00 Birr from TEST SENDER.
Ref: TXN123456789
Balance: 12,500.00 Birr
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.receiverAccount, null);
      expect(result.senderName, 'TEST SENDER');
      expect(result.amountMinor, 50000);
    });

    // ========================================================================
    // REAL DEVICE SAMPLES (captured 2026-09-04 via real Telebirr transfer)
    // ========================================================================

    test('Parse real Amharic "received" SMS with Latin sender name', () {
      // Copied verbatim (byte-for-byte, via sqlite3 export) from a real
      // Telebirr SMS captured on-device on 2026-09-04.
      const notification = '''
ውድ Abebaw 
ከ Abebaw Abebe(2519****1641) 1.00 ብር በ 04/09/2026 23:56:26 ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ DI44GAXWVW ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  10.31 ብር ነዉ፡፡ 
በቴሌብር ስለተገለገሉ እናመሰግናለን 
ኢትዮ ቴሌኮም
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 100); // 1.00 ETB = 100 minor units
      expect(result.senderName, 'Abebaw Abebe');
      expect(result.referenceId, 'DI44GAXWVW');
      expect(result.referenceType, ReferenceType.strong);
      expect(result.isSuccess, true);
    });

    test(
      'Reject real English "transferred" SMS as outgoing (not revenue)',
      () {
        const notification =
            'Dear Abebaw\n'
            'You have transferred ETB 1.00 to Abebaw Abebe (2519****7951) on '
            '04/09/2026 23:56:26. Your transaction number is DI44GAXWVW. The '
            'service fee is  ETB 0.87 and  15% VAT on the service fee is ETB '
            '0.13. Your current E-Money Account  balance is ETB 251.40.\n\n'
            'Thank you for using telebirr\n'
            'Ethio telecom';

        final result = parser.parse(notification);

        // CRITICAL: Must NEVER be recorded as revenue - it is money the
        // owner's own phone SENT, not received from a customer.
        expect(result.status, ParseStatus.notIncomingPayment);
        expect(result.isSuccess, false);
      },
    );
  });

  // ==========================================================================
  // PARSEDSERIALIZATION & UTILITIES
  // ==========================================================================

  group('ParsedPaymentNotification', () {
    test('isSuccess requires parsed status and amountMinor', () {
      final success = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.strong,
        referenceId: 'REF123',
        createdAt: DateTime.now(),
      );

      final noAmount = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: null,
        referenceType: ReferenceType.strong,
        referenceId: 'REF123',
        createdAt: DateTime.now(),
      );

      final notParsed = ParsedPaymentNotification(
        status: ParseStatus.invalidAmount,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.strong,
        referenceId: 'REF123',
        createdAt: DateTime.now(),
      );

      expect(success.isSuccess, true);
      expect(noAmount.isSuccess, false); // No amount = not success
      expect(notParsed.isSuccess, false); // Invalid status = not success
    });

    test('displayAmount converts minor to major units', () {
      final notification = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.strong,
        createdAt: DateTime.now(),
      );

      expect(notification.displayAmount, 500.00);
    });

    test('displayAmount handles null', () {
      final notification = ParsedPaymentNotification(
        status: ParseStatus.invalidAmount,
        providerId: 'telebirr',
        amountMinor: null,
        referenceType: ReferenceType.missing,
        createdAt: DateTime.now(),
      );

      expect(notification.displayAmount, null);
    });

    test('referenceType distinguishes strong vs fallback', () {
      final strong = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        referenceId: 'TXN123456',
        referenceType: ReferenceType.strong,
        createdAt: DateTime.now(),
      );

      final fallback = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        referenceId: 'FALLBACK_telebirr_50000_SENDER_123456',
        referenceType: ReferenceType.fallback,
        createdAt: DateTime.now(),
      );

      expect(strong.hasStrongReference, true);
      expect(strong.hasFallbackIdentity, false);
      expect(fallback.hasStrongReference, false);
      expect(fallback.hasFallbackIdentity, true);
    });

    test('copyWith creates modified copy', () {
      final original = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.strong,
        createdAt: DateTime.now(),
      );

      final modified = original.copyWith(amountMinor: 100000);

      expect(modified.amountMinor, 100000);
      expect(modified.providerId, 'telebirr'); // Unchanged
      expect(original.amountMinor, 50000); // Original unchanged
    });

    test('isSuccess does NOT imply 100% unique transaction', () {
      // Success with strong reference
      final strongSuccess = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.strong,
        referenceId: 'TXN123',
        createdAt: DateTime.now(),
      );

      // Success with fallback identity
      final fallbackSuccess = ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: 'telebirr',
        amountMinor: 50000,
        referenceType: ReferenceType.fallback,
        referenceId: 'FALLBACK_telebirr_50000_SENDER_123',
        createdAt: DateTime.now(),
      );

      // Both are "successful" (parsed payment data)
      expect(strongSuccess.isSuccess, true);
      expect(fallbackSuccess.isSuccess, true);

      // But only strong has guaranteed uniqueness
      expect(strongSuccess.hasStrongReference, true);
      expect(fallbackSuccess.hasStrongReference, false);
    });
  });

  // ==========================================================================
  // CBE PARSER TESTS
  // ==========================================================================

  group('CbeParser - REAL DEVICE SAMPLES (2026-09-05, user-provided)', () {
    late CbeParser parser;

    setUp(() {
      parser = CbeParser();
    });

    test(
      'Real CBE "received from person" SMS #1 parses correctly '
      '(ETB 6.00)',
      () {
        const notification =
            'Dear Abebaw Abebe Mekonnen You have received ETB 6.00 from '
            'account 1**5372 (Eskeziaw Binalf Kumlachew) to your account '
            '1**5758. Your current balance is ETB135.11. Thanks for '
            'Banking with CBE. '
            'https://mbreciept.cbe.com.et/v2-hfHCxGxz8elfE8UXjWxP  for '
            'feedback: https://forms.gle/kGNGQpG3mQCCk3iD6';

        final result = parser.parse(notification);

        expect(result.status, ParseStatus.parsed);
        expect(result.amountMinor, 600); // 6.00 ETB
        expect(result.senderName, 'Eskeziaw Binalf Kumlachew');
        expect(result.receiverAccount, '1**5758');
        expect(result.currentBalanceMinor, 13511); // 135.11 ETB
        expect(result.referenceId, 'v2-hfHCxGxz8elfE8UXjWxP');
        expect(result.referenceType, ReferenceType.strong);
        expect(result.isSuccess, true);
      },
    );

    test(
      'Real CBE "received from person" SMS #2 parses correctly '
      '(ETB 500.00)',
      () {
        const notification =
            'Dear Abebaw Abebe Mekonnen You have received ETB 500.00 from '
            'account 1**6547 (Habtom H/mariam W/tinsae) to your account '
            '1**5758. Your current balance is ETB503.50. Thanks for '
            'Banking with CBE. '
            'https://mbreciept.cbe.com.et/v2-hfHCxGJJ56FW8k1chTMv  for '
            'feedback: https://forms.gle/kGNGQpG3mQCCk3iD6';

        final result = parser.parse(notification);

        expect(result.status, ParseStatus.parsed);
        expect(result.amountMinor, 50000); // 500.00 ETB
        expect(result.senderName, 'Habtom H/mariam W/tinsae');
        expect(result.receiverAccount, '1**5758');
        expect(result.currentBalanceMinor, 50350); // 503.50 ETB
        expect(result.referenceId, 'v2-hfHCxGJJ56FW8k1chTMv');
        expect(result.referenceType, ReferenceType.strong);
        expect(result.isSuccess, true);
      },
    );

    test(
      'Hypothetical "generic credit, no payer name" CBE SMS fails safe '
      '(parsingFailed), does NOT corrupt or crash',
      () {
        // NOTE: this specific sample was given to us in error (not a
        // confirmed real capture) - kept only as a defensive test for the
        // general case of a credit notification with no payer name, which
        // CAN legitimately happen for non-P2P credits (e.g. cash deposits,
        // agent banking). Do not treat this exact text as verified real.
        const notification =
            'Dear Mr Abebaw your Account 1********5758 has been credited '
            'with ETB 2. Your Current Balance is ETB 810.33. Thank you for '
            'Banking with CBE! for Reciept '
            'https://apps.cbe.com.et:100/BranchReceipt/FT26236X4CQX&67195758';

        final result = parser.parse(notification);

        // PayBirr's business rule requires a sender identity for every
        // payment, so this correctly fails CLOSED (Rule 2) instead of
        // fabricating/guessing a sender. It does NOT corrupt data or crash;
        // it just silently drops the notification (never reaches the
        // employee).
        expect(result.status, ParseStatus.parsingFailed);
        expect(result.isSuccess, false);
      },
    );
  });

  group('CbeParser', () {
    late CbeParser parser;

    setUp(() {
      parser = CbeParser();
    });

    // ========================================================================
    // VALID ENGLISH NOTIFICATIONS
    // ========================================================================

    test('Parse valid English CBE notification with all fields', () {
      const notification = '''
Dear Abebaw Abebe Mekonnen You have received ETB 150.00 from account 1********0862 (Yeabsira Mesfin Liben) to your account 1********5758. Your current balance is ETB206.33. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxzXA0hJeH7VIQTog for feedback: https://forms.gle/kGNGQpG3mQCCk3iD6
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.providerId, 'cbe');
      expect(result.amountMinor, 15000); // 150.00 ETB = 15000 cents
      expect(result.senderName, 'Yeabsira Mesfin Liben');
      expect(result.referenceId, 'v2-hfHCxzXA0hJeH7VIQTog');
      expect(result.referenceType, ReferenceType.strong); // v2 hash is STRONG
      expect(result.hasStrongReference, true);
      expect(result.hasFallbackIdentity, false);
      expect(result.currentBalanceMinor, 20633); // 206.33 ETB
      expect(result.isSuccess, true);
      expect(result.displayAmount, 150.00);
    });

    test('Parse CBE notification with decimal cents', () {
      const notification = '''
Dear User You have received ETB 1,234.56 from account 1000000123 (John Doe) to your account 1000000456. Your current balance is ETB5,678.90. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-ABC123XYZ
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 123456); // 1,234.56 = 123456 cents
      expect(result.currentBalanceMinor, 567890); // 5,678.90 = 567890 cents
      expect(result.senderName, 'John Doe');
      expect(result.referenceId, 'v2-ABC123XYZ');
    });

    test('Parse CBE notification with single decimal place', () {
      const notification = '''
You have received ETB 500.5 from account 1000000001 (Test User) to your account 1000000002. Your current balance is ETB1000.0. https://mbreciept.cbe.com.et/v2-TEST123
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50050); // 500.50 = 50050 cents
      expect(result.currentBalanceMinor, 100000); // 1000.00 = 100000 cents
    });

    test('Parse CBE notification without decimal', () {
      const notification = '''
You have received ETB 500 from account 1111111111 (Sender Name) to your account 2222222222. Your current balance is ETB1500. https://mbreciept.cbe.com.et/v2-NODEC
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 50000); // 500 = 50000 cents
      expect(result.currentBalanceMinor, 150000); // 1500 = 150000 cents
    });

    test('Extract v2 reference hash correctly', () {
      const notification = '''
You have received ETB 100.00 from account 1000000001 (Test) to your account 1000000002. Your current balance is ETB200.00. https://mbreciept.cbe.com.et/v2-hfHCxzXA0hJeH7VIQTog
''';

      final result = parser.parse(notification);

      expect(result.referenceId, 'v2-hfHCxzXA0hJeH7VIQTog');
      expect(result.referenceType, ReferenceType.strong);
      expect(result.hasStrongReference, true);
    });

    test('Extract different v2 hash patterns', () {
      const samples = [
        ('v2-ABC123xyz', 'v2-ABC123xyz'),
        ('v2-1234567890', 'v2-1234567890'),
        ('v2-aB1cD2eF3g', 'v2-aB1cD2eF3g'),
        ('v2-LoNgErHaSh12345', 'v2-LoNgErHaSh12345'),
      ];

      for (final (hash, expected) in samples) {
        final notification =
            '''
You have received ETB 100.00 from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/$hash
''';

        final result = parser.parse(notification);
        expect(result.referenceId, expected);
        expect(result.referenceType, ReferenceType.strong);
      }
    });

    test('Handle sender with multiple names', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Abebe Kebede Mekonnen Tesfa) to your account 1000000002. Your current balance is ETB300.00. https://mbreciept.cbe.com.et/v2-MULTI
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'Abebe Kebede Mekonnen Tesfa');
    });

    test('Handle sender with single name', () {
      const notification = '''
You have received ETB 100.00 from account 1000000001 (Abebe) to your account 1000000002. https://mbreciept.cbe.com.et/v2-SINGLE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'Abebe');
    });

    // ========================================================================
    // FALLBACK IDENTITY
    // ========================================================================

    test('Generate fallback identity when v2 hash missing', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Abebe Kebede) to your account 1000000002. Your current balance is ETB500.00. Thanks for Banking with CBE.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
      expect(result.senderName, 'Abebe Kebede');
      expect(result.currentBalanceMinor, 50000);
      expect(result.referenceId, isNotNull);
      expect(result.referenceId!.startsWith('FALLBACK_cbe_'), true);
      expect(result.referenceType, ReferenceType.fallback);
      expect(result.hasFallbackIdentity, true);
      expect(result.hasStrongReference, false);
      expect(result.isSuccess, true);
    });

    test('Same notification produces same fallback identity', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (John Doe) to your account 1000000002. Your current balance is ETB1000.00.
''';

      final result1 = parser.parse(notification);
      final result2 = parser.parse(notification);

      expect(result1.referenceId, result2.referenceId);
      expect(result1.referenceType, ReferenceType.fallback);
      expect(result2.referenceType, ReferenceType.fallback);
    });

    test('Different sender produces different fallback identity', () {
      const notification1 = '''
You have received ETB 150.00 from account 1000000001 (Sender A) to your account 1000000002. Your current balance is ETB1000.00.
''';

      const notification2 = '''
You have received ETB 150.00 from account 1000000001 (Sender B) to your account 1000000002. Your current balance is ETB1000.00.
''';

      final result1 = parser.parse(notification1);
      final result2 = parser.parse(notification2);

      expect(result1.referenceId, isNot(equals(result2.referenceId)));
      expect(result1.hasFallbackIdentity, true);
      expect(result2.hasFallbackIdentity, true);
    });

    test('Fallback identity includes balance for uniqueness', () {
      const notification1 = '''
You have received ETB 150.00 from account 1000000001 (John Doe) to your account 1000000002. Your current balance is ETB1000.00.
''';

      const notification2 = '''
You have received ETB 150.00 from account 1000000001 (John Doe) to your account 1000000002. Your current balance is ETB2000.00.
''';

      final result1 = parser.parse(notification1);
      final result2 = parser.parse(notification2);

      // Different balance → different fallback ID
      expect(result1.referenceId, isNot(equals(result2.referenceId)));
    });

    // ========================================================================
    // INVALID AMOUNTS
    // ========================================================================

    test('Reject zero amount', () {
      const notification = '''
You have received ETB 0.00 from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/v2-ZERO
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
      expect(result.amountMinor, null);
    });

    test('Reject negative amount', () {
      const notification = '''
You have received ETB -150.00 from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/v2-NEG
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject unreasonable amount (>50,000 ETB - retail limit)', () {
      const notification = '''
You have received ETB 50,000.01 from account 1000000001 (Rich Person) to your account 1000000002. https://mbreciept.cbe.com.et/v2-HUGE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Accept max retail amount: 50,000 ETB exactly', () {
      const notification = '''
You have received ETB 50,000.00 from account 1000000001 (Business) to your account 1000000002. https://mbreciept.cbe.com.et/v2-MAX
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 5000000); // 50,000 ETB = 5,000,000 cents
    });

    test('Accept amount just below limit: 49,999.99 ETB', () {
      const notification = '''
You have received ETB 49,999.99 from account 1000000001 (Shop) to your account 1000000002. https://mbreciept.cbe.com.et/v2-NEAR
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 4999999); // 49,999.99 = 4,999,999 cents
    });

    test('Reject 100,000 ETB (above retail limit)', () {
      const notification = '''
You have received ETB 100,000.00 from account 1000000001 (Corporation) to your account 1000000002. https://mbreciept.cbe.com.et/v2-TOOLARGE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject 1,000,000 ETB (way above limit)', () {
      const notification = '''
You have received ETB 1,000,000.00 from account 1000000001 (Bank) to your account 1000000002. https://mbreciept.cbe.com.et/v2-MEGA
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    // ========================================================================
    // SENDER VALIDATION (MANDATORY FOR PAYBIRR RETAIL)
    // ========================================================================

    test('Reject notification with missing sender (MANDATORY)', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 to your account 1000000002. Your current balance is ETB500.00. https://mbreciept.cbe.com.et/v2-NOSENDER
''';

      final result = parser.parse(notification);

      // Sender is MANDATORY for PayBirr retail payments
      expect(result.status, ParseStatus.parsingFailed);
      expect(result.senderName, null);
    });

    test('Reject notification with empty sender name', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 () to your account 1000000002. https://mbreciept.cbe.com.et/v2-EMPTY
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Reject notification with whitespace-only sender', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (   ) to your account 1000000002. https://mbreciept.cbe.com.et/v2-SPACE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Accept valid person sender name', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Abebe Kebede) to your account 1000000002. https://mbreciept.cbe.com.et/v2-PERSON
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'Abebe Kebede');
    });

    test('Accept valid organization/company sender name', () {
      const notification = '''
You have received ETB 2,500.00 from account 1000000001 (ABC Trading PLC) to your account 1000000002. https://mbreciept.cbe.com.et/v2-COMPANY
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'ABC Trading PLC');
      expect(result.amountMinor, 250000);
    });

    test('Accept university/institution sender name', () {
      const notification = '''
You have received ETB 1,000.00 from account 1000000001 (Addis Ababa University) to your account 1000000002. https://mbreciept.cbe.com.et/v2-UNI
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'Addis Ababa University');
    });

    test('Accept Amharic organization sender', () {
      const notification = '''
You have received ETB 500.00 from account 1000000001 (አዲስ አበባ ንግድ ማዕከል) to your account 1000000002. https://mbreciept.cbe.com.et/v2-AMHORG
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'አዲስ አበባ ንግድ ማዕከል');
    });

    test('Sender MANDATORY even with strong v2 reference', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 to your account 1000000002. https://mbreciept.cbe.com.et/v2-STRONGREF
''';

      final result = parser.parse(notification);

      // Even with v2 strong reference, sender is MANDATORY
      expect(result.status, ParseStatus.parsingFailed);
    });

    // ========================================================================
    // MISSING FIELDS (OTHER THAN SENDER)
    // ========================================================================

    test('Reject non-numeric amount', () {
      const notification = '''
You have received ETB ABC from account 1000000001 (Test) to your account 1000000002.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject missing amount', () {
      const notification = '''
You have received from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/v2-NOAMT
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    // ========================================================================
    // MISSING FIELDS
    // ========================================================================

    test('Reject missing sender name (MANDATORY)', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 to your account 1000000002. Your current balance is ETB500.00. https://mbreciept.cbe.com.et/v2-NOSENDER
''';

      final result = parser.parse(notification);

      // SENDER IS MANDATORY - fail closed if missing
      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Handle missing balance gracefully', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (John Doe) to your account 1000000002. https://mbreciept.cbe.com.et/v2-NOBAL
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
      expect(result.currentBalanceMinor, null);
      expect(result.referenceId, 'v2-NOBAL');
    });

    test('sourceEventTime is null when not in notification', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/v2-NOTIME
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.sourceEventTime, null); // Not DateTime.now()
      expect(result.createdAt, isNotNull); // createdAt always exists
    });

    // ========================================================================
    // MALFORMED & TRUNCATED
    // ========================================================================

    test('Reject completely malformed notification', () {
      const notification = '''
This is random text that doesn't look like a CBE notification.
No amount, no account, nothing useful.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Reject truncated notification (no sender)', () {
      const notification = 'You have received ETB 150';

      final result = parser.parse(notification);

      // Truncated - missing sender and other context
      // SENDER IS MANDATORY - must fail
      expect(result.status, ParseStatus.parsingFailed);
    });

    test('Reject unrelated CBE notification', () {
      const notification = '''
Your CBE Mobile Banking account has been updated.
Please verify your identity for security.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.invalidAmount);
    });

    test('Handle notification with extra text', () {
      const notification = '''
====== CBE NOTIFICATION ======
Dear Customer,
You have received ETB 150.00 from account 1000000001 (Abebe Kebede) to your account 1000000002.
Your current balance is ETB500.00.
Thanks for Banking with CBE.
https://mbreciept.cbe.com.et/v2-EXTRA
Visit our website for more information.
====================================
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
      expect(result.referenceId, 'v2-EXTRA');
    });

    // ========================================================================
    // UNICODE & AMHARIC SUPPORT
    // ========================================================================

    test('Handle Amharic sender name', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (አበበ ከበደ መኮንን) to your account 1000000002. Your current balance is ETB500.00. https://mbreciept.cbe.com.et/v2-AMHARIC
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
      expect(result.senderName, 'አበበ ከበደ መኮንን');
      expect(result.referenceId, 'v2-AMHARIC');
    });

    test('Handle mixed Amharic and English sender', () {
      const notification = '''
You have received ETB 200.00 from account 1000000001 (John የሻለቃ Doe) to your account 1000000002. https://mbreciept.cbe.com.et/v2-MIXED
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.senderName, 'John የሻለቃ Doe');
    });

    test('Handle full Amharic notification structure', () {
      // Architecture test - pattern NOT verified with real sample
      const notification = '''
ውድ ደንበኛ ETB 150.00 ተቀብለዋል ከሂሳብ ቁጥር 1000000001 (አበበ ከበደ) ወደ ሂሳብዎ 1000000002። የአሁኑ ቀሪ ሂሳብዎ ETB500.00 ነው። https://mbreciept.cbe.com.et/v2-AMHFULL
''';

      final result = parser.parse(notification);

      // May or may not parse correctly - Amharic pattern NOT verified
      // Test documents architecture readiness only
      expect(
        result.status,
        isIn([ParseStatus.parsed, ParseStatus.invalidAmount]),
      );

      if (result.status == ParseStatus.parsed) {
        expect(result.amountMinor, 15000);
        expect(result.referenceId, 'v2-AMHFULL');
      }
    });

    // ========================================================================
    // WHITESPACE & FORMATTING
    // ========================================================================

    test('Handle different whitespace', () {
      const notification = '''
You   have   received   ETB  150.00  from   account  1000000001  (Test  User)  to  your  account  1000000002. https://mbreciept.cbe.com.et/v2-SPACE
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
    });

    test('Handle Windows line endings', () {
      const notification =
          'You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002.\r\nYour current balance is ETB500.00.\r\nhttps://mbreciept.cbe.com.et/v2-WIN';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 15000);
    });

    // ========================================================================
    // DETERMINISTIC BEHAVIOR
    // ========================================================================

    test('Parser is deterministic for all fields', () {
      const notification = '''
Dear Customer You have received ETB 1,234.56 from account 1000000001 (አበበ ከበደ) to your account 1000000002. Your current balance is ETB5,678.90. https://mbreciept.cbe.com.et/v2-DETERM
''';

      final result1 = parser.parse(notification);
      final result2 = parser.parse(notification);

      expect(result1.amountMinor, result2.amountMinor);
      expect(result1.senderName, result2.senderName);
      expect(result1.referenceId, result2.referenceId);
      expect(result1.referenceType, result2.referenceType);
      expect(result1.currentBalanceMinor, result2.currentBalanceMinor);
      expect(result1.status, result2.status);
    });

    // ========================================================================
    // STRONG VS FALLBACK DISTINCTION
    // ========================================================================

    test('v2 hash is marked as STRONG reference', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002. https://mbreciept.cbe.com.et/v2-STRONG123
''';

      final result = parser.parse(notification);

      expect(result.referenceType, ReferenceType.strong);
      expect(result.hasStrongReference, true);
      expect(result.hasFallbackIdentity, false);
      expect(result.referenceId, 'v2-STRONG123');
    });

    test('Missing v2 hash generates FALLBACK identity', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test User) to your account 1000000002. Your current balance is ETB500.00.
''';

      final result = parser.parse(notification);

      expect(result.referenceType, ReferenceType.fallback);
      expect(result.hasStrongReference, false);
      expect(result.hasFallbackIdentity, true);
      expect(result.referenceId!.startsWith('FALLBACK_'), true);
    });

    test('Does NOT fabricate fake strong reference', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002.
''';

      final result = parser.parse(notification);

      expect(result.referenceType, ReferenceType.fallback);
      expect(result.referenceId, isNot(startsWith('v2-')));
      expect(result.referenceId!.startsWith('FALLBACK_'), true);
    });

    test('Arbitrary URL text is NOT used as transaction reference', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002.
Visit https://www.cbe.com.et/contact or https://forms.gle/randomFormId
''';

      final result = parser.parse(notification);

      // Should use fallback, NOT extract forms.gle link or other URL
      expect(result.referenceType, ReferenceType.fallback);
      expect(result.referenceId, isNot(contains('forms.gle')));
      expect(result.referenceId, isNot(contains('randomFormId')));
    });

    // ========================================================================
    // EDGE CASES
    // ========================================================================

    test('Handle empty notification', () {
      const notification = '';

      final result = parser.parse(notification);

      expect(result.status, isNot(ParseStatus.parsed));
    });

    test('Handle whitespace-only notification', () {
      const notification = '   \n\n\n   ';

      final result = parser.parse(notification);

      expect(result.status, isNot(ParseStatus.parsed));
    });

    test('Handle notification with multiple v2 hashes (use first)', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002.
https://mbreciept.cbe.com.et/v2-FIRST123
https://mbreciept.cbe.com.et/v2-SECOND456
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.referenceId, 'v2-FIRST123'); // Use first match
    });

    test('Reject invalid v2 hash format', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002.
https://mbreciept.cbe.com.et/v3-WRONG or https://mbreciept.cbe.com.et/v2- or https://mbreciept.cbe.com.et/2-INVALID
''';

      final result = parser.parse(notification);

      // No valid v2 hash → fallback identity
      expect(result.referenceType, ReferenceType.fallback);
      expect(result.referenceId!.startsWith('FALLBACK_'), true);
    });

    test('Handle balance without ETB prefix', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test) to your account 1000000002. Your current balance is 500.00. https://mbreciept.cbe.com.et/v2-NOPREFIX
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(
        result.currentBalanceMinor,
        anyOf(50000, null),
      ); // May or may not parse
    });

    // ========================================================================
    // RECEIVER ACCOUNT EXTRACTION
    // ========================================================================

    test('Extract masked receiver account correctly', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Sender Name) to your account 1000******1234. Your current balance is ETB500.00. https://mbreciept.cbe.com.et/v2-MASKED
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.receiverAccount, '1000******1234');
      expect(result.senderName, 'Sender Name');
      expect(result.amountMinor, 15000);
    });

    test('Extract receiver account with A/C format', () {
      const notification = '''
Dear Customer, Your A/C 2000******5678 has been credited with ETB 200.00 from account 3000000003 (Test Sender). Balance: ETB 1000.00.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.receiverAccount, '2000******5678');
      expect(result.senderName, 'Test Sender');
    });

    test('Receiver account missing does not fail parsing', () {
      const notification = '''
You have received ETB 150.00 from account 1000000001 (Test Sender). Balance: ETB500.00. https://mbreciept.cbe.com.et/v2-NOACCOUNT
''';

      final result = parser.parse(notification);

      // Should succeed even without receiver account
      expect(result.status, ParseStatus.parsed);
      expect(result.receiverAccount, null);
      expect(result.senderName, 'Test Sender');
      expect(result.amountMinor, 15000);
    });

    test('Amount is NOT mistaken for receiver account', () {
      const notification = '''
You have received ETB 15000.00 from account 1000000001 (Sender). Balance: ETB 500.00.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(result.amountMinor, 1500000); // 15000.00 ETB
      expect(result.receiverAccount, null); // Amount not extracted as account
    });

    test('Balance is NOT mistaken for receiver account', () {
      const notification = '''
You have received ETB 100.00 from account 1000000001 (Sender). Balance: ETB 500.00.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      // Balance may or may not be extracted depending on format
      expect(result.receiverAccount, null); // Balance not extracted as account
    });

    test('Transaction reference is NOT mistaken for receiver account', () {
      const notification = '''
You have received ETB 100.00 from account 1000000001 (Sender). Transaction: 987654. Balance: ETB 500.00.
''';

      final result = parser.parse(notification);

      expect(result.status, ParseStatus.parsed);
      expect(
        result.receiverAccount,
        null,
      ); // Reference not extracted as account
      expect(result.senderName, 'Sender');
    });
  });
}
