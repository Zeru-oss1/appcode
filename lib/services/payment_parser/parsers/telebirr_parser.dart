import '../models/parse_status.dart';
import '../models/parsed_payment_notification.dart';
import '../models/reference_type.dart';
import 'bank_notification_parser.dart';

/// Telebirr notification parser
///
/// ⚠️ WARNING: NOTIFICATION PATTERNS NOT VERIFIED WITH ACTUAL SAMPLES
///
/// Status: PROTOTYPE - Based on documentation and assumed formats
///
/// Real Telebirr notification samples were NOT found in the project.
/// The patterns below are educated guesses based on:
/// - Documentation references in PHASE3_COMPLETE_FLOW.md
/// - Common Ethiopian bank notification formats
/// - Similar mobile money notification structures
///
/// ⚠️ PRODUCTION DEPLOYMENT REQUIREMENTS:
/// 1. Obtain actual Telebirr notification samples
/// 2. Verify regex patterns against real data
/// 3. Update patterns via Remote Config (Task 9)
/// 4. Test with production notifications before deployment
///
/// Trusted Package: com.ethiotelecom.telebirr
///
/// Assumed Notification Formats (UNVERIFIED):
///
/// English (assumed):
/// "You received 500.00 Birr from ABEBE KEBEDE.
///  Ref: TXN123456789
///  Balance: 12,500.00 Birr
///  Date: 20/08/2026 14:30"
///
/// Amharic (assumed):
/// "500.00 ብር ተቀበሉ ከ አበበ ከበደ
///  ማጣቀሻ: TXN123456789
///  ቀሪ ሂሳብ: 12,500.00 ብር
///  ቀን: ፳/፰/፪ሺ፲፮ ፪:፴"
///
/// Rules Applied:
/// - Rule 1: Integer money (amountMinor in cents)
/// - Rule 2: Fail closed (explicit ParseStatus)
/// - Rule 3: Deterministic (same input → same output)
/// - Rule 7: Unicode support (Amharic)
/// - Rule 13: Parsing only (NO matching/claiming)
class TelebirrParser implements BankNotificationParser {
  static const String providerId = 'telebirr';
  static const String packageName = 'com.ethiotelecom.telebirr';

