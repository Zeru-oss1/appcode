# Phase 3: Payment Flow - End-to-End Test Plan

## 🎯 Overview
Complete testing guide for PayBirr Phase 3 payment verification system.

**Test Environment:**
- 2 Android devices (or 1 device + emulator)
- Owner account: +251964971641
- Employee account: +251963971641
- Firebase test mode enabled

---

## ✅ PREREQUISITES

### Before Testing:
- [ ] Firebase rules deployed (`firebase deploy --only firestore:rules`)
- [ ] Android SMS permissions configured (see `android/SETUP_SMS_LISTENER.md`)
- [ ] Owner and Employee accounts created
- [ ] Owner-Employee connection established (Phase 2)
- [ ] Test SMS messages prepared

---

## 🧪 TEST SCENARIOS

### **Scenario 1: Happy Path - Single Employee, Single Payment**

#### **Step 1: Employee Creates PaymentRequest**

**Device:** Employee Phone  
**Action:** Create expected payment

```yaml
Test Data:
  Amount: 500 ብር
  Sender Name: አበበ ከበደ
  Note: "Coffee beans payment"

Expected Result:
  ✅ PaymentRequest created in Firestore
  ✅ Status: pending
  ✅ expiresAt: now + 24 hours
  ✅ amountCents: 50000 (500 * 100)
```

**Verification:**
```
Firestore Console → paymentRequests → Check document created
```

---

#### **Step 2: Owner Receives SMS**

**Device:** Owner Phone  
**Action:** Receive bank SMS (real or simulated)

**Test SMS (Telebirr):**
```
You have received ETB 500.00 from ABEBE KEBEDE (0912345678) on 15/01/2025 at 14:30. Ref: TBR123456789. Your new balance is ETB 1,500.00
```

**Expected Result:**
```yaml
✅ SMS parsed successfully
✅ PaymentEvent created in Firestore:
    referenceId: TBR123456789
    amountCents: 50000
    senderName: ABEBE KEBEDE
    bank: telebirr
    isClaimed: false
```

**Verification:**
```
Firestore Console → paymentEvents → Check document created
Flutter logs: "✅ PaymentEvent created: TBR123456789"
```

---

#### **Step 3: Employee Claims Payment**

**Device:** Employee Phone  
**Action:** Open Payment Claim Page → See unclaimed payment → Click "Claim"

**Expected Result:**
```yaml
✅ Claim created in Firestore
✅ PaymentRequest.status: matched
✅ PaymentEvent.isClaimed: true
✅ Success message: "ክፍያው ተጠይቋል፣ ባለቤቱ ያረጋግጣል"
```

**Verification:**
```
Firestore Console → claims → Check document created
Firestore Console → paymentRequests → Status = matched
Firestore Console → paymentEvents → isClaimed = true
```

---

#### **Step 4: Owner Verifies Claim**

**Device:** Owner Phone  
**Action:** Open Payment Conflicts Page → See pending claim → Verify sender name → Click "Yes, Verify"

**Expected Dialog:**
```
የላኪ ስም:
  ከ SMS የተገኘ: ABEBE KEBEDE
  የተጠበቀ: አበበ ከበደ

እባክዎ የደንበኛውን ስልክ ወይም ደረሰኝ በማየት የላኪው ስም ያረጋግጡ
```

**Expected Result:**
```yaml
✅ Claim.status: approved
✅ PaymentRequest.status: confirmed
✅ Success message: "ክፍያው ተረጋግጧል"
```

**Verification:**
```
Firestore Console → claims → status = approved
Firestore Console → paymentRequests → status = confirmed
```

---

### **Scenario 2: Multiple Employees Claim Same Payment (Conflict)**

#### **Setup:**
- 2 employees connected to same owner
- Both create PaymentRequest for 500 ብር
- Owner receives ONE SMS for 500 ብር

#### **Step 1: Employee A Creates Request**

```yaml
Employee A:
  Amount: 500 ብር
  Sender: አበበ ከበደ
```

#### **Step 2: Employee B Creates Request**

```yaml
Employee B:
  Amount: 500 ብር
  Sender: መስፍን ተስፋዬ
```

#### **Step 3: Owner Receives SMS**

