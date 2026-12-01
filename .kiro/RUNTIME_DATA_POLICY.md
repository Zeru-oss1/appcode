# PayBirr — RUNTIME & DATA POLICY

**ተዘጋጀበት ቀን:** 2026-10-04
**ሁኔታ:** ACTIVE — runtime · storage · sync · online/offline · identity · clear-data · recovery · retention መመሪያ፤ የ MASTER_GUIDE የጸኑ ውሳኔዎችን አይተካም። Device verification remains pending.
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
| 📜 **POLICY / POLICY TARGET** | **መሆን ያለበት።** የተወሰነ ህግ/ግብ ነው፤ በስልክ ተረጋግጧል ማለት አይደለም | የሚፈለገውን ባህሪ ይገልጻል |
| 🔴 **GAP** | ከ policy የሚለይ የኮድ ባህሪ | ጥገናው የተለየ የተፈቀደ task ይፈልጋል |
| 📋 **CURRENT VERIFICATION GAP** | ኮድ/ንድፍ መኖሩ ብቻ የመሳሪያ ማረጋገጫ አይደለም | የአሁኑ Step 2 ሙከራና ውጤት መመዝገብ ይቀራል |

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
ምሳሌ፦ "logout `stop()` መጥራት አለበት — RDP-25"።

---

## 1. ብቸኛው ተቀባይነት ያለው አርክቴክቸር

### 1.1 Native capture architecture — CURRENT CODE versus OWNER-AMENDED publication target

```
የባንክ SMS → የስልኩ መልዕክት አፕ notification
     ↓
[Kotlin] PaybirrNotificationListenerService
     ↓  package → የላኪ ስም → Firebase auth → businessId   (ሁሉም ማለፍ አለባቸው)
[Kotlin] NativePaymentParser
     ↓
[Kotlin] NativePaymentDatabase — paybirr_native.db       ← 📜 ብቸኛው offline queue
     ↓
[Kotlin] CURRENT CODE: FirestoreSyncManager / FirestoreSyncWorker
     ↓  FUTURE OWNER TARGET: eligible request match + exclusive binding + RDP-57 checks
     ↓
Firestore: businesses/{businessId}/paymentEvents/{referenceId}
     ↓  scoped listener
[Dart] UI (ባለቤት አሁን · ሰራተኛ ወደፊት)
```

**OWNER-AMENDED POLICY TARGET:** request-unmatched payments stay only in authoritative native SQLite until matching or their all-status 7/14-day expiry; do not create a Firestore PaymentEvent merely because capture succeeded. The diagram's immediate current sync code is not evidence of the new match gate. Owner local income/dashboard uses valid native payments independently of request matching. Publication requires §8.7 + RDP-57; employee result/claim/verification is separate from server acknowledgement. This is not implemented here.

| # | 📜 POLICY |
|---|---|
| **RDP-1** | **Kotlin SQLite (`paybirr_native.db`) ብቸኛው ስልጣን ያለው offline payment queue ነው።** ሌላ ሁለተኛ queue አይፈጠርም |
| **RDP-2** | **POLICY TARGET:** ሙሉ background capture + sync Kotlin ውስጥ ይሠራ፤ Dart passive UI ነው። Dart `Timer.periodic` queue polling አይፈቀድም፤ Flutter UI lifecycle ዘላቂ background execution ዋስትና አይሰጥም። **CURRENT VERIFICATION GAP:** killed-app/restart/Doze ባህሪ በtarget device ማረጋገጥ ይቀራል |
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
| አፑ ተከፍቶ + network የለም | **POLICY TARGET:** ትክክለኛ owner/auth/business ፈቃድና የተሳካ parse/insert ሲኖር SMS → SQLite (`pending`) → ፈቃድና የማጋራት ገደብ ከተሟሉ ሲመለስ sync ይሞከር። Local-only መዝገብ clear-data/uninstall ላይ ሊጠፋ ይችላል |
| አፑ background | **POLICY TARGET:** Kotlin capture ከ Flutter UI ነጻ ይሠራ። **CURRENT VERIFICATION GAP:** በአሁኑ build/target device ሙሉ መንገዱ ማረጋገጥ ይቀራል |
| አፑ ተገድሏል (killed) | **POLICY TARGET:** OS ከፈቀደ የsystem-bound listener capture እና queue recovery ይቀጥሉ። **CURRENT VERIFICATION GAP:** killed-app/force-stop/OEM ሁኔታዎች ተለይተው በtarget device ይፈተኑ፤ ዋስትና አይሰጥም |
| ስልኩ ተዘግቶ ተከፍቷል | **POLICY TARGET:** የተመዘገበ retry ሥራ ከrestart በኋላ፣ OS/auth/business መስፈርቶች ሲሟሉ ይቀጥል። **CURRENT VERIFICATION GAP:** restart ሙከራ ይቀራል |
| Screen off / Doze | **POLICY TARGET:** የተቀመጠ queue አይጠፋ፣ OS ሲፈቅድ retry ይቀጥል። **CURRENT VERIFICATION GAP:** Doze/OEM መዘግየትና recovery በtarget device ማረጋገጥ ይቀራል |
| auth ወይም businessId የለም | SMS **ይጣላል** (RDP-15) |
| የድምር/ታሪክ ገጽ | ከ local — offline ይሰራል |
| ፕሪሚየም ሁኔታ ማየት | ከ Firestore (cache ይፈቀዳል) — ካልተነበበ **Free** (RDP-47) |

### 2.4 📜 ሰራተኛ (Employee) — ሁኔታ በሁኔታ

| ሁኔታ | 📜 መሆን ያለበት |
|---|---|
| SMS ማንበብ | ❌ **በፍጹም።** `READ_SMS` አይጠየቅም · notification listener አይነካም |
| `PaymentEvent` መፍጠር | ❌ **በፍጹም** (Rule 22 · RDP-60) |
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
| **ገደብ ያለፈ (local-only)** | ተመሳሳይ ጠረጴዛ · **የተለየ ሁኔታ** (RDP-54) | ✅ | ❌ |
| **ጥሬ SMS** | 🔴 **memory ብቻ።** ለ fallback ID SHA-256 ይሆናል — **በፍጹም አይቀመጥም፣ አይላክም** | ❌ | ❌ |
| **ክፍያ (server)** | Firestore `businesses/{businessId}/paymentEvents/{referenceId}` | ✅ | ✅ *ሲሰራ* (§9) |
| **ንግድ** | Firestore `businesses/{businessId}` | ✅ የራሱ | ❌ |
| **entitlements** | Firestore `businesses/{businessId}` — `subscriptionTier` + `premiumExpiresAt` | ✅ | ❌ |
| **የዕለት counter** | Firestore `businesses/{businessId}` — `todayEventCount` + `lastSyncTimestamp` (**client-submitted Firestore transaction · rules-validated**፤ RDP-57) | — | — |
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
| `owners/{uid}` | D6 "ይወገድ" ☑ — አዲስ ኮድ አይጽፈው · **2026-12-01 ባለቤቱ፦ ይቆይ** (የሱቅ ምዝገባ pointer፣ rules ይጠይቁታል — [STEP4-TASK9.5](work/STEP4-TASK9.5.md))። የክፍያ መንገድ አይደለም |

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
| **RDP-27** | Logout ብቻ unsent SQLite payment recordsን አይሰርዝ፤ tenant-isolated recovery ይጠበቅ (Q-D2)። ግን latest owner all-status age retention የFree 7/Premium 14 ቀን cutoff ሲሞላ ይሠራል፤ logout የretention clockን አያቆም/አያስጀምር (RDP-41 · RDP-44)። |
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
| **Android clear cache** | ስልጣን ያለው Kotlin SQLite · identity · preferences ለመሰረዝ **አይታመንበት**። Exact Firebase SDK cache behavior በtarget device ይረጋገጥ | Device cache clear ራሱ server docs አይሰርዝ፤ RDP-42 physical retention ግን በራሱ ይሠራ | ፈቃድና network ሲኖር **በserver የቀሩት ብቻ** ዳግም ሊነበቡ ይችላሉ | **CURRENT VERIFICATION GAP:** exact cache behavior ገና አልተረጋገጠም፤ clear storage/data የተለየ ነው |
| **Android clear storage/data** | **ሁሉም**፦ prefs · PIN · EncryptedPrefs · SQLite · Auth token | **በserver የቀሩ** `paymentEvents` (RDP-42 retention ይሠራ) · `businesses` · `users` · `connections` · `user_security` | businessId (query) · **በFirestore የቀሩ ክፍያዎች ብቻ** · ፕሮፋይል · ፕሪሚየም ሁኔታ | 🔴 **ያልተላኩ/local-only ክፍያዎች** (`pending` · `processing` · `failed` · `local_only_over_limit`)፤ `dead_letter` ምርመራ ማስረጃም ይጠፋል — በራሱ confirmed payment አይደለም |
| **Uninstall + reinstall** | እንደ clear data | እንደ clear data | እንደ clear data | 🔴 እንደ clear data |
| **መለያ መሰረዝ** | §11 Q-D4 ይወስናል | §11 Q-D4 ይወስናል | — | — |

