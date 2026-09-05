# HEADLESS ISOLATE TEST PLAN - Background Execution

**Created:** 2026-09-05  
**Target:** Sub-Task 1.4.8 (Real Device Testing)  
**Goal:** Verify background notification processing when app is KILLED

---

## 🎯 Testing Objective

Verify that payment notifications are processed **even when the main Flutter app is swiped away (killed)** using the new Headless Dart Isolate architecture.

---

## 📋 Test Scenarios

### **Scenario 1: Foreground Execution (App Running)**

**Setup:**
1. App is open (foreground or background, NOT killed)
2. User has granted Notification Listener permission
3. Owner role logged in

**Test Steps:**
1. Send test SMS from 127: `"You received 500 ETB. Reference: TEST123"`
2. Observe logcat output

**Expected Results:**
```
PaybirrNotifListener: ✅ Trusted SMS sender: 127
PaybirrNotifListener: 📥 Queued [uuid-xxx]: telebirr_127
PaybirrNotifListener: ✅ Notified foreground Flutter app
NotificationListenerService: 📥 Queue updated - processing...
NotificationListenerService: ✅ Parsed: 500 ETB from Telebirr
LocalDatabase: 💾 Inserted payment notification
SyncQueue: 📤 Queued for Firestore sync
PaybirrNotifListener: 🗑️ Deleted 1 processed notifications
```

**Verification:**
- ✅ Notification appears in app UI
- ✅ Saved to local SQLite
- ✅ Synced to Firestore
- ✅ No background service spawned (foreground handled it)

---

### **Scenario 2: Background Execution (App Killed - CRITICAL)**

**Setup:**
1. App is running
2. Callback registered successfully
3. **Swipe app away from Recent Apps (KILL IT)**
4. Wait 5 seconds to ensure Flutter engine is dead

**Test Steps:**
1. Send test SMS from 127: `"Account credited with 1,000 birr. Ref: BG001"`
2. Observe logcat output (use `adb logcat | grep -E "Paybirr|Flutter"`)

**Expected Results:**
```
PaybirrNotifListener: ✅ Trusted SMS sender: 127
PaybirrNotifListener: 📥 Queued [uuid-yyy]: telebirr_127
PaybirrNotifListener: ⚠️ Main app not running - spawning background engine
PaybirrBackgroundSvc: 🚀 Background processing service started
PaybirrBackgroundSvc: 🔋 WakeLock acquired (timeout: 30000ms)
PaybirrBackgroundSvc: 🚀 Spawning background Flutter engine...
PaybirrBackgroundSvc: ✅ Callback handle retrieved: 123456789
PaybirrBackgroundSvc: ✅ Callback info: backgroundNotificationCallback
PaybirrBackgroundSvc: ✅ Background Flutter engine spawned - executing callback
BackgroundHandler: 🚀 Headless isolate started
BackgroundHandler: 🔥 Initializing Firebase (headless mode)...
BackgroundHandler: ✅ Firebase initialized
BackgroundHandler: 📥 Fetching queued notifications...
PaybirrBackgroundSvc: 📦 Returning 1 queued notifications
BackgroundHandler: 📦 Processing 1 queued notifications
BackgroundHandler: 🔄 Processing UUID: uuid-yyy (retry: 0)
BackgroundHandler: 💾 Saved to local DB: 1000 ETB
BackgroundHandler: 📤 Queued for Firestore sync
BackgroundHandler: ✅ Synced to Firestore
PaybirrBackgroundSvc: 🗑️ Deleted 1 processed notifications
BackgroundHandler: ✅ Background processing complete
PaybirrBackgroundSvc: ✅ Background processing completed
PaybirrBackgroundSvc: 🛑 Stopping background service and cleaning up...
PaybirrBackgroundSvc: 🔋 WakeLock released
PaybirrBackgroundSvc: ✅ Background service stopped
```

**Verification:**
- ✅ Notification processed without opening app
- ✅ Saved to local SQLite (check when app reopened)
- ✅ Synced to Firestore (check Firebase Console)
- ✅ WakeLock acquired and released
- ✅ Background service stopped after completion
- ✅ No battery drain (check Battery Settings)

---

### **Scenario 3: Doze Mode Survival**

**Setup:**
1. App killed
2. Device enters Doze mode (simulate with `adb shell dumpsys deviceidle force-idle`)

**Test Steps:**
1. Send test SMS from 127
2. Wait 30 seconds
3. Exit Doze mode (`adb shell dumpsys deviceidle unforce`)

