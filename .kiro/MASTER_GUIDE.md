# PayBirr — MASTER GUIDE

**ተዘጋጀበት ቀን:** 2026-09-21
**ሁኔታ:** ACTIVE — ይህ ከዚህ ቀን በኋላ **ብቸኛው** የፕሮጀክት መመሪያ ነው
**የሚተካቸው:** `archive/COMPLETE_PROJECT_STATUS.md`, `archive/WHERE_WE_ARE.md` (ሁለቱም 2026-09-12 ላይ ቆመዋል)
**ምንጭ:** 114 `.md` ፋይሎች በ `.kiro/` + የ codebase ቀጥተኛ ምርመራ

---

> ## 📂 የሰነዶች ካርታ — በአጭሩ
>
> | ፋይል | ለምን |
> |---|---|
> | 🧭 **[`AI_CONTEXT.md`](AI_CONTEXT.md)** | **ለ AI የሚለጠፍ ማዘዣ።** ትዕዛዝ ከመስጠት በፊት ይለጠፋል |
> | 📍 **[`PROGRESS.md`](PROGRESS.md)** | **የት ደረስን።** የመጨረሻው ረድፍ = አሁን ያለንበት |
> | 📘 **`MASTER_GUIDE.md`** (ይህ) | ሁኔታ · ቅደም ተከተል · ውሳኔዎች · ህጎች |
> | ⚙️ **[`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md)** | **runtime · storage · sync · online/offline · identity · clear-data · recovery · retention** |
> | 💎 **[`PREMIUM_SPEC.md`](PREMIUM_SPEC.md)** | ፕሪሚየም በየ task ውስጥ የሚሰራ |
> | 📁 **[`work/`](work/)** | የየ task ዝርዝር ሪፖርት — አንድ task = አንድ ፋይል |

---

## 0. ይህን ሰነድ እንዴት መጠቀም

### 0.1 ለምን ተሰራ

በ `.kiro/` ውስጥ 114 markdown ፋይሎች (~1.3 MB) አሉ። እነሱ እርስ በርስ **ይጋጫሉ**። ብዙዎቹ "100% COMPLETE" ይላሉ ግን የሚገልጹት አርክቴክቸር ቆይቶ ተትቷል። አንድ ሰው (ወይም AI agent) ያንን ክምር አንብቦ ትክክለኛውን ሁኔታ ማወቅ አይችልም።

ይህ ሰነድ ያንን ይፈታል፦ **ምን ተሰራ፣ አሁን የት ነን፣ በቀጣይ ምን ይሰራል** — በአንድ ቦታ፣ ግጭቶቹ ተለይተው።

### 0.2 የሰነዶች ስልጣን ቅደም ተከተል (Authority Order)

ሁለት ሰነዶች ሲጋጩ፣ በዚህ ቅደም ተከተል እመን፦

| ደረጃ | ምንጭ | ለምን |
|---|---|---|
| — | **የ codebase እራሱ** (`lib/`, `android/`, `firestore.rules`) | **ማስረጃ ብቻ።** "አሁን ምን ይሆናል" ይነግራል፣ "ምን *መሆን አለበት*" ግን አይነግራም። ሲጋጩ ኮዱን እመን — ግን ግጭቱን እንደ **GAP** መዝግብ፣ የአሁኑን bug ህግ አታድርገው |
| 1 | **ይህ ሰነድ** (`MASTER_GUIDE.md`) | የምርት ውሳኔ ስልጣን |
| 2 | **[`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md)** | runtime · storage · synchronization · online/offline · identity lifecycle · clear-data · uninstall · recovery · retention |
| 3 | **[`PREMIUM_SPEC.md`](PREMIUM_SPEC.md)** | ፕሪሚየም/entitlements — በየ task ውስጥ የሚሰራ |
| 4 | `PAYBIRR_RULES.md` | ህጎቹ — ግን §6.2 ያሉትን ስህተቶች አስተካክል |
| 5 | `documentation/future_reference/ONLINE_GATED_ARCHITECTURE.md` | ታሪካዊ የአርክቴክቸር ውሳኔ |
| 6 | `task_specs/*` | የ requirements ምንጭ |
| 7 | ሌሎች ሁሉ | ታሪካዊ ማስረጃ ብቻ |

> 📍 **[`PROGRESS.md`](PROGRESS.md) የ"አሁን የት ደረስን" ብቸኛው ስልጣን ነው።** የመጨረሻው ረድፍ = አሁን ያለንበት።

### 0.3 ⚠️ የማይታመኑ ሰነዶች (Stale / Superseded)

እነዚህን **እንደ አሁናዊ እውነት አትውሰድ**፦

| ፋይል | ችግሩ |
|---|---|
| `archive/COMPLETE_PROJECT_STATUS.md` | "98%" ይላል፤ የሚገልጸው pointer/offline-first አርክቴክቸር ተትቷል |
| `archive/WHERE_WE_ARE.md` | ተመሳሳይ፤ ደግሞ የፋይል መንገዶቹ ተሳስተዋል (`reviews/` ይላል፣ በ`completed/` ነው) |
| `README.md` | FCM push ለ V1 ቃል ይገባል — አርክቴክቸሩ ግን FCM ወደ V2 አስተላልፎታል |
| `rejected_attempts/*` | በስሙ እንደሚያሳየው — የተጣሉ ሙከራዎች |
| `archive/*` | ታሪክ ብቻ |
| `future_reference/KOTLIN_SYNC_ARCHITECTURE.md` | offline-first businessId ይመክራል — ተከልክሏል |
| `completed_fixes/STEP1_TEST_RESULTS.md` | 13/13 አለፈ ይላል፣ ግን የሚፈትነው የተሰረዘ Cloud Functions ኮድ ነው |

---

## 1. ምርቱ ምንድን ነው

### 1.1 ዋና ሀሳብ

በኢትዮጵያ ሱቆች ውስጥ የ Telebirr/ባንክ ክፍያ SMS የሚደርሰው **በባለቤቱ ስልክ ብቻ** ነው። ሰራተኛው ደንበኛው ከፈለ አልከፈለ ማወቅ አይችልም፤ ደጋግሞ ባለቤቱን ይጠይቃል።

PayBirr ያንን የመገናኛ ችግር ይፈታል፦ የባለቤቱ ስልክ SMS ን ያነባል → ያረጋግጣል → ለተገናኙ ሰራተኞች ያጋራል።

### 1.2 ወሰን — ምን **አይደለም** (Scope Guard)

> 🔴 **ይህ ህግ ተደራዳሪ አይደለም።** PayBirr **wallet አይደለም፣ payment gateway አይደለም፣ processor አይደለም።**
> ገንዘብ አያንቀሳቅስም፣ አያስቀምጥም፣ አያስተላልፍም። **notification reader + verification platform** ብቻ ነው።

ይህ ለ compliance ብቻ ሳይሆን ለ App Store ማጽደቅም ወሳኝ ነው። ማንኛውም "ክፍያ ላክ" ባህሪ ምርቱን ወደ ሌላ ምድብ ይቀይረዋል።

### 1.3 ሁለቱ ተጠቃሚዎች

#### 1.3.1 ባለቤት (Owner)
- SMS/notification permission **የሚጠይቀው እሱ ብቻ**
- PaymentEvent **የሚፈጥረው እሱ ብቻ** (Rule 22)
- ሰራተኛ ይጨምራል/ይቀንሳል፣ claims ያጸድቃል፣ premium ያስተዳድራል

#### 1.3.2 ሰራተኛ (Employee)
- SMS **በፍጹም አያነብም** — `READ_SMS` አይጠይቅም
- PaymentRequest እና Claim ብቻ ይፈጥራል
- የባለቤቱን balance፣ ሙሉ account number፣ raw payload **በፍጹም አያይም**

### 1.4 ⚠️ Free vs Premium — ያልተፈታ ግጭት

ሶስት ሰነዶች ሶስት የተለያየ ቁጥር ይሰጣሉ፦

| ምንጭ | Free ሰራተኞች | Premium ሰራተኞች |
|---|---|---|
| `README.md` | 2 | ያልተገደበ |
| `PREMIUM_VS_FREE_FEATURES.md` | 1 | 2 |
| `VERSION_2_FUTURE_FEATURES.md` | 2 | 4 |

**እርምጃ:** አንዱን ምረጥ፣ ሌሎቹን አስተካክል። (ምክር፦ `PREMIUM_VS_FREE_FEATURES.md` — በጣም የቅርብ ጊዜ እና ዝርዝር ነው።)

የተቀሩት Premium ልዩነቶች (ተስማምተዋል)፦ 20 vs 50 ክፍያ/ቀን፣ 7 vs 14 ቀን ታሪክ፣ Telebirr+CBE vs +Awash/BOA (4 ባንኮች — ባለቤቱ 2026-11-03፣ Dashen ወጥቷል → `O95`)፣ 299 ብር/ወር።

---

## 2. አርክቴክቸር

### 2.1 የንብርብሮች ካርታ

```
ባንክ/Telebirr SMS
      ↓
[Kotlin] PaybirrNotificationListenerService   ← የመተግበሪያው ሞት ይተርፋል
      ↓  sanitize → isTrustedSender → currency+verb filter (~90% ይጥላል)
[Kotlin] NativePaymentParser
      ↓
[Kotlin] NativePaymentDatabase (SQLite)       ← ብቸኛው offline queue
      ↓
[Kotlin] FirestoreSyncWorker (WorkManager)    ← batch, backoff, idempotent
      ↓
   Firestore
      ↓  scoped realtime listeners
[Dart] የሰራተኛ መሳሪያ UI
```

**ወሳኝ ነጥብ:** Kotlin **ሙሉ** background ስራውን ይይዛል። Dart passive UI ነው። ይህ የቀድሞውን Dart `Timer.periodic` polling **ይተካል** — battery 5-10% → <1%።

### 2.2 ✅ የተወሰኑ ውሳኔዎች (Settled)

| ውሳኔ | ከምን ተመረጠ | ለምን |
|---|---|---|
| **Firestore transport** (FCM አይደለም) | FCM-only፣ hybrid | FCM best-effort ነው፤ ታሪክ የለውም። FCM → V2 (100+ ንግዶች ሲደርስ) |
| **ONLINE-GATED business creation** | offline-first + client ID + rollback | offline-first phantom businessId ይፈጥር ነበር |
| **Direct `where('ownerId'==uid)` recovery** | `owners/{uid}` pointer docs | pointer composite index ይፈልግ ነበር፤ በመጀመሪያ query ይሰበር ነበር |
| **Native Kotlin WorkManager** | Dart `Timer.periodic` | Dart isolate backgrounded ሲሆን ይሞታል |
| **`user.uid` primary identifier** | ስልክ ቁጥር | ስልክ display/matching ብቻ |
| **Firestore PBKDF2 PIN verifier** | local-only PIN፣ Cloud Functions | local bypassable፤ Functions Blaze ይፈልጋል |
| **Explicit Claim flow** | amount+time matching | concurrency ውስጥ ambiguous ነው |
| **No Cloud Functions in V1** | — | Spark (free) tier ላይ መቆየት |

> 🔒 **የባለቤቱ ውሳኔ (2026-10-16) — ከላይ ያሉትን "FCM → V2" እና "No Cloud Functions in V1" ይቀይራል፦** V1 ላይ **Blaze + Cloud Functions + FCM** አፑ ተዘግቶ ሳለ ለሰራተኛው ማሳወቂያ ለመላክ ብቻ፣ እና **(ሐ)** አፑ ሲከፈት ያመለጡ ውጤቶችን ማሳየት። Firestore realtime የ V1 ዋና transport ሆኖ ይቀራል። ቅድመ ሁኔታ፦ Blaze ምዝገባ በባለቤቱ · spend cap + $1 budget alert + maxInstances ከመጀመሪያው ቀን። ጥሬ SMS በ push በፍጹም አይላክም (ህግ 11)። ከ Task 6 በኋላ ይሰራል → `O53` · `O52`

