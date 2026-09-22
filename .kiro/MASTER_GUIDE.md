# PayBirr — MASTER GUIDE

**ተዘጋጀበት ቀን:** 2026-09-21
**ሁኔታ:** ACTIVE — ይህ ከዚህ ቀን በኋላ **ብቸኛው** የፕሮጀክት መመሪያ ነው
**የሚተካቸው:** `COMPLETE_PROJECT_STATUS.md`, `WHERE_WE_ARE.md` (ሁለቱም 2026-09-12 ላይ ቆመዋል)
**ምንጭ:** 114 `.md` ፋይሎች በ `.kiro/` + የ codebase ቀጥተኛ ምርመራ

---

## 0. ይህን ሰነድ እንዴት መጠቀም

### 0.1 ለምን ተሰራ

በ `.kiro/` ውስጥ 114 markdown ፋይሎች (~1.3 MB) አሉ። እነሱ እርስ በርስ **ይጋጫሉ**። ብዙዎቹ "100% COMPLETE" ይላሉ ግን የሚገልጹት አርክቴክቸር ቆይቶ ተትቷል። አንድ ሰው (ወይም AI agent) ያንን ክምር አንብቦ ትክክለኛውን ሁኔታ ማወቅ አይችልም።

ይህ ሰነድ ያንን ይፈታል፦ **ምን ተሰራ፣ አሁን የት ነን፣ በቀጣይ ምን ይሰራል** — በአንድ ቦታ፣ ግጭቶቹ ተለይተው።

### 0.2 የሰነዶች ስልጣን ቅደም ተከተል (Authority Order)

ሁለት ሰነዶች ሲጋጩ፣ በዚህ ቅደም ተከተል እመን፦

| ደረጃ | ምንጭ | ለምን |
|---|---|---|
| 1 | **የ codebase እራሱ** (`lib/`, `android/`, `firestore.rules`) | ኮድ አይዋሽም |
| 2 | **ይህ ሰነድ** (`MASTER_GUIDE.md`) | ግጭቶቹ ተፈተው |
| 3 | `PAYBIRR_RULES.md` | ህጎቹ — ግን §6.2 ያሉትን ስህተቶች አስተካክል |
| 4 | `documentation/future_reference/ONLINE_GATED_ARCHITECTURE.md` | የመጨረሻው አርክቴክቸር ውሳኔ |
| 5 | `task_specs/*` | የ requirements ምንጭ |
| 6 | ሌሎች ሁሉ | ታሪካዊ ማስረጃ ብቻ |

### 0.3 ⚠️ የማይታመኑ ሰነዶች (Stale / Superseded)

እነዚህን **እንደ አሁናዊ እውነት አትውሰድ**፦

| ፋይል | ችግሩ |
|---|---|
| `COMPLETE_PROJECT_STATUS.md` | "98%" ይላል፤ የሚገልጸው pointer/offline-first አርክቴክቸር ተትቷል |
| `WHERE_WE_ARE.md` | ተመሳሳይ፤ ደግሞ የፋይል መንገዶቹ ተሳስተዋል (`reviews/` ይላል፣ በ`completed/` ነው) |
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

የተቀሩት Premium ልዩነቶች (ተስማምተዋል)፦ 20 vs 50 ክፍያ/ቀን፣ 7 vs 14 ቀን ታሪክ፣ Telebirr+CBE vs +Awash/Dashen/BOA፣ 299 ብር/ወር።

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

### 2.3 🔴 ያልተፈቱ አርክቴክቸር ግጭቶች

> እነዚህ **ከማንኛውም አዲስ ኮድ በፊት** መፈታት አለባቸው። አሁን ሁለት ተቃራኒ አርክቴክቸሮች በአንድ ጊዜ በሰነድ ውስጥ አሉ።

#### 2.3.1 Offline-first vs Online-gated ← **ትልቁ**

- `KOTLIN_SYNC_ARCHITECTURE.md` + `POINTER_DOCUMENT_ARCHITECTURE.md`: "Write Local → Schedule Sync"፣ ወዲያውኑ local commit
- `ONLINE_GATED_ARCHITECTURE.md`: ያ ትክክል አይደለም፣ **ተከልክሏል**፤ server confirmation (`!isFromCache`) ያስፈልጋል

`ONLINE_GATED_IMPLEMENTATION_SUMMARY.md` እንደሚለው ~280 መስመር (65%) ተሰርዟል — `businessIdConfirmed` flag እና አምስት sync_queue handlers። **ስለዚህ የ Sep 12 "Pointer Architecture 100% COMPLETE" ብስራት ጊዜው አልፎበታል።**

**ውጤት:** `WHERE_WE_ARE.md` የሚዘረዝራቸው 8 test scenarios ውስጥ ብዙዎቹ (offline registration + rollback፣ pointer crash recovery፣ reconciliation) አሁን **ትርጉም የላቸውም**።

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
| `COMPLETE_PROJECT_STATUS.md` | 🟡 በከፊል | 🟡 በከፊል |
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

