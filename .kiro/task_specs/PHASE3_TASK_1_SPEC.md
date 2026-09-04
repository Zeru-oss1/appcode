# Task 1: Payment Notification Parser Service

**Status:** Ready to implement
**Type:** Backend Service (Parser only)
**Dependencies:** None

---

## 🎯 Task 1 Scope (ይህ ብቻ ይሰራል)

### **የሚፈጠሩ Files:**
1. `lib/services/payment_notification_parser.dart` - Main parser service
2. `test/payment_notification_parser_test.dart` - Unit tests

### **የሚሰራው:**
1. ✅ Parse Telebirr notification text → Extract payment data
2. ✅ Parse CBE notification text → Extract payment data
3. ✅ Auto-detect bank from providerId (NOT from text content)
4. ✅ Return structured ParsedPaymentNotification with ParseStatus
5. ✅ Handle Amharic and English formats
6. ✅ Integer money handling (amountMinor in cents)
7. ✅ Extract reference ID or generate composite fallback
8. ✅ Robust date parsing (multiple formats)
9. ✅ Unit tests for happy path + edge cases

### **የማይሰራው (በሌላ Task):**
- ❌ NotificationListenerService (Task 5)
- ❌ Firebase Remote Config integration (Task 9 - new)
- ❌ Firestore saving (Task 2)
- ❌ Payment matching logic (Task 6)
- ❌ Anti-spoofing sender verification (Task 5)
- ❌ Deduplication logic (Task 2 - Firestore level)

---

## 📦 Data Model Contract

```dart
enum ParseStatus {
  parsed,                 // Successfully parsed
  unsupportedProvider,    // Unknown bank
  invalidAmount,          // Amount parsing failed
  missingReference,       // No reference ID found
  parsingFailed,          // General parsing error
}

class ParsedPaymentNotification {
  final ParseStatus status;
  final String providerId;           // "telebirr" or "cbe"
  final int? amountMinor;           // 500.00 ETB → 50000
  final String? senderName;          // "አበበ ከበደ" or "Abebe Kebede"
  final String? referenceId;         // Transaction reference
  final DateTime? sourceEventTime;   // Bank's timestamp
  final DateTime createdAt;          // Parser execution time
  final String? localRawPayload;     // DEBUG ONLY - NOT sent to Firestore

  bool get isSuccess => 
    status == ParseStatus.parsed && 
    referenceId != null;
}
```

---

## 🏗️ Architecture

### **Provider-Specific Parsers:**
```dart
abstract class BankNotificationParser {
  ParsedPaymentNotification parse(String notificationText);
}

class TelebirrParser implements BankNotificationParser {
  @override
  ParsedPaymentNotification parse(String text) {
    // Telebirr-specific regex patterns
    // English: "You received 500.00 Birr from..."
    // Amharic: "500.00 ብር ተቀበሉ ከ..."
  }
}

class CbeParser implements BankNotificationParser {
  @override
  ParsedPaymentNotification parse(String text) {
    // CBE-specific patterns
    // Handle v2-xxxxxxx receipt URLs
    // Extract hash from receipt link
    // Fallback to composite ID if no link
  }
}

class PaymentNotificationParser {
  final Map<String, BankNotificationParser> _parsers = {
    'telebirr': TelebirrParser(),
    'cbe': CbeParser(),
  };

  ParsedPaymentNotification parse({
    required String providerId,
    required String notificationText,
  }) {
    final parser = _parsers[providerId.toLowerCase()];
    if (parser == null) {
      return ParsedPaymentNotification(
        status: ParseStatus.unsupportedProvider,
        providerId: providerId,
        createdAt: DateTime.now(),
      );
    }
    return parser.parse(notificationText);
  }
}
```

---

## 💰 Money Handling Rules

**❌ NEVER use double for money:**
```dart
// WRONG:
double amount = 500.00;  // Floating point errors!
```

**✅ ALWAYS use int (minor units):**
```dart
// CORRECT:
int amountMinor = 50000;  // 500.00 ETB = 50000 cents
double displayAmount = amountMinor / 100.0;  // For UI only
```

**Parsing Strategy:**
1. Extract amount string: "500.00" or "500"
2. Remove all non-numeric except one dot
3. Multiply by 100 and convert to int
4. If parsing fails → `ParseStatus.invalidAmount`

---

## 🔑 Reference ID Strategy

### **Priority 1: Bank Reference (Preferred)**
```
Telebirr: "Ref: TXN123456"
CBE: "Ref: CBE789012"
→ Use as-is for referenceId
```

### **Priority 2: CBE Receipt Hash**
```
CBE v2 link: "https://cbe.com/v2-abc123def"
→ Extract: "v2-abc123def"
→ Use as referenceId
```

### **Priority 3: Composite Fallback (WEAK)**
```
If no reference found:
referenceId = "COMPOSITE_${providerId}_${amountMinor}_${timestamp}_${senderHash}"

⚠️ Mark this as WEAK reference (not reliable for deduplication)
```

**Important:** Composite references are NOT safe for deduplication. Only real bank references guarantee uniqueness.

