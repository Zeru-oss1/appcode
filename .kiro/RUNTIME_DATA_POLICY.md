# PayBirr — RUNTIME & DATA POLICY

**ተዘጋጀበት ቀን:** 2026-10-04
**ሁኔታ:** ACTIVE — የ runtime · storage · sync · online/offline · identity · clear-data · recovery · retention **ብቸኛው** ስልጣን
**የተፈቀደበት:** ባለቤቱ (2026-10-04) — ህግ 15 (`.kiro/` ስር አዲስ `.md` አይፈጠር) **አንድ ጊዜ** ብቻ ተነስቷል
**ምንጭ:** [`MASTER_GUIDE.md`](MASTER_GUIDE.md) · [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) · [`PAYBIRR_RULES.md`](PAYBIRR_RULES.md) · [`documentation/future_reference/ONLINE_GATED_ARCHITECTURE.md`](documentation/future_reference/ONLINE_GATED_ARCHITECTURE.md) + የ 2026-10-03 runtime/storage audit

---

## 0. ይህ ሰነድ ምንድነው

### 0.1 ለምን ተሰራ

ከዚህ በፊት "አፑ offline ምን ይሰራል?" · "ሲወጡ ምን ይጠፋል?" · "ያልተላከ ክፍያ የት ነው?" የሚሉት መልሶች **በአራት የተለያየ ሰነድ** ተበትነው ነበር፣ እና ሁሉም አንድ አይነት አይሉም። ይህ ሰነድ ያንን ይዘጋል።

### 0.2 🔴 POLICY vs CURRENT GAP — ሁለቱን አትቀላቅል

ይህ ሰነድ **ሁለት የተለያዩ ነገር** ይይዛል። ለያቸው፦

| ምልክት | ትርጉም | ለ AI ማለት |
|---|---|---|
| 📜 **POLICY** | **መሆን ያለበት።** የተወሰነ የምርት ህግ ነው | ኮድ ስትጽፍ **ይህን** ተከተል |
| 🔴 **GAP** | **አሁን ኮዱ የሚያደርገው** — ግን **ስህተት ነው** | 🚫 **አትቅዳው።** አዲስ ኮድ ላይ አትድገመው። ያልተፈቀደ ጥገና አትጀምር |

> 🚫 **የአሁኑ የኮድ ባህሪ በራሱ POLICY አይሆንም።** bug መኖሩ ህግ አያደርገውም። §10 ላይ ያሉት GAP-ዎች የሚስተካከሉት **በራሳቸው የተፈቀደ task** ነው።

### 0.3 ስልጣን (Authority)

| ደረጃ | ምንጭ | ለምን |
|---|---|---|
| — | **የ codebase እራሱ** | **ማስረጃ ብቻ።** "አሁን ምን ይሆናል" ይነግራል፣ "ምን *መሆን አለበት*" አይነግራም። ሲጋጩ ኮዱን እመን **ግጭቱን እንደ GAP መዝግብ** |
| **1** | [`MASTER_GUIDE.md`](MASTER_GUIDE.md) | የምርት ውሳኔ ስልጣን |
| **2** | **ይህ ሰነድ** (`RUNTIME_DATA_POLICY.md`) | runtime · storage · sync · online/offline · identity lifecycle · clear-data · uninstall · recovery · retention |
| **3** | [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) | entitlement ባህሪ |
| **4** | [`PAYBIRR_RULES.md`](PAYBIRR_RULES.md) | ህጎች (MASTER_GUIDE §6.2 ስህተቶች ተስተካክለው) |
| **5** | ሌሎች ሁሉ | ታሪካዊ ማስረጃ ብቻ |

> 📍 **[`PROGRESS.md`](PROGRESS.md) የ"አሁን የት ደረስን" ብቸኛው ስልጣን ነው።** ይህ ሰነድ ሁኔታ (status) አይመዘግብም — ህግ ብቻ ይመዘግባል።

### 0.4 እንዴት ይጠቀሳል

እያንዳንዱ ህግ ቋሚ መለያ አለው፦ **`RDP-n`**። በ code review · commit message · ሌላ ሰነድ ላይ በዚያ ጥቀሰው።
ምሳሌ፦ "logout `stop()` መጥራት አለበት — RDP-22"።

---

## 1. ብቸኛው ተቀባይነት ያለው አርክቴክቸር

### 1.1 📜 የሚሰራው መንገድ (AUTHORITATIVE)

```
የባንክ SMS → የስልኩ መልዕክት አፕ notification
     ↓
[Kotlin] PaybirrNotificationListenerService
     ↓  package → የላኪ ስም → Firebase auth → businessId   (ሁሉም ማለፍ አለባቸው)
[Kotlin] NativePaymentParser
     ↓
[Kotlin] NativePaymentDatabase — paybirr_native.db       ← 📜 ብቸኛው offline queue
     ↓
[Kotlin] FirestoreSyncManager (ወዲያውኑ) / FirestoreSyncWorker (ድጋሚ)
     ↓
Firestore: businesses/{businessId}/paymentEvents/{referenceId}
     ↓  scoped listener
[Dart] UI (ባለቤት አሁን · ሰራተኛ ወደፊት)
```

| # | 📜 POLICY |
|---|---|
| **RDP-1** | **Kotlin SQLite (`paybirr_native.db`) ብቸኛው ስልጣን ያለው offline payment queue ነው።** ሌላ ሁለተኛ queue አይፈጠርም |
| **RDP-2** | ሙሉ background capture + sync **Kotlin** ውስጥ ነው። Dart **passive UI** ነው። Dart `Timer.periodic` polling የተከለከለ ነው (Flutter engine background ላይ ይሞታል) |
| **RDP-3** | V1 የ ክፍያ ማጋራት transport **Firestore realtime** ነው። **FCM የ V1 ስልጣን ያለው transport አይደለም** (→ V2) |
| **RDP-4** | Cloud Functions በ V1 የለም (Spark plan ላይ ይቆያል) |

### 1.2 📜 የተተወው መንገድ (DEPRECATED — NON-AUTHORITATIVE)

