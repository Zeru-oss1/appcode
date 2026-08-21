# PayBirr Phase 3: Complete Payment Verification Flow

**Purpose:** End-to-end flow with all rules, security, and UX considerations

**Status:** Production-ready architecture (approved)
**Last Updated:** 2026-08-21
**Version:** 2.0 (Final - with NotificationListener)

---

## 🎯 Complete Flow (11 Steps)

### **Step 1: Customer Purchase**
```
Real World:
- Customer buys flour (ዱቄት)
- Total: 500 ብር
- Customer name: አበበ ከበደ
```

---

### **Step 2: Employee Creates PaymentRequest**
```
Employee App (PayBirr):
1. Opens "New Payment Request" form
2. Enters:
   - Amount: 500 ብር
   - Customer Name: "አበበ ከበደ" (optional but recommended)
   - Note: "ዱቄት" (optional)
3. Sees owner verification dialog:
   "ባለቤት: አቶ ገብሬ - 0964971641"
   [አዎ አረጋግጫለሁ] [አይ]
4. Confirms "አዎ"
5. Submits form
```

**Backend:**
```dart
PaymentRequest created:
  - amountMinor: 50000 (500.00 ብር)
  - senderName: "አበበ ከበደ"
  - note: "ዱቄት"
  - status: PENDING
  - createdAt: 2:00 PM
  - expiresAt: 2:30 PM (30 minutes later)
  - businessId: business123
  - employeeId: emp456
  - ownerId: owner789

→ Firestore: businesses/business123/paymentRequests/{requestId}
```

**Applied Rules:**
- ✅ Rule 1: Money → Integer (50000 cents)
- ✅ Rule 11: TTL → 30 minutes
- ✅ Rule 18: Business isolation
- ✅ EMPLOYEE_VERIFICATION_UX: Owner confirmation dialog

---

### **Step 3: PaymentRequest Stored**
```
Firestore Write:
  businesses/{businessId}/paymentRequests/{requestId}
  
Status: PENDING
Waiting for: Bank notification
```

**Applied Rules:**
- ✅ Rule 17: Independent document (no hot doc)
- ✅ Rule 18: Business-scoped path
- ✅ Rule 22: Employee CAN create PaymentRequest

---

### **Step 4: Customer Goes to Bank/Mobile Money**
```
Real World:
- Customer opens mobile banking app
- Or: Customer goes to bank branch
- Customer sends 500 ብር to owner's account
```

**Time passes:** ~5-15 minutes (typical)

---

### **Step 5: Bank Notification Arrives**
```
Owner Phone:
📱 Notification from Telebirr/CBE app:
   "You received 500.00 Birr
    from ABEBE KEBEDE
    Ref: TXN123456789
    Balance: 12,500.00 Birr
    Date: 20/08/2026 2:05 PM"
```

**Important:** 
- ❌ NOT SMS (READ_SMS permission not used)
- ✅ Bank App Notification (NotificationListenerService)

**Applied Rules:**
- ✅ Rule 22: Only owner device receives bank notification
- ✅ SCALABILITY: Client-side processing (owner device)

---

### **Step 6: PayBirr Processes Notification**
```
Owner Device (Background):

NotificationListenerService:
  ↓
  Receives notification from "com.ethiotelecom.telebirr"
  ↓
  Provider Validation:
    ✓ Package name = "com.ethiotelecom.telebirr" (trusted)
    ✓ NOT from regular SMS
    ✓ NOT from unknown app
  ↓
  PaymentNotificationParser (Task 1):
    ↓
    Extracts:
      - providerId: "telebirr"
      - amountMinor: 50000 (500.00 ETB)
      - senderName: "ABEBE KEBEDE"
      - referenceId: "TXN123456789"
      - sourceEventTime: 2026-08-20 14:05:00
      - createdAt: now()
    ↓
    Returns: ParsedPaymentNotification
      - status: PARSED
      - isSuccess: true
  ↓
  Validation:
    ✓ Amount valid (> 0, < 1,000,000)
    ✓ Reference ID present
    ✓ Provider supported
  ↓
  PaymentEvent Creation:
```

