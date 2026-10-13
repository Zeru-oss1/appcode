የባንክ ሚሴጆች እዚህ ይገኛሉ [orignal_sample_bank_message](bank_message_sample.md)

#🛑 PayBirr Payment Parser - Pre-Task 1.4 Requirements

**Created:** 2026-08-22  
**Status:** 🔴 MANDATORY - Read before Task 1.4  
**Purpose:** Source of truth for all payment notification parsing

---

## ⚠️ CRITICAL: Read This First

**Sub-Task 1.4 እስካልተጀመረ ድረስ ይህን document መሰረት አድርገህ ስራ።**

የሚቀይሩ requirements ሲኖሩ በዚህ document ላይ እንደ version history ያድርግ።

---

## 🎯 PayBirr Core Purpose

PayBirr is **NOT**:
- ❌ A wallet app
- ❌ A money transfer app
- ❌ A payment processor
- ❌ A banking app

PayBirr **IS**:
- ✅ Notification reader (Owner device only)
- ✅ Payment verification platform
- ✅ Owner-Employee collaboration tool
- ✅ Business notification sharing system

**What PayBirr does:**
1. Owner receives bank/Telebirr notification
2. Parser extracts: amount, sender, reference, time
3. Backend stores verified payment event
4. Employee gets **safe projection** (no balance, no account numbers)

**What PayBirr does NOT do:**
- ❌ Move money
- ❌ Store money
- ❌ Process payments
- ❌ Show owner's bank balance to employees

---

## 📊 Current Status

### ✅ Completed (As of 2026-08-23)

**Sub-Task 1.1: Data Models**
- ✅ ParseStatus enum
- ✅ ReferenceType enum
- ✅ ParsedPaymentNotification model
- ✅ 3 timestamp architecture
- ✅ receiverAccount field (NEW)

**Sub-Task 1.2: TelebirrParser**
- ✅ 47 tests passing (base)
- ✅ English support
- ✅ Amharic architecture
- ✅ Integer money (Rule 1)
- ✅ Fail closed (Rule 2)
- ✅ Receiver account extraction (NEW)

**Sub-Task 1.3: CbeParser**
- ✅ 55 tests passing (base + receiver account)
- ✅ English support (real sample)
- ✅ v2 hash extraction
- ✅ Amharic architecture
- ✅ Sender mandatory
- ✅ 50,000 ETB limit
- ✅ Receiver account extraction (NEW)

**Total:**
- ✅ 108/108 tests passing (+10 receiver account tests)
- ✅ flutter analyze clean
- ✅ Architecture audit complete
- ✅ Receiver account feature complete

### 🆕 Receiver Account Extraction (Added 2026-08-23)

**Purpose:** Extract owner's account identifier from notification

**Data Model:**
```dart
class ParsedPaymentNotification {
  final String? receiverAccount;  // OPTIONAL
  // ... other fields
}
```

**Identity Separation (CRITICAL):**
- `receiverAccount` = owner's account that received money
- `senderName` = payer who sent money  
- `payerPhone` = payer's phone (if present)
- These are DIFFERENT entities - never confuse them!

**Business Rules:**
- ✅ OPTIONAL field (null if not in notification)
- ✅ Sender remains MANDATORY
- ✅ May be masked (e.g., "1000******1234")
- ✅ May be full account number
- ❌ NOT extracted from amount, balance, reference
- ❌ NOT extracted from payer phone

**Privacy:**
- Owner's full account number stored in parsed record
- Employee projection TBD (may mask or omit)
- Never send full unmasked account to employee

**CBE Patterns:**
- "to your account 1000******1234"
- "your A/C 1000******5678"

**Telebirr Patterns:**
- "to your telebirr Account 251900277951"
- Must NOT extract payer phone like "2519****8943"

**Test Coverage:**
- ✅ 6 CBE receiver account tests
- ✅ 4 Telebirr receiver account tests
- ✅ Validates identity separation
- ✅ Validates optional nature