```yaml
SMS Content: "ETB 500.00 from ABEBE KEBEDE"
PaymentEvent Created: 
  senderName: ABEBE KEBEDE
  amountCents: 50000
```

#### **Step 4: Both Employees Claim**

**Employee A:** Claims payment  
**Employee B:** Claims payment

**Expected Result:**
```yaml
✅ 2 Claims created (both pending)
✅ Owner sees BOTH claims
```

#### **Step 5: Owner Approves ONE Claim**

**Owner Action:** Reviews both claims → Verifies sender name matches "አበበ ከበደ" (Employee A) → Approves Employee A's claim

**Expected Result:**
```yaml
✅ Employee A Claim: status = approved
✅ Employee B Claim: status = rejected (auto)
✅ Employee A Request: status = confirmed
✅ Employee B Request: status = rejected
✅ Rejection reason: "ክፍያው ለሌላ ሰራተኛ ተረጋግጧል"
```

---

### **Scenario 3: Owner Rejects Claim (Wrong Sender)**

#### **Step 1: Employee Creates Request**

```yaml
Amount: 500 ብር
Sender: አበበ ከበደ
```

#### **Step 2: Owner Receives SMS (Different Sender)**

```yaml
SMS: "ETB 500.00 from MULUGETA TESFAYE"
```

#### **Step 3: Employee Claims (Name Mismatch)**

**Expected UI:**
```yaml
⚠️ Names don't match indicator shown
Expected: አበበ ከበደ
Actual: MULUGETA TESFAYE
```

#### **Step 4: Owner Rejects Claim**

**Owner Action:** Reviews claim → Sees name mismatch → Clicks "No, Reject" → Selects "የኔ ደንበኛ አይደለም"

**Expected Result:**
```yaml
✅ Claim.status: rejected
✅ PaymentRequest.status: rejected
✅ PaymentEvent.isClaimed: false (released for re-claiming)
```

---

### **Scenario 4: Request Expiry (24 Hours)**

#### **Setup:**
```yaml
Employee creates PaymentRequest
expiresAt: now + 24 hours
```

#### **Test:**
```yaml
Wait 24 hours (or manually update Firestore timestamp)
Employee tries to claim payment
```

**Expected Result:**
```yaml
✅ Expired requests not shown in claim list
✅ isExpired = true
✅ canBeClaimed = false
```

---

### **Scenario 5: Daily Limit Testing**

#### **Free Account (20/day):**

```yaml
Step 1: Create 19 PaymentRequests (success)
Step 2: Create 20th PaymentRequest (success)
Step 3: Create 21st PaymentRequest (blocked)

Expected:
  ✅ Limit reached message
  ✅ todayCount = 20
  ✅ isLimitReached = true
```

#### **Premium Account (50/day):**

```yaml
Step 1: Upgrade to premium
Step 2: Limit increased to 50
Step 3: Can create up to 50/day
```

---

### **Scenario 6: SMS Parser Accuracy**

#### **Test Different SMS Formats:**

**Telebirr Format 1:**
```
You have received ETB 500.00 from ABEBE KEBEDE (0912345678) on 15/01/2025 at 14:30. Ref: TBR123456789.
```

**Telebirr Format 2:**
```
ETB 500.00 received from ABEBE KEBEDE. Ref: TBR987654321
```

**CBE Format:**
```
Acct ****1234 CR ETB 500.00 from ABEBE KEBEDE 15Jan25 14:30 Ref:CBE123456 Bal:ETB 1,500.00
```

**Expected:**
```yaml
✅ All formats parsed correctly
✅ Amount extracted: 50000 cents
✅ Sender name extracted
✅ Reference ID extracted
✅ Timestamp parsed (or fallback to now)
```

---

### **Scenario 7: Deduplication (Same SMS Twice)**

#### **Test:**
```yaml
Step 1: Receive SMS (Ref: TBR123456789)
Step 2: Receive SAME SMS again (duplicate)
```

**Expected Result:**
```yaml
✅ Only ONE PaymentEvent created
✅ Firestore uses referenceId as document ID
✅ Duplicate SMS updates existing document (SetOptions.merge)
```

---

## 🐛 ERROR SCENARIOS

### **Error 1: No Internet Connection**

