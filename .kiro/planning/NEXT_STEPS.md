# Next Steps - Pointer Document Architecture
**Date:** 2026-09-12  
**Status:** 🚀 Ready for Deployment & Testing

---

## 🎯 የአሁኑ ሁኔታ (Current Status)

### ✅ Implementation: 100% Complete
- Phase 1: Pointer Document Architecture ✅
- Phase 2: PaymentEvent Retry Window ✅
- Phase 3: Network-Aware Recovery UI ✅

### ⏳ የሚቀጥለው: Deployment & Testing

---

## 📋 Immediate Next Steps

### 1️⃣ **Deploy Firestore Rules** ⚠️ REQUIRED

**Option A: Firebase CLI (Recommended)**
```bash
# Install if not already installed
npm install -g firebase-tools

# Login
firebase login

# Deploy
firebase deploy --only firestore:rules
```

**Option B: Firebase Console (Manual)**

1. **በራስዎ https://console.firebase.google.com ይክፈቱ**

2. **Project → Firestore Database → Rules**

3. **የሚከተለውን owners collection rules ይጨምሩ:**

```javascript
// ADD THIS to your existing rules (after businesses collection)

// ========================================================================
// OWNERS COLLECTION - Pointer Document (Recovery & Immutability)
// ========================================================================

match /owners/{ownerUid} {
  // Allow create: Only if document doesn't exist and user is authenticated
  allow create: if isSignedIn() &&
                   request.auth.uid == ownerUid &&
                   !exists(/databases/$(database)/documents/owners/$(ownerUid)) &&
                   request.resource.data.keys().hasAll(['businessId', 'createdAt']);
  
  // Allow update: ONLY if referenced business document doesn't exist (dead pointer)
  // This allows retry after rollback but prevents changing pointer if business exists
  allow update: if isSignedIn() &&
                   request.auth.uid == ownerUid &&
                   !exists(/databases/$(database)/documents/businesses/$(resource.data.businessId));
  
  // Allow read: Owner only
  allow read: if isSignedIn() && request.auth.uid == ownerUid;
  
  // No delete: Pointer must persist for audit trail
  allow delete: if false;
}
```

4. **"Publish" ይጫኑ**

5. **✅ Verify deployment:**
   - Check Rules tab shows "Active" status
   - Test creating a document in owners collection

---

### 2️⃣ **Build APK for Testing**

```bash
# Build debug APK
flutter build apk --debug

# APK location:
# build/app/outputs/flutter-apk/app-debug.apk
```

**Install on device:**
```bash
# Via USB
adb install build/app/outputs/flutter-apk/app-debug.apk

# Or copy APK to device and install manually
```

---

### 3️⃣ **Run Test Scenarios**

See `TEST_SCENARIOS.md` for detailed testing guide.

**Critical Tests:**
1. ✅ Normal registration (online)
2. ✅ Offline registration + rollback
3. ✅ Crash recovery from pointer
4. ✅ Network-aware recovery dialog
5. ✅ Reconciliation dialog
6. ✅ Retry window (ordering race)
7. ✅ Orphan event confirmation
8. ✅ Background OrphanEventChecker

---

### 4️⃣ **Monitor Production**

**Firestore Console Queries:**

```javascript
// 1. Count failed events
db.collection('payment_events')
  .where('sync_status', '==', 'failed')
  .count()

// 2. Check orphan confirmations (last 24h)
db.collection('payment_events')
  .where('dead_reason', '==', 'Confirmed: Business document does not exist')
  .where('created_at', '>', yesterday)
  .get()

// 3. Check pointer documents
db.collection('owners').get()

// 4. Verify business documents
db.collection('businesses').get()
```

**Logs to Monitor:**
```bash
# Flutter logs (OrphanEventChecker)
adb logcat | grep "OrphanEventChecker"

# Kotlin logs (FirestoreSyncWorker)
adb logcat | grep "PaybirrFirestoreWorker"

# Database operations
adb logcat | grep "PaybirrNativeDB"
```

---

## 🔧 Troubleshooting

### Issue 1: Rules Not Applied
**Symptoms:** Permission denied on owners collection write
**Solution:**
- Verify rules deployed via Console
- Check timestamp of last deployment
- Test with Firebase Emulator first

### Issue 2: OrphanEventChecker Not Running
**Symptoms:** Events stuck in "needs confirmation" state
**Solution:**
```dart
// Manually trigger check
OrphanEventChecker.checkNow();
```

### Issue 3: ReconnectDialog Not Showing
**Symptoms:** App proceeds to registration despite offline
**Solution:**
- Verify recovery state is set correctly
- Check RecoveryWrapper receives state
- Enable airplane mode for testing

### Issue 4: Rollback Not Triggered
**Symptoms:** Events not moved to failed_events on rejection
**Solution:**
- Check write-completion listener attached
- Verify MethodChannel handler registered
- Check Kotlin logs for rollback execution

---

## 📊 Success Metrics

### Week 1 Targets:
- ✅ 0 orphaned businessId (all recovered via pointer)
- ✅ < 1% events in failed_events
- ✅ > 95% recovery success rate
- ✅ 0 user reports of "lost account"

### Week 4 Targets:
- ✅ Retry window resolves > 90% of ordering races
- ✅ OrphanEventChecker confirms < 5 genuine orphans
- ✅ Average recovery time < 3 seconds
- ✅ Zero false-positive rollbacks

---

## 🚨 Rollback Plan

**If critical issues found:**

### Phase 1 Rollback (Pointer Only):
```dart
// Disable pointer creation in createOwnerBusiness()
// Comment out Step 3:
// await pointerRef.set(...); 

// Keep existing recovery (queries businesses collection)
```

### Phase 2 Rollback (Retry Window):
```kotlin
// Revert FirestoreSyncWorker.kt
// Treat permission-denied as fatal again
if (msg.contains("permission_denied")) {
    // Self-destruct sequence
}
```

### Phase 3 Rollback (Recovery UI):
```dart
// Skip RecoveryWrapper
home: _resolveHome(), // Instead of RecoveryWrapper(...)
```

---

## 📞 Support Contacts

**If issues occur:**
1. Check logs first (see monitoring section)
2. Review TEST_SCENARIOS.md for expected behavior
3. Check .kiro/reviews/PROGRESS_SUMMARY.md for implementation details
4. Consult .kiro/reviews/POINTER_DOCUMENT_ARCHITECTURE.md for architecture

---

## ✅ Deployment Checklist

Before going live:

- [ ] Firebase Rules deployed
- [ ] Test APK built and tested
- [ ] All 8 test scenarios passed
- [ ] Monitoring dashboard set up
- [ ] Rollback plan reviewed
- [ ] Team briefed on new architecture
- [ ] User support ready for "reconnect" dialog questions
- [ ] Backup of current production data

---

**Status:** 🟡 Awaiting Rules Deployment  
**Next Action:** Deploy Firebase Rules → Build APK → Test  
**Estimated Time:** 2-4 hours (testing phase)
