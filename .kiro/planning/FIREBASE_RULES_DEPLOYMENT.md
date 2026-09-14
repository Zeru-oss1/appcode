# Firebase Rules Deployment Guide
**Date:** 2026-09-12  
**Target:** Add owners collection rules

---

## 🎯 What We're Adding

የሚቀጥለውን **owners collection rules** ወደ existing rules መጨመር አለብን፤

```javascript
// OWNERS COLLECTION - Pointer Document (Phase 1)
match /owners/{ownerUid} {
  allow create: if isSignedIn() &&
                   request.auth.uid == ownerUid &&
                   !exists(/databases/$(database)/documents/owners/$(ownerUid)) &&
                   request.resource.data.keys().hasAll(['businessId', 'createdAt']);
  
  allow update: if isSignedIn() &&
                   request.auth.uid == ownerUid &&
                   !exists(/databases/$(database)/documents/businesses/$(resource.data.businessId));
  
  allow read: if isSignedIn() && request.auth.uid == ownerUid;
  
  allow delete: if false;
}
```

---

## 📋 Deployment Steps

### 1. Open Firebase Console
👉 https://console.firebase.google.com

### 2. Select Your Project
- Click on your PayBirr project

### 3. Navigate to Firestore Rules
- Left sidebar → **Firestore Database**
- Top tabs → **Rules**

### 4. Current Rules View
You should see your existing rules file.

### 5. Find the Insertion Point
Scroll to **line 360** (after the businesses collection rules, before the default deny-all).

Look for this section:
```javascript
    // ========================================================================
    // DEFAULT: Deny everything else
    // ========================================================================
```

### 6. Insert New Rules
**BEFORE** the default section, add:

```javascript
    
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

### 7. Validate Rules
- Click **"Validate"** button (top-right corner)
- Should show ✅ "Rules are valid"

### 8. Publish
- Click **"Publish"** button
- Confirmation dialog → **"Publish"**

### 9. Verify Deployment
- Check timestamp: Should show "Active - {current time}"
- Rules tab should show green checkmark

---

## ✅ Verification Test

### Quick Test (Firebase Console):
1. Go to **Firestore Database → Data**
2. Click **"+ Start collection"**
3. Collection ID: `owners`
4. Document ID: `test_user_123`
5. Field: `businessId` (string) = `testBusiness123`
6. Field: `createdAt` (timestamp) = (current time)
7. Click **"Save"**

**Expected:**
- ❌ Should fail with "PERMISSION_DENIED" (because you're not authenticated as test_user_123)
- ✅ This confirms rules are working!

### Full Test (App):
1. Build APK: `flutter build apk --debug`
2. Install on device
3. Register new business
4. Check Firestore → owners collection
5. Should see pointer document created

---

## 🚨 Troubleshooting

### Issue 1: "Syntax error near line X"
**Solution:** Check for missing commas, brackets, or quotes.

### Issue 2: "Function isSignedIn() not found"
**Solution:** Rules were inserted in wrong place. Should be INSIDE the `service cloud.firestore` block.

### Issue 3: Rules validate but don't work
**Solution:**
- Hard refresh console (Ctrl+F5)
- Wait 1-2 minutes for propagation
- Check "Active" timestamp updated

### Issue 4: Can't publish rules
**Solution:**
- Check project permissions (must be Editor or Owner)
- Try incognito browser window
- Clear browser cache

---

## 📸 Visual Guide

**Step 3: Firestore Database → Rules**
```
┌─────────────────────────────────────────┐
│ Firestore Database                      │
├─────────────────────────────────────────┤
│ ⚫ Data   ⚫ Rules   ⚫ Indexes   ⚫ Usage│ <- Click "Rules"
└─────────────────────────────────────────┘
```

**Step 5: Insertion Point**
```javascript
... (existing businesses collection rules)

    } // End of businesses collection

    // ========== INSERT NEW RULES HERE ========== //
    
    // ========================================================================
    // DEFAULT: Deny everything else
    // ========================================================================
```

**Step 7: Validate & Publish**
```
┌──────────────────────────────────────────────┐
│  [Validate]            [Publish]             │ <- Click these
└──────────────────────────────────────────────┘
```

---

## ✅ Success Confirmation

You'll know rules deployed successfully when:
1. ✅ "Active" timestamp shows current time
2. ✅ No red error messages
3. ✅ Green checkmark on Rules tab
4. ✅ App can create pointer documents

---

**Status:** 📋 Manual deployment guide ready  
**Next:** Follow steps above → Test → Build APK
