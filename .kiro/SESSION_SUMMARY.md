# PayBirr - የባለቤት-ሰራተኛ ግንኙነት ሁኔታ (Connection Status)

## 📱 የግንኙነት ፍሰት (Connection Flow)

### ✅ የተጠናቀቁ ነገሮች (What's Already Working)

#### 1️⃣ **የባለቤት በኩል (Owner Side) - `owner_dashboard_page.dart`**
- ✅ ባለቤቱ የሰራተኛውን ስልክ ቁጥር ማስገባት ይችላል
- ✅ "ጥያቄ ላክ" (Send Request) button አለ
- ✅ Firebase Firestore connection document መፍጠር (currently commented - TODO)
- ✅ Status indicators: input → pending → connected
- ✅ የስልክ ቁጥር validation በ`InputValidator` service

**የ Firestore Data Structure:**
```javascript
connections/{requestId}:
  - ownerUid: "xyz123"
  - ownerName: "አበበ ከበደ"
  - ownerBusinessName: "አቢሲኒያ ሱቅ"
  - ownerPhoneNumber: "+251911234567"
  - employeePhoneNumber: "+251922345678"
  - status: "pending" | "accepted" | "rejected"
  - requestedAt: Timestamp
  - acceptedAt: Timestamp (when accepted)
  - employeeUid: "abc456" (filled when accepted)
  - employeeName: "ሙሉጌታ አለሙ" (filled when accepted)
```

#### 2️⃣ **የሰራተኛ በኩል (Employee Side) - `employee_connection_page.dart`**
- ✅ **Real-time Firebase Stream Listener** implemented!
- ✅ `FirebaseService.listenToConnectionRequests(phoneNumber)` በመጠቀም
- ✅ Pending invitations በራስ-አገዳደብ (automatically) ታያሉ
- ✅ የባለቤቱን መረጃ ማሳያ:
  - Business name
  - Owner name
  - Owner phone
  - Time ago (ምን ያህል ጊዜ በፊት እንደተላከ)
- ✅ Accept / Decline buttons
- ✅ `FirebaseService.acceptConnection()` - connection መቀበል
- ✅ `FirebaseService.rejectConnection()` - connection መሰረዝ
- ✅ የባለቤቱ businessName በAppSession ውስጥ መቀመጥ
- ✅ Notification permission screen (placeholder for Phase 3)
- ✅ Success screen እና ወደ Employee Main Screen መሄድ

### 🎯 የሰራተኛ ስም Auto-fill (Employee Name Synchronization)

**የአሁኑ አሠራር (Current Implementation):**

1. **Login ላይ:**
   - ሰራተኛው በ`profile_setup_screen.dart` ላይ የራሱን ስም ያስገባል
   - ስሙ በ`AppSession.employeeName` ውስጥ ይቀመጣል
   - ሁሉም employee screens ከAppSession ይነበባል

2. **Connection Accept ላይ:**
   ```dart
   // employee_connection_page.dart - line ~140
   await FirebaseService.acceptConnection(
     requestId: invitation['id'],
     employeeUid: user.uid,
     employeeName: widget.employeeName,  // ✅ የሰራተኛው ስም ይላካል
   );
   
   // Connection document ላይ ይጨመራል:
   AppSession.businessName = invitation['ownerBusinessName'];
   AppSession.employeeName = widget.employeeName;
   await AppSession.save();
   ```

3. **የሚታየበት ቦታዎች:**
   - ✅ `employee_main_screen.dart` - የላይኛው መጠሪያ (greeting)
   - ✅ `employee_more_page.dart` - Profile card
   - ✅ `employee_history_page.dart` - Transaction history
   - ✅ ሌሎች employee screens

### 🔄 Dummy Data → Real Data Transition

**የአሁኑ ሁኔታ (Current Status):**

#### ✅ **ተጠናቀቁ (Already Using Real Firestore Data):**
1. ✅ User Authentication (Firebase Auth)
2. ✅ Connection Requests (Firestore `connections` collection)
3. ✅ User Profile (Firestore `users` collection)
4. ✅ Business name synchronization
5. ✅ Employee name synchronization

#### ⏳ **አሁንም Dummy Data የሚጠቀሙ (Still Using Dummy Data):**
1. ⏳ **Payment Messages** - `today_payments_page.dart`, `employee_home_tab.dart`
   - Currently: `_dummyMessages` array
   - TODO: Firestore `payments` collection with real-time listener
   
2. ⏳ **Transaction History** - `employee_history_page.dart`, `owner_messages_page.dart`
   - Currently: `_dummyTransactions` array
   - TODO: Firestore `payments` collection queries