| # | 📜 POLICY |
|---|---|
| **RDP-32** | **Clear storage/data ወይም uninstall local-only ክፍያ መዝገቦችን ሊያጠፋ ይችላል፤ ከ Firestore ማስመለስ አይቻልም።** Local-only backup የለም። `dead_letter` መጥፋት የምርመራ ማስረጃ ያጠፋል፣ እውነተኛ ክፍያም ሊደብቅ ይችላል፤ ግን ሁኔታው ብቻ confirmed income አይሆንም (§6.1)። Clear cache ከclear storage/data የተለየ ነው። |
| **RDP-33** | ተጠቃሚው **ባልተላኩ ክፍያዎች ቁጥር ማየት አለበት**። "3 በመጠበቅ ላይ" ማወቅ አለበት — ጸጥ ያለ ኪሳራ አይኖር |
| **RDP-34** | **Recovery ሊመለስ የሚችለው በFirestore የቀረውን ብቻ ነው።** RDP-42 በphysical retention የተሰረዘ ወይም local-only መዝገብ አይመለስም። ዳግም ሲገቡ፦ ① EncryptedPrefs → ② `where('ownerId' == uid).limit(1)` → ③ offline ከሆነ `NETWORK_REQUIRED_FOR_RECOVERY` |
| **RDP-35** | ዳግም ከተጫነ በኋላ **የተባዙ ክፍያዎች አይፈጠሩም** — doc ID = `referenceId` ስለሆነ ተመሳሳይ ክፍያ ተመሳሳይ doc ይሆናል (Rule 19) |

---

## 6. Sync State Machine

### 6.1 📜 ሁኔታዎች እና ትርጉማቸው

| ሁኔታ | ትርጉም | ይላካል? | ባለቤት ያያል | **ሊሰረዝ ይችላል?** |
|---|---|---|---|---|
| `pending` | ገና አልተላከም — ይጠበቃል | ✅ only before the retention cutoff and when authorization/limit permits | ✅ "በመጠበቅ" | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `processing` | worker **ተውሶታል (lease)** — አሁን እየተላከ | ✅ only before the retention cutoff and when authorization/limit permits | ✅ "በመጠበቅ" | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `synced` | Firestore ላይ ደርሷል | ተጠናቋል | ✅ "ተልኳል" | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `failed` | ብዙ ጊዜ ወድቋል — **የሰው እይታ ይፈልጋል** | ❌ አይደለም | ✅ "አልተላከም" | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `dead_letter` | **ያልተፈታ ወይም ፈጽሞ ያልተተነተነ local መዝገብ**፤ በራሱ confirmed payment አይደለም | ❌ አይደለም | 🟡 ምርመራ ይፈልጋል፤ እንደ confirmed income አይቆጠር | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `local_only_over_limit` | 📜 **የታቀደ** — የዕለት የማጋራት ገደብ አልፏል (§8.3) | ❌ **በፍጹም** | ✅ "አልተጋራም" | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |
| `dismissed` | **UNRESOLVED:** MASTER_GUIDE ዘላቂ local dismiss ጥያቄ ይጠቅሳል፣ ግን eligible source states የሚወስን explicit owner decision የለም | በራሱ አዲስ upload ፈቃድ አይሰጥም | UI hide ከDB delete የተለየ ነው | ✅ at Free 7/Premium 14 retention age, irrespective of status (RDP-44); manual dismissal remains separate |

> 📋 **CURRENT CODE / POLICY DISTINCTION:** `NativePaymentDatabase.incomingOnlyClause` permanent-parse-failure dead letters ያስወጣል፣ ሌላ dead-letter ግን በlocal totals ሊያካትት ይችላል። `dead_letter` ሁኔታ ብቻ confirmed income አይደለም፤ independent successful parsing/validation evidence እስኪለይ እንደunresolved ይታይ። ይህ code inspection ነው፣ device verification አይደለም።

> 📜 **RDP-35a፦** `local_only_over_limit` የታቀደ ነው (G11)፤ ወደ Firestore አይሰቀልም፣ network ስለተመለሰ ብቻ አይላክም (RDP-54)። `dismissed` ደግሞ **UNRESOLVED** ነው (G22)፤ eligible source states በexplicit owner decision እስኪገለጹ transition አይፈጠር። Manual pending/processing dismissal remains unapproved. Automatic all-status age cleanup at Free 7/Premium 14 is separately approved (RDP-44); it does not create a dismissed transition.
>
> 📜 **RDP-35b፦** Manual UI "ሰርዝ"/dismiss ከ**RDP-42 automated expired-record Firestore cleanup** የተለየ ነው። UI hide በራሱ Firestore delete ፈቃድ አይሰጥም። Retention ያላለፈ event ወይም የሌላ business event መሰረዝ አይፈቀድ። **CURRENT GAP:** rules አሁን event delete ሁሉንም ይከለክላሉ፤ approved age/ownership enforcement በተለየ implementation task ይገንባ፣ በዚህ task አይላላም።

### 6.2 📜 መሸጋገር (Transitions)

```
insert ─→ pending ─→ [worker lease] ─→ processing ─→ synced ✅
                          ↑                  │
                          │                  ├─ network/transient → pending
                          │                  ├─ ብዙ ሙከራ        → failed
                          │                  └─ lease አልፏል     ─┐
                          └──────────────────────────────────────┘
                                   (RDP-37 — ይመለሳል)

insert ─→ dead_letter              (ያልተተነተነ local መዝገብ — confirmed income አይደለም)
insert ─→ local_only_over_limit    (ገደብ አልፏል — ፈጽሞ አይላክም · RDP-54)
```

| # | 📜 POLICY |
|---|---|
| **RDP-36** | `processing` **lease (ውሰት) ነው፣ ቋሚ መጨረሻ አይደለም።** worker ረድፍ ሲቆልፍ ጊዜያዊ ውሰት ይወስዳል |
| **RDP-37** | Recover stalled processing leases after interruption only while the row remains in retention and still has valid scope/authorization. Once Free 7/Premium 14 age is reached, stop recovery/upload for that row and coordinate physical cleanup (RDP-44). Lease duration is an implementation parameter under RDP-38, not a new payment-expiry clock. |
| **RDP-38** | 🔴 **የ lease ጊዜ ቁጥር በዚህ ሰነድ አይወሰንም።** ቁጥሩ የሚመረጠውና **በስልክ የሚፈተነው** በራሱ የተፈቀደ *sync-recovery* task ውስጥ ነው። ያኔ Doze · Tecno/Infinix/Xiaomi background ግድያ · የተቆራረጠ network ይታሰባሉ። 🚫 አንድ AI ቁጥር **አይገምት** |
| **RDP-39** | Destructive whole-DB wipe on ordinary auth failure or one corrupt row remains prohibited. Latest owner-approved bounded age cleanup is allowed for every expired payment-record status; it never authorizes deleting business/account/identity/preferences or another tenant (RDP-41 · RDP-44 · RDP-45). |
| **RDP-40** | Before the applicable retention age, pending/processing/failed records are not dismissed/deleted merely due to logout, transient auth/network failure, retry exhaustion or a different corrupt row. At Free 7/Premium 14 days, all-status age cleanup applies (RDP-44). Isolate a corrupt row; do not wipe the DB. Manual dismissed transitions remain unresolved and are not created by physical retention cleanup. |
| **RDP-40a** | Permanent invalid/provider failures must not be retried blindly; classify the reason and expose a safe owner status. PERMISSION_DENIED pauses retries pending auth/entitlement/rules diagnosis, not an automatic claim that the customer payment failed. Network/ABORTED/RESOURCE_EXHAUSTED handling follows §8.6. Repeated rejected attempts can cause network work and rules-dependent reads; do not equate every rejected write with a billable successful document write. Retained rows remain only until their all-status retention cutoff (RDP-44). |

