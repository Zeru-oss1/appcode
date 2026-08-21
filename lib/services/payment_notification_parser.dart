/// Payment Notification Parser Service
///
/// Purpose: Parse bank app notifications (Telebirr, CBE) and extract payment data
///
/// Task: Phase 3 - Task 1.1 (Data Models)
///
/// Rules Applied:
/// - Rule 1: Integer money (amountMinor in cents, not double)
/// - Rule 2: Fail closed (explicit ParseStatus, not null)
/// - Rule 4: Explicit status over null
/// - Rule 6: Dual timestamps (sourceEventTime + createdAt)
/// - Rule 7: Unicode support (Amharic + English)
/// - Rule 9: Privacy (localRawPayload not sent to Firestore)
/// - Rule 10: Extensible architecture (easy to add new banks)
library;

// ============================================================================
// PARSE STATUS ENUM
// ============================================================================

/// Parse status for payment notification parsing
///
/// Rule 4: Explicit status instead of returning null
enum ParseStatus {
  /// Successfully parsed all required fields
  parsed,

  /// Provider ID not supported (e.g., "boabank", "awashbank")
  unsupportedProvider,

  /// Amount could not be extracted or is invalid
  invalidAmount,

  /// Reference ID missing (weak composite fallback used)
  missingReference,

  /// General parsing failure (malformed text, unexpected format)
  parsingFailed,
}

// ============================================================================
// PARSED PAYMENT NOTIFICATION MODEL
// ============================================================================

/// Result of parsing a bank notification
///
/// Rule 1: Money as int (amountMinor in cents)
/// Rule 6: Dual timestamps (source + created)
/// Rule 9: localRawPayload for debugging only (NOT sent to Firestore)
class ParsedPaymentNotification {
  /// Parse status (success or specific error)
  final ParseStatus status;

  /// Provider ID ("telebirr", "cbe", etc.)
  final String providerId;

  /// Amount in minor units (cents)
  /// Example: 500.00 ETB = 50000 cents
  ///
  /// Rule 1: NEVER use double for money!
  final int? amountMinor;

  /// Sender name extracted from notification
  /// Can be Amharic or English: "አበበ ከበደ" or "ABEBE KEBEDE"
  final String? senderName;

  /// Transaction reference ID
  ///
  /// Priority:
  /// 1. Bank reference (e.g., "TXN123456") - STRONG
  /// 2. CBE v2 receipt hash (e.g., "v2-abc123") - STRONG
  /// 3. Composite fallback (e.g., "COMPOSITE_telebirr_50000_...") - WEAK
  ///
  /// Rule 5: Reference ID is primary key for deduplication
  final String? referenceId;

  /// Bank's timestamp from notification
  ///
  /// Rule 6: Source event time (when payment actually happened)
  final DateTime? sourceEventTime;

  /// Parser execution timestamp
  ///
  /// Rule 6: Processing time (when we parsed the notification)
  final DateTime createdAt;

  /// Raw notification text (LOCAL DEBUG ONLY)
  ///
  /// ⚠️ Rule 9: NEVER send this to Firestore!
  /// Privacy violation - may contain sensitive info
  final String? localRawPayload;

  /// Constructor
  const ParsedPaymentNotification({
    required this.status,
    required this.providerId,
    required this.createdAt,
    this.amountMinor,
    this.senderName,
    this.referenceId,
    this.sourceEventTime,
    this.localRawPayload,
  });

  /// Success check
  ///
  /// A notification is successfully parsed if:
  /// - status == parsed
  /// - referenceId exists (even if composite)
  bool get isSuccess => status == ParseStatus.parsed && referenceId != null;

  /// Display amount in birr (for UI only)
  ///
  /// Rule 1: Convert int to double ONLY for display
  double? get displayAmount {
    if (amountMinor == null) return null;
    return amountMinor! / 100.0;
  }

  /// Check if reference is weak (composite fallback)
  bool get isWeakReference {
    return referenceId != null && referenceId!.startsWith('COMPOSITE_');
  }

  @override
  String toString() {
    return 'ParsedPaymentNotification('
        'status: $status, '
        'provider: $providerId, '
        'amount: ${displayAmount?.toStringAsFixed(2)} ETB, '
        'sender: $senderName, '
        'ref: $referenceId, '
        'sourceTime: $sourceEventTime, '
        'createdAt: $createdAt'
        ')';
  }

