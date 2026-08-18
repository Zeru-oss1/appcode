# 🧪 Phase 2 Connection Test Guide

## 📱 Prerequisites
- Two devices OR one device with app uninstall/reinstall
- Firebase Test Mode enabled (`_isTestMode = true` in firebase_service.dart)

---

## 🔵 STEP 1: OWNER SETUP (ስልክ 1 / First Account)

### 1.1 Login as Owner
```yaml
Phone: +251964971641
OTP: 123456
```

### 1.2 Profile Setup
```yaml
Full Name: አበበ ተስፋዬ
Role: Owner (ባለቤት)
Business Name: ያልኩ ሱቅ
PIN: 123456 (any 6 digits)
```

### 1.3 Navigate to Manage Employees
```yaml
Dashboard → Bottom Navigation → "ሰራተኞች" (2nd tab)
OR
Dashboard → Drawer → "የሰራተኞች አስተዳደር"
```

### 1.4 Add Employee
```yaml
Click: "ሰራተኛ ጨምር" button
Enter:
  - የሰራተኛ ስም: ሙሉጌታ አበበ
  - ስልክ ቁጥር: 963971641 (WITHOUT +251)
Click: "አገናኝ" (Connect)
```

### ✅ Expected Result:
- Success message appears
- Employee card shows "Pending" badge
- Employee name: "ሙሉጌታ አበበ"
- Employee phone: "+251 963 971 641"
- Status: "በመጠባበቅ ላይ" (Pending)

---

## 🟢 STEP 2: EMPLOYEE SETUP (ስልክ 2 / Second Account)

### 2.1 Logout from Owner Account (if same device)
```yaml
Dashboard → More → Logout
OR
Uninstall app and reinstall
```

### 2.2 Login as Employee
```yaml
Phone: +251963971641
OTP: 123456
```

### 2.3 Profile Setup
```yaml
Full Name: ሙሉጌታ አበበ
Role: Employee (ሰራተኛ)
PIN: 123456 (any 6 digits)
```

### 2.4 Connection Page Auto-Appears
```yaml
✅ Expected Screen:
  Title: "ከባለቤትዎ ጋር ይገናኙ"
  
  Card Shows:
    - Business Name: "ያልኩ ሱቅ"
    - Owner Name: "አበበ ተስፋዬ"
    - Owner Phone: "+251964971641"
    - Time: "አሁን" or "2 ደቂቃ በፊት"
  
  Buttons:
    ✅ "ግንኙነት ፍጠር" (Accept)
    ❌ "አትቀበል" (Decline)
```

### 2.5 Accept Connection
```yaml
Click: ✅ "ግንኙነት ፍጠር"

Wait for:
  1. Loading spinner
  2. Permission screen (can skip for now)
  3. Success screen: "🎉 ግንኙነት ተፈጠረ!"
  
Click: "ጀምር" (Get Started)
```

### ✅ Expected Result:
- Navigate to Employee Dashboard
- 📋 **AUTO-FILL CHECK:**
  - Top card shows: "ያልኩ ሱቅ" (business name)
  - Payment input section ready
  - History tab accessible

---

## 🔵 STEP 3: OWNER VERIFICATION (Back to ስልክ 1)

### 3.1 Check Employee List (Real-time Update)
```yaml
Go to: "ሰራተኞች" tab (Manage Employees)

✅ Expected Changes:
  - Status changed from "Pending" → "Active"
  - Badge color: Grey → Green
  - Employee card shows:
      Name: "ሙሉጌታ አበበ"
      Phone: "+251 963 971 641"
      Status: "ንቁ" (Active)
      Icon: Green checkmark ✓
```

### 3.2 Check Dashboard Auto-Fill
```yaml
Go to: "ቤት" tab (Home/Dashboard)

✅ Expected:
  - Daily insights show connected employees
  - Employee name appears in recent activity (if any)
  - "የዛሬ ክፍያዎች" can be filtered by employee
```

