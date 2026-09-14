# Rule 22 & Daily Limits - Deployment Checklist

**Implementation Date:** 2026-09-11  
**Status:** ✅ Ready for Deployment  

---

## 📋 PRE-DEPLOYMENT VERIFICATION

### 1. Code Changes ✅
- [x] `firestore.rules` - Added `businesses/{businessId}/paymentEvents/{eventId}` rules
- [x] `lib/services/sync_queue_service.dart` - Added `_checkDailyLimit()` method
- [x] `lib/services/sync_queue_service.dart` - Modified `_performSync()` to check limits
- [x] `lib/services/local_database.dart` - `markLimitReached()` method exists (already implemented)

### 2. Documentation ✅
- [x] `.kiro/RULE_22_DAILY_LIMITS_IMPLEMENTATION.md` - Complete technical spec
- [x] `.kiro/COMPLETE_PROJECT_STATUS.md` - Progress updated (87% → 90%)
- [x] `.kiro/DEPLOYMENT_CHECKLIST.md` - This file

### 3. Dependencies ✅
- [x] Firebase Firestore SDK (already installed)
- [x] Cloud Firestore Security Rules support
- [x] Local SQLite database (already configured)

---

## 🚀 DEPLOYMENT STEPS

### Step 1: Deploy Firestore Security Rules

```bash
# Navigate to project root
cd c:\Users\DELL\Desktop\app\paybirr

# Deploy rules only (won't affect hosting/functions)
firebase deploy --only firestore:rules
```

**Expected Output:**
```
✔ firestore: rules uploaded successfully
✔ firestore: released rules firestore.rules to cloud.firestore

✔ Deploy complete!
```

**Rollback if needed:**
```bash
# Firebase Console → Firestore Database → Rules → View previous version → Publish
```

---

### Step 2: Verify Firestore Rules (Firebase Console)

1. Open **Firebase Console** → Your Project → **Firestore Database** → **Rules**

2. Verify the new rules appear:
```javascript
match /businesses/{businessId} {
  match /paymentEvents/{eventId} {
    allow create: if isBusinessOwner() && ...
  }
}
```

3. Test in **Rules Playground:**

**Test Case 1: Owner Write (SHOULD ALLOW)**
```
Authenticated: Yes
Auth UID: owner_uid_123
Path: /businesses/business_abc/paymentEvents/event_xyz
Operation: Create
Data: {
  "eventId": "event_xyz",
  "businessId": "business_abc",
  "amountMinor": 10000,
  ...
}

Firestore Data Mock:
/businesses/business_abc: { "ownerId": "owner_uid_123" }

Expected Result: ✅ ALLOW
```

**Test Case 2: Employee Write (SHOULD DENY)**
```
Authenticated: Yes
Auth UID: employee_uid_456
Path: /businesses/business_abc/paymentEvents/event_xyz
Operation: Create

Firestore Data Mock:
/businesses/business_abc: { "ownerId": "owner_uid_123" }

Expected Result: ❌ DENY (permission-denied)
```

**Test Case 3: Cross-Business Write (SHOULD DENY)**
```
Authenticated: Yes
Auth UID: owner_uid_123
Path: /businesses/business_xyz/paymentEvents/event_123
Data: { "businessId": "business_xyz", ... }

Firestore Data Mock:
/businesses/business_xyz: { "ownerId": "different_owner_789" }

Expected Result: ❌ DENY (permission-denied)
```

---

### Step 3: Test Daily Limits (Staging/Dev Environment)

**Prerequisites:**
- Test business with Free tier (default)
- Access to SMS simulator OR real bank account

**Test Scenario 1: Within Limit**
```
1. Clear test business's today's events (if any)
2. Send 10 test SMS → All should sync to Firestore
3. Verify in Firestore Console: 10 documents exist
4. Verify in Local SQLite: 10 records with sync_status='synced'
```

**Test Scenario 2: At Limit**
```
1. Send 10 more SMS (total: 20)
2. Verify in Firestore: 20 documents exist
3. Verify: 20th event synced successfully
```