---

## 📅 Date/Time Parsing

### **Support Multiple Formats:**
```dart
// Telebirr English: "20/08/2026 14:30"
// Telebirr Amharic: "፳/፰/፪ሺ፲፮ ፪:፴"
// CBE: "20-Aug-2026"
// CBE: "2026-08-20T14:30:00"
```

### **Fallback Strategy:**
1. Try multiple DateTime parsers
2. If all fail, use `DateTime.now()` as sourceEventTime
3. Always set `createdAt = DateTime.now()`

### **Two Timestamps:**
- `sourceEventTime`: Bank's time (from notification)
- `createdAt`: Parser execution time (always now)

---

## 🌐 Localization Support

### **Amharic Regex Patterns:**
```dart
// Numbers in Amharic
final amharicNumbers = {
  '፩': '1', '፪': '2', '፫': '3', '፬': '4', '፭': '5',
  '፮': '6', '፯': '7', '፰': '8', '፱': '9', '፲': '10',
};

// Common Amharic phrases
final amharicPatterns = [
  r'ተቀበሉ',  // "received"
  r'ብር',      // "Birr"
  r'ከ\s+',    // "from"
];
```

### **Unicode Safety:**
- Use Unicode-aware regex
- Support mixed Amharic/Latin text
- Handle various whitespace characters

---

## 🧪 Unit Test Requirements

### **Minimum Test Cases:**
1. ✅ Valid Telebirr English notification
2. ✅ Valid Telebirr Amharic notification
3. ✅ Valid CBE notification with reference
4. ✅ Valid CBE notification with v2 receipt link
5. ✅ CBE notification without reference (composite fallback)
6. ✅ Invalid amount (non-numeric)
7. ✅ Missing sender name
8. ✅ Unsupported provider
9. ✅ Completely invalid text
10. ✅ Partial/truncated notification
11. ✅ Multiple whitespace variations
12. ✅ Different date formats
13. ✅ Zero/negative amounts
14. ✅ Extremely large amounts
15. ✅ Unicode/Amharic sender names

### **Test Structure:**
```dart
void main() {
  group('TelebirrParser', () {
    test('Parse valid English notification', () { });
    test('Parse valid Amharic notification', () { });
    test('Handle invalid amount', () { });
    // ...
  });

  group('CbeParser', () {
    test('Parse with reference ID', () { });
    test('Extract v2 receipt hash', () { });
    test('Generate composite fallback', () { });
    // ...
  });

  group('PaymentNotificationParser', () {
    test('Route to correct parser', () { });
    test('Handle unsupported provider', () { });
    // ...
  });
}
```

---

## 🚫 Out of Scope (NOT in Task 1)

### **These are handled in OTHER tasks:**

1. **Sender Verification (Task 5):**
   - Android package name validation
   - Anti-spoofing checks
   - NotificationListenerService integration

2. **Remote Config (Task 9 - NEW):**
   - Loading regex patterns from Firebase
   - Pattern versioning
   - Signature verification

3. **Deduplication (Task 2):**
   - Firestore reference checking
   - Idempotency logic

4. **Matching (Task 6):**
   - Linking to PaymentRequest
   - Fuzzy name matching
   - Confidence scoring

5. **Privacy (Task 2):**
   - NOT sending rawPayload to Firestore
   - Local-only debugging data

---

## ⚠️ Security Principles

### **Fail Closed:**
When uncertain → Return appropriate ParseStatus (NOT null)

```dart
// WRONG:
if (amount == null) return null;  // Ambiguous

// CORRECT:
if (amount == null) {
  return ParsedPaymentNotification(
    status: ParseStatus.invalidAmount,
    providerId: providerId,
    createdAt: DateTime.now(),
  );
}
```

### **No Guessing:**
- ❌ Don't guess amount if unclear
- ❌ Don't guess sender name from partial data
- ❌ Don't fabricate reference IDs
- ✅ Return explicit error status

### **Deterministic:**
Same input → Same output (always)

---

## 📝 Implementation Checklist

- [ ] Create `ParseStatus` enum
- [ ] Create `ParsedPaymentNotification` class
- [ ] Create `BankNotificationParser` interface
- [ ] Implement `TelebirrParser`
  - [ ] English regex patterns
  - [ ] Amharic regex patterns
  - [ ] Amount extraction (to int)
  - [ ] Sender name extraction
  - [ ] Reference ID extraction
  - [ ] Date parsing
- [ ] Implement `CbeParser`
  - [ ] Amount extraction
  - [ ] Sender name extraction
  - [ ] Reference ID extraction
  - [ ] v2 receipt hash extraction
  - [ ] Composite fallback generation
  - [ ] Date parsing
- [ ] Create `PaymentNotificationParser` main class
- [ ] Write comprehensive unit tests
- [ ] Document edge cases
- [ ] Code review checklist

---

**Estimated Time:** 2-3 hours
**Complexity:** Medium
**Dependencies:** None (pure Dart, no Firebase)
**Next Task:** Task 2 (Payment Request Model)
