# 🔥 Firebase Setup Instructions - የFirebase ማዋቀሪያ መመሪያዎች

## ✅ ቀድሞውኑ የተፈጠሩ Files:

የFirebase configuration files ሁሉ ተፈጥረዋል:
- ✅ `firebase.json` - Firebase project configuration
- ✅ `firestore.rules` - Firestore security rules
- ✅ `firestore.indexes.json` - Firestore indexes
- ✅ `storage.rules` - Firebase Storage security rules
- ✅ `.firebaserc` - Firebase project alias
- ✅ `lib/services/firebase_service.dart` - Firebase service class

---

## 📋 የመከተል ደረጃዎች:

### 1️⃣ Firebase Login ማድረግ

Terminal ውስጥ ይህን command አስኪስ:

```powershell
firebase login
```

- Browser ይከፈታል
- የGoogle account መምረጥ
- Firebase ፈቃድ መስጠት

---

### 2️⃣ Firebase Project መፍጠር

**Option A: በ Firebase Console (Recommended)**

1. ወደ https://console.firebase.google.com/ ግባ
2. **"Add project"** ወይም **"Create a project"** ጫን
3. Project name: **`paybirr`** (ወይም የምትፈልገውን ስም)
4. Google Analytics: Enable ማድረግ ትችላለህ (optional)
5. **"Create project"** ጫን

**Option B: በ CLI**

```powershell
firebase projects:create paybirr --display-name "PayBirr"
```

---

### 3️⃣ Firebase Services Enable ማድረግ

