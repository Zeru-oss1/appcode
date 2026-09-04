# Sub-Task 1.4.8: Real Device Testing Plan

**Date:** 2026-09-03  
**Status:** ⏳ IN PROGRESS  
**Prerequisites:** Sub-Task 1.4.5 COMPLETE ✅

---

## 🎯 Objective

Test the complete notification capture, parsing, and sync flow on physical Android devices, with special focus on:
1. OEM battery optimization restrictions
2. Background execution limits
3. Notification access permissions
4. Offline → online sync behavior

---

## 📱 Device Requirements

### Minimum Requirements
- **OS:** Android 8.0 (API 26) or higher
- **Permissions:** Notification Access enabled
- **Network:** WiFi/Mobile data (for Firestore sync testing)
- **Storage:** At least 100MB free space

### Recommended Test Devices
1. **Samsung Galaxy** (Samsung battery optimization - aggressive)
2. **Xiaomi/MIUI** (MIUI battery saver - very aggressive)
3. **Huawei** (Huawei battery management - strict)
4. **Google Pixel** (Stock Android - baseline)
5. **OnePlus** (OxygenOS - moderate)

### Why Multiple OEMs?
Each manufacturer has different battery optimization policies:
- **Samsung:** Adaptive Battery + App Power Management
- **Xiaomi:** MIUI Autostart + Battery Saver
- **Huawei:** Huawei Battery Optimizer + Protected Apps
- **Google:** Standard Android Doze Mode
- **OnePlus:** OnePlus Battery Optimization

---

## 🔧 Pre-Test Setup

### 1. Build APK
```bash
cd c:\Users\DELL\Desktop\app\paybirr
flutter build apk --release
```

**Output:** `build/app/outputs/flutter-apk/app-release.apk`

### 2. Install on Device
```bash
adb install build/app/outputs/flutter-apk/app-release.apk
```

OR transfer APK to device and install manually.

### 3. Grant Notification Access
1. Open **Settings** → **Apps** → **PayBirr**
2. Navigate to **Notifications** → **Notification Access**
3. Enable **PayBirr** in the list
4. Confirm the permission dialog

### 4. Disable Battery Optimization (Critical!)

#### Samsung:
1. Settings → Apps → PayBirr → Battery
2. Select **"Unrestricted"**
3. Settings → Device Care → Battery → App Power Management
4. Add PayBirr to **"Apps that won't be put to sleep"**

#### Xiaomi/MIUI:
1. Settings → Apps → Manage Apps → PayBirr
2. **Autostart:** Enable
3. **Battery Saver:** No restrictions
4. Security → Permissions → Autostart → Enable PayBirr

#### Huawei:
1. Settings → Apps → Apps → PayBirr
2. Battery → **"Manual management"**
3. Enable all options (Auto-launch, Secondary launch, Run in background)
4. Settings → Battery → App Launch → PayBirr → Manual → Enable all

#### Google Pixel (Stock):
1. Settings → Apps → PayBirr → Battery
2. Select **"Unrestricted"**

#### OnePlus:
1. Settings → Apps → App Management → PayBirr
2. Battery → Battery Optimization → Don't optimize

### 5. Keep Screen On (Optional for Testing)
1. Enable **Developer Options** (tap Build Number 7 times)
2. Developer Options → **Stay Awake** (ON)

---

## 🧪 Test Cases

### Test Group 1: Notification Capture (Kotlin Layer)

#### TC1.1: SMS Notification Capture
**Steps:**
1. Send test SMS from another phone to "127"
   - Text: "You received 500 ETB from John Doe. Ref: TXN123456."
2. Observe logcat

**Expected:**
```
PaybirrNotifListener: ✅ Trusted SMS sender: 127
PaybirrNotifListener: 📥 Queued [uuid-xxx]: telebirr_127 (You received 500 ETB...)
```

**Pass Criteria:**
- ✅ Notification captured
- ✅ Sender ID validated (regex ^127...)
- ✅ Transaction verb filter passed
- ✅ Queued to SQLite with UUID

**Fail Scenarios:**
- ❌ Notification not captured → Check notification access permission
- ❌ "Unknown source" logged → Sender ID regex failed
- ❌ "Without currency" logged → Transaction verb filter failed

---

#### TC1.2: Sender ID Security - Spoofing Prevention
**Steps:**
1. Create fake SMS with sender "Scam 127 Support"
   - Text: "You won 1000 ETB! Click here..."
