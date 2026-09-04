# Employee Owner Verification UX

**Purpose:** Prevent employee from accidentally sending payment request to wrong owner.

**Status:** Design approved, to be implemented in Task 4
**Last Updated:** 2026-08-21

---

## 🎯 Problem Statement

**Scenario:**
- Employee has multiple owner connections (or will in future)
- Employee creates payment request
- Employee might select wrong owner by mistake

**Risk:**
- Payment request goes to wrong business
- Owner A gets notification meant for Owner B
- Confusion and support issues

---

## ✅ Solution: Pre-Submit Verification Dialog

### **When:** Before creating PaymentRequest (Task 4)

### **UI Flow:**

```dart
// Step 1: Employee fills form
TextField(
  controller: amountController,
  decoration: InputDecoration(labelText: 'መጠን (ብር)'),
)

TextField(
  controller: senderNameController,
  decoration: InputDecoration(labelText: 'ላኪ ስም'),
)

// Step 2: Employee clicks submit
ElevatedButton(
  onPressed: () => _showOwnerVerificationDialog(),
  child: Text('ክፍያ አስገባ'),
)
```

### **Verification Dialog:**

```dart
Future<bool?> _showOwnerVerificationDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,  // Must choose
    builder: (context) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.orange),
          SizedBox(width: 8),
          Text('Owner ማረጋገጫ'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'የክፍያ ማሳወቂያ የሚደርስበት owner:',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          SizedBox(height: 16),
          
          // Owner info card
          Card(
            elevation: 2,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.blue[100],
                        child: Icon(Icons.business, color: Colors.blue),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ownerBusinessName,  // "አበበ ሱቅ"
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              ownerName,  // "አቶ አበበ ገብሬ"
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[700],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Divider(height: 24),
                  Row(
                    children: [
                      Icon(Icons.phone, size: 16, color: Colors.grey),
                      SizedBox(width: 8),
                      Text(
                        ownerPhone,  // "0964 97 1641"
                        style: TextStyle(
                          fontSize: 14,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          SizedBox(height: 16),
          
          // Confirmation question
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Row(
              children: [
                Icon(Icons.help_outline, color: Colors.orange[700], size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ይህ ትክክለኛው owner ነው?',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.orange[900],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('አይ', style: TextStyle(color: Colors.red)),
        ),
        ElevatedButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: Icon(Icons.check_circle),
          label: Text('አዎ አረጋግጫለሁ'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
          ),
        ),
      ],
    ),
  );
}
```

### **After Dialog:**

```dart
final confirmed = await _showOwnerVerificationDialog(context);

if (confirmed == true) {
  // Create PaymentRequest
  await _createPaymentRequest();
} else {
  // User said "No" - stay on form
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('ክፍያ አልተመዘገበም'),
      backgroundColor: Colors.orange,
    ),
  );
}
```

---

## 🎨 UI/UX Details

### **Visual Hierarchy:**
1. **Header:** Warning icon + "Owner ማረጋገጫ"
2. **Context:** "የክፍያ ማሳወቂያ የሚደርስበት owner:"
3. **Owner Card:** Prominent display of owner info
4. **Question:** Orange-highlighted confirmation prompt
5. **Actions:** Clear "አይ" vs "አዎ አረጋግጫለሁ"

### **Information Shown:**
- ✅ Business name (primary)
- ✅ Owner full name (secondary)
- ✅ Owner phone number (formatted)
- ✅ Business icon/avatar

### **Accessibility:**
- Large touch targets (buttons)
- High contrast text
- Clear visual hierarchy
- Cannot dismiss by tapping outside

---

## 🔒 Security Benefits

### **Prevents:**
1. ❌ Sending to wrong owner by mistake
2. ❌ Confusion in multi-owner scenarios
3. ❌ Support tickets from misrouted requests

### **Ensures:**
1. ✅ Employee consciously confirms owner
2. ✅ Owner phone number is visible (can verify)
3. ✅ One extra second to catch mistakes

---

## 📱 User Flow Example

### **Success Case:**
```
Employee:
1. Fills form: 500 ብር from "አበበ ከበደ"
2. Clicks "ክፍያ አስገባ"
3. Sees verification dialog
4. Reads: "አቶ ገብሬ - 0964971641"
5. Thinks: "አዎ ይህ የኔ boss ነው"
6. Clicks "አዎ አረጋግጫለሁ"
7. PaymentRequest created ✅
```

### **Error Caught:**
```
Employee:
1. Fills form: 500 ብር
2. Accidentally selected wrong owner dropdown
3. Clicks "ክፍያ አስገባ"
4. Sees verification dialog
5. Reads: "አቶ ተስፋዬ - 0912345678"
6. Thinks: "ውይ! ይህ የተሳሳተ ሰው ነው"
7. Clicks "አይ"
8. Returns to form → fixes owner selection ✅
```

---

## 🚫 What This Does NOT Do

### **Clarification:**

**❌ NOT:** Reading employee text on owner phone
- Employee types on their own phone
- Owner doesn't see it until Firestore sync

**❌ NOT:** Sending SMS to owner
- This is app-to-app communication
- Owner will get notification via FCM (if implemented)

**❌ NOT:** Blocking owner SMS parsing
- Owner phone still reads bank SMS automatically
- This verification is separate (before request creation)

**✅ IS:** A confirmation dialog on employee phone only
- Shows: "You're about to send request to THIS owner"
- Employee: "Yes, correct" or "No, wrong owner"

---

## 📋 Implementation Tasks

### **Task 4: Employee Payment Request Form**

**Add:**
1. Owner info display (from Phase 2 connection)
2. Verification dialog before submit
3. Confirmation handling logic
4. Error state if user cancels

**Files:**
- `lib/employee_screens/payment_request_form.dart` (new)
- Update `PHASE3_TASK_1_SPEC.md` → Task 4 section

---

## 🎯 Success Metrics

**Indicators:**
- ✅ Reduced "wrong owner" support tickets
- ✅ Employee confidence in using app
- ✅ Clear audit trail (employee explicitly confirmed)

---

**Status:** Approved for implementation in Task 4
**Priority:** Medium (nice UX improvement, not critical)
**Effort:** Low (1-2 hours)
