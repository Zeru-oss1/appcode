# PayBirr Development Rules & Guidelines

**Purpose:** Core principles and rules that apply to ALL development work on PayBirr project.

> ⚠️ **Authority:** this file ranks **4th** — after [`MASTER_GUIDE.md`](MASTER_GUIDE.md), [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) and [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) (see `MASTER_GUIDE.md` §0.2). Known errors in this file are listed in `MASTER_GUIDE.md` §6.2.
>
> ⚙️ For **runtime behaviour** — online/offline, storage locations, sync states and recovery, identity lifecycle, logout, clear-data, uninstall, retention — read [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md). It is the authority for how Rules 9, 11, 18, 19, 20, 21, 22 and 24 are actually applied at runtime.

---

## 💰 Rule 1: Money Handling

### **NEVER use double for financial values**

**❌ FORBIDDEN:**
```dart
double amount = 500.00;
double total = price1 + price2;  // Floating point errors!
```

**✅ REQUIRED:**
```dart
int amountMinor = 50000;  // 500.00 ETB = 50000 cents
int total = amount1Minor + amount2Minor;  // Exact arithmetic
double displayAmount = amountMinor / 100.0;  // For UI display ONLY
```

**Rationale:** Floating point arithmetic has precision errors. Financial calculations must be exact.

**Applies to:**
- All payment amounts
- All balance calculations
- All monetary aggregations
- Database storage
- API responses

**Exception:** Display/UI formatting only (after integer calculation complete)

---

## 🔒 Rule 2: Security - Fail Closed

### **When uncertain, reject - never guess**

**Principle:** If you cannot verify something with certainty, reject it. Do not make assumptions.

**Examples:**

**❌ BAD:**
```dart
if (amount == null) {
  amount = 0.0;  // Guessing!
}
if (senderName == null) {
  senderName = "Unknown";  // Risky!
}
```

**✅ GOOD:**
```dart
if (amount == null) {
  return ParseStatus.invalidAmount;  // Explicit failure
}
if (referenceId == null) {
  return ParseStatus.missingReference;  // Clear error
}
```

**Applies to:**
- Payment parsing
- Data validation
- Permission checks
- Security decisions
- Financial operations

---

## 🎯 Rule 3: Deterministic Operations

### **Same input → Same output (always)**

**Principle:** Given identical inputs, a function must always produce identical outputs. No hidden state, no randomness in core logic.

**❌ BAD:**
```dart
String generateId() {
  return DateTime.now().toString();  // Different every time!
}
```

**✅ GOOD:**
```dart
String generateFallbackId(String provider, int amountMinor, String sender, int balanceMinor) {
  return "FALLBACK_${provider}_${amountMinor}_${sender}_${balanceMinor}";
}
```

**Applies to:**
- Parsers
- Validators
- Formatters
- ID generation (when using composite keys)
- Test data

**Exception:** Explicitly random operations (like OTP generation) where randomness is the requirement.

---

## 🗂️ Rule 4: Explicit Status over null

### **Return meaningful status enums, not null**

**❌ BAD:**
```dart
ParsedSms? parseSms(String text) {
  if (invalid) return null;  // Why null? What went wrong?
}
```

**✅ GOOD:**
```dart
ParsedPaymentNotification parseSms(String text) {
  if (unsupportedBank) {
    return ParsedPaymentNotification(
      status: ParseStatus.unsupportedProvider,
      // ...
    );
  }
  if (invalidAmount) {
    return ParsedPaymentNotification(
      status: ParseStatus.invalidAmount,
      // ...
    );
  }
}
```

**Rationale:** Explicit status makes debugging easier and prevents null pointer errors.

**Applies to:**
- All parsing operations
- All validation operations
- All state machines

---

## 🔑 Rule 5: Reference ID as Primary Key

### **Use bank transaction reference as unique identifier**

**Principle:** The bank's transaction reference is the source of truth for payment uniqueness.

**Priority Order:**
1. **Bank Reference** (e.g., "TXN123456") - STRONG, use for deduplication
2. **Receipt Hash** (e.g., "v2-abc123") - STRONG, extracted from URL
3. **Composite ID** (e.g., "COMPOSITE_telebirr_50000_...") - WEAK, fallback only

**⚠️ Important:**
- Composite IDs are NOT reliable for deduplication
- Only real bank references guarantee uniqueness
- Mark composite references as WEAK in data model

**Applies to:**
- Payment deduplication
- Database document IDs
- Payment matching logic

---

## 🕐 Rule 6: Dual Timestamps

### **Track both source event time and processing time**