### 2.3 🔴 ያልተፈቱ አርክቴክቸር ግጭቶች

> እነዚህ **ከማንኛውም አዲስ ኮድ በፊት** መፈታት አለባቸው። አሁን ሁለት ተቃራኒ አርክቴክቸሮች በአንድ ጊዜ በሰነድ ውስጥ አሉ።
> 👉 **ውሳኔ ለመስጠት፦ [§5.0 DECISION SHEET](#50--decision-sheet--ሁሉም-ግጭቶች-በአንድ-ቦታ) → D1–D6**

#### 2.3.1 Offline-first vs Online-gated ← **ትልቁ**

- `KOTLIN_SYNC_ARCHITECTURE.md` + `POINTER_DOCUMENT_ARCHITECTURE.md`: "Write Local → Schedule Sync"፣ ወዲያውኑ local commit
- `ONLINE_GATED_ARCHITECTURE.md`: ያ ትክክል አይደለም፣ **ተከልክሏል**፤ server confirmation (`!isFromCache`) ያስፈልጋል

`ONLINE_GATED_IMPLEMENTATION_SUMMARY.md` እንደሚለው ~280 መስመር (65%) ተሰርዟል — `businessIdConfirmed` flag እና አምስት sync_queue handlers። **ስለዚህ የ Sep 12 "Pointer Architecture 100% COMPLETE" ብስራት ጊዜው አልፎበታል።**

**ውጤት:** `archive/WHERE_WE_ARE.md` የሚዘረዝራቸው 8 test scenarios ውስጥ ብዙዎቹ (offline registration + rollback፣ pointer crash recovery፣ reconciliation) አሁን **ትርጉም የላቸውም**።

#### 2.3.2 የ Firestore path

- top-level `/payment_events/{id}` — `KOTLIN_SYNC_ARCHITECTURE.md`, `ARCHITECTURE_DECISION_FCM_VS_FIRESTORE.md`
- subcollection `businesses/{businessId}/paymentEvents/{refId}` — `SCALABILITY_ARCHITECTURE.md`, Rule 18

**የኮዱ እውነታ:** `lib/services/payment_messages_service.dart` **top-level `payment_events`** ይጠቀማል → **Rule 18 (Business Isolation) ይጥሳል**።

#### 2.3.3 Business schema — `employees[]` array

- `ONLINE_GATED_ARCHITECTURE.md`: flat business doc፣ `employees` array የለም
- `FINAL_ARCHITECTURE.md` (`isActiveEmployee()` rule) + `FIREBASE_SETUP_INSTRUCTIONS.md`: `businesses.employees[]` ያስፈልጋል
- `SCALABILITY_ARCHITECTURE.md` Rule 17: nested arrays **የተከለከሉ ናቸው**

ሶስቱም በአንድ ጊዜ እውነት መሆን አይችሉም።

#### 2.3.4 Offline startup

- `FINAL_ARCHITECTURE.md`: ከ cache ሙሉ offline startup ዋስትና
- `ONLINE_GATED_ARCHITECTURE.md`: cache ባዶ ከሆነ `NETWORK_REQUIRED_FOR_RECOVERY` — ተጠቃሚው ይታገዳል

#### 2.3.5 `moveEventsToFailed()` / failed_events

- `NATIVE_WORKMANAGER_ARCHITECTURE.md`: የ Rule 2 ዋና ዘዴ
- `ONLINE_GATED_ARCHITECTURE.md`: ከተወገዱት ዘዴዎች መካከል ተዘርዝሯል

`ROLLBACK_SAFETY_SYSTEM_RESTORED.md` ይህ handler ሲሰረዝ runtime `MissingPluginException` እንዳመጣ ይመዘግባል። **ትምህርት:** safety system አትሰርዝ።

---

## 3. እስካሁን የተሰራው

### 3.1 Phase 1 — Security & Foundation ✅

| ንዑስ ተግባር | ሁኔታ | ዝርዝር |
|---|---|---|
| PIN encryption | ✅ | `flutter_secure_storage` + hardware keystore፣ progressive backoff/lockout |
| PIN verifier | ✅ | Firestore PBKDF2-HMAC-SHA256፣ 10,000 iterations፣ 32-byte per-user salt፣ constant-time compare |
| Input validation | ✅ | `InputValidator` — 15+ method፣ XSS prevention |
| Error handling | ✅ | `ErrorHandler` + `GlobalErrorHandler` (403 → wipe role/business → RoleSelection) |
| Firestore rules | ✅ | 19 KB፣ business isolation፣ Rule 22 owner-only writes |

### 3.2 Phase 2 — Employee Connection ✅

Owner→employee invitation flow (Xender-አይነት)፣ realtime stream listeners፣ name sync፣ amount validation (10–50K ETB)፣ XSS sanitization።

### 3.3 Task 1.1–1.3 — Parsers ✅

- `ParseStatus`, `ReferenceType`, `ParsedPaymentNotification` models
- `TelebirrParser` (541 መስመር)፣ `CbeParser` (455 መስመር)፣ `BankNotificationParser` interface
- 108–124 unit tests ያልፋሉ (ሰነዶች ይለያያሉ)
- Reference priority: bank ref > CBE v2 receipt hash > deterministic `FALLBACK_{provider}_{amount}_{sender}_{balance}`

#### 3.3.1 ⚠️ የ parser ማረጋገጫ ግጭት

| ምንጭ | Telebirr | CBE |
|---|---|---|
| `SUB_TASK_1.4.8_SESSION_2026-09-05.md` | ✅ በእውነተኛ SMS ተረጋግጧል | 🟡 በከፊል |
| `archive/COMPLETE_PROJECT_STATUS.md` | 🟡 በከፊል | 🟡 በከፊል |
| **የኮዱ header (`telebirr_parser.dart`)** | ❌ **"NOT verified against real samples"** | 🟡 "2 real samples" |

**ኮዱን እመን።** Telebirr regex በእውነተኛ SMS አልተረጋገጠም ወይም header ጊዜው አልፎበታል — በእጅ ማረጋገጥ ያስፈልጋል። ይህ የጠፉ ክፍያዎች ~90% ተጠርጣሪ ምክንያት ነው (`TELEBIRR_SMS_SAMPLE_NEEDED.md`)።

### 3.4 Task 1.4 — Capture Pipeline

#### 3.4.1 የንዑስ ተግባራት ሂሳብ

| # | ተግባር | ሁኔታ |
|---|---|---|
| 1.4.1 | Architecture design (Amharic spec) | ✅ COMPLETE |
| 1.4.2 | Parsers (Telebirr, CBE, models) | ✅ COMPLETE |
| 1.4.3 | LocalDatabase (SQLite) | ✅ COMPLETE |
| 1.4.4 | SyncQueue service | ✅ COMPLETE |
| 1.4.5 | Kotlin↔Dart integration | ✅ CLOSED (2026-09-03) |
| 1.4.6 | Testing | 🟡 ~50% — unit ✅, integration ❌ |
| 1.4.7 | Documentation | 🟡 ~70% — Dartdoc ይቀራል |
| 1.4.8 | Real device testing | 🟡 foreground ✅ (በእውነተኛ ገንዘብ)፣ killed-app ❌ |
| 1.4.9 | Rule 22 + daily limits + race fix | ✅ COMPLETE |
| 1.4.10 | Deterministic businessId (Directives 1-6) | ✅ ተብሏል — ግን §2.3.1 ተመልከት |
| 1.4.11 | Pointer document architecture | ⚠️ **ተተክቷል** በ online-gated |

#### 3.4.2 የተገኙ እና የተስተካከሉ ጉድለቶች

`TRUSTED_PACKAGES` ሙሉ የ SMS መንገዱን ይዘጋ ነበር → ተወግዶ በ content filter ተተካ። `bool _isSyncing` race → `_activeSyncFuture`። Concurrent `processQueue()` → `_Mutex`። Poison-pill queue → 3-retry dead-letter። Samsung bidi marks sender ID ያበላሹ ነበር። Telebirr outgoing transfers እንደ ገቢ ይቆጠሩ ነበር → `ParseStatus.notIncomingPayment`።

**Sender spoofing** (ከሁሉ የከፋው)፦ `.contains("CBE")` **"MACBETH"** ይቀበል ነበር፤ `.contains("127")` **"9812700"** ይቀበል ነበር። አሁን strict `^127(\s*\(\d+\s+.*messages?\))?$` regex — "Scam 127 Support" ይከለክላል።

#### 3.4.3 ❌ ያልተስተካከሉ

- `background_notification_handler.dart` **`TelebirrParser`/`CBEParser` አያስገባም** → background parsing null ይመልሳል
- Duplicate/fallback reference-ID collision በመሳሪያ ላይ ታይቷል
- ስም የሌላቸው CBE credits በዝምታ ይጣላሉ (fail-closed)

### 3.5 የ Security ማጠናከሪያ መዝገብ ✅

- Startup validation → deleted/deactivated users **ይጠረጋሉ** (degrade አይደለም)
- Firebase በ notification service ውስጥ ይጀመራል፤ authenticated user ከሌለ SMS ይጣላል
- Payment events በ **`(businessId, authUid)` dual key**፤ `auth_uid NOT NULL`
- Tenant isolation: `_verifyAuthorizationForSync()` — auth != null, role == owner, queued businessId == current, queued authUid == current
- Hardcoded salt `paybirr_secure_salt_2026` **ተወግዷል** (false security)
- Firestore rules: client `pinHash` write ይከለክላል፤ `user_security` algorithm/iterations ይገድባል፤ delete ይከለክላል
- **Race condition fix:** 30 offline SMS በአንድ ጊዜ ሲመሳሰሉ ሁሉም counter=0 አንብበው የ20/ቀን ገደብ ያልፉ ነበር → atomic `WriteBatch`/Transaction

### 3.6 📋 የተረጋገጠ vs የተባለ (Verified vs Claimed)

> ይህ ሠንጠረዥ በዚህ ሰነድ ውስጥ **በጣም ወሳኙ** ነው።

| ስራ | ማስረጃ |
|---|---|
| Parser unit tests | ✅ **ተረጋግጧል** — በእውነት ተሂደዋል (108–124 አልፈዋል) |
| Foreground SMS capture | ✅ **ተረጋግጧል** — በእውነተኛ ገንዘብ በመሳሪያ ላይ (2026-09-05) |
| Firestore rules deploy (Rule 22) | ✅ የ deploy output ተጠቅሷል |
| Kotlin filters | 🟡 code inspection ብቻ — execution አይደለም |
| Tenant isolation refactor | 📋 **"Testing Status: PENDING, Production Ready: NO"** |
| Online-gated refactor | 📋 compile-level ብቻ |
| Pointer architecture | 📋 "100% implementation" — device-test checkbox **ሁሉም ባዶ** |
| Headless isolate | 📋 ~600 መስመር ተጽፎ **በፍጹም አልተሄደም** (Gradle timeout) |
| PIN PBKDF2 | 📋 "COMPLETE (pending production testing)" |
| Daily limits (server-side) | 📋 deployed ተብሏል፤ 100-sync load test **አልተሰራም** |

**ማጠቃለያ:** የተጻፈው ኮድ ብዙ ነው። የተረጋገጠው በጣም ትንሽ ነው።

---

## 4. አሁን የት ነን

### 4.1 እውነተኛው ሁኔታ

`archive/COMPLETE_PROJECT_STATUS.md` **98%** ይላል። ያ አሳሳች ነው። ትክክለኛው ምስል፦

```
Infrastructure (capture → parse → queue → sync)   ████████████████░░░░  ~80% ተጽፎ፣ ~35% ተረጋግጦ
Security & auth foundation                        ██████████████████░░  ~90%
ዋናው ምርት (request → match → claim → verify)       ██░░░░░░░░░░░░░░░░░░  ~10%
Deployment & device verification                  ██░░░░░░░░░░░░░░░░░░  ~10%
Launch readiness (onboarding, legal, store)       ░░░░░░░░░░░░░░░░░░░░   0%
```

### 4.2 🔴 ያልተሰራው ዋናው ነገር

> `archive/COMPLETE_PROJECT_STATUS.md` በትክክል "NOT STARTED" ይላቸዋል — ግን እነሱ **ምርቱ እራሱ** መሆናቸውን አያጎላም።

| Task | ምን | ለምን ወሳኝ |
|---|---|---|
| **Task 2** | PaymentRequest + PaymentEvent models | `lib/models/` **ሙሉ በሙሉ ባዶ ነው** |
| **Task 4** | Employee payment request form | ሰራተኛው ክፍያ መጠየቅ አይችልም |
| **Task 6** | Matching + atomic claims | implemented ✅ · owner phone test 2026-11-05 (one employee; 2-employee test pending `O105`) → [STEP4-TASK6 §8c](work/STEP4-TASK6.md) |
| **Task 7** | Owner verification UI | ⏸️ V2 (owner 2026-11-05) — V1 shows only the review reason → [STEP4-TASK6 §8c](work/STEP4-TASK6.md) |
| **Task 8** | Status updates / notifications | ሰራተኛው ውጤት አያይም |
| **Task 9** | Remote Config regex | ባንክ ቅርጸት ሲቀይር app update ይጠብቃል → ክፍያ ይጠፋል |

**ያለ እነዚህ ምርቱ አይሰራም።** አሁን ያለው SMS ያነባል እና ያመሳስላል — ግን የ owner↔employee ትብብሩ፣ ማለትም የ PayBirr ምክንያተ-ህልውና፣ የለም።

### 4.3 የ Codebase ሁኔታ

| ንብርብር | መጠን | ማስታወሻ |
|---|---|---|
| Dart | 155 ፋይል | `lib/services/` = 7,645 መስመር |
| Kotlin | 10 ፋይል | `NativePaymentDatabase.kt` = 634 መስመር |
| Tests | 6 ፋይል / 4,268 መስመር | 1,754 መስመሩ parser tests |
| `firestore.rules` | 19,429 B (Sep 19) | በቅርብ ተቀይሯል |
| **`functions/`** | **ባዶ** | Cloud Function የለም |
| **`lib/models/`** | **ባዶ** | shared model layer የለም |
| **`lib/examples/`** | **ባዶ** | ይሰረዝ |

#### 4.3.1 የተገኙ የመዋቅር ችግሮች

- `payment_limit_exceeded_sheet.dart` (379 መስመር UI widget) **በ `services/` ውስጥ** ተቀምጧል
- `dio` **እና** `http` ሁለቱም dependencies ናቸው — አንዱን ምረጥ
- `otp_verification_screen.dart` / `otp_dialog.dart` **ሁለቴ** አሉ (root + `login/`)
- `lib/core/core/app_colors.dart` — directory ስም ተደግሟል
- `shared_transaction_service.dart` በ `employee_screens/` ውስጥ ነው፣ በ `services/` መሆን ነበረበት
- Repo root ውስጥ `hs_err_pid16508.log` (JVM crash dump)፣ `firebase-debug.log` — `.gitignore` ይግቡ
- `.env` (107 B) አለ — በ git ውስጥ አለመሆኑን **አረጋግጥ**

### 4.4 ⚠️ ያልተመዘገበ ስራ (Uncommitted)

**19 ፋይል ተቀይሯል + 1 ተሰርዟል፣ 609 ጭማሪ / 510 ቅናሽ፣ ምንም አልተዘጋጀም (staged)።**

ትኩረቱ **auth/PIN flow** ላይ ነው፦

| ፋይል | መስመር |
|---|---|
| `lib/services/firebase_service.dart` | 168 |
| `lib/auth_screens/login/otp_verification_screen.dart` | 116 |
| `lib/shared/more/security/change_pin_page.dart` | 104 |
| `android/.../FirestoreSyncWorker.kt` | 53 |
| `lib/auth_screens/login/login_page.dart` | 58 |
| `lib/services/app_session.dart` | 48 |
| `lib/services/pin_service.dart` | 46 |

**🔴 አደጋ:** ይህ ስራ **በ `.kiro` ውስጥ በየትኛውም ሰነድ አልተገለጸም**። ሰነዶቹ Sep 12 ላይ ቆመዋል፤ የመጨረሻው commit Sep 21 ነው። **ከዘጠኝ ቀን ስራ ማንም አያውቀውም።**

### 4.5 🚧 አጋጆች (Blockers)

1. **Gradle `assembleDebug` timeout (180s)** → APK የለም → የ headless isolate ኮድ **በፍጹም አልተሄደም**
2. **`owners` collection Firestore rules አልተዘረጉም** — ግን online-gated pointer docs unused ስላደረገ፣ **ይህ አሁን ላያስፈልግ ይችላል** (ውሳኔ ይፈልጋል)
3. **`functions/` ባዶ** → FCM push ለሰራተኞች የማይቻል (Blaze plan ደግሞ ያስፈልጋል)
4. 🔴 **Background ክራሽ loop** — ባለቤቱ እንደዘገበው አፑ ከጀርባ **ደጋግሞ ይወድቃል**፣ እና `clear data` ወይም `uninstall` ካልተደረገ **አይቆምም**። ይህ የ Android ባህሪ ነው፦ `NotificationListenerService` ወድቆ Android እንደገና ያስነሳዋል → እንደገና ይወድቃል → loop። **Step 2 (device verification) ላይ የመጀመሪያው የሚመረመር ነገር ይህ ነው።** ህጉ፦ §6.1.1 C1

---

## 5. በቀጣይ የሚሰራው

> ይህ ቅደም ተከተል ሆን ተብሎ ነው። ደረጃ ሳትዘል ሂድ።

> 🗂️ **ከዚህ ውጭ የተገኙ ስራዎች መዝገብ** → [work/SIDE_TASKS.md](work/SIDE_TASKS.md) · [work/QUICK_TASKS.md](work/QUICK_TASKS.md)

> ### 💎 በሁሉም Step ላይ የሚሰራ ህግ — PREMIUM
>
> **ፕሪሚየም ለብቻው የሚሰራ task አይደለም።** በየ task ውስጥ አብሮ ይሰራል። ለብቻው ከተሰራ **አፍርሶ መገንባት** ይሆናል።
>
> እያንዳንዱ Step ስር 💎 ምልክት ታያለህ — ያ በዚያ task ውስጥ መሰራት ያለበትን premium ክፍል ያሳያል።
> **ሙሉ ዝርዝሩ፦ [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md)** — ይህ MASTER_GUIDE ምልክት ብቻ ያደርጋል፣ ዝርዝሩ እዚያ ነው።
>
> 🔴 **ማንኛውም task "COMPLETE" የሚባለው [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §8 Definition of Done ካሟላ በኋላ ብቻ ነው።**
> ቋሚ ቁጥር (`20`, `50`, `7`, `14`, `2`) በቀጥታ መጻፍ **የተከለከለ ነው** — `entitlements` ይነበብ።

### 5.0 📋 DECISION SHEET — ሁሉም ግጭቶች በአንድ ቦታ

> **ይህ ክፍል ከማንኛውም ኮድ በፊት ይሞላ።** በሰነዱ ውስጥ የተበተኑት ግጭቶች ሁሉ እዚህ ተሰብስበዋል።
> እያንዳንዱን ወስኑ → `ውሳኔ` አምድ ላይ ጻፉ → `☐` ን `☑` አድርጉ → የተነኩትን ፋይሎች አስተካክሉ።
>
> 🔧 = technical (ምክሩን ማጽደቅ ብቻ) | 💼 = business (**የእርስዎ ውሳኔ ነው**)

#### 5.0.A አርክቴክቸር (6) — ዝርዝሩ §2.3

| # | | ጉዳይ | አማራጮች | ምክር | ውሳኔ | ☐ |
|---|---|---|---|---|---|---|
| D1 | 🔧 | Business creation | offline-first vs **online-gated** | **online-gated** — የመጨረሻው ውሳኔ ነው | **online-gated** — ተወስኗል 2026-09-27 | ☑ |
| D2 | 🔧 | Firestore path | top-level `/payment_events/` vs subcollection | **`businesses/{businessId}/paymentEvents/{refId}`** — Rule 18 | **subcollection** — ተቀበልኩ | ☑ |
| D3 | 🔧 | `employees[]` schema | array በ business doc vs subcollection | **subcollection** — Rule 17 nested arrays ይከለክላል። `isActiveEmployee()` rule ይጻፍ | **subcollection** — ተቀበልኩ | ☑ |
| D4 | 🔧 | Offline startup | ከ cache ሙሉ startup vs `NETWORK_REQUIRED` | **`NETWORK_REQUIRED`** — ከ D1 ይከተላል | **NETWORK_REQUIRED** | ☑ |
| D5 | 🔧 | `moveEventsToFailed()` | ይቆይ vs ይሰረዝ | **ይቆይ** — ሲሰረዝ `MissingPluginException` አምጥቷል | **ይቆይ** | ☑ |
| D6 | 🔧 | `owners/{uid}` pointer | ይቆይ vs ይወገድ | **ይወገድ** — online-gated `where('ownerId'==uid)` ይጠቀማል። ➜ rules deploy አያስፈልግም | **ይወገድ** → **2026-12-01 ባለቤቱ፦ ይቆይ** (ምዝገባ እና rules ይጠቀሙበታል — [STEP4-TASK9.5](work/STEP4-TASK9.5.md)) | ☑ |

#### 5.0.B ቁጥሮች (5) — ዝርዝሩ §6.3 እና §1.4

| # | | ጉዳይ | ተቃራኒ እሴቶች | ምክር | ውሳኔ | ☐ |
|---|---|---|---|---|---|---|
| D7 | 🔧 | Max amount/transaction | 50,000 / 100,000 / 1,000,000 ETB | **50,000** — Rule 25፣ retail focus | **50,000 ETB** | ☑ |
| D8 | 🔧 | Telebirr parser cap | 50,000 vs 1,000,000 | **50,000** — ከ D7 ጋር ይመሳሰል | **50,000 ETB** | ☑ |
| D9 | 💼 | Free ሰራተኞች | 1 vs 2 | **1** | **1** — ተወስኗል 2026-09-23 | ☑ |
| D10 | 💼 | Premium ሰራተኞች | 2 / 4 / unlimited | **2** | **2** — ተወስኗል 2026-09-23 | ☑ |
| D11 | 🔧 | businessId regex | `{20,28}` vs exactly 20 | **`^[A-Za-z0-9]{20}$`** — Firestore auto-ID 20 ነው (28 የ Auth UID ነው፣ አሁን decoupled) | **^[A-Za-z0-9]{20}$** | ☑ |
| D26 | 🔧 | Local SQLite expired | `is_expired=1` ምልክት ብቻ (አሁን) vs **እውነተኛ DELETE** | **DELETE + hard cap 10,000 ረድፍ + VACUUM** — አለበለዚያ ጠረጴዛው ለዘለዓለም ያድጋል → SPEC §10.2, P10 | **DELETE + VACUUM — SETTLED (2026-09-27)** | ☑ |

> ✅ **D26 DELETE/cap/VACUUM/pagination mechanics remain settled. LATEST OWNER AMENDMENT:** Free 7/Premium 14 age retention physically deletes ALL payment-record statuses, including unshared pending/processing/failed/review; the earlier status exemption is superseded. No account/business/identity/settings deletion; exact cutoff/race/capacity handling and Payment Messages warning → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §7 · §8.6።

> ✅ **FINAL OWNER DECISION — Firestore:** Free PaymentEvents ከ7 ቀን፣ Premium ከ14 ቀን በኋላ **physical delete** በbounded owner-client cleanup፤ no managed TTL/Functions/Blaze/paid cleanup infrastructure። Local SQLite D26 የተለየ ነው፤ cloud delete local UI አይcascade-delete → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §7.3።

> 🧭 **D27 — ተወስኗል (2026-10-01፣ ባለቤቱ ለAB ወክሏል) — ለወደፊት Task 6/7 (አሁን አይሰራም፣ ማንም AI አይዝለለው):** የባለቤቱ ገቢ ክፍያ **መጀመሪያ በስልክ SQLite ብቻ** (local ledger)። ወደ Firestore `paymentEvents` የሚሰቀለው **ከሰራተኛ ጥያቄ ጋር የተገናኘ ወይም ባለቤቱ በእጁ "አስተላልፍ" ያለው** ብቻ። የግል/ያልተገናኙ ክፍያዎች አይሰቀሉም። ምክንያት፦ ግላዊነት (rules update/delete ይከለክላል — አንዴ የተሰቀለ አይመለስም) · 20/50 ኮታ ለተላለፉ ብቻ መቁጠር አለበት · የ Firestore ወጪ። ክፍያ ሲደርስና internet ሲጠፋ "ዳታ ያብሩ" ማሳወቂያ። ወደፊት፦ የተመሰጠረ በፈቃድ ምትኬ (ስልክ ቢጠፋ)። **`firestore.rules` አይላላም። የአሁኑን Kotlin sync (FirestoreSyncWorker) መቀየር = የተለየ በባለቤቱ የጸደቀ Task።** ዝርዝር፦ [work/STEP2-TASK_OWNER_LOCAL_TOTALS.md](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md) §ውሳኔ D27

#### 5.0.C የሰነድ ጥገና (4) — ውሳኔ አይፈልጉም፣ ስራ ብቻ። ዝርዝሩ §6.2

| # | ስራ | ፋይል | ☐ |
|---|---|---|---|
| D12 | Rule 25 ሁለቴ አለ → ሁለተኛው (መስመር 724) **Rule 27** ይሁን | `PAYBIRR_RULES.md` | ☑ |
| D13 | Rule 3 ምሳሌ: `timestamp` አውጣ፣ `COMPOSITE_` → `FALLBACK_` | `PAYBIRR_RULES.md` | ☑ |
| D14 | 3 የተሳሳቱ መንገዶች አስተካክል (`task_specs/`, `reviews/`) | `PAYBIRR_RULES.md` | ☑ |
| D15 | ያልተጠቀሙ enum (`missingReference`, `unsupportedProvider`) — ተጠቀም ወይም አጥፋ | `parse_status.dart` | ☑ |

#### 5.0.D የኮድ ጥገና (2)

| # | ስራ | ፋይል | ☐ |
|---|---|---|---|
| D16 | Rule 18 ጥሰት — path ወደ D2 ውሳኔ ቀይር | `lib/services/payment_messages_service.dart` | ☑ [work/STEP2-TASK_D16.md](work/STEP2-TASK_D16.md) |
| D17 | Parser imports የሉም → background parse null ይመልሳል | `lib/services/background_notification_handler.dart` | ☑ |

#### 5.0.E 💎 Premium (3) — ዝርዝሩ [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md)

| # | | ጉዳይ | ተቃራኒ ሁኔታ | ምክር | ውሳኔ | ☐ |
|---|---|---|---|---|---|---|
| D18 | 🔧 | **ሁለት limit ስርዓት** | `firestore.rules` 20/50 **በቀን** vs `payment_limit_service` 25/60 **በ window** | **rules ይቆይ**፣ ሁለተኛው ይሰረዝ → SPEC §9 P1–P5 | **rules ይቆይ** | ☑ |
| D19 | 🔧 | **ሶስት premium flag** | `users/{uid}.isPremium` vs `businesses/{id}.subscriptionTier` vs `AppSession` | **`businesses/{businessId}.subscriptionTier` ብቻ** → SPEC §2.2 | **subscriptionTier ብቻ** | ☑ |
| D20 | 💼 | V1 premium ባህሪያት | Manual entry / Export / Advanced reports — V1 ወይስ V2? | **ሁሉም ወደ V2** — V1 በ*መጠን* ብቻ ይለያይ → SPEC §5.3 (D21–D23) | **ሁሉም V2 — V1 ላይ አይሰራም**። ተወስኗል 2026-09-23 | ☑ |

> ✅ **የተወሰኑ (2026-09-23):** D9=1 · D10=2 · D20=V2 · D21–D23=V2 · D24=2 · D25=grandfather
> 🔢 **የጸኑ ቁጥሮች፦** Free **20/ቀን · 7 ቀን · 1 ሰራተኛ · 2 ባንክ** ፣ Premium **50/ቀን · 14 ቀን · 2 ሰራተኛ · 5 ባንክ**

> `PREMIUM_SPEC.md` ተጨማሪ D21–D25 ይዟል — **ሁሉም ተወስነዋል** ☑

#### 5.0.F ከውሳኔ በኋላ የሚደረግ ጽዳት

- [x] `KOTLIN_SYNC_ARCHITECTURE.md`, `POINTER_DOCUMENT_ARCHITECTURE.md`, `FINAL_ARCHITECTURE.md` → `archive/`
- [x] `COMPLETE_PROJECT_STATUS.md`, `WHERE_WE_ARE.md` → `archive/` (2026-10-14፣ `git mv` — አልተሰረዙም) → [work/STEP2-TASK_KIRO_ROOT_CLEANUP.md](work/STEP2-TASK_KIRO_ROOT_CLEANUP.md)
- [ ] `TEST_SCENARIOS.md` — 8ቱ scenarios አሻሽል (3ቱ በ D1 ምክንያት ትርጉም የላቸውም)
- [ ] `README.md` — FCM ቃል አስተካክል (V1 = Firestore listeners)
- [x] `lib/examples/` (ባዶ) ሰርዝ፣ `hs_err_pid*.log` + `firebase-debug.log` → `.gitignore`
- [ ] `.env` በ git ውስጥ **አለመሆኑን** አረጋግጥ

### 5.1 Step 0 — ማጽዳት እና መወሰን (½ ቀን)

> 💎 **Premium:** D21–D25 ወስን (V1 vs V2 ክፍፍል፣ expiry ባህሪ) → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §5.3, §6.1

#### 5.1.1 ያልተመዘገበውን ስራ ጨርስ
19ቱን ፋይል **commit አድርግ ወይም ጣል**። አሁን ባለበት ሁኔታ ማንኛውም ቀጣይ ስራ በማይታወቅ መሰረት ላይ ይቀመጣል።

#### 5.1.2 ውሳኔዎቹን ስጥ
**§5.0 DECISION SHEET ሙላ** — 17ቱ ውሳኔዎች በሙሉ። ሁለቱ ብቻ (D9, D10) የንግድ ውሳኔ ናቸው፤ የተቀሩት ምክሩን ማጽደቅ ብቻ ነው።

#### 5.1.3 ጽዳቱን ስራ
§5.0.C, §5.0.D, §5.0.F ተመልከት — የሰነድ ጥገና፣ የኮድ ጥገና፣ archive።

#### 5.1.4 Commit
ውሳኔዎቹን እና ጽዳቱን በአንድ commit ዝጋ። ከዚህ በኋላ ብቻ ወደ Step 1 ሂድ።

### 5.2 Step 1 — Build & Deploy (½ ቀን)

> 💎 **Premium:** `firestore.rules` የዕለት ገደብ (20/50) **server-side** ያስፈጽም → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §3

- [ ] 1. **Gradle timeout ፍታ** — `gradle.properties` ውስጥ heap ጨምር፣ `hs_err_pid*.log` ተመልከት (⏸️ deferred)
- [ ] 2. `flutter build apk --debug` → APK (⏸️ deferred)
- [x] 3. `firebase deploy --only firestore:rules` (✅ already deployed — 397 lines match)
- [~] 4. Rules Playground: owner allow / employee deny / cross-business deny (⚠️ simulator error line 244)

### 5.3 Step 2 — Device Verification (1 ቀን)

የ **capture pipeline** ን አረጋግጥ — ይህ ያለ ማረጋገጫ ሁሉም ነገር ግምት ነው፦

> ⚙️ **የሚጠበቀው runtime ባህሪ (offline · sync ሁኔታ · logout · clear-data · retention) በ [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) ላይ ነው።** ፈተና ሲወድቅ፦ §10 CURRENT GAPS ተመልከት — ምናልባት የታወቀ ጉድለት ነው። 🚫 ጉድለቶቹን እንደ ትክክለኛ ባህሪ አትቅዳቸው።

> 🔴 **ከሁሉም በፊት፦ የ ክራሽ loop ችግር።** ባለቤቱ እንደዘገበው አፑ ከጀርባ ደጋግሞ ይወድቃል እና clear data/uninstall ካልተደረገ አይቆምም። **ይህ ከማንኛውም ሌላ ፈተና በፊት ይመርመር።**
>
> ```
> adb logcat -b crash          ← የክራሹን stack trace ያሳያል
> adb logcat | grep -i paybirr
> ```
> ተጠርጣሪዎች፦ `NotificationListenerService.onNotificationPosted()` · WorkManager `doWork()` · background isolate entry · Firestore listener ያለ `onError`።
> ህጉ፦ §6.1.1 **C1** — ሁሉም background callback try/catch ውስጥ፣ ባዶ catch ግን አይሁን።

- [~] ⏸️ **ክራሽ loop — በአሁኑ build አልተደገመም** (13 ደቂቃ logcat፤ NotificationListenerService ሲሠራ ታይቷል፤ FirestoreSyncWorker path ገና አልተፈተነም። Crash ተመልሶ ከመጣ ምርመራው ይቀጥላል) → [DEFERRED_TASKS](DEFERRED_TASKS.md) #3
- ✅ **Removed from Recent apps (swipe-away)** → new real Telebirr SMS captured; payment displayed after reopening → [device results](work/STEP2-TASK_DEVICE_VERIFICATION_SUMMARY.md). Recorded 2026-10-06; owner reconfirmed 2026-10-13. Not Android Force stop
- ✅ **Offline SMS → LOCAL capture/display** → [source-filter work](work/STEP2-TASK_SMS_SOURCE_FILTER_PRIVACY.md) §6. Recorded 2026-10-07. Separate from offline→online worker test
- ✅ **Phone restart → LOCAL capture/display** → same source-filter work document §6
- ✅ **Screen off → LOCAL capture/display** — owner explicitly confirmed 2026-10-13 at 15:27
- [ ] **Doze survival** — screen-off capture passed; controlled Doze test deferred → [DEFERRED_TASKS](DEFERRED_TASKS.md) #6
- ✅ **Ordinary junk SMS rejection** ("500 አበድረኝ" not counted as payment) — owner report 2026-10-12. Scoped junk-text test only; not proof of all sender-spoofing protection
- ✅ **Missing-reference test** — reference-less copied payment text not counted as valid income; locally stored with MISSING_REFERENCE. Owner log 2026-10-13 callback 103. Not full dead-letter/retry lifecycle PASS
- ✅ **O2 — Ledger signal package fix** → [SIDE_TASKS Completed](work/SIDE_TASKS.md) and PROGRESS 2026-10-11. Owner build/device result at 7a2f01a: UI_LEDGER_SIGNAL_SENT + UI_LEDGER_SIGNAL_FORWARDED, callback=210
- [x] **Offline → online worker execution** — deferred to Task 6 matching/authorized publication; owner decision 2026-10-13 at 15:45 → [DEFERRED_TASKS](DEFERRED_TASKS.md) #5 · ✅ owner phone test 2026-11-03 → [STEP4-TASK6 §7r](work/STEP4-TASK6.md)
- [x] **1 ETB rejection + local retention** — deferred with online sync tests → [DEFERRED_TASKS](DEFERRED_TASKS.md) #5 · ✅ owner phone test 2026-11-03 → [STEP4-TASK6 §7r](work/STEP4-TASK6.md)
- [ ] **Mixed valid/rejected queue** — deferred → [DEFERRED_TASKS](DEFERRED_TASKS.md) #6
- [ ] **Duplicate reference collision** and grouped/reposted-notification dedup — not established by latest tests → [DEFERRED_TASKS](DEFERRED_TASKS.md) #6
- [ ] **24-hour battery measurement** — not measured → [DEFERRED_TASKS](DEFERRED_TASKS.md) #6
- [ ] **Outstanding Firestore path/cloud and logout listener/default-SMS-app regressions** — scoped gaps remain; local capture PASS does not verify them → [DEFERRED_TASKS](DEFERRED_TASKS.md) #6

> **Confirmed local device results reconciled into MASTER_GUIDE.** Remaining Step 2 tests owner-deferred; no full Step 2 PASS or release readiness. Next authorized work: §5.4 Step 3 — Parser Truth (read existing samples/parsers; request missing Amharic outgoing sample only; do not repeat completed local tests). O3/D27 unmatched-payment upload gap not fixed. Owner authorized continuing to §5.4 on 2026-10-13.

#### 5.3.1 ከስልክ ፈተና የተገኙ ጥገናዎች (ባለቤቱ 2026-10-03/04)

> ሙሉ ዝርዝር + ሥር መሠረት → [work/STEP2-TASK_OWNER_LOCAL_TOTALS.md](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md)። **እዚህ ያለው ዝርዝር እንዳይረሳ ብቻ ነው።**

| ቅድሚያ | ጥገና | ለምን | የት |
|---|---|---|---|
| 🔴 | **የአማርኛ SMS parser** | regex **እንግሊዝኛ ብቻ** ነበር → የአማርኛ ክፍያ አይቆጠርም። የአማርኛ **"ተልኳል"** ናሙና **ገና የለም** | §5.4 ቁ.0 · `NativePaymentParser.kt` |
| 🔴 | **"ያልታወቀ መልዕክት" ማሳወቂያ** | መልዕክት ሳይነበብ **ዝም ይጣላል** — ባለቤቱ ገንዘብ እንደጠፋ አያውቅም። ይህ የሁሉም parser ጉድለት **መፈለጊያ** ነው | `PaybirrNotificationListenerService.kt` + UI |
| 🔴 | **ከ10 ብር በታች 5× retry** | `PERMISSION_DENIED` እየተመለሰ 5 ጊዜ ይደገማል → waste/retry/rules-read risk; not every denied attempt is a successful billed write. Bounded retry + per-business atomic counter contract → RUNTIME_DATA_POLICY §8.6 (ህግ 12) | `FirestoreSyncManager.kt` |
| 🟠 | **"ሰርዝ" ዘላቂ መሆን** | Manual dismissed source states **UNRESOLVED**; no early pending/processing dismissal. All-status 7/14-day automatic cleanup is separately owner-approved. Transition አትፍጠር → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §6.1 | `NativePaymentDatabase.kt` |
| 🟠 | **Home ወዲያው መታደስ** | አሁን ገጽ ሲከፈት/በየ1 ደቂቃ። native→Dart event ያስፈልጋል | `MainActivity.kt` + `today_payments_page.dart` |
| 🟠 | **ባንክ ማጣሪያ በ listener** | `TRUSTED_SENDERS` **ሁሉንም** ባንክ ይቀበላል → ነፃ 2 / Premium 5 **አይፈጸምም** (ህግ 13 — ቁጥር ከ `entitlements`) | `PaybirrNotificationListenerService.kt` |
| ✅ | **አካውንት ቁጥር** `2519****7951` — **ሥራ B3 ተሰርቷል** | B3 ተተግብሯል፤ ባለቤቱ በእውነተኛ **አዲስ** Telebirr SMS ላይ በስልክ አረጋግጧል። SQLite **v8** nullable `sender_account` migration — ነባር ረድፎች `null` ሆነው ይቀራሉ | local-only — ወደ Firestore **አይላክም** → [work/STEP2-TASK_OWNER_LOCAL_TOTALS.md](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md) |
| 🟡 | **ሁለት local DB** | Dart `paybirr.db` እና Kotlin `paybirr_native.db` — ልዩነት አደጋ | ውሳኔ ይፈልጋል |
| 🟡 | **`smart_auth` KGP ማስጠንቀቂያ** | አሁን ይሰራል፤ የወደፊት Flutter ላይ build ያቆማል | plugin upgrade |


### 5.4 Step 3 — Parser Truth (½ ቀን)

> 💎 **Premium:** እዚህ የምታገኘው regex ወደ Task 9 (Remote Config) ይሄዳል → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.6

- [x] **Task 0 — የአማርኛ Telebirr ገቢ ጥገና (ይህ ክፍል ብቻ)** → [ዝርዝር](work/STEP3-TASK0.md)

0. 🔴 **አማርኛ** — ቴሌብር በተጠቃሚው ቋንቋ ይልካል። ሁሉም regex እንግሊዝኛ ብቻ ነበር። ገቢ ተጨምሯል (ናሙና 2026-10-04)፤ **የአማርኛ "ተልኳል" ናሙና ገና የለም** → ያ እስኪገኝ outgoing ማወቂያ እንግሊዝኛ ብቻ ነው
1. **እውነተኛ Telebirr SMS ናሙናዎች ሰብስብ** (ቢያንስ 5፣ የተለያዩ ቅርጾች፣ አማርኛ + እንግሊዝኛ)
2. Regex ን በእነሱ ላይ ፈትን
3. `background_notification_handler.dart` **parser imports አስተካክል** (አሁን null ይመልሳል)
4. የ parser header comments ከእውነታው ጋር አስማማ

- [ ] **CBE (Free) — native capture** (አሁን ሆን ተብሎ ጠፍቷል) — ከ part C እና ከማጭበርበር ቡድኑ (O41/O40/O17/O4/O93) በኋላ → [SIDE_TASKS `O94`](work/SIDE_TASKS.md)
- [ ] **Premium ባንኮች — Awash + BOA** (ባለቤቱ 2026-11-03፤ Dashen ወጥቷል) — ከ CBE በኋላ፣ ከ Task 9 በፊት → [SIDE_TASKS `O95`](work/SIDE_TASKS.md)

### 5.5 Step 4 — ዋናውን ምርት ስራ (3–4 ሳምንት) 🔴

> **ይህ እውነተኛው ቀሪ ስራ ነው።**

#### 5.5.1 Task 2 — Models & persistence

> 💎 **Premium — ፕሪሚየም እዚህ ይወለዳል 🔴** `Entitlements` model + `EntitlementsService` እዚህ ይገንባ። ከዚህ በኋላ ያለው **ሁሉም** task ይህን ያነባል → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.1
`lib/models/` ባዶ ነው። `PaymentRequest`, `PaymentEvent`, `Claim` ፍጠር። Money = `int` minor units። Doc ID = `referenceId` (idempotency)። 30-ደቂቃ TTL።
- [x] **Models & EntitlementsService (`Entitlements`, `PaymentRequest`, `PaymentEvent`, `Claim` + unit tests — ✅ ባለቤቱ አረጋግጧል 2026-10-15፦ `flutter test` 9/9 · `flutter analyze` 0 issues)** → [ዝርዝር](work/STEP4-TASK2.md)  ·  ⚠️ **ክፍት ዕዳ፦** `EntitlementsService.init()` ሲገባ አይጠራም → 📋 ኮድ ተጽፏል 2026-10-15፣ የስልክ ፈተና ይጠበቃል (`O44` → [ዝርዝር](work/STEP4-TASK_ENTITLEMENTS_SESSION_START.md)) · የ model parse ውድቀት ያለ log ይጠፋል (`O45`) → [SIDE_TASKS](work/SIDE_TASKS.md)
- [ ] **Persistence/retention prerequisites:** Entitlements-driven Free 7/Premium 14 all-status local deletion, D26 cap/VACUUM, bounded owner-client Firestore cleanup and safe sync/expiry coordination — [runtime contract](RUNTIME_DATA_POLICY.md) §7 · §8.6 · §8.7; no TTL/Functions/Blaze.
- [ ] **History data prerequisites before Task 10:** scoped native range/cursor reads, full-range integer aggregates, validity/direction/dedup, canonical time and separate matching/sharing/review fields — [exact UI data blockers and phases](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md#payment-history-ui-architecture-and-impact-specification) §12 · §14 · §20–22. Backend prerequisites only; do not start the future UI early.
- [ ] **Separate clocks:** PaymentRequest 30-minute expiry is not PaymentEvent sharing expiry; active-request admission/cancellation state contract must support the owner-set 3-request cap — [request contract](RUNTIME_DATA_POLICY.md) §8.7.  ·  📋 ሰርቨር ክፍል ኮድ ተጽፏል 2026-10-19 (emulator 23/23፣ ስልክ/deploy ገና) → [ዝርዝር](work/STEP4-TASK_O52_PART2.md)

#### 5.5.2 Task 4 — Employee request form

> 💎 **Premium:** `dailyPaymentLimit` ያንብብ — ቀሪ ቦታ አመልካች + ገደብ ሲደርስ submit መዝጋት → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.2
Amount ግዴታ (10–50K)፣ customer name አማራጭ፣ XSS sanitize፣ owner-confirm dialog (`EMPLOYEE_VERIFICATION_UX.md`)።
- [x] **Task 4 — Employee request form + P7/P8 employee limit (Free=1, Premium=2) fix (✅ ባለቤቱ አረጋግጧል 2026-10-15፦ `flutter analyze` + `flutter test` ሰርተዋል)** → [ዝርዝር](work/STEP4-TASK4.md)  ·  ⚠️ **ክፍት ዕዳ፦** ተመሳሳዩ 2/4 ገደብ በ `owner_dashboard_page` · `today_payments_page` እንዳለ ነው = D9 መታለፊያ (`O43`) — 📋 2026-10-16 ኮድ ተጽፏል (Entitlements 1/2)፣ የስልክ ፈተና ይጠበቃል → [ዝርዝር](work/STEP4-TASK4.md#o43)
- [ ] **የዕለት ገደቡ ቆጣሪ (የዚህ task ሁለተኛ አጋማሽ — ገና አይሰራም):** ቁጥሩ ከ `Entitlements` (20/50) ይነበባል ✅ ግን የተጠቀመው ቁጥር ከ `PaymentLimitService.activeCount` ይመጣል፣ እና `initialize()` ከየትም አይጠራም → `used` **ሁሌም 0** → ገደብ ሲደርስ submit አይዘጋም፣ "14/20 ዛሬ" banner አይታይም። ደግሞ ሁለት የተለያዩ ቁጥሮች በአንድ ጊዜ ይሰራሉ (`Entitlements` 20/50 vs `PaymentLimitService` 25/60) → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.2 "ገደብ ሲደርስ submit መዝጋት" ይጠይቃል · `O36` · `R3` · `O38`. **Task 6 ይህን ይወርሳል** — ሳይስተካከል "client limit = server rule limit" (§4.3) አይሳካም። · **2026-11-12:** የባለቤቱ ቆጣሪ 📋 → [Task 4 B](work/STEP4-TASK4.md#task4b) · ሰራተኛው → `O125`
> 🔒 **የባለቤቱ የመጨረሻ ውሳኔ (2026-10-16) — የሰራተኛው መጠበቂያ ሰዓት፦** ሁለት ሰዓቶች አሉ። **ትልቁ = 30 ደቂቃ** የጥያቄው እውነተኛ ዕድሜ (`PaymentRequest.ttlDuration`)፣ **በፍጹም አያድግም**። **ትንሹ = 5 ደቂቃ** ስክሪኑ የሚያሳየው፤ "+5" በተጫነ ቁጥር 5 ደቂቃ ይጨምራል፣ **ከትልቁ ማለፍ አይችልም** (ቢበዛ 5 ጊዜ፣ ከዚያ ቁልፉ ይደበዝዛል)። ትንሹ ሲያልቅ ሳጥን፦ "ክፍያውን ማረጋገጥ አልተቻለም። በ30 ደቂቃ ውስጥ ከተረጋገጠ እናሳውቆታለን።" **[እሺ]** → እስከ 30ኛው ደቂቃ በጸጥታ ይጠብቃል (ከ3ቱ ቦታዎች አንዱን ይይዛል) · **[ይቅር]** → ለዘለቄታው ይሰረዛል፣ "መልስ" የለም፣ በኋላም አይዛመድም፣ ቦታ ይለቀቃል (የሰራተኛውን ጥያቄ ብቻ — የገንዘቡ መዝገብ አይነካም፣ ህግ 6)። 🚫 **ማንም AI ስክሪኑን ወደ 30:00 አይመልሰው።**
- [x] **Task 4 ማስተካከያ — 5 ደቂቃ + "+5" + [እሺ]/[ይቅር] + የባለቤት ማረጋገጫ ሳጥን ትክክለኛ ባለቤት (✅ ባለቤቱ "ሰርቷል" ብሎ ሪፖርት አደረገ 2026-10-16፤ `bd519d5`፤ የፈተና ብዛት/log አልተለጠፈም)** → [ዝርዝር](work/STEP4-TASK4.md#task-4-fix)
> **LATEST OWNER DECISION:** max 3 concurrent active PaymentRequests per employee (both tiers); a fourth needs an authorized slot release, not deletion of a real payment. Backend-enforced state/cancellation contract → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §8.7; deferred implementation.

#### 5.5.3 Task 6 — Matching + atomic claims

> 💎 **Premium:** transaction ገደቡን ከ business doc ያንብብ — client limit **=** server rule limit → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.3
Exact `amountMinor` + fuzzy name + 30-ደቂቃ forward-only window + `pending` status።
Confidence = name (0–0.7) + time (0–0.3)። ≥0.9 auto፣ 0.7–0.89 suggest፣ <0.5 manual።
**Claims በ Firestore transaction ውስጥ** — first claim wins።
> **LATEST OWNER DECISION (= ውሳኔ D27, §5.0.B — ማንም AI አይዝለለው):** unmatched valid payments remain native SQLite-only. Firestore PaymentEvent publication requires eligible request matching/exclusive binding + owner authorization + RDP-57 daily limit transaction; no event-first matching. Owner local income stays independent → [`RUNTIME_DATA_POLICY.md`](RUNTIME_DATA_POLICY.md) §8.7. Current code is not yet compliant — `FirestoreSyncWorker` uploads every payment → [`STEP2-OPEN_ISSUES.md`](work/STEP2-OPEN_ISSUES.md) `O3`.
- [x] **Bounded publication:** one coordinated owner/business queue, stable event IDs, finite backoff/quota cooldown and request/event/counter transaction validation — [atomic sharing and retry contract](RUNTIME_DATA_POLICY.md) RDP-57 · §8.6 · §8.7. Request cap does not replace atomicity; no counter increment before eligible matched publication.
🎯 target: 90%+ auto-match፣ <1% false positive፣ <500ms
> ✅ 2026-11-05: Task 6 closed after the owner phone test of §8b → [STEP4-TASK6 §8c](work/STEP4-TASK6.md). ⚠️ The 2-employee phone test is not done yet (`O105`).

#### 5.5.4 Task 7 — Owner verification UI

> 💎 **Premium:** `allowedBanks` ያንብብ — verification queue በተፈቀዱ ባንኮች ይጣራ → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.4
Pending claims review፣ approve/reject፣ conflict resolution።
> ⏸️ **V2 (owner 2026-11-05):** Task 7 is moved to V2 — not built in V1, not ticked. What V1 already has: the owner sees **why** a payment needs review — card `⚠️ ግምገማ የሚፈልግ`, detail sheet: daily limit / reached employee not confirmed / repeated wrong digits / needs review → [STEP4-TASK6 §8a/§8b](work/STEP4-TASK6.md). Approve/reject and conflict resolution are **not** built.
> **"MATCH ≠ PAYMENT CONFIRMED"** — auto-match፣ human verification፣ conflict check፣ status change ሁሉም ያስፈልጋሉ።

#### 5.5.5 Task 8 — Status updates

> 💎 **Premium:** `retentionDays` ያንብብ — የሰራተኛ ታሪክ መስኮት = entitlement → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.5
V1: Firestore realtime listeners (FCM አይደለም — §2.2)። `README.md` ን አስተካክል።
- [ ] **Status/read contract:** business-scoped, active-membership-validated employee-safe reads; retain per-record matched/verification and shared/waiting/processing/failed/local-only distinctions. Global “መጋራት ለጊዜው ቆሟል” is a banner only, never a replacement for sent/unsent labels — [runtime contract](RUNTIME_DATA_POLICY.md) §8.6 · §8.7 · RDP-60–RDP-64.
- [ ] **Consumer handoff:** establish real status/error/acknowledgement fields under Tasks 2/6–8 before the minimal Task 10 presentation — [UI status/totals specification](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md#payment-history-ui-architecture-and-impact-specification) §13–16 · §21–23. Do not implement the full history layout here or claim employee receipt from server acknowledgement.

#### 5.5.6 Task 9 — Remote Config regex 🔴

> 💎 **Premium:** `allowedBanks` ያንብብ — የተፈቀዱ ባንኮች pattern ብቻ ይጫኑ → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.6

ባንኮች የ SMS አጻጻፋቸውን ሲቀይሩ — **app update ሳያደርጉ** regex መቀየር መቻል አለብዎት። ያለበለዚያ በየ ቅርጸት ለውጥ Play Store review (2–7 ቀን) ይጠብቃሉ፣ በዚያ ጊዜ ሁሉ **ክፍያዎች ይጠፋሉ**።

Firebase Remote Config → `parser_patterns` JSON → signature verify → version check → ውድቅ ከሆነ hardcoded fallback።

🔒 **Signature verification አማራጭ አይደለም** — የተጠለፈ regex ሐሰተኛ ክፍያ ይፈጥራል። ReDoS cap ደግሞ ያስፈልጋል።

ሙሉ checklist በ [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.6.1 · [x] **ተዘግቷል (2026-11-29 በባለቤቱ መመሪያ — ⚠️ በደንብ መሞከር ያለበት)** → [`work/STEP4-TASK9.md`](work/STEP4-TASK9.md) · ወደፊት የባንክ SMS ቅርጽ ሲቀየር ለAI የሚጠቀስ መመሪያ → [`REMOTE_CONFIG_BANK_UPDATE_GUIDE.md`](REMOTE_CONFIG_BANK_UPDATE_GUIDE.md)።

#### 5.5.7 Task 9.5 — Firestore ዲዛይን እና ኮሌክሽን ማስተካከያ (Firestore Design & Cleanup)

> 🗂️ **ባለቤቱ 2026-11-25:** ከTask 9 በኋላ፣ ወደ Pre-launch ከመግባት በፊት የFirestore ኮሌክሽኖችንና ዶኩመንቶችን ዲዛይን በንጹሕና በቀላሉ ለመቆጣጠር በሚመች መልኩ ማስተካከል።

- [x] ሁሉንም Firestore collections እና subcollections ኦዲት ማድረግ (ንቁ መንገዶች vs ያረጁ/legacy መንገዶች፣ የተተዉ `setupState: "abandoned"` ንግዶች እና Console ላይ ግልጽ መሆን) → [STEP4-TASK9.5](work/STEP4-TASK9.5.md)
- [x] የኮሌክሽንና ፊልድ ስያሜዎችን፣ የመረጃ አወቃቀርን እና `RUNTIME_DATA_POLICY.md` ጋር ያላቸውን መስማማት ማረጋገጥ (Rule 17 no hot documents · Rule 18 business isolation · Rule 19 idempotency) → [STEP4-TASK9.5](work/STEP4-TASK9.5.md)
- [x] ያለ ዳታ መጥፋት (Rule 4) እና `firestore.rules` ሳይላላ (Rule 12) የማጽዳት/migration እቅድ ከባለቤቱ ፈቃድ ጋር መተግበር → [STEP4-TASK9.5](work/STEP4-TASK9.5.md)

### 5.6 Step 5 — Pre-launch (2–3 ሳምንት)

> 💎 **Premium:** Task 11 = upgrade screen + manual approval **ብቻ**። entitlement logic አስቀድሞ ተሰርቷል → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §4.8

#### 5.6.1 🔴 Critical (ያለ እነሱ መልቀቅ አይቻልም)
- Onboarding slides (4)
- Privacy Policy + ToS — **እውነተኛ ይዘት**፣ AM + EN
- Delete account — ሙሉ በሙሉ የሚሰራ (GDPR)
- App Store preparation
- Biometric auth (`local_auth`)
- [ ] **Force / soft app update** → [SIDE_TASKS `O97`](work/SIDE_TASKS.md) · [STEP5-TASK_O97](work/STEP5-TASK_O97.md)

#### 5.6.2 🟠 High
Notification settings፣ language persistence፣ functional contact support፣ FAQ፣ forgot-PIN recovery፣ premium payment gateway (Telebirr ወይም Chapa — **ውሳኔ ይፈልጋል**)፣ payment history with real data፣ premium enforcement፣ Crashlytics፣ unit tests → 70%

- [ ] **OTP በአፍሪካ SMS-OTP አቅራቢ** (ከ Firebase phone auth ይልቅ — አቅራቢና ዋጋ ውሳኔ ይፈልጋል) → [SIDE_TASKS `O96`](work/SIDE_TASKS.md)

- [ ] Payment History 7/14-day entitlement UI and status-separated totals — [future specification](work/STEP2-TASK_OWNER_LOCAL_TOTALS.md#payment-history-ui-architecture-and-impact-specification) (Task 10 per PREMIUM_SPEC §4.7; implementation deferred, Step 2 unchanged). · **2026-11-13:** Step 2 (Ethiopian day list, owner-state chips, picked-day income) 📋 → [STEP5-TASK10](work/STEP5-TASK10.md)

#### 5.6.3 Load testing (Rule 25)
100+ ንግዶች፣ simultaneous claims፣ 100-sync race test፣ network failure + retry።

### 5.7 የቅደም ተከተል ማጠቃለያ

```
0. ማጽዳት + አርክቴክቸር ውሳኔ         ← ½ ቀን   🔴 ይጀምሩ እዚህ
1. Gradle fix → APK → deploy rules  ← ½ ቀን   🚧 አጋጅ
2. Device verification (8 ፈተናዎች)   ← 1 ቀን
3. Parser truth (እውነተኛ SMS)        ← ½ ቀን
4. ዋናው ምርት: Task 2,4,6,7,8,9,9.5  ← 3-4 ሳምንት  🔴 ትልቁ ስራ (💎 premium + Firestore ዲዛይን)
5. Pre-launch: legal, onboarding    ← 2-3 ሳምንት
```

**ተጨባጭ ግምት እስከ ምርት መልቀቅ: 6–8 ሳምንት** (98% አይደለም)።

---

## 6. ህጎች

### 6.1 የማይታለፉ ህጎች

እነዚህ 8ቱ በሁሉም ሰነዶች ተስማምተዋል። **በፍጹም አትጣሷቸው**፦

| # | ህግ | ትርጉም |
|---|---|---|
| 1 | **Money = integer minor units** | `int amountMinor`። `double` ለ display ብቻ |
| 2 | **Fail closed** | እርግጠኛ ካልሆንክ **ውድቅ አድርግ**። ገምተህ አትሙላ |
| 3 | **Deterministic** | ተመሳሳይ input → ተመሳሳይ output። ID ውስጥ `DateTime.now()` የለም |
| 9 | **Privacy** | `localRawPayload` መሳሪያውን **በፍጹም አይለቅም** |
| 17 | **No hot documents** | አንድ doc በ event። nested array የለም |
| 18 | **Business isolation** | cross-business read/write **የተከለከለ** |
| 19 | **Idempotency** | doc ID = `referenceId` |
| 22 | **Employee ≠ PaymentEvent** | ሰራተኛ PaymentRequest/Claim ብቻ ይፈጥራል |

ተጨማሪ ወሳኝ ነጥቦች፦ Sender name **ግዴታ** (anonymous payment የለም)። ሶስት የተለያዩ timestamps (`sourceEventTime`, `notificationReceivedAt`, `createdAt`) — የጎደለውን **አትፍጠር**። Premium = backend entitlement (`allowedBanks`)፣ client flag አይደለም። Anti-spoofing: `com.cbe.mobile` እና `com.ethiotelecom.telebirr` ብቻ።

#### 6.1.1 🔴 ተጨማሪ ሁለት ህጎች — ክራሽ እና ፍጥነት

> እነዚህ ከላይ ካሉት 8ቱ ጋር **እኩል ደረጃ** አላቸው። በየ task ላይ ይረጋገጣሉ።

| # | ህግ | ለምን |
|---|---|---|
| **C1** | **ክራሽ አይኖርም** — background callback ሁሉ በ try/catch ይታጠር | አፑ ከጀርባ ይሰራል። `NotificationListenerService` ላይ exception ቢወጣ **Android እንደገና ያስነሳዋል** → እንደገና ይወድቃል → **ክራሽ loop**። ተጠቃሚው clear data ወይም uninstall ካላደረገ አይቆምም። **ይህ አሁን በእውነት እየሆነ ያለ ችግር ነው** |
| **C2** | **ፍጥነት** — UI thread ላይ ከባድ ስራ የለም፣ query ሁሉ `LIMIT` አለው፣ startup አይዘገይም | ተጠቃሚው ሱቅ ውስጥ ነው። አንድ ሰከንድ መዘግየት = የጠፋ ሽያጭ |

**C1 የት ይተገበራል** (እነዚህ ሁሉ የ crash-loop ምንጮች ናቸው)፦

```
Kotlin  → NotificationListenerService.onNotificationPosted()  ← ዋናው አደጋ
Kotlin  → WorkManager doWork()  ← Result.failure() ይመልስ እንጂ አይወድቅ
Dart    → background isolate entry point
Dart    → MethodChannel / EventChannel handler
Dart    → Firestore snapshots() listener  ← onError ግዴታ ነው
Dart    → StreamController subscription  ← onError ግዴታ ነው
Dart    → SQLite ስራ ሁሉ
```

> ⚠️ **ዝም ያለ catch (`catch (_) {}`) ደግሞ አደጋ ነው።** ክራሽ ይከላከላል ግን ችግሩን ይደብቃል። ሁሌም **log አድርግ**፣ ከዚያ fail closed።
> አሁን [`payment_limit_service.dart:209`](../lib/services/payment_limit_service.dart#L209) ላይ ባዶ `catch (_)` አለ — ይህ ንድፍ ነው መሆን ያለበት፣ ግን log ይጨመርበት።

**C2 የሚለካው በዚህ ነው** (Step 2 device verification ላይ ይረጋገጣል)፦

| መለኪያ | ጣሪያ |
|---|---|
| App cold start → የመጀመሪያ ገጽ | < 2 ሰከንድ |
| SMS መጣ → local SQLite ተጻፈ | < 500ms |
| የታሪክ ገጽ መከፈት | < 300ms (pagination ስለሆነ) |
| Background battery (24 ሰዓት idle) | < 2% |
| APK መጠን | < 40 MB |

### 6.2 ⚠️ በ `PAYBIRR_RULES.md` ውስጥ ያሉ ስህተቶች

> ይህ ፋይል **ይስተካከል** — አሁን ራሱን ይቃረናል።
> 👉 **ስራው በ §5.0.C ውስጥ ነው → D12–D15**

#### 6.2.1 Rule 25 ሁለቴ አለ
- መስመር 661: "Load Testing Required"
- መስመር 724: "Payment Amount Limits (V1)"

ሁለተኛው Rule 27 ይሁን።

#### 6.2.2 Rule 3 ምሳሌ Rule 5 ን ይቃረናል
Rule 3 "✅ GOOD" ምሳሌ `timestamp.millisecondsSinceEpoch` በ composite ID ውስጥ ያካትታል። ግን `FINANCIAL_SAFETY_CORRECTION.md` timestamp ን **አስወግዶታል** (determinism)። እንዲሁም `COMPOSITE_` → `FALLBACK_` ተቀይሯል።

**አስተካክል:** `FALLBACK_{provider}_{amountMinor}_{sender}_{balance}` — timestamp የለም።

#### 6.2.3 የተሳሳቱ የፋይል መንገዶች
- `.kiro/PAYMENT_PARSER_REQUIREMENTS.md` → በእውነቱ `.kiro/task_specs/PAYMENT_PARSER_REQUIREMENTS.md`
- `.kiro/RULE_22_*.md` → በእውነቱ `.kiro/reviews/RULE_22_*.md`
- `.kiro/RACE_CONDITION_FIX.md` → በእውነቱ `.kiro/reviews/RACE_CONDITION_FIX.md`

#### 6.2.4 ያልተጠቀሙ enum values
`ParseStatus.missingReference` እና `unsupportedProvider` በኮድ ውስጥ አልተጠቀሙም።

### 6.3 🔢 የቁጥር ግጭቶች — መወሰን ያለባቸው

> 👉 **ውሳኔ ለመስጠት፦ §5.0.B → D7–D11**

| ነገር | ተቃራኒ እሴቶች | ምንጮች |
|---|---|---|
| **Max amount** | 50,000 / 100,000 / 1,000,000 ETB | Rule 25 / `EMPLOYEE_PAYMENT_REQUEST_RULES` / `PHASE3_COMPLETE_FLOW` |
| **Telebirr parser cap** | 50,000 vs 1,000,000 | `ARCHITECTURE_AUDIT_REPORT` ("optional fix"፣ አልተተገበረም) |
| **Free employees** | 1 / 2 | §1.4 |
| **Premium employees** | 2 / 4 / unlimited | §1.4 |
| **businessId regex** | `{20,28}` vs exactly 20 | `Directive 6` vs `OFFLINE_FIRST_QUEUE_BARRIER` |

**ምክር:** Rule 25 (10–50,000 ETB) ን እንደ ብቸኛ እውነት ውሰድ — retail focus ከምርቱ ግብ ጋር ይስማማል።

---

## 7. የአደጋ መዝገብ

| አደጋ | ክብደት | ማብራሪያ |
|---|---|---|
| **Telebirr regex ያልተረጋገጠ** | 🔴 ወሳኝ | የጠፉ ክፍያዎች ~90% ተጠርጣሪ ምክንያት። ምርቱ በዚህ ላይ ይቆማል |
| **Killed-app capture ያልተፈተነ** | 🔴 ወሳኝ | የ ~600 መስመር headless ኮድ በፍጹም አልተሄደም |
| **ዋናው ምርት አልተሰራም** | 🔴 ወሳኝ | Task 2,4,6,7,8,9 — matching/claim/verify የለም |
| **ባንክ regex በ APK ውስጥ ተቆልፏል** | 🔴 ወሳኝ | ባንክ ቅርጸት ሲቀይር Play Store review (2–7 ቀን) ይጠበቃል፤ በዚያ ጊዜ ክፍያ ይጠፋል። መፍትሄ፦ Task 9 |
| **ፕሪሚየም ተበታትኗል** | 🔴 ወሳኝ | ሶስት flag፣ ሁለት limit ስርዓት → [`PREMIUM_SPEC.md`](PREMIUM_SPEC.md) §9 |
| **ሁለት ተቃራኒ አርክቴክቸሮች** | 🔴 ወሳኝ | አዲስ ገንቢ/agent የትኛውን እንደሚከተል አያውቅም |
| **9 ቀን ያልተመዘገበ ስራ** | 🟠 ከፍተኛ | 609 መስመር auth/PIN ለውጥ፣ ሰነድ የለውም |
| **Rule 18 ጥሰት በኮድ** | 🟠 ከፍተኛ | top-level `payment_events` collection |
| **PIN offline brute-force** | 🟠 ከፍተኛ | verifier client-readable። ~17 ደቂቃ single-thread፣ ~10s parallel። ተቀባይነት ያገኘ residual risk |
| **Load test አልተሰራም** | 🟠 ከፍተኛ | Race condition fix deployed ተብሏል፣ 100-sync አልተፈተነም |
| **Cloud Functions የለም** | 🟡 መካከለኛ | FCM push፣ server-side premium upgrade የማይቻል |
| **`.env` በ repo ውስጥ** | 🟡 መካከለኛ | gitignore መሆኑን አረጋግጥ |
| **App Store rejection** | 🟡 መካከለኛ | Privacy policy ይዘት የለም፤ SMS permission ማብራሪያ ያስፈልጋል |

---

## 8. አባሪ

### 8.1 የፋይል ካርታ

| ቦታ | ይዘት |
|---|---|
| `lib/services/` | 23 ፋይል — ዋናው logic (`firebase_service.dart` 1004 መስመር ትልቁ) |
| `lib/services/payment_parser/` | Parsers + models (Telebirr 541፣ CBE 455) |
| `lib/owner_screens/` | 60 ፋይል — dashboard፣ employees፣ premium፣ more |
| `lib/employee_screens/` | 27 ፋይል — home፣ connection፣ history |
| `lib/auth_screens/` | 12 ፋይል — login፣ OTP፣ PIN፣ profile |
| `lib/screens/` | offline gate፣ recovery wrapper፣ security error |
| `lib/dialogs/` | reconnect፣ reconciliation |
| `android/.../kotlin/` | 10 `.kt` — listener፣ parser፣ SQLite፣ WorkManager፣ crypto |
| `test/` | 6 ፋይል — parser (1754)፣ queue (295)፣ dashboard፣ widget |

### 8.2 የሰነድ ማውጫ በስልጣን

#### ✅ አሁንም ትክክል
- `ONLINE_GATED_ARCHITECTURE.md` — የመጨረሻው አርክቴክቸር
- `NATIVE_WORKMANAGER_ARCHITECTURE.md` — background sync
- `SCALABILITY_ARCHITECTURE.md` — Rules 17-26
- `task_specs/*` — requirements (§6.3 ግጭቶች ካልሆኑ)
- `PAYBIRR_V1_PIN_SECURITY_FINAL_REPORT.md` — PIN security
- `MISSING_FEATURES.md` — launch checklist

#### ⚠️ ታሪክ ብቻ
`archive/COMPLETE_PROJECT_STATUS.md`, `archive/WHERE_WE_ARE.md`, `POINTER_DOCUMENT_ARCHITECTURE.md`, `KOTLIN_SYNC_ARCHITECTURE.md`, `FINAL_ARCHITECTURE.md`, `rejected_attempts/*`, `archive/*`, `STEP1_TEST_RESULTS.md`

---

## 9. የዚህ ሰነድ ጥገና

ይህ ሰነድ **ሕያው** ነው። ደንቦች፦

1. **ስራ ስትጨርስ** → §3 (የተሰራው) እና §4 (የት ነን) አዘምን
2. **አዲስ ግጭት ስታገኝ** → §2.3 ወይም §6.3 ጨምር
3. **አዲስ `.md` ፋይል አትፍጠር** — ይህንን አዘምን። 114 ፋይሎች ችግሩ እንዴት እንደተፈጠረ አትርሳ
   **ብቸኛው ልዩነት፦** `.kiro/work/STEP_-TASK_.md` — አንድ task ሲያልቅ አንድ ፋይል። [`work/_TEMPLATE.md`](work/_TEMPLATE.md) ተጠቀም
4. **"COMPLETE" ስትል** → §3.6 ላይ ✅ ተረጋግጧል ወይስ 📋 ተብሏል ብለህ ጥቀስ
5. **አንድ task ሲያልቅ ሶስቱም ይደረጋሉ**፦
   - `.kiro/work/STEP_-TASK_.md` ይጻፍ (ዝርዝሩ **እዚያ ብቻ**)
   - ከዚህ ሰነድ §5 ላይ checkbox `[x]` + **ሊንኩ ብቻ** → `→ [ዝርዝር](work/STEP4-TASK2.md)`
   - [`PROGRESS.md`](PROGRESS.md) ላይ **አንድ ረድፍ** ይጨመር
   > ⚠️ ዝርዝር እዚህ **አይጻፍም**። ሊንክ ብቻ። አለበለዚያ ይህ ሰነድ ያብጣል

---

## 10. ለሌላ AI / ገንቢ የሚሰጥ መመሪያ

> 🧭 **ቀላሉ መንገድ፦ [`AI_CONTEXT.md`](AI_CONTEXT.md) ን ገልብጠው ይለጥፉ።** ያ ራሱን የቻለ፣ አጭር፣ እና ለውጭ AI ጭምር የሚሰራ ነው።
> ከታች ያለው ረጅሙ ስሪት የበለጠ ዝርዝር ሲፈልጉ ነው።

> አዲስ AI session ሲጀምሩ **ይህንን ገልብጠው ይለጥፉ**። `[...]` ያለውን ይሙሉ።

```text
PayBirr ፕሮጀክት ላይ ትሰራለህ።

━━ መጀመሪያ አንብብ (እነዚህን ሁለቱን ብቻ) ━━
1. .kiro/MASTER_GUIDE.md   — ሁኔታ፣ ቅደም ተከተል፣ ውሳኔዎች
2. .kiro/PREMIUM_SPEC.md   — ፕሪሚየም በየ task ውስጥ እንዴት እንደሚሰራ

በ .kiro/ ውስጥ 110+ ሌሎች .md ፋይሎች አሉ። እርስ በርስ ይቃረናሉ፣ ብዙዎቹም
ጊዜ ያለፈባቸው ናቸው። ከ MASTER_GUIDE §0.2 authority order ውጭ አትመን።
§0.3 ላይ የማይታመኑ ሰነዶች ተዘርዝረዋል።

━━ ከየት ትጀምራለህ ━━
MASTER_GUIDE §5 ተከተል፦ Step 0 → 1 → 2 → 3 → 4 → 5። ደረጃ አትዝለል።
አሁን ያለሁበት፦ [Step ___ / Task ___]
የዛሬ ስራ፦ [___]

ይህን አንድ task ብቻ ስራ። ቀጣዩን አትጀምር። ካለቀ አቁመህ ሪፖርት አድርግ።
ከዚህ ውጭ ያለ ችግር ካገኘህ — አታስተካክለው፣ ዝርዝሩን ንገረኝ ብቻ።

━━ የስራ ህጎች ━━
• ቅድሚያ መርምር፣ ውጤቱን አሳውቀኝ። ሳልፈቅድ ኮድ አትቀይር።
• flutter test / flutter analyze / flutter build / Gradle አትሂድ።
  እኔ ራሴ አደርጋለሁ። ያስፈልጋል ካልክ መጀመሪያ ንገረኝ።
• አዲስ .md ፋይል አትፍጠር። MASTER_GUIDE ወይም PREMIUM_SPEC አዘምን።
  (114 ፋይል ችግሩ እንዴት እንደተፈጠረ አትርሳ)
• ✅ የተረጋገጠ (በመሳሪያ ላይ በእውነት ተሂዷል) እና 📋 የተባለ (ኮድ ተጽፏል ብቻ)
  ለይተህ አሳውቅ። MASTER_GUIDE §3.6 ተመልከት። አታጋንን።
• ኮድ እና ሰነድ ሲጋጩ — ኮዱን እመን፣ እና ግጭቱን ንገረኝ።
• አዲስ ሀሳብ፣ አዲስ feature፣ አዲስ library አታምጣ። በ §5 ውስጥ ያለውን ብቻ ስራ።

━━ 🔴 ጥራት — የማይደራደር (ከሁሉም ይቀድማል) ━━
• ክራሽ ፈጽሞ አይኖርም። አፑ ከጀርባ ይሰራል — background ላይ ክራሽ ካደረገ
  Android እንደገና ያስነሳዋል → ክራሽ loop → ተጠቃሚው clear data ወይም
  uninstall ካላደረገ አይቆምም። ይህ አሁን ያለ እውነተኛ ችግር ነው።
  ስለዚህ፦ NotificationListenerService፣ WorkManager፣ isolate፣ እና
  ማንኛውም platform-channel callback ውስጥ ያለ ኮድ ሙሉ በሙሉ
  try/catch ውስጥ ይሁን። exception ከድንበሩ አይውጣ። ሁሌም log አድርግ።
• null / missing field / የተበላሸ JSON / የጠፋ network / የተከለከለ permission —
  ሁሉም በግልጽ ይያዙ። fail closed (Rule 2)። ጸጥ ያለ ውድቀት አይኖርም።
• ደህንነት አይቀንስም። Firestore rules፣ Rule 18 isolation፣ Rule 22
  owner-only write፣ idempotency (Rule 19) — አንዱም አይላላም።
• ፍጥነት፦ UI thread ላይ ከባድ ስራ አይሰራም (DB cleanup፣ VACUUM፣ parse፣
  crypto፣ ትልቅ ዝርዝር)። ሁሉም history query LIMIT + pagination ይኑረው —
  SELECT * ያለ LIMIT የተከለከለ ነው። startup አያዘገይም።
• ኮድ ስትጽፍ፦ ይህ በ background ላይ በቀን በመቶዎች ጊዜ ይሰራል ብለህ አስብ።

━━ 💎 የፕሪሚየም ህግ (የማይታለፍ) ━━
• ፕሪሚየም ለብቻው የሚሰራ task አይደለም — በየ task ውስጥ አብሮ ይሰራል።
• ቋሚ ቁጥር (20, 50, 7, 14, 1, 2) በቀጥታ አትጻፍ።
  entitlements አንብብ። PREMIUM_SPEC §1, §3።
• "COMPLETE" ከማለትህ በፊት PREMIUM_SPEC §8 Definition of Done አሟላ።

━━ ወሰን (Scope Guard) ━━
• PayBirr wallet / payment gateway / processor አይደለም።
  ገንዘብ አያስቀምጥም፣ አያስተላልፍም፣ አያሰናዳም።
• ሰራተኛ SMS አያነብም፣ PaymentEvent አይጽፍም (Rule 22)።
• Money = integer minor units። Fail closed። Deterministic IDs።
  MASTER_GUIDE §6.1 ተመልከት።
```

### 10.1 ለ"መርምር ብቻ" ስራ

ኮድ እንዲቀይር ካልፈለጉ፣ ከላይ ካለው በኋላ ይህን ይጨምሩ፦

```text
ይህ የምርመራ ስራ ነው። ምንም ፋይል አትቀይር፣ አትፍጠር፣ አትሰርዝ።
አንብብ → አወዳድር → ግኝቱን በዝርዝር አሳውቀኝ።
መቀየር ያለበት ነገር ካገኘህ — ምን፣ የት፣ ለምን ብለህ ንገረኝ እንጂ አታድርገው።
```

### 10.2 🔁 ከየ**ትዕዛዝ** በፊት የሚለጠፍ (አጭሩ)

> §10 ያለው ረጅሙ **session ሲጀመር አንዴ** ነው። ይህ አጭሩ ደግሞ **በየአዲስ ትዕዛዙ** ይለጠፋል።
> AI ረጅም ውይይት ውስጥ ህጎቹን ይረሳል — ይህ አጭር ማስታወሻ ያንን ይከላከላል።

```text
━━ ማስታወሻ (በየትዕዛዙ) ━━
1. ይህን አንድ ስራ ብቻ። ቀጣዩን አትጀምር። ከወሰን አትውጣ። አዲስ ሀሳብ አታምጣ።
2. ክራሽ አይኖርም — background callback ሁሉ try/catch። fail closed።
3. ደህንነት እና error handling አይላላም። ፍጥነት አይቀንስም። UI thread ንጹህ ይሁን።
4. ቋሚ ቁጥር (20/50/7/14/1/2) አትጻፍ — entitlements አንብብ።
5. flutter test/analyze/build እና Gradle አትሂድ። እኔ አደርጋለሁ።
6. ስትጨርስ በ §10.3 ቅርጸት ሪፖርት አድርግ።
```

### 10.3 ✅ ስራ ሲያልቅ የሚሰጥ ሪፖርት (የግዴታ)

> **AI ራሱ እንዳይረሳ፣ እርስዎም ለመገምገም።** ያለ ይህ ሪፖርት አንድም task "አልቋል" አይባልም።

```text
━━ የተጠናቀቀ ስራ ሪፖርት ━━
Step / Task:      [ለምሳሌ Step 4 / Task 2]
ቀን:               [2026-__-__]

1. የተሰራው (በአጭሩ 2–3 መስመር)
2. የተነኩ ፋይሎች   — ሙሉ path + ምን ተቀየረ (አንድ መስመር በፋይሉ)
3. ✅ የተረጋገጠ    — በእውነት የተፈተሸ ምንድነው
   📋 ያልተረጋገጠ   — ኮድ ተጽፏል ግን አልተፈተሸም (እርስዎ የሚሞክሩት)
4. 💎 Premium     — የትኞቹ entitlements ተነበቡ? ቋሚ ቁጥር የለም? (SPEC §8)
5. 🔴 ደህንነት/ክራሽ  — አዲስ try/catch የት ተጨመረ? fail-closed ተጠብቋል?
6. ⚠️ ያልተሰራ/የቀረ  — በግልጽ
7. 🐛 የተገኘ ችግር   — ግን ያልተነካ (ከወሰን ውጭ ስለሆነ)
8. ➡️ ቀጣዩ ስራ     — በ §5 መሰረት ምንድነው

ከዚያ .kiro/PROGRESS.md ላይ አንድ ረድፍ ጨምር። (ያ ብቸኛው መዝገብ ነው)
```

> 📌 **ለምን `PROGRESS.md`፦** ውይይቱ ሲያልቅ ወይም AI ሲቀየር ትዝታው ይጠፋል። `PROGRESS.md` ግን ይቀራል። አዲሱ AI እሱን አንብቦ **የት እንደደረሱ በትክክል ያውቃል** — ወደኋላ መመለስ ወይም መዝለል አይኖርም።

### 10.4 🌐 ገደብ ሲያልቅ — ወደ ውጭ AI ኮፒ-ፔስት

የ Claude ገደብ ሲያልቅ ሌላ AI (web chat) ይጠቀማሉ። ግን ያ AI **ፋይሎችዎን አያይም**። ስለዚህ፦

| ደረጃ | ምን ያድርጉ |
|---|---|
| 1 | [`AI_CONTEXT.md`](AI_CONTEXT.md) **በሙሉ** ገልብጠው ይለጥፉ — ያ ራሱን የቻለ ሙሉ ማብራሪያ ነው |
| 2 | ከ §10.2 ያለውን አጭር ማስታወሻ ይጨምሩ |
| 3 | የሚሰሩበትን **ፋይል ይዘት** ገልብጠው ይለጥፉ (AI ሊያነበው አይችልም) |
| 4 | "ሙሉ ፋይሉን መልሰህ ስጠኝ፣ ቁራጭ አይደለም" ይበሉ — ኮፒ-ፔስት ለማድረግ ይቀላል |
| 5 | ውጤቱን ሲለጥፉ — **ከመለጠፍዎ በፊት** §10.3 ሪፖርት ይጠይቁ |

> ⚠️ **አደጋ፦** የውጭ AI MASTER_GUIDE ን አላነበበም። "ይህን አሻሽልልኝ" ካሉት **አዲስ ሀሳብ ይጨምራል**፣ ቋሚ ቁጥር ይጽፋል፣ ወሰን ያልፋል። ስለዚህ §10.2 ያለውን አጭር ህግ **ሁሌም** አብረው ይለጥፉ።

---

**ማጠቃለያ:** Infrastructure ጠንካራ ነው ግን ያልተረጋገጠ። ዋናው ምርት ገና አልተሰራም። መጀመሪያ አርክቴክቸሩን ወስን፣ ከዚያ አረጋግጥ፣ ከዚያ ምርቱን ስራ።
