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
  ParsedPaymentNotification parse(
    String notificationText, {
    DateTime? notificationReceivedAt,
  }) {
    final now = DateTime.now();

    try {
      // Normalize text (whitespace, newlines)
      final normalized = _normalizeText(notificationText);

      // CRITICAL BUSINESS RULE: Only INCOMING payments are revenue.
      // Telebirr also sends "You have transferred..." SMS when the owner's
      // OWN phone sends money out. That must never be recorded as a sale.
      if (_isOutgoingTransaction(normalized)) {
        return ParsedPaymentNotification(
          status: ParseStatus.notIncomingPayment,
          providerId: providerId,
          referenceType: ReferenceType.missing,
          createdAt: now,
          notificationReceivedAt: notificationReceivedAt,
          localRawPayload: notificationText,
        );
      }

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

      // Extract sender name
      final senderName = _extractSenderName(normalized);

      // CRITICAL BUSINESS RULE: SENDER IS MANDATORY
      // PayBirr retail payment notifications MUST have identifiable sender
      // If sender missing/empty → fail closed (ParseStatus.parsingFailed)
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
      // This is the owner's Telebirr account that received the payment
      final receiverAccount = _extractReceiverAccount(normalized);

      // Extract reference ID and type
      // CRITICAL: pass notificationReceivedAt so the fallback fingerprint
      // can use Android OS timestamp as a collision tiebreaker.
      final refResult = _extractReferenceId(
        normalized,
        amountMinor,
        notificationReceivedAt: notificationReceivedAt,
      );

      // Extract source event time (may be null if not in notification)
      final sourceEventTime = _extractDateTime(normalized);

      // SUCCESS
      return ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: providerId,
        amountMinor: amountMinor,
        senderName: senderName,
        receiverAccount: receiverAccount,
        referenceId: refResult.referenceId,
        referenceType: refResult.type,
        sourceEventTime: sourceEventTime, // Can be null!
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

  /// Detect OUTGOING transactions (money the owner's phone SENT, not received)
  ///
  /// Verified from real Telebirr SMS sample:
  /// "Dear Abebaw\nYou have transferred ETB 1.00 to Abebaw Abebe..."
  ///
  /// TODO: The Amharic equivalent of an outgoing-transfer SMS has not been
  /// observed yet - add its keyword(s) here once a real sample is captured.
  /// These must be rejected, never recorded as revenue.
  bool _isOutgoingTransaction(String text) {
    final lower = text.toLowerCase();
    return lower.contains('you have transferred') ||
        lower.contains('you transferred') ||
        lower.contains('transferred etb') ||
        lower.contains('transferred birr');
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
    //
    // VERIFIED (real Telebirr sample): amount can appear AFTER the
    // currency code too, e.g. "transferred ETB 1.00 to..." - so both
    // "amount birr/etb" and "birr/etb amount" orderings are supported.
    final englishPatterns = [
      RegExp(
        r'(?:received|deposit|credit)\s+(?:birr|etb)?\s*(\d[\d,]*\.?\d*)\s*(?:birr|etb)?',
        caseSensitive: false,
      ),
      RegExp(r'(\d[\d,]*\.?\d*)\s*(?:birr|etb)', caseSensitive: false),
      RegExp(r'(?:birr|etb)\s*(\d[\d,]*\.?\d*)', caseSensitive: false),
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

      // Validate reasonable range for retail business
      // PayBirr V1 targets small/medium shops, cafes, restaurants
      // Maximum: 50,000 ETB = 5,000,000 minor units (consistent across all banks)
      if (amount > 50000) return null; // Max 50,000 ETB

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
  /// - "from የሻለቃ አበበ ከበደ" → "የሻለቃ አበበ ከበደ" (Unicode support)
  /// - "received from JOHN የሻለቃ" → "JOHN የሻለቃ" (mixed)
  ///
  /// Rule 7: Unicode-safe (Amharic support)
  String? _extractSenderName(String text) {
    // English pattern with Unicode support: "from NAME" or "received from NAME"
    // Allow English letters, Amharic Unicode (\u1200-\u137F), spaces
    final englishPattern = RegExp(
      r'(?:received\s+)?from\s+([\u1200-\u137FA-Za-z\s]+?)(?:\.|Ref:|Reference:|Txn:|Balance:|Date:|\n|$)',
      caseSensitive: false,
    );

    final englishMatch = englishPattern.firstMatch(text);
    if (englishMatch != null) {
      final name = englishMatch.group(1)?.trim();
      if (name != null && name.isNotEmpty) {
        return name;
      }
    }

    // Amharic pattern: "ከ NAME"
    //
    // VERIFIED (real Telebirr sample): sender names may be written in
    // LATIN script even inside an Amharic-language SMS, e.g.
    // "ከ Abebaw Abebe(2519****1641) 1.00 ብር..."
    // so the character class must allow A-Za-z too, and stop right before
    // the masked-phone parenthesis "(".
    final amharicPattern = RegExp(
      r'ከ\s+([\u1200-\u137FA-Za-z\s]+?)(?:\(|መጣቀሻ|ቀሪ|ቀን|\n|$)',
    );

    final amharicMatch = amharicPattern.firstMatch(text);
    if (amharicMatch != null) {
      final name = amharicMatch.group(1)?.trim();
      if (name != null && name.isNotEmpty) {
        return name;
      }
    }

    return null;
  }

  /// Extract receiver/destination account
  ///
  /// This is the owner's Telebirr account that received the payment
  ///
  /// Telebirr Patterns (from real samples):
  /// - "to your telebirr Account 251900277951 - ABEBAW ABEBE MEKONNEN"
  /// - May include account name after dash
  ///
  /// IMPORTANT IDENTITY SEPARATION:
  /// - receiverAccount = owner's account (e.g., "251900277951")
  /// - senderPhone = payer's masked phone (e.g., "2519****8943")
  /// - These are DIFFERENT and must NOT be confused!
  ///
  /// CRITICAL:
  /// - Payer phone like "2519****8943" is NOT receiverAccount
  /// - Only extract account if it's clearly destination/receiver context
  ///
  /// Rule 7: Unicode-safe (Amharic support)
  String? _extractReceiverAccount(String text) {
    // English pattern: "to your telebirr Account {number}"
    // Must have "to your" or "your telebirr Account" context
    final accountPatterns = [
      RegExp(r'to your telebirr Account\s+(\d+)', caseSensitive: false),
      RegExp(r'your telebirr Account\s+(\d+)', caseSensitive: false),
    ];

    for (final pattern in accountPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final account = match.group(1)?.trim();
        // Verify it's not a masked phone (has asterisks)
        if (account != null && account.isNotEmpty && !account.contains('*')) {
          return account;
        }
      }
    }

    // Amharic pattern (if needed in future)
    // "ወደ እርስዎ ቴሌብር ሂሳብ 251900277951"
    final amharicPattern = RegExp(r'ቴሌብር\s*ሂሳብ\s+(\d{12,})');
    final amharicMatch = amharicPattern.firstMatch(text);
    if (amharicMatch != null) {
      final account = amharicMatch.group(1)?.trim();
      if (account != null && account.isNotEmpty && !account.contains('*')) {
        return account;
      }
    }

    return null;
  }

  /// Extract reference ID and determine type
  ///
  /// Priority:
  /// 1. Strong: Bank reference (e.g., "Ref: TXN123456", "ቁጥርዎ DI44GAXWVW")
  /// 2. Fallback: Deterministic fingerprint from notification fields
  ///
  /// FALLBACK FINGERPRINT FORMULA (v2 — collision-resistant):
  ///   FALLBACK_{provider}_{amountMinor}_{cleanSender}_{senderPhone}_{balance}_{receivedAtMs}
  ///
  /// WHY receivedAtMs IS SAFE TO INCLUDE:
  ///   - The Android `notificationReceivedAt` timestamp is set once by the OS
  ///     when the notification arrives; it never changes for that notification.
  ///   - Same notification object → same receivedAtMs → same fingerprint.
  ///   - Two DIFFERENT real-world payments that happen to share amount+sender
  ///     will arrive at different milliseconds → different fingerprints.
  ///   - This directly fixes the "two 1 ETB transfers from same person → same
  ///     fallback ID → second payment silently dropped" bug (2026-09-05 device
  ///     testing session).
  ///
  /// COLLISION RISK (residual, after this fix):
  ///   - Two notifications with identical amount + sender + balance + phone
  ///     that arrive within the SAME millisecond AND have no bank reference.
  ///   - Real-world probability: effectively zero for retail use.
  ///
  /// Rule 5: Reference ID as primary key for deduplication
  ({String? referenceId, ReferenceType type}) _extractReferenceId(
    String text,
    int amountMinor, {
    DateTime? notificationReceivedAt,
  }) {
    // Try to extract bank reference (STRONG)
    //
    // VERIFIED (real Telebirr sample 2026-09-05): the actual field label is
    // "የሂሳብ እንቅስቃሴ ቁጥርዎ DI44GAXWVW" (Amharic) /
    // "Your transaction number is DI44GAXWVW" (English),
    // not the assumed "ማጣቀሻ:" / "Ref:" labels.
    final refPatterns = [
      RegExp(r'Ref:\s*([A-Z0-9]+)', caseSensitive: false),
      RegExp(r'Reference:\s*([A-Z0-9]+)', caseSensitive: false),
      RegExp(r'ማጣቀሻ:\s*([A-Z0-9]+)'),
      RegExp(r'Txn:\s*([A-Z0-9]+)', caseSensitive: false),
      RegExp(r'transaction number is\s+([A-Z0-9]+)', caseSensitive: false),
      // VERIFIED real label (Amharic): "የሂሳብ እንቅስቃሴ ቁጥርዎ DI44GAXWVW"
      RegExp(r'ቁጥርዎ\s+([A-Z0-9]+)'),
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

    // ── FALLBACK FINGERPRINT (v2) ─────────────────────────────────────────
    // Build a collision-resistant deterministic ID from every distinguishing
    // field available in this notification.

    final senderName = _extractSenderName(text) ?? 'UNKNOWN';
    final balanceMinor = _extractBalance(text) ?? 0;

    // Extract sender's masked phone (e.g. "2519****1641") from Amharic SMS
    // format: "ከ Abebaw Abebe(2519****1641) ..."
    // This provides extra uniqueness when same person sends twice same amount.
    final senderPhone = _extractSenderPhone(text) ?? 'NOPHONE';

    // Clean sender name: spaces → underscores, uppercase for consistency.
    final cleanSender = senderName
        .replaceAll(RegExp(r'\s+'), '_')
        .toUpperCase();

    // Android notification received time in milliseconds.
    // NULL-safe: if not provided (e.g. in unit tests), use 0 — tests supply
    // the same value both times, so determinism is preserved.
    final receivedAtMs = notificationReceivedAt?.millisecondsSinceEpoch ?? 0;

    final fallbackId =
        'FALLBACK_${providerId}_${amountMinor}_${cleanSender}_${senderPhone}_${balanceMinor}_$receivedAtMs';

    return (referenceId: fallbackId, type: ReferenceType.fallback);
  }

  /// Extract sender's masked phone number from notification text
  ///
  /// Real Telebirr Amharic format (VERIFIED 2026-09-05):
  ///   "ከ Abebaw Abebe(2519****1641) 1.00 ብር ..."
  ///
  /// Returns the masked phone string (e.g. "2519****1641") to use as
  /// an additional tiebreaker in the fallback fingerprint.
  /// Returns null if not found (English SMS format may omit this).
  String? _extractSenderPhone(String text) {
    // Pattern: opening parenthesis, digits + asterisks + digits, closing paren
    final phonePattern = RegExp(r'\((2519[\d*]{8,12})\)');
    final match = phonePattern.firstMatch(text);
    if (match != null) {
      return match.group(1);
    }
    return null;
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