`COMPLETE_PROJECT_STATUS.md` **98%** ይላል። ያ አሳሳች ነው። ትክክለኛው ምስል፦

```
Infrastructure (capture → parse → queue → sync)   ████████████████░░░░  ~80% ተጽፎ፣ ~35% ተረጋግጦ
Security & auth foundation                        ██████████████████░░  ~90%
ዋናው ምርት (request → match → claim → verify)       ██░░░░░░░░░░░░░░░░░░  ~10%
Deployment & device verification                  ██░░░░░░░░░░░░░░░░░░  ~10%
Launch readiness (onboarding, legal, store)       ░░░░░░░░░░░░░░░░░░░░   0%
```

### 4.2 🔴 ያልተሰራው ዋናው ነገር

> `COMPLETE_PROJECT_STATUS.md` በትክክል "NOT STARTED" ይላቸዋል — ግን እነሱ **ምርቱ እራሱ** መሆናቸውን አያጎላም።

| Task | ምን | ለምን ወሳኝ |
|---|---|---|
| **Task 2** | PaymentRequest + PaymentEvent models | `lib/models/` **ሙሉ በሙሉ ባዶ ነው** |
| **Task 4** | Employee payment request form | ሰራተኛው ክፍያ መጠየቅ አይችልም |
| **Task 6** | Matching + atomic claims | designed ✅ / implemented ❌ |
| **Task 7** | Owner verification UI | ባለቤቱ ማጽደቅ አይችልም |
| **Task 8** | Status updates / notifications | ሰራተኛው ውጤት አያይም |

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

---

## 5. በቀጣይ የሚሰራው

> ይህ ቅደም ተከተል ሆን ተብሎ ነው። ደረጃ ሳትዘል ሂድ።

### 5.1 Step 0 — ማጽዳት እና መወሰን (½ ቀን)

#### 5.1.1 ያልተመዘገበውን ስራ ጨርስ
19ቱን ፋይል **commit አድርግ ወይም ጣል**። አሁን ባለበት ሁኔታ ማንኛውም ቀጣይ ስራ በማይታወቅ መሰረት ላይ ይቀመጣል።

#### 5.1.2 አንድ አርክቴክቸር ምረጥ
**Online-gated ን ምረጥ** (የመጨረሻው ውሳኔ ነው)። ከዚያ፦
- `KOTLIN_SYNC_ARCHITECTURE.md`, `POINTER_DOCUMENT_ARCHITECTURE.md`, `FINAL_ARCHITECTURE.md` → `archive/` ውሰድ
- `TEST_SCENARIOS.md` ውስጥ ያሉትን 8 scenarios አሻሽል — 3ቱ ትርጉም የላቸውም
- `owners` pointer collection ያስፈልግ አያስፈልግ ወስን

#### 5.1.3 የቁጥር ግጭቶችን ፍታ
§6.3 ተመልከት — amount limits (50K vs 100K vs 1M)፣ employee counts።

#### 5.1.4 Rule 18 ጥሰት አስተካክል
`payment_messages_service.dart` ወደ `businesses/{businessId}/paymentEvents/` ቀይር (ወይም Rule 18 ን በይፋ አሻሽል)።

### 5.2 Step 1 — Build & Deploy (½ ቀን)

1. **Gradle timeout ፍታ** — `gradle.properties` ውስጥ heap ጨምር፣ `hs_err_pid*.log` ተመልከት
2. `flutter build apk --debug` → APK
3. `firebase deploy --only firestore:rules`
4. Rules Playground: owner allow / employee deny / cross-business deny

### 5.3 Step 2 — Device Verification (1 ቀን)

የ **capture pipeline** ን አረጋግጥ — ይህ ያለ ማረጋገጫ ሁሉም ነገር ግምት ነው፦

- [ ] Foreground SMS → Firestore (ቀደም ብሎ ተረጋግጧል፣ regression ፈትሽ)
- [ ] **App killed** → SMS capture (በፍጹም አልተፈተነም)
- [ ] Screen off / Doze survival
- [ ] Offline SMS → online sync
- [ ] Junk SMS rejection ("500 ብር አበድረኝ")
- [ ] Dead-letter queue (3 retries)
- [ ] Duplicate reference-ID collision
- [ ] Battery drain በ 24 ሰዓት

### 5.4 Step 3 — Parser Truth (½ ቀን)

1. **እውነተኛ Telebirr SMS ናሙናዎች ሰብስብ** (ቢያንስ 5፣ የተለያዩ ቅርጾች፣ አማርኛ + እንግሊዝኛ)
2. Regex ን በእነሱ ላይ ፈትን
3. `background_notification_handler.dart` **parser imports አስተካክል** (አሁን null ይመልሳል)
4. የ parser header comments ከእውነታው ጋር አስማማ