2. Observe logcat

**Expected:**
```
PaybirrNotifListener: ❌ Unknown source: sender=Scam 127 Support
```

**Pass Criteria:**
- ✅ Spoofed sender REJECTED
- ✅ Message NOT queued

---

#### TC1.3: Transaction Verb Filter - Personal Request
**Steps:**
1. Send SMS from "127"
   - Text: "500 ብር አበድረኝ" (personal request, no transaction verb)
2. Observe logcat

**Expected:**
```
PaybirrNotifListener: ❌ SMS from 127 without currency (promo)
```

**Pass Criteria:**
- ✅ Personal request REJECTED at Kotlin
- ✅ Dart NOT woken (battery saved)

---

#### TC1.4: Transaction Verb Filter - Promo
**Steps:**
1. Send SMS from "127"
   - Text: "Win 1000 Birr! Register now..."
2. Observe logcat

**Expected:**
```
PaybirrNotifListener: ❌ SMS from 127 without currency (promo)
```

**Pass Criteria:**
- ✅ Promo REJECTED at Kotlin
- ✅ Dart NOT woken (battery saved)

---

### Test Group 2: Queue Processing (Dart Layer)

#### TC2.1: Queue Processor - Valid Message
**Steps:**
1. Send valid SMS from "127"
   - Text: "You received 500 ETB from John Doe. Ref: TXN123456."
2. Open PayBirr app
3. Observe Flutter logs

**Expected:**
```
📥 Processing 1 queued events
✅ Saved: telebirr_127 50000 (uuid: uuid-xxx)
🗑️ Deleted 1 processed events
```

**Pass Criteria:**
- ✅ Queue read from Kotlin
- ✅ Routed to TelebirrParser
- ✅ Parsed successfully
- ✅ Saved to LocalDatabase
- ✅ Deleted from queue by UUID
- ✅ Firestore sync triggered

---

#### TC2.2: Mutex Lock - Concurrent Calls
**Steps:**
1. Queue 3 messages in Kotlin
2. Open PayBirr app
3. Trigger manual sync immediately
4. Observe logs

**Expected:**
```
🔒 Queue processing lock acquired
📥 Processing 3 queued events
🔓 Queue processing lock released
⚠️ Queue processing already in progress (second call waits)
```

**Pass Criteria:**
- ✅ Only ONE processQueue() executes at a time
- ✅ No duplicate processing
- ✅ All 3 messages processed exactly once

---

#### TC2.3: Dead-Letter Queue - Corrupted Message
**Steps:**
1. Manually insert corrupted message in SQLite (adb shell)
   ```sql
   INSERT INTO notification_queue VALUES 
   ('uuid-bad', 'telebirr_127', 'com.google...', '127', 
    'Corrupted text', 1234567890, 1234567890, 0);
   ```
2. Open PayBirr app
3. Wait for 3 retry attempts (close/reopen app 3 times)
4. Observe logs

**Expected:**
```
Attempt 1: ⚠️ Parse failed → incrementRetryCount (0→1)
Attempt 2: ⚠️ Parse failed → incrementRetryCount (1→2)
Attempt 3: ⚠️ Parse failed → incrementRetryCount (2→3)
Attempt 4: 💀 Max retries - moving to dead-letter
```

**Pass Criteria:**
- ✅ Message retried 3 times
- ✅ After 3 failures → deleted permanently
- ✅ Queue NOT blocked (other messages process normally)

---

#### TC2.4: Defense-in-Depth - Invalid Structure
**Steps:**
1. Send SMS from "127" with amount but invalid structure
   - Text: "Random text with 500 amount but no structure"
2. Open PayBirr app
3. Observe logs

**Expected:**
```
⚠️ Parse failed: PARSE_FAILED (uuid: uuid-xxx)
```

**Pass Criteria:**
- ✅ Parser rejects (even though Kotlin hint was valid)
- ✅ incrementRetryCount called
- ✅ Defense-in-depth validation works

---

### Test Group 3: Offline Behavior

#### TC3.1: Offline Capture → Online Sync
**Steps:**
1. **Disable WiFi and Mobile Data**
2. Send SMS from "127" (valid payment)
3. Observe notification appears
4. **Enable WiFi/Data**
5. Open PayBirr app
6. Wait 10 seconds

