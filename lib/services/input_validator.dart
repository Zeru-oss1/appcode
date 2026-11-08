/// Input Validator Service - Centralized validation & sanitization
/// Prevents XSS, SQL injection, and ensures data quality
class InputValidator {
  InputValidator._(); // Private constructor - static class only

  // ============================================
  // PHONE NUMBER VALIDATION
  // ============================================

  /// Validate Ethiopian phone number
  /// Accepts: 0911234567 (10 digits) or 911234567 (9 digits)
  /// Returns: true if valid
  static bool isValidEthiopianPhone(String phone) {
    final cleaned = cleanPhone(phone);

    // Must be exactly 9 digits after cleaning
    if (cleaned.length != 9) return false;

    // Must start with 9 (Ethio telecom) or 7 (Safaricom, owner 2026-11-08;
    // login already accepts 07…)
    if (!cleaned.startsWith('9') && !cleaned.startsWith('7')) return false;

    // Must be all digits
    if (!RegExp(r'^\d{9}$').hasMatch(cleaned)) return false;

    return true;
  }

  /// Clean phone number - remove leading zeros and spaces
  /// "0911234567" → "911234567"
  /// " 91 123 4567 " → "911234567"
  static String cleanPhone(String phone) {
    // Remove spaces and hyphens
    String cleaned = phone.replaceAll(RegExp(r'[\s\-]'), '');

    // Remove leading zeros
    cleaned = cleaned.replaceAll(RegExp(r'^0+'), '');

    // Remove country code if present
    if (cleaned.startsWith('+251')) {
      cleaned = cleaned.substring(4);
    } else if (cleaned.startsWith('251')) {
      cleaned = cleaned.substring(3);
    }

    return cleaned;
  }

  /// Format phone for display
  /// "911234567" → "0911234567"
  static String formatPhone(String phone) {
    final cleaned = cleanPhone(phone);
    return cleaned.isEmpty ? '' : '0$cleaned';
  }

  /// Format phone for Firebase/Backend
  /// "0911234567" → "+251911234567"
  static String formatPhoneInternational(String phone) {
    final cleaned = cleanPhone(phone);
    return cleaned.isEmpty ? '' : '+251$cleaned';
  }

  // ============================================
  // NAME VALIDATION
  // ============================================

  /// Validate full name
  /// - Min 2 characters
  /// - Max 15 characters
  /// - Only letters, spaces, and basic punctuation
  static bool isValidName(String name) {
    final trimmed = name.trim();

    // Length check
    if (trimmed.length < 2 || trimmed.length > 50) return false;

    // Must contain at least one letter
    if (!RegExp(r'[a-zA-Z\u1200-\u137F]').hasMatch(trimmed)) return false;

    // Allow letters (English/Amharic), spaces, apostrophes, hyphens
    if (!RegExp(r"^[a-zA-Z\u1200-\u137F\s'\-\.]+$").hasMatch(trimmed)) {
      return false;
    }

    return true;
  }

  /// Sanitize name - remove dangerous characters
  /// Prevents XSS attacks
  static String sanitizeName(String name) {
    String cleaned = name.trim();

    // Remove HTML tags
    cleaned = cleaned.replaceAll(RegExp(r'<[^>]*>'), '');

    // Remove script-like patterns
    cleaned = cleaned.replaceAll(
      RegExp(r'<script.*?</script>', caseSensitive: false),
      '',
    );

    // Remove dangerous characters
    cleaned = cleaned.replaceAll(RegExp(r'''[<>&"']'''), '');

    // Limit length
    if (cleaned.length > 50) {
      cleaned = cleaned.substring(0, 50);
    }

    return cleaned;
  }

  // ============================================
  // BUSINESS NAME VALIDATION
  // ============================================

  /// Validate business name
  /// - Min 3 characters
  /// - Max 100 characters
  static bool isValidBusinessName(String name) {
    final trimmed = name.trim();

    // Length check
    if (trimmed.length < 3 || trimmed.length > 100) return false;

    // Must contain at least one alphanumeric character
    if (!RegExp(r'[a-zA-Z0-9\u1200-\u137F]').hasMatch(trimmed)) return false;

    return true;
  }

  /// Sanitize business name
  static String sanitizeBusinessName(String name) {
    String cleaned = name.trim();

    // Remove HTML tags
    cleaned = cleaned.replaceAll(RegExp(r'<[^>]*>'), '');

    // Remove script patterns
    cleaned = cleaned.replaceAll(
      RegExp(r'<script.*?</script>', caseSensitive: false),
      '',
    );

    // Remove most special characters but keep some common ones
    // Allow: letters, numbers, spaces, dash, apostrophe, ampersand
    cleaned = cleaned.replaceAll(
      RegExp(r"[^a-zA-Z0-9\u1200-\u137F\s'\-&]"),
      '',
    );

    // Limit length
    if (cleaned.length > 100) {
      cleaned = cleaned.substring(0, 100);
    }

    return cleaned;
  }

  // ============================================
  // AMOUNT VALIDATION
  // ============================================

  /// Validate payment amount
  /// - Min: 1 ETB
  /// - Max: 100,000 ETB
  /// - Must be positive number
  static bool isValidAmount(double amount) {
    // Must be positive
    if (amount <= 0) return false;

    // Maximum limit (100,000 ETB)
    if (amount > 100000) return false;

    // Check for reasonable decimal places (max 2)
    final str = amount.toString();
    if (str.contains('.')) {
      final decimals = str.split('.')[1];
      if (decimals.length > 2) return false;
    }

    return true;
  }