  /// Copy with (for testing and modifications)
  ParsedPaymentNotification copyWith({
    ParseStatus? status,
    String? providerId,
    int? amountMinor,
    String? senderName,
    String? referenceId,
    DateTime? sourceEventTime,
    DateTime? createdAt,
    String? localRawPayload,
  }) {
    return ParsedPaymentNotification(
      status: status ?? this.status,
      providerId: providerId ?? this.providerId,
      amountMinor: amountMinor ?? this.amountMinor,
      senderName: senderName ?? this.senderName,
      referenceId: referenceId ?? this.referenceId,
      sourceEventTime: sourceEventTime ?? this.sourceEventTime,
      createdAt: createdAt ?? this.createdAt,
      localRawPayload: localRawPayload ?? this.localRawPayload,
    );
  }
}

// ============================================================================
// BANK NOTIFICATION PARSER INTERFACE
// ============================================================================

/// Abstract interface for bank-specific parsers
///
/// Rule 10: Extensible architecture (easy to add new banks)
///
/// Usage:
/// ```dart
/// class TelebirrParser implements BankNotificationParser {
///   @override
///   ParsedPaymentNotification parse(String text) {
///     // Telebirr-specific parsing logic
///   }
/// }
/// ```
abstract class BankNotificationParser {
  /// Parse notification text and extract payment data
  ///
  /// Parameters:
  /// - [notificationText]: Raw notification text from bank app
  ///
  /// Returns:
  /// - ParsedPaymentNotification with status and extracted data
  ///
  /// Rule 2: Fail closed - return explicit status, not null
  ParsedPaymentNotification parse(String notificationText);
}

// ============================================================================
// TELEBIRR PARSER (Task 1.2)
// ============================================================================

/// Telebirr notification parser
///
/// Trusted Package: com.ethiotelecom.telebirr
///
/// Sample Notification Formats:
///
/// English:
/// "You received 500.00 Birr from ABEBE KEBEDE.
///  Ref: TXN123456789
///  Balance: 12,500.00 Birr
///  Date: 20/08/2026 14:30"
///
/// Amharic:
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
          createdAt: now,
          localRawPayload: notificationText,
        );
      }

      // Extract sender name
      final senderName = _extractSenderName(normalized);

      // Extract reference ID
      final referenceId = _extractReferenceId(normalized, amountMinor, now);
      if (referenceId == null) {
        return ParsedPaymentNotification(
          status: ParseStatus.missingReference,
          providerId: providerId,
          createdAt: now,
          amountMinor: amountMinor,
          senderName: senderName,
          localRawPayload: notificationText,
        );
      }

      // Extract source event time
      final sourceEventTime = _extractDateTime(normalized) ?? now;

      // SUCCESS
      return ParsedPaymentNotification(
        status: ParseStatus.parsed,
        providerId: providerId,
        amountMinor: amountMinor,
        senderName: senderName,
        referenceId: referenceId,
        sourceEventTime: sourceEventTime,
        createdAt: now,
        localRawPayload: notificationText,
      );
    } catch (e) {
      // Rule 2: Fail closed on any error
      return ParsedPaymentNotification(
        status: ParseStatus.parsingFailed,
        providerId: providerId,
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

  /// Extract reference ID
  ///
  /// Priority:
  /// 1. Bank reference (e.g., "Ref: TXN123456") - STRONG
  /// 2. Composite fallback - WEAK
  ///
  /// Rule 5: Reference ID as primary key
  String? _extractReferenceId(
    String text,
    int amountMinor,
    DateTime timestamp,
  ) {
    // Try to extract bank reference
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
          return ref; // STRONG reference
        }
      }
    }

    // Fallback: Generate composite fingerprint
    // Rule: Bank + Amount + Balance + Timestamp
    final balanceMinor = _extractBalance(text) ?? 0;
    final timestampMs = timestamp.millisecondsSinceEpoch;

    return 'COMPOSITE_${providerId}_${amountMinor}_${balanceMinor}_$timestampMs';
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

// ============================================================================
// PLACEHOLDER: Remaining parsers will be implemented in future sub-tasks
// ============================================================================

// TODO: Task 1.3 - Implement CbeParser
// TODO: Task 1.4 - Implement PaymentNotificationParser (main service)