**Expected Results:**
- ✅ Notification processed within 30s (WakeLock keeps service alive)
- ✅ OR: Notification processed immediately after exiting Doze (if WakeLock insufficient)

**Note:** If WakeLock fails in Doze, upgrade to Foreground Service (see UPGRADE_TO_FOREGROUND_SERVICE.md)

---

### **Scenario 4: Junk SMS Rejection (Battery Test)**

**Setup:**
1. App killed

**Test Steps:**
1. Send junk SMS from 127: `"Win 1000 Birr! Call now!"` (no transaction verb)
2. Send junk SMS from 127: `"500 ብር አበድረኝ"` (no transaction verb)
3. Observe logcat

**Expected Results:**
```
PaybirrNotifListener: ✅ Trusted SMS sender: 127
PaybirrNotifListener: ❌ SMS from 127 without currency (promo)
```

**Verification:**
- ✅ NO background engine spawned
- ✅ NO Dart wakeup (battery saved)
- ✅ Kotlin filtered it at native layer

---

### **Scenario 5: Dead-Letter Queue (Retry Logic)**

**Setup:**
1. App killed
2. Inject malformed notification to queue (manually edit SQLite)

**Test Steps:**
1. Trigger background processing
2. Observe retry behavior

**Expected Results:**
```
BackgroundHandler: ⚠️ Parse failed for uuid-zzz - incrementing retry count
PaybirrBackgroundSvc: 🔄 Incremented retry count for uuid-zzz: 1
```

**After 3 retries:**
```
BackgroundHandler: 🚫 Max retries reached for uuid-zzz - deleting
PaybirrBackgroundSvc: 🗑️ Deleted 1 processed notifications
```

**Verification:**
- ✅ Retry count incremented on parse failure
- ✅ Notification deleted after 3 retries (poison pill removed)
- ✅ Queue doesn't block on bad messages

---

### **Scenario 6: Offline Behavior**

**Setup:**
1. App killed
2. Disable WiFi and Mobile Data

**Test Steps:**
1. Send test SMS from 127
2. Wait for background processing
3. Re-enable network after 1 minute

**Expected Results:**
```
BackgroundHandler: 💾 Saved to local DB: 500 ETB
BackgroundHandler: 📤 Queued for Firestore sync
BackgroundHandler: ⚠️ Sync failed (will retry later): SocketException
BackgroundHandler: ✅ Background processing complete
```

**Later (when network returns):**
```
SyncQueue: 🔄 Network available - syncing queued items...
SyncQueue: ✅ Synced 1 items to Firestore
```

**Verification:**
- ✅ Notification processed offline
- ✅ Saved to local DB
- ✅ Queued for sync
- ✅ Auto-synced when network returns

---

## 🛠️ Test Setup Commands

### Enable Logcat Filtering
```bash
adb logcat | grep -E "Paybirr|BackgroundHandler|Flutter"
```

### Clear Logcat
```bash
adb logcat -c
```

### Check WakeLock Status
```bash
adb shell dumpsys power | grep -i wake
```

### Simulate Doze Mode
```bash
# Enter Doze
adb shell dumpsys deviceidle force-idle

# Exit Doze
adb shell dumpsys deviceidle unforce

# Check Doze status
adb shell dumpsys deviceidle get
```

### Send Test SMS (if device supports)
```bash
adb shell service call isms 7 i32 0 s16 "127" s16 "null" s16 "You received 500 ETB. Reference: TEST123" s16 "null" s16 "null"
```

**Note:** SMS injection may not work on all devices. Use real SMS or bank app notifications instead.

---

## 📊 Success Criteria

### ✅ **PASS Conditions:**
1. Background engine spawns when app is killed
2. WakeLock acquired (visible in `dumpsys power`)
3. Callback executed in headless isolate
4. Firebase initialized in background
5. Notification parsed and saved to local DB
6. Synced to Firestore (check Firebase Console)
7. WakeLock released after completion
8. Background service stopped automatically
9. Junk SMS rejected at Kotlin layer (no Dart wakeup)
10. Retry logic works (dead-letter queue)
11. Offline processing works
12. No battery drain (< 1% after 10 notifications)