---

## 7. Retention እና የ DB እድገት

### 7.1 📜 D26 mechanics SETTLED — latest OWNER AMENDMENT to retention eligibility

**D26 mechanics remain settled:** real DELETE · 10,000-row hard cap · background VACUUM · LIMIT/pagination. **LATEST EXPLICIT OWNER DECISION:** Free 7 days / Premium 14 days remain unchanged, but at the applicable age cutoff **every local payment-message/event record is delete-eligible irrespective of sharing, parsing or review status**: pending, processing, legacy syncing, synced, failed, dead_letter/needs-review, local_only_over_limit and any future status. This supersedes the earlier status-based exemption at retention expiry; it is an owner amendment, not an AI-reopened decision. Local payment rows and associated local payloads are in scope, not business/account/identity/preferences/counters or the phone's SMS inbox. Firestore cleanup deletes only PaymentEvents actually present there; unsent records exist only locally.

**Loss disclosure:** a valid payment may remain unshared at expiry; local deletion can permanently lose its evidence. No status exception, indefinite review archive, recovery promise or lifetime-income promise is implied. PaymentRequest 30-minute expiry is independent and does not prove a PaymentEvent pending-sharing record is invalid.

| # | 📜 POLICY |
|---|---|
| **RDP-41** | D26 mechanics remain settled: real DELETE, 10,000-row hard cap, background VACUUM, LIMIT/pagination. OWNER-AMENDED eligibility: at age >= effective Entitlements.retentionDays (Free 7/Premium 14), delete local payment-message/event rows irrespective of sync/parse/review status, including pending/processing/failed. No is_expired-only marker and no status whitelist. Local cleanup is separate from Firestore cleanup (RDP-42); safe bounded execution and worker/lease coordination are prerequisites, not implemented here. |
| **RDP-42** | **FINAL OWNER DECISION — Firestore physical retention:** Free `PaymentEvents` **ከ7 ቀን**፣ Premium **ከ14 ቀን** በኋላ **ለphysical deletion eligible ይሆናሉ**፤ actual deletion በbounded owner-client cleanup በsafe authenticated opportunity ከFirestore **በእውነት ይፈጸም**፤ UI/query visibility window ብቻ አይደለም። V1 **owner-client cleanup** ይጠቀም፤ `retentionDays` ከEntitlements፣ server-authenticated retention timestamps፣ bounded queries/batches፣ independent rules authorization/age validation። No managed TTL · Cloud Functions · Blaze · paid cleanup infrastructure። Local SQLite cleanup **የተለየ D26 policy** ነው፤ Firestore delete local ledger አይcascade-delete (§7.3)። **CURRENT GAP:** cleanup/rules/timestamp enforcement በዚህ documentation task አልተተገበሩም |
| **RDP-43** | `retentionDays` ከ **Entitlements** ይነበብ (Free 7 · Premium 14)። 🚫 ቋሚ `7` / `14` በኮድ አይጻፍ |
| **RDP-44** | LATEST FINAL OWNER DECISION: Free 7/Premium 14 age retention applies to ALL local payment-record statuses, including pending, processing, legacy syncing, synced, failed, dead_letter/needs-review and local_only_over_limit. The earlier pending/processing/unresolved-failed retention exemption is superseded. Being failed/pending alone is not an early-deletion reason. Expired records are excluded from retry/upload; cleanup must coordinate with active workers/leases and prevent late writes or record resurrection (§8.6). No unrelated account/business/settings deletion. |
| **RDP-45** | The 10,000-row hard cap is retained. Expired rows of all statuses are eligible under RDP-44. The age decision does not authorize early deletion of unexpired pending/processing/failed evidence to satisfy the cap. If expired/otherwise already-authorized eligible rows are insufficient, expose a sanitized capacity warning and resolve bounded admission/overflow in the approved storage task; do not promise unlimited lossless capture or silently weaken age eligibility. Exact capacity handling remains an implementation blocker. |

**IMPLEMENTATION DETAIL:** age eligibility is now owner-set and status-agnostic; do not restore the old synced/expired whitelist. Exact native timestamp/cutoff, server-authenticated age field, indexes, worker/lease race coordination and capacity handling need implementation analysis. UI date-filter changes must not restart retention age. Dismissed source-state transitions remain unresolved (§6.1). Q-D9 remains CLOSED; D26 DELETE/cap/VACUUM/pagination mechanics are not reopened.

### 7.2 📜 የጸኑ የፍጥነት ህጎች

| # | 📜 POLICY |
|---|---|
| **RDP-45a** | Cleanup እና `VACUUM` **background ላይ ብቻ**፣ UI thread/startup ላይ አይሠሩ። PREMIUM_SPEC §10.3 የdeferred cleanup/VACUUM schedule ይከተል |
| **RDP-45b** | የታሪክ query ሁሉ `LIMIT` + pagination ይኑረው። `SELECT *` ያለ `LIMIT` **የተከለከለ** (Rule 20) |
| **RDP-45c** | የDB መጠን · የረድፍ ብዛት · cleanup/VACUUM ውጤት በprivacy-safe መለኪያ ይከታተሉ። ይህ D26 implementation ማረጋገጫ ነው፣ መሰረዝ ይፈቀድ ወይስ አይፈቀድ የሚል አዲስ ውሳኔ አይደለም |


### 7.3 FINAL OWNER DECISION — owner-client Firestore physical cleanup

**Firestore retention ማለት physical document deletion ነው፣ UI/query filtering ብቻ አይደለም።** Free 7 ቀን፣ Premium 14 ቀን፣ `retentionDays` ከEntitlements ይነበብ። **Local SQLite D26 የተለየ ነው**፤ cloud deletion የowner local ledger/UI መዝገብን በራሱ አይሰርዝ። ግን D26 eligible local retention/hard cap ወይም clear-data/uninstall መዝገቡን ሊያጠፋ ይችላል፤ "owner UI data ለዘለዓለም አይጠፋም" ዋስትና **የለም**።

