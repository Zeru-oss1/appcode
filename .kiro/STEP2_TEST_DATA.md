# Step 2: Manual Test Data for Firestore Console

## Project: paybirr-e2f5b
## Console URL: https://console.firebase.google.com/project/paybirr-e2f5b/firestore/databases/-default-/data

---

## Test User IDs (from Phase 1 & 2)
- **Owner:** `+251964971641`
- **Employee:** `+251963971641`
- **Connection ID:** (check in `connections` collection)

---

## 1️⃣ CREATE: PaymentRequest (Employee creates expected payment)

**Collection:** `paymentRequests`
**Document ID:** Auto-generate

**Fields:**
```json
{
  "ownerId": "+251964971641",
  "employeeId": "+251963971641",
  "employeeName": "Test Employee",
  "amountInCents": 50000,
  "description": "Test Payment Request",
  "status": "pending",
  "createdAt": [Click "Add timestamp" and use server timestamp],
  "updatedAt": [Click "Add timestamp" and use server timestamp]
}
```

**Expected Result:** ✅ Document created successfully (Security rules allow employee to create)

---

## 2️⃣ CREATE: PaymentEvent (Owner's SMS creates this automatically - we simulate)

**Collection:** `paymentEvents`
**Document ID:** `TXN123456TEST` (manual reference ID)

**Fields:**
```json
{
  "ownerId": "+251964971641",
  "bankProvider": "telebirr",
  "amountInCents": 50000,
  "senderName": "Test Employee",
  "referenceId": "TXN123456TEST",
  "sourceEventTime": [Click "Add timestamp" - use current time],
  "isClaimed": false,
  "createdAt": [Click "Add timestamp" and use server timestamp]
}
```

**Expected Result:** ✅ Document created successfully (Security rules allow owner to create)

---

## 3️⃣ CREATE: Claim (Employee claims payment)

**Collection:** `claims`
**Document ID:** Auto-generate

**Fields:**
```json
{
  "paymentRequestId": "[Copy PaymentRequest document ID from step 1]",
  "paymentEventId": "TXN123456TEST",
  "ownerId": "+251964971641",
  "employeeId": "+251963971641",
  "employeeName": "Test Employee",
  "claimedAmountInCents": 50000,
  "status": "pending",
  "senderNameFromSms": "Test Employee",
  "createdAt": [Click "Add timestamp" and use server timestamp],
  "updatedAt": [Click "Add timestamp" and use server timestamp]
}
```

**Expected Result:** ✅ Document created successfully (Security rules allow employee to create)

---

## ✅ SUCCESS CRITERIA

After creating all 3 documents:

1. **All documents exist** in Firestore Console
2. **No security rule errors** during creation
3. **Timestamps are set** (not null)
4. **IDs match** between related documents

---

## 📸 SCREENSHOTS TO TAKE

1. paymentRequests collection with 1 document
2. paymentEvents collection with 1 document
3. claims collection with 1 document

---

## ⏭️ NEXT STEP

After successful manual test:
- **Step 3:** Write unit tests for SMS parser
- **Test file:** `test/sms_parser_test.dart`

---

## 📝 NOTES

- የተጠቀምንበት Owner ID: +251964971641
- የተጠቀምንበት Employee ID: +251963971641
- Amount: 500.00 Birr = 50000 cents
- Reference: TXN123456TEST
- Bank: Telebirr

**ይህን document በእጅዎ ይያዙ - ለቀጣይ testing ያስፈልጋል!**
