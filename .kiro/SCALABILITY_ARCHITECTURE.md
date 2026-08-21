# PayBirr High-Concurrency & Scalability Architecture

**Purpose:** Ensure PayBirr handles multiple businesses, employees, and simultaneous payments without performance degradation, data corruption, or excessive Firebase costs.

**Status:** Architecture Contract (v1.0)
**Last Updated:** 2026-08-21

---

## 📐 Architecture Principles

### **Core Mantra:**
```
SCALE BY DISTRIBUTION, NOT BY ONE GIANT DOCUMENT
```

### **Five Pillars:**
1. **Distribution** - Independent documents, not nested arrays
2. **Isolation** - Business data separation
3. **Efficiency** - Read/write/listen only what's needed
4. **Safety** - Concurrency-safe operations
5. **Trust** - Owner-originated payment events only

---

## 🗄️ Data Model Architecture

### **1. No Hot Documents**
✅ Each PaymentEvent = separate document
✅ Each PaymentRequest = separate document
❌ NOT: One document with array of all payments

**Why:** Concurrent writes, document size limits, scalability

**Implementation:** Task 2 (Firestore collections)

---

### **2. Business Isolation**
```
Structure:
businesses/{businessId}/
  ├─ paymentEvents/{eventId}
  ├─ paymentRequests/{requestId}
  └─ claims/{claimId}
```

**Security:**
- User can ONLY access their business
- Cross-business access = FORBIDDEN
- Enforced by Firestore Security Rules

**Implementation:** Task 2 (data model), Task 3 (security rules)

---

### **3. Idempotency Strategy**

**Priority 1: Provider Reference**
```dart
documentId = providerReferenceId  // e.g., "TXN123456"
// Same notification twice → Same doc ID → Firestore rejects
```

**Priority 2: Composite Fallback (WEAK)**
```dart
documentId = "COMPOSITE_${provider}_${amount}_${timestamp}"
// Mark as WEAK - not reliable for deduplication
```

**Implementation:** Task 1 (parser), Task 2 (Firestore write)

---

## 🔒 Write Architecture

### **Payment Event Creation Flow:**
```
Owner Phone Notification
    ↓
NotificationListenerService (Task 5)
    ↓
PaymentNotificationParser (Task 1)
    ↓
Local Validation
    ↓
Trusted PaymentEvent
    ↓
Firestore (Owner-side write)
```

**Critical Rules:**
- ✅ Owner creates PaymentEvent
- ❌ Employee CANNOT create PaymentEvent
- ✅ Employee creates PaymentRequest, Claim only
- ✅ Enforced by Security Rules (Task 3)

**Why:** Prevent fake payment injection attacks

---

## ⚡ Performance Architecture

### **1. Pagination (Required)**
```dart
// First page
.limit(20)

// Next page  
.startAfterDocument(lastDoc).limit(20)
```

**UI Pattern:**
- Initial load: 20 records
- Load more button
- Pull to refresh

**Implementation:** Task 4, Task 7 (history screens)

---

### **2. Firestore Indexing**

**Index These Queries:**
```
- businessId + createdAt + status
- businessId + employeeId + createdAt
- businessId + referenceId (for deduplication)
```

**Do NOT index everything blindly**
- Identify query patterns first
- Create indexes as needed
- Monitor Firebase console for missing indexes

**Implementation:** Task 3 (firestore.indexes.json)

---

### **3. Real-Time Listener Management**

**Lifecycle:**
```dart
@override
void initState() {
  // Open listener ONLY for this screen's data
  _listener = firestore
    .collection('businesses/$businessId/paymentEvents')
    .where('status', isEqualTo: 'pending')
    .where('businessId', isEqualTo: businessId)  // Scope!
    .snapshots()
    .listen(_handleUpdate);
}

@override
void dispose() {
  _listener?.cancel();  // REQUIRED!
  super.dispose();
}
```

