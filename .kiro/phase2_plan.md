# Phase 2: Employee Connection Flow - Implementation Plan

**Status:** Ready to implement  
**Date:** January 2026

---

## 🎯 **User Clarification:**

**ያለው UI እንጠቀምበት!**
- Owner Dashboard ላይ employee phone input አለ
- "አስገባ" button ይጫናል → connection request ይሄዳል
- የነበረውን UI flow እንጠቀምበት፣ አዲስ አናስፈልግም
- TODO comments በየቦታው አሉ - Firebase integration ብቻ ያስፈልጋል

---

## 📍 **Current State Analysis:**

### **የአሁኑ UI Flow (Already Exists):**

```
┌──────────────────────────────────────┐
│ Owner Dashboard                      │
├──────────────────────────────────────┤
│ Business Name: [ab shop        ]    │
│                                      │
│ ሰራተኛዎችዎን ያገናኙ:                   │
│                                      │
│ ┌─────────────────────────────────┐ │
│ │ 0963971641  [✓ አስገባ]           │ │
│ └─────────────────────────────────┘ │
│                                      │
│ ┌─────────────────────────────────┐ │
│ │ 091xxxxxxx  [⏳ በመጠበቅ ላይ] [❌] │ │
│ └─────────────────────────────────┘ │
│                                      │
│ [+ ሰራተኛ አጨምር]                     │
│                                      │
│ [እሺ ቀጥል]                            │
└──────────────────────────────────────┘
```

### **States:**
1. **input** - Owner enters phone → "አስገባ" button
2. **pending** - Request sent → "በመጠበቅ ላይ" + cancel [❌]
3. **connected** - Employee accepted → ✓ badge

---

## 🔧 **Files to Modify:**

### **1. owner_dashboard_page.dart**
**Current:** TODO comments በ3 places

```dart
// Line 88: _sendRequest()
// TODO: ወደፊት Firebase Firestore ላይ pairing request document ይፈጠራል

// Line 95: _cancelRequest()
// TODO: ወደፊት Firestore ላይ ያለውን pairing request ይሰርዛል

// Line 101: _markConnectedForTesting()
// ***** ለሙከራ ብቻ (TEMPORARY): Firebase ስናገናኝ ይህ በራሱ በ Firestore listener ይተካል *****
```

**Changes Needed:**
```dart
void _sendRequest(int index) async {
  // Get employee phone
  String phone = InputValidator.cleanPhone(...);
  
  // Create connection request in Firestore
  await FirebaseService.createConnectionRequest(
    ownerId: currentUser.uid,
    ownerName: widget.ownerName,
    businessName: _businessNameController.text,
    employeePhone: phone,
  );
  
  // Update UI state
  setState(() => _employees[index]['status'] = 'pending');
}

void _cancelRequest(int index) async {
  // Delete connection request from Firestore
  String requestId = _employees[index]['requestId'];
  await FirebaseService.cancelConnectionRequest(requestId);
  
  setState(() => _employees[index]['status'] = 'input');
}

// Add Firestore listener in initState
void _listenToConnections() {
  FirebaseService.listenToConnectionRequests(
    ownerId: currentUser.uid,
    onUpdate: (requests) {
      // Update employee states based on Firestore
      setState(() {
        // Map requests to _employees list
      });
    },
  );
}
```

---

### **2. firebase_service.dart**
**Add new methods:**

```dart
class FirebaseService {
  // Create connection request
  static Future<String> createConnectionRequest({
    required String ownerId,
    required String ownerName,
    required String businessName,
    required String employeePhone,
  }) async {
    final doc = await _firestore.collection('connections').add({
      'ownerId': ownerId,
      'ownerName': ownerName,
      'businessName': businessName,
      'employeePhone': employeePhone,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }
  
  // Cancel connection request
  static Future<void> cancelConnectionRequest(String requestId) async {
    await _firestore.collection('connections').doc(requestId).update({
      'status': 'cancelled',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
  
  // Listen to owner's connection requests
  static Stream<List<ConnectionRequest>> listenToConnectionRequests({
    required String ownerId,
  }) {
    return _firestore
        .collection('connections')
        .where('ownerId', isEqualTo: ownerId)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => 
            ConnectionRequest.fromFirestore(doc)).toList());
  }
  
  // Employee accepts connection
  static Future<void> acceptConnection(String requestId, String employeeId) async {
    await _firestore.collection('connections').doc(requestId).update({
      'employeeId': employeeId,
      'status': 'accepted',
      'acceptedAt': FieldValue.serverTimestamp(),
    });
  }
  
  // Employee rejects connection
  static Future<void> rejectConnection(String requestId) async {
    await _firestore.collection('connections').doc(requestId).update({
      'status': 'rejected',
      'rejectedAt': FieldValue.serverTimestamp(),
    });
  }
}
```

