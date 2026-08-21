# Payment Matching Rules & Logic

**Purpose:** Automatic matching of employee PaymentRequest with owner PaymentEvent (from bank SMS)

**Status:** Design approved for Task 6 implementation
**Last Updated:** 2026-08-21

---

## 🎯 The Problem

### **Real-World Scenario:**
```
Time: 2:00 PM
Store: አበበ ሱቅ

1. Customer buys flour (500 ብር)
2. Employee creates PaymentRequest:
   - Amount: 500 ብር
   - Sender: "አበበ ከበደ"
   - Note: "ዱቄት"
   
3. Customer goes to bank/mobile money
   
4. Bank SMS arrives on OWNER phone:
   "500.00 Birr received from ABEBE KEBEDE
    Ref: TXN123456
    Time: 2:05 PM"
    
5. PayBirr reads SMS → PaymentEvent

❓ QUESTION: How do we match request + event?
```

---

## ✅ Matching Strategy (Multi-Factor)

### **Factor 1: Amount (EXACT match required)**

```dart
bool amountMatches(PaymentRequest req, PaymentEvent event) {
  return req.amountMinor == event.amountMinor;
}

// Example:
// Request: 50000 (500.00 ብር)
// Event:   50000 (500.00 ብር)
// → MATCH ✅
```

**Why exact?**
- Money must be precise (no ±5 ብር tolerance)
- Integer comparison (no floating point errors)

---

### **Factor 2: Sender Name (FUZZY match)**

```dart
enum NameMatchLevel {
  exact,      // "አበበ ከበደ" == "አበበ ከበደ"
  close,      // "አበበ ከበደ" vs "ABEBE KEBEDE" (transliteration)
  partial,    // "አበበ ከበደ" vs "አበበ ከ" (SMS truncation)
  different,  // "አበበ" vs "ጌታቸው"
}

NameMatchLevel compareNames(String expected, String actual) {
  // Normalize: lowercase, trim, remove extra spaces
  final exp = _normalize(expected);
  final act = _normalize(actual);
  
  // Exact match
  if (exp == act) return NameMatchLevel.exact;
  
  // Close match (handle transliteration)
  // "አበበ" vs "ABEBE", "ከበደ" vs "KEBEDE"
  if (_transliterationMatch(exp, act)) {
    return NameMatchLevel.close;
  }
  
  // Partial match (SMS truncation)
  // "አበበ ከበደ" contains "አበበ ከ"
  if (exp.contains(act) || act.contains(exp)) {
    return NameMatchLevel.partial;
  }
  
  // Different
  return NameMatchLevel.different;
}
```

**Name Matching Rules:**

| Expected       | Actual        | Level     | Match? |
|----------------|---------------|-----------|--------|
| "አበበ ከበደ"     | "አበበ ከበደ"     | exact     | ✅ YES |
| "አበበ ከበደ"     | "ABEBE KEBEDE"| close     | ✅ YES |
| "አበበ ከበደ"     | "አበበ ከ"       | partial   | ⚠️ MAYBE |
| "አበበ ከበደ"     | "ጌታቸው ተስፋዬ" | different | ❌ NO  |

---

### **Factor 3: Time Window**

```dart
bool withinTimeWindow(PaymentRequest req, PaymentEvent event) {
  final requestTime = req.createdAt;
  final eventTime = event.sourceEventTime;
  
  // Event must come AFTER request
  if (eventTime.isBefore(requestTime)) return false;
  
  // Event must come within 30 minutes
  final diff = eventTime.difference(requestTime);
  return diff.inMinutes <= 30;  // 30-minute window
}
```

**Why 30 minutes?**
- Customer needs time to go to bank/mobile money
- Typical payment takes 5-15 minutes
- 30 minutes = safe buffer

**Edge Cases:**
- ❌ Event BEFORE request → NO (time travel!)
- ❌ Event 2 hours after request → NO (too late, probably different payment)
- ✅ Event 10 minutes after request → YES

---

### **Factor 4: Request Status**

```dart
bool canBeMatched(PaymentRequest req) {
  return req.status == PaymentRequestStatus.pending &&
         !req.isExpired;  // Not expired (< 30 min old)
}
```

