import '../models/payment_models.dart';

/// SMS Parser Service - Parse bank SMS messages to extract payment information
/// ═══════════════════════════════════════════════════════════════════════════
/// Supported Banks:
///   - Telebirr (ቴሌብር)
///   - CBE (Commercial Bank of Ethiopia)
///   - Awash Bank (future)
///   - Dashen Bank (future)
/// ═══════════════════════════════════════════════════════════════════════════

class SmsParserService {
  SmsParserService._(); // Private constructor - static class only

  /// Parse SMS message and extract payment information
  /// Returns ParsedSms if successful, null if SMS is not a payment message
  static ParsedSms? parse(String smsText, String senderAddress) {
    // Try each bank parser
    final parsers = [
      _parseTelebirr,
      _parseCBE,
      _parseAwash,
      _parseDashen,
    ];

    for (final parser in parsers) {
      final result = parser(smsText, senderAddress);
      if (result != null) return result;
    }

    return null; // Not a payment SMS
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TELEBIRR PARSER
  // ═══════════════════════════════════════════════════════════════════════════

  /// Parse Telebirr SMS
  /// 
  /// Example SMS formats:
  /// 1. "You have received ETB 500.00 from ABEBE KEBEDE (0912345678) on 15/01/2025 at 14:30. Ref: TBR123456789. Your new balance is ETB 1,500.00"
  /// 2. "ETB 500.00 received from ABEBE KEBEDE (0912345678). Ref: TBR123456789"
  /// 3. "Confirmed: ETB 500.00 from ABEBE KEBEDE. Transaction ID: TBR123456789"
  static ParsedSms? _parseTelebirr(String sms, String sender) {
    // Check if sender is Telebirr
    if (!_isTelebirrSender(sender)) return null;

    final smsLower = sms.toLowerCase();

    // Must contain "received" or "from" keywords
    if (!smsLower.contains('received') && !smsLower.contains('from')) {
      return null;
    }

    // Extract amount (ETB followed by number)
    final amountMatch = RegExp(
      r'etb\s*(\d{1,3}(?:,\d{3})*(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(sms);

    if (amountMatch == null) return null;

    final amountStr = amountMatch.group(1)!.replaceAll(',', '');
    final amountBirr = double.tryParse(amountStr);
    if (amountBirr == null || amountBirr <= 0) return null;

    // Extract sender name
    // Pattern: "from NAME (phone)" or "from NAME."
    final nameMatch = RegExp(
      r'from\s+([A-Z][A-Z\s]+?)(?:\s*\(|\s*\.|\s+Ref:)',
      caseSensitive: false,
    ).firstMatch(sms);

    final senderName = nameMatch?.group(1)?.trim() ?? 'Unknown Sender';

    // Extract reference ID
    // Pattern: "Ref: TBR..." or "Transaction ID: TBR..." or "ID: TBR..."
    final refMatch = RegExp(
      r'(?:Ref:|Transaction ID:|ID:)\s*([A-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(sms);

    final referenceId = refMatch?.group(1) ?? _generateFallbackRef(sms);

    // Extract timestamp (if available)
    // Pattern: "on 15/01/2025 at 14:30" or "15/01/2025 14:30"
    final dateMatch = RegExp(
      r'(?:on\s+)?(\d{1,2}/\d{1,2}/\d{4})\s+(?:at\s+)?(\d{1,2}:\d{2})',
      caseSensitive: false,
    ).firstMatch(sms);

    DateTime? timestamp;
    if (dateMatch != null) {
      timestamp = _parseDateTime(dateMatch.group(1)!, dateMatch.group(2)!);
    }

    return ParsedSms(
      bank: BankProvider.telebirr,
      amountCents: (amountBirr * 100).round(),
      senderName: senderName,
      referenceId: referenceId,
      timestamp: timestamp ?? DateTime.now(),
      rawSms: sms,
    );
  }

  /// Check if sender is Telebirr
  static bool _isTelebirrSender(String sender) {
    final senderLower = sender.toLowerCase();
    return senderLower.contains('telebirr') ||
        senderLower.contains('ethiotelecom') ||
        sender == '127' || // Short code
        sender.startsWith('251'); // Ethiopia prefix
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CBE (Commercial Bank of Ethiopia) PARSER
  // ═══════════════════════════════════════════════════════════════════════════

  /// Parse CBE SMS
  /// 
  /// Example SMS formats:
  /// 1. "Acct ****1234 CR ETB 500.00 from ABEBE KEBEDE 15Jan25 14:30 Ref:CBE987654321 Bal:ETB 1,500.00"
  /// 2. "Your account ****1234 has been credited with ETB 500.00 from ABEBE KEBEDE. Reference: CBE987654321"
  /// 3. "Deposit: ETB 500.00 from ABEBE KEBEDE. Acct: ****1234. Ref: CBE987654321"
  static ParsedSms? _parseCBE(String sms, String sender) {
    // Check if sender is CBE
    if (!_isCBESender(sender)) return null;

    final smsLower = sms.toLowerCase();

    // Must contain "cr" (credit) or "credited" or "deposit"
    if (!smsLower.contains('cr') &&
        !smsLower.contains('credited') &&
        !smsLower.contains('deposit')) {
      return null;
    }

    // Extract amount (ETB followed by number)
    final amountMatch = RegExp(
      r'etb\s*(\d{1,3}(?:,\d{3})*(?:\.\d{2})?)',
      caseSensitive: false,
    ).firstMatch(sms);

    if (amountMatch == null) return null;

    final amountStr = amountMatch.group(1)!.replaceAll(',', '');
    final amountBirr = double.tryParse(amountStr);
    if (amountBirr == null || amountBirr <= 0) return null;

    // Extract sender name
    // Pattern: "from NAME" or "NAME deposited"
    final nameMatch = RegExp(
      r'from\s+([A-Z][A-Z\s]+?)(?:\s+\d|\.|\s+Ref:)',
      caseSensitive: false,
    ).firstMatch(sms);

    final senderName = nameMatch?.group(1)?.trim() ?? 'Unknown Sender';

    // Extract reference ID
    // Pattern: "Ref:CBE..." or "Reference: CBE..."
    final refMatch = RegExp(
      r'(?:Ref:|Reference:)\s*([A-Z0-9]+)',
      caseSensitive: false,
    ).firstMatch(sms);

    final referenceId = refMatch?.group(1) ?? _generateFallbackRef(sms);

    // Extract timestamp (CBE format: 15Jan25 14:30)
    final dateMatch = RegExp(
      r'(\d{1,2}[A-Za-z]{3}\d{2})\s+(\d{1,2}:\d{2})',
      caseSensitive: false,
    ).firstMatch(sms);

    DateTime? timestamp;
    if (dateMatch != null) {
      timestamp = _parseCBEDateTime(dateMatch.group(1)!, dateMatch.group(2)!);
    }

    return ParsedSms(
      bank: BankProvider.cbe,
      amountCents: (amountBirr * 100).round(),
      senderName: senderName,
      referenceId: referenceId,
      timestamp: timestamp ?? DateTime.now(),
      rawSms: sms,
    );
  }

  /// Check if sender is CBE
  static bool _isCBESender(String sender) {
    final senderLower = sender.toLowerCase();
    return senderLower.contains('cbe') ||
        senderLower.contains('commercial bank') ||
        sender == '944' || // CBE short code
        sender.startsWith('8944'); // CBE full number
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // AWASH BANK PARSER (Future)
  // ═══════════════════════════════════════════════════════════════════════════

  static ParsedSms? _parseAwash(String sms, String sender) {
    // TODO: Implement Awash Bank SMS parser
    // Sender check: contains "awash" or short code "8608"
    return null;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DASHEN BANK PARSER (Future)
  // ═══════════════════════════════════════════════════════════════════════════

  static ParsedSms? _parseDashen(String sms, String sender) {
    // TODO: Implement Dashen Bank SMS parser
    // Sender check: contains "dashen" or short code "8585"
    return null;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // HELPER METHODS
  // ═══════════════════════════════════════════════════════════════════════════

  /// Parse date/time from "15/01/2025" and "14:30"
  static DateTime? _parseDateTime(String dateStr, String timeStr) {
    try {
      // Parse date: 15/01/2025
      final dateParts = dateStr.split('/');
      if (dateParts.length != 3) return null;

      final day = int.parse(dateParts[0]);
      final month = int.parse(dateParts[1]);
      final year = int.parse(dateParts[2]);

      // Parse time: 14:30
      final timeParts = timeStr.split(':');
      if (timeParts.length != 2) return null;

      final hour = int.parse(timeParts[0]);
      final minute = int.parse(timeParts[1]);

      return DateTime(year, month, day, hour, minute);
    } catch (e) {
      return null;
    }
  }

  /// Parse CBE date format: "15Jan25 14:30"
  static DateTime? _parseCBEDateTime(String dateStr, String timeStr) {
    try {
      // Parse date: 15Jan25
      final dayMatch = RegExp(r'^(\d{1,2})').firstMatch(dateStr);
      final monthMatch = RegExp(r'([A-Za-z]{3})').firstMatch(dateStr);
      final yearMatch = RegExp(r'(\d{2})$').firstMatch(dateStr);

      if (dayMatch == null || monthMatch == null || yearMatch == null) {
        return null;
      }

      final day = int.parse(dayMatch.group(1)!);
      final monthStr = monthMatch.group(1)!.toLowerCase();
      final yearShort = int.parse(yearMatch.group(1)!);
      final year = 2000 + yearShort; // 25 → 2025

      // Month name to number
      final monthMap = {
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };

      final month = monthMap[monthStr];
      if (month == null) return null;

      // Parse time: 14:30
      final timeParts = timeStr.split(':');
      if (timeParts.length != 2) return null;

      final hour = int.parse(timeParts[0]);
      final minute = int.parse(timeParts[1]);

      return DateTime(year, month, day, hour, minute);
    } catch (e) {
      return null;
    }
  }

  /// Generate fallback reference ID from SMS hash
  static String _generateFallbackRef(String sms) {
    // Use SMS hash as reference (to ensure uniqueness)
    final hash = sms.hashCode.abs().toString().padLeft(10, '0');
    return 'REF$hash';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // VALIDATION
  // ═══════════════════════════════════════════════════════════════════════════

  /// Check if SMS is a payment notification (from any bank)
  static bool isPaymentSms(String sms, String sender) {
    return parse(sms, sender) != null;
  }

  /// Extract bank from sender
  static BankProvider? detectBank(String sender) {
    if (_isTelebirrSender(sender)) return BankProvider.telebirr;
    if (_isCBESender(sender)) return BankProvider.cbe;
    return null;
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// PARSED SMS RESULT
// ═══════════════════════════════════════════════════════════════════════════

/// Result of SMS parsing
class ParsedSms {
  final BankProvider bank;
  final int amountCents; // ✅ INTEGER CENTS
  final String senderName;
  final String referenceId;
  final DateTime timestamp;
  final String rawSms;

  ParsedSms({
    required this.bank,
    required this.amountCents,
    required this.senderName,
    required this.referenceId,
    required this.timestamp,
    required this.rawSms,
  });

  double get amountBirr => amountCents / 100.0;

  @override
  String toString() {
    return 'ParsedSms('
        'bank: ${bank.name}, '
        'amount: $amountBirr ETB, '
        'sender: $senderName, '
        'ref: $referenceId, '
        'time: $timestamp'
        ')';
  }

  /// Convert to PaymentEvent
  PaymentEvent toPaymentEvent({
    required String ownerUid,
    required String businessName,
  }) {
    return PaymentEvent.create(
      ownerUid: ownerUid,
      businessName: businessName,
      bank: bank,
      amountCents: amountCents,
      senderName: senderName,
      referenceId: referenceId,
      rawSmsText: rawSms,
      sourceEventTime: timestamp,
    );
  }
}