**Test Scenario 3: Exceeds Limit**
```
1. Send 21st SMS
2. Check sync_queue_service logs:
   Expected: "🚫 Daily limit reached for business [id]: [eventId]"
3. Verify in Firestore: Still 20 documents (21st NOT synced)
4. Verify in Local SQLite:
   - 21st record exists
   - sync_status='limit_reached'
   - Owner can see it in local history
```

**Test Scenario 4: Next Day Reset**
```
1. Wait until next day (or mock system date)
2. Send new SMS
3. Verify: Event syncs to Firestore (counter reset)
```

---

### Step 4: Monitor Production

**Firestore Usage Dashboard:**
- Monitor document read count (daily limit queries)
- Expected: +1 count query per sync attempt

**Cloud Logging (if enabled):**
```
Filter: resource.type="cloud_firestore_document"
         AND protoPayload.authorizationInfo.permission="firestore.documents.create"

Look for:
- Permission denied errors from employees
- Successful writes from owners only
```

**App Logs (debug builds):**
```
Search for:
- "📊 Daily limit check: X/20 (business: Y)"
- "🚫 Daily limit reached for business"
- "✅ Firestore sync success"
```

---

## ⚠️ KNOWN LIMITATIONS & TODO

### Current Limitations:
1. **Premium Tier Detection:** Hardcoded `isPremium = false`
   - All businesses default to Free tier (20/day)
   - TODO: Read from Firestore `users/{uid}.subscriptionTier`

2. **Owner UI Feedback:** No prompt when limit reached
   - Owner sees event locally but no upgrade suggestion
   - TODO: Add banner/dialog in Owner history screen

3. **Employee FCM Blocking:** Manual (Cloud Function needed)
   - Current: Limit blocks Firestore sync (which would trigger FCM)
   - TODO: Cloud Function to enforce limit server-side

### Future Enhancements:
- [ ] Premium subscription management UI
- [ ] Limit usage indicator (e.g., "15/20 payments shared today")
- [ ] Email notification when approaching limit
- [ ] Grace period (allow 1-2 over limit before blocking)

---

## 🔄 ROLLBACK PLAN

**If issues arise after deployment:**

### Option 1: Rollback Firestore Rules
```bash
# Firebase Console → Firestore Database → Rules
# Click "View Previous Versions"
# Select previous version → Click "Publish"
```

### Option 2: Revert Code Changes
```bash
# Checkout previous commit
git log --oneline  # Find commit before changes
git revert <commit-hash>

# Rebuild and redeploy app
flutter clean
flutter build apk --release
```

### Option 3: Disable Daily Limit Temporarily
```dart
// In sync_queue_service.dart, comment out limit check:
// final limitReached = await _checkDailyLimit(businessId);
// if (limitReached) { ... }

// Rebuild and hotfix deploy
```

---

## 📞 SUPPORT CONTACTS

**Technical Lead:** [Your Name]  
**Firebase Admin:** [Admin Name]  
**Deployment Window:** Off-peak hours (e.g., 2-4 AM EAT)  
**Rollback Deadline:** Within 1 hour if issues detected  

---

## ✅ POST-DEPLOYMENT VERIFICATION

### Immediate (Within 1 hour):
- [ ] Firestore rules deployed successfully
- [ ] Rules Playground tests pass
- [ ] No spike in error logs
- [ ] Owner writes succeed
- [ ] Employee writes fail (permission-denied)

### Short-term (Within 24 hours):
- [ ] Daily limit enforced correctly (Free tier: 20)
- [ ] Local SQLite stores events beyond limit
- [ ] Owner history shows all events
- [ ] No data loss reported

### Long-term (Within 1 week):
- [ ] Monitor Firestore read usage (limit queries)
- [ ] Collect user feedback on limits
- [ ] Track premium upgrade conversions
- [ ] Analyze limit violation patterns

---

**Deployment Status:** 🟡 PENDING  
**Next Action:** Run `firebase deploy --only firestore:rules`  
**Approval Required:** YES (production deployment)