### ❌ **FAIL Conditions:**
1. Background engine doesn't spawn
2. "Callback handle not registered" error
3. WakeLock not acquired (Doze kills process)
4. Firebase initialization fails
5. Notifications not processed when app killed
6. Battery drain > 5% after 10 notifications
7. Memory leak (service doesn't stop)

---

## 🐛 Troubleshooting

### Issue: "Callback handle not registered"
**Solution:**
- Verify `BackgroundNotificationHandler.registerCallback()` called in `main()`
- Check logcat for: `✅ Background callback registered: <handle>`
- Check SharedPreferences: `adb shell run-as com.example.paybirr cat /data/data/com.example.paybirr/shared_prefs/paybirr_background_prefs.xml`

### Issue: Background engine doesn't spawn
**Solution:**
- Check permissions in AndroidManifest.xml (WAKE_LOCK)
- Verify BackgroundNotificationService declared
- Check logcat for Kotlin errors
- Ensure Flutter engine dependencies available

### Issue: WakeLock insufficient (Doze kills process)
**Solution:**
- Upgrade to Foreground Service (see UPGRADE_TO_FOREGROUND_SERVICE.md)
- Add NotificationChannel for silent notification
- Request FOREGROUND_SERVICE permission

### Issue: Firebase initialization fails
**Solution:**
- Verify `firebase_options.dart` exists
- Check `google-services.json` in `android/app/`
- Ensure Firebase dependencies in `pubspec.yaml`

### Issue: Parser not found (extension method error)
**Solution:**
- Import actual parser classes in `background_notification_handler.dart`:
  ```dart
  import 'payment_parser/parsers/telebirr_parser.dart';
  import 'payment_parser/parsers/cbe_parser.dart';
  ```
- Update `_getBackgroundParsers()` to return real instances

---

## 📱 OEM-Specific Issues

### Samsung (One UI)
- **Battery Optimization:** Settings → Apps → PayBirr → Battery → Unrestricted
- **Background Activity:** Settings → Apps → PayBirr → Mobile data → Allow background data usage

### Xiaomi (MIUI)
- **Autostart:** Security → Autostart → Enable PayBirr
- **Battery Saver:** Settings → Battery & performance → Choose apps → PayBirr → No restrictions

### Huawei (EMUI)
- **Protected Apps:** Settings → Battery → App launch → PayBirr → Manage manually (all ON)

### OnePlus (OxygenOS)
- **Battery Optimization:** Settings → Battery → Battery optimization → PayBirr → Don't optimize

### Google Pixel (Stock Android)
- **Battery Restriction:** Settings → Apps → PayBirr → Battery → Unrestricted

---

## 📝 Test Execution Log Template

```markdown
## Test Execution - [Date]

**Device:** Samsung Galaxy A52 (Android 12)
**App Version:** 1.0.0+1
**Tester:** [Your Name]

### Scenario 1: Foreground Execution
- [ ] Test SMS sent
- [ ] Notification processed
- [ ] Saved to local DB
- [ ] Synced to Firestore
- [ ] No background service spawned
**Result:** PASS / FAIL
**Notes:** 

### Scenario 2: Background Execution (App Killed)
- [ ] App killed
- [ ] Test SMS sent
- [ ] Background engine spawned
- [ ] WakeLock acquired
- [ ] Notification processed
- [ ] Synced to Firestore
- [ ] Service stopped
**Result:** PASS / FAIL
**Notes:**

### Scenario 3: Doze Mode Survival
- [ ] Doze mode simulated
- [ ] Test SMS sent
- [ ] Notification processed within 30s
**Result:** PASS / FAIL
**Notes:**

### Scenario 4: Junk SMS Rejection
- [ ] Junk SMS sent
- [ ] NO background engine spawned
- [ ] NO Dart wakeup
**Result:** PASS / FAIL
**Notes:**

### Scenario 5: Dead-Letter Queue
- [ ] Malformed notification injected
- [ ] Retry count incremented
- [ ] Deleted after 3 retries
**Result:** PASS / FAIL
**Notes:**

### Scenario 6: Offline Behavior
- [ ] Network disabled
- [ ] Test SMS sent
- [ ] Processed offline
- [ ] Auto-synced when network returns
**Result:** PASS / FAIL
**Notes:**

### Overall Result: PASS / FAIL

**Battery Usage:** X% after 10 notifications
**Memory Usage:** X MB (background service)
**Issues Found:** 
**Recommendations:**
```

---

## 🚀 Next Steps After Testing

1. If all tests PASS → Mark Sub-Task 1.4.8 COMPLETE
2. If WakeLock insufficient → Upgrade to Foreground Service
3. If parser errors → Fix imports in background_notification_handler.dart
4. If battery drain > 5% → Review Kotlin filtering logic
5. Document test results in `.kiro/task_1.4/TEST_RESULTS.md`

---

**Status:** Ready for Testing  
**Last Updated:** 2026-09-05