- **Trusted age:** retention በserver-authenticated timestamp ይለካ፣ unvalidated local clock/notification time አይታመን። Timestamp በserver ይመንጭ/በrules ከ`request.time` ጋር ይረጋገጥ፣ ከተጻፈ በኋላ immutable ይሁን። Exact retention anchor/field/schema በተፈቀደ implementation task ይለይ፤ የሚያጠራቀመውን timestamp ሳያረጋግጥ cleanup አይጀመር። Client cutoff ለquery ብቻ ነው፣ delete authorization አይደለም።
- **Bounded owner work:** authenticated owner የራሱን `businesses/{businessId}/paymentEvents` ብቻ ይጠይቅ፤ trusted-retention cutoff + indexed ordering + `LIMIT` + stable cursor ይጠቀም። Bounded delete batches፣ per-run work/read/delete budget እና resumable progress ይኑሩ፤ full collection scan/unbounded loop የለም። Missing/untrusted timestamp ያለውን record እድሜ ገምቶ አይdelete።
- **Independent rules enforcement:** rules በእያንዳንዱ delete authenticated business ownership፣ authoritative `subscriptionTier`/`premiumExpiresAt` retention እና trusted stored age ከserver `request.time` ጋር ያረጋግጡ። Premature/cross-business/employee delete ይከልክሉ፤ client predicate፣ clock ወይም `retentionDays` argument ብቻ አይታመኑ። Rules ራሳቸው cleanup አያስኬዱም።
- **Capture first:** cleanup ከcapture/insert/sync የተለየ፣ lower-priority background work ይሁን። Network/auth/quota/rules failure ወይም interruption ክፍያ captureን አያቁም፣ local DB wipe አያድርግ። Sanitized error/status አሳይ፣ later safe authenticated-owner/network opportunity ላይ በbounded backoff ድጋሚ ይሞክር።
- **No paid infrastructure:** managed Firestore TTL · Cloud Functions · Blaze billing · paid cleanup service **የተከለከሉ**። Ordinary client deletes የSpark free delete quota ይጠቀሙ፤ cleanup reads/rules-dependent reads እና deletes **quota ይበላሉ፣ zero operations አይደሉም**። Firebase free quota: 50,000 reads/day፣ 20,000 writes/day፣ **20,000 deletes/day**፤ daily reset around midnight Pacific time። ሁሉም businesses/cleanup workloads የdatabase quota ይጋራሉ፣ በowner የተለየ 20,000 አይደለም። Budget/exhaustion ሲኖር stop/defer/retry፣ billing አታንቃ። Quota figures ከofficial Firebase usage/limits ጋር በimplementation review ይረጋገጡ።
- **No expired re-upload:** Firestore doc በretention ከተሰረዘ በኋላ local history/retries/reinstall ያንን expired record እንደnew event አይፍጠሩ። Physical deletion ከተደረገ doc ID existence ብቻ ዘላቂ dedup evidence አይሆንም፤ trusted age/idempotency handling በsync integration ይረጋገጥ። Cleanup የዕለት sharing counterን አይመልስ/አይreset (RDP-55)።

**TIMING LIMITATION:** 7/14 ቀን መሙላት የphysical-delete eligibility ጊዜ ነው፤ owner client በsafe authorized opportunity በእውነት ይሰርዝ። Owner ካልከፈተ/ካለnetwork/auth፣ OS ካላስኬደ ወይም quota ካለቀ፣ **በትክክል በ7ኛ/14ኛ ቀን ላይ deletion ዋስትና አይሰጥም**። ይህ የowner-client design ገደብ ነው፣ ወደUI-only retention መቀየር አይደለም።

**CURRENT IMPLEMENTATION / VERIFICATION GAP:** current `firestore.rules` event deletes ሁሉንም ይከለክላሉ፤ payment `createdAt`/`sourceEventTime` ላይ type validation ብቻ አለ፣ server-authenticated age enforcement አልተገነባም። Kotlin document builder SQLite timestamps ይጠቀማል፤ server timestamp ነው ብሎ አይታመን። Owner-client cleanup እና independent delete rules በዚህ task **አልተተገበሩም/አልተፈተኑም**። Production code/rules ለውጥ የተለየ approved task ነው።

---

## 8. Entitlements — Free · Premium · ያለቀ

### 8.1 📜 ብቸኛው ምንጭ

| # | 📜 POLICY |
|---|---|
| **RDP-46** | **ብቸኛው የፕሪሚየም ምንጭ፦** `businesses/{businessId}.subscriptionTier` + `businesses/{businessId}.premiumExpiresAt`። `isPremium` legacy ነው (D19)፤ callers/rules ከተሰደዱ በኋላ ብቻ ከአጠቃቀም ይውጣ። Physical field deletion የባለቤቱን ፈቃድ ይፈልጋል (Q-D6) |
| **RDP-47** | 🔴 **የጠፋ · የተበላሸ · ያለቀ ፕሪሚየም → fail closed → Free።** doc ካልተነበበ · field ከጠፋ · `premiumExpiresAt` ካለፈ → **Free**። 🚫 "ምናልባት premium ነው" **በፍጹም** |
| **RDP-48** | ገደቦች ሁሉ ከ **Entitlements** ይነበቡ። 🚫 ቋሚ `20` `50` `7` `14` `1` `2` በኮድ **አይበተኑ** |
| **RDP-49** | Client እና Firestore rules **executable code አይጋሩም**። ሁለቱም enforcement/entitlements ከተመሳሳይ authoritative business fields **`subscriptionTier` + `premiumExpiresAt`** ይወስዱ፣ free/premium/expired ባህሪያቸው ይስማማ። **Client UX checks የrules enforcement ምትክ አይደሉም** (RDP-46 · RDP-47 · RDP-56) |

### 8.2 📜 የጸኑ ቁጥሮች (V1)

| | 🆓 Free | 💎 Premium |
|---|---|---|
| ሰራተኞች | **1** | **2** |
| **የሚጋራ** ክፍያ በቀን | **20** | **50** |
| Firestore PaymentEvent physical retention | **7 ቀን** | **14 ቀን** |
| ባንኮች | Telebirr · CBE | + Awash · BOA (ባለቤቱ 2026-11-03) |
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
| **RDP-53** | **የዕለት entitlement ገደብ ማጋራትን (sharing) ይቆጣጠራል፣ መመዝገብን (recording) አይደለም።** Valid owner/auth/business ፈቃድ፣ የተሳካ incoming-payment parse እና local insertion ሲኖሩ local መዝገብ ይቀመጥ (RDP-14 … RDP-16)፤ capture/parse/insert መሳካት ወይም clear-data/uninstall መትረፍ ዋስትና አይደለም |
| **RDP-54** | ገደቡ ሲደረስ፦ ① ክፍያው **በባለቤቱ local SQLite ታሪክ ውስጥ ይቀራል** · ② Firestore ላይ **አይጻፍም** · ③ ለሰራተኛ **አይታይም** · ④ **የተለየ local-only/over-limit ሁኔታ** ይኑረው (§6.1) · ⑤ 🔴 **network ስለተመለሰ ብቻ በኋላ አይላክም** |
| **RDP-55** | Sharing limit ከFirestore event creation **በፊት** ይፈጸም። Event ፈጥሮ በኋላ በመሰረዝ ገደቡን ማለፍ አይቻልም። RDP-42 ያለፈ-retention **physical cleanup ብቻ** የowner delete ፈቃድ ይኖረው፤ የዕለት counter የquota መመለሻ/reset አይሆንም። **CURRENT GAP:** አሁኑ rules `allow delete: if false` ናቸው፤ በዚህ task አይቀየሩም |
| **RDP-56** | ገደቡ **server-side** (`firestore.rules`) ይፈጸም። client check ለ UX ብቻ። client ብቻ ከሆነ — clock ማጭበርበር · clear data · modded APK ሁሉም ያልፋሉ |
| **RDP-57** | V1 POLICY TARGET — Kotlin owner-client Firestore transaction. Read authoritative businesses/{businessId} plus deterministic event identity/existence and the eligible business-scoped matched PaymentRequest / exclusive Claim binding before writes; evaluate subscriptionTier, premiumExpiresAt, todayEventCount and lastSyncTimestamp against the approved server-trusted daily boundary. If the same authorized event already exists, acknowledge/reconcile without a second counter increment. Unmatched payments never create a Firestore PaymentEvent. Create PaymentEvent only when eligible matching/exclusive binding, owner authorization and sharing limit all permit; update todayEventCount and lastSyncTimestamp in the SAME transaction. Firestore rules independently validate owner/business identity, allowed request-linked event, active membership, exclusive request/payment claim, atomic event/counter delta/reset, entitlements and no duplicate counting; rules never mutate the counter. A standalone write batch or timestamp + count-before-create is insufficient. One bounded owner/business queue consumer minimizes contention; SDK transaction retries plus app retries are bounded (§8.6). No Cloud Functions/Blaze. CURRENT GAP: event/counter transaction is not implemented; current immediate set/worker batch is not this contract (G2). |

### 8.4 📜 ፕሪሚየም ሲያልቅ (D25 — grandfather)

