# Test Scenarios - Pointer Document Architecture
**Date:** 2026-09-12  
**Purpose:** Comprehensive testing guide for all 3 phases

---

## 🧪 Test Environment Setup

### Prerequisites:
1. ✅ Firebase Rules deployed (owners collection)
2. ✅ Debug APK built and installed
3. ✅ Test device with Android 6+
4. ✅ Test Firebase project (use staging, not production)
5. ✅ USB debugging enabled

### Tools Needed:
- **ADB:** For logs and device control
- **Firebase Console:** For data verification
- **Network control:** Airplane mode or network toggle

### Log Commands:
```bash
# All app logs
adb logcat | grep "Paybirr"

# Recovery logs
adb logcat | grep "recoverBusinessId"

# OrphanEventChecker logs
adb logcat | grep "OrphanEventChecker"

# Worker logs
adb logcat | grep "FirestoreWorker"

# Database logs
adb logcat | grep "NativeDB"
```

---

## 📋 Test Scenarios

### ✅ Test 1: Normal Registration (Online)
**Purpose:** Verify pointer document created successfully

**Steps:**
1. Fresh install app
2. Register new business (online, good connection)
3. Wait for completion

**Expected Results:**
- ✅ businesses/{businessId} document created
- ✅ owners/{ownerUid} pointer created
- ✅ businessIdConfirmed = true in EncryptedPrefs
- ✅ Registration succeeds without errors
- ✅ User lands on dashboard

**Verification:**
```javascript
// Firebase Console
// 1. Check businesses collection
db.collection('businesses').doc(businessId).get()
// Should exist with ownerId

// 2. Check owners collection
db.collection('owners').doc(ownerUid).get()
// Should exist with businessId
```

**Log Check:**
```
✅ businessId saved to EncryptedSharedPreferences
✅ Pointer document created
✅ businessIdConfirmed set to: true
```

---

### ✅ Test 2: Offline Registration + Rollback
**Purpose:** Verify rollback triggers when business write rejected

**Steps:**
1. Fresh install
2. Enable airplane mode
3. Register new business (offline)
4. Disable airplane mode
5. Wait for sync attempt
6. **Manually reject** business write in Firestore Rules (simulate rejection)

**How to Simulate Rejection:**
```javascript
// Temporarily modify rules to reject business creation
match /businesses/{businessId} {
  allow create: if false; // Force rejection
}
```

**Expected Results:**
- ✅ businessId generated locally
- ✅ Pointer queued for write
- ✅ Business write queued
- ✅ Connection returns → sync attempts
- ✅ Business write **rejected** by rules
- ✅ **ROLLBACK triggered:**
  - ✅ EncryptedPrefs cleared
  - ✅ businessIdConfirmed = false
  - ✅ Queued SMS events moved to failed_events
- ✅ User sees error message

**Verification:**
```javascript
// Firebase Console
// 1. Pointer should exist (not deleted on rollback)
db.collection('owners').doc(ownerUid).get()
// Should exist

// 2. Business should NOT exist
db.collection('businesses').doc(businessId).get()
// Should not exist

// 3. Check failed events (if SMS received during test)
// Check local SQLite via logs
```

**Log Check:**
```
⚠️ Business creation rejected: permission denied
✅ Rollback initiated
✅ EncryptedPrefs cleared
✅ Moved N events to failed_events
```

**Restore Rules After Test:**
```javascript
// Restore normal create rule
match /businesses/{businessId} {
  allow create: if isSignedIn() && ...
}
```

---

### ✅ Test 3: Crash Recovery from Pointer
**Purpose:** Verify recovery works after app crash

**Steps:**
1. Complete Test 1 (normal registration)
2. Verify pointer exists
3. **Clear app data** (simulates crash with data loss):
   ```bash
   adb shell pm clear com.example.paybirr
   ```
4. Reopen app
5. Login with same account