**Employee Display Rules (Added 2026-08-23):**

| Scenario | Parser Extracts | Employee Sees | Reason |
|----------|----------------|---------------|---------|
| **Bank-masked** | `1000******5463` | ✅ YES | Bank already masked (safe) |
| **Full account** | `1000012345463` | ❌ NO (mask first) | Privacy protection |
| **Not available** | `null` | ❌ NO | Not in notification |

**Why Employee May See Masked Account:**
- Business may have multiple accounts
- Employee needs to know which account received payment
- Bank-provided masked account is already protected
- Helps employee verify correct business account

**Critical Rules:**
- ✅ Show bank-masked account to employee (operational need)
- ❌ NEVER show full unmasked account to employee
- ❌ NEVER reconstruct or reveal full account
- ❌ NEVER fabricate account if missing

---

### 🌐 Offline-First Architecture (Added 2026-08-23)

**Critical Requirement:**
PayBirr CANNOT assume owner phone always has internet.

**Real-World Scenarios:**

**Scenario 1: Employee Online, Owner Offline**
```
Employee creates PaymentRequest → Firestore (has internet)
Owner phone offline → Request persists in Firestore
Owner reconnects → Request syncs → Matching proceeds
✅ Request NOT lost due to owner being offline
```

**Scenario 2: Owner Offline, Bank SMS Arrives**
```
Bank SMS arrives → Owner phone offline
Parse locally (no network) → Store in local database
Queue for sync → Internet returns
Sync to Firestore → Employee receives update
✅ Payment NOT lost due to temporary network failure
```

**Architecture Layers:**

1. **Local Processing (OFFLINE):**
   - SMS notification parsing (no network required)
   - Rule 17: Client-side processing
   
2. **Local Persistence:**
   - SQLite or similar local database
   - Store parsed PaymentEvents locally
   - Mark as "pending sync"
   
3. **Sync Queue:**
   - Queue events for Firebase upload
   - Retry with exponential backoff
   - Mark as "synced" when successful
   - Handle conflicts (idempotency)
   
4. **Connectivity Monitoring:**
   - Listen to network status changes
   - Auto-sync when internet available
   - Background sync when app closed

**Implementation Phases:**

| Phase | Feature | Status | Task |
|-------|---------|--------|------|
| **Local Parsing** | Parse without network | ✅ DONE | Task 1 |
| **NotificationListener** | Receive SMS | ⏳ TODO | Task 1.4 |
| **Local Storage** | SQLite persistence | ⏳ TODO | Task 2 |
| **Sync Queue** | Queue with retry | ⏳ TODO | Task 2 |
| **Connectivity** | Network monitoring | ⏳ TODO | Task 2 |
| **Firestore Sync** | Cloud persistence | ⏳ TODO | Task 3 |
| **Employee Update** | Real-time notifications | ⏳ TODO | Task 8 |

**Data Flow:**
```
┌─────────────────────────────────────┐
│ OWNER PHONE (May be offline)       │
│  1. SMS Arrives                     │
│  2. Parse locally ✅                │
│  3. Store SQLite ✅                 │
│  4. Queue for sync ✅               │
│  5. [Wait for internet...]          │
│  6. Internet available              │
│  7. Sync to Firestore ✅            │
└─────────────────────────────────────┘
          ↓
┌─────────────────────────────────────┐
│ FIRESTORE (Cloud)                   │
│  paymentEvents/{eventId}            │
└─────────────────────────────────────┘
          ↓
┌─────────────────────────────────────┐
│ EMPLOYEE PHONE (May be offline)     │
│  1. Real-time listener              │
│  2. Receives update when online ✅  │
│  3. Local cache if offline ✅       │
└─────────────────────────────────────┘
```