**Required Fields:**
```dart
DateTime sourceEventTime;  // Bank's timestamp (from notification)
DateTime createdAt;         // Our processing time (now)
```

**Rationale:**
- Network delays can cause late notification delivery
- Owner's phone might be offline
- We need both for accurate reporting and TTL checks

**Applies to:**
- All payment events
- All notifications
- All time-sensitive records

---

## 🌐 Rule 7: Unicode and Localization

### **Support both Amharic and English throughout**

**Requirements:**
- All regex patterns must be Unicode-safe
- All string operations must handle Amharic characters
- All UI text must support both languages
- Sender names can contain any Unicode characters

**Testing:**
- Test with pure Amharic text
- Test with pure English text
- Test with mixed Amharic/English text
- Test with special characters and emojis

**Applies to:**
- All parsing logic
- All validation logic
- All UI components
- All database queries

---

## 🧪 Rule 8: Comprehensive Testing

### **Test beyond the happy path**

**Minimum Requirements:**
- ✅ Valid input (happy path)
- ✅ Invalid input (error cases)
- ✅ Edge cases (boundaries, empty, null)
- ✅ Locale variations (Amharic, English)
- ✅ Format variations (whitespace, punctuation)
- ✅ Extreme values (very large, zero, negative)
- ✅ Malformed data (truncated, corrupted)

**Applies to:**
- All services
- All parsers
- All validators
- All business logic

---

## 🚫 Rule 9: Privacy - Local Debug Data Only

### **Never send raw notification payload to Firestore**

**Principle:** Raw notification text may contain sensitive information.

**✅ ALLOWED:**
```dart
// Local debugging only
ParsedPaymentNotification(
  localRawPayload: notificationText,  // Stays on device
  // ...
);
```

**❌ FORBIDDEN:**
```dart
// Saving to Firestore
await firestore.collection('payments').add({
  'rawText': notificationText,  // NO! Privacy violation!
});
```

**Rationale:** User privacy, GDPR compliance, data minimization.

**Applies to:**
- Notification parsing
- Firestore writes
- API responses
- Logs (production)

---

## 🏗️ Rule 10: Extensible Architecture

### **Design for future bank additions**

**❌ BAD:**
```dart
if (bank == "telebirr") {
  // ...
} else if (bank == "cbe") {
  // ...
} else if (bank == "boa") {
  // ...
}
// Hard to extend!
```

**✅ GOOD:**
```dart
abstract class BankNotificationParser {
  ParsedPaymentNotification parse(String text);
}

class TelebirrParser implements BankNotificationParser { }
class CbeParser implements BankNotificationParser { }
class BoaParser implements BankNotificationParser { }

Map<String, BankNotificationParser> parsers = {
  'telebirr': TelebirrParser(),
  'cbe': CbeParser(),
  'boa': BoaParser(),  // Easy to add!
};
```

**Applies to:**
- Bank parsers
- Payment providers
- Any enumerated types that may grow

---

## ⏱️ Rule 11: Payment Request TTL

### **Payment requests expire after 30 minutes**

**Lifecycle:**
```
Created → 30 minutes → Expired
```

**Important:**
- Expired requests cannot be matched
- Old notifications should not auto-match expired requests
- Users must create new request if expired

**Applies to:**
- Payment request creation
- Payment matching logic
- UI display of requests

---

## 🔄 Rule 12: Remote Config for Regex Patterns

### **Bank parsing patterns must be updatable without app update**

**Future Architecture (Task 9):**
- Regex patterns stored in Firebase Remote Config
- Patterns digitally signed for security
- App validates signature before using pattern
- Allows fixing broken parsers without app redeployment

**Security:**
- ❌ Don't blindly execute any regex from server
- ✅ Validate signature (HMAC/RSA)
- ✅ Have sensible defaults (hardcoded fallback)
- ✅ Fail safely if remote config is compromised

**Applies to:**
- Telebirr parser patterns
- CBE parser patterns
- Future bank parsers

---

## 📋 Rule 13: Separation of Concerns

### **Keep parsing, matching, and verification separate**

**Three Distinct Phases:**

1. **Parsing (Task 1):** "What does this notification contain?"
   - Extract amount, sender, reference
   - Return structured data

2. **Matching (Task 6):** "Which PaymentRequest does this belong to?"
   - Compare amounts, times, names
   - Return match candidates

3. **Verification (Task 7):** "Is this the correct payment?"
   - Owner reviews and approves
   - Final decision

**Do NOT mix these phases!**

**Applies to:**
- Service architecture
- Class responsibilities
- Test organization

---

## 🎨 Rule 14: Code Style

### **Consistency and readability**