```dart
PaymentEvent:
  - id: "TXN123456789" (reference as doc ID)
  - businessId: business123
  - ownerId: owner789
  - providerId: "telebirr"
  - amountMinor: 50000
  - senderName: "ABEBE KEBEDE"
  - referenceId: "TXN123456789"
  - sourceEventTime: 2:05 PM
  - createdAt: 2:05 PM
  - isClaimed: false
  - rawPayload: null (privacy - not saved to DB)

→ Firestore: businesses/business123/paymentEvents/TXN123456789
```

**Applied Rules:**
- ✅ Rule 1: Money → Integer (50000 cents)
- ✅ Rule 3: Deterministic (same notification → same output)
- ✅ Rule 5: Reference ID as document ID
- ✅ Rule 6: Dual timestamps (sourceEventTime + createdAt)
- ✅ Rule 9: Privacy (no raw payload to DB)
- ✅ Rule 17: Independent document
- ✅ Rule 18: Business-scoped path
- ✅ Rule 19: Idempotency (reference-based doc ID → duplicate SMS rejected)
- ✅ Rule 22: Employee CANNOT create PaymentEvent
- ✅ ANTI-SPOOFING: Package name verification

---

### **Step 7: Matching Engine (Automatic)**
```
Firestore Trigger / Real-time Listener:
  New PaymentEvent detected
  ↓
  Query pending PaymentRequests:
    WHERE businessId = business123
    AND status = PENDING
    AND amountMinor = 50000
    AND createdAt < 2:05 PM (event before request = invalid)
    AND expiresAt > 2:05 PM (not expired)
  ↓
  Found: 1 candidate
    - Request ID: req123
    - Amount: 50000 ✅ (exact match)
    - Sender: "አበበ ከበደ" vs "ABEBE KEBEDE"
    - Name Match: CLOSE (transliteration) ✅
    - Time Diff: 5 minutes ✅
    - Confidence: 96%
  ↓
  Decision:
    Confidence > 90% → MATCH CANDIDATE
```

**Match Quality:**
```
┌───────────────────────────────┐
│ ግልጽ እና አስተማማኝ ተዛማጅ?        │
└───────────────────────────────┘
   ✓ Amount: Exact match
   ✓ Name: Close match (transliteration)
   ✓ Time: Within 30-minute window
   ✓ Status: Request is PENDING
   ✓ Scope: Same business
   ✓ Reference: Unique (deduplication)
   
   → YES: MATCH CANDIDATE (96% confidence)
```

**Applied Rules:**
- ✅ Rule 13: Matching ≠ Parsing (separation of concerns)
- ✅ Rule 19: No amount-only matching
- ✅ Rule 11: 30-minute TTL enforcement
- ✅ PAYMENT_MATCHING_RULES: Multi-factor matching

---

### **Step 8: Employee Notification**
```
Employee Device:
  Firestore listener detects:
    - New PaymentEvent matches their request
  ↓
  Local Notification:
    🔔 "500 ብር ክፍያ ከ አበበ ከበደ ተገኝቷል"
  ↓
  Employee opens app:
    
    Card shows:
    ┌─────────────────────────────┐
    │ 💰 500.00 ብር               │
    │ 👤 ከ: ABEBE KEBEDE          │
    │ 🏦 Telebirr                 │
    │ 📝 ማስታወሻ: ዱቄት             │
    │ ⏰ 2:05 PM                  │
    │                             │
    │ Match: 96% ✅               │
    │                             │
    │ [የኔ ነው - ለመጠየቅ]          │
    └─────────────────────────────┘
```

**Applied Rules:**
- ✅ Rule 21: Listener lifecycle (opened when screen active)
- ✅ Rule 20: Pagination (if many matches)
- ✅ PAYMENT_MATCHING_RULES: Confidence display

---

### **Step 9: Human Verification (Employee)**
```
Employee clicks "የኔ ነው":
  ↓
  Verification Dialog:
  
  ┌─────────────────────────────────┐
  │ ⚠️ ክፍያ ማረጋገጫ                 │
  ├─────────────────────────────────┤
  │                                 │
  │ የደንበኛ መረጃ:                   │
  │ ስም: አበበ ከበደ / ABEBE KEBEDE    │
  │ መጠን: 500.00 ብር                │
  │ ባንክ: Telebirr                 │
  │                                 │
  │ ይህ ክፍያ በእርግጥ የዚህ ደንበኛ      │
  │ መሆኑን በአካል አረጋግጠዋል?          │
  │                                 │
  │ ⚠️ የተሳሳተ ክፍያ ማረጋገጥ:        │
  │    - የሌላ ሰራተኛ ክፍያ ሊበላሽ     │
  │    - ግራ መጋባት ያስከትላል          │
  │                                 │
  │ [አረጋግጫለሁ] [ተመለስ]            │
  └─────────────────────────────────┘
```

