/// Input validation and sanitization for security
class InputValidator {
  InputValidator._();

  // ─── Phone Number Validation ──────────────────────────────────────────────
  
  /// Validate Ethiopian phone number format
  /// Accepts: 9XXXXXXXX (9 digits) or 09XXXXXXXX (10 digits)
  static bool isValidEthiopianPhone(String phone) {
    if (phone.isEmpty) return false;
    
    // Remove whitespace
    phone = phone.trim();
    
    // Check format
    if (phone.startsWith('9') && phone.length == 9) {
      return _isNumeric(phone);
    } else if (phone.startsWith('0') && phone.length == 10) {
      return _isNumeric(phone);
    }
    
    return false;
  }

  /// Normalize phone to +251 format
  static String normalizePhone(String phone) {
    phone = phone.trim();
    final localPart = phone.startsWith('0') ? phone.substring(1) : phone;
    return '+251$localPart';
  }

  // ─── PIN Validation ───────────────────────────────────────────────────────
  
  /// Validate 4-digit PIN
  static bool isValidPin(String pin) {
    if (pin.length != 4) return false;
    return _isNumeric(pin);
  }

  /// Check if PIN is weak (e.g., 1234, 0000, 1111)
  static bool isWeakPin(String pin) {
    if (pin.length != 4) return true;
    
    // Sequential numbers
    if (pin == '0123' || pin == '1234' || pin == '2345' || 
        pin == '3456' || pin == '4567' || pin == '5678' || 
        pin == '6789' || pin == '7890') {
      return true;
    }
    
    // All same digits
    if (pin == '0000' || pin == '1111' || pin == '2222' || 
        pin == '3333' || pin == '4444' || pin == '5555' || 
        pin == '6666' || pin == '7777' || pin == '8888' || 
        pin == '9999') {
      return true;
    }
    
    return false;
  }

  // ─── Name Validation ──────────────────────────────────────────────────────
  
  /// Validate full name (min 2 chars, max 100 chars)
  static bool isValidName(String name) {
    name = name.trim();
    if (name.length < 2 || name.length > 100) return false;
    
    // Should contain at least one letter
    return name.contains(RegExp(r'[a-zA-Zα-ωΑ-Ω\u1200-\u137F]'));
  }

  /// Sanitize name input (remove potential XSS)
  static String sanitizeName(String name) {
    name = name.trim();
    // Remove HTML tags
    name = name.replaceAll(RegExp(r'<[^>]*>'), '');
    // Remove script tags
    name = name.replaceAll(RegExp(r'<script.*?</script>', caseSensitive: false), '');
    return name;
  }

  // ─── Business Name Validation ─────────────────────────────────────────────
  
  /// Validate business name (min 2 chars, max 100 chars)
  static bool isValidBusinessName(String name) {
    return isValidName(name);
  }

  /// Sanitize business name
  static String sanitizeBusinessName(String name) {
    return sanitizeName(name);
  }

  // ─── Amount Validation ────────────────────────────────────────────────────
  
  /// Validate payment amount
  static bool isValidAmount(String amount) {
    if (amount.isEmpty) return false;
    
    final value = double.tryParse(amount);
    if (value == null) return false;
    
    // Must be positive and reasonable (max 1 million birr)
    return value > 0 && value <= 1000000;
  }

  /// Parse and validate amount
  static double? parseAmount(String amount) {
    if (!isValidAmount(amount)) return null;
    return double.tryParse(amount);
  }

  // ─── General Text Validation ──────────────────────────────────────────────
  
  /// Sanitize general text input (remove XSS)
  static String sanitizeText(String text) {
    text = text.trim();
    // Remove HTML tags
    text = text.replaceAll(RegExp(r'<[^>]*>'), '');
    // Remove script tags
    text = text.replaceAll(RegExp(r'<script.*?</script>', caseSensitive: false), '');
    // Remove javascript: protocol
    text = text.replaceAll(RegExp(r'javascript:', caseSensitive: false), '');
    return text;
  }

  /// Check if text contains SQL injection patterns
  static bool containsSQLInjection(String text) {
    final sqlPatterns = [
      RegExp(r"('|(\\')|(;)|(--)|(\/\*)|(\*\/))", caseSensitive: false),
      RegExp(r'\b(SELECT|INSERT|UPDATE|DELETE|DROP|CREATE|ALTER|EXEC|EXECUTE)\b', caseSensitive: false),
    ];
    
    for (final pattern in sqlPatterns) {
      if (pattern.hasMatch(text)) return true;
    }
    
    return false;
  }

  /// Check if text contains XSS patterns
  static bool containsXSS(String text) {
    final xssPatterns = [
      RegExp(r'<script', caseSensitive: false),
      RegExp(r'javascript:', caseSensitive: false),
      RegExp(r'onerror\s*=', caseSensitive: false),
      RegExp(r'onload\s*=', caseSensitive: false),
      RegExp(r'onclick\s*=', caseSensitive: false),
    ];
    
    for (final pattern in xssPatterns) {
      if (pattern.hasMatch(text)) return true;
    }
    
    return false;
  }

  // ─── Helper Methods ───────────────────────────────────────────────────────
  
  static bool _isNumeric(String str) {
    return RegExp(r'^[0-9]+$').hasMatch(str);
  }

  /// Validate email format (for future use)
  static bool isValidEmail(String email) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(email);
  }

  // ─── Rate Limiting Helper ─────────────────────────────────────────────────
  
  static final Map<String, DateTime> _lastAttempts = {};
  
  /// Check if action is rate limited (prevents spam/brute force)
  /// Returns true if allowed, false if rate limited
  static bool checkRateLimit(String key, Duration cooldown) {
    final now = DateTime.now();
    final lastAttempt = _lastAttempts[key];
    
    if (lastAttempt != null) {
      final timePassed = now.difference(lastAttempt);
      if (timePassed < cooldown) {
        return false; // Rate limited
      }
    }
    
    _lastAttempts[key] = now;
    return true; // Allowed
  }

  /// Clear rate limit for a key
  static void clearRateLimit(String key) {
    _lastAttempts.remove(key);
  }

  /// Clear all rate limits
  static void clearAllRateLimits() {
    _lastAttempts.clear();
  }
}