**Rules:**
- Open listener ONLY when real-time is essential
- Scope to specific business/user
- Close when screen disposes
- Do NOT leave listeners running forever

**Implementation:** Task 4, Task 7 (real-time screens)

---

### **4. Client-Side Processing**

**Process Locally:**
- ✅ Notification parsing (Task 1)
- ✅ Text normalization
- ✅ Amount extraction
- ✅ Reference extraction
- ✅ Local validation

**Process Server-Side:**
- ✅ Financial authorization
- ✅ Security rules enforcement
- ✅ Final state changes

**Why:** Reduce backend load, work offline, faster UX

---

## 🔐 Security Architecture

### **1. Firestore Security Rules**

**Enforced Rules:**
```javascript
// Employee CANNOT create PaymentEvent
match /businesses/{businessId}/paymentEvents/{eventId} {
  allow create: if request.auth.uid == ownerUid;  // Owner only!
  allow read: if userBelongsToThisBusiness();
}

// Business isolation
match /businesses/{businessId}/{document=**} {
  allow read, write: if userBelongsToThisBusiness();
}
```

**Implementation:** Task 3 (firestore.rules)

---

### **2. Rate Limiting (Future)**

**Protect Against:**
- Spam PaymentRequest creation
- Spam Claim attempts
- Auth endpoint abuse

**Strategy:**
- Backend-side enforcement
- Do NOT block legitimate payment notifications
- Exponential backoff on errors

**Implementation:** Post-V1 (Cloud Functions or backend service)

---

## ⚔️ Concurrency Architecture

### **1. Atomic Claims**

**Problem:**
Two employees claim same payment simultaneously

**Solution:**
```dart
// Use Firestore transaction
final result = await firestore.runTransaction((txn) async {
  final event = await txn.get(paymentEventRef);
  
  if (event.data()!['isClaimed'] == true) {
    throw Exception('Already claimed');
  }
  
  txn.update(paymentEventRef, {'isClaimed': true});
  txn.set(claimRef, claimData);
});
```

**Implementation:** Task 6 (claim logic)

---

### **2. No Amount-Based Matching**

**Problem:**
Two employees send 500 ETB at same time

**Wrong Solution:**
```dart
// ❌ BAD: amount + time = identity
if (amount == 500 && withinTimeWindow) {
  match = true;
}
```

**Correct Solution:**
```
Flow:
1. Employee creates PaymentRequest (expected)
2. Owner SMS creates PaymentEvent (actual)
3. Employee creates Claim (links request + event)
4. Owner verifies name match
5. Owner approves/rejects Claim
```

**Implementation:** Task 6 (matcher), Task 7 (verification UI)

---

## 💰 Cost Control Architecture

### **1. Minimize Reads**
- ✅ Use pagination (not full collection scans)
- ✅ Scope queries to businessId
- ✅ Close listeners when not needed
- ❌ Do NOT read entire history

### **2. Minimize Writes**
- ✅ Idempotent writes (reference-based IDs)
- ✅ Batch related updates
- ❌ Do NOT create redundant documents

### **3. Minimize Listeners**
- ✅ One listener per active screen
- ✅ Scoped to relevant data only
- ❌ Do NOT open listeners on every screen

**Monitoring:** Firebase Console → Usage tab

---

## 🌐 Network Architecture

### **1. Offline Support**
```dart
// Firestore offline persistence
FirebaseFirestore.instance.settings = Settings(
  persistenceEnabled: true,
  cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
);
```

**Behavior:**
- Cached data shows instantly
- Writes queue when offline
- Sync when network returns

**Important:**
- ❌ Cached data ≠ Trusted payment confirmation
- ✅ Owner-originated PaymentEvent = Source of truth

---

### **2. Retry Logic**

**Strategy:**
- Exponential backoff
- Bounded retries (max 3-5)
- Idempotent operations (no duplicate events)

**Implementation:** Task 5 (NotificationListener retry)

---

