import '../models/parse_status.dart';
import '../models/parsed_payment_notification.dart';
import '../models/reference_type.dart';
import 'bank_notification_parser.dart';

/// CBE (Commercial Bank of Ethiopia) notification parser
///
/// 🟡 PARTIALLY VERIFIED - the common "received from a person" format is
/// confirmed against 2 real device samples (2026-09-05). Other CBE credit
/// formats (Amharic, agent/POS/cash-deposit) remain UNVERIFIED.
///
/// ✅ CONFIRMED REAL FORMAT ("person-to-person transfer", verified against
/// test/payment_notification_parser_test.dart "REAL DEVICE SAMPLES"):
/// "Dear Abebaw Abebe Mekonnen You have received ETB 6.00 from account
///  1**5372 (Eskeziaw Binalf Kumlachew) to your account 1**5758. Your
///  current balance is ETB135.11. Thanks for Banking with CBE.
///  https://mbreciept.cbe.com.et/v2-hfHCxGxz8elfE8UXjWxP  for feedback:
///  https://forms.gle/kGNGQpG3mQCCk3iD6"
/// (A second real sample with a different amount/sender/hash confirms the
/// same structure - see test file.)
///
/// ⚠️ UNVERIFIED hypothetical case (kept only as a defensive test - this
/// exact sample was supplied in error, NOT a confirmed real capture, so do
/// not treat it as a known real format):
/// "Dear Mr Abebaw your Account 1********5758 has been credited with ETB 2.
///  Your Current Balance is ETB 810.33. Thank you for Banking with CBE!
///  for Reciept https://apps.cbe.com.et:100/BranchReceipt/FT26236X4CQX&67195758"
/// IF a real CBE credit notification ever has no named payer (e.g. cash
/// deposit, agent banking), this parser correctly fails CLOSED
/// (ParseStatus.parsingFailed) instead of fabricating a sender - it does
/// NOT corrupt data or crash, it just silently drops the notification
/// (never reaches the employee). This remains an open product question
/// (see requirement #2 below), not a confirmed real-world occurrence.
///
/// ⚠️ AMHARIC FORMAT: Architecture prepared but patterns NOT verified
///
/// ⚠️ REMAINING WORK BEFORE FULL PRODUCTION CONFIDENCE:
/// 1. Obtain more real CBE notification samples (Amharic, and any
///    non-P2P credit types) from real merchant devices
/// 2. Decide product behavior for a "no payer name" credit, if one is
///    ever actually observed: still drop, or record as "unattributed"
///    for owner-only view?
/// 3. Update patterns via Remote Config (Task 9) once built
/// 4. Keep monitoring real production notifications after launch
///
/// Trusted Package: com.cbe.mobile (assumed - verify in production!)
///
/// Rules Applied:
/// - Rule 1: Integer money (amountMinor in cents)
/// - Rule 2: Fail closed (explicit ParseStatus)
/// - Rule 3: Deterministic (same input → same output)
/// - Rule 7: Unicode support (Amharic-ready)
/// - Rule 13: Parsing only (NO matching/claiming)
class CbeParser implements BankNotificationParser {
  static const String providerId = 'cbe';
  static const String packageName = 'com.cbe.mobile';