3. ⏳ **Employee List** - `manage_employees_page.dart`
   - Currently: Local `_employees` list
   - TODO: Firestore query where `ownerUid == currentUser.uid`

4. ⏳ **Statistics** - `today_payments_page.dart`, dashboard analytics
   - Currently: Calculated from dummy data
   - TODO: Firestore aggregation queries or Cloud Functions

### 📋 የሚቀጥለው ደረጃ (Next Steps)

#### **Priority 1: Payment Messages (Real-time)**
**ፋይሎች (Files):**
- `lib/owner_screens/today_payments_page.dart`
- `lib/employee_screens/employee_main_screen/employee_home_tab.dart`
- `lib/owner_screens/widgets/recent_messages_section.dart`

**የሚፈልገው (What's Needed):**
```dart
// Replace dummy data with:
StreamBuilder<List<Payment>>(
  stream: FirebaseService.listenToPayments(
    ownerUid: currentUser.uid,
    limit: 20,
  ),
  builder: (context, snapshot) {
    if (snapshot.hasData) {
      final payments = snapshot.data!;
      // Display real payment messages
    }
  },
)
```

#### **Priority 2: Employee List (Real-time)**
**ፋይሎች (Files):**
- `lib/owner_screens/manage_employees_page.dart`
- `lib/owner_screens/widgets/employees/employee_list_card.dart`

**የሚፈልገው (What's Needed):**
```dart
// Replace local list with:
StreamBuilder<List<Connection>>(
  stream: FirebaseService.listenToEmployeeConnections(
    ownerUid: currentUser.uid,
  ),
  builder: (context, snapshot) {
    if (snapshot.hasData) {
      final employees = snapshot.data!;
      // Display connected employees
    }
  },
)
```

#### **Priority 3: Transaction History**
**ፋይሎች (Files):**
- `lib/employee_screens/history/employee_history_page.dart`
- `lib/owner_screens/owner_messages_page.dart` (if exists)

**የሚፈልገው (What's Needed):**
- Query Firestore `payments` collection
- Filter by date ranges
- Sort by timestamp
- Show transaction details

### 🗂️ Firestore Collections Structure

```
users/
  {userId}/
    - role: "owner" | "employee"
    - fullName: "አበበ ከበደ"
    - phoneNumber: "+251911234567"
    - businessName: "አቢሲኒያ ሱቅ" (for owners)
    - createdAt: Timestamp
    
connections/
  {connectionId}/
    - ownerUid: "xyz123"
    - ownerName: "አበበ ከበደ"
    - ownerBusinessName: "አቢሲኒያ ሱቅ"
    - ownerPhoneNumber: "+251911234567"
    - employeePhoneNumber: "+251922345678"
    - employeeUid: "abc456" (when accepted)
    - employeeName: "ሙሉጌታ አለሙ" (when accepted)
    - status: "pending" | "accepted" | "rejected"
    - requestedAt: Timestamp
    - acceptedAt: Timestamp
    
payments/ (TODO - Phase 2.2)
  {paymentId}/
    - ownerUid: "xyz123"
    - employeeUid: "abc456"
    - amount: 450.50
    - customerName: "ሳራ ተስፋዬ"
    - bank: "ቴሌብር" | "CBE" | "Awash" | etc.
    - status: "pending" | "forwarded" | "failed"
    - note: "optional message"
    - createdAt: Timestamp
    - forwardedAt: Timestamp
```

## 🎉 **OPTION C - COMPLETE!**

### ✅ የተጠናቀቁ ነገሮች (What Was Done)

#### 1️⃣ **Owner Dashboard - Firebase Integration**
**ፋይል:** `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart`

**የተደረጉ ለውጦች:**
- ✅ Added `dart:async` import for StreamSubscription
- ✅ Added `_connectionSubscription` field for real-time listener
- ✅ **Uncommented Firebase code in `_sendRequest()`:**
  - Creates Firestore connection document
  - Validates business name before sending
  - Gets owner phone from Firebase or AppSession
  - Handles error cases: ALREADY_CONNECTED, PENDING_FROM_OTHER
  - Stores requestId and phoneNumber in employee map
- ✅ **Uncommented Firebase code in `_cancelRequest()`:**
  - Calls `FirebaseService.cancelConnectionRequest()`
  - Updates status back to 'input'
  - Shows error message if cancellation fails
- ✅ **NEW: `_startListeningToConnections()` method:**
  - Real-time Stream Listener for connection updates
  - Automatically updates employee status (pending → accepted)
  - **Auto-fills employee name when connection accepted!**
  - Updates UI in real-time without page refresh

#### 2️⃣ **Employee Section - Name Display**
**ፋይል:** `lib/owner_screens/owner_dashboard/owner_employee/employee_section.dart`

**የተደረጉ ለውጦች:**
- ✅ Added `employeeName` parameter to `_EmployeeStatusCard`
- ✅ Updated UI to show:
  - **When connected:** Employee name (bold, large) + phone (small, below)
  - **When pending:** Only phone number
- ✅ Auto-ellipsis for long names

### 🔄 የግንኙነት ፍሰት (Connection Flow - Complete)

#### **Step 1: Owner Sends Request**
```
Owner Dashboard → Enter phone → "ጥያቄ ላክ" button
   ↓
FirebaseService.createConnectionRequest()
   ↓
Firestore: connections/{requestId}
   - status: "pending"
   - employeePhoneNumber: "+251922345678"
   - ownerBusinessName: "አቢሲኒያ ሱቅ"
   ↓
UI: Status → "pending" (yellow)
```

#### **Step 2: Employee Receives & Accepts**
```
Employee Connection Page → Real-time listener
   ↓
Sees invitation → "አስተሳሰር" button
   ↓
FirebaseService.acceptConnection()
   ↓
Firestore Update:
   - status: "accepted"
   - employeeName: "ሙሉጌታ አለሙ" ✅
   - employeeUid: "abc456"
```

#### **Step 3: Owner Dashboard Auto-Update** ✅ NEW!
```
Owner Dashboard Stream Listener (running in background)
   ↓
Detects Firestore change: status = "accepted"
   ↓
setState() → Updates employee map:
   - status: "connected"
   - employeeName: "ሙሉጌታ አለሙ" ✅
   ↓
UI Updates AUTOMATICALLY:
   - Green "ተገናኝቷል" badge
   - Shows: "ሙሉጌታ አለሙ"
           "+251 92 234 5678" (small text)
```

### 🎯 የሰራተኛ ስም Auto-fill ትግበራ (Implementation)

**የመረጃ ፍሰት (Data Flow):**

1. **Employee Login:**
   ```dart
   profile_setup_screen.dart
   → AppSession.employeeName = "ሙሉጌታ አለሙ"
   → AppSession.save()
   ```

2. **Employee Accepts Connection:**
   ```dart
   employee_connection_page.dart
   → FirebaseService.acceptConnection(
        employeeName: widget.employeeName // ✅
     )
   → Firestore: connections/{id}
        employeeName: "ሙሉጌታ አለሙ" ✅
   ```

3. **Owner Dashboard Receives Update:**
   ```dart
   owner_dashboard_page.dart
   → _startListeningToConnections()
   → Stream<List<Connection>>
   → connection['employeeName'] ✅
   → setState(() {
        emp['employeeName'] = connection['employeeName'];
        emp['status'] = 'connected';
     })
   ```

4. **UI Displays Name:**
   ```dart
   employee_section.dart
   → _EmployeeStatusCard(
        employeeName: emp['employeeName'] // ✅
     )
   → if (isConnected && employeeName != null)
        Show: Name (bold) + Phone (small)
   ```

---

### የሚሰራ (What Works):
- ✅ Owner sends connection request (UI ready, Firestore code commented)
- ✅ Employee receives request real-time (Firebase stream working)
- ✅ Employee accepts/rejects connection (Firestore integration working)
- ✅ Employee name auto-filled from login
- ✅ Business name synced from owner

### የሚቀረው (What's Left):
- ⏳ Owner dashboard: Uncomment Firestore connection creation code
- ⏳ Payment messages: Replace dummy data with real Firestore stream
- ⏳ Employee list: Replace local array with Firestore query
- ⏳ Transaction history: Implement Firestore queries
- ⏳ Push notifications: FCM integration (Phase 3)

### የአሁኑ ችግር (Current Issue):
**"TODO" comments በብዙ ፋይሎች ውስጥ አሉ:**
- `owner_dashboard_page.dart` - Line 88: `// TODO: Firebase Firestore pairing request`
- `employee_home_tab.dart` - Using `_dummyTransactions`
- `today_payments_page.dart` - Using `_dummyMessages`

**የሚቀጥለው እርምጃ (Next Action):**
1. Uncomment Firebase code in owner_dashboard_page.dart
2. Test connection flow end-to-end
3. Replace dummy payment data with Firestore streams

---

**መጨረሻ የተዘመነበት (Last Updated):** January 2026