**Expected:**
```
Offline: 📥 Queued [uuid-xxx]: telebirr_127 (saved to SQLite)
Online: ✅ Saved to LocalDatabase
Online: 🔄 Sync triggered
Online: ✅ Synced to Firestore
```

**Pass Criteria:**
- ✅ Message captured offline
- ✅ Queued to SQLite (survives app kill)
- ✅ Synced when network returns
- ✅ Employee sees notification

---

#### TC3.2: App Killed While Offline
**Steps:**
1. **Disable network**
2. Send 3 SMS messages from "127"
3. **Force close PayBirr app** (Settings → Apps → PayBirr → Force Stop)
4. Wait 1 minute
5. **Enable network**
6. **Open PayBirr app**
7. Observe logs

**Expected:**
```
📥 Processing 3 queued events (from previous session)
✅ Saved: 3 events
🗑️ Deleted 3 processed events
```

**Pass Criteria:**
- ✅ All 3 messages survived app kill
- ✅ All processed on app restart
- ✅ No data loss

---

### Test Group 4: Battery Optimization

#### TC4.1: Doze Mode Resilience
**Steps:**
1. Configure device for Doze mode test:
   ```bash
   adb shell dumpsys deviceidle force-idle
   ```
2. Send SMS from "127"
3. Wait 5 minutes (device in Doze)
4. Wake device
5. Open PayBirr app

**Expected:**
- ✅ Message queued in SQLite (survives Doze)
- ✅ Processed when app wakes

**Pass Criteria:**
- ✅ Notification capture works in Doze
- ✅ Queue persists through Doze
- ✅ Sync completes after wake

---

#### TC4.2: Background Restriction Test (Samsung)
**Steps:**
1. **Samsung only:** Settings → Apps → PayBirr → Battery → **"Optimized"** (not Unrestricted)
2. Lock screen for 10 minutes
3. Send SMS from "127"
4. Unlock and open PayBirr

**Expected:**
- ✅ Message captured (NotificationListenerService exempt from optimization)
- ✅ Queued to SQLite
- ✅ Processed on app open

**Pass Criteria:**
- ✅ Works even with battery optimization ON
- ✅ NotificationListenerService not killed

---