**Critical Rules:**
- ✅ Parse notifications offline (local processing)
- ✅ Store locally first (SQLite/similar)
- ✅ Sync when online (queue with retry)
- ✅ Firestore as persistent sync layer
- ❌ NEVER lose payments due to network failure
- ❌ NEVER lose requests due to network failure
- ❌ NEVER block parsing if offline
- ❌ NEVER assume continuous connectivity

**Idempotency (Rule 19):**
- Same strong reference → same Firestore doc ID → overwrites safely
- Same fallback reference → check time window before creating duplicate
- Sync queue retries same event → idempotent writes


### ⏳ Before Task 1.4 (This Document)

**Required Actions:**
1. ⏳ Add real Telebirr samples to tests
2. ⏳ Update TelebirrParser for real formats
3. ⏳ Verify Amharic support
4. ⏳ Document privacy boundary
5. ⏳ Document premium architecture
6. ⏳ Document Remote Config strategy
7. ⏳ Verify all tests still pass

---

## 📱 Real Telebirr Notification Samples

### Sample A: English (Transaction from Bank)

```
Dear ABEBAW,

You have received  ETB 180.00 by transaction number DHM82HV3QY on 2026-08-22 11:57:46 from Commercial Bank of Ethiopia to your telebirr Account 251900277951 - ABEBAW ABEBE MEKONNEN. Your current balance is ETB 180.61.

Thank you for using telebirr

Ethio telecom
```

**Expected Extraction:**
```dart
amountMinor: 18000           // 180.00 ETB
senderName: "Commercial Bank of Ethiopia"  // ⚠️ Organization, not person!
reference: "DHM82HV3QY"
sourceEventTime: DateTime(2026, 8, 22, 11, 57, 46)
currentBalanceMinor: 18061   // 180.61 ETB

// ❌ NEVER send to employee:
// - Owner account: 251900277951
// - Owner name: ABEBAW ABEBE MEKONNEN
// - currentBalanceMinor: 18061
```

**Critical Discovery:**
- Sender is **organization name** (Commercial Bank of Ethiopia)
- NOT always a person name
- Parser must accept: persons, organizations, banks, companies

---

### Sample B: English (Person-to-Person)

```
Dear ABEBAW

You have received ETB 200.00 from Ayilala Dejen(2519****8943)  on 16/08/2026 10:14:34. Your transaction number is DHG7TQNQ4T. Your current E-Money Account balance is ETB 200.61.

Thank you for using telebirr

Ethio telecom
```

**Expected Extraction:**
```dart
amountMinor: 20000           // 200.00 ETB
senderName: "Ayilala Dejen"
maskedPhone: "2519****8943"  // Optional metadata
reference: "DHG7TQNQ4T"
sourceEventTime: DateTime(2026, 8, 16, 10, 14, 34)
currentBalanceMinor: 20061   // 200.61 ETB
```

**Format Notes:**
- Different date format: `DD/MM/YYYY HH:MM:SS`
- Masked phone number present
- "E-Money Account balance" vs "current balance"

---

### Sample C: Amharic (Full Amharic)

```
ውድ Abebaw

ከ Eskezaw Binalf(2519****8220) 50.00 ብር በ 13/07/2026 14:45:35 ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ DGD8SRR8N0 ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  50.23 ብር ነዉ።

በቴሌብር ስለተገለገሉ እናመሰግናለን

ኢትዮ ቴሌኮም
```

**Expected Extraction:**
```dart
amountMinor: 5000            // 50.00 ETB
senderName: "Eskezaw Binalf"
maskedPhone: "2519****8220"
reference: "DGD8SRR8N0"
sourceEventTime: DateTime(2026, 7, 13, 14, 45, 35)
currentBalanceMinor: 5023    // 50.23 ብር
```

**Amharic Keywords:**
- `ከ` = "from"
- `ተቀብለዋል` = "received"
- `የሂሳብ እንቅስቃሴ ቁጥር` = "transaction number"
- `ቀሪ ሂሳብ` = "current balance"
- `ብር` = "ETB/Birr"