**Employee Decision:**
- ✅ "አረጋግጫለሁ" → Continue to claim
- ❌ "ተመለስ" → Cancel (stays PENDING for others)

**Applied Rules:**
- ✅ Rule 2: Security → Explicit confirmation (no assumptions)
- ✅ PAYMENT_MATCHING_RULES: Human verification required

---

### **Step 10: Claim with Conflict Check**
```
Employee confirms "አረጋግጫለሁ":
  ↓
  Backend (Firestore Transaction):
  
  BEGIN TRANSACTION:
    1. Read PaymentEvent:
         if (event.isClaimed == true) {
           throw AlreadyClaimedException;
         }
    
    2. Read PaymentRequest:
         if (request.status != PENDING) {
           throw RequestNotPendingException;
         }
    
    3. Write PaymentEvent:
         - isClaimed = true
         - claimedByRequestId = req123
         - claimedAt = now()
    
    4. Write PaymentRequest:
         - status = MATCHED
         - matchedEventId = TXN123456789
         - matchedAt = now()
  
  COMMIT TRANSACTION
  
  Result:
    ✅ SUCCESS → Employee sees "✅ 500 ብር ተረጋግጧል"
    OR
    ❌ CONFLICT → "ይህ ክፍያ በሌላ ሰራተኛ ተወስዷል"
```

**Conflict Scenario:**
```
Two employees claim same event:
  Employee A: 2:06:00.123
  Employee B: 2:06:00.456
  
  Transaction:
    A reads → isClaimed = false → writes ✅
    B reads → isClaimed = true → throws ❌
  
  Result:
    Employee A: SUCCESS ✅
    Employee B: CONFLICT (already claimed) ❌
```

**Applied Rules:**
- ✅ Rule 23: Concurrency-safe claims (atomic transaction)
- ✅ Rule 2: Fail closed (no guessing on conflict)
- ✅ SCALABILITY: First claim wins

---

### **Step 11: Employee Confirmation**
```
Employee sees:

  ┌─────────────────────────────────┐
  │ ✅ ክፍያ ተረጋግጧል                │
  ├─────────────────────────────────┤
  │                                 │
  │ 💰 500.00 ብር                   │
  │ 👤 ከ: አበበ ከበደ (ABEBE KEBEDE)  │
  │ 🏦 Telebirr                     │
  │ 📝 ማስታወሻ: ዱቄት                 │
  │ ⏰ 2:05 PM                      │
  │ 🔗 Ref: TXN123456789            │
  │                                 │
  │ Status: MATCHED ✅              │
  │                                 │
  └─────────────────────────────────┘

Payment Counter Updated:
  - Daily limit: 19/20 remaining (free tier)
  - Or: 49/50 remaining (premium)
```

**Final State:**
```
PaymentRequest:
  - status: MATCHED ✅
  - matchedEventId: TXN123456789
  - matchedAt: 2:06 PM

PaymentEvent:
  - isClaimed: true ✅
  - claimedByRequestId: req123
  - claimedAt: 2:06 PM
```

**Applied Rules:**
- ✅ Rule 24: Firebase cost control (efficient writes)
- ✅ Phase 2: Payment limit integration

---

## 🔑 Critical Distinctions

### **MATCH ≠ PAYMENT CONFIRMED**

```
Matching Engine says:
  "ይህ PaymentEvent ከዚህ PaymentRequest ጋር
   ጠንካራ ተዛማጅ ይመስላል። (96% confidence)"

But final confirmation requires:
  1. Match Candidate (automatic)
  2. Human Verification (employee confirms)
  3. Conflict Check (atomic transaction)
  4. Claim Success (status = MATCHED)
```

**Why This Matters:**
- ❌ Auto-match alone = NOT ENOUGH
- ✅ Human verification = REQUIRED
- ✅ Conflict check = PROTECTS concurrent claims
- ✅ Status change = FINAL confirmation

---

## 🛡️ Security & Safety Measures