**Naming:**
- Classes: `PascalCase`
- Functions: `camelCase`
- Constants: `SCREAMING_SNAKE_CASE`
- Private: `_leadingUnderscore`

**Documentation:**
- All public APIs must have doc comments
- Complex logic must have inline comments
- All rules/decisions must be documented

**Structure:**
- One class per file (generally)
- Group related functionality
- Keep files under 500 lines when possible

---

## 🚨 Rule 15: Error Handling

### **Explicit error states, helpful messages**

**Requirements:**
- Use typed exceptions or status enums
- Include context in error messages
- Log errors with sufficient detail for debugging
- Show user-friendly messages in UI

**Example:**
```dart
try {
  final amount = parseAmount(text);
} catch (e) {
  return ParsedPaymentNotification(
    status: ParseStatus.invalidAmount,
    providerId: providerId,
    createdAt: DateTime.now(),
  );
}
```

---

## 📊 Rule 16: Data Validation

### **Validate at boundaries**

**Validation Points:**
- User input (UI forms)
- Parsing operations (notification text)
- Firestore writes (security rules)
- API responses (if applicable)

**Validation Rules:**
- Amounts: positive, non-zero, reasonable max
- Names: minimum length, valid characters
- Phone numbers: Ethiopian format
- Dates: valid range (not future dates for past events)

---

---

## 🏗️ Rule 17: Scalability - No Hot Documents

### **Independent document per record**

**❌ FORBIDDEN:**
```dart
// One document holding all payments
dailyPayments: {
  payments: [payment1, payment2, ...]  // Hot document!
}
```

**✅ REQUIRED:**
```dart
// Each payment is independent document
paymentEvents/{eventId}  // Separate document
paymentRequests/{requestId}  // Separate document
```

**Rationale:** 
- Concurrent writes cause contention
- Document size grows unbounded
- Scalability suffers
- Firebase costs increase

**Applies to:**
- PaymentEvent storage (Task 2)
- PaymentRequest storage (Task 2)
- All future collections

---

## 🏢 Rule 18: Business Isolation

### **Data must be partitioned by businessId**

**Structure:**
```
businesses/{businessId}/paymentEvents/{eventId}
businesses/{businessId}/paymentRequests/{requestId}
businesses/{businessId}/claims/{claimId}
```

**Security:**
- Users can ONLY access their own business data
- Cross-business reads/writes are FORBIDDEN
- Firestore rules enforce this isolation

**Rationale:** Security, scalability, data privacy

**Applies to:**
- All Firestore collections (Task 2+)
- Security rules (Task 3)
- Query design (all tasks)

---

## ⚡ Rule 19: Idempotency & Deduplication

### **Prevent duplicate payment events**

**Strategy:**
```dart
// Use provider reference as document ID
paymentEvents/{providerReferenceId}

// Same notification twice → Same doc ID → Firestore rejects duplicate
```

**Important:**
- ❌ Do NOT use amount + time for identity
- ✅ Use strong provider reference when available
- ✅ Handle weak composite references carefully

**Applies to:**
- PaymentEvent creation (Task 2)
- Firestore document ID strategy (Task 2)
- NotificationListener retry logic (Task 5)

---

## 📄 Rule 20: Pagination Required

### **Never load entire history at once**

**Pattern:**
```dart
// First page
.limit(20)

// Next page
.startAfterDocument(lastDoc).limit(20)
```

**UI Components:**
- Initial load (20 records)
- Load more button/infinite scroll
- Pull to refresh

**Rationale:** Memory efficiency, Firebase cost control

**Applies to:**
- Payment history screens (Task 4, Task 7)
- Any list view with potentially many items

---

## 👂 Rule 21: Listener Lifecycle Management

### **Open listeners only when truly needed**

**Requirements:**
- Open listener ONLY when real-time updates are essential
- Scope listener to specific business/user
- Close listener when screen disposes
- Do NOT leave listeners running indefinitely

**Example:**
```dart
StreamSubscription? _listener;

@override
void initState() {
  _listener = firestore
    .collection('businesses/$businessId/paymentEvents')
    .where('status', isEqualTo: 'pending')
    .snapshots()
    .listen(...);
}

@override
void dispose() {
  _listener?.cancel();  // REQUIRED!
  super.dispose();
}
```

**Applies to:**
- Real-time payment lists (Task 4, Task 7)
- All Firestore listeners

---

## 🔐 Rule 22: Employee Cannot Create PaymentEvent

### **Write architecture separation**