| ጉዳይ | 📜 ባህሪ |
|---|---|
| 2ኛው ሰራተኛ | **ይቆያል** (grandfather) — ግን **አዲስ መጨመር አይቻልም**። ህጉ "**አዲስ ጨምር**" ላይ ብቻ ይፈጸም |
| የ8–14 ቀን **የተጋራ** ታሪክ | Premium ሲያልቅ Free `retentionDays` ይሠራ፤ server-authenticated age 7 ቀን ያለፈ Firestore event **በእውነት ይሰረዝ** በowner-client cleanup (RDP-42 · §7.3)። Local SQLite በራሱ D26 + latest owner all-status age policy ይጠራ፣ cloud delete የlocal UI cascade delete አይደለም (RDP-41 · RDP-44) |
| የዕለት ገደብ | ወዲያውኑ ወደ **20** |
| ባንኮች | Awash · BOA ወዲያውኑ ይቆለፋሉ |

### 8.5 📜 allowedBanks

| # | 📜 POLICY |
|---|---|
| **RDP-58** | `allowedBanks` ከ entitlements **ይሰላ**። ቋሚ የባንክ ዝርዝር ራሱን የቻለ የእውነት ምንጭ **አይሆንም** |
| **RDP-59** | ከ `allowedBanks` ውጭ ያለ ባንክ ክፍያ **አይጋራ**። (ቢያዝም እንኳ — መያዝ እና ማጋራት የተለያዩ ናቸው፤ RDP-53) |


### 8.6 FUTURE POLICY TARGET — Spark quota-safe retries and daily-counter contention

**CURRENT CODE / VERIFICATION GAP:** inspected Kotlin immediate set/worker batch does not implement RDP-57; repeated permission-denied retry and overlapping sync paths were identified in inspection. This is not measured quota exhaustion or a device-confirmed contention incident. The following is a deferred implementation contract, not production code.

- **Two distinct limits:** 20/50 events per business/day is a product SHARING limit; Firestore Spark quota is shared across the project/free database: 50,000 document reads/day, 20,000 writes/day, 20,000 deletes/day, reset around midnight Pacific. Entitlement limits do not reserve project quota. A newly shared event plus counter update normally requires two document writes, plus transaction/event/rules reads; retries/listeners/cleanup add work. Failed attempts are not all automatically successful/billable writes; rules-dependent reads and transaction re-reads must be accounted for. Client counters cannot know all other clients' remaining project quota and are not its authority.
- **No offline Firestore transaction:** first durable native capture, then a network/auth/business-gated sync opportunity. Offline UI/timer/reconnect must not spin remote retry loops. Queue retention continues while offline; age-expired rows are not uploaded later. Owner local capture/display continue independently within actual storage capacity, not an unlimited guarantee.
- **One owner/business drain:** use one coordinated native queue consumer/lease across immediate sync and WorkManager, stable event IDs and idempotent acknowledgement. Multiple authorized owner devices still require server transaction/rules correctness; a local mutex alone cannot enforce the global business limit. Process queued events sequentially or with a small approved bound, not 30 same-business transactions in parallel. Bound rows, time, reads/writes and attempts per run; yield and resume later.
- **Retry classification:** retry transient network/UNAVAILABLE/ABORTED with bounded exponential backoff + jitter. SDK transaction retries are already finite; do not multiply them by an unlimited outer loop. PERMISSION_DENIED and UNAUTHENTICATED pause for diagnosis/re-auth, not automatic deletion or a busy retry loop; known permanent malformed/provider failures remain visible without repeated sends. RESOURCE_EXHAUSTED/quota errors stop the run and set a durable cooldown; retry only at a later safe opportunity, informed by the error/possible quota-reset boundary. Do not retry every minute or promise the next attempt will succeed. Retention still expires all statuses while sync is paused.
- **Atomic counter remains required:** counter is PER BUSINESS, not one project-global counter. Timestamp + count() is rejected as strict limit enforcement: two clients can both observe remaining capacity and create concurrently; Firestore rules cannot perform an arbitrary collection aggregation count as a per-write invariant. Aggregation is server-only and adds reads. Optional bounded reconciliation is a separate approved scope, never permission to bypass/reset quota or replace RDP-57. Do not introduce sharded counters merely for a 20/50 limit; they complicate exact enforcement.
- **Daily boundary / replay:** use one approved server-trusted day definition; product day and Spark Pacific quota-reset day are separate. Source payment timestamps cannot backdate sharing allowance. Exact business timezone/reset field/rules contract remains an implementation prerequisite. A committed event is acknowledged once; an ambiguous acknowledgement is reconciled by stable event identity before any second increment. Retention deletes never decrement/replenish the daily counter.
- **Deletion/sync race:** cutoff applies on queue selection, before retry/write and during coordinated cleanup. Do not delete an actively leased row and permit a late callback to recreate it. Pause/settle in-flight work under the approved native/rules design; exclude expired work and reject resurrection/expiry extension. Exact immutable local/cloud retention anchors and cancellation/transaction races are blockers to resolve, not assumed solved by a timer. No invented dismissed transition or blanket DB wipe.
- **Capture and UI:** cleanup is lower-priority and quota-budgeted; quota failure never triggers local wipe or a paid upgrade of Firebase infrastructure. Show sharing paused/unavailable, pending retained items and last successful sync distinctly from customer payment failure. Payment Messages must show effective dates and a persistent AM/EN warning: all payment-message records expire after Free 7/Premium 14 days regardless of sharing/review status; unsent records may be irrecoverable. No exact-second/day cleanup promise for an offline/inactive client.
- **Future acceptance:** owner-run tests, only in an approved later task, cover offline backlog, two owner devices near 20/50, duplicate/ambiguous acknowledgement, aborted transactions, quota exhaustion/backoff, permission errors, daily reset and expiry during active sync. Verify no over-limit creates/double increments, no runaway retries or expired re-upload, clear UI, bounded costs and local capture continuity within storage limits. Step 2 remains current; no tests run here.


### 8.7 LATEST OWNER DECISION — request-first matching gate and employee request cap

**SETTLED PRODUCT DECISION / FUTURE POLICY TARGET, NOT CURRENT IMPLEMENTATION:**

1. Every valid owner payment is captured locally regardless of requests. If no eligible employee PaymentRequest matches, keep it **SQLite-only**; no Firestore PaymentEvent, no event sharing counter increment and no blind remote-send retry. Later matching is permitted only before payment retention expiry and under the approved request/claim validity window. Unmatched records also expire at Free 7/Premium 14 under RDP-44.
2. Each employee may have at most **3 concurrent active PaymentRequests**, for both Free/Premium. This is not 3 lifetime requests, 3 total requests per business or the 20/50 daily sharing quota. A fourth requires an existing request to cease being active through an authorized cancellation/resolution/expiry. Removing a request never deletes an actual payment or replenishes a used daily sharing counter. Exact active/terminal state mapping, cancellation races and server-enforced admission require Task 2/4/6 model/rules design; UI-only counting is insufficient.
3. Owner reads only bounded, business-scoped employee-safe request data with active-membership validation; compare against valid native incoming payments. Use the settled Task 6 amount/name/time matching contract and first-claim-wins exclusivity. Match candidate != payment confirmed (MASTER_GUIDE Task 7); preserve owner verification/conflict/status semantics, do not label a suggestion or server upload as final employee payment confirmation.
4. Before publication, owner Kotlin transaction revalidates business/tier/expiry/counter, deterministic event identity, request eligibility and authorized exclusive request/payment binding. Final publication must atomically preserve event/counter and claim exclusivity under the approved Tasks 6–8 contract; no employee PaymentEvent writer. Exact schemas/documents/verification ordering remain implementation prerequisites, not guessed fields or new paths. If request cancellation/expiry/another claim wins, do not publish an unmatched/unauthorized event. Duplicate reconciliation never increments again.
5. No circular dependency: matching cannot depend on first publishing all owner payments to Firestore and matching them there. Native local payments are the owner source; owner obtains scoped requests, performs the approved matching/review and publishes only eligible matches. No raw SMS/balance/account-number leakage or new Dart authoritative queue. Bounded request reads and lifecycle cancellation are included in the quota plan; 3 active requests reduces pressure but does not remove multi-device atomicity or project quota limits.
6. UI preserves independent axes: (a) native payment validity, (b) request/match/claim/owner verification, (c) per-payment actual sharing acknowledgement/pending/failure/local-only reason, (d) expiry. Global “መጋራት ለጊዜው ቆሟል” is a banner only; it never replaces already-shared versus unshared row labels or amounts. Unmatched local records show waiting-for-match, not failed customer payment or a fictional upload success. Exact durable status/reason fields are deferred to the model task; do not infer matching from notification age.
7. **CURRENT GAP / Step 2:** inspected immediate set/worker batch currently publishes without this request gate and does not implement RDP-57. Existing foreground regression remains the current code-inspection/device-verification checkpoint; success on that old path does NOT prove conformance to this owner-amended target. Future positive publication acceptance needs a pre-existing eligible matching request/exclusive binding and below-limit authorization; negative acceptance requires unmatched capture/local income with NO Firestore event/counter increment. No tests or Task 2/4/6/7/8 implementation start in this documentation task. Step 2 remains current; exact approved implementation scheduling is still required.

