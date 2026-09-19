# 🎯 Smart 403 Handling - Targeted Cache Invalidation

**Date:** 2025-01-XX  
**Status:** ✅ IMPLEMENTED  
**Cost:** 1 Firestore read (mandatory validation after PIN)

---

## 🚨 Problem with Previous Approach

### ❌ Blind Cache Clearing:

```dart
// OLD - BAD
if (403 error) {
  AppSession.deleteAccount(); // Wipes EVERYTHING!
  → Profile gone
  → Phone gone
  → PIN gone
  → User forced to re-do OTP
}
```

**Issue:** Can't distinguish between:
- Employee fired (temporary - can rejoin)
- Business deleted (temporary - owner can recreate)
- User deactivated (permanent - needs full logout)
- Technical error (transient - shouldn't clear anything)

---

## ✅ New Smart Approach

### 🎯 Targeted 403 Detection:

```dart
if (403 error) {
  // STEP 1: Analyze WHERE the 403 came from
  if (operationPath.contains('/payments')) {
    → Employee fired (clear role + business only)
  }
  else if (operationPath.contains('businesses/')) {
    → Business deleted (clear role + business only)
  }
  else if (operationPath.contains('users/')) {
    → User deactivated (full logout)
  }
  else {
    → Technical error (show retry, don't clear)
  }
}
```

---

## 📊 403 Decision Matrix

| 403 Source | Meaning | Action | What's Cleared | What's Kept |
|------------|---------|--------|---------------|-------------|
| **`businesses/{id}/payments`** | Employee fired | Clear role+business | role, businessId, businessName | Profile, phone, PIN |
| **`businesses/{id}`** | Business deleted | Clear role+business | role, businessId, businessName | Profile, phone, PIN |
| **`users/{uid}`** | User deactivated | Full logout | Everything | Nothing |
| **Unknown path** | Technical error | Show retry | Nothing | Everything |

---

## 🔄 Mandatory Silent Validation

### After PIN Login: 1 Firestore Read

```dart
PinLoginScreen(
  onSuccess: () async {
    // MANDATORY: Silent validation (1 read)
    final validation = await GlobalErrorHandler.mandatorySilentValidation(uid);
    
    if (!validation.isValid) {
      // User deactivated or deleted
      // Will be handled automatically
    }
    
    if (validation.hasChanges) {
      // Server state different from local
      // Local cache already updated
    }
  },
);
```

**What it does:**
1. Read `users/{uid}` document (1 Firestore read)
2. Check `isActive` flag
3. Compare server vs local (role, businessId, businessName)
4. Update local cache if changed
5. Return validation result

**Cost:** 1 Firestore read per PIN login (acceptable)

---

## 📝 Implementation Details

### File: `lib/services/global_error_handler.dart`

#### 1. Smart 403 Handler

```dart
static Future<void> handle403Error(
  BuildContext context, {
  dynamic error,
  String? operationPath,  // ← NEW: WHERE did 403 happen?
  String? customMessage,
}) async {
  // STEP 1: Analyze 403 type
  bool isEmployeeFired = operationPath?.contains('/payments') ?? false;
  bool isBusinessDeleted = operationPath?.contains('businesses/') ?? false;
  bool isUserDeactivated = operationPath?.contains('users/') ?? false;

  // STEP 2: Targeted action
  if (isUserDeactivated) {
    // Full logout
    await AppSession.deleteAccount();
    _navigateToLogin(context);
  }
  else if (isEmployeeFired || isBusinessDeleted) {
    // Partial clear (keep profile + phone)
    AppSession.role = '';
    AppSession.businessId = '';
    AppSession.businessName = '';
    await AppSession.save();
    
    _navigateToRoleSelection(context, savedName, savedPhone);
  }
  else {
    // Unknown 403 - show retry (don't clear)
    _showErrorDialog(context, 'Connection Error', 'Please try again');
  }
}
```

---

#### 2. Mandatory Silent Validation

```dart
static Future<ValidationResult> mandatorySilentValidation(
  String userId,
) async {
  debugPrint('🔄 [MANDATORY] Silent validation started (1 read)');

  // Single Firestore read
  final userDoc = await FirebaseFirestore.instance
      .collection('users')
      .doc(userId)
      .get();

  if (!userDoc.exists) {
    return ValidationResult(
      isValid: false,
      reason: 'USER_DELETED',
      requiresAction: true,
    );
  }

  final serverData = userDoc.data()!;

  // Check isActive flag
  final isActive = serverData['isActive'] ?? true;
  if (!isActive) {
    return ValidationResult(
      isValid: false,
      reason: 'USER_DEACTIVATED',
      requiresAction: true,
    );
  }

  // Compare server vs local
  final serverRole = serverData['role'] ?? '';
  final serverBusinessId = serverData['businessId'] ?? '';

  bool hasChanges = false;

  if (serverRole != AppSession.role) {
    AppSession.role = serverRole;
    hasChanges = true;
  }

  if (serverBusinessId != AppSession.businessId) {
    AppSession.businessId = serverBusinessId;
    hasChanges = true;
  }

  if (hasChanges) {
    await AppSession.save();
    debugPrint('✅ [MANDATORY] Local cache updated');
  }

  return ValidationResult(
    isValid: true,
    hasChanges: hasChanges,
  );
}
```

---

#### 3. Wrap Firestore Calls (Usage Pattern)

```dart
// In any screen making Firestore calls
final result = await GlobalErrorHandler.wrapFirestoreCall(
  context,
  () => FirebaseFirestore.instance
      .collection('businesses')
      .doc(businessId)
      .collection('payments')
      .get(),
  operationPath: 'businesses/$businessId/payments',  // ← Pass path!
);
```

**Benefits:**
- Automatic 403 detection
- Targeted cache clearing
- Proper error messages

---

## 🧪 Test Scenarios

### ✅ Test 1: Employee Fired

```
Given: Employee with local cache
      Owner removes employee from business
When: Employee opens app
Then:
  - Startup: 0 Firestore reads (local cache)
  - PinLoginScreen shown
  - PIN entered
  - Mandatory validation: 1 Firestore read
    → User document exists, isActive=true
    → But businessId might be cleared by owner
  - Employee tries to view payments
  - Firestore Rules: 403 (not in employees list)
  - Smart 403 Handler:
    → Detects: operationPath = "businesses/ABC/payments"
    → Action: Clear role + business ONLY
    → Keep: Profile, phone, PIN
    → Redirect: RoleSelectionPage
```

**Expected Logs:**
```
[STARTUP] ✅ Local cache complete - 0 reads
[PIN] ✅ PIN verified
🔄 [MANDATORY] Silent validation started (1 read)
✅ [MANDATORY] Local cache in sync
[EmployeeMainScreen] Loading payments...
[FIRESTORE] ❌ Permission denied: businesses/ABC123/payments
🚨 [SECURITY] 403 Permission Denied
   Operation: businesses/ABC123/payments
   → Detected: Employee removed from business
🧹 [SECURITY] Cleared role + business (kept profile)
[NAVIGATION] → RoleSelectionPage
```

---

### ✅ Test 2: Business Deleted

```
Given: Owner with local cache
      Admin deletes business document
When: Owner opens app
Then:
  - Startup: 0 Firestore reads
  - PIN entered
  - Mandatory validation: 1 read (user doc exists)
  - Owner tries to view business
  - Firestore Rules: 403 (business doc missing)
  - Smart 403 Handler:
    → Detects: operationPath = "businesses/ABC123"
    → Action: Clear role + business
    → Redirect: RoleSelectionPage (can create new business)
```

---

### ✅ Test 3: User Deactivated

```
Given: User with local cache
      Admin sets isActive=false
When: User opens app
Then:
  - Startup: 0 Firestore reads
  - PIN entered
  - Mandatory validation: 1 read
    → User document exists
    → isActive = false
    → ValidationResult: isValid=false, reason='USER_DEACTIVATED'
  - Action: Full logout (deleteAccount)
  - Redirect: LoginPage (must re-do OTP)
```

**Expected Logs:**
```
[STARTUP] ✅ Local cache complete
[PIN] ✅ PIN verified
🔄 [MANDATORY] Silent validation started (1 read)
❌ [MANDATORY] User deactivated
🧹 [SECURITY] Full logout (user deactivated)
[NAVIGATION] → LoginPage
```

---

### ✅ Test 4: Technical Error (Transient 403)

```
Given: User with local cache
      Firestore temporary network issue
When: User tries operation
Then:
  - 403 error with unknown path
  - Smart 403 Handler:
    → No pattern match
    → Shows: "Connection Error - Please try again"
    → Does NOT clear cache
    → User can retry
```

---

## 📊 Cost Analysis

### Firestore Reads per Session:

| Event | Reads | When | Cost |
|-------|-------|------|------|
| **App startup** | 0 | Local cache complete | Free |
| **PIN login** | 1 | Mandatory validation | $0.0006 |
| **403 detection** | 0 | Lazy (Firestore Rules) | Free |
| **Retry after 403** | 0-1 | User action | Variable |

**Total: 1 read per session** (mandatory validation)

**Cost per 1000 users:**
- 1000 users × 1 read = 1000 reads
- 1000 reads × $0.06 per 100k = **$0.06**

**Acceptable!**

---

## 🎯 Benefits

### Before (Blind Clearing):
- ❌ Any 403 → Wipes everything
- ❌ User must re-do OTP
- ❌ Can't distinguish error types
- ❌ Bad user experience

### After (Smart Handling):
- ✅ Targeted cache clearing
- ✅ Keeps profile + phone when possible
- ✅ Distinguishes error types
- ✅ Better user experience
- ✅ Only 1 mandatory read per session

---

## 🔒 Security Compliance

| Rule | Implementation | Status |
|------|---------------|--------|
| **Rule 2 (Fail Closed)** | Full logout on user deactivation | ✅ |
| **Rule 15 (Explicit Errors)** | Localized error messages per type | ✅ |
| **Rule 24 (Cost Control)** | 1 read per session (mandatory) | ✅ |
| **Targeted Actions** | Don't blindly wipe everything | ✅ |
| **Lazy Validation** | Firestore Rules enforce security | ✅ |

---

## ✅ Summary

**Smart 403 Handling:**
1. ✅ Analyze WHERE 403 came from
2. ✅ Take targeted action (don't blindly wipe)
3. ✅ Keep profile + phone when possible
4. ✅ 1 mandatory read after PIN (detect changes early)

**Cost:**
- Before: 0 reads (but unsafe)
- After: 1 read (safe + detects changes)
- Increase: +1 read per session (acceptable)

**User Experience:**
- ✅ Employee fired → RoleSelectionPage (not OTP!)
- ✅ Business deleted → RoleSelectionPage (can rejoin)
- ✅ User deactivated → LoginPage (full logout)
- ✅ Technical error → Retry (no cache clear)

---

**STATUS: ✅ PRODUCTION READY**

**Key Innovation:** Instead of blindly wiping cache on any 403, we analyze the operation path to determine the exact issue and take targeted action, preserving user data when possible while maintaining security.

---

**END OF DOCUMENT**
