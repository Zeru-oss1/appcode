# Phase 3: Incremental Testing Plan

## ⚠️ LESSON LEARNED
**Problem:** Built all 8 tasks at once without testing  
**Risk:** If one fails, hard to debug  
**Solution:** Test each task incrementally

---

## 📋 STEP-BY-STEP TESTING

### **✅ Step 1: Deploy Firebase Rules**
**What:** Deploy firestore.rules to Firebase  
**Why:** Security rules must be live before testing

```bash
firebase deploy --only firestore:rules
```

**Verify:**
- [ ] No deployment errors
- [ ] Rules visible in Firebase Console
- [ ] Existing Phase 1 & 2 still work

**Status:** ⏳ NEXT

---

### **Step 2: Test Payment Models (No UI yet)**
**What:** Create test documents in Firestore Console  
**Why:** Verify models serialize correctly

**Manual Test:**
1. Open Firestore Console
2. Create test `paymentRequests` document
3. Create test `paymentEvents` document
4. Create test `claims` document

**Expected:**
- [ ] Documents created successfully
- [ ] No validation errors
- [ ] Timestamps work
- [ ] Integer cents stored correctly

**Status:** ⏳ Pending (after Step 1)

---

### **Step 3: Test SMS Parser (Isolated)**
**What:** Unit test SMS parser WITHOUT UI  
**Why:** Parser must work before SMS listener

**Create test file:** `test/sms_parser_test.dart`

```dart
void main() {
  test('Parse Telebirr SMS', () {
    final sms = 'You have received ETB 500.00 from ABEBE KEBEDE. Ref: TBR123';
    final parsed = SmsParserService.parse(sms, 'Telebirr');
    
    expect(parsed, isNotNull);
    expect(parsed!.amountCents, 50000);
    expect(parsed.senderName, contains('ABEBE'));
  });
  
  test('Parse CBE SMS', () {
    final sms = 'Acct ****1234 CR ETB 500.00 from ABEBE KEBEDE Ref:CBE123';
    final parsed = SmsParserService.parse(sms, 'CBE');
    
    expect(parsed, isNotNull);
    expect(parsed!.amountCents, 50000);
  });
}
```

**Status:** ⏳ Pending

---

### **Step 4: Test Daily Limits (Console)**
**What:** Verify limit service WITHOUT payment flow  
**Why:** Limits must work independently

**Manual Test:**
1. Run app
2. Check console logs for limit tracking
3. Manually update Firestore count
4. Verify UI updates

**Status:** ⏳ Pending

---

### **Step 5: Test SMS Listener (Simulated SMS)**
**What:** Send test SMS WITHOUT real bank SMS  
**Why:** Verify listener works before real SMS

**Test:**
```dart
await NotificationListenerService().simulateSms(
  sender: 'Telebirr',
  smsText: 'ETB 500.00 from TEST. Ref: TEST123',
);
```

**Verify:**
- [ ] PaymentEvent created in Firestore
- [ ] Parsing successful
- [ ] Console logs correct

**Status:** ⏳ Pending

---

### **Step 6: Test Employee Claim Page (Dummy Data)**
**What:** Open claim page with manual Firestore data  
**Why:** Test UI before full flow

**Setup:**
1. Manually create PaymentEvent in Firestore
2. Manually create PaymentRequest in Firestore
3. Open claim page
4. Try to claim

**Verify:**
- [ ] Page loads
- [ ] Events displayed
- [ ] Claim button works
- [ ] Firestore updated

**Status:** ⏳ Pending

---

### **Step 7: Test Owner Conflicts Page (Dummy Data)**
**What:** Open conflicts page with manual claim  
**Why:** Test verification UI

**Setup:**
1. Manually create Claim in Firestore
2. Open conflicts page
3. Try approve/reject

**Verify:**
- [ ] Page loads
- [ ] Claims displayed
- [ ] Approve works
- [ ] Reject works

**Status:** ⏳ Pending

---

### **Step 8: End-to-End Test (Real Flow)**
**What:** Full flow with real data  
**Why:** Final integration test

**Flow:**
1. Employee creates PaymentRequest
2. Owner receives SMS (simulated)
3. Employee claims payment
4. Owner verifies

**Status:** ⏳ Pending (after all above pass)

---

## 🗂️ FILE ORGANIZATION

**You mentioned:** Too many files, organize better

### **Current Structure (Good):**
```
lib/
  models/
    payment_models.dart ✅
  services/
    sms_parser_service.dart ✅
    notification_listener_service.dart ✅
    payment_limit_service.dart ✅
  employee_screens/
    payment_claim_page.dart ✅
  owner_screens/
    payment_conflicts_page.dart ✅
```

**This is GOOD organization!** ✅
- Models in `models/`
- Services in `services/`
- UI in `screens/`

**No changes needed** - structure is clean!

---

## 📊 TESTING TRACKER

### **Session Progress:**
- [ ] Step 1: Deploy rules
- [ ] Step 2: Test models
- [ ] Step 3: Test parser
- [ ] Step 4: Test limits
- [ ] Step 5: Test SMS listener
- [ ] Step 6: Test claim page
- [ ] Step 7: Test conflicts page
- [ ] Step 8: End-to-end

**Current Step:** 1 (Deploy)

---

## 💡 NOTES FOR KIRO

**Remember these points:**
1. ✅ User wants ONE TASK AT A TIME
2. ✅ Test EACH task before next
3. ✅ Deploy Firebase rules FIRST
4. ✅ Use Firestore Console for manual testing
5. ✅ Don't build UI until backend works
6. ✅ File organization is GOOD - don't change

**Next Session:**
- Start with Step 1 (Deploy rules)
- Test existing Phase 1 & 2 still work
- Then move to Step 2

---

**Last Updated:** After Phase 3 completion  
**Status:** Ready to restart incrementally  
**Next:** Deploy Firebase rules