---

## 🎯 SUCCESS CRITERIA

### ✅ Connection Success:
- [ ] Owner sees "Pending" employee before acceptance
- [ ] Employee receives real-time invitation
- [ ] Employee can accept invitation
- [ ] Owner sees real-time status change to "Active"
- [ ] Employee dashboard shows business name (auto-fill)
- [ ] No errors in console/logs

### ✅ Auto-Fill Verification:
- [ ] Employee Dashboard → Business Name = "ያልኩ ሱቅ"
- [ ] Owner Dashboard → Employee Name = "ሙሉጌታ አበበ"
- [ ] Connection persists after app restart

---

## 🔴 TROUBLESHOOTING

### Issue 1: Owner can't add employee
```yaml
Symptoms:
  - "Connect" button does nothing
  - Error message appears
  
Check:
  1. Firestore rules published?
     → https://console.firebase.google.com/project/paybirr-e2f5b/firestore/rules
     → Click "Publish" if rules are modified
  
  2. Firebase console logs:
     → Check for PERMISSION_DENIED errors
  
  3. Phone number format:
     → Must be 9 digits (WITHOUT +251)
```

### Issue 2: Employee doesn't see invitation
```yaml
Symptoms:
  - Connection page shows "በመጠባበቅ ላይ..." (Waiting)
  - No invitation card appears
  
Check:
  1. Phone numbers match exactly:
     Owner entered: 963971641
     Employee logged in: +251963971641
  
  2. Firebase console → Firestore → connections collection:
     → Document exists with status: "pending"?
  
  3. Internet connection active on employee device?
```

### Issue 3: Auto-fill not working
```yaml
Symptoms:
  - Employee dashboard shows empty business name
  - Owner dashboard doesn't show employee name
  
Check:
  1. Connection status is "accepted" in Firestore
  2. AppSession.businessName saved after acceptance
  3. employeeUid and connectedOwnerUid populated
```

---

## 📊 FIREBASE VERIFICATION

### Check Firestore Console:
```
https://console.firebase.google.com/project/paybirr-e2f5b/firestore/data
```

### Expected Documents:

#### 1. users/{ownerUid}
```json
{
  "fullName": "አበበ ተስፋዬ",
  "phoneNumber": "+251964971641",
  "role": "owner",
  "businessName": "ያልኩ ሱቅ",
  "createdAt": <timestamp>,
  "updatedAt": <timestamp>
}
```

#### 2. users/{employeeUid}
```json
{
  "fullName": "ሙሉጌታ አበበ",
  "phoneNumber": "+251963971641",
  "role": "employee",
  "connectedOwnerUid": "{ownerUid}",
  "createdAt": <timestamp>,
  "updatedAt": <timestamp>
}
```

#### 3. connections/{requestId}
```json
{
  "ownerUid": "{ownerUid}",
  "ownerName": "አበበ ተስፋዬ",
  "ownerBusinessName": "ያልኩ ሱቅ",
  "ownerPhoneNumber": "+251964971641",
  "employeePhoneNumber": "+251963971641",
  "employeeUid": "{employeeUid}",
  "employeeName": "ሙሉጌታ አበበ",
  "status": "accepted",
  "requestedAt": <timestamp>,
  "respondedAt": <timestamp>
}
```

---

## 🎬 NEXT STEPS AFTER SUCCESSFUL TEST

1. ✅ Commit Phase 2 test completion
2. 📸 Take screenshots of successful connection
3. 🚀 Ready to begin Phase 3 (Payment Flow & SMS)

---

## 📞 TEST ACCOUNTS REFERENCE

```yaml
Owner Account:
  Phone: +251964971641
  OTP: 123456
  Name: አበበ ተስፋዬ
  Business: ያልኩ ሱቅ
  Role: Owner

Employee Account:
  Phone: +251963971641
  OTP: 123456
  Name: ሙሉጌታ አበበ
  Role: Employee
  
PIN (Both): 123456
```