  /// Parse amount string to double
  /// Handles: "1000", "1,000", "1000.50"
  static double? parseAmount(String amountStr) {
    try {
      // Remove commas
      String cleaned = amountStr.replaceAll(',', '');

      // Remove spaces
      cleaned = cleaned.replaceAll(' ', '');

      // Parse
      return double.parse(cleaned);
    } catch (e) {
      return null; // Invalid number
    }
  }

  /// Format amount for display
  /// 1000 → "1,000.00"
  static String formatAmount(double amount) {
    return amount
        .toStringAsFixed(2)
        .replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
  }

  // ============================================
  // PIN VALIDATION
  // ============================================

  /// Validate PIN
  /// - Must be exactly 4 digits
  /// - No patterns like 1111, 1234, 4321
  static bool isValidPIN(String pin) {
    // Must be 4 digits
    if (pin.length != 4) return false;

    // Must be all digits
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) return false;

    // Check for weak patterns
    if (isWeakPIN(pin)) return false;

    return true;
  }

  /// Single source of truth for the "PIN must be exactly 4 digits" message.
  ///
  /// Used by Profile Setup, Create New PIN, Change PIN and Forgot/Recovery
  /// PIN so the format rule reads identically everywhere.
  static String pinLengthMessage({required bool isAmharic}) => isAmharic
      ? 'ሚስጥር ቁጥር 4 አሃዝ መሆን አለበት!'
      : 'PIN must be exactly 4 digits!';

  /// Single source of truth for the weak-PIN rejection message.
  ///
  /// Every screen that CREATES or CHANGES a PIN (Profile Setup, Create New
  /// PIN, Change PIN, Forgot/Recovery PIN) must show this exact text, so a
  /// user never sees a different rule depending on which screen they are on.
  /// Screens that merely VERIFY an EXISTING PIN never show it — an already
  /// established PIN is not re-validated against the weak-PIN rules.
  static String weakPinMessage({required bool isAmharic}) => isAmharic
      ? 'እባክዎ ሌላ ሚስጥር ቁጥር ይምረጡ! (ተራ ቁጥር ተመሳሳይ አይፈቀድም)'
      : 'Please choose a different PIN! (sequential or repeated digits not allowed)';

  /// Format-only PIN check: exactly 4 characters, digits only.
  ///
  /// Deliberately does NOT apply the weak-PIN rules — use this when the PIN
  /// being checked is an EXISTING one (login / recovery), and [isValidPIN]
  /// when a NEW PIN is being created.
  static bool hasValidPinFormat(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

  /// Check if PIN is weak (too simple)
  static bool isWeakPIN(String pin) {
    if (pin.length != 4) return true;

    // All same digit (1111, 2222, etc.)
    if (RegExp(r'^(\d)\1{3}$').hasMatch(pin)) return true;

    // Sequential ascending (1234, 2345, etc.)
    if (RegExp(r'^(0123|1234|2345|3456|4567|5678|6789)$').hasMatch(pin)) {
      return true;
    }

    // Sequential descending (4321, 3210, etc.)
    if (RegExp(r'^(9876|8765|7654|6543|5432|4321|3210)$').hasMatch(pin)) {
      return true;
    }

    return false;
  }

  // ============================================
  // GENERAL TEXT SANITIZATION
  // ============================================

  /// Sanitize general text input
  /// Prevents XSS and code injection
  static String sanitizeText(String text) {
    String cleaned = text.trim();

    // Remove HTML tags
    cleaned = cleaned.replaceAll(RegExp(r'<[^>]*>'), '');

    // Remove script patterns
    cleaned = cleaned.replaceAll(
      RegExp(r'<script.*?</script>', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'javascript:', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'on\w+\s*=', caseSensitive: false),
      '',
    );

    // Remove SQL injection patterns
    cleaned = cleaned.replaceAll(
      RegExp(r"""('\s*(OR|AND)\s*'|--|;|/\*|\*/)""", caseSensitive: false),
      '',
    );

    // Limit length to prevent DOS attacks
    if (cleaned.length > 1000) {
      cleaned = cleaned.substring(0, 1000);
    }

    return cleaned;
  }

  /// Check if text contains suspicious patterns
  static bool isSuspicious(String text) {
    // Check for script tags
    if (RegExp(r'<script', caseSensitive: false).hasMatch(text)) return true;

    // Check for SQL injection
    if (RegExp(
      r"""('\s*(OR|AND)\s*'|--|;)""",
      caseSensitive: false,
    ).hasMatch(text)) {
      return true;
    }

    // Check for JavaScript
    if (RegExp(r'javascript:', caseSensitive: false).hasMatch(text)) {
      return true;
    }

    // Check for event handlers
    if (RegExp(r'on\w+\s*=', caseSensitive: false).hasMatch(text)) return true;

    return false;
  }

  // ============================================
  // OTP VALIDATION
  // ============================================

  /// Validate OTP code
  /// - Must be exactly 6 digits
  static bool isValidOTP(String otp) {
    return RegExp(r'^\d{6}$').hasMatch(otp);
  }
}