የሚከተለው የ Dart pipeline **ምንም አያስኬድም**። Kotlin ለእሱ ባዶ ዝርዝር ይሰጣል ([`MainActivity.kt:240-244`](../android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt#L240-L244))።

| ፋይል | ሁኔታ |
|---|---|
| `lib/services/local_database.dart` | ❌ deprecated — ሁለተኛ SQLite። **በፍጹም አይሞላም** |
| `lib/services/sync_queue_service.dart` | ❌ deprecated — `.../payment_events/` (snake_case) የተሳሳተ path ይጽፋል |
| `lib/services/notification_listener_service.dart` | ❌ deprecated — `processQueue()` ሁሌም ባዶ ያገኛል |
| `lib/services/background_notification_handler.dart` | ❌ deprecated — ባዶ queue ያነባል |
| `lib/services/orphan_event_checker.dart` | ❌ deprecated — `start()` **በፍጹም አይጠራም** |

| # | 📜 POLICY |
|---|---|
| **RDP-5** | ከላይ ያሉት **ስልጣን የላቸውም**። አዲስ ኮድ ለእነሱ አይጻፍም፣ ባህሪያቸው እንደ ምሳሌ አይወሰድም |
| **RDP-6** | 🚫 **በዚህ task አይሰረዙም።** መሰረዝ የባለቤቱን ፈቃድ ይፈልጋል (ህግ 4) → §11 Q-D1 |
| **RDP-7** | ሰነድ ከእነዚህ ባህሪ ሲጠቅስ — **ጊዜው አልፎበታል**። ይህ ሰነድ ይቀድማል |

---

## 2. Online / Offline ቃል ኪዳን

### 2.1 📜 Internet የሚፈልግ (ONLINE-GATED)

| # | 📜 POLICY |
|---|---|
| **RDP-8** | **Authentication** (OTP / Firebase Phone Auth) — internet ግዴታ |
| **RDP-9** | **ንግድ መፍጠር** — server ማረጋገጫ ይጠበቃል (`!isFromCache`)። ከዚያ **በኋላ ብቻ** local ይቀመጣል እና native capture ይነቃል። offline ከሆነ **ምንም local state አይጻፍም** |
| **RDP-10** | **ንግድ መልሶ ማግኘት (recovery)** — local ባዶ ከሆነ `where('ownerId' == uid).limit(1)` ይጠየቃል። offline ከሆነ → `NETWORK_REQUIRED_FOR_RECOVERY` → ተጠቃሚው **ይታገዳል**። 🚫 ጊዜያዊ local ID **በፍጹም አይፈጠርም** |
| **RDP-11** | **የተረጋገጠ የንግድ ማንነት (confirmed businessId)** — ከ server ያልተረጋገጠ businessId ጋር **ምንም ክፍያ አይያዝም** |
| **RDP-12** | **ሰራተኛ የክፍያ ማጋራት (V1) — internet ግዴታ።** Firestore listener ነው። offline የሰራተኛ ማጋራት በ V1 **የለም** |
| **RDP-13** | ግብዣ / ግንኙነት (owner ↔ employee pairing) — internet ግዴታ |

### 2.2 📜 ያለ internet የሚሰራ (OFFLINE-CAPABLE)

| # | 📜 POLICY |
|---|---|
| **RDP-14** | **የባለቤት ክፍያ መያዝ (capture)** offline ይሰራል — ግን **ሶስቱም** ሲሟሉ ብቻ፦ ① ትክክለኛ የተረጋገጠ owner auth አለ · ② የተረጋገጠ `businessId` አለ · ③ native capture ለዚያ ንግድ **ተፈቅዷል** |
| **RDP-15** | ከሶስቱ አንዱ ከጠፋ → **fail closed**። SMS አይቀመጥም (Rule 2)። ይህ ሆን ተብሎ ነው፦ ያልተረጋገጠ ንግድ ክፍያ መያዝ የለበትም |
| **RDP-16** | ክፍያ **ሁሌም local SQLite ይጻፍ፣ ከዚያ sync ይሞከር** — በዚህ ቅደም ተከተል። parse ከተሳካ በኋላ ክፍያ **በፍጹም ጸጥ ብሎ አይጣል** (Rule 6) |
| **RDP-17** | **የባለቤት Home + Messages** ከ local SQLite ይነበባሉ → offline ይሰራሉ · Firestore ወጪ **0** |
| **RDP-18** | **Startup** — local cache ሙሉ ከሆነ (authUid + fullName + role) **0 Firestore read** ይጀምራል። cache ባዶ ሆኖ Firestore ካልተደረሰ → offline gate |

### 2.3 📜 ባለቤት (Owner) — ሁኔታ በሁኔታ

| ሁኔታ | 📜 መሆን ያለበት |
|---|---|
| አፑ ተከፍቶ + network | SMS → SQLite → ወዲያውኑ Firestore |
| አፑ ተከፍቶ + network የለም | SMS → SQLite (`pending`) → ሲመለስ ይላክ። **ክፍያ አይጠፋም** |
| አፑ background | capture ይቀጥላል (Kotlin ከ Flutter ነጻ ነው) |
| አፑ ተገድሏል (killed) | capture ይቀጥላል። listener system-bound service ነው |
| ስልኩ ተዘግቶ ተከፍቷል | WorkManager የተመዘገበውን ስራ ይመልሳል |
| auth ወይም businessId የለም | SMS **ይጣላል** (RDP-15) |
| የድምር/ታሪክ ገጽ | ከ local — offline ይሰራል |
| ፕሪሚየም ሁኔታ ማየት | ከ Firestore (cache ይፈቀዳል) — ካልተነበበ **Free** (RDP-45) |

### 2.4 📜 ሰራተኛ (Employee) — ሁኔታ በሁኔታ

| ሁኔታ | 📜 መሆን ያለበት |
|---|---|
| SMS ማንበብ | ❌ **በፍጹም።** `READ_SMS` አይጠየቅም · notification listener አይነካም |
| `PaymentEvent` መፍጠር | ❌ **በፍጹም** (Rule 22 · RDP-48) |
| የተጋሩ ክፍያዎች ማየት | internet ግዴታ (RDP-12) |
| offline | የተጋራ ክፍያ **አያይም**። የመጨረሻ የታየው Firestore cache ሊታይ ይችላል — "offline" ተብሎ በግልጽ ይታወቅ |
| ግብዣ መቀበል | internet ግዴታ |

> ⚠️ **ማስታወሻ (ሁኔታ፣ ህግ አይደለም)፦** የሰራተኛ የክፍያ ፍሰት (Task 4/6/7/8) **ገና አልተሰራም**። የአሁኑ ቦታ [`PROGRESS.md`](PROGRESS.md) ላይ ነው። ከላይ ያለው የ**ሲሰራ** ህግ ነው።

---

## 3. ውሂብ የት ይቀመጣል (Storage Inventory)

### 3.1 📜 የተፈቀዱ የ storage ቦታዎች — ሙሉ ዝርዝር

| ውሂብ | የት | ባለቤት | ሰራተኛ |
|---|---|---|---|
| **session cache** (ስም · ስልክ · authUid · role · businessName · businessId) | SharedPreferences — **ያልተመሰጠረ** | ✅ የራሱ | ✅ የራሱ |
| **PIN** | `flutter_secure_storage` (hardware keystore) | — | — |
| **PIN verifier** | Firestore `user_security/{uid}` — PBKDF2-HMAC-SHA256 | ራሱ ብቻ | ራሱ ብቻ |
| **native businessId** | EncryptedSharedPreferences (`paybirr_encrypted_prefs`) | — | — |
| **ክፍያ (local)** | **Kotlin `paybirr_native.db` → `payment_events`** | ✅ ከ local | ❌ |
| **dedup መዝገብ** | `processed_transactions` + in-memory LruCache | — | — |
| **sync queue** | **ራሱ `payment_events` ነው** — `sync_status` አምድ queue-ው ነው። የተለየ ጠረጴዛ አይፈጠርም | ✅ "በመጠበቅ" | ❌ |
| **parse ውድቀት** | ተመሳሳይ ጠረጴዛ · `sync_status='dead_letter'` + `dead_reason` | 🟡 ከገቢ ድምር ውጭ | ❌ |
| **ገደብ ያለፈ (local-only)** | ተመሳሳይ ጠረጴዛ · **የተለየ ሁኔታ** (RDP-41) | ✅ | ❌ |
| **ጥሬ SMS** | 🔴 **memory ብቻ።** ለ fallback ID SHA-256 ይሆናል — **በፍጹም አይቀመጥም፣ አይላክም** | ❌ | ❌ |
| **ክፍያ (server)** | Firestore `businesses/{businessId}/paymentEvents/{referenceId}` | ✅ | ✅ *ሲሰራ* (§9) |
| **ንግድ** | Firestore `businesses/{businessId}` | ✅ የራሱ | ❌ |
| **entitlements** | Firestore `businesses/{businessId}` — `subscriptionTier` + `premiumExpiresAt` | ✅ | ❌ |
| **የዕለት counter** | Firestore `businesses/{businessId}` — `todayEventCount` + `lastSyncTimestamp` (**server-managed**) | — | — |
| **ሰራተኞች / ግብዣ** | Firestore (D3፦ `employees` subcollection — **ገና አልተሰራም**) | ✅ | ✅ የራሱ |
| **allowedBanks** | ከ entitlements **ይሰላል**። memory ውስጥ ይያዛል፣ **ራሱን የቻለ ምንጭ አይሆንም** | — | — |
| **Firebase local cache** | Firestore SDK ራሱ የሚያስተዳድረው | — | — |

### 3.2 🔴 መሳሪያውን በፍጹም የማይለቅ

| # | 📜 POLICY |
|---|---|
| **RDP-19** | **ጥሬ notification / SMS ጽሁፍ (`localRawPayload`) መሳሪያውን በፍጹም አይለቅም።** Firestore · log · crash report · analytics — **በየትም** አይገባ። ⚖️ Play Store `NotificationListenerService` ፖሊሲ፦ ጥሬ notification ወደ server ከሄደ **አፑ ይታገዳል** — የ launch blocker ነው |
| **RDP-20** | የባለቤቱ **balance** · ሙሉ **account number** · ጥሬ payload — ወደ ሰራተኛ **በፍጹም** አይሄዱም |
| **RDP-21** | production log ውስጥ የክፍያ መጠን · የላኪ ስም · ሙሉ businessId / authUid **አይጻፉ**። log ሲያስፈልግ `runtimeType` / error class ብቻ |

### 3.3 📜 የተፈቀዱ Firestore paths — ብቸኛው ዝርዝር

**✅ የተፈቀዱ**

```
users/{uid}
user_security/{uid}
businesses/{businessId}
businesses/{businessId}/paymentEvents/{referenceId}     ← ክፍያ (camelCase)
connections/{connectionId}                               ← owner ↔ employee pairing
appVersions/{doc} · appContent/{doc}                     ← read-only
```

**🚫 የተከለከሉ (አዲስ ኮድ አይጠቀማቸው)**

| path | ለምን የተከለከለ |
|---|---|
| `payment_events/` (top-level) | Rule 18 isolation ይጥሳል |
| `businesses/{id}/payment_events/` | snake_case — የተሳሳተ። `paymentEvents` ነው ትክክለኛው |
| `users/{uid}/payments/` | **ሶስተኛ** የክፍያ path። rules ይከለክሉታል |
| `payments/` (top-level) | legacy። ኮድ አይጠቀመውም |
| `owners/{uid}` | D6 "ይወገድ" ☑ — አዲስ ኮድ አይጽፈው |

| # | 📜 POLICY |
|---|---|
| **RDP-22** | ክፍያ የሚጻፈው **`businesses/{businessId}/paymentEvents/{referenceId}`** ላይ **ብቻ** ነው። doc ID = `referenceId` (Rule 19 idempotency) |
| **RDP-23** | `firestore.rules` path እና የኮዱ path **ሁሌም ተመሳሳይ** ይሁኑ። catch-all `allow read, write: if false` ማለት የተሳሳተ path = **ጸጥ ያለ 403** ማለት ነው |
| **RDP-24** | አዲስ የክፍያ path **አይፈጠርም**። ያለው አንድ ነው |

---

## 4. ማንነት (Identity) Lifecycle

### 4.1 📜 ግዴታ ሠንጠረዥ — ክስተት × ቦታ

| ክስተት | Firebase Auth | native businessId | native SQLite | session prefs | PIN | Firestore listener | in-memory business |
|---|---|---|---|---|---|---|---|
| **መግባት (login)** | ይፈጠር | ከ server በኋላ ይቀመጥ | — | ይሞላ | — | ይጀመር | ይቀመጥ |
| **መውጣት (logout)** | 🔴 **signOut** | 🔴 **ይጠረግ** | ✅ **ይቀመጥ** (RDP-27) | role/business ይጠረግ · phone ይቀር | ይቀር | 🔴 **ይቆም** | 🔴 **ይጠረግ** |
| **role መቀየር** | ይቀር | 🔴 **ይጠረግ** | ✅ ይቀመጥ | role/business ይጠረግ | ይቀር | 🔴 ይቆም | 🔴 ይጠረግ |
| **ንግድ መቀየር** | ይቀር | 🔴 **አዲሱ ይተካ** | ✅ ይቀመጥ (አሮጌው **አይዘዋወር**) | ይተካ | ይቀር | 🔴 ይቆም → አዲስ | 🔴 ይተካ |
| **መለያ መቀየር (switch account)** | signOut | ይጠረግ | ✅ ይቀመጥ | ሁሉም ይጠረግ | **ይጠረግ** | ይቆም | ይጠረግ |
| **መለያ መሰረዝ** | §11 Q-D4 | ይጠረግ | §11 Q-D4 | ሁሉም ይጠረግ | ይጠረግ | ይቆም | ይጠረግ |

### 4.2 📜 መውጣት (Logout)

| # | 📜 POLICY |
|---|---|
| **RDP-25** | መውጣት **የግድ** ይህን ሁሉ ያድርግ፦ ① `FirebaseAuth.signOut()` · ② capture/sync ፈቃድ ማቆም · ③ native businessId ማጥራት · ④ ሁሉንም ንቁ Firestore listener ማቆም · ⑤ in-memory የአሁኑ ንግድ ማጥራት · ⑥ ከአሮጌው ንግድ የሚመጣ callback · read · write **ሁሉንም መከልከል** |
| **RDP-26** | ከወጡ በኋላ **ምንም ክፍያ አይያዝም፣ ምንም አይላክም።** "ወጥቻለሁ" እና "አፑ አሁንም ያነባል" በአንድ ጊዜ መሆን **አይችሉም** |
| **RDP-27** | 🔴 **ያልተላኩ (`pending` / `processing`) የ SQLite ክፍያ መዝገቦች በ logout አይሰረዙም።** የባለቤቱ ገንዘብ ነው። ደህንነቱ የተጠበቀ · tenant-isolated recovery ህግ እስኪተገበር **ይቀመጣሉ** (→ §11 Q-D2) |
| **RDP-28** | መውጣት = "ከ session እወጣለሁ" ነው፣ "ስልኩን ለሌላ ሰው ልስጥ" አይደለም። ስለዚህ `phoneNumber` + PIN ይቀራሉ → ዳግም `PinLoginScreen` (FLOW B) |

### 4.3 📜 role መቀየር / ንግድ መቀየር

| # | 📜 POLICY |
|---|---|
| **RDP-29** | role ሲቀየር ወይም ንግድ ሲቀየር **ወዲያውኑ**፦ ① የአሮጌው ንግድ capture + sync ፈቃድ ይቋረጥ · ② የአሮጌው listener ይቆም · ③ የአሮጌው UI state ይጠረግ · ④ **የዘገዩ callback-ዎች ይውደቁ** (generation guard) · ⑤ የአሮጌው ንግድ queued ክፍያ **በፍጹም ወደ አዲሱ ንግድ አይዘዋወር** |
| **RDP-30** | 🔴 **የታጠበ businessId ያለ ባለቤት ፍተሻ አይታመን።** local ያለው businessId ከ**አሁኑ** auth uid ጋር የተገናኘ መሆኑ መረጋገጥ አለበት። አለበለዚያ ተጠቃሚ B የ A ንግድ ይወርሳል |
| **RDP-31** | የክፍያ መዝገብ **በ `(businessId, authUid)` ድርብ key** ይያዝ። አንዱ ከተቀየረ ረድፉ **የአሮጌው** ሆኖ ይቀራል — አይዘዋወርም፣ አይጠፋም |

---

## 5. Clear cache / Clear data / Uninstall / Recovery

### 5.1 📜 ምን ይጠፋል · ምን ይቀራል · ምን ይመለሳል

| ክስተት | local ይጠፋል | Firestore ይቀራል | ዳግም ሲገቡ ይመለሳል | **ለዘለዓለም ይጠፋል** |
|---|---|---|---|---|
| **Android clear cache** | Firestore SDK cache ብቻ | ሁሉም | ሁሉም (ዳግም ይነበባል) | **ምንም** |
| **Android clear storage/data** | **ሁሉም**፦ prefs · PIN · EncryptedPrefs · SQLite · Auth token | የተላኩ `paymentEvents` · `businesses` · `users` · `connections` · `user_security` | businessId (query) · የተላኩ ክፍያዎች · ፕሮፋይል · ፕሪሚየም ሁኔታ | 🔴 **ያልተላኩ ክፍያዎች** (`pending` · `processing` · `failed` · `local_only_over_limit` · `dead_letter`) |
| **Uninstall + reinstall** | እንደ clear data | እንደ clear data | እንደ clear data | 🔴 እንደ clear data |
| **መለያ መሰረዝ** | §11 Q-D4 ይወስናል | §11 Q-D4 ይወስናል | — | — |

| # | 📜 POLICY |
|---|---|
| **RDP-32** | **clear data / uninstall ያልተላኩ ክፍያዎችን ለዘለዓለም ያጠፋል።** ይህ የማይቀር ነው — local-only ውሂብ backup የለውም። ስለዚህ **ቶሎ መላክ** ቅድሚያ ነው፦ ረድፍ ለረጅም ጊዜ `pending` ላይ መቀመጥ = አደጋ |
| **RDP-33** | ተጠቃሚው **ባልተላኩ ክፍያዎች ቁጥር ማየት አለበት**። "3 በመጠበቅ ላይ" ማወቅ አለበት — ጸጥ ያለ ኪሳራ አይኖር |
| **RDP-34** | **Recovery ሊመለስ የሚችለው ከ Firestore ያለውን ብቻ ነው።** ዳግም ሲገቡ፦ ① EncryptedPrefs → ② `where('ownerId' == uid).limit(1)` → ③ offline ከሆነ `NETWORK_REQUIRED_FOR_RECOVERY` |
| **RDP-35** | ዳግም ከተጫነ በኋላ **የተባዙ ክፍያዎች አይፈጠሩም** — doc ID = `referenceId` ስለሆነ ተመሳሳይ ክፍያ ተመሳሳይ doc ይሆናል (Rule 19) |

---

## 6. Sync State Machine

### 6.1 📜 ሁኔታዎች እና ትርጉማቸው

| ሁኔታ | ትርጉም | ይላካል? | ባለቤት ያያል | **ሊሰረዝ ይችላል?** |
|---|---|---|---|---|
| `pending` | ገና አልተላከም — ይጠበቃል | ✅ አዎ | ✅ "በመጠበቅ" | 🔴 **በፍጹም** |
| `processing` | worker **ተውሶታል (lease)** — አሁን እየተላከ | ✅ አዎ | ✅ "በመጠበቅ" | 🔴 **በፍጹም** |
| `synced` | Firestore ላይ ደርሷል | ተጠናቋል | ✅ "ተልኳል" | §7 — **ውሳኔ ይጠብቃል** |
| `failed` | ብዙ ጊዜ ወድቋል — **የሰው እይታ ይፈልጋል** | ❌ አይደለም | ✅ "አልተላከም" | 🔴 **በፍጹም** (ያልተላከ ነው) |
| `dead_letter` | parse ፈጽሞ አልተቻለም (ገንዘብ አይቆጠርም) | ❌ አይደለም | 🟡 ከገቢ ድምር ውጭ | §7 — ውሳኔ ይጠብቃል |
| `local_only_over_limit` | 📜 **የታቀደ** — የዕለት የማጋራት ገደብ አልፏል (§8.3) | ❌ **በፍጹም** | ✅ "አልተጋራም" | §7 — ውሳኔ ይጠብቃል |
| `dismissed` | 📜 **የታቀደ** — ባለቤቱ "ሰርዝ" ብሎታል (D27 · ሥራ B) | ❌ **በፍጹም** | 🟡 "ተሰርዟል" | §7 — ውሳኔ ይጠብቃል |

> 📜 **RDP-35a፦** `local_only_over_limit` እና `dismissed` **የታቀዱ** ሁኔታዎች ናቸው — ገና አልተተገበሩም (§10 G11 · G22)። ሲተገበሩ፦ ሁለቱም **ወደ Firestore በፍጹም አይሰቀሉም**፣ እና network ስለተመለሰ ብቻ **አይላኩም**።
>
> 📜 **RDP-35b፦** "ሰርዝ" የሚሰራው **local ላይ ብቻ** ነው። Firestore ላይ የደረሰ ክፍያ **መሰረዝ አይቻልም** (`allow update, delete: if false`) — rules **አይላላም**። ስለዚህ "ሰርዝ" = "ከእኔ ዝርዝር አንሳው"፣ "ከ server አጥፋው" **አይደለም**።

### 6.2 📜 መሸጋገር (Transitions)

```
insert ─→ pending ─→ [worker lease] ─→ processing ─→ synced ✅
                          ↑                  │
                          │                  ├─ network/transient → pending
                          │                  ├─ ብዙ ሙከራ        → failed
                          │                  └─ lease አልፏል     ─┐
                          └──────────────────────────────────────┘
                                   (RDP-37 — ይመለሳል)

insert ─→ dead_letter              (parse አልተቻለም — ፈጽሞ አይላክም)
insert ─→ local_only_over_limit    (ገደብ አልፏል — ፈጽሞ አይላክም · RDP-54)
any    ─→ dismissed                (ባለቤቱ ሰርዟል — ፈጽሞ አይላክም · RDP-35b)
```

| # | 📜 POLICY |
|---|---|
| **RDP-36** | `processing` **lease (ውሰት) ነው፣ ቋሚ መጨረሻ አይደለም።** worker ረድፍ ሲቆልፍ ጊዜያዊ ውሰት ይወስዳል |
| **RDP-37** | **የ sync state machine ከቆሙ `processing` ረድፎች መመለስ መቻል አለበት።** worker በ Doze · OEM ግድያ · ክራሽ · timeout ቢቋረጥ — ያ lease **ማለፍ** እና ረድፉ **ወደ `pending` መመለስ** አለበት። ያለ ይህ ክፍያ ያለ ስህተት መልዕክት ለዘለዓለም ይቆማል |
| **RDP-38** | 🔴 **የ lease ጊዜ ቁጥር በዚህ ሰነድ አይወሰንም።** ቁጥሩ የሚመረጠውና **በስልክ የሚፈተነው** በራሱ የተፈቀደ *sync-recovery* task ውስጥ ነው። ያኔ Doze · Tecno/Infinix/Xiaomi background ግድያ · የተቆራረጠ network ይታሰባሉ። 🚫 አንድ AI ቁጥር **አይገምት** |
| **RDP-39** | **ያልተላኩ ክፍያዎችን በራስ-ሰር ማጥፋት (destructive wipe) የተከለከለ ነው።** "ሁሉንም ጠራርግ" የሚል ራስ-ሰር መንገድ አይኖር |
| **RDP-40** | `pending` እና `processing` ረድፎች በሚከተሉት **በፍጹም አይሰረዙም**፦ ① retention ጽዳት · ② hard-cap ጽዳት · ③ logout · ④ ተራ የ auth ውድቀት · ⑤ **አንድ** የተበላሸ ረድፍ። አንድ ረድፍ ቢበላሽ **ያ ረድፍ ብቻ** ይለይ — ሌላው አይነካ |
| **RDP-40a** | 🔴 **ቋሚ (permanent) ውድቀት በ retry አይደገም።** rules ሁሌም የሚከለክለው ክፍያ (ምሳሌ፦ ከ10 ብር በታች · ያልተፈቀደ provider) **ዳግም ዳግም አይላክም** — ውጤቱ አይቀየርም፣ Spark write ኮታ ብቻ ይበላል (ህግ 12)። እንደዚህ ያለው ረድፍ **ወዲያውኑ** terminal ይሁን፣ ባለቤቱም ያውቀው (RDP-33) |

---

## 7. Retention እና የ DB እድገት

### 7.1 ⚠️ D26 **እንደገና ተከፍቷል** — የ local መሰረዝ ህግ **አልተወሰነም**

> 🔴 **ይህ ክፍል የተወሰነ ህግ አይደለም።** [`MASTER_GUIDE.md`](MASTER_GUIDE.md) §5.0.B ላይ **D26 ☐ ተመልሶ ተከፍቷል** (2026-10-03)።

| ምንጭ | የሚለው |
|---|---|
| **D26** (2026-09-27) | local SQLite ላይ **እውነተኛ `DELETE` + 10,000 ረድፍ ጣሪያ + `VACUUM`** |
| **ባለቤቱ** (2026-10-03) | "**UI ላይ ያሉ መልዕክቶች አይጠፉም**፤ Firestore/የተላለፈ መዝገብ **ብቻ** በ7/14 ቀን ይጥፋ" |
| **D27** (2026-10-01) | local ledger **ብቸኛው** የባለቤቱ መዝገብ ነው — ከተሰረዘ ክፍያው ይጠፋል (ምትኬ የለም) |

**ሁለቱ ይጋጫሉ።** D27 local ledger-ን ብቸኛ ምንጭ ካደረገው፣ D26 የሚለው DELETE **የባለቤቱን ገንዘብ ይሰርዛል**።

| # | 📜 POLICY |
|---|---|
| **RDP-41** | 🔴 **ባለቤቱ እስኪወስን በ local SQLite ላይ `DELETE` · hard-cap ጽዳት · `VACUUM` አይተገበርም።** → §11 Q-D9 |
| **RDP-42** | retention (7/14 ቀን) **በእርግጠኝነት የሚሰራው በ *የተጋራው* መዝገብ ላይ ነው** — Firestore `paymentEvents` እና ለሰራተኛ የሚታየው የታሪክ መስኮት። ይህ ክፍል **አልተከፈተም፣ አልተጋጨም** |
| **RDP-43** | `retentionDays` ከ **Entitlements** ይነበብ (Free 7 · Premium 14)። 🚫 ቋሚ `7` / `14` በኮድ አይጻፍ |
| **RDP-44** | ውሳኔው ምንም ይሁን፦ `pending` · `processing` · `failed` ረድፎች **በፍጹም አይሰረዙም** (RDP-40)። ይህ **አልተከፈተም** — ጸንቷል |
| **RDP-45** | ጣሪያ (hard cap) ሲተገበር — ያልተላከ ረድፍ **አያስነካም**። ጣሪያው ሊከበር ካልቻለ → **log + ለተጠቃሚው አሳይ፣ አትሰርዝ** |

### 7.2 📜 ያልተከፈቱ (የጸኑ) የ ፍጥነት ህጎች

| # | 📜 POLICY |
|---|---|
| **RDP-45a** | ጽዳት እና `VACUUM` (ሲተገበሩ) **በፍጹም** በ UI thread · **በፍጹም** በ app startup ላይ አይሰሩ። ከ startup ቆይቶ ወይም app background ሲገባ ይሁን |
| **RDP-45b** | የታሪክ query ሁሉ `LIMIT` + pagination ይኑረው። `SELECT *` ያለ `LIMIT` **የተከለከለ** (Rule 20) |
| **RDP-45c** | ጠረጴዛው ያለገደብ ማደጉ **ክትትል ይደረግበት**። መሰረዝ ካልተፈቀደ — ቢያንስ መጠኑ ይታወቅ እና §11 Q-D9 ላይ ይቀርብ |

> 📐 **የመጠን ሂሳብ** (PREMIUM_SPEC §10.2)፦ Premium 14 ቀን × 50/ቀን = 700 ረድፍ ≈ **0.35 MB** · 1 ዓመት × 50/ቀን ≈ **9 MB**። **ዲስክ ችግር አይደለም።** ችግሩ **ፍጥነት** ነው፦ ትልቅ ጠረጴዛ = የዘገየ ገጽ + የከበደ background write። ይህ Q-D9 ሲወሰን ይታሰብ።


---

## 8. Entitlements — Free · Premium · ያለቀ

### 8.1 📜 ብቸኛው ምንጭ

| # | 📜 POLICY |
|---|---|
| **RDP-46** | **ብቸኛው የፕሪሚየም ምንጭ፦** `businesses/{businessId}.subscriptionTier` + `businesses/{businessId}.premiumExpiresAt`። ሌላ flag **አይኖርም** |
| **RDP-47** | 🔴 **የጠፋ · የተበላሸ · ያለቀ ፕሪሚየም → fail closed → Free።** doc ካልተነበበ · field ከጠፋ · `premiumExpiresAt` ካለፈ → **Free**። 🚫 "ምናልባት premium ነው" **በፍጹም** |
| **RDP-48** | ገደቦች ሁሉ ከ **Entitlements** ይነበቡ። 🚫 ቋሚ `20` `50` `7` `14` `1` `2` በኮድ **አይበተኑ** |
| **RDP-49** | client ገደብ **እና** server (`firestore.rules`) ገደብ ከ**አንድ ምንጭ** ይነበቡ። ሁለቱ ከተለያዩ = **ጸጥ ያለ 403** |

### 8.2 📜 የጸኑ ቁጥሮች (V1)

| | 🆓 Free | 💎 Premium |
|---|---|---|
| ሰራተኞች | **1** | **2** |
| **የሚጋራ** ክፍያ በቀን | **20** | **50** |
| ታሪክ (retention) | **7 ቀን** | **14 ቀን** |
| ባንኮች | Telebirr · CBE | + Awash · Dashen · BOA |
| ዋጋ | ነፃ | ⚠️ **አልተወሰነም** |

| # | 📜 POLICY |
|---|---|
| **RDP-50** | ከላይ ያሉት ቁጥሮች **ጸንተዋል** (D7–D11 · D24 · 2026-09-23)። ያለ ባለቤቱ ፈቃድ አይቀየሩም |
| **RDP-51** | ⚠️ **ዋጋው አልተወሰነም።** `299 ብር/ወር` እና `2,999 ብር/ዓመት` **ሞክ (mock) ናቸው**። ለ UI · ለሰነድ · ለ store listing እንደ የመጨረሻ ዋጋ **አይወሰዱ** |
| **RDP-52** | V1 premium በ **መጠን** ብቻ ይለያያል፣ በ **ባህሪ** አይደለም። Manual entry · Export · Advanced reports = **V2** (D21–D23)። field-ቸው ይያዝ ግን ሁሌም `false`/`basic` ይሁን |

### 8.3 📜 ገደብ = ማጋራት፣ መመዝገብ አይደለም 🔴

> **ይህ የዚህ ክፍል ዋናው ነጥብ ነው።**

| # | 📜 POLICY |
|---|---|
| **RDP-53** | **የዕለት entitlement ገደብ የሚቆጣጠረው *ማጋራትን (sharing)* ነው፣ *መመዝገብን (recording)* አይደለም።** የባለቤቱ ገንዘብ ሁሌም ይመዘገባል |
| **RDP-54** | ገደቡ ሲደረስ፦ ① ክፍያው **በባለቤቱ local SQLite ታሪክ ውስጥ ይቀራል** · ② Firestore ላይ **አይጻፍም** · ③ ለሰራተኛ **አይታይም** · ④ **የተለየ local-only/over-limit ሁኔታ** ይኑረው (§6.1) · ⑤ 🔴 **network ስለተመለሰ ብቻ በኋላ አይላክም** |
| **RDP-55** | ገደቡ **ከ Firestore write በፊት** ይፈተሽ። ከተጻፈ በኋላ መሰረዝ አይቻልም (`allow delete: if false`) |
| **RDP-56** | ገደቡ **server-side** (`firestore.rules`) ይፈጸም። client check ለ UX ብቻ። client ብቻ ከሆነ — clock ማጭበርበር · clear data · modded APK ሁሉም ያልፋሉ |
| **RDP-57** | የዕለት counter (`todayEventCount` + `lastSyncTimestamp`) **server-managed** ነው እና **ክፍያው በሚጻፍበት ተመሳሳይ atomic ስራ ውስጥ** ይጨመር። አለበለዚያ 30 offline SMS በአንድ ጊዜ ሲላኩ ሁሉም counter=0 አንብበው ገደቡን ያልፋሉ |

### 8.4 📜 ፕሪሚየም ሲያልቅ (D25 — grandfather)

| ጉዳይ | 📜 ባህሪ |
|---|---|
| 2ኛው ሰራተኛ | **ይቆያል** (grandfather) — ግን **አዲስ መጨመር አይቻልም**። ህጉ "**አዲስ ጨምር**" ላይ ብቻ ይፈጸም |
| የ8–14 ቀን **የተጋራ** ታሪክ | በ **7 ቀን** መስኮት ይገደባል (Firestore / የሰራተኛ እይታ — RDP-42)። ⚠️ የ**local** መዝገብ Q-D9 ይጠብቃል |
| የዕለት ገደብ | ወዲያውኑ ወደ **20** |
| ባንኮች | Awash · Dashen · BOA ወዲያውኑ ይቆለፋሉ |

### 8.5 📜 allowedBanks

| # | 📜 POLICY |
|---|---|
| **RDP-58** | `allowedBanks` ከ entitlements **ይሰላ**። ቋሚ የባንክ ዝርዝር ራሱን የቻለ የእውነት ምንጭ **አይሆንም** |
| **RDP-59** | ከ `allowedBanks` ውጭ ያለ ባንክ ክፍያ **አይጋራ**። (ቢያዝም እንኳ — መያዝ እና ማጋራት የተለያዩ ናቸው፤ RDP-53) |

---

## 9. የሰራተኛ መዳረሻ ቃል ኪዳን (ሲተገበር)

| # | 📜 POLICY |
|---|---|
| **RDP-60** | **ሰራተኛ `PaymentEvent` መፍጠር አይችልም** (Rule 22)። `PaymentRequest` እና `Claim` ብቻ |
| **RDP-61** | **ሰራተኛ SMS/notification አያነብም።** `READ_SMS` አይጠየቅም |
| **RDP-62** | የሰራተኛ መዳረሻ **በ*ንቁ* ንግዱ ብቻ የተወሰነ (scoped)** ይሁን። የቀድሞ ንግድ · ሌላ ንግድ — **በፍጹም** |
| **RDP-63** | ሰራተኛ የሚያየው **የተጸደቀ / የተረጋገጠ · ለሰራተኛ ደህና የሆነ** ውሂብ ብቻ ይሁን |
| **RDP-64** | ሰራተኛ **በፍጹም የማያየው**፦ ጥሬ payload · የባለቤቱ balance · ሙሉ account number · የሌላ ንግድ ውሂብ · የሌላ ሰራተኛ የግል መረጃ · ገደብ ያለፈ (local-only) ክፍያ |
| **RDP-65** | ⚠️ **የተቆረጠ ውሳኔ፦** በባለቤቱ መመሪያ ላይ ነጥብ 21 "free of raw payload, owner balance," ላይ **ተቆርጧል**። RDP-64 የተሟላው ከ [`MASTER_GUIDE.md`](MASTER_GUIDE.md) §1.3.2 (ቀድሞ ከተወሰነ) ነው። **ባለቤቱ ያረጋግጥ ወይም ይጨምር** → §11 Q-D5 |

---

## 10. 🔴 CURRENT GAPS — አዲስ ኮድ አይቅዳቸው

> 🚫 **እነዚህ የአሁኑ የኮድ ባህሪ ናቸው — POLICY አይደሉም።** ጥገናቸው **በራሱ የተፈቀደ task** ነው። በዚህ task ምንም አልተነካም።
> ሙሉ ማስረጃ (file:line) በ **2026-10-03 runtime/storage audit** ውስጥ ነው።

| GAP | አሁን ኮዱ የሚያደርገው | የሚጣሰው |
|---|---|---|
| **G1** | logout `signOut()` አይጠራም · native businessId አይጠረግም · listener አይቆምም → **ከወጡ በኋላ capture + sync ይቀጥላል** | RDP-25 · RDP-26 |
| **G2** | የዕለት ገደብ **ፈጽሞ አይፈጸም** — `firestore.rules` `todayEventCount` ያነባል፣ የሚሰራው Kotlin መንገድ **አይጨምረውም** | RDP-53 … RDP-57 |
| **G3** | `isPremium` ቋሚ `true` ነው → **ሁሉም premium** (fail **open**) | RDP-47 |
| **G4** | `processing` መውጫ የለውም — worker ቢቋረጥ ረድፉ ለዘለዓለም ይቆማል | RDP-36 · RDP-37 |
| **G5** | ራስ-ሰር self-destruct **ያልተላኩ ክፍያዎችን ይሰርዛል** (የ error ጽሁፍ match ላይ ተመስርቶ) | RDP-39 · RDP-40 |
| **G6** | `moveEventsToFailed` ባዶ ይሰራል (`pending`/`syncing` ይፈልጋል፣ ረድፎቹ `processing` ናቸው) | RDP-37 |
| **G7** | ማንኛውም የገባ ተጠቃሚ የሌላ ሰው ንግድ (`limit<=10`) እና **ሁሉንም** `connections` ያነባል | RDP-20 · Rule 18 |
| **G8** | local businessId **ያለ ባለቤት ፍተሻ** ይታመናል → cross-business አደጋ | RDP-30 |
| **G9** | `setBusinessId` **የተሳሳተ MethodChannel ስም** በ2 ቦታ → startup ላይ ሁሌም ይወድቃል → native capture በጸጥታ ይሞታል | RDP-14 · RDP-16 |
| **G10** | Kotlin DB ውስጥ **ምንም retention · `DELETE` · `VACUUM` · hard cap የለም** → ያለገደብ ያድጋል | RDP-41 … RDP-44 |
| **G11** | `local_only_over_limit` ሁኔታ **የለም** | RDP-54 |
| **G12** | `Entitlements` / `EntitlementsService` **የለም** (`lib/models/` ባዶ) · ቋሚ `25`/`60` · `2`/`4` አሉ | RDP-46 · RDP-48 |
| **G13** | ሶስት የፕሪሚየም flag አሉ (`users.isPremium` · `businesses.subscriptionTier` · in-memory) | RDP-46 |
| **G14** | `premiumExpiresAt` በ rules **አይነበብም** → ያለቀ premium ለዘለዓለም 50 ይቀራል | RDP-47 |
| **G15** | ሰራተኛ `paymentEvents` **ማንበብ አይችልም** (rules ባለቤት ብቻ ይፈቅዳሉ) · የሰራተኛ ክፍያ ፍሰት ገና አልተሰራም | RDP-12 · RDP-63 |
| **G16** | CBE በ native parser **ዝግ ነው** (`PROVIDER_UNSUPPORTED`) — "2 ባንክ" የተባለው አንድ ብቻ ነው | RDP-50 · RDP-58 |
| **G17** | "መለያ ሰርዝ" **server ላይ ምንም አይሰርዝም** · capture ይቀጥላል | RDP-25 · §11 Q-D4 |
| **G18** | `stop()` method አለ ግን **ምንም caller የለውም** → logout በኋላ listener ይፈስሳል (Spark quota) | RDP-25 · Rule 21 |
| **G19** | `connections` listener `LIMIT` የለውም | RDP-45 · Rule 20 |
| **G20** | Remote Config **ሞቷል** — `fetchAndActivate` / `setDefaultsAsync` በፕሮጀክቱ **የለም** → `getString()` ሁሌም ባዶ → hardcoded regex ብቻ። ደግሞ **signature ማረጋገጫ የለም** | PREMIUM_SPEC §4.6 |
| **G21** | deprecated Dart pipeline (§1.2) አሁንም በ repo ውስጥ አለ እና ሰነዶች ይጠቅሱታል | RDP-5 · RDP-7 |
| **G22** | `dismissed` ሁኔታ **የለም** — "ሰርዝ" አፑ ሲዘጋ **ይመለሳል** (in-memory ብቻ) | RDP-35a · RDP-35b |
| **G23** | 🔴 **የአማርኛ የባንክ መልዕክት አይነበብም።** regex ሁሉ እንግሊዝኛ ብቻ ነበር (ገቢ 2026-10-04 ተጨምሯል)። **የአማርኛ "ተልኳል" ናሙና ገና የለም** → የወጣ ገንዘብ **እንደ ገቢ ሊቆጠር** ይችላል | RDP-16 · Rule 5/6 |
| **G24** | **ያልታወቀ መልዕክት ጸጥ ብሎ ይደበቃል** — ባለቤቱ ክፍያ እንዳመለጠው አያውቅም | RDP-33 |
| **G25** | **ባንክ ማጣሪያ በ native listener የለም** — `TRUSTED_SENDERS` **ሁሉንም** ባንክ ይቀበላል → Free 2 / Premium 5 **አይፈጸምም** | RDP-58 · RDP-59 |
| **G26** | **ቋሚ ውድቀት 5× ይደገማል** — ከ10 ብር በታች ክፍያ `PERMISSION_DENIED` እየተመለሰ 5 ጊዜ ይላካል → Spark write ኮታ ይበላል | RDP-40a · ህግ 12 |
| **G27** | **ሁለት local SQLite ፋይል** አሉ (`paybirr.db` Dart · `paybirr_native.db` Kotlin) → የልዩነት አደጋ | RDP-1 |

---

## 11. የባለቤቱን ፈቃድ የሚፈልጉ ውሳኔዎች

> ☐ = ገና አልተወሰነ። እነዚህ ከመወሰናቸው በፊት የሚመለከተው ጥገና **አይጀመር**።

| # | ጥያቄ | ለምን አሁን መወሰን አያስፈልግም ግን መመዝገብ አለበት | ☐ |
|---|---|---|---|
| **Q-D1** | deprecated Dart pipeline (§1.2 — ≈2,000 መስመር) **ይሰረዝ?** | ህግ 4፦ መሰረዝ ፈቃድ ይፈልጋል። እስከዚያ RDP-6 ይጠብቀዋል | ☐ |
| **Q-D2** | logout የተቀመጡ ያልተላኩ ክፍያዎች **መቼ እና እንዴት ይላኩ?** (ተመሳሳዩ ተጠቃሚ ዳግም ሲገባ ብቻ? ተመሳሳይ businessId? ለዘለዓለም ይቀመጡ?) | RDP-27 "ይቀመጡ" ይላል። *መላኩ* ግን tenant-isolation ህግ ይፈልጋል | ☐ |
| **Q-D3** | `processing` lease **ጊዜ ስንት ይሁን?** | 🚫 RDP-38፦ በዚህ ሰነድ **አይገመት**። በራሱ sync-recovery task ተመርጦ **በስልክ ይፈተን** | ☐ |
| **Q-D4** | "መለያ ሰርዝ" በእውነት **ምን ይሰርዝ?** (Firebase Auth user? Firestore ውሂብ? rules `allow delete: if false` ናቸው) | GDPR launch blocker (MASTER_GUIDE §5.6.1)። Cloud Function ወይስ rules ለውጥ ይፈልጋል | ☐ |
| **Q-D5** | የሰራተኛ መዳረሻ ዝርዝር (RDP-64) **ተሟልቷል?** | የባለቤቱ መመሪያ ነጥብ 21 ተቆርጦ ነበር (RDP-65) | ☐ |
| **Q-D6** | `isPremium` field **ይወገድ?** (D19 `subscriptionTier` ብቻ ይላል፣ `firestore.rules` ግን `isPremium` ይጠይቃሉ) | ህግ 4፦ field መሰረዝ ፈቃድ ይፈልጋል | ☐ |
| **Q-D7** | CBE **V1 ላይ ይግባ?** (G16) | "2 ባንክ" ቃል ተገብቷል። Step 3 (Parser Truth) ይወስናል | ☐ |
| **Q-D8** | ሰራተኛ `paymentEvents` እንዲያነብ `firestore.rules` **ይላላ?** (G15) | Rule 22 read/write ለይቶ መፈታት ይኖርበታል። Task 7/8 ውስጥ | ☐ |
| **Q-D9** | 🔴 **D26 — የ local SQLite ክፍያ መዝገብ ይሰረዝ?** ባለቤቱ "UI ላይ ያሉ መልዕክቶች አይጠፉም" ብሏል፤ D26 ግን `DELETE` + 10,000 ጣሪያ + `VACUUM` ይላል። D27 local ledger-ን **ብቸኛ** ምንጭ አድርጎታል | §7.1። **እስኪወሰን `DELETE` አይተገበር** (RDP-41)። አማራጮች፦ ① local ለዘለዓለም ይቀር (መጠን ይከታተል) · ② የተጋራው ብቻ ይቀንስ · ③ ጣሪያ ብቻ፣ ያልተላከ ሳይነካ | ☐ |
| **Q-D10** | **`sender_account` column** (`2519****7951`) ይጨመር? | DB migration ይፈልጋል → crash አደጋ። ህግ 4፦ schema መቀየር ፈቃድ ይፈልጋል | ☐ |
| **Q-D11** | **ሁለቱ local SQLite ፋይል** ምን ይሆኑ? (G27) | Q-D1 ጋር ይዛመዳል — Dart DB ከተተወ ፋይሉም ይቀራል | ☐ |

---

## 12. የዚህ ሰነድ ጥገና

1. **አዲስ runtime/storage ህግ ሲወሰን** → እዚህ `RDP-n` ሆኖ ይጨመር (ነባር ቁጥር **አይቀየርም፣ አይደገምም**)
2. **GAP ሲስተካከል** → §10 ላይ ያለው ረድፍ ✅ ተብሎ ይመለከት። **አይሰረዝም** — ታሪኩ ይጠቅማል
3. **ውሳኔ ሲሰጥ** → §11 ላይ `☐` → `☑` + ውሳኔው ይጻፍ
4. 🚫 **አዲስ runtime/storage `.md` ፋይል አይፈጠር** — ይህን አዘምን። (114-ፋይል ችግሩ እንዴት እንደተፈጠረ አትርሳ)
5. ሁኔታ (status) እዚህ **አይመዘገብም** → [`PROGRESS.md`](PROGRESS.md)

---

**ማጠቃለያ፦** ባለቤቱ ገንዘቡን **ሁሌም** ያያል — offline ቢሆን፣ ገደብ ቢያልፍ፣ sync ቢወድቅም። ሰራተኛው የሚያየው **የተረጋገጠ እና የተጋራ** ብቻ ነው፣ internet ሲኖር። ጥሬ SMS መሳሪያውን **በፍጹም** አይለቅም። ያልተላከ ክፍያ **በራስ-ሰር በፍጹም አይሰረዝም**።