**Flow:**
```
Owner Notification
  ↓
NotificationListenerService
  ↓
PaymentNotificationParser (Task 1)
  ↓
Validation
  ↓
PaymentEvent created (owner device)
  ↓
Firestore
```

**Security:**
- Employee can create: PaymentRequest, Claim
- Employee CANNOT create: PaymentEvent
- Enforced by Firestore Security Rules (Task 3)

**Rationale:** Prevent fake payment injection

**Applies to:**
- Security rules (Task 3)
- UI permissions (Task 4)
- Backend architecture (all tasks)

---

## ⚔️ Rule 23: Concurrency-Safe Claims

### **Handle simultaneous claims atomically**

**Problem:**
Two employees claim same payment at same time

**Solution:**
- Use Firestore transactions or batch writes
- First claim wins
- Second claim gets "already claimed" error
- NO client-side timing assumptions

**Applies to:**
- Claim creation logic (Task 6)
- Conflict resolution (Task 7)

---

## 💸 Rule 24: Firebase Cost Control

### **Minimize unnecessary operations**

**Principles:**
- READ ONLY WHAT YOU NEED
- WRITE ONLY WHAT YOU NEED
- LISTEN ONLY WHEN NEEDED
- Use pagination (Rule 20)
- Close listeners (Rule 21)
- Avoid broad queries

**Cost Killers:**
- ❌ Reading entire collection
- ❌ Listener on every screen
- ❌ Duplicate writes
- ❌ Redundant documents

**Applies to:** All Firebase operations

---

## 🧪 Rule 25: Load Testing Required

### **Test with realistic concurrency**

**Before production, test:**
- 100+ businesses
- Multiple employees per business
- Simultaneous claims on same payment
- Simultaneous payment notifications
- Network failures and retries

**Look for:**
- Race conditions
- Duplicate events
- Permission bypasses
- Slow queries
- Listener explosions

**Applies to:** Pre-production phase (after Task 8)

---

## 🚀 Rule 26: Don't Overengineer V1

### **Start scalable, not enterprise**

**V1 Priorities:**
- ✅ Correct data model (independent docs)
- ✅ Security rules (business isolation)
- ✅ Idempotency (reference-based)
- ✅ Pagination (cursor-based)
- ✅ Listener management (proper lifecycle)
- ✅ Concurrency safety (atomic claims)

**V1 NOT Needed:**
- ❌ Custom backend (use Firestore)
- ❌ Microservices architecture
- ❌ Complex caching layers
- ❌ Message queues

**Rationale:** Build for 100 businesses first, not 10,000

---

**Last Updated:** 2026-08-22
**Version:** 2.1 (Added Payment Parser Requirements Reference)
**Status:** Active

---

## 🔗 Related Documentation

- **Payment Parser Requirements:** `.kiro/task_specs/PAYMENT_PARSER_REQUIREMENTS.md`
  - Real notification samples
  - Global business rules
  - Privacy boundary specifications
  - Premium bank architecture
  - Remote Config strategy
  - **🔴 MANDATORY READ before Task 1.4**


---

## 💵 Rule 27: Payment Amount Limits (V1)

### **Per-transaction amount validation**

**V1 LIMITS (Single Payment):**
- **Minimum:** 10 ETB (1,000 minor units)
- **Maximum:** 50,000 ETB (5,000,000 minor units)

**Rationale:** 
- Retail payment focus for V1
- Prevents micro-transaction spam (< 10 ETB)
- Prevents large wholesale transactions (> 50,000 ETB)
- Reduces fraud risk and compliance complexity

**Applies to:**
- Employee PaymentRequests (10 - 50,000 ETB)
- Owner PaymentEvents from SMS (10 - 50,000 ETB)
- Manual payment entries (10 - 50,000 ETB)

**Implementation:**
```dart
// Validation
const int minAmountMinor = 1000;      // 10 ETB
const int maxAmountMinor = 5000000;   // 50,000 ETB

if (amountMinor < minAmountMinor || amountMinor > maxAmountMinor) {
  return ParseStatus.invalidAmount;
}
```

**⚠️ IMPORTANT:** This is PER-TRANSACTION limit, NOT daily limit.
- Daily Limit (Rule 22): 20 events/day (Free) or 50 events/day (Premium)
- Per-Transaction Limit: 10 - 50,000 ETB per payment

**Firestore Rules Enforcement:**
```javascript
// Amount validation in payment_events creation
allow create: if request.resource.data.amountMinor >= 1000 &&
                 request.resource.data.amountMinor <= 5000000;
```

**Future (V2):**
- Wholesale tier: 50,000 - 500,000 ETB
- Enterprise tier: > 500,000 ETB with KYC/compliance

---
