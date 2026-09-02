# Task 1.4: Sub-Tasks Breakdown (Step-by-Step)

**Created:** 2026-08-23  
**Purpose:** Break Task 1.4 into manageable sub-tasks with verification at each step

---

## 🎯 Task 1.4 Overview

**Main Goal:** Auto-read bank SMS notifications on owner's Android phone and parse them.

**Approach:** Step-by-step implementation with testing after each sub-task.

---

## 📋 Sub-Tasks (በቅደም ተከተል)

### **Sub-Task 1.4.1: LocalDatabase (SQLite) - ከዚህ እንጀምር!** ✅ START HERE

**Why first?** Parser ያለው እና testing ቀላል ነው። Kotlin የለም።

**Files:**
- `lib/services/local_database.dart` (NEW)

**Dependencies:**
```yaml
# pubspec.yaml
dependencies:
  sqflite: ^2.3.0
  path: ^1.8.3
```

**What to do:**
1. ✅ sqflite package ጨምር
2. ✅ LocalDatabase class ፍጠር
3. ✅ payment_events table ፍጠር
4. ✅ savePaymentEvent() method
5. ✅ getPendingSync() method
6. ✅ markSynced() method

**Testing:**
```dart
// Test manually
final testEvent = ParsedPaymentNotification(...);
await LocalDatabase.savePaymentEvent(testEvent);

final pending = await LocalDatabase.getPendingSync();
print('Pending events: ${pending.length}'); // Should be 1
```

**Success Criteria:**
- [ ] sqflite package installed
- [ ] Database created
- [ ] Can save events
- [ ] Can query pending events
- [ ] Can mark as synced
- [ ] No errors

**Estimated Time:** 1-2 hours

---

### **Sub-Task 1.4.2: SyncQueue Service**

**Why second?** LocalDatabase ስራ ያለው ሆኖ ይህ ላይ ይገነባል።

**Files:**
- `lib/services/sync_queue.dart` (NEW)

**Dependencies:**
- LocalDatabase (from 1.4.1)
- FirebaseFirestore
- Connectivity package

**What to do:**
1. ✅ SyncQueue class ፍጠር
2. ✅ add() method - event ወደ queue
3. ✅ syncPending() method - upload to Firestore
4. ✅ Idempotency logic (strong vs fallback)
5. ✅ Error handling with retry

**Testing:**
```dart
// Offline test
await SyncQueue.add(testEvent);
// Should save to SQLite

// Online test
await SyncQueue.syncPending();
// Should upload to Firestore
```

**Success Criteria:**
- [ ] Can add events to queue
- [ ] Can sync to Firestore
- [ ] Idempotency works (no duplicates)
- [ ] Handles network errors
- [ ] Marks synced correctly

**Estimated Time:** 2-3 hours

---

### **Sub-Task 1.4.3: Connectivity Monitoring**

**Why third?** SyncQueue ready ሆኖ auto-sync እናክል።

**Files:**
- `lib/services/connectivity_service.dart` (NEW)

**Dependencies:**
```yaml
dependencies:
  connectivity_plus: ^5.0.0
```

**What to do:**
1. ✅ connectivity_plus package ጨምር
2. ✅ ConnectivityService class ፍጠር
3. ✅ Stream listener for network changes
4. ✅ Auto-sync when online

**Testing:**
```dart
// 1. Turn off WiFi
// 2. Add event to queue
// 3. Turn on WiFi
// 4. Should auto-sync
```

**Success Criteria:**
- [ ] Detects network changes
- [ ] Auto-syncs when online
- [ ] Works in background

**Estimated Time:** 1 hour

---

### **Sub-Task 1.4.4: Flutter NotificationListenerService (MethodChannel)**

**Why fourth?** Backend ready ሆኖ Flutter side ያዘጋጁ።

**Files:**
- `lib/services/notification_listener_service.dart` (NEW)

**Dependencies:**
- Parser (already done - Task 1)
- LocalDatabase (from 1.4.1)
- SyncQueue (from 1.4.2)

**What to do:**
1. ✅ NotificationListenerService class ፍጠር
2. ✅ MethodChannel setup ('paybirr/notifications')
3. ✅ _handleNotification() method
4. ✅ Parser selection (CBE vs Telebirr)
5. ✅ Save locally + queue for sync

**Testing (Manual trigger):**
```dart
// Simulate notification
await NotificationListenerService.testNotification(
  packageName: 'com.cbe.mobile',
  text: 'You received ETB 500.00...',
);

// Should parse + save + queue
```

**Success Criteria:**
- [ ] MethodChannel configured
- [ ] Can receive test data
- [ ] Parser works
- [ ] Saves to database
- [ ] Queues for sync

**Estimated Time:** 2-3 hours

---

### **Sub-Task 1.4.5: Kotlin NotificationListener (Android)**

**Why fifth?** Flutter side ready ሆኖ Android native እንጨምር።

**Files:**
- `android/app/src/main/kotlin/com/paybirr/app/PaybirrNotificationListener.kt` (NEW)
- `android/app/src/main/kotlin/com/paybirr/app/MainActivity.kt` (UPDATE)

**What to do:**
1. ✅ PaybirrNotificationListener class ፍጠር
2. ✅ onNotificationPosted() override
3. ✅ Package name verification
4. ✅ Extract notification text
5. ✅ Send to Flutter via MethodChannel

**Testing:**
```kotlin
// 1. Install app
// 2. Grant notification permission
// 3. Send fake bank SMS
// 4. Should intercept and send to Flutter
```

