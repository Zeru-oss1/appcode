# Employee Payment Request - Business Rules

**Created:** 2026-08-23  
**Purpose:** Define validation rules for employee payment requests

---

## 🎯 Critical Distinction

### **Bank Notification Parser (Task 1)**
```dart
// Sender name is MANDATORY
if (senderName == null || senderName.isEmpty) {
  return ParsedPaymentNotification(
    status: ParseStatus.parsingFailed,
  );
}
```

**Why:** Bank notification MUST have sender for financial verification.

---

### **Employee Payment Request (Current UI)**
```dart
// Customer name is OPTIONAL
final note = noteController.text.trim();  // Can be empty!

final payment = PendingPayment(
  amount: amount,
  note: note,  // Empty string is valid
);
```

**Why:** Employee may not know customer name at payment time.

---

## ✅ Employee Payment Request Validation Rules

### **1. Amount (MANDATORY)**
```dart
// Required validation
if (amount == null || amount <= 0) {
  return error('Amount must be greater than 0');
}

if (amount > 100000) {
  return error('Amount cannot exceed 100,000 ETB');
}
```

**Business Rule:**
- ✅ Amount > 0 ETB
- ✅ Amount ≤ 100,000 ETB
- ✅ Must be numeric (decimal allowed)

---

### **2. Customer Name/Note (OPTIONAL)**
```dart
// No validation required!
final note = noteController.text.trim();

// Both valid:
note == "";              // ✅ Empty is OK
note == "Abebe, shoes";  // ✅ With info is OK
```

**Business Rule:**
- ✅ Can be empty string
- ✅ Can contain customer name
- ✅ Can contain any descriptive text
- ✅ XSS sanitization applied
- ❌ NOT required for payment request

**UI Hint:**
```
የደንበኛ ስም ወይም ማስታወሻ  አበበ, ጫማ
Customer name or note
```

---

### **3. Security (XSS Prevention)**
```dart
// Sanitize note before storage
final rawNote = noteController.text.trim();
final note = InputValidator.sanitizeText(rawNote);
```

**Applied to:**
- ✅ Note/customer name field
- ✅ Removes HTML tags
- ✅ Escapes special characters

---

## 🔄 Future Matching Logic (Task 6)

### **Customer Name as Optional Signal**

**When matching payment events to requests:**

```dart
// Scenario 1: Note has customer name
PaymentRequest(
  amount: 500,
  note: "Ayilala Dejen",  // Customer name provided
);

PaymentEvent(
  amount: 500,
  senderName: "Ayilala Dejen",  // From bank notification
);

// Match confidence: HIGH (name + amount match)
```

```dart
// Scenario 2: Note is empty
PaymentRequest(
  amount: 500,
  note: "",  // No customer info
);

PaymentEvent(
  amount: 500,
  senderName: "Ayilala Dejen",
);

// Match confidence: MEDIUM (amount only)
// Owner must verify manually
```

**Matching Strategy:**
- ✅ If note has name → use for fuzzy matching
- ✅ If note is empty → match by amount only
- ✅ Always require owner verification
- ❌ Never block request creation due to missing name

---

## 📊 Validation Summary

| Field | Required? | Validation | Default |
|-------|-----------|------------|---------|
| **Amount** | ✅ YES | 1 - 100,000 ETB | - |
| **Note** | ❌ NO | XSS sanitization only | Empty string |
| **Employee** | ✅ YES | From AppSession | - |
| **Timestamp** | ✅ YES | Auto-generated | DateTime.now() |
| **TTL** | ✅ YES | 30 minutes | createdAt + 30min |

---

## 🎯 Business Logic Difference

### **Parser (Task 1):**
```
Input: Bank SMS notification
Rule: Sender MANDATORY (financial verification)
Failure: ParseStatus.parsingFailed
```

### **Employee Request (Current):**
```
Input: Employee manual entry
Rule: Customer name OPTIONAL (user may not know)
Failure: Never fails due to missing name
```

---

## ✅ Implementation Status

**Current Status:**
- ✅ UI accepts empty note
- ✅ Model stores empty string
- ✅ Validation does NOT require note
- ✅ XSS sanitization applied
- ✅ No customer name validation