**Critical Requirements:**
- ✅ Parser must detect Amharic keywords
- ✅ Parser must handle mixed Unicode (Abebaw, Eskezaw = English chars)
- ✅ Don't assume Amharic notifications use Amharic names

---

## 🔍 Critical Discoveries from Real Samples

### 1. Sender Name Format Variations

**Observed:**
- `Commercial Bank of Ethiopia` (organization)
- `Ayilala Dejen` (person)
- `Eskezaw Binalf` (person)

**Parser Requirements:**
- ✅ English person names
- ✅ Amharic person names
- ✅ Organization names
- ✅ Company names
- ✅ Bank names
- ✅ Mixed Unicode
- ❌ Do NOT assume format based on language

---

### 2. Multiple Notification Formats

**English Format 1:** (Sample A)
```
received ETB {amount} by transaction number {ref} on {datetime} from {sender}
```

**English Format 2:** (Sample B)
```
received ETB {amount} from {sender}({phone}) on {datetime}. Your transaction number is {ref}.
```

**Amharic Format:** (Sample C)
```
ከ {sender}({phone}) {amount} ብር በ {datetime} ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ {ref}
```

**Parser Architecture Must Support:**
- Multiple regex patterns per language
- Order-independent field extraction
- Graceful fallback if format changes

---

### 3. Date/Time Format Variations

**Observed:**
- `2026-08-22 11:57:46` (ISO-like)
- `16/08/2026 10:14:34` (DD/MM/YYYY)
- `13/07/2026 14:45:35` (Amharic notification, same format)

**Parser Requirements:**
- ✅ Support multiple date formats
- ✅ Amharic uses DD/MM/YYYY (not Amharic numerals in samples)
- ❌ Do NOT fabricate time if missing → `sourceEventTime = null`

---

### 4. Balance Format Variations

**Observed:**
- `Your current balance is ETB 180.61`
- `Your current E-Money Account balance is ETB 200.61`
- `አሁን ያለዎት ቀሪ ሂሳብ  50.23 ብር` (Amharic)

**Parser Requirements:**
- ✅ Flexible balance extraction
- ✅ Optional field (may be missing)
- ❌ NEVER send to employee

---

## 🚨 Global Business Rules (All Banks)

### Rule A: SENDER MANDATORY

```dart
if (senderName == null || senderName.trim().isEmpty) {
  return ParsedPaymentNotification(
    status: ParseStatus.parsingFailed,
    // ...
  );
}
```

**Rationale:**
- Retail POS cannot accept anonymous payments
- Security risk for employee claims
- Even with strong reference, sender is mandatory

**Applies To:**
- ✅ Telebirr
- ✅ CBE
- ✅ ALL future banks

---

### Rule B: MAXIMUM AMOUNT

```dart
const MAX_AMOUNT_ETB = 50000;  // 50,000 ETB
const MAX_AMOUNT_MINOR = 5000000;  // 5,000,000 cents

if (amount > MAX_AMOUNT_ETB) {
  return ParsedPaymentNotification(
    status: ParseStatus.invalidAmount,
    // ...
  );
}
```

**Rationale:**
- PayBirr V1 targets retail: shops, cafes, restaurants
- Small/medium businesses
- Large transactions (>50K) rejected

**Can Be Changed:**
- ✅ Via Remote Config (future)
- ✅ Premium tiers (future)
- ❌ NOT hardcoded per bank

**Test Requirements:**
- 49,999.99 ETB → PASS
- 50,000.00 ETB → PASS
- 50,000.01 ETB → FAIL
- 100,000 ETB → FAIL
- 1,000,000 ETB → FAIL

---

### Rule C: INTEGER MONEY

```dart
// ❌ FORBIDDEN:
double amount = 500.00;
double total = amount1 + amount2;  // Floating point errors!

// ✅ REQUIRED:
int amountMinor = 50000;  // 500.00 ETB = 50,000 cents
int total = amountMinor1 + amountMinor2;  // Exact arithmetic

// ✅ Display only:
double displayAmount = amountMinor / 100.0;
```