**Success Criteria:**
- [ ] Kotlin service created
- [ ] Intercepts notifications
- [ ] Package name filter works
- [ ] Sends to Flutter
- [ ] No crashes

**Estimated Time:** 3-4 hours

---

### **Sub-Task 1.4.6: AndroidManifest.xml Configuration**

**Why sixth?** Kotlin service ready ሆኖ Android system ጋር እናገናኝ।

**Files:**
- `android/app/src/main/AndroidManifest.xml` (UPDATE)

**What to do:**
1. ✅ Add notification permission
2. ✅ Register NotificationListener service
3. ✅ Configure intent-filter

**Testing:**
```
1. Clean build
2. Install app
3. Check Settings → Notification Access
4. PayBirr should appear in list
```

**Success Criteria:**
- [ ] Permission declared
- [ ] Service registered
- [ ] Appears in notification access settings

**Estimated Time:** 30 minutes

---

### **Sub-Task 1.4.7: Permission Handling UI**

**Why seventh?** Service ready ሆኖ user-friendly permission flow እንጨምር።

**Files:**
- `lib/services/notification_listener_service.dart` (UPDATE)
- `lib/owner_screens/owner_main_screen.dart` (UPDATE - show prompt)

**What to do:**
1. ✅ hasPermission() method
2. ✅ requestPermission() method
3. ✅ Permission dialog UI
4. ✅ Show on owner dashboard if not granted

**Testing:**
```dart
// First launch
// Should show permission request dialog
// User clicks "Grant Access"
// Opens Android settings
```

**Success Criteria:**
- [ ] Permission check works
- [ ] Dialog shown when needed
- [ ] Opens settings correctly
- [ ] Doesn't annoy user repeatedly

**Estimated Time:** 2 hours

---

### **Sub-Task 1.4.8: Integration Testing**

**Why last?** ሁሉም parts ready ሆነው end-to-end test እናድርግ።

**Files:**
- `test/notification_listener_integration_test.dart` (NEW)

**What to do:**
1. ✅ Test complete flow (SMS → Parse → Save → Sync)
2. ✅ Test offline scenario
3. ✅ Test duplicate detection
4. ✅ Test anti-spoofing
5. ✅ Test error handling

**Testing Scenarios:**

**Scenario 1: Happy path (online)**
```
SMS → Kotlin → Flutter → Parse → SQLite → Firestore ✅
```

**Scenario 2: Offline**
```
SMS → Kotlin → Flutter → Parse → SQLite (pending) ✅
[Wait for internet]
Firestore ✅
```

**Scenario 3: Anti-spoofing**
```
Fake app SMS → Kotlin (reject) ❌
```

**Success Criteria:**
- [ ] All scenarios pass
- [ ] No data loss
- [ ] Idempotency verified
- [ ] Error handling tested

**Estimated Time:** 2-3 hours

---

### **Sub-Task 1.4.9: Documentation & Cleanup**

**Files:**
- `.kiro/paybirr_progress.md` (UPDATE)
- `README.md` (UPDATE)

**What to do:**
1. ✅ Update progress tracking
2. ✅ Document notification permission setup
3. ✅ Update architecture diagrams
4. ✅ Code cleanup
5. ✅ Remove debug logs

**Estimated Time:** 1 hour

---

## 📊 Summary

| Sub-Task | Description | Est. Time | Dependencies |
|----------|-------------|-----------|--------------|
| **1.4.1** | LocalDatabase (SQLite) | 1-2h | Parser |
| **1.4.2** | SyncQueue Service | 2-3h | 1.4.1, Firebase |
| **1.4.3** | Connectivity Monitoring | 1h | 1.4.2 |
| **1.4.4** | Flutter NotificationListener | 2-3h | 1.4.1, 1.4.2 |
| **1.4.5** | Kotlin NotificationListener | 3-4h | 1.4.4 |
| **1.4.6** | AndroidManifest Config | 30m | 1.4.5 |
| **1.4.7** | Permission Handling UI | 2h | 1.4.6 |
| **1.4.8** | Integration Testing | 2-3h | All above |
| **1.4.9** | Documentation | 1h | All above |

**Total Estimated Time:** 15-20 hours (spread over 3-4 work sessions)

---

## 🎯 የአሰራር መንገድ (Workflow)

### **Session 1: Offline Storage (1.4.1 + 1.4.2)**
- ✅ LocalDatabase
- ✅ SyncQueue
- ✅ Test offline storage

### **Session 2: Flutter Integration (1.4.3 + 1.4.4)**
- ✅ Connectivity monitoring
- ✅ Flutter NotificationListener
- ✅ Test with manual trigger

### **Session 3: Android Native (1.4.5 + 1.4.6)**
- ✅ Kotlin NotificationListener
- ✅ AndroidManifest
- ✅ Test real SMS interception

### **Session 4: Polish & Test (1.4.7 + 1.4.8 + 1.4.9)**
- ✅ Permission UI
- ✅ Integration testing
- ✅ Documentation
- ✅ Final verification

---

## ✅ Current Status

**Starting Point:**
- ✅ Parser complete (Task 1.1, 1.2, 1.3)
- ✅ 108 tests passing
- ✅ Architecture documented

**Ready to Start:**
- ⏳ Sub-Task 1.4.1 (LocalDatabase)

**Next Steps:**
1. User approval to start 1.4.1
2. Implement LocalDatabase
3. Test and verify
4. Move to 1.4.2

---

**Created:** 2026-08-23  
**Status:** Ready to start Sub-Task 1.4.1  
**Approach:** Step-by-step with verification after each sub-task