**Only pending requests can be matched:**
- ✅ `pending` → Available for matching
- ❌ `matched` → Already matched
- ❌ `confirmed` → Already confirmed
- ❌ `expired` → Too old
- ❌ `cancelled` → Cancelled by employee

---

## 🎯 Matching Algorithm

### **Step 1: Find Candidate Matches**

```dart
List<MatchCandidate> findMatches(PaymentEvent event) {
  final candidates = <MatchCandidate>[];
  
  // Query Firestore for pending requests
  final pendingRequests = await firestore
    .collection('businesses/${event.businessId}/paymentRequests')
    .where('status', isEqualTo: 'pending')
    .where('amountMinor', isEqualTo: event.amountMinor)  // ✅ Exact amount
    .get();
  
  for (final req in pendingRequests.docs) {
    final request = PaymentRequest.fromFirestore(req);
    
    // Check time window
    if (!withinTimeWindow(request, event)) continue;
    
    // Compare names
    final nameMatch = compareNames(
      request.senderName,
      event.senderName,
    );
    
    // Calculate confidence score
    final confidence = _calculateConfidence(
      nameMatch: nameMatch,
      timeDiff: event.sourceEventTime.difference(request.createdAt),
    );
    
    candidates.add(MatchCandidate(
      request: request,
      event: event,
      nameMatchLevel: nameMatch,
      confidence: confidence,
    ));
  }
  
  // Sort by confidence (highest first)
  candidates.sort((a, b) => b.confidence.compareTo(a.confidence));
  
  return candidates;
}
```

---

### **Step 2: Confidence Scoring**

```dart
double _calculateConfidence({
  required NameMatchLevel nameMatch,
  required Duration timeDiff,
}) {
  double score = 0.0;
  
  // Name match scoring (0.0 - 0.7)
  switch (nameMatch) {
    case NameMatchLevel.exact:
      score += 0.7;  // 70% - perfect match
      break;
    case NameMatchLevel.close:
      score += 0.6;  // 60% - transliteration
      break;
    case NameMatchLevel.partial:
      score += 0.4;  // 40% - SMS truncation
      break;
    case NameMatchLevel.different:
      score += 0.0;  // 0% - no match
      break;
  }
  
  // Time proximity scoring (0.0 - 0.3)
  final minutes = timeDiff.inMinutes;
  if (minutes <= 5) {
    score += 0.3;  // 30% - very recent
  } else if (minutes <= 15) {
    score += 0.2;  // 20% - recent
  } else if (minutes <= 30) {
    score += 0.1;  // 10% - within window
  }
  
  return score.clamp(0.0, 1.0);
}
```

**Confidence Levels:**
- **0.9 - 1.0** (90-100%) → 🟢 Auto-match (exact name + very recent)
- **0.7 - 0.89** (70-89%) → 🟡 Suggest match (show to employee)
- **0.5 - 0.69** (50-69%) → 🟠 Possible match (needs verification)
- **< 0.5** (< 50%) → 🔴 Low confidence (manual claim)

---

## 🤖 Auto-Match vs Manual Claim

### **Scenario A: High Confidence (Auto-Match)**

```
Request:
  - Amount: 500.00 ብር
  - Sender: "አበበ ከበደ"
  - Time: 2:00 PM

Event (SMS):
  - Amount: 500.00 ብር
  - Sender: "አበበ ከበደ"
  - Time: 2:05 PM

Match:
  - Amount: ✅ Exact
  - Name: ✅ Exact
  - Time: ✅ 5 minutes
  - Confidence: 100%

Action: AUTO-MATCH ✅
  → PaymentRequest status = matched
  → Employee notification: "500 ብር ገብቷል"
```

---

### **Scenario B: Medium Confidence (Suggest)**

```
Request:
  - Amount: 500.00 ብር
  - Sender: "አበበ ከበደ"
  - Time: 2:00 PM

Event (SMS):
  - Amount: 500.00 ብር
  - Sender: "ABEBE K"  ⚠️ Partial name
  - Time: 2:12 PM

Match:
  - Amount: ✅ Exact
  - Name: ⚠️ Partial (SMS truncation)
  - Time: ✅ 12 minutes
  - Confidence: 70%

Action: SHOW TO EMPLOYEE 🟡
  → Employee sees suggested match
  → "500 ብር ከ ABEBE K - ይህ የእርስዎ ነው?"
  → [አዎ] [አይ]
```