**Rationale:** Financial precision (Rule 1)

---

### Rule D: FAIL CLOSED

```dart
// ❌ FORBIDDEN:
if (amount == null) amount = 0.0;  // Guessing!
if (senderName == null) senderName = "Unknown";  // Risky!
if (sourceEventTime == null) sourceEventTime = DateTime.now();  // Wrong!

// ✅ REQUIRED:
if (amount == null) {
  return ParseStatus.invalidAmount;  // Explicit failure
}
```

**Rationale:** Security principle (Rule 2)

**Never:**
- ❌ Guess missing data
- ❌ Fabricate timestamps
- ❌ Create fake references
- ❌ Assume defaults for financial fields

---

## 🕐 Timestamp Architecture

### Three Distinct Timestamps

**1. sourceEventTime** (from notification text)
```dart
final DateTime? sourceEventTime;  // CAN BE NULL!
```
- Extracted from bank notification text
- Transaction time according to bank
- If missing in notification → `null` (NOT `DateTime.now()`)

**2. notificationReceivedAt** (Android timestamp)
```dart
final DateTime? notificationReceivedAt;  // Optional parameter
```
- From Android Notification object
- Device time when notification arrived
- May be inaccurate (user changed clock)
- Used for ordering/matching hints only

**3. createdAt** (parser time)
```dart
final DateTime createdAt;  // Always set
```
- `DateTime.now()` when parser runs
- Local processing time
- Will become `FieldValue.serverTimestamp()` in Firestore

**Critical Rules:**
- ✅ Three timestamps serve different purposes
- ✅ sourceEventTime can be null
- ❌ Do NOT use DateTime.now() as sourceEventTime fallback
- ❌ Do NOT trust notificationReceivedAt as absolute truth

---

## 🔐 Privacy Boundary (Owner → Employee)

### What Owner Parser Extracts

```dart
// Owner-side parsing result:
ParsedPaymentNotification(
  amountMinor: 18000,
  senderName: "Commercial Bank of Ethiopia",
  currentBalanceMinor: 18061,  // ⚠️ Owner's balance
  sourceEventTime: DateTime(...),
  referenceId: "DHM82HV3QY",
  localRawPayload: "Dear ABEBAW...",  // ⚠️ Full text
)
```

### What Employee Receives

```dart
// Employee-safe projection:
{
  "amountMinor": 18000,
  "senderName": "Commercial Bank of Ethiopia",
  "status": "verified",
  "timestamp": "2026-08-22T11:57:46Z",
  "reference": "DHM82HV3QY"  // If needed
}
```

### What Employee NEVER Sees

❌ **Owner's currentBalance** (18061)
❌ **Owner's account number** (251900277951)
❌ **Owner's full name** (ABEBAW ABEBE MEKONNEN)
❌ **localRawPayload** (full notification text)
❌ **Private banking information**

### Architecture Enforcement

**Option 1: Separate Firestore Collections**
```
businesses/{businessId}/paymentEvents/{eventId}          // Owner-private
businesses/{businessId}/employeePaymentEvents/{eventId}  // Employee-safe
```

**Option 2: Security Rules Projection**
```javascript
// paymentEvents - owner-private fields
match /paymentEvents/{eventId} {
  allow read: if isOwner();
}

// employeePaymentEvents - safe projection
match /employeePaymentEvents/{eventId} {
  allow read: if isEmployee();
}
```

**Option 3: Backend Projection**
```
Owner device → Parser → Full event → Backend
Backend → Projects safe fields → Employee collection
```

**CRITICAL:**
- ❌ Security rules hiding fields is NOT enough
- ✅ Employee collection must NOT contain private fields
- ✅ currentBalanceMinor should not exist in employee documents

---

## ⚡ Fallback Identity Collision Risk

### Deterministic Fallback

