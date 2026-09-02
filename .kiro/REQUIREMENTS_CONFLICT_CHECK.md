# Requirements Conflict Check - 2026-08-23

**Purpose:** Verify new requirements don't conflict with existing architecture

---

## 🔍 New Requirements Added

### **1. Masked Receiver Account Display to Employee**
- ✅ Bank-masked account (e.g., `1000******5463`) MAY be shown to employee
- ❌ Full account NEVER shown to employee
- Purpose: Business may have multiple accounts, employee needs to know which received payment

### **2. Offline-First Architecture**
- ✅ Parse locally (no network required)
- ✅ Store locally (SQLite)
- ✅ Queue for sync when online
- ❌ Never lose data due to network failure

---

## ✅ Conflict Check Results

### **1. Masked Receiver Account vs Privacy Rules**

**Existing Rule (from Phase 1):**
```
Employee MUST NOT see:
- currentBalanceMinor (owner's balance)
- full account number
- raw notification text
```

**New Rule:**
```
Employee MAY see:
- Bank-masked receiverAccount (e.g., 1000******5463)
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Existing rule protects FULL account
- New rule allows MASKED account (bank already masked it)
- Different data: full vs masked
- Business justification: operational need (multiple accounts)

**Resolution:**
```dart
// Employee projection logic (Task 2)
if (receiverAccount != null && receiverAccount.contains('*')) {
  // Bank-masked → safe to show
  employeePayload['receiverAccount'] = receiverAccount;
} else {
  // Full or null → omit or mask
  employeePayload['receiverAccount'] = null;
}
```

---

### **2. Offline Architecture vs Firestore-First**

**Existing Design:**
```
Employee creates request → Firestore
Owner receives notification → Firestore
Matching logic → Firestore queries
```

**New Requirement:**
```
Owner may be offline when notification arrives
→ Parse locally
→ Store locally
→ Sync when online
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Firestore remains source of truth (cloud layer)
- Local storage is CACHE + QUEUE (not replacement)
- Sync ensures eventual consistency
- Architecture becomes: Local-first → Firestore (sync layer) → Employee

**Resolution:**
```
Old: SMS → Parser → Firestore
New: SMS → Parser → LocalDB → [Queue] → Firestore (when online)
```

Firestore still acts as persistent sync layer (matches existing architecture).

---

### **3. Receiver Account Optional vs Sender Mandatory**

**Existing Rule:**
```dart
// Bank parser: Sender MANDATORY
if (senderName == null) {
  return ParseStatus.parsingFailed;
}
```

**New Rule:**
```dart
// Receiver account OPTIONAL
receiverAccount: null  // OK if not in notification
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Sender mandatory = financial verification (who paid)
- Receiver optional = operational info (which account)
- Different purposes, different criticality
- Both can coexist

---

### **4. Employee Request Customer Name Optional vs Parser Sender Mandatory**

**Existing (Task 1):**
```dart
// Bank parser: Sender MANDATORY
if (senderName == null) {
  return ParseStatus.parsingFailed;
}
```

**Clarified (2026-08-23):**
```dart
// Employee request: Customer name OPTIONAL
final note = noteController.text.trim();  // Can be empty
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Different contexts:
  - Parser = bank data (financial verification)
  - Request = user input (flexibility)
- Different validation rules for different purposes
- Already documented in EMPLOYEE_PAYMENT_REQUEST_RULES.md

---

### **5. Offline Parsing vs Rule 17 (Client-Side Processing)**

**Existing Rule 17:**
```
Client-side processing reduces backend load
Parser runs on owner device
```

**New Requirement:**
```
Parse locally even when offline
Store locally
Sync later
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Offline parsing STRENGTHENS Rule 17
- More client-side, less backend dependency
- Enhances scalability (no backend parsing needed)
- Firestore becomes sync layer (not processing layer)

---

### **6. Local Storage vs Rule 19 (Idempotency)**

**Existing Rule 19:**
```
Same notification → same referenceId → idempotent
Strong reference = doc ID
```

**New Requirement:**
```
Store locally first
Sync to Firestore later
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Idempotency preserved:
  - Strong reference → same Firestore doc ID (overwrite)
  - Fallback reference → time-window check
- Local storage doesn't break idempotency
- Sync queue ensures same event → same Firestore doc

**Resolution:**
```dart
// Local → Firestore sync
if (referenceType == ReferenceType.strong) {
  // Use reference as doc ID (idempotent)
  await firestore.doc(referenceId).set(data);
} else {
  // Fallback → check for duplicates first
  final exists = await checkDuplicate(referenceId, timeWindow);
  if (!exists) {
    await firestore.collection('events').add(data);
  }
}
```

---

### **7. Offline Queue vs Rule 3 (Deterministic Operations)**

**Existing Rule 3:**
```
Same input → same output (always)
Parser must be deterministic
```

**New Requirement:**
```
Queue events for sync
Retry failed syncs
```

**Conflict?** ❌ **NO CONFLICT**

**Reason:**
- Parser remains deterministic (Rule 3 unchanged)
- Sync queue is AFTER parsing (different layer)
- Same notification → same parsed result (deterministic)
- Sync retry doesn't change parsed data

---

## 🎯 Summary

| New Requirement | Existing Rule | Conflict? | Resolution |
|----------------|---------------|-----------|------------|
| **Masked receiver to employee** | Privacy (no full account) | ❌ NO | Masked ≠ Full |
| **Offline-first** | Firestore-based | ❌ NO | Local cache + sync |
| **Receiver optional** | Sender mandatory | ❌ NO | Different fields |
| **Customer name optional** | Parser sender mandatory | ❌ NO | Different contexts |
| **Offline parsing** | Rule 17 (client-side) | ❌ NO | Strengthens rule |
| **Local storage** | Rule 19 (idempotency) | ❌ NO | Preserved |
| **Sync queue** | Rule 3 (deterministic) | ❌ NO | Different layer |

---

## ✅ Conclusion

**All new requirements are compatible with existing architecture.**

**No breaking changes required.**

**New features ENHANCE existing design:**
- Masked account → better operational visibility
- Offline-first → better reliability
- Local storage → better scalability
- Sync queue → better network resilience

---

**Verified By:** Architecture Audit  
**Date:** 2026-08-23  
**Status:** ✅ NO CONFLICTS FOUND
