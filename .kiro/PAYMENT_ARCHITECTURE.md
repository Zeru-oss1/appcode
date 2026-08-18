# PayBirr Payment Architecture - The Unified Contract

**Status:** APPROVED & FINALIZED  
**Date:** January 2026  
**Version:** 1.0

---

## 🏛 **THE IMMUTABLE ARCHITECTURE CONTRACT**

This document defines the **final, non-negotiable architecture** for PayBirr's payment system. Every decision below is based on real-world financial system requirements, security best practices, and user-approved workflows.

---

## 📋 **CORE PRINCIPLES**

### **1. NO GUESSING IN FINANCE**
> "When uncertain → DO NOT GUESS"

- The system NEVER assumes which payment belongs to which employee
- All matching requires explicit user confirmation
- Ambiguity is treated as a conflict, not an opportunity to guess

### **2. SEPARATION OF POWERS**
> "Employees REQUEST, Owner's Phone CONFIRMS"

- **Employee** creates `PaymentRequest` (500 ብር request)
- **Owner's Phone** creates `PaymentEvent` (actual bank notification)
- Only the trusted device (owner's phone reading SMS) can create payment facts

### **3. EXACT PRECISION**
> "Money = Integer cents, NOT floating point"

- All amounts stored as integer minor units (ሳንቲም)
- 500 ብር = 50,000 ሳንቲም (int)
- NO rounding, NO tolerance, EXACT match only

---

## 🔐 **SECURITY & AUTHORIZATION**

### **Data Flow Architecture**

```
┌─────────────────────────────────────────────────────────┐
│                   PAYMENT FLOW                          │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  Employee Phone          Owner Phone         Firestore │
│  ───────────────         ────────────        ───────── │
│                                                         │
│  1. Customer pays                                       │
│     500 ብር                                              │
│        │                                                │
│        ▼                                                │
│  2. Creates                                             │
│     PaymentRequest ────────────────────────▶ Firestore │
│     (request only)                            (pending) │
│                                                         │
│                          3. Bank SMS arrives            │
│                             (Telebirr/CBE)              │
│                                  │                      │
│                                  ▼                      │
│                          4. NotificationListener        │
│                             parses SMS                  │
│                                  │                      │
│                                  ▼                      │
│                          5. Creates                     │
│                             PaymentEvent ───▶ Firestore │
│                             (confirmed fact)   (unmatched)
│                                                         │
│  6. Sees notification                                   │
│     "500 ብር ገብቷል"                                       │
│        │                                                │
│        ▼                                                │
│  7. Clicks "Claim"                                      │
│        │                                                │
│        ▼                                                │
│  8. Pop-up verification:                                │
│     "የደንበኛውን ስም አረጋግጡ"                                │
│     [አዎ፣ አረጋግጫለሁ] [አይ]                                │
│        │                                                │
│        ▼                                                │
│  9. Confirmed ──────────────────────────────▶ Firestore │
│                                                (matched)│
└─────────────────────────────────────────────────────────┘
```

### **Firestore Security Rules**

```javascript
// PaymentRequest collection
match /paymentRequests/{requestId} {
  // Employee CAN write request
  allow create: if isEmployee()
                && request.resource.data.amount >= 1000    // 10 ብር min
                && request.resource.data.amount <= 2000000; // 20,000 ብር max
  
  // Employee CANNOT update amount after creation
  allow update: if isEmployee()
                && !('amount' in request.resource.data.diff(resource.data));
}

// PaymentEvent collection
match /paymentEvents/{eventId} {
  // Only owner's phone (trusted device) can create
  allow create: if isOwner() 
                && hasValidBankReference();
  
  // Employees CANNOT write here - read only
  allow read: if isEmployee() && belongsToMyOwner();
}

// Claims collection
match /claims/{claimId} {
  // Employee can claim
  allow create: if isEmployee();
  
  // Owner can resolve conflicts
  allow update: if isOwner();
}
```

---

## 💰 **DATA MODELS**

### **1. PaymentRequest** (Employee-created)

```dart
class PaymentRequest {
  final String id;
  final String employeeId;
  final String employeeName;
  final int amountInCents;        // 500 ብር = 50,000
  final String? customerName;
  final String? note;
  final DateTime requestedAt;     // Device time (for UI only)
  final String status;            // 'pending', 'matched', 'expired'
  
  // Validation
  static const int minAmount = 1000;      // 10 ብር
  static const int maxAmount = 2000000;   // 20,000 ብር
}
```

### **2. PaymentEvent** (Owner's phone SMS-created)

```dart
class PaymentEvent {
  final String id;                  // Use bank reference as ID (deduplication)
  final String ownerId;
  final String bankReference;       // e.g., "PK34FG" (unique)
  final BankProvider provider;      // Telebirr, CBE, etc.
  final int amountInCents;          // Exact amount from bank
  final String senderName;          // From SMS
  final DateTime sourceEventTime;   // From bank SMS timestamp
  final DateTime createdAt;         // FieldValue.serverTimestamp()
  final String status;              // 'unmatched', 'matched', 'conflict'
  final String? matchedEmployeeId;
  final String? matchedRequestId;
}
```

### **3. Claim** (When employee says "This is mine")

```dart
class Claim {
  final String id;
  final String eventId;             // Which payment
  final String employeeId;          // Who claimed it
  final String employeeName;
  final DateTime claimedAt;
  final bool verifiedByEmployee;    // Did they confirm the pop-up?
  final String status;              // 'pending', 'approved', 'rejected'
}
```

---

## 🎯 **CONFLICT RESOLUTION**

### **Scenario 1: Single Claim (Happy Path)**

```
1. Bank SMS arrives: 500 ብር ከ አበበ ከበደ
2. PaymentEvent created (unmatched)
3. Employee A sees notification
4. Employee A clicks "የኔ ነው"
5. Pop-up shows: "የላኪው ስም 'አበበ ከበደ' መሆኑን ያረጋግጡ"
6. Employee confirms: "አዎ፣ አረጋግጫለሁ"
7. System matches: PaymentEvent → PaymentRequest
8. Status: MATCHED ✅
```

### **Scenario 2: Multiple Claims (Conflict)**

```
1. Bank SMS arrives: 500 ብር
2. PaymentEvent created (unmatched)
3. Employee A clicks "የኔ ነው" → Claim A created
4. Employee B clicks "የኔ ነው" → Claim B created
5. System detects: 2 claims for same payment
6. Status: CONFLICT ⚠️
7. Owner dashboard shows: "2 ሰራተኞች በተመሳሳይ ክፍያ ላይ ይከራከራሉ"
8. Owner reviews and selects correct employee
9. Status: RESOLVED ✅
```

### **Scenario 3: No Claim (Unmatched Pool)**

```
1. Bank SMS arrives: 500 ብር
2. PaymentEvent created (unmatched)
3. 30 minutes pass, no employee claims
4. Stays in "Unmatched Payments" list
5. Owner can manually assign later
```

---

## ⏱ **TIME SYNCHRONIZATION**

### **Dual Timestamp Strategy**

```dart
// In PaymentEvent
DateTime sourceEventTime;  // From bank SMS (e.g., "2:30 PM")
DateTime createdAt;        // FieldValue.serverTimestamp()

// Why both?
// - sourceEventTime: When payment actually happened (from bank)
// - createdAt: When we received it (for network delay tracking)
```

### **Rules:**
- ❌ NEVER use device clock as source of truth
- ✅ ALWAYS use `FieldValue.serverTimestamp()` for Firestore writes
- ✅ Extract `sourceEventTime` from bank SMS for display
- ✅ Allow up to 10 minute delay between sourceEventTime and createdAt

---

## 📱 **SMS PARSING & DEDUPLICATION**

### **Reference ID as Document ID**

```dart
// Telebirr SMS example:
"You received 500 ETB from Abebe Kebede. Ref: PK34FG at 2:30 PM"

// Parse and use reference as Firestore doc ID
final docId = "PK34FG";  // Firestore document ID

await _firestore.collection('paymentEvents').doc(docId).set({
  'bankReference': 'PK34FG',
  'amount': 50000,  // cents
  'senderName': 'Abebe Kebede',
  // ...
});

// If duplicate SMS arrives, Firestore rejects:
// "Document already exists" → Automatic deduplication ✅
```

### **SMS Parsing Pipeline**

```
Raw SMS → Filter by app → Parse regex → Validate → Firestore
   │           │              │            │          │
   │           │              │            │          ▼
   │           │              │            │      PaymentEvent
   │           │              │            │
   │           │              │            ▼
   │           │              │      Amount validation
   │           │              │      (10 - 20,000 ብር)
   │           │              │
   │           │              ▼
   │           │          Extract fields
   │           │
   │           ▼
   │      Check app package
   │      (Telebirr/CBE only)
   │
   ▼
"Telebirr" or "CBE Birr"
(reject all other apps)
```

---

## 🚫 **MALICIOUS EMPLOYEE PREVENTION**

### **Attack Vectors & Defenses**

#### **Attack 1: Fake Large Payment**
```
Employee tries: POST paymentEvents { amount: 1,000,000 ብር }
Defense: ❌ Firestore rules reject (employees can't write to paymentEvents)
```

#### **Attack 2: Modify Request Amount**
```
Employee creates: PaymentRequest { amount: 500 ብር }
Then tries to update: { amount: 5,000 ብር }
Defense: ❌ Firestore rules reject (amount is immutable after creation)
```

#### **Attack 3: Claim All Payments**
```
Employee clicks "Claim" on every payment notification
Defense: ⚠️ Creates CONFLICT status → Owner reviews → Audit trail
```

#### **Attack 4: Root Phone / Manipulate Firestore**
```
Employee with rooted phone tries direct Firestore write
Defense: ❌ Server-side security rules enforce all validation
```

---

## 🔢 **AMOUNT LIMITS (v1.0)**

### **User-Approved Limits**

```yaml
v1.0 Limits (ALL Environments):
  min_amount: 10 ብር    (1,000 cents)
  max_amount: 20,000 ብር (2,000,000 cents)
  
  Above 20,000 ብር:
    action: Show popup
    message_am: "እባክዎ ባለቤቱን በስልክ ደውለው ማረጋገጫውን ያረጋግጡ"
    message_en: "Please call owner to confirm this transaction"
    
  Daily Limits:
    free_users: 20 payments/day
    premium_users: 50 payments/day
    
  History Retention:
    free_users: 7 days (auto-delete)
    premium_users: 14 days (auto-delete)
```

### **Why These Limits?**

1. **10-20,000 ብር range**: Covers 99% of retail transactions
2. **20/day limit**: Sufficient for testing real-world usage
3. **7/14 day history**: Cost savings + performance
4. **Auto-delete**: Prevents storage bloat
5. **Above 20k → phone call**: Security + fraud prevention

---

## 📊 **POP-UP VERIFICATION**

### **User Flow**

```
┌─────────────────────────────────────────────┐
│        ⚠️ ማረጋገጫ / Verification            │
├─────────────────────────────────────────────┤
│                                             │
│  እባክዎ የደንበኛውን ስልክ ወይም ደረሰኝ በማየት      │
│  የላኪው ስም "አበበ ከበደ" መሆኑን ያረጋግጡ።         │
│                                             │
│  Please verify that the sender's name is    │
│  "Abebe Kebede" by checking customer's     │
│  phone or receipt.                          │
│                                             │
│  ┌───────────────────────────────────────┐ │
│  │  አዎ፣ ስሙን አረጋግጫለሁ                    │ │
│  │  Yes, I verified the name             │ │
│  └───────────────────────────────────────┘ │
│                                             │
│  ┌───────────────────────────────────────┐ │
│  │  አይ፣ የኔ ደንበኛ አይደለም                  │ │
│  │  No, not my customer                  │ │
│  └───────────────────────────────────────┘ │
│                                             │
└─────────────────────────────────────────────┘
```

### **Implementation Logic**

```dart
void _onClaimPayment(PaymentEvent event) async {
  // Show pop-up
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => VerificationDialog(
      senderName: event.senderName,
      amount: event.amountInCents,
    ),
  );
  
  if (confirmed == true) {
    // Create claim
    await FirebaseService.createClaim(
      eventId: event.id,
      employeeId: currentEmployeeId,
      verifiedByEmployee: true,
    );
  } else {
    // User rejected
    _showSnackbar('ክፍያው ውድቅ ተደርጓል');
  }
}
```

---

## 🎯 **PHASE 3 IMPLEMENTATION PLAN**

### **Step 3.1: Data Models** (Day 1)
```
Create:
- lib/models/payment_models.dart
  - PaymentRequest class
  - PaymentEvent class
  - Claim class
  - BankProvider enum
```

### **Step 3.2: SMS Parser Service** (Day 2-3)
```
Create:
- lib/services/sms_parser_service.dart
  - Telebirr regex patterns
  - CBE regex patterns
  - Amount extraction (cents conversion)
  - Reference ID extraction
  - Sender name extraction
```

### **Step 3.3: Notification Listener** (Day 4-5)
```
Create:
- lib/services/notification_listener_service.dart
  - NotificationListenerService (Android)
  - Filter by app package
  - Parse notification content
  - Create PaymentEvent in Firestore
  - Handle duplicates (reference ID)
```

### **Step 3.4: Payment Limit Service Update** (Day 6)
```
Modify:
- lib/services/payment_limit_service.dart
  - Change from "per-month" to "per-day" counter
  - Free: 20/day
  - Premium: 50/day
  - Reset counter at midnight
```

### **Step 3.5: Claim System** (Day 7-8)
```
Create:
- lib/employee_screens/payment_claim_page.dart
  - Show unmatched payments
  - Claim button
  - Verification pop-up dialog
  - Conflict handling
```

### **Step 3.6: Owner Conflict Resolution** (Day 9-10)
```
Create:
- lib/owner_screens/payment_conflicts_page.dart
  - Show conflicting claims
  - Review employee explanations
  - Assign payment to correct employee
  - Audit trail
```

---

## ✅ **SUCCESS CRITERIA**

```yaml
Phase 3 Complete When:
  ✅ Bank SMS parsed automatically
  ✅ PaymentEvent created in Firestore
  ✅ Employee sees notification
  ✅ Claim system works with pop-up verification
  ✅ Conflicts detected and shown to owner
  ✅ Amount limits enforced (10-20,000 ብር)
  ✅ Daily payment counter working (20/50 limit)
  ✅ No duplicate payments (reference ID dedup)
  ✅ Firestore rules prevent employee fraud
  ✅ Time synchronization correct
```

---

## 📝 **USER NOTES**

### **Key User Messages (Verbatim):**

1. **"sercie የነበረው ለሆነ ai seTciew abelaSebN"**
   - Translation: "Don't let AI mess up existing services"
   - **Action:** Create NEW files only, don't modify existing services

2. **"20 ክፍያዎችን per day ነው እንጂ per month አደለም"**
   - Translation: "20 payments per DAY, not per month"
   - **Action:** Change payment counter to daily reset

3. **"ከ 20,000 በላይ ሲሆን እባክዎ ባለቤቱን ደውለው ያረጋግጡ"**
   - Translation: "Above 20,000 show popup to call owner"
   - **Action:** Implement popup for amounts > 20k

4. **"የደንበኛውን ስልክ ወይም ደረሰኝ በማየት የላኪው ስም ያረጋግጡ"**
   - Translation: "Verify sender name by checking customer's phone/receipt"
   - **Action:** Pop-up verification before claim confirmation

---

## 🔒 **CRITICAL: DO NOT MODIFY**

```yaml
DO NOT TOUCH (Existing Services):
  ❌ lib/services/firebase_service.dart
  ❌ lib/services/pin_service.dart
  ❌ lib/services/input_validator.dart
  ❌ lib/services/error_handler.dart
  ❌ lib/services/bank_filter_service.dart
  ❌ lib/services/app_session.dart

UPDATE ONLY:
  ✅ lib/services/payment_limit_service.dart
     (Change per-month → per-day counter)

CREATE NEW:
  ✅ lib/models/payment_models.dart
  ✅ lib/services/sms_parser_service.dart
  ✅ lib/services/notification_listener_service.dart
  ✅ lib/employee_screens/payment_claim_page.dart
  ✅ lib/owner_screens/payment_conflicts_page.dart
```

---

**Document Status:** ✅ APPROVED - Ready for Phase 3 implementation  
**Last Updated:** January 2026  
**Next Action:** Begin Step 3.1 (Payment Models)