**Test:** Disconnect internet → Try to claim payment

**Expected:**
```yaml
❌ Error message: "ኢንተርኔት ግንኙነት የለም"
✅ App doesn't crash
✅ Retry when back online
```

---

### **Error 2: Firebase Permission Denied**

**Test:** Update Firestore rules to deny access → Try operation

**Expected:**
```yaml
❌ Error caught gracefully
❌ User-friendly message shown
✅ No crash
```

---

### **Error 3: SMS Permission Denied**

**Test:** Deny SMS permission → Owner can't receive SMS

**Expected:**
```yaml
⚠️ Permission prompt shown
⚠️ Fallback: Owner manually creates PaymentEvent
✅ App still functional
```

---

## 📊 VERIFICATION CHECKLIST

### **Firestore Data Integrity:**
- [ ] All documents have required fields
- [ ] Timestamps are in UTC
- [ ] amountCents are integers (no decimals)
- [ ] Reference IDs are unique
- [ ] Status transitions are valid

### **UI/UX:**
- [ ] Loading states shown
- [ ] Error messages in Amharic + English
- [ ] Success feedback provided
- [ ] Real-time updates work
- [ ] Empty states handled

### **Security:**
- [ ] Firestore rules enforced
- [ ] Employees can't see other employees' data
- [ ] Owner can't modify employee requests
- [ ] Amount validation enforced server-side

### **Performance:**
- [ ] List loads in < 2 seconds
- [ ] Real-time updates instant
- [ ] No memory leaks
- [ ] Offline behavior graceful

---

## 🚀 DEPLOYMENT CHECKLIST

### **Before Launch:**
- [ ] Firebase rules deployed
- [ ] Android SMS setup complete
- [ ] Test all scenarios above
- [ ] Check Firestore indexes created
- [ ] Verify SMS parser with real bank SMS
- [ ] Test on multiple Android versions
- [ ] Check daily limit reset at midnight
- [ ] Test premium vs free limits
- [ ] Verify deduplication works

### **Production Monitoring:**
- [ ] Set up Firebase Analytics
- [ ] Monitor Firestore read/write counts
- [ ] Track SMS parsing success rate
- [ ] Monitor claim approval/rejection rates
- [ ] Check for error spikes

---

## 📝 TEST EXECUTION LOG

### **Test Run #1 - [DATE]**

| Scenario | Status | Notes |
|----------|--------|-------|
| Scenario 1: Happy Path | ⏳ Pending | |
| Scenario 2: Conflicts | ⏳ Pending | |
| Scenario 3: Rejection | ⏳ Pending | |
| Scenario 4: Expiry | ⏳ Pending | |
| Scenario 5: Limits | ⏳ Pending | |
| Scenario 6: SMS Parser | ⏳ Pending | |
| Scenario 7: Deduplication | ⏳ Pending | |

**Issues Found:**
- [ ] Issue #1: [Description]
- [ ] Issue #2: [Description]

---

## 🎓 MANUAL TESTING TIPS

### **Using Firebase Console:**
```
1. Open: https://console.firebase.google.com/project/paybirr-e2f5b/firestore
2. Collections: paymentRequests, paymentEvents, claims
3. Watch real-time updates as you test
```

### **Using Flutter DevTools:**
```
1. Run: flutter run --debug
2. Open DevTools
3. Monitor console logs for parsing messages
4. Check network requests
```

### **Simulating SMS (Without Real SMS):**
```dart
// In owner phone app
await NotificationListenerService().simulateSms(
  sender: 'Telebirr',
  smsText: 'You have received ETB 500.00 from ABEBE KEBEDE. Ref: TBR123456789',
);
```

---

## ✅ SUCCESS CRITERIA

**Phase 3 is complete when:**
- [ ] All 7 scenarios pass
- [ ] No critical bugs found
- [ ] Firestore rules enforce security
- [ ] SMS parsing works for Telebirr + CBE
- [ ] Daily limits work correctly
- [ ] Multiple employees handled properly
- [ ] Owner verification works smoothly

---

**Last Updated:** Phase 3 - Task #8  
**Status:** Ready for testing  
**Next:** Deploy Firebase rules → Run tests → Fix issues → Launch 🚀