### 5.5 Step 4 — ዋናውን ምርት ስራ (3–4 ሳምንት) 🔴

> **ይህ እውነተኛው ቀሪ ስራ ነው።**

#### 5.5.1 Task 2 — Models & persistence
`lib/models/` ባዶ ነው። `PaymentRequest`, `PaymentEvent`, `Claim` ፍጠር። Money = `int` minor units። Doc ID = `referenceId` (idempotency)። 30-ደቂቃ TTL።

#### 5.5.2 Task 4 — Employee request form
Amount ግዴታ (10–50K)፣ customer name አማራጭ፣ XSS sanitize፣ owner-confirm dialog (`EMPLOYEE_VERIFICATION_UX.md`)።

#### 5.5.3 Task 6 — Matching + atomic claims
Exact `amountMinor` + fuzzy name + 30-ደቂቃ forward-only window + `pending` status።
Confidence = name (0–0.7) + time (0–0.3)። ≥0.9 auto፣ 0.7–0.89 suggest፣ <0.5 manual።
**Claims በ Firestore transaction ውስጥ** — first claim wins።
🎯 target: 90%+ auto-match፣ <1% false positive፣ <500ms

#### 5.5.4 Task 7 — Owner verification UI
Pending claims review፣ approve/reject፣ conflict resolution።
> **"MATCH ≠ PAYMENT CONFIRMED"** — auto-match፣ human verification፣ conflict check፣ status change ሁሉም ያስፈልጋሉ።

#### 5.5.5 Task 8 — Status updates
V1: Firestore realtime listeners (FCM አይደለም — §2.2)። `README.md` ን አስተካክል።

### 5.6 Step 5 — Pre-launch (2–3 ሳምንት)

#### 5.6.1 🔴 Critical (ያለ እነሱ መልቀቅ አይቻልም)
- Onboarding slides (4)
- Privacy Policy + ToS — **እውነተኛ ይዘት**፣ AM + EN
- Delete account — ሙሉ በሙሉ የሚሰራ (GDPR)
- App Store preparation
- Biometric auth (`local_auth`)

#### 5.6.2 🟠 High
Notification settings፣ language persistence፣ functional contact support፣ FAQ፣ forgot-PIN recovery፣ premium payment gateway (Telebirr ወይም Chapa — **ውሳኔ ይፈልጋል**)፣ payment history with real data፣ premium enforcement፣ Crashlytics፣ unit tests → 70%

#### 5.6.3 Load testing (Rule 25)
100+ ንግዶች፣ simultaneous claims፣ 100-sync race test፣ network failure + retry።

### 5.7 የቅደም ተከተል ማጠቃለያ

```
0. ማጽዳት + አርክቴክቸር ውሳኔ         ← ½ ቀን   🔴 ይጀምሩ እዚህ
1. Gradle fix → APK → deploy rules  ← ½ ቀን   🚧 አጋጅ
2. Device verification (8 ፈተናዎች)   ← 1 ቀን
3. Parser truth (እውነተኛ SMS)        ← ½ ቀን
4. ዋናው ምርት: Task 2,4,6,7,8        ← 3-4 ሳምንት  🔴 ትልቁ ስራ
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

### 6.2 ⚠️ በ `PAYBIRR_RULES.md` ውስጥ ያሉ ስህተቶች

> ይህ ፋይል **ይስተካከል** — አሁን ራሱን ይቃረናል።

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
| **ዋናው ምርት አልተሰራም** | 🔴 ወሳኝ | Task 2,4,6,7,8 — matching/claim/verify የለም |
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
`COMPLETE_PROJECT_STATUS.md`, `WHERE_WE_ARE.md`, `POINTER_DOCUMENT_ARCHITECTURE.md`, `KOTLIN_SYNC_ARCHITECTURE.md`, `FINAL_ARCHITECTURE.md`, `rejected_attempts/*`, `archive/*`, `STEP1_TEST_RESULTS.md`

---

## 9. የዚህ ሰነድ ጥገና

ይህ ሰነድ **ሕያው** ነው። ደንቦች፦

1. **ስራ ስትጨርስ** → §3 (የተሰራው) እና §4 (የት ነን) አዘምን
2. **አዲስ ግጭት ስታገኝ** → §2.3 ወይም §6.3 ጨምር
3. **አዲስ `.md` ፋይል አትፍጠር** — ይህንን አዘምን። 114 ፋይሎች ችግሩ እንዴት እንደተፈጠረ አትርሳ
4. **"COMPLETE" ስትል** → §3.6 ላይ ✅ ተረጋግጧል ወይስ 📋 ተብሏል ብለህ ጥቀስ

---

**ማጠቃለያ:** Infrastructure ጠንካራ ነው ግን ያልተረጋገጠ። ዋናው ምርት ገና አልተሰራም። መጀመሪያ አርክቴክቸሩን ወስን፣ ከዚያ አረጋግጥ፣ ከዚያ ምርቱን ስራ።
