# Phase 3: Payment Flow & SMS Integration - Task Breakdown

**Goal:** Automatically read bank notifications on owner's phone, match with employee payment requests, and enable owner verification.

---

## Task 1: Payment Notification Parser Service ⏳ IN PROGRESS
**File:** `lib/services/payment_notification_parser.dart`
**Details:** See `PHASE3_TASK_1_SPEC.md`
**Status:** Ready to implement

## Task 2: Payment Request Model & Firestore
**Files:** 
- `lib/models/payment_request.dart`
- `lib/models/payment_event.dart`
**Includes:** Deduplication, privacy rules (no raw payload to DB)

## Task 3: Firestore Security Rules
**File:** `firestore.rules` (update)
**Includes:** PaymentRequest, PaymentEvent collections

## Task 4: Employee Payment Request Form
**File:** `lib/employee_screens/payment_request_form.dart`
**Includes:** 30-minute TTL, amount validation

## Task 5: NotificationListenerService (Android)
**Files:** 
- `lib/services/notification_listener_service.dart`
- `android/app/src/main/kotlin/.../NotificationListener.kt`
**Includes:** Anti-spoofing (package name verification)

## Task 6: Payment Matching Logic
**File:** `lib/services/payment_matcher_service.dart`
**Includes:** Fuzzy name matching, time window, confidence scoring

## Task 7: Owner Verification UI
**File:** `lib/owner_screens/payment_verification_page.dart`
**Includes:** Review claims, approve/reject with reason

## Task 8: Status Updates & Real-time Notifications
**File:** `lib/services/payment_status_service.dart`
**Includes:** Employee notifications, payment limit integration

## Task 9: Firebase Remote Config for Parser Patterns (NEW)
**Files:**
- `lib/services/remote_parser_config.dart`
- Firebase Remote Config setup
**Includes:** Signed regex patterns, pattern versioning, fallback to hardcoded

---

## **📋 Task Mapping**

### **Task 1: Parser (IN PROGRESS)**
- ✅ Client-side processing (Rule 17 - Scalability)
- ✅ Deterministic output (Rule 3 - Deterministic Operations)
- ✅ Idempotent (Rule 19 - same input → same output)
- ✅ Fast execution (no network required)

**Scalability Impact:** Minimal (runs on owner device, no backend load)

---

### **Task 2: Data Models & Firestore** 
- ⚠️ **CRITICAL for scalability**
- ✅ Independent documents (Rule 17 - No Hot Documents)
- ✅ Business isolation (Rule 18 - Business Isolation)
- ✅ Idempotency (Rule 19 - reference-based doc IDs)
- ✅ Privacy (Rule 9 - no raw payload to DB)

**Scalability Impact:** HIGH (affects all future operations)

---

### **Task 3: Security Rules**
- ⚠️ **CRITICAL for security & isolation**
- ✅ Business isolation enforcement (Rule 18)
- ✅ Owner-only PaymentEvent writes (Rule 22)
- ✅ Employee: PaymentRequest/Claim only

**Scalability Impact:** MEDIUM (prevents unauthorized data access)

---

### **Task 4: Employee UI**
- ✅ Pagination (Rule 20)
- ✅ Listener lifecycle management (Rule 21)
- ✅ Offline UX (Rule 26 - offline capability)

**Scalability Impact:** MEDIUM (affects Firebase read costs)

---

### **Task 5: NotificationListener**
- ✅ Client-side processing (Rule 17)
- ✅ Retry logic with idempotency (Rule 19)
- ✅ Network failure handling
- ✅ Anti-spoofing (package name verification)

**Scalability Impact:** MEDIUM (creates PaymentEvents)

---

### **Task 6: Matching Logic**
- ✅ No amount-based identity (Rule 19)
- ✅ Human verification required
- ⚠️ **Concurrency-safe claims (Rule 23 - CRITICAL)**

**Scalability Impact:** HIGH (handles simultaneous claims)

---

### **Task 7: Owner Verification UI**
- ✅ Pagination (Rule 20)
- ✅ Listener lifecycle (Rule 21)
- ✅ Conflict resolution (Rule 23)

**Scalability Impact:** MEDIUM (owner workload)

---

### **Task 8: Status Updates & Notifications**
- ✅ FCM for push (not data storage)
- ✅ Firestore for state
- ✅ No sensitive data in FCM payload
- ✅ Payment limit integration

**Scalability Impact:** LOW (notification delivery)

---

### **Task 9: Remote Config (NEW)**
- ✅ Updatable regex patterns (Rule 12)
- ✅ Signature verification
- ✅ Fallback to hardcoded patterns

**Scalability Impact:** LOW (pattern updates without app redeployment)

---

## **🎯 Phase 3 Critical Path for Scalability**

### **Most Critical (Must Get Right):**
1. **Task 2** - Data model (independent docs, business isolation)
2. **Task 3** - Security rules (enforce isolation, permissions)
3. **Task 6** - Concurrency-safe claims (atomic operations)

### **Important (Affects Performance):**
4. **Task 4** - Pagination, listener management
5. **Task 5** - Idempotent event creation
6. **Task 7** - Owner UI performance

### **Nice to Have (Operational):**
7. **Task 8** - Notifications
8. **Task 9** - Remote config

---

**Status:** Task 1 in progress, scalability architecture documented
**Last Updated:** 2026-08-21
**Rules:** See `PAYBIRR_RULES.md` for development principles
**Architecture:** See `SCALABILITY_ARCHITECTURE.md` for detailed design