---

## 9. የሰራተኛ መዳረሻ ቃል ኪዳን (ሲተገበር)

| # | 📜 POLICY |
|---|---|
| **RDP-60** | **ሰራተኛ `PaymentEvent` አይጽፍም** — create/update/delete ፈቃድ አይኖረውም (Rule 22)። `PaymentRequest` እና `Claim` የራሳቸውን business-scoped rules ይከተሉ። Tasks 6–8 **business-scoped · active-membership-validated · employee-safe reads** ይተግብሩ፤ rules በቀላሉ "ማላላት" አይደለም |
| **RDP-61** | **ሰራተኛ SMS/notification አያነብም።** `READ_SMS` አይጠየቅም |
| **RDP-62** | የሰራተኛ መዳረሻ **በ*ንቁ* ንግዱ ብቻ የተወሰነ (scoped)** ይሁን። የቀድሞ ንግድ · ሌላ ንግድ — **በፍጹም** |
| **RDP-63** | ሰራተኛ የሚያየው **የተጸደቀ / የተረጋገጠ · ለሰራተኛ ደህና የሆነ** ውሂብ ብቻ ይሁን |
| **RDP-64** | ሰራተኛ **በፍጹም የማያየው**፦ ጥሬ payload · የባለቤቱ balance · ሙሉ account number · የሌላ ንግድ ውሂብ · የሌላ ሰራተኛ የግል መረጃ · ገደብ ያለፈ (local-only) ክፍያ |

---

## 10. 🔴 CURRENT GAPS — አዲስ ኮድ አይቅዳቸው

> 🚫 **እነዚህ የአሁኑ የኮድ ባህሪ ናቸው — POLICY አይደሉም።** ጥገናቸው **በራሱ የተፈቀደ task** ነው። በዚህ task ምንም አልተነካም።
> የቀድሞ gap መዝገብ ከ **2026-10-03 runtime/storage audit** ነው። የዚህ correction የcode-inspection መሠረት **`07e21d6bf8aab523dad5a5a010a3901f421dcdad`** ነው፤ ሁሉም audit claim በዚህ task እንደገና ተረጋግጧል ማለት አይደለም። Code inspection device verification አይደለም።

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
| **G19** | `connections` listener `LIMIT` የለውም | RDP-45b · Rule 20/21 |
| **G20** | Remote Config **ሞቷል** — `fetchAndActivate` / `setDefaultsAsync` በፕሮጀክቱ **የለም** → `getString()` ሁሌም ባዶ → hardcoded regex ብቻ። ደግሞ **signature ማረጋገጫ የለም** | PREMIUM_SPEC §4.6 |
| **G21** | deprecated Dart pipeline (§1.2) አሁንም በ repo ውስጥ አለ እና ሰነዶች ይጠቅሱታል | RDP-5 · RDP-7 |
| **G22** | የአሁኑ dismiss/ignore in-memory ብቻ ነው፤ persistent `dismissed` የለም። Eligible source states **UNRESOLVED** ናቸው፤ manual pending/processing dismissal remains unapproved; owner-authorized all-status age cleanup is a separate physical-delete policy (RDP-44) | RDP-35a · RDP-35b · RDP-40 |
| **G23** | 🔴 **የአማርኛ የባንክ መልዕክት አይነበብም።** regex ሁሉ እንግሊዝኛ ብቻ ነበር (ገቢ 2026-10-04 ተጨምሯል)። **የአማርኛ "ተልኳል" ናሙና ገና የለም** → የወጣ ገንዘብ **እንደ ገቢ ሊቆጠር** ይችላል | RDP-16 · Rule 5/6 |
| **G24** | **ያልታወቀ መልዕክት ጸጥ ብሎ ይደበቃል** — ባለቤቱ ክፍያ እንዳመለጠው አያውቅም | RDP-33 |
| **G25** | **ባንክ ማጣሪያ በ native listener የለም** — `TRUSTED_SENDERS` **ሁሉንም** ባንክ ይቀበላል → Free 2 / Premium 5 **አይፈጸምም** | RDP-58 · RDP-59 |
| **G26** | **ቋሚ ውድቀት 5× ይደገማል** — ከ10 ብር በታች ክፍያ `PERMISSION_DENIED` እየተመለሰ 5 ጊዜ ይላካል → repeated request/rules-dependent-read risk; rejected attempts are not automatically successful billed writes (§8.6) | RDP-40a · ህግ 12 |
| **G27** | **ሁለት local SQLite ፋይል** አሉ (`paybirr.db` Dart · `paybirr_native.db` Kotlin) → የልዩነት አደጋ | RDP-1 |

### 10.1 Listener/query lifecycle registry

ይህ **የlifecycle contract መዝገብ** ነው፤ current code እና POLICY TARGET ተለይተዋል። Source፦ `payment_messages_service.dart` · `firebase_service.dart` · `owner_local_ledger_service.dart` · `MainActivity.kt` · `NativePaymentDatabase.kt`። Device verification pending።

| Listener/query · ባለቤት | Scope / start | Stop / stale callback / error contract | Bound / current gap |
|---|---|---|---|
| `PaymentMessagesService` singleton — **current code** | `init(confirmedBusinessId)`፤ `businesses/{id}/paymentEvents`፣ `createdAt DESC` | `stop()` በlogout/reset፤ switch አሮጌውን cancel/clear፣ generation guard፤ `onError`/mapping failure empty emit፤ `dispose()` app-level permanent teardown ብቻ | `limit(20)` አለ፣ cursor pagination deferred፤ logout callers መገናኘት G18 ነው። Page መዘጋት shared singleton አይdispose |
| `FirebaseService.listenToOwnerConnections` / `listenToConnectionRequests` — **current code** | `connections`፤ ownerUid ወይም employeePhoneNumber + pending፣ `requestedAt DESC` | **POLICY TARGET:** subscriber የሚፈልገውን screen/session ብቻ ይያዝ፣ dispose/logout/identity switch ላይ cancel፣ stale results reject፣ `onError` mandatory | Current stream definitions `LIMIT` የላቸውም (G19)። Phone filter membership authorization አይተካም (G7) |
| Owner local ledger — **current one-shot queries** | `recentIncoming`/`todayTotals` → native owner scope `(businessId, authUid)` → SQLite | Firestore listener **አይደለም**። Platform error fail-closed empty/zero፣ sanitized log፣ native DB ይዘጋ። **POLICY TARGET:** logout/switch የዘገየ UI result አይቀበል | Incoming query limit 1–200፣ totals date-range/group aggregate፤ history cursor pagination ይቀራል (RDP-45b)። Local reads 0 Firestore reads |
| Owner business recovery — **current one-shot query** | `businesses.where(ownerId == uid).limit(1)`፣ local identity ሲጎድል | No permanent listener፤ server-confirmed identity ብቻ፣ offline recovery gate፣ ownership validation ግዴታ (RDP-10 · RDP-30) | `limit(1)`፤ local ownership check G8። Query filter ብቻ rules authorization አይተካም |
| `EntitlementsService` — **POLICY TARGET, Task 2** | አንድ `businesses/{confirmedId}` doc listener፤ RDP-46 fields | logout/role/business switch cancel+clear፣ stale callback reject፣ errors/missing/expired → Free (RDP-47) | አንድ doc/listener፣ duplicated premium streams የለም፤ G12–G14 ይቀራሉ |
| Owner-client retention cleanup — **POLICY TARGET, Task 2 persistence/retention integration** | Owner/business-only expired-event query፣ trusted age cutoff፣ `retentionDays` ከEntitlements | Session/logout/switch interruption stop/defer፣ rules validate every delete፣ retry later፣ capture never blocked | Bounded query/batches/cursors/work budgets፣ normal Spark reads/deletes፣ no managed TTL/Functions/Blaze (§7.3) |
| Employee shared-payment/status queries — **POLICY TARGET, Tasks 6–8** | Active business + rules-validated membership፣ employee-safe data ብቻ | Subscriber lifecycle cancel፣ logout/unpair/switch clear፣ generation guard፣ fail-closed `onError` | `LIMIT` + cursor pagination + entitlement history window፤ G15። Employee PaymentEvent write አይፈቀድ (RDP-60 … RDP-64) |

