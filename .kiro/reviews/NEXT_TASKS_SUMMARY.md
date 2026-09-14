# Next Tasks Summary
**Date:** 2026-09-11  
**Current Progress:** 94%  

---

## 🎯 ቀጣይ ስራዎች (Next Tasks)

### ⏳ Immediate (High Priority)

#### 1. **Firestore Rules Deployment**
```bash
firebase deploy --only firestore:rules
```
**Why:** Task 2 isPremium enforcement needs to be active

---

#### 2. **Owner Registration Flow Testing**
**Test Steps:**
1. Fresh install on test device
2. Complete OTP → Profile → Role Selection (Owner)
3. Enter business name: "Test Business ቡና ቤት"
4. Click "Continue"
5. Check terminal logs for:
   ```
   ✅ Business document created successfully
   ✅ businessId saved to EncryptedSharedPreferences: [uid]
   D/EncryptedPrefsManager: Retrieved business_id: [uid]
   ```

**Success Criteria:**
- ✅ No "business_id = null" error
- ✅ NotificationListener can process SMS

---

#### 3. **SMS Notification End-to-End Test**
**Test Flow:**
1. Owner registers (businessId created)
2. Send test Telebirr SMS to device
3. Check terminal logs:
   ```
   D/PaybirrNotifListener: ✅ Business validated
   D/PaybirrNotifListener: ✅ Notification extracted from Telebirr
   ```

**Expected Result:**
- ✅ SMS processed successfully
- ✅ Event saved to SQLite
- ✅ Event synced to Firestore

---

### 🔄 Medium Priority

#### 4. **Task 3 Navigation Guard Implementation**
**Goal:** Use `businessExists()` to route users

**Current Code (Future Location: main.dart):**
```dart
// After Firebase Auth initialization
final user = FirebaseAuth.instance.currentUser;

if (user != null && AppSession.role == 'owner') {
  final businessExists = await FirebaseService.businessExists(user.uid);
  
  if (businessExists) {
    // User completed registration
    Navigator.push(context, OwnerMainScreen());
  } else {
    // User registration incomplete (business not created)
    Navigator.push(context, IncompleteRegistrationScreen());
  }
}
```

**Benefits:**
- ✅ Server-side truth (works across devices)
- ✅ No local flags (more reliable)

---

#### 5. **App Killed Recovery (Task 4 Enhancement)**
**Scenario:** App crashes after Firestore write but before MethodChannel

**Solution:**
```dart
// In main.dart initialization:
if (AppSession.role == 'owner' && AppSession.businessId.isEmpty) {
  final user = FirebaseAuth.instance.currentUser;
  
  if (user != null) {
    final businessExists = await FirebaseService.businessExists(user.uid);
    
    if (businessExists) {
      // Recover businessId from Firestore
      AppSession.businessId = user.uid;
      await AppSession.save();
      
      // Save to native layer
      const platform = MethodChannel('com.example.paybirr/encrypted_prefs');
      await platform.invokeMethod('savePersistentBusinessId', {
        'businessId': user.uid,
      });
      
      print('✅ businessId recovered: ${user.uid}');
    }
  }
}
```

---

### 📊 Low Priority (Future Enhancements)

#### 6. **Employee BusinessId Assignment**
**Current Status:** NOT IMPLEMENTED

**Goal:** When employee accepts connection, receive businessId

**Implementation Location:** `FirebaseService.acceptConnectionRequest()`

**Code Structure:**
```dart
static Future<bool> acceptConnectionRequest(String requestId) async {
  // Get connection document
  final connectionDoc = await _firestore
      .collection('connections')
      .doc(requestId)
      .get();
  
  if (connectionDoc.exists) {
    final ownerUid = connectionDoc.data()!['ownerUid'] as String;
    
    // Update connection status
    await _firestore.collection('connections').doc(requestId).update({
      'status': 'accepted',
      'acceptedAt': FieldValue.serverTimestamp(),
    });
    
    // NEW: Save businessId to employee's session
    AppSession.businessId = ownerUid; // Employee's businessId = Owner's UID
    await AppSession.save();
    
    // NEW: Save to EncryptedSharedPreferences
    const platform = MethodChannel('com.example.paybirr/encrypted_prefs');
    await platform.invokeMethod('savePersistentBusinessId', {
      'businessId': ownerUid,
    });
    
    return true;
  }
  
  return false;
}
```

---

#### 7. **Premium Tier UI Integration**
**Goal:** Display "Upgrade to Premium" when daily limit reached

**Location:** `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart`

**UI Component:**
```dart
// Show banner when limit reached
if (todayEventCount >= 20) {
  Container(
    padding: EdgeInsets.all(16),
    color: AppColors.warning,
    child: Row(
      children: [
        Icon(Icons.warning, color: Colors.white),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            'Daily limit reached (20/20). Upgrade to Premium for 50 events/day.',
            style: TextStyle(color: Colors.white),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.push(context, PaymentPremiumPage()),
          child: Text('UPGRADE', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );
}
```

---

#### 8. **Retry Logic UI Enhancement**
**Goal:** Show retry button if business creation fails

**Current:** Simple error message  
**Future:** Retry button with exponential backoff