**Expected Results:**
- ✅ EncryptedPrefs empty (after clear)
- ✅ Recovery Step 1: EncryptedPrefs read fails
- ✅ Recovery Step 2: Pointer read **succeeds**
- ✅ businessId recovered from pointer
- ✅ businessId saved to EncryptedPrefs again
- ✅ User lands on dashboard (not registration)

**Verification:**
```javascript
// Firebase Console
// Pointer should still exist
db.collection('owners').doc(ownerUid).get()
```

**Log Check:**
```
⚠️ businessId missing in AppSession - attempting recovery
📍 Reading owners/{uid}...
✅ Found businessId in pointer: {businessId}
✅ businessId saved to EncryptedSharedPreferences
```

---

### ✅ Test 4: Network-Aware Recovery (ReconnectDialog)
**Purpose:** Verify dialog shows when network unavailable during recovery

**Steps:**
1. Complete Test 1
2. Clear app data
3. **Enable airplane mode** (completely offline)
4. Reopen app
5. Login with same account

**Expected Results:**
- ✅ Recovery Step 1: EncryptedPrefs read fails
- ✅ Recovery Step 2: Pointer read **fails** (network unavailable)
- ✅ Exception: NETWORK_REQUIRED_FOR_RECOVERY thrown
- ✅ **ReconnectDialog shown:**
  - ✅ Amharic text displayed
  - ✅ WiFi off icon visible
  - ✅ Retry button enabled
  - ✅ Exit button enabled
  - ✅ Cannot dismiss by back button
- ✅ User clicks "Retry"
- ✅ Still offline → dialog shows again
- ✅ Enable WiFi/data
- ✅ Click "Retry" again
- ✅ Recovery succeeds → dashboard

**Log Check:**
```
⚠️ Network unavailable - cannot confirm business status
⚠️ User should see "reconnect to recover" dialog
🔄 Retry triggered
✅ Found businessId in pointer: {businessId}
```

---

### ✅ Test 5: Reconciliation Dialog (Orphaned Events)
**Purpose:** Verify dialog shows when pending events exist but no business

**Setup:**
1. Fresh install
2. Register business (online)
3. **Simulate SMS received** (manually insert into SQLite):
   ```bash
   adb shell
   sqlite3 /data/data/com.example.paybirr/databases/paybirr_native.db
   
   INSERT INTO payment_events (id, business_id, provider_id, amount_minor, sender_name, transaction_id, sync_status, created_at)
   VALUES ('test_event_1', '{businessId}', 'telebirr', 50000, 'Test Sender', 'TXN123', 'pending', 1234567890000);
   
   .exit
   ```
4. **Delete business document** (simulate lost write):
   ```javascript
   // Firebase Console
   db.collection('businesses').doc(businessId).delete()
   db.collection('owners').doc(ownerUid).delete()
   ```
5. Clear app data
6. Reopen app
7. Login

**Expected Results:**
- ✅ Recovery Step 1: EncryptedPrefs empty
- ✅ Recovery Step 2: Pointer not found (confirmed absent)
- ✅ Recovery Step 3: Pending events check **finds events**
- ✅ **ReconciliationDialog shown:**
  - ✅ Warning icon (red)
  - ✅ Event count displayed
  - ✅ Event summary (provider, amount)
  - ✅ Explanation text in Amharic
  - ✅ "Move to Failed" button
  - ✅ "Exit" button
- ✅ User clicks "Move to Failed"
- ✅ Events moved to failed_events
- ✅ Success message shown
- ✅ User proceeds to registration

**Log Check:**
```
⚠️ No business found - checking for pending events
⚠️ Found 1 orphaned events - reconciliation required
📋 ReconciliationDialog shown
✅ Event test_event_1 confirmed as orphan
✅ መረጃዎች ወደ Failed Events ተንቀሳቅሰዋል
```

---

### ✅ Test 6: Retry Window (Ordering Race)
**Purpose:** Verify retry window resolves ordering race

**Setup:**
1. Fresh install
2. Enable airplane mode
3. Register business
4. **Simulate SMS received** (insert into SQLite with businessId)
5. Disable airplane mode
6. Wait for sync

