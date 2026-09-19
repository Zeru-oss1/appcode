# ONLINE-GATED Business Creation Architecture (V1)

## Executive Summary

**Decision Date:** 2025-01-XX  
**Status:** ✅ IMPLEMENTED  
**Rationale:** Simplified business creation for V1 by enforcing server authority before any local state commitment.

### Core Principle: Rule 26 (Don't Overengineer V1) + Rule 2 (Fail Closed)

A business is created **exactly ONCE**. Overengineering an offline-first caching and rollback system for a one-time setup event is explicitly forbidden and induces catastrophic data loss upon 403 rollbacks.

---

## Architecture Changes

### 1. Business Creation - STRICTLY ONLINE-GATED

**OLD (Flawed - OFFLINE-FIRST):**
```
1. Generate businessId client-side
2. Write to EncryptedSharedPreferences IMMEDIATELY
3. Arm native SyncQueue
4. Issue Firestore write (queued if offline)
5. Attach rollback listener (detect 403 → rollback)
```

**❌ Problems:**
- SMS queue armed BEFORE server confirmation
- Phantom businessId can capture payments that belong to no business
- Complex rollback logic with listener + failed_events table
- Violates Rule 2 (Fail Closed) and Rule 26 (Don't Overengineer V1)

**NEW (Correct - ONLINE-GATED):**
```
1. Generate businessId client-side (Firestore 20-char auto-ID)
2. Write to Firestore and WAIT FOR SERVER CONFIRMATION
3. Verify snapshot.metadata.isFromCache == false
4. ONLY AFTER server success: Save to EncryptedSharedPreferences
5. ONLY AFTER Step 4: Arm native SyncQueue
```

**✅ Benefits:**
- Server authority prevents phantom businessIds
- No SMS queue armed until business is confirmed
- Zero rollback complexity
- Simple, deterministic, V1-appropriate

**Implementation:** `lib/services/firebase_service.dart::createOwnerBusiness()`

---

### 2. Crash Recovery - DETERMINISTIC STATE

**OLD (Complex - POINTER Recovery):**
```
1. Read EncryptedSharedPreferences
2. If empty, read owners/{ownerUid} pointer document
3. Check pending events for reconciliation
4. Complex logic with isActive + orderBy (requires composite indexes)
```

**❌ Problems:**
- Pointer documents add unnecessary complexity
- Requires composite Firestore indexes that crash on first query
- Reconciliation logic overengineered for V1

**NEW (Simple - DIRECT Query):**
```
1. Read EncryptedSharedPreferences (instant, zero network)
2. If empty, query: where('ownerId', isEqualTo: uid).limit(1)
3. If offline + empty, throw NETWORK_REQUIRED_FOR_RECOVERY
4. NEVER generate temporary local IDs
```

**✅ Benefits:**
- Single index (ownerId) - standard Firestore field
- Deterministic: any business in Firestore is valid (server-confirmed)
- No reconciliation needed (ONLINE-GATED prevents orphans)
- Offline scenario handled gracefully with clear error

**Implementation:** 
- `lib/services/firebase_service.dart::getUserBusinessId()`
- `lib/main.dart::_recoverBusinessIdIfNeeded()`

---

### 3. Removed Components (Rollback System)

#### Flutter (Dart) Removed:
- `lib/services/firebase_service.dart::_attachWriteCompletionListener()` - Entire rollback listener method

#### Kotlin (Android) Removed:

**MainActivity.kt - MethodChannel handlers:**
- `encrypted_prefs::setBusinessIdConfirmed` - No longer needed
- `encrypted_prefs::getBusinessIdConfirmed` - No longer needed
- `sync_queue::moveEventsToFailed` - Rollback logic removed
- `sync_queue::getPendingEventsForReconciliation` - Reconciliation removed
- `sync_queue::getEventsNeedingConfirmation` - Confirmation tracking removed
- `sync_queue::confirmEventAsOrphan` - Orphan handling removed
- `sync_queue::checkBusinessIdExists` - Existence check removed

**EncryptedPrefsManager.kt - Methods:**
- `setBusinessIdConfirmed()` - Queue barrier flag removed
- `getBusinessIdConfirmed()` - Queue barrier flag removed
- `KEY_BUSINESS_ID_CONFIRMED` constant removed

**NativePaymentDatabase.kt - Methods (Unused):**
- `moveEventsToFailed()` - Failed events table logic
- `getPendingEventsWithBusinessId()` - Pending event queries
- `getEventsNeedingConfirmation()` - Confirmation queries
- `confirmEventAsOrphan()` - Orphan marking

**Note:** Database methods remain in code but are unused. Can be removed in future cleanup.

---

## Data Flow (V1 Simplified)

### Happy Path: New Business Creation

```
┌─────────────────────────────────────────────────────────────┐
│ 1. Owner Dashboard → "Continue" button                      │
│    - UI shows non-dismissible loading state                 │
│    - User CANNOT dismiss (BLOCKS until complete)            │
└─────────────────────────────────────────────────────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 2. FirebaseService.createOwnerBusiness()                    │
│    - Generate businessId = Firestore auto-ID (20 chars)     │
│    - Firestore write: businesses/{businessId}               │
│    - WAIT for server (await + verify !isFromCache)          │
└─────────────────────────────────────────────────────────────┘
                            ↓
                    ┌───────────────┐
                    │ Server 200 OK │
                    └───────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 3. Local State Commitment (ONLY after server confirms)      │
│    - Save to EncryptedSharedPreferences                     │
│    - Call notification_listener::setBusinessId              │
│    - Schedule FirestoreSyncWorker                           │
│    - Native SMS queue now ARMED                             │
└─────────────────────────────────────────────────────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 4. Navigation → Owner Dashboard                             │
│    - businessId persisted                                   │
│    - Payment tracking active                                │
└─────────────────────────────────────────────────────────────┘
```

### Failure Path: Network Unavailable

```
┌─────────────────────────────────────────────────────────────┐
│ 1. Owner Dashboard → "Continue" button                      │
│    - UI shows loading state                                 │
└─────────────────────────────────────────────────────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 2. FirebaseService.createOwnerBusiness()                    │
│    - Firestore write times out / throws exception           │
└─────────────────────────────────────────────────────────────┘
                            ↓
                    ┌───────────────┐
                    │  Network Error│
                    └───────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 3. Error Handled Gracefully                                 │
│    - Exception caught in try/catch                          │
│    - Error shown to user: "Network required"                │
│    - User remains on setup screen                           │
│    - ZERO local state committed                             │
│    - SMS queue NOT armed                                    │
└─────────────────────────────────────────────────────────────┘
```

### Recovery Path: App Reinstalled

```
┌─────────────────────────────────────────────────────────────┐
│ 1. App Launch → main.dart::_recoverBusinessIdIfNeeded()    │
│    - EncryptedSharedPreferences is EMPTY (fresh install)    │
└─────────────────────────────────────────────────────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 2. FirebaseService.getUserBusinessId()                      │
│    - Query: where('ownerId', isEqualTo: currentUid).limit(1)│
└─────────────────────────────────────────────────────────────┘
                            ↓
                    ┌───────────────┐
                    │ Online + Found│
                    └───────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ 3. Business Recovered                                       │
│    - businessId retrieved from Firestore                    │
│    - Saved to EncryptedSharedPreferences                    │
│    - FirestoreSyncWorker scheduled                          │
│    - User proceeds to dashboard                             │
└─────────────────────────────────────────────────────────────┘
```

---

## Schema Changes

### Firestore Collections

#### `businesses/{businessId}` - FLAT SCHEMA (V1)
```javascript
{
  businessId: "AbCdEfGhIjKlMnOpQrSt",  // Firestore auto-ID (20 chars)
  ownerId: "firebase-auth-uid",         // Owner's Firebase Auth UID
  ownerPhoneNumber: "+251912345678",
  businessName: "My Coffee Shop",
  isPremium: false,                     // V1: Always false
  todayEventCount: 0,
  todayEventDate: Timestamp,
  createdAt: Timestamp,
  updatedAt: Timestamp
}
```

**V1 Exclusions:**
- ❌ `ownerUidHistory[]` - Not needed (single owner V1)
- ❌ `branchCount` - Not needed (single location V1)
- ❌ `isActive` - Not needed (no deactivation in V1)

#### `owners/{ownerUid}` - POINTER DOCUMENT (Optional)
```javascript
{
  businessId: "AbCdEfGhIjKlMnOpQrSt",
  createdAt: Timestamp,
  updatedAt: Timestamp
}
```

**Note:** Pointer documents are created for compatibility but NOT used in recovery logic. Direct query on `businesses` collection is preferred.

---

## Error Handling

### User-Facing Errors

#### Network Required (Recovery)
```dart
Exception('NETWORK_REQUIRED_FOR_RECOVERY')
```
**UI Response:** Show dialog "Internet connection required for initial setup"

#### Creation Failed
```dart
Exception('Server confirmation failed - write may be cached/offline')
```
**UI Response:** Show error "Unable to create business. Please check your connection."

#### Permission Denied (403)
```dart
FirebaseException(code: 'permission-denied')
```
**UI Response:** Show error "Access denied. Please contact support."

---

## Testing Checklist

### Scenarios to Test

- [ ] **Happy Path:** Create business with stable network → Success
- [ ] **Offline Creation:** Attempt create while offline → Error, no local state
- [ ] **Recovery Online:** Reinstall app with network → Business recovered
- [ ] **Recovery Offline:** Reinstall app without network → Block with clear message
- [ ] **Multiple Attempts:** Retry creation after failure → No duplicate businesses
- [ ] **Fast Double-Tap:** Tap "Continue" twice rapidly → Only one creation (in-flight guard)
- [ ] **SMS During Setup:** Receive payment SMS during creation → NOT queued until confirmed

### Verification Commands

```bash
# Check Firebase logs
flutter logs | grep "\[ONLINE-GATED\]"

# Check recovery logs
flutter logs | grep "\[RECOVERY\]"

# Verify businessId in Firestore Console
# businesses collection → should show single doc per owner

# Verify no orphaned SMS in SQLite
adb shell "run-as com.example.paybirr sqlite3 /data/data/com.example.paybirr/databases/native_payments.db 'SELECT * FROM payment_events WHERE sync_status = \"pending\";'"
```

---

## Migration Notes

### For Existing Users

**No migration needed.** Users who already have a business will:
1. Have businessId in EncryptedSharedPreferences → Continue normally
2. Missing local storage → Recovery query finds existing business

### For New Users

All new users will follow ONLINE-GATED flow. No legacy offline-first code paths executed.

---

## Performance Impact

### Before (OFFLINE-FIRST):
- Write latency: ~0ms (local write, queue to Firestore)
- Rollback risk: HIGH (phantom businessId if 403)
- Complexity: HIGH (listener + reconciliation + failed_events)

### After (ONLINE-GATED):
- Write latency: ~200-500ms (wait for server)
- Rollback risk: ZERO (no local state until confirmed)
- Complexity: LOW (simple await + verify)

**Trade-off:** 200-500ms delay during one-time setup is acceptable for guaranteed correctness.

---

## Future Considerations (V2+)

### When to Reconsider Offline-First:

1. **Multi-branch businesses** - Owner creates branches while offline
2. **High-latency regions** - Network consistently >2s roundtrip
3. **Frequent updates** - Business settings changed multiple times daily

### V2 Enhancements (If Needed):

- Optimistic updates with conflict resolution
- Composite indexes for `isActive + createdAt` queries
- Branch management with `ownerUidHistory`
- Premium tier with `branchCount` tracking

**Decision Point:** Wait for user feedback. Do NOT prematurely optimize.

---

## Compliance with Rules

### ✅ Rule 2: Fail Closed
- Network failure → User blocked with clear error
- No phantom IDs generated
- Server authority enforced

### ✅ Rule 18: Business Isolation
- businessId ONLY saved after server confirmation
- Payment SMS NEVER tied to unverified business

### ✅ Rule 24: Firebase Cost Control
- No redundant writes (in-flight guard prevents double-tap)
- Simple queries (single index on `ownerId`)

### ✅ Rule 26: Don't Overengineer V1
- Removed rollback listener system
- Removed reconciliation logic
- Removed failed_events table tracking
- Single-path creation flow

---

## Documentation Links

- Implementation: `lib/services/firebase_service.dart`
- Recovery: `lib/main.dart::_recoverBusinessIdIfNeeded()`
- Android Integration: `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`
- Rules Summary: `ARCHITECTURE_FIX_SUMMARY.md`

---

## Change Log

### 2025-01-XX - ONLINE-GATED Refactor
- ✅ Replaced offline-first creation with online-gated flow
- ✅ Simplified getUserBusinessId (direct query, no pointer recovery)
- ✅ Simplified _recoverBusinessIdIfNeeded (no reconciliation)
- ✅ Removed rollback listener (_attachWriteCompletionListener)
- ✅ Removed Kotlin rollback MethodChannel handlers
- ✅ Removed EncryptedPrefsManager businessIdConfirmed methods
- ✅ Updated documentation

**Commit Message:**
```
refactor: Implement STRICTLY ONLINE-GATED business creation (Rule 26)

BREAKING CHANGE: Removed offline-first creation and rollback system

- Business creation now BLOCKS on server confirmation
- Recovery simplified to direct Firestore query
- Removed complex rollback listener and reconciliation logic
- Removed Kotlin rollback MethodChannel handlers
- Removed businessIdConfirmed flag from EncryptedPrefsManager

Rationale: Business created ONCE. Offline-first + rollback is 
overengineered for V1 and violates Rule 2 (Fail Closed).

Closes: Sub-Task 1.4.11 Refactor
```

---

**END OF DOCUMENT**