```dart
// When strong reference missing:
final fallbackId = 'FALLBACK_${provider}_${amount}_${sender}_${balance}';
```

**Example:**
```
FALLBACK_telebirr_5000_AYILALA_DEJEN_20061
```

### Known Collision Scenarios

**Scenario 1: Same Day, Same Customer**
```
Customer pays 500 ETB in morning → Fallback_A
Customer pays 500 ETB in evening → Fallback_A (collision!)
```

**Scenario 2: Balance Missing**
```
Payment 1: FALLBACK_telebirr_5000_JOHN_DOE_0
Payment 2: FALLBACK_telebirr_5000_JOHN_DOE_0 (collision!)
```

### Why NOT Add Timestamp

❌ **Wrong Solution:**
```dart
// ❌ BREAKS DETERMINISM
final fallbackId = 'FALLBACK_${provider}_${amount}_${DateTime.now()}';
```

**Problem:** Same notification parsed twice → different IDs

✅ **Correct Approach:**
- Fallback identity is deterministic (Rule 3)
- Collision risk is DOCUMENTED (not solved in parser)
- Task 2 Matching Logic handles collisions:
  - Show multiple candidates to owner
  - Use notificationReceivedAt for ordering
  - Use request context for matching
  - Owner makes final decision

### Important Notes

- ✅ Fallback collision is acceptable risk
- ✅ Determinism > Uniqueness
- ✅ Human verification required (Task 7)
- ❌ Do NOT claim fallback ID is unique
- ❌ Do NOT use fallback alone for deduplication

---

## 💎 Premium Banks Architecture

### V1 Supported Banks

**Free Tier:**
- ✅ Telebirr (implemented)
- ✅ CBE - Commercial Bank of Ethiopia (implemented)

**Premium Tier (Future):**
- ⏳ Awash Bank
- ⏳ Dashen Bank
- ⏳ Bank of Abyssinia (BOA)
- ⏳ Cooperative Bank of Oromia (CBO)
- ⏳ More banks as added

### Parser Architecture

```dart
Map<String, BankNotificationParser> _parsers = {
  'com.ethiotelecom.telebirr': TelebirrParser(),      // Free ✅
  'com.cbe.mobile': CbeParser(),                      // Free ✅
  'com.awashbank': AwashParser(),                     // Premium ⏳
  'com.dashenbank': DashenParser(),                   // Premium ⏳
  'com.boabank': BoaParser(),                        // Premium ⏳
};
```

### Premium Logic

**Premium status is NOT parser responsibility:**

```dart
// ❌ WRONG - Parser decides premium:
if (!user.isPremium && bank == 'awash') {
  return ParseStatus.unsupportedProvider;
}

// ✅ CORRECT - Backend decides premium:
// Parser just parses
// Backend/Firestore checks entitlement
// UI shows "Upgrade to Premium" if needed
```

### Premium Entitlement Flow

```
User subscription → Backend verification → Firestore entitlement
                                                ↓
                                        allowedBanks: ['telebirr', 'cbe', 'awash']
                                                ↓
                                        Parser selection logic
```

### Security Notes

**Client-Side Premium Flag:**
```dart
// ❌ INSECURE:
bool isPremium = true;  // User can modify this!
```

**Server-Side Verification:**
```dart
// ✅ SECURE:
// Backend checks actual subscription status
// Firestore security rules enforce entitlement
// Parser trusts backend decision
```

---

## 🔄 Remote Config Architecture (Future - Task 9)

### Why Remote Config?

**Problem:**
- Banks change notification formats
- New keywords appear
- Regex patterns break
- App Store update takes days

**Solution:**
- Store regex patterns in Firebase Remote Config
- Update patterns remotely
- No app redeployment needed
- Graceful fallback to hardcoded patterns

### What Can Be Remote

✅ **Safe to remotely configure:**
- Regex patterns
- Keywords (English/Amharic)
- Date formats
- Parser enable/disable flags
- Non-critical parsing rules