  @override
  ParsedPaymentNotification parse(String notificationText) {
    final now = DateTime.now();

    try {
      // Normalize text (whitespace, newlines)
      final normalized = _normalizeText(notificationText);

      // Extract amount
      final amountMinor = _extractAmount(normalized);
      if (amountMinor == null) {
        return ParsedPaymentNotification(
          status: ParseStatus.invalidAmount,
          providerId: providerId,
          referenceType: ReferenceType.missing,
          createdAt: now,
          localRawPayload: notificationText,
        );
      }

      // Extract sender name
      final senderName = _extractSenderName(normalized);

      // Extract reference ID and type
      final refResult = _extractReferenceId(normalized, amountMinor);

      // Extract source event time (may be null if not in notification)
      final sourceEventTime = _extractDateTime(normalized);

      // SUCCESS
      return ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: providerId,
        amountMinor: amountMinor,
        senderName: senderName,
        referenceId: refResult.referenceId,
        referenceType: refResult.type,
        sourceEventTime: sourceEventTime, // Can be null!
        createdAt: now,
        localRawPayload: notificationText,
      );
    } catch (e) {
      // Rule 2: Fail closed on any error
      return ParsedPaymentNotification(
        status: ParseStatus.parsingFailed,
        providerId: providerId,
        referenceType: ReferenceType.missing,
        createdAt: now,
        localRawPayload: notificationText,
      );
    }
  }

  /// Normalize notification text
  /// - Trim whitespace
  /// - Normalize line breaks
  /// - Preserve Unicode (Amharic)
  String _normalizeText(String text) {
    return text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  }

  /// Extract amount and convert to minor units (cents)
  ///
  /// Patterns:
  /// - "500.00 Birr" → 50000
  /// - "500.50 ETB" → 50050
  /// - "500 ብር" → 50000
  /// - "1,234.56" → 123456
  ///
  /// Rule 1: NEVER use double for money calculations
  int? _extractAmount(String text) {
    // Rule 2: Explicitly check for negative sign first
    if (text.contains(
      RegExp(r'-\s*\d+\.?\d*\s*(?:birr|etb|ብር)', caseSensitive: false),
    )) {
      return null; // Reject negative amounts
    }

    // English patterns (positive numbers only)
    final englishPatterns = [
      RegExp(
        r'(?:received|deposit|credit)\s+(\d[\d,]*\.?\d*)\s*(?:birr|etb)',
        caseSensitive: false,
      ),
      RegExp(r'(\d[\d,]*\.?\d*)\s*(?:birr|etb)', caseSensitive: false),
    ];

    // Amharic patterns
    final amharicPatterns = [
      RegExp(r'(\d[\d,፩፪፫፬፭፮፯፰፱፲]*\.?\d*)\s*ብር'),
      RegExp(r'ተቀበሉ\s+(\d[\d,]*\.?\d*)'),
    ];

    // Try all patterns
    for (final pattern in [...englishPatterns, ...amharicPatterns]) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final amountStr = match.group(1);
        if (amountStr != null) {
          return _parseAmountToMinor(amountStr);
        }
      }
    }

    return null;
  }

  /// Parse amount string to minor units (int cents)
  ///
  /// Examples:
  /// - "500.00" → 50000
  /// - "500" → 50000
  /// - "1,234.56" → 123456
  /// - "500.5" → 50050
  ///
  /// Rule 1: Integer arithmetic only
  int? _parseAmountToMinor(String amountStr) {
    try {
      // Remove commas and Amharic number separators
      var cleaned = amountStr.replaceAll(',', '').replaceAll('፣', '');

      // Convert Amharic numerals to Arabic if present
      cleaned = _convertAmharicNumerals(cleaned);

      // Rule 2: Reject negative amounts explicitly
      if (cleaned.contains('-')) return null;

      // Parse as double (only for conversion, not calculation)
      final amount = double.tryParse(cleaned);
      if (amount == null || amount <= 0) return null;

      // Validate reasonable range
      if (amount > 1000000) return null; // Max 1M ETB

      // Convert to minor units (cents)
      // Rule 1: Multiply by 100 and convert to int
      final amountMinor = (amount * 100).round();

      return amountMinor;
    } catch (e) {
      return null;
    }
  }

  /// Convert Amharic numerals to Arabic numerals
  String _convertAmharicNumerals(String text) {
    const amharicToArabic = {
      '፩': '1',
      '፪': '2',
      '፫': '3',
      '፬': '4',
      '፭': '5',
      '፮': '6',
      '፯': '7',
      '፰': '8',
      '፱': '9',
      '፲': '10',
    };

    var result = text;
    amharicToArabic.forEach((amharic, arabic) {
      result = result.replaceAll(amharic, arabic);
    });
    return result;
  }

  /// Extract sender name
  ///
  /// Patterns:
  /// - "from ABEBE KEBEDE" → "ABEBE KEBEDE"
  /// - "ከ አበበ ከበደ" → "አበበ ከበደ"
  ///
  /// Rule 7: Unicode-safe (Amharic support)
  String? _extractSenderName(String text) {
    // English pattern: "from NAME"
    final englishPattern = RegExp(
      r'from\s+([A-Z][A-Za-z\s]+?)(?:\.|Ref:|Balance:|Date:|\n|$)',
      caseSensitive: false,
    );

    final englishMatch = englishPattern.firstMatch(text);
    if (englishMatch != null) {
      return englishMatch.group(1)?.trim();
    }

    // Amharic pattern: "ከ NAME"
    final amharicPattern = RegExp(
      r'ከ\s+([\u1200-\u137F\s]+?)(?:ማጣቀሻ|ቀሪ|ቀን|\n|$)',
    );

    final amharicMatch = amharicPattern.firstMatch(text);
    if (amharicMatch != null) {
      return amharicMatch.group(1)?.trim();
    }

    return null;
  }

  /// Extract reference ID and determine type
  ///
  /// Priority:
  /// 1. Strong: Bank reference (e.g., "Ref: TXN123456")
  /// 2. Fallback: Deterministic fingerprint from notification fields
  ///
  /// CRITICAL: Fallback identity does NOT use timestamp!
  /// Rule: Same notification → same fingerprint (deterministic)
  /// Rule 5: Reference ID as primary key
  ({String? referenceId, ReferenceType type}) _extractReferenceId(
    String text,
    int amountMinor,
  ) {
    // Try to extract bank reference (STRONG)
    final refPatterns = [
      RegExp(r'Ref:\s*([A-Z0-9]+)', caseSensitive: false),
      RegExp(r'Reference:\s*([A-Z0-9]+)', caseSensitive: false),
      RegExp(r'ማጣቀሻ:\s*([A-Z0-9]+)'),
      RegExp(r'Txn:\s*([A-Z0-9]+)', caseSensitive: false),
    ];

    for (final pattern in refPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final ref = match.group(1);
        if (ref != null && ref.isNotEmpty) {
          return (referenceId: ref, type: ReferenceType.strong);
        }
      }
    }

    // Fallback: Generate deterministic fingerprint
    // Rule: Bank + Amount + Sender + Balance
    // CRITICAL: NO TIMESTAMP (same notification → same ID)
    final senderName = _extractSenderName(text) ?? 'UNKNOWN';
    final balanceMinor = _extractBalance(text) ?? 0;

    // Clean sender name for fingerprint (remove spaces, normalize)
    final cleanSender = senderName
        .replaceAll(RegExp(r'\s+'), '_')
        .toUpperCase();

    // Generate deterministic fallback identity
    final fallbackId =
        'FALLBACK_${providerId}_${amountMinor}_${cleanSender}_$balanceMinor';

    return (referenceId: fallbackId, type: ReferenceType.fallback);
  }

  /// Extract balance for composite fingerprint
  ///
  /// Patterns:
  /// - "Balance: 12,500.00 Birr" → 1250000
  /// - "ቀሪ ሂሳብ: 12,500.00 ብር" → 1250000
  int? _extractBalance(String text) {
    final patterns = [
      RegExp(r'Balance:\s*([\d,]+\.?\d*)', caseSensitive: false),
      RegExp(r'ቀሪ\s*ሂሳብ:\s*([\d,]+\.?\d*)'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final balanceStr = match.group(1);
        if (balanceStr != null) {
          return _parseAmountToMinor(balanceStr);
        }
      }
    }

    return null;
  }

  /// Extract source event timestamp
  ///
  /// Formats:
  /// - "Date: 20/08/2026 14:30" → DateTime
  /// - "ቀን: ፳/፰/፪ሺ፲፮ ፪:፴" → DateTime
  ///
  /// Fallback: Return null (caller will use DateTime.now())
  DateTime? _extractDateTime(String text) {
    // English: "20/08/2026 14:30" or "20-08-2026 14:30"
    final englishPattern = RegExp(
      r'(\d{1,2})[/-](\d{1,2})[/-](\d{4})\s+(\d{1,2}):(\d{2})',
    );

    final englishMatch = englishPattern.firstMatch(text);
    if (englishMatch != null) {
      try {
        final day = int.parse(englishMatch.group(1)!);
        final month = int.parse(englishMatch.group(2)!);
        final year = int.parse(englishMatch.group(3)!);
        final hour = int.parse(englishMatch.group(4)!);
        final minute = int.parse(englishMatch.group(5)!);

        return DateTime(year, month, day, hour, minute);
      } catch (e) {
        return null;
      }
    }

    // Amharic: Try to extract but may be complex
    // For now, return null (will use createdAt as fallback)
    return null;
  }
}