Registry review ውስጥ subscriber/caller ownership ያልተረጋገጠ ከሆነ **GAP** ሆኖ ይቀር። Session/background ለራሱ አዲስ Firestore listeners አያባዛ፤ Spark read cost ይጠበቅ (Rule 21/24)።

### 10.2 Current Step 2 device-verification contract

**Current stage: Step 2 — Device Verification.** ባለቤቱ ሥራውን እንደሠራና አሁን **በሙከራ ላይ** እንደሆነ ገልጿል። Implementation መኖሩን ከPASS ማስረጃ ለይ፤ ይህ correction የcurrent runtime path ሙሉ device verification አያጸድቅም። የሙከራ መጨረሻ ውጤት መመዝገብ ይቀራል።

**Next current-code regression checkpoints — unchanged below. OWNER-AMENDED future acceptance adds an eligible matched-request prerequisite (§8.7); an unmatched upload is a policy violation, not a target PASS.**

```
Foreground Telebirr SMS
-> Kotlin capture/parser
-> native SQLite
-> Firestore paymentEvents subcollection
-> owner dashboard
```

- Target-conformance prerequisite: eligible matching request/exclusive binding is present and verified under §8.7; this is not implemented by this task. Current code may still perform the old unmatched upload, which must be reported as a gap, not quietly approved.
- በተረጋገጠ owner/auth/business እና ትክክለኛ notification permission ላይ፣ ተፈቀደ incoming Telebirr payment ከsharing limit በታች ይሞከር። ይህ task ሙከራውን **አያስኬድም**።
- PASS evidence፦ target device/Android version · tested build/commit · permission/auth/business preconditions · capture/parser result · SQLite row · exact `businesses/{businessId}/paymentEvents/{referenceId}` document · owner dashboard amount/status ይመዝገቡ። Money = integer minor units፤ duplicate አይደለም፣ cross-business leak የለም። Raw SMS/owner balance/account በlogs/report አይገለጡ።
- Owner dashboard ከlocal ledger ስለሚያነብ፣ **dashboard መታየት ብቻ Firestore sync ማስረጃ አይደለም**። SQLite፣ server doc እና UI የተለያዩ checkpoints ናቸው።
- የቀድሞ የከፊል ሙከራ መዝገቦች አይሰረዙም፤ current build ሙሉ path እንደPASS አይተኩ። Failure/blocked checkpoint በግልጽ ይጻፍ፣ Step 2 ይቀጥል።
- Killed-app · restart · Doze · offline→online · lease recovery የተለያዩ **CURRENT VERIFICATION GAPS** ናቸው። Foreground PASS እነዚህን አያረጋግጥም። Step 3–5 በዚህ documentation task አይጀመሩም።

### 10.3 Gap-to-Step/Task ownership map

ይህ **routing ብቻ** ነው፣ አዲስ task ፈቃድ/የStep መሻገር አይደለም። የcurrent status ስልጣን PROGRESS ነው። የማይታወቅ ትክክለኛ task ስም አይፈጠር፤ Step 2 ጥገናዎች በራሳቸው የተፈቀደ scope ይሠሩ።

| Gap IDs | ተጠያቂ Step/Task | የሚዘጋው ማስረጃ |
|---|---|---|
| G1, G8, G9, G18 | Step 2 — identity/logout/channel/listener corrections፣ separately approved | Valid owner/business binding፣ logout/switch stop+clear፣ stale callbacks denied፣ native channel parity |
| G4, G5, G6, G26 | Step 2 — separately approved sync-recovery/capture corrections | Lease recovery only before retention age፣ no destructive wipe፣ all-status age cleanup coordination፣ permanent/transient failures ተለይተው ይያዙ፤ Q-D3 የlease መለኪያ |
| RDP-42 physical Firestore cleanup implementation gap (§7.3) | Step 4 / Task 2 persistence/retention፣ matching rules work in a separate approved scope | Server-authenticated age፣ bounded owner-client deletes፣ premature/cross-business deny፣ Spark quota budget/retry፣ no local UI cascade delete |
| G2, G3, G10, G11, G12, G13, G14, G25 | Step 4 / Task 2 — persistence/entitlements (PREMIUM_SPEC §4.1/§10.3)፣ Task 6 atomic-write integration | Business-field entitlements + rules parity፣ atomic event/counter validation፣ local-only status፣ settled D26 cleanup፤ Task 4/7/8 consumers ይከተሉ |
| G7, G15 | Step 4 / Tasks 6–8፣ corresponding rules scope | Business isolation · active membership · employee-safe reads፣ employee PaymentEvent writes denied |
| G16, G23, G24 | Step 3 — Parser Truth፤ recorded Step 2 parser/unknown-message corrections በተፈቀደ scope | Telebirr/CBE V1 · AM/EN incoming/outgoing samples፣ unresolved records visible without counting confirmed income |
| G19 | Step 2 lifecycle review፣ Step 4 / Task 8 listener integration | Bounded connections queries፣ subscriber cancellation/onError፣ privacy-safe scope |
| G20 | Step 4 / Task 9 — Remote Config regex | Fetch/activate፣ signature/version checks፣ safe fallback፣ no unverified remote regex |
| G17 | Step 5 — Delete account (MASTER_GUIDE §5.6.1) | Owner-approved deletion scope (Q-D4)፣ server/local/auth effects ተለይተው ይረጋገጡ |
| G21, G27 | Q-D1/Q-D11 — approved legacy cleanup፣ implementation work ከፈቃድ በኋላ | One authoritative native DB፣ caller/data review before physical removal |
| G22 | Recorded owner-local UI work፣ eligible source-state decision እስኪገለጽ blocked | No invented dismiss transition፣ no pending/processing dismissal/deletion |

### 10.4 Runtime/storage Definition of Done

እነዚህ **acceptance criteria ናቸው፣ completed checkboxes አይደሉም**። ይህ documentation correction runtime work አልጨረሰም።