❌ **Must remain hardcoded:**
- MAX_AMOUNT = 50,000 ETB
- SENDER_MANDATORY = true
- INTEGER_MONEY = true
- Core business rules

### Security Requirements

**Pattern Signing:**
```dart
// Remote Config response:
{
  "telebirr_patterns": {
    "version": "1.2.0",
    "patterns": { ... },
    "signature": "abc123..."  // HMAC or RSA signature
  }
}

// Client verification:
if (!verifySignature(config, publicKey)) {
  // Use hardcoded fallback patterns
}
```

**Why Signing:**
- Prevents malicious pattern injection
- Ensures patterns from trusted source
- Fallback if signature invalid

### Fallback Strategy

```dart
try {
  // 1. Try Remote Config patterns
  final remotePatterns = await RemoteConfig.getPatterns('telebirr');
  if (verifySignature(remotePatterns)) {
    return remotePatterns;
  }
} catch (e) {
  // Network error, etc.
}

// 2. Fallback to hardcoded patterns
return HardcodedPatterns.telebirr;
```

### Future Implementation

**Not needed for Task 1.4:**
- ⏳ Remote Config setup (Task 9)
- ⏳ Pattern versioning
- ⏳ Signature verification
- ⏳ Graceful fallback

**Document now, implement later.**

---

## 🧪 Test Requirements

### Real Sample Tests (REQUIRED before Task 1.4)

**Telebirr English Sample A:**
```dart
test('Parse Telebirr English Sample A (bank sender)', () {
  const notification = '''
Dear ABEBAW,

You have received  ETB 180.00 by transaction number DHM82HV3QY on 2026-08-22 11:57:46 from Commercial Bank of Ethiopia to your telebirr Account 251900277951 - ABEBAW ABEBE MEKONNEN. Your current balance is ETB 180.61.

Thank you for using telebirr

Ethio telecom
''';

  final result = TelebirrParser().parse(notification);

  expect(result.status, ParseStatus.parsed);
  expect(result.amountMinor, 18000);
  expect(result.senderName, 'Commercial Bank of Ethiopia');
  expect(result.referenceId, 'DHM82HV3QY');
  expect(result.sourceEventTime, DateTime(2026, 8, 22, 11, 57, 46));
  expect(result.currentBalanceMinor, 18061);
});
```

**Telebirr English Sample B:**
```dart
test('Parse Telebirr English Sample B (person sender)', () {
  const notification = '''
Dear ABEBAW

You have received ETB 200.00 from Ayilala Dejen(2519****8943)  on 16/08/2026 10:14:34. Your transaction number is DHG7TQNQ4T. Your current E-Money Account balance is ETB 200.61.

Thank you for using telebirr

Ethio telecom
''';

  final result = TelebirrParser().parse(notification);

  expect(result.status, ParseStatus.parsed);
  expect(result.amountMinor, 20000);
  expect(result.senderName, 'Ayilala Dejen');
  expect(result.referenceId, 'DHG7TQNQ4T');
  expect(result.sourceEventTime, DateTime(2026, 8, 16, 10, 14, 34));
  expect(result.currentBalanceMinor, 20061);
});
```

**Telebirr Amharic Sample C:**
```dart
test('Parse Telebirr Amharic Sample C (full Amharic)', () {
  const notification = '''
ውድ Abebaw

ከ Eskezaw Binalf(2519****8220) 50.00 ብር በ 13/07/2026 14:45:35 ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ DGD8SRR8N0 ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  50.23 ብር ነዉ።

በቴሌብር ስለተገለገሉ እናመሰግናለን

ኢትዮ ቴሌኮም
''';

  final result = TelebirrParser().parse(notification);

  expect(result.status, ParseStatus.parsed);
  expect(result.amountMinor, 5000);
  expect(result.senderName, 'Eskezaw Binalf');
  expect(result.referenceId, 'DGD8SRR8N0');
  expect(result.sourceEventTime, DateTime(2026, 7, 13, 14, 45, 35));
  expect(result.currentBalanceMinor, 5023);
});
```

