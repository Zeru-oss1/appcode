# Task 1.4: NotificationListenerService - በአማርኛ ዝርዝር መግለጫ

**የተፈጠረበት ቀን:** 2026-08-23  
**ዓላማ:** የባለቤት Android ስልክ ላይ የሚመጡ የባንክ SMS notifications በራስ-ሰር ማንበብ እና parsing ማድረግ

---

## 🎯 ዋና ዓላማ (Main Purpose)

### **ችግሩ ምንድን ነው?**

አሁን:
- ባለቤት የባንክ SMS ያገኛል
- ግን PayBirr app እራሱ notification ማንበብ አይችልም
- ባለቤት በእጁ app ውስጥ መግባት ይኖርበታል

**የምንፈልገው:**
- Bank SMS ሲመጣ → PayBirr በራስ-ሰር ያነባል
- ኢንተርኔት ከሌለ → በስልኩ ላይ parse ያደርጋል
- ኢንተርኔት ሲኖር → ወደ Firestore ይልካል
- ሰራተኛ update ያገኛል

---

## 📱 እንዴት ይሰራል? (How It Works)

### **ደረጃ በደረጃ ሂደት:**

```
1️⃣ የባንክ SMS ወደ የባለቤት ስልክ ይመጣል
    ↓
2️⃣ Android NotificationListenerService ያነሳዋል
    ↓
3️⃣ የባንክ app package name ይፈትሻል (anti-spoofing)
    ↓
4️⃣ Notification text ወደ Flutter app ይላካል (MethodChannel)
    ↓
5️⃣ Flutter Parser ይሰራል (CBE ወይም Telebirr)
    ↓
6️⃣ ParsedPaymentNotification ይፈጠራል
    ↓
7️⃣ በስልኩ ላይ ይቀመጣል (SQLite - offline support)
    ↓
8️⃣ ለsync ወረፋ ላይ ይገባል
    ↓
9️⃣ ኢንተርኔት ከመጣ → ወደ Firestore ይላካል
    ↓
🔟 ሰራተኛ real-time update ያገኛል
```

---

## 🔧 የሚፈጠሩ ፋይሎች (Files to Create)

### **1. Kotlin (Android Native Code)**

**ፋይል:** `android/app/src/main/kotlin/com/paybirr/app/PaybirrNotificationListener.kt`

**የሚሰራው ስራ:**
- Android system notifications በሙሉ ያዳምጣል
- የባንክ apps ብቻ ይፈቅዳል (CBE, Telebirr)
- Fake apps የሚላኩትን notification ይከለክላል
- Notification text ወደ Flutter ያስተላልፋል

**Anti-Spoofing (የማጭበርበር መከላከያ):**
```kotlin
// ✅ እውነተኛ CBE notification
if (packageName == "com.cbe.mobile") {
    processNotification(title, text)
}

// ❌ የሐሰተኛ/አጭበርባሪ app notification
if (packageName == "com.fake.scam.bank") {
    ignore()  // አትቀበል
}
```

**Code Structure:**
```kotlin
class PaybirrNotificationListener : NotificationListenerService() {
    
    // Notification ሲመጣ
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val packageName = sbn.packageName
        
        // የባንክ app መሆኑን አረጋግጥ
        if (packageName in ALLOWED_PACKAGES) {
            val notification = sbn.notification
            val title = notification.extras.getString("android.title")
            val text = notification.extras.getString("android.text")
            val timestamp = sbn.postTime  // Android የሰጠው ጊዜ
            
            // ወደ Flutter ላክ
            sendToFlutter(packageName, title, text, timestamp)
        }
    }
    
    companion object {
        // የሚፈቀዱ apps ብቻ
        val ALLOWED_PACKAGES = listOf(
            "com.cbe.mobile",           // CBE Mobile Banking
            "com.ethiotelecom.telebirr"  // Telebirr
        )
    }
}
```

---

### **2. Flutter Service**

**ፋይል:** `lib/services/notification_listener_service.dart`

**የሚሰራው ስራ:**
- Notification ከ Kotlin ይቀበላል
- ትክክለኛውን parser ይመርጣል (CBE ወይም Telebirr)
- Parsing ያደርጋል
- ኊደ local database ያስቀምጣል (offline support)
- ኢንተርኔት ከመጣ ወደ Firestore ይልካል