## 📊 Monitoring Architecture (Future)

### **Metrics to Track:**
- Parser success/failure rate
- PaymentEvent creation rate
- Claim success/failure rate
- Firestore read/write counts
- Listener connection counts
- Error rates by type

**Tools:**
- Firebase Crashlytics
- Firebase Performance Monitoring
- Custom logging (non-sensitive data only)

**Important:** Do NOT log raw notification text (privacy)

**Implementation:** Post-V1

---

## 🧪 Testing Architecture

### **1. Unit Tests**
- Parser (Task 1): 15+ test cases
- Models (Task 2): Serialization tests
- Validators: Edge cases

### **2. Integration Tests**
- Firestore rules (Task 3): Permission tests
- End-to-end flows (Task 8)

### **3. Load Tests (Pre-Production)**

**Scenarios:**
```
- 100 businesses
- 10 employees per business
- 5 simultaneous claims on same payment
- 10 payment notifications per second
- Network failures and retries
```

**Look For:**
- Race conditions
- Duplicate events
- Permission bypasses
- Slow queries (>1s)
- Memory leaks
- Listener explosion

---

## 📋 Task Mapping

### **Task 1: Parser**
- ✅ Client-side processing
- ✅ Deterministic output
- ✅ Idempotent (same input → same output)

### **Task 2: Data Models**
- ✅ Independent documents (no hot docs)
- ✅ Business isolation (collection structure)
- ✅ Idempotency (reference-based doc IDs)
- ✅ Privacy (no raw payload to DB)

### **Task 3: Security Rules**
- ✅ Business isolation enforcement
- ✅ Owner-only PaymentEvent writes
- ✅ Employee: PaymentRequest/Claim only

### **Task 4: Employee UI**
- ✅ Pagination
- ✅ Listener lifecycle management
- ✅ Offline UX

### **Task 5: NotificationListener**
- ✅ Client-side processing
- ✅ Retry logic with idempotency
- ✅ Network failure handling

### **Task 6: Matching**
- ✅ No amount-based identity
- ✅ Human verification required
- ✅ Concurrency-safe claims

### **Task 7: Owner Verification UI**
- ✅ Pagination
- ✅ Listener lifecycle
- ✅ Conflict resolution

### **Task 8: Notifications**
- ✅ FCM for push (not data storage)
- ✅ Firestore for state
- ✅ No sensitive data in FCM payload

### **Task 9: Remote Config**
- ✅ Updatable regex patterns
- ✅ Signature verification
- ✅ Fallback to hardcoded

---

## ⚠️ Critical Constraints

### **DO:**
- ✅ Design for 100-1000 businesses first
- ✅ Scale by distribution (independent docs)
- ✅ Enforce business isolation
- ✅ Use idempotent operations
- ✅ Manage listener lifecycle
- ✅ Implement pagination
- ✅ Make claims concurrency-safe

### **DO NOT:**
- ❌ Build for 10,000 businesses on day 1
- ❌ Use hot documents (nested arrays)
- ❌ Allow cross-business data access
- ❌ Trust amount + time for identity
- ❌ Leave listeners running forever
- ❌ Load entire collections
- ❌ Allow race conditions in claims

---

## 🎯 Success Criteria

**Scalability:**
- ✅ 100 businesses without performance issues
- ✅ 10 simultaneous claims handled correctly
- ✅ No duplicate payment events
- ✅ <1s query response time

**Security:**
- ✅ Business data isolation enforced
- ✅ No fake PaymentEvent injection possible
- ✅ Concurrency-safe claim resolution

**Cost:**
- ✅ Firebase usage within free tier for first 100 businesses
- ✅ No unnecessary reads/writes/listeners

**Reliability:**
- ✅ Offline mode works correctly
- ✅ Network failures recover gracefully
- ✅ No data loss or corruption

---

**Last Updated:** 2026-08-21
**Version:** 1.0
**Status:** Architecture Contract (Active)