**Implementation:**
```dart
void _goToMainScreen() async {
  setState(() => _isCreatingBusiness = true);
  
  int retryCount = 0;
  const maxRetries = 3;
  
  while (retryCount < maxRetries) {
    final success = await FirebaseService.createOwnerBusiness(
      ownerUid: user.uid,
      businessName: sanitizedName,
      ownerPhoneNumber: ownerPhone,
    );
    
    if (success) {
      // Continue with MethodChannel save
      break;
    }
    
    retryCount++;
    if (retryCount < maxRetries) {
      await Future.delayed(Duration(seconds: retryCount * 2)); // Exponential backoff
    }
  }
  
  if (retryCount >= maxRetries) {
    setState(() => _isCreatingBusiness = false);
    _showSnack('Failed after $maxRetries attempts. Please try again.');
    return;
  }
  
  // ... rest of flow ...
}
```

---

## 📋 Testing Checklist

### Manual Testing Required:

- [ ] **Fresh Install Test**
  - Uninstall app
  - Reinstall
  - Complete owner registration
  - Verify businessId saved

- [ ] **Offline Registration Test**
  - Turn off WiFi/Data
  - Try to complete registration
  - Turn on internet
  - Retry registration
  - Verify no duplicate documents

- [ ] **App Kill Test**
  - Start registration
  - Kill app after entering business name
  - Reopen app
  - Complete registration
  - Verify recovery works

- [ ] **SMS Processing Test**
  - Register as owner
  - Receive Telebirr SMS
  - Check terminal logs
  - Verify SQLite save
  - Verify Firestore sync

- [ ] **Premium Bypass Test**
  - Try to create business with isPremium: true
  - Verify Firestore Rules block it
  - Check error message

- [ ] **Employee Connection Test**
  - Register as employee
  - Owner sends invitation
  - Employee accepts
  - Verify employee receives businessId

---

## 🚨 Known Issues / Edge Cases

### 1. **EncryptedSharedPreferences Failure (Non-Critical)**
**Scenario:** MethodChannel save fails but Firestore succeeds

**Current Behavior:**
- ✅ Firestore document created
- ❌ EncryptedPrefs save failed
- ✅ User proceeds to main screen
- ⚠️ NotificationListener may not work until app restart

**Solution:** Implement recovery in main.dart (Task 5)

---

### 2. **businessName Update vs businessId Creation**
**Current Flow:**
```dart
// Step 1: Create business document (NEW)
await FirebaseService.createOwnerBusiness(...)

// Step 2: Update user profile with businessName (EXISTING)
await FirebaseService.updateUserProfile(
  userId: user.uid,
  updates: {'businessName': sanitizedName},
);
```

**Potential Issue:** businessName stored in TWO places:
- `businesses/{uid}/businessName`
- `users/{uid}/businessName`

**Decision:** Keep both for now (users collection for quick profile access)

---

### 3. **Test Mode Phone Number Caching**
**Scenario:** Anonymous auth in test mode doesn't have phoneNumber

**Current Fix:**
```dart
static String? _testModePhoneNumber; // Cache test phone
```

**Potential Issue:** Cache cleared on app restart

**Better Solution (Future):**
```dart
// Store test phone in AppSession during login
AppSession.phoneNumber = testPhoneNumber;
await AppSession.save();

// Retrieve in FirebaseService
static String? get currentUserPhoneNumber {
  if (_isTestMode && user.phoneNumber == null) {
    return AppSession.phoneNumber; // Persistent cache
  }
  return user.phoneNumber;
}
```

---

## 📚 Documentation Needed

### 1. **User Guide: Owner Registration**
**Location:** `.kiro/guides/OWNER_REGISTRATION_GUIDE.md`

**Content:**
- Step-by-step screenshots
- What happens at each step
- Troubleshooting section

---

### 2. **Developer Guide: BusinessId Architecture**
**Location:** `.kiro/architecture/BUSINESS_ID_ARCHITECTURE.md`

**Content:**
- Why businessId = auth.uid?
- Firestore document structure
- EncryptedSharedPreferences flow
- Recovery scenarios

---

### 3. **Security Audit Report**
**Location:** `.kiro/security/BUSINESS_ID_SECURITY_AUDIT.md`

**Content:**
- Attack vectors tested
- Firestore Rules effectiveness
- MethodChannel validation
- Recommendations

---

## 🎯 Success Metrics

### KPIs to Track:

1. **Registration Success Rate**
   - Target: >99%
   - Measure: Successful business document creation / Total attempts

2. **Duplicate Document Rate**
   - Target: 0%
   - Measure: Multiple documents per ownerUid

3. **EncryptedPrefs Save Success Rate**
   - Target: >95%
   - Measure: Successful MethodChannel calls / Total attempts

4. **SMS Processing Success Rate**
   - Target: >98%
   - Measure: SMS processed with valid businessId / Total SMS received

5. **Premium Bypass Attempts**
   - Target: 0 successful bypasses
   - Measure: Firestore Rules violations logged

---

## 🔄 Continuous Improvement

### Weekly Review:
- Check Firestore console for duplicate documents
- Review error logs for MethodChannel failures
- Analyze SMS processing success rate
- Monitor premium upgrade patterns

### Monthly Audit:
- Security rules effectiveness
- Retry logic performance
- App crash recovery rate
- User feedback on registration flow

---

**Status:** ✅ READY FOR TESTING  
**Next Sprint:** Focus on testing + Task 3 implementation