**Code Structure:**
```dart
class NotificationListenerService {
  static const MethodChannel _channel = MethodChannel('paybirr/notifications');
  
  // Service ጀምር
  static Future<void> initialize() async {
    _channel.setMethodCallHandler(_handleNotification);
  }
  
  // Notification መጣ
  static Future<void> _handleNotification(MethodCall call) async {
    if (call.method == 'onNotificationReceived') {
      final String packageName = call.arguments['packageName'];
      final String text = call.arguments['text'];
      final int timestamp = call.arguments['timestamp'];
      
      // የትኛውን parser እንጠቀም?
      BankNotificationParser parser;
      if (packageName.contains('cbe')) {
        parser = CbeParser();
      } else if (packageName.contains('telebirr')) {
        parser = TelebirrParser();
      }
      
      // Parse አድርግ
      final notificationReceivedAt = 
          DateTime.fromMillisecondsSinceEpoch(timestamp);
      
      final result = parser.parse(
        text, 
        notificationReceivedAt: notificationReceivedAt
      );
      
      // በስልኩ ላይ አስቀምጥ (offline support)
      if (result.isSuccess) {
        await LocalDatabase.savePaymentEvent(result);
        
        // ለsync ወረፋ ላይ አስቀምጥ
        await SyncQueue.add(result);
        
        // ኢንተርኔት ካለ አሁኑኑ sync አድርግ
        if (await hasInternet()) {
          await SyncQueue.syncPending();
        }
      } else {
        // Parsing failed - log for debugging
        ErrorHandler.logError('Parsing failed: ${result.status}');
      }
    }
  }
}
```

---

### **3. Local Database (SQLite)**

**ፋይል:** `lib/services/local_database.dart`

**የሚሰራው ስራ:**
- Parsed events በስልኩ ላይ ያስቀምጣል
- "Pending sync" status ያመለክታል
- ኢንተርኔት ሲመጣ የሚመሰረዝኑ events ይመለከታል

**Tables:**
```sql
CREATE TABLE payment_events (
  id TEXT PRIMARY KEY,
  reference_id TEXT,
  reference_type TEXT,
  provider_id TEXT,
  amount_minor INTEGER,
  sender_name TEXT,
  receiver_account TEXT,
  source_event_time INTEGER,
  notification_received_at INTEGER,
  created_at INTEGER,
  sync_status TEXT,  -- 'pending', 'synced', 'failed'
  raw_data TEXT
);
```

**Methods:**
```dart
class LocalDatabase {
  // Event አስቀምጥ
  static Future<void> savePaymentEvent(
    ParsedPaymentNotification event
  ) async {
    await db.insert('payment_events', {
      'id': event.referenceId,
      'reference_type': event.referenceType.name,
      'amount_minor': event.amountMinor,
      'sender_name': event.senderName,
      'sync_status': 'pending',  // ለsync ይጠብቃል
      // ... other fields
    });
  }
  
  // የመሰረዝን የሚጠብቁ events አምጣ
  static Future<List<PaymentEvent>> getPendingSync() async {
    final results = await db.query(
      'payment_events',
      where: 'sync_status = ?',
      whereArgs: ['pending'],
    );
    return results.map((row) => PaymentEvent.fromMap(row)).toList();
  }
  
  // እንደ synced ምልክት አድርግ
  static Future<void> markSynced(String eventId) async {
    await db.update(
      'payment_events',
      {'sync_status': 'synced'},
      where: 'id = ?',
      whereArgs: [eventId],
    );
  }
}
```

---

### **4. Sync Queue**

**ፋይል:** `lib/services/sync_queue.dart`

**የሚሰራው ስራ:**
- Events ለFirebase sync ወረፋ ላይ ያስቀምጣል
- Retry with exponential backoff (1s, 2s, 4s, 8s...)
- የተሰረዝኑ events duplicate አይሆኑም (idempotency)