---

### **Scenario C: Low Confidence (Manual Claim)**

```
Request:
  - Amount: 500.00 ብር
  - Sender: "አበበ ከበደ"
  - Time: 2:00 PM

Event (SMS):
  - Amount: 500.00 ብር
  - Sender: "ጌታቸው ተስፋዬ"  ❌ Different name
  - Time: 2:03 PM

Match:
  - Amount: ✅ Exact
  - Name: ❌ Different
  - Time: ✅ 3 minutes
  - Confidence: 40%

Action: NO AUTO-MATCH ❌
  → Employee must manually claim
  → Goes to "Unclaimed Payments" screen
  → Owner must verify
```

---

## 🚨 Edge Cases & Solutions

### **Case 1: Two employees, same amount, same time**

```
Employee A: 500 ብር from "አበበ"
Employee B: 500 ብር from "ጌታቸው"

SMS arrives: 500 ብር from "አበበ"

Solution:
  1. Match with Employee A (name matches)
  2. Employee B sees no match
  3. If Employee B claims → Owner must verify
```

---

### **Case 2: SMS arrives before request (unusual)**

```
2:00 PM: SMS arrives (500 ብር)
2:05 PM: Employee creates request (500 ብር)

Solution:
  → NO AUTO-MATCH (event before request = invalid)
  → Employee must manually claim unclaimed event
```

---

### **Case 3: Multiple requests, one SMS**

```
Employee A: 500 ብር from "አበበ" (2:00 PM)
Employee B: 500 ብር from "አበበ" (2:01 PM)

SMS: 500 ብር from "አበበ" (2:05 PM)

Solution:
  1. Both are candidates
  2. Employee A: 5 min difference → confidence 95%
  3. Employee B: 4 min difference → confidence 96%
  4. NO AUTO-MATCH (ambiguous)
  5. Both employees see suggested match
  6. First to claim wins
  7. Owner verifies
```

---

## 🔒 Security Considerations

### **1. No Amount-Only Matching**
```dart
// ❌ WRONG:
if (request.amount == event.amount) {
  return true;  // DANGEROUS!
}

// ✅ CORRECT:
if (request.amount == event.amount &&
    nameMatch != NameMatchLevel.different &&
    withinTimeWindow(request, event)) {
  return candidate;  // Multiple factors
}
```

---

### **2. First Claim Wins (Concurrency)**
```dart
// Use Firestore transaction
await firestore.runTransaction((txn) async {
  final event = await txn.get(eventRef);
  
  if (event.data()!['isClaimed'] == true) {
    throw Exception('Already claimed');
  }
  
  txn.update(eventRef, {'isClaimed': true});
  txn.update(requestRef, {'status': 'matched'});
});
```

---

### **3. Owner Final Verification**
```
Even with 100% confidence:
  → Owner still sees the match
  → Owner can approve/reject
  → Owner has final say
```

---

## 📊 Implementation in Task 6

### **Files to Create:**
```
lib/services/payment_matcher_service.dart
  ├─ NameMatcher (fuzzy comparison)
  ├─ TimeWindowChecker
  ├─ ConfidenceCalculator
  └─ MatchCandidateFinder

lib/models/match_candidate.dart
  - MatchCandidate class
  - NameMatchLevel enum
  - Confidence scoring
```

### **Firestore Queries:**
```dart
// Find pending requests with same amount
.where('status', isEqualTo: 'pending')
.where('amountMinor', isEqualTo: eventAmount)
.where('createdAt', isGreaterThan: eventTime - 30 minutes)
```

---

## ✅ Success Criteria

**Matching Quality:**
- ✅ 90%+ of exact matches auto-matched
- ✅ < 1% false positives
- ✅ Ambiguous cases require owner verification

**Performance:**
- ✅ Matching completes in < 500ms
- ✅ Works offline (cached data)
- ✅ Handles 10+ simultaneous matches

**UX:**
- ✅ Employee sees instant confirmation (high confidence)
- ✅ Employee sees suggestions (medium confidence)
- ✅ Employee can manually claim (low confidence)
- ✅ Owner has final verification power

---

**Status:** Ready for implementation in Task 6
**Dependencies:** Task 1 (Parser), Task 2 (Models), Task 4 (Employee UI)
**Priority:** HIGH (core feature)