### Additional Test Coverage

**Sender Variations:**
- ✅ Person name (English)
- ✅ Person name (Amharic)
- ✅ Organization name
- ✅ Bank name
- ✅ Company name
- ✅ Mixed Unicode

**Format Variations:**
- ✅ English format 1 (Sample A)
- ✅ English format 2 (Sample B)
- ✅ Amharic format (Sample C)
- ✅ Different date formats
- ✅ Different balance formats

**Edge Cases:**
- ❌ Missing sender → parsingFailed
- ❌ Missing amount → invalidAmount
- ❌ Amount > 50,000 ETB → invalidAmount
- ❌ Truncated notification → parsingFailed
- ❌ Unknown format → parsingFailed

---

## 📋 Pre-Task 1.4 Checklist

### Required Before Starting Task 1.4

- [ ] Real Telebirr English Sample A test added
- [ ] Real Telebirr English Sample B test added
- [ ] Real Telebirr Amharic Sample C test added
- [ ] TelebirrParser updated for Sample A format
- [ ] TelebirrParser updated for Sample B format
- [ ] TelebirrParser updated for Sample C format
- [ ] Organization sender support verified
- [ ] Multiple date format support verified
- [ ] Amharic keyword support verified
- [ ] Sender mandatory enforced (all banks)
- [ ] Max amount 50,000 ETB enforced (all banks)
- [ ] Integer money verified (all banks)
- [ ] sourceEventTime extraction correct
- [ ] notificationReceivedAt parameter correct
- [ ] createdAt always set
- [ ] Fallback collision documented
- [ ] Privacy boundary documented
- [ ] currentBalance exclusion documented
- [ ] localRawPayload exclusion documented
- [ ] Premium architecture documented
- [ ] Remote Config architecture documented
- [ ] All existing tests still pass
- [ ] flutter analyze clean
- [ ] flutter test clean

### Only After Checklist Complete

🟢 **Request approval for Task 1.4**

---

## 🔄 Document Version History

### Version 1.0 (2026-08-22)
- Initial requirements document
- Real Telebirr samples documented
- Global business rules defined
- Privacy boundary specified
- Premium architecture outlined
- Remote Config strategy defined

### Future Versions

**When to update:**
- New bank notification samples received
- Notification format changes
- Business rules change (e.g., max amount)
- Privacy requirements change
- Premium tier changes

**How to update:**
1. Add new section with date
2. Mark previous rules as deprecated if needed
3. Update checklist
4. Re-run tests
5. Update architecture audit

---

## 🚨 Critical Reminders

1. **Notification formats can change** → Remote Config architecture needed
2. **Sender is mandatory** → No anonymous payments
3. **currentBalance is private** → Never send to employee
4. **Fallback can collide** → Matching logic handles it (Task 2)
5. **Premium is entitlement** → Backend verifies, not parser
6. **Three timestamps** → sourceEventTime vs notificationReceivedAt vs createdAt
7. **Integer money** → Never use double for financial calculations
8. **Fail closed** → Never guess missing critical fields

---

## 📞 Contact for New Samples

**When user provides new notification sample:**
1. Add to this document under appropriate section
2. Create corresponding test
3. Update parser if needed
4. Verify all tests pass
5. Document any new patterns discovered

**Sample Format:**
```markdown
### Sample D: [Description]

[Full notification text]

**Expected Extraction:**
- amountMinor: [value]
- senderName: "[value]"
- reference: "[value]"
- sourceEventTime: [value]
- currentBalanceMinor: [value]

**New Patterns Discovered:**
- [Any new keywords/formats]
```

---

**Last Updated:** 2026-08-22  
**Status:** 🔴 MANDATORY - Read before Task 1.4  
**Next Review:** When new samples provided or before Task 1.4 start

---

**END OF REQUIREMENTS DOCUMENT**