**No Changes Needed:**
- ✅ UI already shows optional placeholder
- ✅ Validation already allows empty
- ✅ Model already accepts empty string

**Documentation Update:**
- ✅ This file created
- ✅ Distinction clarified
- ⏳ Update progress tracking

---

## 🚫 What We Did NOT Change

❌ Did NOT add customer name validation  
❌ Did NOT make note field required  
❌ Did NOT add new business logic  
❌ Did NOT modify parser rules  
❌ Did NOT start Task 1.4 or Task 2

---

---

## 🔐 MASKED RECEIVER ACCOUNT (Employee Privacy)

### **Bank-Provided Masked Account**

**Scenario:**
Bank notification includes masked receiver account:
```
Dear Customer,
You received ETB 500.00 to your account 1000******5463.
```

**Parser Extraction:**
```dart
// Extract exactly as bank provides
receiverAccount: "1000******5463"  // Masked by bank
```

**Employee Display:**
```
✅ MAY show to employee: 1000******5463
```

**Business Reason:**
- Business may have multiple accounts
- Employee needs to know which account received payment
- Bank already masked it (safe to show)

---

### **Full vs Masked Account**

| Account Type | Parser Extracts | Employee Sees | Reason |
|--------------|----------------|---------------|--------|
| **Bank-masked** | 1000******5463 | ✅ YES | Bank already masked |
| **Full account** | 1000012345463 | ❌ NO | Privacy violation |
| **Not in notification** | null | ❌ NO | Not available |

**Critical Rules:**
- ✅ Extract masked account as-is from bank
- ✅ Show masked account to employee (operational need)
- ❌ NEVER reconstruct or reveal full account number
- ❌ NEVER fabricate receiver account if missing

---

### **Implementation:**

**Parser (Already Done):**
```dart
// In cbe_parser.dart and telebirr_parser.dart
final receiverAccount = _extractReceiverAccount(text);

// Returns masked: "1000******5463"
// Returns full: "1000012345463"
// Returns null: if not found
```

**Employee Projection (Task 2):**
```dart
// When creating employee-safe payload
if (receiverAccount != null && receiverAccount.contains('*')) {
  // Bank-masked account → safe to show
  employeePayload['receiverAccount'] = receiverAccount;
} else if (receiverAccount != null && !receiverAccount.contains('*')) {
  // Full account → mask it or omit
  employeePayload['receiverAccount'] = _maskAccount(receiverAccount);
  // OR omit entirely for maximum privacy
} else {
  // Not available
  employeePayload['receiverAccount'] = null;
}
```

**Helper Function (Future):**
```dart
String? _maskAccount(String fullAccount) {
  // Mask middle digits: 1000012345463 → 1000******5463
  if (fullAccount.length < 8) return null;
  final first4 = fullAccount.substring(0, 4);
  final last4 = fullAccount.substring(fullAccount.length - 4);
  return '$first4******$last4';
}
```

---

## 🌐 OFFLINE-FIRST ARCHITECTURE

### **Network Reliability Requirement**

**Problem:**
PayBirr CANNOT assume owner phone always has internet.

**Real-World Scenarios:**

**Scenario 1: Employee Online, Owner Offline**
```
1. Employee creates PaymentRequest (has internet)
2. Request written to Firestore
3. Owner phone offline (no internet)
4. ⚠️ Request must NOT be lost!
```

**Solution:**
- Firestore acts as persistent sync layer
- When owner reconnects → pending requests sync automatically
- Matching can then proceed

**Scenario 2: Owner Offline, Bank Notification Arrives**
```
1. Bank SMS arrives at owner phone
2. Owner phone offline (no internet)
3. Parser runs LOCALLY → PaymentEvent created
4. Event queued for sync
5. When internet returns → sync to Firebase
6. Employee receives update
```

---

### **Architecture Layers:**

#### **1. Local Processing (OFFLINE)**
```dart
// NotificationListenerService receives SMS
final notification = androidNotification.text;

// Parse LOCALLY (no network required)
final result = parser.parse(notification);

if (result.isSuccess) {
  // Store locally
  await LocalDatabase.savePaymentEvent(result);
  
  // Queue for sync
  await SyncQueue.add(result);
}
```