### **1. Anti-Spoofing (Step 6)**
```dart
if (notification.packageName != "com.ethiotelecom.telebirr" &&
    notification.packageName != "com.cbe.mobile") {
  // Reject: Not from trusted bank app
  return ParseStatus.unsupportedProvider;
}
```

### **2. Deduplication (Step 6)**
```dart
// Document ID = referenceId
// Same notification twice → Same doc ID → Firestore rejects
await firestore
  .collection('paymentEvents')
  .doc(referenceId)  // "TXN123456789"
  .set(data);  // Second attempt = no-op
```

### **3. Business Isolation (All Steps)**
```dart
// All paths scoped to businessId
businesses/{businessId}/paymentRequests/{requestId}
businesses/{businessId}/paymentEvents/{eventId}

// Security Rules enforce:
if (request.auth.businessId != businessId) {
  return false;  // Access denied
}
```

### **4. Concurrency Protection (Step 10)**
```dart
await firestore.runTransaction((txn) async {
  // Atomic: Read → Check → Write
  // No race conditions
});
```

### **5. Privacy (Step 6)**
```dart
// Raw notification text NEVER saved to Firestore
ParsedPaymentNotification(
  localRawPayload: text,  // Local debugging only
  // NOT sent to database
);
```

---

## 📊 Applied Rules Summary

### **Money & Data:**
- ✅ Rule 1: Integer money (50000 cents)
- ✅ Rule 5: Reference ID as primary key
- ✅ Rule 6: Dual timestamps

### **Security:**
- ✅ Rule 2: Fail closed (explicit confirmation)
- ✅ Rule 9: Privacy (no raw payload)
- ✅ Rule 22: Employee cannot create PaymentEvent
- ✅ Anti-spoofing: Package name verification

### **Scalability:**
- ✅ Rule 17: No hot documents
- ✅ Rule 18: Business isolation
- ✅ Rule 19: Idempotency (reference-based)
- ✅ Rule 20: Pagination ready
- ✅ Rule 21: Listener lifecycle
- ✅ Rule 23: Concurrency-safe claims
- ✅ Rule 24: Cost control

### **Architecture:**
- ✅ Rule 3: Deterministic operations
- ✅ Rule 11: 30-minute TTL
- ✅ Rule 13: Separation of concerns
  - Parsing (Task 1)
  - Matching (Task 6)
  - Claiming (Task 6)
  - Verification (Task 7)

---

## 🎯 Why This Architecture is Strong

### **vs. Simple "500 ብር ብቻ" Approach:**

**Old (Weak):**
```
❌ Match by amount only
❌ No time window
❌ No name verification
❌ No conflict handling
❌ SMS spoofing possible
```

**New (Strong):**
```
✅ Multi-factor matching (amount + name + time)
✅ 30-minute window enforced
✅ Human verification required
✅ Atomic conflict resolution
✅ Package name verification (anti-spoofing)
✅ Reference-based deduplication
✅ Business isolation
✅ Scalable (handles concurrency)
```

---

## 📝 Task Mapping

**This flow spans 9 tasks:**

| Step | Task | File/Component |
|------|------|----------------|
| 1-3  | Task 4 | Employee Payment Request Form |
| 4    | -    | Real world (customer action) |
| 5    | Task 5 | NotificationListenerService (Android) |
| 6    | Task 1 | PaymentNotificationParser |
| 6    | Task 2 | PaymentEvent Model & Firestore |
| 7    | Task 6 | Payment Matching Logic |
| 8-9  | Task 4 | Employee Claim UI |
| 10   | Task 6 | Atomic Claim Transaction |
| 11   | Task 8 | Status Updates & Notifications |

**Cross-cutting:**
- Task 3: Security Rules (all Firestore operations)
- Task 9: Remote Config (parser patterns)

---

## ✅ Production Readiness

**This flow is ready for production because:**

1. ✅ **Security:** Anti-spoofing, business isolation, privacy
2. ✅ **Scalability:** No hot docs, idempotency, concurrency-safe
3. ✅ **UX:** Human verification, clear feedback, conflict handling
4. ✅ **Reliability:** Deterministic, atomic, fail-closed
5. ✅ **Cost:** Efficient reads/writes, proper pagination
6. ✅ **Compliance:** No SMS permissions (NotificationListener only)

---

**Status:** Complete production flow documented
**Next:** Implement Task 1 (Payment Notification Parser)
**Last Updated:** 2026-08-21