**Expected Results:**
- ✅ Business write syncs first
- ✅ PaymentEvent write attempts → **permission-denied** (ordering race)
- ✅ Worker **retries** (attempt 1/5)
- ✅ Wait for backoff (10s)
- ✅ Retry 2/5
- ✅ Business document now indexed
- ✅ PaymentEvent write **succeeds**
- ✅ Event marked as synced
- ✅ **NOT moved to failed_events**

**Log Check:**
```
🔒 Permission denied during transaction commit
🔄 Event {eventId} retry scheduled (attempt 1/5)
⏳ Exponential backoff: 10s
🔄 Event {eventId} retry scheduled (attempt 2/5)
✅ Transaction Batch Sync Success: {eventId}
```

---

### ✅ Test 7: Genuine Orphan Detection
**Purpose:** Verify orphan confirmation after retry window

**Setup:**
1. Complete Test 6 setup
2. **BUT do NOT create business document** (simulate permanent loss)
3. Let worker retry 5 times
4. Wait for OrphanEventChecker

**Expected Results:**
- ✅ PaymentEvent write attempts → permission-denied
- ✅ Retry 1/5 → fails
- ✅ Retry 2/5 → fails
- ✅ Retry 3/5 → fails
- ✅ Retry 4/5 → fails
- ✅ Retry 5/5 → fails
- ✅ Event marked "needs confirmation"
- ✅ dead_reason: "Permission denied after 5 attempts - business may not exist"
- ✅ **Wait 30 seconds** (OrphanEventChecker interval)
- ✅ OrphanEventChecker runs
- ✅ Checks business existence → **NOT FOUND**
- ✅ Event confirmed as orphan
- ✅ Event moved to failed_events permanently

**Log Check:**
```
🔒 Permission denied during transaction commit
🔄 Event retry scheduled (attempt 5/5)
⚠️ Event moved to failed after retry window (businessId: {id})
🔍 [OrphanEventChecker] Found 1 events needing confirmation
⚠️ [OrphanEventChecker] Business {id} confirmed absent
✅ Event {eventId} confirmed as orphan
```

---

### ✅ Test 8: OrphanEventChecker Background Service
**Purpose:** Verify background checker runs periodically

**Steps:**
1. Complete Test 7 (genuine orphan)
2. Keep app open
3. Monitor logs for 2 minutes

**Expected Results:**
- ✅ OrphanEventChecker starts on app launch (owner only)
- ✅ Check runs every 30 seconds
- ✅ Queries for events needing confirmation
- ✅ Groups events by businessId
- ✅ Checks each businessId in Firestore
- ✅ Confirms orphan status if absent
- ✅ Logs activity

**Log Check:**
```
🔍 [OrphanEventChecker] Started
🔍 [OrphanEventChecker] Found 0 events needing confirmation
... (30s later)
🔍 [OrphanEventChecker] Found 0 events needing confirmation
... (repeat)
```

---

## 📊 Test Summary Report Template

```markdown
# Test Report - Pointer Document Architecture
Date: {date}
Tester: {name}
Device: {model}
Android Version: {version}

## Test Results:

| Test | Status | Notes |
|------|--------|-------|
| 1. Normal Registration | ✅/❌ | |
| 2. Offline + Rollback | ✅/❌ | |
| 3. Crash Recovery | ✅/❌ | |
| 4. ReconnectDialog | ✅/❌ | |
| 5. ReconciliationDialog | ✅/❌ | |
| 6. Retry Window | ✅/❌ | |
| 7. Orphan Detection | ✅/❌ | |
| 8. Background Checker | ✅/❌ | |

## Issues Found:
1. {issue description}
2. {issue description}

## Recommendations:
1. {recommendation}
2. {recommendation}
```

---

**Status:** 📋 Test Plan Complete  
**Ready for:** Execution after Rules Deployment  
**Estimated Time:** 3-4 hours (all scenarios)