#### **2. Local Persistence**
```dart
// SQLite or similar
class LocalDatabase {
  static Future<void> savePaymentEvent(ParsedPaymentNotification event) {
    // Store locally
    // Mark as pending sync
  }
  
  static Future<List<PaymentEvent>> getPendingSync() {
    // Get events waiting for network
  }
}
```

#### **3. Sync Queue**
```dart
class SyncQueue {
  static Future<void> add(ParsedPaymentNotification event) {
    // Add to queue
    // Attempt sync immediately if online
    // Otherwise wait for connectivity
  }
  
  static Future<void> syncPending() {
    final pending = await LocalDatabase.getPendingSync();
    
    for (final event in pending) {
      try {
        await FirebaseService.createPaymentEvent(event);
        await LocalDatabase.markSynced(event.id);
      } catch (e) {
        // Network failed - will retry later
      }
    }
  }
}
```

#### **4. Connectivity Monitoring**
```dart
// Listen to network changes
Connectivity().onConnectivityChanged.listen((result) {
  if (result != ConnectivityResult.none) {
    // Internet available → sync pending
    SyncQueue.syncPending();
  }
});
```

---

### **Critical Requirements:**

✅ **OFFLINE Capabilities:**
- ✅ Local notification parsing (no network)
- ✅ Local event storage (SQLite/similar)
- ✅ Sync queue with pending state
- ✅ Automatic retry when online

✅ **ONLINE Capabilities:**
- ✅ Firebase synchronization
- ✅ Real-time employee updates
- ✅ Payment matching
- ✅ Owner verification

❌ **NEVER:**
- ❌ Lose payments due to network failure
- ❌ Lose requests due to network failure
- ❌ Block parsing if offline
- ❌ Assume continuous connectivity

---

### **Implementation Phases:**

| Phase | Feature | Status |
|-------|---------|--------|
| **Task 1** | Local parsing | ✅ DONE |
| **Task 1.4** | NotificationListener | ⏳ TODO |
| **Task 2** | Local persistence | ⏳ TODO |
| **Task 2** | Sync queue | ⏳ TODO |
| **Task 2** | Connectivity monitoring | ⏳ TODO |
| **Task 3** | Firestore sync | ⏳ TODO |
| **Task 6** | Offline matching | ⏳ TODO |

---

### **Data Flow:**

```
┌─────────────────────────────────────────────────┐
│ OWNER PHONE (May be offline)                    │
│                                                  │
│  SMS Arrives                                     │
│     ↓                                            │
│  Parser (LOCAL - no network)                    │
│     ↓                                            │
│  LocalDatabase (SQLite)                         │
│     ↓                                            │
│  SyncQueue (pending)                            │
│     ↓                                            │
│  [Wait for internet...]                         │
│     ↓                                            │
│  Internet Available                             │
│     ↓                                            │
│  Sync to Firestore                              │
└─────────────────────────────────────────────────┘
         ↓
┌─────────────────────────────────────────────────┐
│ FIRESTORE (Cloud)                               │
│  paymentEvents/{eventId}                        │
└─────────────────────────────────────────────────┘
         ↓
┌─────────────────────────────────────────────────┐
│ EMPLOYEE PHONE (May be offline)                 │
│                                                  │
│  Real-time listener                             │
│     ↓                                            │
│  Receives update when online                    │
│     ↓                                            │
│  Shows payment status                           │
└─────────────────────────────────────────────────┘
```

---

## 🎯 Summary

### **Receiver Account Rules:**
- ✅ Bank-masked account → safe to show employee
- ❌ Full account → mask or omit for employee
- ✅ Optional field (null if not in notification)

### **Offline Architecture:**
- ✅ Parse locally (no network required)
- ✅ Store locally (SQLite/similar)
- ✅ Sync when online (queue with retry)
- ❌ Never lose data due to network failure

**Last Updated:** 2026-08-23  
**Added:** Masked receiver account rules + Offline-first architecture