**Code:**
```dart
class SyncQueue {
  // Event ለSync ወረፋ ላይ አስቀምጥ
  static Future<void> add(ParsedPaymentNotification event) async {
    await LocalDatabase.savePaymentEvent(event);
    
    // ኢንተርኔት ካለ አሁኑኑ sync አድርግ
    if (await Connectivity().checkConnectivity() != ConnectivityResult.none) {
      await syncPending();
    }
  }
  
  // Pending events ወደ Firestore ላክ
  static Future<void> syncPending() async {
    final pending = await LocalDatabase.getPendingSync();
    
    for (final event in pending) {
      try {
        // ወደ Firestore ላክ
        await FirebaseService.createPaymentEvent(event);
        
        // እንደ synced ምልክት አድርግ
        await LocalDatabase.markSynced(event.id);
        
      } catch (e) {
        // Network failed - በኋላ እንደገና ይሞክራል
        print('Sync failed for ${event.id}: $e');
      }
    }
  }
}
```

---

### **5. Connectivity Monitoring**

**የሚሰራው ስራ:**
- የኢንተርኔት ሁኔታ ይከታተላል
- ኢንተርኔት ሲመጣ → በራስ-ሰር pending events ይመሰረዝናል

**Code:**
```dart
// የnetwork ለውጥ ሲኖር
Connectivity().onConnectivityChanged.listen((result) {
  if (result != ConnectivityResult.none) {
    // ኢንተርኔት ተገኘ - pending events ለመሰረዝን ሞክር
    SyncQueue.syncPending();
  }
});
```

---

### **6. AndroidManifest.xml Update**

**ፋይል:** `android/app/src/main/AndroidManifest.xml`

**የሚታከለው:**
```xml
<!-- NotificationListener permission -->
<uses-permission android:name="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"/>

<!-- Service registration -->
<application>
    <service
        android:name=".PaybirrNotificationListener"
        android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"
        android:exported="false">
        <intent-filter>
            <action android:name="android.service.notification.NotificationListenerService" />
        </intent-filter>
    </service>
</application>
```

---

## 🔐 ደህንነት (Security)

### **1. Anti-Spoofing (የማጭበርበር መከላከያ)**

**ችግር:**
- አጭበርባሪ app ሐሰተኛ notification ሊልክ ይችላል
- "ከCBE 1,000,000 ብር ተቀብለዋል" የሚል fake message

**መፍትሔ:**
```kotlin
// Package name verification
if (packageName != "com.cbe.mobile" && 
    packageName != "com.ethiotelecom.telebirr") {
    return  // Reject - የተፈቀደ app አይደለም
}
```

**የሚፈቀዱ apps ብቻ:**
- `com.cbe.mobile` → CBE Mobile Banking (ኦፊሴላ)
- `com.ethiotelecom.telebirr` → Telebirr (ኦፊሴላ)

---

### **2. Permission Handling**

**የሚያስፈልገው permission:**
```
Notification Access Permission
```

**User በእጁ የሚሰጥ:**
```
Settings → Apps → PayBirr → Notification Access → Enable
```

**በcode:**
```dart
// Permission ተሰጥቶ እንደሆነ ፈትሽ
Future<bool> hasNotificationPermission() async {
  // Check if permission granted
}

// User ወደ settings ይውሰድ
Future<void> requestNotificationPermission() async {
  // Open settings page
}
```

---

### **3. Privacy Protection**

**የሚከበቡ privacy rules:**
- ✅ Notification በስልኩ ላይ parse ይደረጋል (local)
- ✅ Raw notification text ወደ Firestore አይሄድም
- ✅ Parsed data ብቻ ይላካል
- ❌ የባለቤት balance ለሰራተኛ አይሰራም
- ❌ Full account number ለሰራተኛ አይላክም

---

## 🧪 Testing Strategy

### **1. Test Mode (Development)**

**Manual trigger:**
```dart
// Simulate notification በእጅ
await NotificationListenerService.testNotification(
  packageName: 'com.cbe.mobile',
  text: 'You have received ETB 150.00...',
);
```

---

### **2. Anti-Spoofing Test**

**Test case:**
```dart
// Fake app notification - መከለክል አለበት
await NotificationListenerService.testNotification(
  packageName: 'com.fake.bank.scam',
  text: 'You received 1,000,000 ETB...',
);

// Expected: ይከለክላል (ignored)
```

---

### **3. Offline Test**

**Scenario:**
```
1. ኢንተርኔት አጥፋ
2. Fake bank SMS ላክ
3. Parser መስራት አለበት
4. በSQLite መቀመጥ አለበት
5. ኢንተርኔት አብራ
6. Automatic sync መሆን አለበት
```

---

### **4. Duplicate Test**