#### TC4.3: MIUI Autostart Test (Xiaomi)
**Steps:**
1. **Xiaomi only:** Disable Autostart (Settings → Manage Apps → PayBirr → Autostart OFF)
2. Reboot device
3. Send SMS from "127" (don't open PayBirr yet)
4. Wait 1 minute
5. Open PayBirr

**Expected:**
- ⚠️ Message may NOT be captured (service not auto-started)
- ✅ After manual open → captures future messages

**Pass Criteria:**
- ✅ User warned to enable Autostart
- ✅ After enable → works normally

---

### Test Group 5: End-to-End Flow

#### TC5.1: Owner → Employee Notification
**Steps:**
1. **Owner device:** Send real bank SMS (or simulate with test SMS)
2. Wait for Firestore sync
3. **Employee device:** Observe notification

**Expected:**
- Owner: SMS captured → parsed → synced to Firestore
- Employee: Real-time notification received

**Pass Criteria:**
- ✅ End-to-end latency < 5 seconds (with network)
- ✅ Employee sees correct amount, sender, timestamp

---

#### TC5.2: Idempotency - Duplicate SMS
**Steps:**
1. Send SMS with Ref: TXN123
2. Wait for processing
3. Send SAME SMS again (same Ref: TXN123)
4. Observe logs

**Expected:**
```
First: ✅ Saved: TXN123
Second: ⚠️ Failed to save (uuid: xxx) - likely duplicate
```

**Pass Criteria:**
- ✅ First message saved
- ✅ Duplicate rejected (by referenceId)
- ✅ No duplicate Firestore record

---

## 📊 Test Results Template

### Device Info
- **Manufacturer:** [Samsung/Xiaomi/Huawei/Google/OnePlus]
- **Model:** [e.g., Galaxy S21]
- **Android Version:** [e.g., 12]
- **ROM:** [e.g., OneUI 4.1 / MIUI 13]

### Test Results

| Test Case | Status | Notes |
|-----------|--------|-------|
| TC1.1: SMS Capture | ⏳ | |
| TC1.2: Spoofing Prevention | ⏳ | |
| TC1.3: Personal Request Filter | ⏳ | |
| TC1.4: Promo Filter | ⏳ | |
| TC2.1: Queue Processor | ⏳ | |
| TC2.2: Mutex Lock | ⏳ | |
| TC2.3: Dead-Letter Queue | ⏳ | |
| TC2.4: Defense-in-Depth | ⏳ | |
| TC3.1: Offline→Online | ⏳ | |
| TC3.2: App Killed Offline | ⏳ | |
| TC4.1: Doze Mode | ⏳ | |
| TC4.2: Battery Optimization | ⏳ | |
| TC4.3: MIUI Autostart | ⏳ | |
| TC5.1: Owner→Employee | ⏳ | |
| TC5.2: Idempotency | ⏳ | |

### Issues Found
1. [Issue description]
2. [Issue description]

### Battery Usage (24 hours)
- **Before:** [X]% drain
- **After:** [Y]% drain
- **Acceptable:** < 5% additional drain

---

## 🛠️ Debugging Tools

### 1. Logcat Monitoring
```bash
# Kotlin logs
adb logcat -s PaybirrNotifListener

# Flutter logs
adb logcat -s flutter

# Full logs
adb logcat | grep -i paybirr
```

### 2. SQLite Inspection
```bash
adb shell
cd /data/data/com.example.paybirr/databases
sqlite3 paybirr_notification_queue.db
> SELECT * FROM notification_queue;
> .exit
```

### 3. Battery Stats
```bash
adb shell dumpsys battery
adb shell dumpsys batterystats com.example.paybirr
```

### 4. Notification Access Check
```bash
adb shell cmd notification allow_listener com.example.paybirr/PaybirrNotificationListenerService
```

---

## ✅ Success Criteria

### Must Pass (Critical)
1. ✅ All TC1.x tests pass (notification capture)
2. ✅ All TC2.x tests pass (queue processing)
3. ✅ TC3.1 and TC3.2 pass (offline resilience)
4. ✅ TC5.2 passes (idempotency)
5. ✅ No data loss in any scenario
6. ✅ Battery drain < 5% per 24 hours

### Should Pass (Important)
1. ✅ TC4.1 passes (Doze mode)
2. ✅ TC4.2 passes (battery optimization)
3. ✅ TC5.1 passes (end-to-end < 5 seconds)

### Nice to Have
1. ✅ TC4.3 passes on MIUI (with autostart enabled)
2. ✅ Works on all OEM variants

---

## 🚨 Known Issues & Workarounds

### Issue: NotificationListenerService Not Starting
**Symptom:** No logs, notifications not captured

**Fix:**
1. Go to Settings → Apps → PayBirr
2. Force Stop
3. Clear Cache (NOT Clear Data)
4. Reopen app
5. Re-grant Notification Access permission

### Issue: MIUI Autostart Disabled
**Symptom:** Works after manual open, not after reboot

**Fix:**
1. Settings → Manage Apps → PayBirr
2. Autostart → Enable
3. Reboot device

### Issue: Huawei Protected Apps
**Symptom:** Service killed in background

**Fix:**
1. Settings → Battery → App Launch → PayBirr
2. Set to **"Manual management"**
3. Enable all three options

---

## 📝 Test Execution Checklist

### Before Testing
- [ ] APK built (release mode)
- [ ] Installed on device
- [ ] Notification Access granted
- [ ] Battery optimization disabled
- [ ] Test SMS sender configured (or second phone ready)
- [ ] Logcat monitoring started

### During Testing
- [ ] Document all test results
- [ ] Capture screenshots of failures
- [ ] Save logcat output for failures
- [ ] Note OEM-specific behaviors
- [ ] Monitor battery usage

### After Testing
- [ ] Fill test results template
- [ ] Document issues found
- [ ] Create GitHub issues for bugs
- [ ] Update documentation with OEM-specific setup
- [ ] Report results to team

---

## 📅 Timeline

**Estimated Duration:** 2-3 days

- **Day 1:** Setup + Test Group 1-2 (Kotlin + Dart)
- **Day 2:** Test Group 3-4 (Offline + Battery)
- **Day 3:** Test Group 5 (End-to-end) + Documentation

---

## 🎯 Next Steps After Testing

1. ✅ Document all OEM-specific setup steps
2. ✅ Update user documentation
3. ✅ Fix any critical bugs found
4. ✅ Create user guide for battery optimization setup
5. ✅ Move to Task 1.5 (Payment Request Model)

---

**Status:** ⏳ READY TO START  
**Blocker:** Physical Android device required  
**Date:** 2026-09-03