በ Firebase Console ውስጥ (https://console.firebase.google.com/):

#### A. Authentication Setup
1. ግራ sidebar ላይ **"Build"** → **"Authentication"** ጫን
2. **"Get started"** ጫን
3. **"Sign-in method"** tab ላይ ግባ
4. **"Phone"** መምረጥ
5. **"Enable"** ጫን እና Save

#### B. Firestore Database Setup
1. **"Build"** → **"Firestore Database"** ጫን
2. **"Create database"** ጫን
3. **"Start in production mode"** መምረጥ (ይኼው rules ፋይላችን በኋላ ይሰራል)
4. Location: **eur3 (Europe)** ወይም ቅርብ ያለ location መምረጥ
5. **"Enable"** ጫን

#### C. Storage Setup (Optional - for images)
1. **"Build"** → **"Storage"** ጫን
2. **"Get started"** ጫን
3. **"Start in production mode"** መምረጥ
4. Same location እንደ Firestore መምረጥ
5. **"Done"** ጫን

---

### 4️⃣ FlutterFire CLI Configuration

Terminal ውስጥ የፕሮጀክት folder ውስጥ ይህን command አስኪስ:

```powershell
flutterfire configure
```

የሚሰሩ እርምጃዎች:
1. **Project ይመርጣል**: `paybirr` መምረጥ
2. **Platforms ይመርጣል**: 
   - ✅ Android
   - ✅ iOS
   - ✅ Web (optional)
3. **Android package name**: `com.paybirr.app` (ወይም ያለው)
4. **iOS bundle ID**: `com.paybirr.app` (ወይም ያለው)

ይህ command በራስ ሰር ይሠራል:
- ✅ `lib/firebase_options.dart` ይፈጥራል
- ✅ `android/app/google-services.json` ይፈጥራል
- ✅ `ios/Runner/GoogleService-Info.plist` ይፈጥራል

---

### 5️⃣ Firebase Rules Deploy ማድረግ

Security rules ወደ Firebase upload ማድረግ:

```powershell
firebase deploy --only firestore:rules,storage:rules,firestore:indexes
```

---

### 6️⃣ Android Configuration (Optional but Recommended)

#### A. SHA-1 Key ማከል (for Phone Authentication)

**Debug SHA-1 Key ማውጣት:**

```powershell
cd android
./gradlew signingReport
```

**የሚታየው SHA-1 key copy አድርግ** እና:

1. Firebase Console → **Project Settings** (⚙️ icon)
2. **"Your apps"** section ስር **Android app** ጫን
3. **"Add fingerprint"** ጫን
4. SHA-1 key paste አድርግ

#### B. Update `android/build.gradle`

የ`dependencies` section ውስጥ:

```gradle
classpath 'com.google.gms:google-services:4.4.0'
```

#### C. Update `android/app/build.gradle`

በፋይሉ መጨረሻ:

```gradle
apply plugin: 'com.google.gms.google-services'
```

---

### 7️⃣ iOS Configuration (If targeting iOS)

1. Open `ios/Runner.xcworkspace` in Xcode
2. Add `GoogleService-Info.plist` to Runner target
3. Update iOS deployment target to 13.0 or higher

---

## 🎯 Testing Firebase Connection

የFirebase setup መኖሩን ለማረጋገጥ፤ app ማስኪስ:

```powershell
flutter run
```

**Expected Output:**
```
[_resolveHome] hasSavedUser=false → LoginPage (FLOW A)
```

---

## 🗂️ የFirestore Database Structure

የተፈጠረው database structure:

```
firestore
├── users/
│   └── {userId}
│       ├── fullName
│       ├── phoneNumber
│       ├── role (owner/employee)
│       ├── businessName
│       └── profileImageUrl
│
├── businesses/
│   └── {businessId}
│       ├── ownerId
│       ├── businessName
│       ├── businessType
│       ├── logoUrl
│       └── employees[]
│
├── employees/
│   └── {employeeDocId}
│       ├── businessOwnerId
│       ├── businessId
│       ├── employeeId
│       ├── employeeName
│       ├── employeePhone
│       └── status
│
├── transactions/
│   └── {transactionId}
│       ├── employeeId
│       ├── businessOwnerId
│       ├── amount
│       ├── paymentMethod
│       ├── status
│       └── timestamp
│
├── paymentSources/
│   └── {sourceId}
│       ├── businessOwnerId
│       ├── bankName
│       ├── accountNumber
│       └── isDefault
│
├── notifications/
│   └── {notificationId}
│       ├── userId
│       ├── title
│       ├── message
│       ├── isRead
│       └── timestamp
│
└── connectionRequests/
    └── {requestId}
        ├── employeeId
        ├── businessOwnerId
        ├── status
        └── createdAt
```

---

## 📱 የFirebase Service አጠቃቀም ምሳሌዎች

### 1. Authentication (OTP)

```dart
import 'package:paybirr/services/firebase_service.dart';

// Send OTP
await FirebaseService.sendOTP(
  phoneNumber: '+251912345678',
  onCodeSent: (verificationId) {
    // Save verificationId and navigate to OTP screen
  },
  onError: (error) {
    // Show error
  },
);

// Verify OTP
final userCredential = await FirebaseService.verifyOTP(
  verificationId: savedVerificationId,
  smsCode: '123456',
);
```

### 2. Create User Profile

```dart
await FirebaseService.createUserProfile(
  userId: FirebaseService.currentUserId!,
  fullName: 'አበበ ከበደ',
  phoneNumber: '+251912345678',
  role: 'owner',
  businessName: 'My Business',
);
```

### 3. Create Transaction

```dart
String? transactionId = await FirebaseService.createTransaction(
  employeeId: employeeUserId,
  businessOwnerId: ownerUserId,
  businessId: businessId,
  amount: 500.00,
  paymentMethod: 'CBE Birr',
  employeeName: 'ሰላም ተስፋዬ',
);
```

### 4. Listen to Transactions (Real-time)

```dart
StreamBuilder<QuerySnapshot>(
  stream: FirebaseService.getOwnerTransactions(ownerId),
  builder: (context, snapshot) {
    if (snapshot.hasData) {
      final transactions = snapshot.data!.docs;
      // Build UI
    }
    return CircularProgressIndicator();
  },
);
```

---

## 🔒 Security Rules

የተጻፉ security rules:
- ✅ Users can only read/write their own data
- ✅ Business owners can manage their businesses
- ✅ Employees can create transactions
- ✅ Only authorized users can read transactions
- ✅ Profile images and business logos are protected

---

## ❓ Common Issues

### Issue 1: "Firebase not initialized"
**Solution:** Run `flutterfire configure` again

### Issue 2: "Phone authentication failed"
**Solution:** Add SHA-1 key to Firebase Console

### Issue 3: "Permission denied" errors
**Solution:** Run `firebase deploy --only firestore:rules`

---

## 📚 ተጨማሪ Resources

- Firebase Console: https://console.firebase.google.com/
- FlutterFire Documentation: https://firebase.flutter.dev/
- Firebase Phone Auth: https://firebase.google.com/docs/auth/flutter/phone-auth

---

## ✅ Next Steps

የ Firebase setup ከተጠናቀቀ በኋላ:

1. ✅ Test phone authentication
2. ✅ Create test user profiles
3. ✅ Test transactions
4. ✅ Monitor Firebase Console for data

---

**💡 Tip:** Firebase Emulator Suite መጠቀም ትችላለህ for local testing:

```powershell
firebase emulators:start
```

---

የሚያስፈልግ ማንኛውም እርዳታ ካለ፤ ጠይቀኝ! 🚀