  @override
  ParsedPaymentNotification parse(
    String notificationText, {
    DateTime? notificationReceivedAt,
  }) {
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
          notificationReceivedAt: notificationReceivedAt,
          localRawPayload: notificationText,
        );
      }

      // Extract sender name (MANDATORY for PayBirr retail payments)
      final senderName = _extractSenderName(normalized);

      // CRITICAL BUSINESS RULE: Sender is MANDATORY
      // PayBirr targets retail shops - sender identity must exist
      // Organization/company names are valid (not just person names)
      if (senderName == null || senderName.trim().isEmpty) {
        return ParsedPaymentNotification(
          status: ParseStatus.parsingFailed,
          providerId: providerId,
          referenceType: ReferenceType.missing,
          createdAt: now,
          notificationReceivedAt: notificationReceivedAt,
          localRawPayload: notificationText,
        );
      }

      // Extract receiver account (OPTIONAL)
      // This is the owner's account that received the payment
      // May be masked (e.g., "1000******1234") or full account number
      final receiverAccount = _extractReceiverAccount(normalized);

      // Extract current balance
      final currentBalanceMinor = _extractBalance(normalized);

      // Extract reference ID and type
      final refResult = _extractReferenceId(
        normalized,
        amountMinor,
        senderName,
        currentBalanceMinor,
      );

      // Extract source event time (CBE doesn't include timestamp typically)
      final sourceEventTime = _extractDateTime(normalized);

      // SUCCESS
      return ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: providerId,
        amountMinor: amountMinor,
        senderName: senderName,
        receiverAccount: receiverAccount,
        currentBalanceMinor: currentBalanceMinor,
        referenceId: refResult.referenceId,
        referenceType: refResult.type,
        sourceEventTime: sourceEventTime, // Likely null for CBE
        notificationReceivedAt: notificationReceivedAt, // Android timestamp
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
        notificationReceivedAt: notificationReceivedAt,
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
  /// CBE Patterns:
  /// - "ETB 150.00" → 15000
  /// - "ETB 206.33" → 20633
  /// - "ETB1,234.56" → 123456
  ///
  /// Amharic (prepared but UNVERIFIED):
  /// - "ብር 150.00" → 15000
  ///
  /// Rule 1: NEVER use double for money calculations
  int? _extractAmount(String text) {
    // Rule 2: Explicitly check for negative sign first
    if (text.contains(
      RegExp(r'-\s*\d+\.?\d*\s*(?:ETB|etb|ብር)', caseSensitive: false),
    )) {
      return null; // Reject negative amounts
    }

    // English patterns (CBE uses "ETB" prefix)
    final englishPatterns = [
      // "received ETB 150.00"
      RegExp(r'received\s+ETB\s*(\d[\d,]*\.?\d*)', caseSensitive: false),
      // "ETB 150.00" or "ETB150.00"
      RegExp(r'ETB\s*(\d[\d,]*\.?\d*)', caseSensitive: false),
    ];

    // Amharic patterns (prepared but UNVERIFIED)
    final amharicPatterns = [
      // "ተቀበሉ ብር 150.00"
      RegExp(r'ተቀበሉ\s+ብር\s*(\d[\d,]*\.?\d*)'),
      // "ብር 150.00"
      RegExp(r'ብር\s*(\d[\d,]*\.?\d*)'),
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
  /// - "150.00" → 15000
  /// - "206.33" → 20633
  /// - "1,234.56" → 123456
  ///
  /// Rule 1: Integer arithmetic only
  int? _parseAmountToMinor(String amountStr) {
    try {
      // Remove commas and separators
      var cleaned = amountStr.replaceAll(',', '').replaceAll('፣', '');

      // Rule 2: Reject negative amounts explicitly
      if (cleaned.contains('-')) return null;

      // Parse as double (only for conversion, not calculation)
      final amount = double.tryParse(cleaned);
      if (amount == null || amount <= 0) return null;

      // Validate reasonable range for retail business
      // PayBirr targets small/medium shops, cafes, restaurants
      // Maximum: 50,000 ETB = 5,000,000 minor units
      if (amount > 50000) return null;

      // Convert to minor units (cents)
      // Rule 1: Multiply by 100 and convert to int
      final amountMinor = (amount * 100).round();

      return amountMinor;
    } catch (e) {
      return null;
    }
  }

  /// Extract sender name from notification
  ///
  /// CBE Pattern:
  /// - "from account 1********0862 (Yeabsira Mesfin Liben)"
  ///
  /// Amharic (prepared but UNVERIFIED):
  /// - "ከሂሳብ 1********0862 (የአብስራ መስፍን ሊበን)"
  ///
  /// Rule 7: Unicode-safe (Amharic support)
  String? _extractSenderName(String text) {
    // English pattern: "from account ... (NAME)"
    final englishPattern = RegExp(
      r'from account\s+[\d\*]+\s*\(([^)]+)\)',
      caseSensitive: false,
    );

    final englishMatch = englishPattern.firstMatch(text);
    if (englishMatch != null) {
      return englishMatch.group(1)?.trim();
    }

    // Amharic pattern: "ከሂሳብ ... (NAME)" (UNVERIFIED)
    final amharicPattern = RegExp(r'ከሂሳብ\s+[\d\*]+\s*\(([^)]+)\)');

    final amharicMatch = amharicPattern.firstMatch(text);
    if (amharicMatch != null) {
      return amharicMatch.group(1)?.trim();
    }

    // Fallback: Try to extract any name in parentheses
    final fallbackPattern = RegExp(r'\(([A-Za-z\u1200-\u137F\s]+)\)');
    final fallbackMatch = fallbackPattern.firstMatch(text);
    if (fallbackMatch != null) {
      return fallbackMatch.group(1)?.trim();
    }

    return null;
  }

  /// Extract receiver/destination account
  ///
  /// This is the owner's account that received the payment
  ///
  /// CBE Pattern examples:
  /// - "to your account 1000******1234"
  /// - "your A/C 1000******5678 has been credited"
  ///
  /// IMPORTANT:
  /// - May be masked (e.g., "1000******1234")
  /// - May be absent (returns null)
  /// - Do NOT confuse with:
  ///   - amount numbers
  ///   - transaction reference
  ///   - payer phone
  ///   - current balance
  ///
  /// Rule 7: Unicode-safe (Amharic support if needed)
  String? _extractReceiverAccount(String text) {
    // English pattern: "to your account 1000******1234"
    // or "your A/C 1000******1234"
    final accountPatterns = [
      RegExp(r'to your account\s+(\d+\*+\d+)', caseSensitive: false),
      RegExp(r'your A/C\s+(\d+\*+\d+)', caseSensitive: false),
      RegExp(r'your account\s+(\d+\*+\d+)', caseSensitive: false),
    ];

    for (final pattern in accountPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final account = match.group(1)?.trim();
        if (account != null && account.isNotEmpty) {
          return account;
        }
      }
    }

    // Amharic pattern (if needed in future)
    // "የእርስዎ ሂሳብ 1000******1234"
    final amharicPattern = RegExp(r'የእርስዎ\s*ሂሳብ\s+(\d+\*+\d+)');
    final amharicMatch = amharicPattern.firstMatch(text);
    if (amharicMatch != null) {
      final account = amharicMatch.group(1)?.trim();
      if (account != null && account.isNotEmpty) {
        return account;
      }
    }

    return null;
  }

  /// Extract reference ID and determine type
  ///
  /// Priority:
  /// 1. Strong: v2 receipt hash (e.g., "v2-hfHCxzXA0hJeH7VIQTog")
  /// 2. Fallback: Deterministic fingerprint
  ///
  /// CRITICAL: v2 hash is STRONG reference (verified pattern)
  /// Rule: Same notification → same fingerprint (deterministic)
  /// Rule 5: Reference ID as primary key
  ///
  /// IMPORTANT: senderName is guaranteed non-null when this is called
  /// (validated in parse() method before calling this)
  ({String? referenceId, ReferenceType type}) _extractReferenceId(
    String text,
    int amountMinor,
    String senderName, // Non-nullable - validated before calling
    int? currentBalanceMinor,
  ) {
    // Try to extract v2 receipt hash (STRONG)
    // Pattern: https://mbreciept.cbe.com.et/v2-{hash}
    final v2Pattern = RegExp(
      r'mbreciept\.cbe\.com\.et/(v2-[A-Za-z0-9_-]+)',
      caseSensitive: false,
    );

    final v2Match = v2Pattern.firstMatch(text);
    if (v2Match != null) {
      final hash = v2Match.group(1);
      if (hash != null && hash.isNotEmpty && hash.startsWith('v2-')) {
        return (referenceId: hash, type: ReferenceType.strong);
      }
    }

    // Fallback: Generate deterministic fingerprint
    // Rule: Bank + Amount + Sender + Balance
    // CRITICAL: NO TIMESTAMP (same notification → same ID)
    //
    // ⚠️ COLLISION RISK WARNING:
    // If balance is missing or same sender makes multiple identical payments,
    // the fallback identity may collide:
    //   FALLBACK_cbe_15000_JOHN_DOE_0
    //   FALLBACK_cbe_15000_JOHN_DOE_0 (same sender, same amount, same day)
    //
    // This is INTENTIONAL - fallback identity is deterministic, NOT unique.
    // Task 2 Matching Logic MUST handle identical fallback candidates safely.
    //
    // DO NOT add DateTime.now() or timestamps to solve this - it breaks
    // deterministic parsing (same input must produce same output).
    //
    // Note: senderName is guaranteed non-null here (validated above)
    final cleanSender = senderName
        .replaceAll(RegExp(r'\s+'), '_')
        .toUpperCase();
    final balanceMinor = currentBalanceMinor ?? 0;

    // Generate deterministic fallback identity
    final fallbackId =
        'FALLBACK_${providerId}_${amountMinor}_${cleanSender}_$balanceMinor';

    return (referenceId: fallbackId, type: ReferenceType.fallback);
  }

  /// Extract current balance
  ///
  /// CBE Pattern:
  /// - "Your current balance is ETB206.33"
  ///
  /// Amharic (prepared but UNVERIFIED):
  /// - "የእርስዎ ቀሪ ሂሳብ ብር206.33"
  int? _extractBalance(String text) {
    final patterns = [
      // English: "current balance is ETB206.33"
      RegExp(r'current balance is ETB\s*([\d,]+\.?\d*)', caseSensitive: false),
      // "balance is 500.00" (without ETB)
      RegExp(r'balance is\s+([\d,]+\.?\d*)', caseSensitive: false),
      RegExp(r'balance[:\s]+ETB\s*([\d,]+\.?\d*)', caseSensitive: false),
      // Amharic: "ቀሪ ሂሳብ ብር..." (UNVERIFIED)
      RegExp(r'ቀሪ\s*ሂሳብ\s*ብር\s*([\d,]+\.?\d*)'),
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
  /// CBE typically does NOT include timestamp in notifications
  ///
  /// Returns:
  /// - DateTime if found (rare)
  /// - null if no date (typical for CBE)
  ///
  /// CRITICAL: sourceEventTime vs createdAt distinction
  /// - sourceEventTime: When payment actually happened (from bank)
  /// - createdAt: When parser processed notification (DateTime.now())
  DateTime? _extractDateTime(String text) {
    // CBE notifications don't typically include timestamps
    // If pattern found in future, implement here

    // English date pattern (if ever present)
    final datePattern = RegExp(r'(\d{1,2})[/-](\d{1,2})[/-](\d{4})');

    final match = datePattern.firstMatch(text);
    if (match != null) {
      try {
        final day = int.parse(match.group(1)!);
        final month = int.parse(match.group(2)!);
        final year = int.parse(match.group(3)!);

        return DateTime(year, month, day);
      } catch (e) {
        return null;
      }
    }

    // No timestamp found - return null
    return null;
  }
}