**Scenario:**
```
1. Same notification ሁለት ጊዜ ላክ
2. አንድ PaymentEvent ብቻ መፈጠር አለበት (idempotency)
```

---

## 📊 Data Flow በዝርዝር

### **Offline Scenario:**

```
┌─────────────────────────────────────┐
│ የባለቤት ስልክ (ኢንተርኔት የለውም)        │
│                                      │
│  1. የባንክ SMS መጣ                    │
│     ↓                                │
│  2. Android ያነሳዋል                  │
│     ↓                                │
│  3. Package name ፈተሽ (CBE?)        │
│     ↓                                │
│  4. ወደ Flutter ላክ                  │
│     ↓                                │
│  5. Parser ሰራ (ኢንተርኔት አያስፈልግም)  │
│     ↓                                │
│  6. SQLite ላይ አስቀምጥ ✅             │
│     ↓                                │
│  7. sync_status = 'pending'         │
│     ↓                                │
│  8. [ኢንተርኔት ጠብቅ...]              │
└─────────────────────────────────────┘
```

### **Online Scenario:**

```
┌─────────────────────────────────────┐
│  9. ኢንተርኔት ተገኘ                    │
│     ↓                                │
│ 10. Connectivity listener ይሰራ      │
│     ↓                                │
│ 11. SyncQueue.syncPending()         │
│     ↓                                │
│ 12. Pending events ከSQLite አምጣ     │
│     ↓                                │
│ 13. ወደ Firestore ላክ ✅              │
│     ↓                                │
│ 14. sync_status = 'synced'          │
└─────────────────────────────────────┘
         ↓
┌─────────────────────────────────────┐
│ FIRESTORE (Cloud)                   │
│  paymentEvents/{eventId}            │
└─────────────────────────────────────┘
         ↓
┌─────────────────────────────────────┐
│ የሰራተኛ ስልክ                         │
│  Real-time listener                 │
│  Update ይቀበላል ✅                    │
└─────────────────────────────────────┘
```

---

## ⚠️ Error Handling

### **1. Parsing Failed**
```dart
if (result.status == ParseStatus.parsingFailed) {
  ErrorHandler.logError('Could not parse notification');
  // PaymentEvent አትፍጠር
}
```

### **2. Network Failed**
```dart
try {
  await FirebaseService.createPaymentEvent(event);
} catch (e) {
  // በኋላ እንደገና ይሞክራል (retry queue ውስጥ ይቀራል)
  print('Network error: $e');
}
```

### **3. Duplicate Detection**
```dart
// Strong reference → same doc ID → idempotent
if (referenceType == ReferenceType.strong) {
  await firestore.doc(referenceId).set(data);  // Overwrites safely
}
```

---

## 🎯 የስኬት መስፈርቶች (Success Criteria)

### **Task 1.4 ተጠናቀቀ እንደሆነ:**

✅ **Android NotificationListener ተሰርቷል**
✅ **Package name verification ይሰራል** (anti-spoofing)
✅ **ወደ Flutter parser ያስተላልፋል**
✅ **በSQLite ያስቀምጣል** (offline support)
✅ **Sync queue ይሰራል**
✅ **ኢንተርኔት ሲመጣ automatic sync ያደርጋል**
✅ **Duplicate notifications መከላከል ይቻላል**
✅ **Tests ይሄዳሉ**

---

## 📋 የመጨረሻ Checklist

- [ ] Kotlin NotificationListener ፈጠር
- [ ] Flutter NotificationListenerService ፈጠር
- [ ] LocalDatabase (SQLite) ፈጠር
- [ ] SyncQueue service ፈጠር
- [ ] Connectivity monitoring ፈጠር
- [ ] AndroidManifest.xml አዘምን
- [ ] Permission handling ጨምር
- [ ] Anti-spoofing verification test
- [ ] Offline scenario test
- [ ] Duplicate detection test
- [ ] Integration test with parser
- [ ] Error handling test
- [ ] Documentation አዘምን

---

**የመጨረሻ ውጤት:**
- ባለቤት SMS ሲቀበል → PayBirr በራስ-ሰር ያነባል
- ኢንተርኔት ከሌለ → በስልኩ ላይ ይቀመጣል
- ኢንተርኔት ሲመጣ → በራስ-ሰር ወደ Firestore ይመሰረዝናል
- ሰራተኛ update ያገኛል
- ምንም ክፍያ አይጠፋም! 🎉