---

### **3. Connection Model**
**Create:** `lib/models/connection_request.dart`

```dart
class ConnectionRequest {
  final String id;
  final String ownerId;
  final String ownerName;
  final String businessName;
  final String employeePhone;
  final String? employeeId;
  final String status; // pending, accepted, rejected, cancelled
  final DateTime createdAt;
  final DateTime? acceptedAt;
  
  ConnectionRequest({...});
  
  factory ConnectionRequest.fromFirestore(DocumentSnapshot doc) {...}
}
```

---

### **4. Employee Connection Page**
**File:** `lib/employee_screens/employee_connection/employee_connection_page.dart`

**Current State:** Already has UI for connection flow

**Changes Needed:**
- Replace mock data with Firestore query
- Listen to connection requests WHERE employeePhone == currentUser.phone
- Accept/Reject buttons → call FirebaseService methods

```dart
// In initState
void _loadConnectionRequests() {
  FirebaseService.listenToConnectionRequests(
    employeePhone: AppSession.phoneNumber,
  ).listen((requests) {
    setState(() {
      _pendingRequests = requests.where((r) => r.status == 'pending').toList();
    });
  });
}

// Accept button
void _onAccept(ConnectionRequest request) async {
  await FirebaseService.acceptConnection(
    request.id,
    FirebaseService.currentUser!.uid,
  );
  _showSuccess('ተገናኝተዋል!');
}

// Reject button
void _onReject(ConnectionRequest request) async {
  await FirebaseService.rejectConnection(request.id);
  _showSuccess('ውድቅ ተደርጓል!');
}
```

---

## 📊 **Firestore Structure:**

### **connections** Collection
```json
{
  "connections": {
    "conn_001": {
      "ownerId": "user_123",
      "ownerName": "አበባው",
      "businessName": "ab shop",
      "employeePhone": "+251963971641",
      "employeeId": null,
      "status": "pending",
      "createdAt": "2026-01-20T10:00:00Z",
      "acceptedAt": null,
      "rejectedAt": null
    },
    "conn_002": {
      "ownerId": "user_123",
      "ownerName": "አበባው",
      "businessName": "ab shop",
      "employeePhone": "+251911234567",
      "employeeId": "user_456",
      "status": "accepted",
      "createdAt": "2026-01-19T09:00:00Z",
      "acceptedAt": "2026-01-19T09:30:00Z"
    }
  }
}
```

---

## ✅ **Implementation Steps:**

### **Step 2.1: Connection Model & Service**
1. Create `connection_request.dart` model
2. Add FirebaseService methods
3. Test CRUD operations

### **Step 2.2: Owner Dashboard Integration**
1. Replace _sendRequest with Firestore call
2. Add Firestore listener for real-time updates
3. Update UI based on connection status
4. Remove _markConnectedForTesting (replaced by listener)

### **Step 2.3: Employee Connection Page**
1. Load pending requests from Firestore
2. Accept/Reject functionality
3. Real-time updates
4. Navigation after accept

### **Step 2.4: Notifications (Phase 3 preview)**
1. Add notification count badge
2. Show "New connection request" banner
3. Deep link to connection page

---

## 🎯 **Success Criteria:**

✅ Owner enters employee phone → creates Firestore document  
✅ Employee sees pending request in real-time  
✅ Employee accepts → status updates, owner sees "connected"  
✅ Employee rejects → request disappears  
✅ Owner cancels → request removed  
✅ Multiple employees supported (with premium limit)  
✅ No app reload needed (Firestore listeners)  

---

## 📝 **Notes:**

**የተሰጠ መመሪያ:**
> "እኔ Owner Dashboard አይቀይርም ወይ ሁልጊዜ የተሻለውን አቅጣጫ"

**Translation:** Don't change Owner Dashboard UI, keep existing flow

**Action:** ያለውን UI እንጠቀምበት, Firestore integration ብቻ እንጨምር

---

**Ready to implement?** Phase 2 በሚቀጥለው session እንጀምር! 🚀