- [ ] Current code · settled policy · implementation detail · target-device evidence በግልጽ ተለይተዋል፤ no blanket killed-app/restart/Doze guarantee።
- [ ] Valid owner/auth/business/permission checks፣ `(businessId, authUid)` isolation፣ logout/switch ላይ capture/sync/listeners ይቆማሉ፣ stale callbacks/results ይውደቁ።
- [ ] Successful parse → durable native insertion → authorized sync፤ duplicate የለም፣ integer money፣ unresolved/dead-letter በራሱ confirmed income አይቆጠር።
- [ ] Processing lease recovery በapproved parameter ተሠርቷል/ተፈትኗል፤ unexpired pending/processing/failed do not disappear on failure፣ expired all-status rows stop sync and are cleaned safely፣ no manual pending/processing dismiss or destructive wipe።
- [ ] Client/rules ከ`subscriptionTier` + `premiumExpiresAt` የተስማሙ entitlements፣ atomic PaymentEvent/counter write rules validation፣ free/premium/expired/over-limit paths፣ no Cloud Functions/Blaze dependency።
- [ ] D26 real DELETE under owner-amended all-status age eligibility፣ 10,000 hard cap with explicit under-age capacity handling፣ background VACUUM፣ LIMIT+pagination፣ no heavy UI/startup cleanup።
- [ ] Firestore Free 7/Premium 14 **physical deletion** በbounded owner-client cleanup፣ trusted server age + independent delete rules፣ Spark quota budget/backoff፣ no expired re-upload፣ no paid infrastructure፣ capture unaffected፣ no local UI cascade delete፤ timing limitation በግልጽ ተመዝግቧል (RDP-42 · §7.3)።
- [ ] Registry listener/query owner · scope · start/stop · cancellation · onError · stale-result guard · bounds/cost ተረጋግጠዋል፤ employee-safe membership reads እና no PaymentEvent employee writes።
- [ ] Clear cache ከclear storage/data/uninstall ተለይቷል፤ exact SDK cache behavior በtarget device ተመዝግቧል፤ local-only loss/recovery limits ለተጠቃሚው ግልጽ ናቸው።
- [ ] Current Step 2 contract ሙሉ checkpoint evidence ተመዝግቧል፤ untested/blocked paths በግልጽ ቀርበዋል። Runtime completion በdocumentation/code inspection ብቻ አይታወጅ።

---

## 11. የባለቤቱን ፈቃድ የሚፈልጉ ውሳኔዎች

> ☐ = ያልተፈታ ፈቃድ/implementation detail፤ ☑ = CLOSED። የጸኑ ውሳኔዎች **አይከፈቱም**። Open row የሚያግደው ያንን ያልተፈታ ዝርዝር ብቻ ነው፣ ከዚህ በፊት የጸደቀ ህግን አይደግምም።

| # | ጥያቄ | ለምን አሁን መወሰን አያስፈልግም ግን መመዝገብ አለበት | ☐ |
|---|---|---|---|
| **Q-D1** | deprecated Dart pipeline (§1.2 — ≈2,000 መስመር) **ይሰረዝ?** | ህግ 4፦ መሰረዝ ፈቃድ ይፈልጋል። እስከዚያ RDP-6 ይጠብቀዋል | ☐ |
| **Q-D2** | OPEN — logout ከተቀመጡ መዝገቦች ዳግም የsync ማስነሻ/recovery UX ዝርዝር | ተመሳሳይ `(businessId, authUid)`፣ valid owner authorization እና no cross-tenant reassignment **የጸኑ ናቸው** (RDP-27 · RDP-30 · RDP-31)፤ የresumption workflow ብቻ ይቀራል | ☐ |
| **Q-D3** | OPEN — `processing` lease duration/recovery parameter | **Implementation detail**፣ አዲስ product decision አይደለም። RDP-37 recovery ጸንቷል፤ RDP-38 መሠረት በapproved sync-recovery task ተመርጦ በtarget device ይፈተን | ☐ |
| **Q-D4** | OPEN — Delete-account የAuth/Firestore/local data ትክክለኛ deletion scope እና approved mechanism | MASTER_GUIDE §5.6.1 መሠረት አስፈላጊ ነው፤ አሁን `allow delete: if false` አለ። ያልተፈቀደ rules ለውጥ/Cloud Functions/Blaze አይጨመር (RDP-4) | ☐ |
| **Q-D5** | **CLOSED — RDP-64 approved** | MASTER_GUIDE §1.3.2 የemployee privacy ድንበር ስልጣን ነው፤ truncated-prompt artifact አዲስ ውሳኔ አይሆንም | ☑ |
| **Q-D6** | **CLOSED by D19 — `isPremium` legacy** | Callers **እና rules** ወደ`subscriptionTier` + `premiumExpiresAt` ከተሰደዱ በኋላ ብቻ legacy usage ይቋረጥ። **Physical field deletion የowner ፈቃድ ይፈልጋል**፤ በዚህ task አይሰረዝ (RDP-46) | ☑ |
| **Q-D7** | **CLOSED — CBE V1 requirement** | Free Telebirr+CBE እና Premium 5 banks የጸና ውሳኔ ነው። Step 3 ያረጋግጠው/ይተግብረው፣ V1 ይግባ ወይስ አይግባ ብሎ አይከፍተው (G16) | ☑ |
| **Q-D8** | **CLOSED — employee-safe reads, no PaymentEvent writes** | Tasks 6–8 **business-scoped · active-membership-validated · employee-safe reads** ይተግብሩ። Rule 22/RDP-60 owner-only PaymentEvent writes ይጠበቁ፤ simply "loosening rules" አይደለም | ☑ |
| **Q-D9** | **CLOSED — D26 remains settled** | D26 DELETE/cap/VACUUM/pagination mechanics stay settled. Latest owner amendment: Free 7/Premium 14 age cleanup includes ALL statuses; no pending/processing/failed retention exemption. Exact timestamps/race/capacity handling are implementation details (§7) | ☑ |
| **Q-D10** | OPEN — masked `sender_account` column ትክክለኛ schema/migration ፈቃድ | MASTER_GUIDE §5.3.1 የowner የmasked-account ጥያቄን ይመዘግባል፤ product request አይከፈት። Exact column/migration ፈቃድና crash-safe implementation ግን ይቀራሉ፤ ሙሉ account number ለemployee አይጋራ (RDP-64) | ☐ |
| **Q-D11** | OPEN — legacy Dart SQLite **physical file/data disposition** | RDP-1 አንድ authoritative native queue ብቻ ይወስናል፤ ሁለት authoritative DB ይኖሩ የሚል ጥያቄ አይከፈት። Q-D1 የcode removal ፈቃድ ጋር በአንድ cleanup review ይያዝ፣ ግን የlegacy local data/file አያያዝ እስኪጸድቅ አይdelete | ☐ |

---

**Future owner Payment History UI:** [architecture/impact specification](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md#payment-history-ui-architecture-and-impact-specification) — filtering/status/totals contract only; no implementation or Step 2 advancement.

## 12. የዚህ ሰነድ ጥገና

1. **አዲስ runtime/storage ህግ ሲወሰን** → እዚህ `RDP-n` ሆኖ ይጨመር (ነባር ቁጥር **አይቀየርም፣ አይደገምም**)
2. **GAP ሲስተካከል** → §10 ላይ ያለው ረድፍ ✅ ተብሎ ይመለከት። **አይሰረዝም** — ታሪኩ ይጠቅማል
3. **ውሳኔ ሲሰጥ** → §11 ላይ `☐` → `☑` + ውሳኔው ይጻፍ
4. 🚫 **አዲስ runtime/storage `.md` ፋይል አይፈጠር** — ይህን አዘምን። (114-ፋይል ችግሩ እንዴት እንደተፈጠረ አትርሳ)
5. ሁኔታ (status) እዚህ **አይመዘገብም** → [`PROGRESS.md`](PROGRESS.md)

---

**ማጠቃለያ፦** Valid owner/auth/business/permission requirements፣ የተሳካ incoming-payment parsing እና durable local insertion ሲኖሩ፣ ባለቤቱ በlocal ledger ላይ የተቀመጠውን ክፍያ ከsync ነጻ ማየት ይችላል — በተፈቀደ retention ውስጥ። **Clear storage/data ወይም uninstall local-only records ሊያጠፋ ይችላል**፤ Firestore recovery **በserver የቀሩትን** ብቻ ይመልሳል። RDP-42 መሠረት Free 7/Premium 14 ቀን ያለፉ Firestore docs በowner-client cleanup በእውነት ይሰረዙ፤ ይህ local UI cascade-delete አይደለም፣ local D26 ግን በራሱ ይሠራ። `dead_letter` በራሱ confirmed income አይደለም። Employee የሚያየው የተፈቀደ · membership-scoped · employee-safe የተጋራ ውሂብ ብቻ ነው፤ PaymentEvent አይጽፍም። Raw SMS መሳሪያውን አይለቅም። D26 ጸንቷል፣ Step 2 የአሁኑ ደረጃ ነው፤ **device verification remains pending**።
