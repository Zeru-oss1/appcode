# STEP 4 / TASK 9.5 — Firestore ዲዛይን እና ኮሌክሽን ማስተካከያ

| | |
|---|---|
| **Step / Task** | Step 4 / Task 9.5 — ሙሉው (ኦዲት + Rules + `_system/internal` + `PB-`/`PBS-` IDs + Schema ወጥነት) |
| **ቀን** | 2026-12-01 |
| **ሁኔታ** | ✅ በባለቤቱ ትዕዛዝ ተዘግቷል (2026-12-01) — ሁሉም ኮድ በ `main` (`ccc5c3b`) ላይ ተዋህዷል፤ 📋 የመጨረሻ schema-cleanup emulator / `flutter test` / `flutter analyze` / ስልክ ፈተና በባለቤቱ ይከናወናሉ |
| **የሰራው** | Hoplite (Claude Opus 5.5 / Gemini 4 Neon + `gpt-6-astra` & `gpt-6.2-sol` reviews) |
| **Base → Final** | `main` `50dcbfa` → `ccc5c3b` |

---

## 1. የተሰራው — በቀላል ቋንቋ

Firestore ውስጥ ያሉትን ሁሉንም "መሳቢያዎች" (ኮሌክሽኖች) ዘርዝሬ እያንዳንዱ ዛሬ ስራ ላይ ነው ወይስ ያረጀ እንደሆነ፣ ማን እንደሚጽፍበትና ማን እንደሚያነበው ለይቻለሁ። **ምንም ኮድ፣ rule ወይም ዳታ አልተቀየረም** — ይህ ካርታ ብቻ ነው።

## 2. ለምን አስፈለገ

Console ላይ 20 ዋና ኮሌክሽኖችና 13 ንዑስ ኮሌክሽኖች ስላሉ የትኛው ንቁ፣ የትኛው ያረጀ እንደሆነ መለየት አይቻልም። ጽዳት ወይም የሁለት-ስልክ ንድፍ ከመጀመሩ በፊት ይህ ካርታ ያስፈልጋል (MASTER_GUIDE §5.5.7 የመጀመሪያው ንዑስ ስራ)።

---

## 3. 🗺️ የኮሌክሽን ካርታ

ምንጭ፦ `firestore.rules` (`match` ብሎኮች) + `lib/` እና `android/.../paybirr/` ውስጥ `collection('…')` ፍለጋ (2026-12-01)።

### 3.1 ✅ ንቁ — ይቀራሉ

| መንገድ (path) | ምንድነው | የሚጽፈው / የሚያነበው ኮድ |
|---|---|---|
| `users/{uid}` | የተጠቃሚ መገለጫ እና ሚና (owner/employee)። premium ፊልዶች ከስልክ አይጻፉም (`O37` rules ክፍል) | `app_session.dart` · `firebase_service.dart` |
| `user_security/{uid}` | የ PIN ማረጋገጫ | `pin_security_service.dart` |
| `businesses/{id}` | ሱቁ፤ `setupState` = `setup` / `active` / `abandoned`፤ ብቸኛው የ premium ምንጭ (RDP-46) | `firebase_service.dart` · `entitlements_service.dart` · Kotlin matching |
| `connections/{id}` | የባለቤት ↔ ሰራተኛ ግብዣ | `app_session.dart` · `firebase_service.dart` · `owner_main_screen.dart` · `employee_settings_page.dart` · `PaymentMatchRunner.kt` |
| `employeePhones/{phone}` · `ownerPhones/{phone}` · `lookupCounters/{uid}` · `inviteSlots/{id}` · `inviteOwners/{id}` | የግብዣ ረዳቶች (R4፦ "ይህ ስልክ ሰራተኛ ነው?"፣ በሰዓት 5 ፍለጋ ገደብ) | `firebase_service.dart` |
| `businesses/{id}/paymentRequests` · `requestSlots` · `employeeSlots` | የሰራተኛ የክፍያ ጥያቄ እና ቦታዎቹ | `payment_request_service.dart` · `firebase_service.dart` · Kotlin matching |
| `businesses/{id}/offers` · `offerSecrets` · `offerHints` · `offerReceipts` · `offerIndex` | የተዛመደ ክፍያ ለሰራተኛ የሚደርስበት (Task 6) | `OfferPublisher.kt` · `OfferStatusWatch.kt` · `offer_service.dart` |
| `businesses/{id}/dailyCounters` · `entryCounters` | የቀን ገደብ እና የተሳሳተ ኮድ ቆጣሪ | `OfferPublisher.kt` · `shared_transaction_service.dart` · `offer_service.dart` |

### 3.2 ⚪ በ Console ብቻ — ኮድ አይጠቀማቸውም

| መንገድ | ሁኔታ |
|---|---|
| `appVersions/{doc}` · `appContent/{doc}` | rules ለሁሉም ማንበብ ይፈቅዳሉ፣ መጻፍ አይፈቅዱም። `lib/` እና Kotlin ውስጥ የሚያነባቸው ኮድ አልተገኘም (`O97` የራሱ መንገድ አለው)። **ባዶ ከሆኑ** ከ rules ጋር መወገድ ይችላሉ — የባለቤት ውሳኔ |

### 3.3 🟠 ያረጁ (legacy) — የጽዳት እጩዎች

| መንገድ | ሁኔታ | ማስረጃ |
|---|---|---|
| `businesses/{id}/paymentEvents` | ከ Task 6 part C (2026-11-03) ጀምሮ **ማንም አይጽፍበትም** (`allow create: if false`)። የቆዩ ሰነዶች ይቀራሉ፤ ባለቤቱ ብቻ ያነባቸዋል | `firestore.rules:878-892` · `FirestoreSyncWorker.kt:18-20` |
| `businesses/{id}/payment_events` (በስር ሰረዝ) | የቆየው የ Dart sync (`sync_queue_service.dart:569`) እዚህ ይጽፋል፤ rule ስለሌለው catch-all (`firestore.rules:1656`) ይከለክለዋል። RDP እንደ "የተከለከለ" ይዘረዝረዋል | ታች §4 ግኝት 1 |
| `users/{uid}/payments` | `payment_limit_service.dart` ይጽፋል/ያነባል/ይሰርዛል፤ rule የለም → ይከለከላል፣ ስህተቱ በዝምታ ይዋጣል (`O37` ተዛማጅ) | `payment_limit_service.dart:200-285` |
| `payments/{id}` (ዋና ኮሌክሽን) | rule አለው (`firestore.rules:240`)፣ ግን **ምንም ኮድ አይጠቀመውም**። RDP፦ "legacy" | grep ውጤት 0 |
| `pin_attempts/{uid}` | rule ሁሉንም ይከለክላል (ለ Cloud Functions ተብሎ)፤ ሪፖው ውስጥ Cloud Functions የሉም፣ ኮድም አይጠቀመውም | `firestore.rules:1609-1615` |
| `owners/{uid}` | **ግጭት፦** ውሳኔ D6 "ይወገድ" ይላል (`RUNTIME_DATA_POLICY.md:202` · `MASTER_GUIDE.md:391`)፣ ግን ኮዱ አሁንም ይጽፈዋል፣ rules ደግሞ ሱቅ ሲፈጠር በአንድ batch እንዲጻፍ **ይጠይቃሉ** | `firebase_service.dart:533,607-614` |

### 3.4 📦 `abandoned` ሱቆች

ባለቤቱ ሱቅ መመዝገብ ጀምሮ ሲመለስ `setupState: 'abandoned'` ይሆናል (`firebase_service.dart:770`)፤ ያው ባለቤት እንደገና ሲመዘገብ ያንኑ ሰነድ ወደ `setup` ይመልሰዋል (`firebase_service.dart:548-552`)። ስለዚህ **የ abandoned ሱቅ ዝም ብሎ መሰረዝ አይቻልም** — ያለ `owners` pointer እና ያለ ተያያዥ `connections` መሰረዝ ባለቤቱን ሊያግድ ይችላል። ስንት እንዳሉ ለማወቅ የ Console/Admin መዳረሻ ያስፈልጋል (AI የለውም)።

---

## 4. 🔍 የኦዲት ግኝቶች

1. **`payment_events` (በስር ሰረዝ) መጻፊያ — የገንዘብ መጥፋት አይደለም፣ ያረጀ ኮድ ነው።** የቆየው የ Dart pipeline (`main.dart:31,59` ያስጀምረዋል) ኔትወርክ ሲገኝ `syncPendingEvents()` ያሄዳል፤ የሚጽፈው rules ወደሚከለክሉት መንገድ ነው። በዲዛይን (Task 6 part C) ክፍያ ከአሁን በኋላ ወደ ሰርቨር አይላክም፤ ክፍያው በስልኩ (SQLite) ይቀመጣል። ቀሪው አደጋ፦ ከንቱ የ Firestore ሙከራዎች (Spark ኮታ) እና በ local `payment_events` table ውስጥ "pending" ሆነው የሚቀሩ ረድፎች። የ Dart መቀበያው ዛሬ ረድፍ ይጽፋል ወይስ አይጽፍም የሚለው **አልተረጋገጠም** (Kotlin capture ዋናው ነው)። ይህ `G21` (deprecated Dart pipeline) ነው።
2. **`O37` በከፊል ተለውጧል።** `app_session.dart:82` አሁን `isPremium = false` ነው (SIDE_TASKS ላይ `true` ተብሎ የተመዘገበው ያረጀ ነው)፤ ግን `:577` ከስልኩ prefs ያነበዋል፣ `:590,624` ወደ `PaymentLimitService().debugSetPremium(...)` ይገፋዋል፣ `:1273-1280` ደግሞ logout ላይ "ለሙከራ" ተብሎ አይጸዳም። የቆዩት ገጾች (`owner_dashboard_page.dart` · `today_payments_page.dart`) አሁንም ከዚህ ያነባሉ።
3. **`O145` አሁንም ክፍት ነው።** `firestore.rules` ውስጥ `respondedAt` የሚል ቃል የለም።
4. **`O86`፦** Firestore TTL የ Blaze plan ይፈልጋል፤ ፕሮጀክቱ Spark ላይ ነው (AGENTS.md ህግ 12)። ስለዚህ ጽዳቱ በ Admin script (እንደ `scripts/manage_users.js`) ወይም በ Blaze ውሳኔ መሆን አለበት።
5. **`G7` ምናልባት ያረጀ ነው።** `RUNTIME_DATA_POLICY.md` §10 "ሁሉንም `connections` ማንበብ ይቻላል" ይላል፣ ግን `firestore.rules:298-305` (R4) አሁን ሁለቱ ወገኖች ብቻ እንዲያነቡ ይገድባል። በ emulator አልተረጋገጠም።
6. **Rule 17 (hot document)፦** `businesses/{id}.todayEventCount` / `lastSyncTimestamp` በያንዳንዱ ክፍያ ይዘመኑ የነበሩት በቆየው pipeline ብቻ ነው፤ ንቁው ኮድ የቀን ቆጣሪን `dailyCounters/{day}` ላይ ያደርጋል — hot document አልተገኘም።

---

## 5. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `.kiro/work/STEP4-TASK9.5.md` | ይህ የኦዲት ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `.kiro/work/SIDE_TASKS.md` | `O128` → ✅ በባለቤቱ ትዕዛዝ ተዘግቷል (ባለቤቱ በስልክ ሞክሯል) |
| `.kiro/MASTER_GUIDE.md` | Task 9.5 የኦዲት ንዑስ ስራ ላይ ሊንክ ብቻ |
| `.kiro/PROGRESS.md` | አንድ ረድፍ |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `.kiro/work/STEP4-TASK9.5.md`

---

## 6. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | የኮድ ፍለጋ (grep) እና rules ማንበብ ብቻ |
| 📋 **ያልተረጋገጠ** | በ Firestore ውስጥ ያለው **እውነተኛ ዳታ** (ስንት abandoned ሱቅ፣ የቆዩ paymentEvents፣ appVersions/appContent ባዶ መሆናቸው) — የ Console መዳረሻ ያስፈልጋል · ግኝት 1 የ Dart መቀበያ ዛሬ ረድፍ ይጽፋል ወይ · ግኝት 5 |
| 🧪 **ባለቤቱ የሚሞክረው** | Firebase Console → Firestore → በግራ በኩል ያሉትን ኮሌክሽኖች ከ §3 ጋር አወዳድር፤ `appVersions`፣ `appContent`፣ `payments`፣ `pin_attempts`፣ `owners` ውስጥ ስንት ሰነድ እንዳለ ንገረኝ |

---

## 7. 💎 Premium / 🔴 Crash / ደህንነት

ኮድ አልተቀየረም — ምንም entitlement አልተነበበም፣ ምንም ቁጥር አልተጻፈም፣ try/catch አልተነካም፣ rules አልላሉም።

## 7b. ክፍል 2 — ውጤት (2026-12-01፣ ባለቤቱ «አዎ ጀምር»)

**የባለቤት ውሳኔ፦ `owners/{uid}` ይቆይ** (D6 «ይወገድ» ተቀይሯል)። ምክንያቱም የሱቅ ምዝገባ እና rules (`firebase_service.dart:607-614`) ይጠቀሙበታል።

**ማቆም የነበረባቸው ያረጁ ኮዶች ቀድሞውኑ አይሮጡም — ኮድ አልተቀየረም፦**

| ኮድ | ለምን አይሮጥም | ማስረጃ |
|---|---|---|
| Dart sync → `businesses/{id}/payment_events` | Kotlin ለ Dart ሁልጊዜ ባዶ ዝርዝር ይመልሳል፣ የ background callback ደግሞ stub ነው → የ Dart local `payment_events` table አይሞላም። ከቆየ ስሪት የቀረ ረድፍ ካለ አንድ ጊዜ ይሞከራል፤ `permission-denied` "terminal" ስለሆነ ወዲያው እንደ failed ይመዘገባል፣ ደግሞ አይሞከርም | `MainActivity.kt:622,625` · `sync_queue_service.dart:588-591,609-616` |
| `PaymentLimitService` → `users/{uid}/payments` | `initialize()` እና `addPayment()` የሚጠራቸው የለም (`SharedTransactionService.addTransaction()` ራሱ ተጠሪ የለውም) | `grep` በ `lib/` እና `test/` — 0 ጠሪ |

**`O37` በኮድ ተስተካክሏል፦** rules `users/{uid}` ላይ premium ፊልዶችን ይከለክላሉ (`firestore.rules:147-157,197-200`)፤ ገጾቹ ገደቡን ከ `EntitlementsService` ያነባሉ (`owner_dashboard_page.dart:464-467` · `today_payments_page.dart:496-497`)፤ `debugSetPremium` ችላ ይባላል። `O43` / `O49` ቀድመው ተዘግተዋል። የ SIDE_TASKS `O37` ረድፍ ያረጀ ጽሑፍ ነበረው።

**ያልተደረገ (ሆን ተብሎ)፦** የሞተውን ኮድ መሰረዝ። ጉዳት አያደርስም፤ መሰረዙ ግን ብዙ ፋይሎችን ይነካል (ህግ 3)፣ AI ደግሞ build ማሄድ አይችልም (ህግ 14)። ለወደፊቱ የ `G21` ጽዳት ይቀራል።

## 7c. ክፍል 3 — Rules (2026-12-01፣ ባለቤቱ «ክፍል 3 ጀምር … በደንብ እየፈተሽክ»)

**መጀመሪያ ተፈትሿል፦** `O145` በ `main` ላይ ገና ክፍት ነበር — የሰራተኛ መልስ ክፍል `respondedAt`ን አይፈትሽም ነበር። `O128` ደግሞ ይሰራል (የ emulator ፈተናዎቹ `O128:` 3/3 አልፈዋል)።

| ለውጥ | በፊት | አሁን |
|---|---|---|
| `O145` — `connections` የሰራተኛ መልስ (accept + reject) | ስልኩ የፈለገውን ሰዓት `respondedAt` ላይ መጻፍ ይችል ነበር | `respondedAt == request.time` ብቻ (የሰርቨር ሰዓት)። አፑ ቀድሞውኑ `serverTimestamp()` ስለሚጽፍ መደበኛ ተጠቃሚ ምንም ለውጥ አያይም |
| `payments/{id}` rule | **ማንኛውም ሰራተኛ** ለማንኛውም `ownerId` ሰነድ መፍጠር ይችል ነበር (ኮድ አይጠቀመውም — የ Spark ኮታ ማባከኛ በር) | rule ተወግዷል → catch-all ይከለክላል |
| `pin_attempts/{uid}` rule | ሁሉንም ይከለክል ነበር፣ ኮድ አይጠቀመውም | rule ተወግዷል → catch-all ያው ይከለክላል (ለውጥ የለም፣ ግልጽነት ብቻ) |
| `isValidAmount` · `isRateLimited` | በ `payments` rule ብቻ ይጠሩ ነበር | ተወግደዋል |
| `test/firestore_payments/` | የተወገደውን rule ብቻ ይፈትን ነበር (12) | ተሰርዟል፤ በምትኩ `Task 9.5:` ፈተና "ሁለቱም መንገዶች ይከለከላሉ" ይላል |

**ፈተና (✅ በእውነት ተሄደ — Firestore emulator፣ Java 21፣ firebase-tools 13.35.1)፦**
- `test/firestore_payment_requests`፦ በፊት 163/167 → አሁን 166/170። አዲሶቹ 3 (`O145:` ×2፣ `Task 9.5:` ×1) ያልፋሉ፤ የቀሩት 4 ውድቀቶች **ከለውጡ በፊትም ነበሩ** → `O150`።
- **Mutation ፍተሻ፦** አዲሶቹ 3 ፈተናዎች በድሮው `firestore.rules` ሲሄዱ ይወድቃሉ — ቀዳዳውን በእውነት ይይዛሉ።
- `test/firestore_entitlements`፦ 25/25 (በፊትም በኋላም)።
- አፑ ተኳሃኝ ነው፦ ሰራተኛ የሚመልስባቸው ሁለት ቦታዎች ብቻ ናቸው፣ ሁለቱም `serverTimestamp()` ይጽፋሉ (`firebase_service.dart:1960-1962,2071-2073`)፤ Kotlin `connections` ላይ አይጽፍም።

**📋 ያልተደረገ፦** rules ወደ Firebase **deploy አልተደረገም** (ባለቤቱ ያደርጋል)፤ በስልክ አልተሞከረም።

**🧪 ባለቤቱ የሚሞክረው (ከ deploy በኋላ)፦** 1) አዲስ ሰራተኛ ጋብዝ → ሰራተኛው ይቀበል → በዝርዝሩ ውስጥ ይታይ። 2) ሌላ ግብዣ ላክ → ሰራተኛው አይቀበልም ይበል → ግብዣው ይዘጋ። ሁለቱም እንደበፊቱ ከሰሩ ✅።

## 8. ⚠️ ያልተሰራ — ቀጣይ ክፍሎች (እያንዳንዱ የባለቤቱን ፈቃድ ይጠብቃል)

- **የተጠናቀቁ (በ `main` `ccc5c3b` ላይ)፦** ኦዲት (§3–§4) · D6 `owners` ይቆይ + `O37`/`O128` ዝግ (§7b) · `O145` + legacy rules ማስወገድ (§7c, PR #21) · `O150` (`2a50ae2`) · `_system/internal` 6-collection ዲዛይን (§7d, `7f8e835`) · `PB-`/`PBS-` ቋሚ IDs + UI + `gpt-6-astra` review (§7e, `8700f43`) · Schema ወጥነት + ሰራተኛ ማስወገድ ጽዳት + `gpt-6.2-sol` review (§7f, `ccc5c3b`)።
- **📋 ያልተረጋገጠ / ቀሪ (ለቀጣዩ ፍተሻ)፦**
  - `ccc5c3b` (schema cleanup) ላይ Firestore emulator በባለቤቱ ትዕዛዝ አልተሄደም (`node --check` + `git diff --check` + `gpt-6.2-sol` review ብቻ)።
  - `flutter test test/paybirr_id_test.dart test/o13_o14_pin_recovery_and_validation_test.dart` · `flutter analyze` · `firebase deploy --only firestore:rules` (ለ `ccc5c3b`) · ንጹሕ ስልክ ፈተና።
  - ክፍት የግምገማ ንዑስ ስራዎች፦ `O151`–`O155` (በ `SIDE_TASKS.md`) · `O86` (የቆዩ requests/offers retention)።

## 7d. የ Console ዲዛይን — ደረጃ 1 (`_system/internal` መሰብሰብ · 2026-12-01)

ባለቤቱ 2026-12-01 ባጸደቀው ዕቅድ መሰረት (1 የሙከራ ስልክ ብቻ፣ ገበያ ገና አልወጣም) 5ቱ ቴክኒካል መሳቢያዎች ወደ `_system/internal/...` ተሰበሰቡ፤ ጥቅም ላይ ያልዋሉት `appVersions` እና `appContent` ተወገዱ። ከላይ የሚታዩት **6 ንጹሕ ዋና መሳቢያዎች ብቻ** ሆኑ (`businesses` · `users` · `connections` · `ownerPhones` · `employeePhones` · `_system`)።

| በፊት (12 ዋና መሳቢያዎች) | አሁን (6 ዋና መሳቢያዎች) |
|---|---|
| `lookupCounters/{uid}` | `_system/internal/lookupCounters/{uid}` |
| `inviteSlots/{slotId}` | `_system/internal/inviteSlots/{slotId}` |
| `inviteOwners/{markId}` | `_system/internal/inviteOwners/{markId}` |
| `owners/{ownerUid}` | `_system/internal/owners/{ownerUid}` |
| `user_security/{userId}` | `_system/internal/userSecurity/{userId}` |
| `appVersions` · `appContent` (ጥቅም ላይ አልዋሉም) | ተወግደዋል (catch-all ይከለክላል) |

**የተነኩ ፋይሎች፦** `firestore.rules` · `lib/services/firebase_service.dart` · `lib/services/pin_security_service.dart` · `test/firestore_payment_requests/payment-requests-rules.test.cjs`። Kotlin / SMS / matching / offers አልተነኩም።

**ፈተና (✅ በእውነት ተሄደ — Firestore emulator)፦**
- `test/firestore_payment_requests`፦ **172 / 172** (2 አዲስ ፈተናዎች፦ `_system/internal/userSecurity` ህጎች + የድሮ ዋና መንገዶች እና `_system/internal` ሰነድ መከልከላቸው)።
- `test/firestore_entitlements`፦ **25 / 25**።
- `node --check` እና `git diff --check` ✅።
- 📋 `flutter analyze` / build / deploy / ስልክ ፈተና አልተሄዱም (ህግ 14)።

**🧪 ባለቤቱ የሚሞክረው (ከ merge + rules deploy + APK build በኋላ)፦** 1) አዲስ ባለቤት መመዝገብ + PIN ማስቀመጥ + ሱቅ መፍጠር። 2) ሰራተኛ መጋበዝ እና ሰራተኛው መቀበል። 3) Firebase Console ላይ `_system` ውስጥ 5ቱ መሳቢያዎች መግባታቸውን ማየት።

## 7e. የ Console ዲዛይን — ደረጃ 2 (`PB-XXXX-XXXX` / `PBS-XXXX-XXXX` አጭር IDs + UI · 2026-12-01)

ባለቤቱ 2026-12-01 ባጸደቀው ዕቅድ መሰረት ቋሚ አጭር የድጋፍ/ፍለጋ IDs ተጨምረዋል (ለማንነት ማረጋገጫ አይውሉም — Firestore rules አሁንም Firebase Auth UID እና doc ID ይጠቀማሉ)።

| ቦታ | በፊት | አሁን |
|---|---|---|
| `users/{uid}` | ረጅም Firebase UID ብቻ | ቋሚ `paybirrId` (`PB-XXXX-XXXX`) + ከሱቅ ጋር ከተገናኘ `connectedBusinessId` / `primaryBusinessId` / `shopPaybirrId` / `businessName`። ሰራተኛ ሲወገድ (ወይም ባለቤት setup ሲተው) የሱቁ ፊልዶችና ሚና (`pending`) ይጸዳሉ፤ `PB-XXXX-XXXX` ግን ፈጽሞ አይቀየርም |
| `businesses/{id}` | ረጅም doc ID ብቻ | ቋሚ `paybirrId` (`PBS-XXXX-XXXX`)፤ ለሰራተኛ GET allowlist ውስጥ ተጨምሯል፤ አንዴ ከተሰጠ ባለቤቱም መቀየር/መሰረዝ አይችልም |
| `connections/{id}` | ስምና ስልክ ብቻ | `ownerPaybirrId` + `shopPaybirrId` (በግብዣ) እና `employeePaybirrId` (በመቀበል) |
| More ገጽ (Owner & Employee UI) | ID አይታይም | በፕሮፋይል ካርዱ ውስጥ በ 1 ንካ **Copy** የሚደረጉ `PB-...` እና `PBS-...` ቺፖች |

**የተነኩ ፋይሎች፦**
- 🆕 `lib/services/paybirr_id.dart` · `lib/shared_widgets/paybirr_id_chip.dart` · `test/paybirr_id_test.dart`
- ✏️ `firestore.rules` · `lib/services/app_session.dart` · `lib/services/firebase_service.dart` · `lib/owner_screens/more/widgets/profile_section.dart` · `lib/owner_screens/owner_more_page.dart` · `lib/employee_screens/more/employee_more_profile_card.dart` · `lib/employee_screens/more/employee_more_page.dart` · `test/firestore_payment_requests/payment-requests-rules.test.cjs` · `test/firestore_entitlements/entitlements-rules.test.cjs`
- Kotlin / SMS / matching / offers / `ownerPhones` / `employeePhones` / `.macroscope/` አልተነኩም።

**ፈተና (✅ በእውነት ተሄደ — Firestore emulator)፦**
- `test/firestore_payment_requests`፦ **175 / 175** (የ PR #25 GPT review 12 ነጥቦች በሙሉ ተስተካክለዋል፦ `_system/internal/paybirrIds/{id}` ልዩነት ማስያዣ፣ `isInvitedToLeftShop` `paybirrId` ፍቃድ፣ የተባዙ IDs ከዋናው ዶክ ጋር ማረጋገጫ፣ `Source.server` + `!hasPendingWrites`፣ ለድሮ APK `leaveRemovedBusiness` ተኳሃኝነት፣ `AppSession.employeeBoundBusinessId` + scope-bound ካሽ፣ የጋራ `PaybirrIdBadges` + `Wrap`)።
- `test/firestore_entitlements`፦ **26 / 26** (የተገናኘ ሰራተኛ `paybirrId` ያለውን ሱቅ ማንበብ + atomic reservation + ቋሚነት)።
- `node --check` እና `git diff --check` ✅።
- 📋 `flutter test test/paybirr_id_test.dart` / `flutter analyze` / build / deploy / ስልክ ፈተና አልተሄዱም (ህግ 14)።

## 7f. የ Console ዲዛይን — Schema ወጥነት + ሰራተኛ ማስወገድ ጽዳት (2026-12-01)

ባለቤቱ በ Console ላይ ባየው ግብረመልስ መሰረት 4 ማሻሻያዎች ተሰርተው በ `gpt-6.2-sol` ተገምግመው ሁሉም የግምገማ ነጥቦች ተስተካክለዋል (branch `feat/task9.5-schema-cleanup`)፦

| # | በፊት | አሁን |
|---|---|---|
| 1 | `users` ላይ `primaryBusinessId` (ባለቤት) እና `connectedBusinessId` (ሰራተኛ) | ሁለቱም ላይ አንድ ወጥ **`businessId`** (የቆየ `primaryBusinessId` fallback በ `ProfileFields.businessId` ይቀራል) |
| 2 | `businesses` ላይ የባለቤቱ ስምና `PB-...` አይታዩም ነበር | **`ownerName`** እና **`ownerPaybirrId`** ይቀመጣሉ (ነባር ሱቅ ሲመለስም ከጎደሉ ይሞላሉ) |
| 3 | `businesses/{id}/employeeSlots/{slot}` ላይ `connectionId` ብቻ ነበር | **`employeeUid`, `employeeName`, `employeePhoneNumber`, `employeePaybirrId`, `status: 'active'`** ይገባሉ፤ ሲወገድ **`status: 'removed', removedAt`** ይሆናል |
| 4 | ባለቤቱ ሰራተኛ ሲያስወግድ `users` ላይ `businessId`/`shopPaybirrId`/`businessName` ሰራተኛው "እሺ" እስኪል ይቆዩ ነበር | በማስወገጃው transaction ውስጥ **ወዲያውኑ ይጸዳሉ** (`connectedOwnerUid` እና `entitlementConnectionId` ግን ሰራተኛው "ተወግደሃል" መልእክት እንዲያይ እስከ "እሺ" ድረስ ይቆያሉ) |

**ማረጋገጫ፦**
- ✅ `node --check` · `git diff --check` · 1 ዙር `gpt-6.2-sol` ግምገማ (2 Blocking + 3 Non-blocking ተገኝተው ሁሉም ተስተካክለዋል)።
- 📋 Firestore emulator በባለቤቱ ትዕዛዝ **አልተሄደም** · `flutter test` / `flutter analyze` / rules deploy / ስልክ ፈተና በባለቤቱ ይከናወናሉ።

### §7g — PR 1፦ አንድ ንቁ የባለቤት ስልክ ብቻ (Single Active Owner Device — 2026-12-03, branch `feat/single-active-owner-device`)
- **የመረጃ ቦታ (`_system/internal/owners/{ownerUid}` ብቻ)፦** `activeOwnerAuthTime` (`request.auth.token.auth_time`)፣ `activeOwnerDeviceId` (random ID)፣ `activeOwnerDeviceLabel` (ለምሳሌ `Samsung SM-A145F`) እና `activeOwnerActivatedAt` በባለቤት ብቻ ሰነድ ላይ ተቀመጡ፤ በ `businesses/{id}` ላይ እንዳይጻፉም በ rules ተከለከሉ (`isConnectedEmployee()` `hasOnly` አይሰበርም፤ ሰራተኛ የባለቤት መሳሪያ መረጃ አያነብም)።
- **የሰርቨር ቁልፍ (`firestore.rules`)፦** ንቁ ስልክ መጠየቅ የሚቻለው `activeOwnerAuthTime == request.auth.token.auth_time` እና ከቀድሞው `>` ሲሆን ብቻ ነው (መቀነስ/እኩል መድገም/`null`/ማጥፋት ክልክል)። የባለቤት ክፍያ ማጋራት (`offers`, `offerSecrets`, `offerHints`, `offerReceipts`, `dailyCounters`, `offerIndex`, auto-claim `paymentRequests`) `request.auth.token.auth_time == activeOwnerAuthTime` ይጠይቃል (fail-closed፦ ማንኛውም አዲስ OTP ክፍለ-ጊዜ መጀመሪያ PIN + ርክክብ አልፎ `owners/{uid}` ካልያዘ ክፍያ ማጋራት አይችልም)፤ ነባር ሱቆች ገና ሳይኖራቸው ስራቸው አይቆምም (migration backfill ሲከፈት በራሱ ይሞላል)።
- **አዲስ ስልክ (ስልክ ለ) ርክክብ፦** ከOTP + PIN በኋላ ሌላ ስልክ ንቁ ከሆነ በአማርኛ `[ይህን ስልክ ንቁ አድርግ]` / `[ተወው]` ይጠይቃል፤ `[ተወው]` ሲጫን የቀድሞውን ሳይነካ `signOutFully(clearRememberedPhone: true)` ያደርጋል።
- **የቀድሞው ስልክ (ስልክ ሀ) መዘጋት፦** አፑ ክፍት/ቆልፎ ከሆነ real-time listener ሲያውቅ ወዲያው capture አቁሞ `signOutFully` + ባዶ `LoginPage` + የአደጋ ማስጠንቀቂያ ያሳያል። ከጀርባ `OfferPublisher.kt` ላይ `PERMISSION_DENIED` ሲመጣ በጭፍን አያስወጣም (20/50 ገደብ/Q3 ሊሆን ስለሚችል)፤ `myAuthTimeSec < serverAuthTimeSec` መሆኑን ካረጋገጠ ብቻ capture እና WorkManager አቁሞ Spark ኮታ ይጠብቃል + የአማርኛ local notification ያሳያል፤ የአካባቢ SQLite ክፍያዎች አይጠፉም (G1)።
- **ማረጋገጫ፦** ✅ `dart format -o none` · `node --check` · `git diff --check` · `gpt-6.2-sol` ግምገማ + PR #26 Gemini ግምገማ (8 Blocking + 3 Non-blocking ተገኝተው 11ዱም ተስተካክለዋል)። 📋 `flutter test`/`analyze`፣ Gradle/Kotlin compile፣ Firestore emulator፣ rules deploy እና የ2-ስልክ ፈተና በባለቤቱ ይከናወናሉ።

### §7h — PR 2፦ የሲም ካርድ መቆለፊያ (`subscriptionId`) + «አፑን ቆልፍ» `LoginPage` (2026-12-04, branch `feat/sim-lock-app-lock-pr2`, base `main` `65bad56`)

**የባለቤቱ ውሳኔዎች (2026-12-04)፦** ሀ «ሙሉ ውጣ» = እውነተኛ መውጫ (ባዶ ሳጥን + OTP + PIN) · ለ 5ኛው የተሳሳተ PIN = ሙሉ መውጫ · ሐ አዲሱ «አፑን ቆልፍ» ለሰራተኛውም · መ አፑ ሲከፈት የተሸፈነ ቁጥር ያለው `LoginPage` · ሠ ነባር ባለቤት የሲም ፍቃድ እስኪሰጥ ክፍያ ማንበብ ይቆማል · ሌላ ቁጥር ተጽፎ «ቀጥል» ካልተጫነ ምንም አይሆንም (ከተጫነ ማረጋገጫ → `signOutFully` → OTP) · ያልተሟላ/የተሳሳተ ቁጥር ህግ አልተቀየረም · Force/Soft update ክፍያ ማንበብን አያቆምም (የupdate gate UI ብቻ ነው — `app_update_service.dart:137`)።

**የተሠራው፦**
1. **ሲም መቆለፊያ (native, offline)፦** አዲስ `SimLock.kt` — ህጉ፦ ፍቃድ የለም / ምዝገባ የለም / ዝርዝሩ አይነበብም / 0 ሲም → **ለጊዜው ማቆም ብቻ**፤ ከምዝገባ ውጭ የሆነ ንቁ `subscriptionId` → **ሙሉ መውጫ** (PR 1 የጀርባ መውጫ ቅደም ተከተል፦ capture ዝጋ → workers አቁም → scope አጽዳ (SQLite ይቆያል, G1) → ማስታወሻ → Firebase signOut)። ፍተሻ 1 = `OnSubscriptionsChangedListener` (በ listener service `onCreate` እና በ `MainActivity`)፤ ፍተሻ 2 = `resolveCaptureScope()` ውስጥ ማሳወቂያ ከመነበቡ በፊት (live + recovery)። ዝርዝሩ በ `EncryptedPrefsManager` በ uid ብቻ፤ log ላይ ብዛት ብቻ።
2. **ምዝገባ፦** OTP + PIN (`pin_login_screen` fromOtp/pending, `existing_user_pin_screen`, `forgot_pin_screen`) → ያሉት ሲሞች ዝርዝሩን **ይተካሉ** (ፍቃድ ከተከለከለ የድሮው ይሰረዝና capture ይቆማል)፤ PIN ብቻ / አዲስ ሱቅ (`owner_dashboard_page`) → ዝርዝር ከሌለ ብቻ አንድ ጊዜ (migration)። ከAndroid ጥያቄ በፊት የተስማማው የአማርኛ ማብራሪያ ይታያል። ሰራተኛ በፍጹም አይጠየቅም።
3. **ጤና ካርድ፦** ፍቃድ ወይም ምዝገባ ከሌለ «የሲም ፍቃድ ስለሌለ ክፍያ ማንበብና ለሰራተኛው ማጋራት ቆሟል» + «ክፍያዎችን ለመለየት እና ለሰራተኛው ለማረጋገጥ ፍቃድ ስጥ» (በቋሚነት ከተከለከለ → App Settings)።
4. **`LoginPage`፦** የራስ ቁጥር `9** *** *89` (ከ`+251` ቀጥሎ) — ማንኛውም ማስተካከያ ሳጥኑን ሙሉ ያጸዳል (`MaskedPhoneGuardFormatter`)፤ «ቀጥል» ከጭምብሉ ጋር → PIN፤ ራሱ ትክክለኛውን ቁጥር ቢጽፍ → PIN (እንደ App Lock)፤ ሌላ ቁጥር + «ቀጥል» → ማረጋገጫ → `signOutFully(clearRememberedPhone: true)` → OTP። አዲስ ሲም / 5 የተሳሳተ PIN → ባዶ ሳጥን + መልዕክት።
5. **«አፑን ቆልፍ»** → `LoginPage` (capture ይቀጥላል)፤ **«ሙሉ ውጣ»** → ሁሌም `signOutFully(clearRememberedPhone: true)` (`signOutToPin`/`canUseTrustedExit` አልተሰረዙም፣ ከአሁን ጥቅም ላይ አይውሉም)።
6. **5 የተሳሳተ PIN፦** `PinService.wrongPinsBeforeSignOut = 5` → `PinLoginScreen` ላይ ሙሉ መውጫ (ከተሳካ በኋላ ቆጣሪው ይጸዳል)፤ `ExistingUserPinScreen` ላይ የሰርቨሩ `TOO_MANY_ATTEMPTS` (5ኛው) → ሙሉ መውጫ።

**ማረጋገጫ፦** ✅ `flutter test test/pr2_sim_lock_app_lock_test.dart` 18/18 · ✅ ሙሉ `flutter test` 643 አለፉ / 2 ወደቁ — ሁለቱም በ `main` `65bad56` ላይም ይወድቃሉ (ከዚህ ስራ ጋር አይገናኙም → `O156`, `O157`) · ✅ `dart format -o none` (አዲስ ፋይሎች ንጹሕ፣ የነባር ፋይሎች የቆየ ቅርጸት አልተነካም) · ✅ `git diff --check` · 📋 Kotlin አልተቀናበረም (Gradle/kotlinc በባለቤቱ ትዕዛዝ አልተሄደም)፤ `SimLockDecisionTest.kt` ተጽፏል፣ አልተሄደም · 📋 `flutter analyze` አልተሄደም (ባለቤቱ «ቴስት ብቻ» ብሏል) · 🧪 የስልክ ፈተና በባለቤቱ።

**ቀሪ አደጋዎች፦** (1) ባለ2-ሲም ባለቤት SIM2 ገና ሳይነሳ በOTP ቢገባ፣ በኋላ SIM2 ሲነሳ ይወጣል (አንድ ጊዜ እንደገና ሲገባ ሁለቱም ይመዘገባሉ)። (2) Migration ላይ ሌባው ስልኩንና PINን ቀድሞ ከያዘ የራሱ ሲም ይመዘገባል። (3) አፑ ከዘመነ በኋላ ነባር ባለቤት አፑን ከፍቶ ፍቃድ እስኪሰጥ ክፍያ ማንበብ ቆሞ ይቆያል (ውሳኔ ሠ)። (4) ፍተሻ 2 በእያንዳንዱ የባንክ ማሳወቂያ አንድ ተጨማሪ የተመሰጠረ ንባብ ያደርጋል (ፍጥነት — ግምት፣ አልተለካም)።

**§7h ግምገማ እርማቶች (2026-12-04, የባለቤቱ ፈቃድ፦ «የመጨረሻውን እርማት ውሰድ»; base branch `6593b13`)፦**
- ✅ SQLite LOCKED retry ሲጠብቅ ሲም ቢወጣ → ከእያንዳንዱ ሙከራ በፊት ሲሙ እንደገና ይፈተሻል (`SimLock.stillEligibleForStore`)፤ ማቆም ብቻ፣ መውጫ የለም። ማሳወቂያው በስልኩ ሳጥን ይቀራል (recovery)።
- ✅ `activeSubscriptionInfoList == null` → «አይነበብም» (ማቆም)፤ ባዶ ወይም ያልተነበበ ዝርዝር **በፍጹም አይመዘገብም** (በኋላ የራሱ ሲም ሲነሳ በስህተት እንዳያስወጣ)።
- ✅ ምዝገባ መተካትና መውጫ አንድ መቆለፊያ (`enforceLock`) ይጋራሉ፤ መውጫው ከመደረጉ በፊት ከማከማቻው **አዲስ ተነቦ** እንደገና ይወሰናል (በተተካ ዝርዝር ላይ የተወሰነ ውሳኔ አዲሱን ስልክ አያስወጣም)። የUI listener መቆለፊያ ለብቻው ነው (`watchLock`)።
- ✅ የተመዘገበው ዝርዝር በmemory ይያዛል (generation ጥበቃ፣ «የለም» አይያዝም) — በእያንዳንዱ ማሳወቂያ የተመሰጠረ ማከማቻ አይከፈትም።
- ✅ የሲም ዝርዝር Keystore ሲወድቅ ወደ ያልተመሰጠረ ፋይል **አይጻፍም** (fail closed → ማቆም)።
- ✅ የ«አዲስ ሲም» ማስታወሻ የሚጸዳው Firebase መውጫ ከተሳካ በኋላ ብቻ (`peekNotice` → `clearNotice`፣ ከUI thread ውጭ)፤ ካልተሳካ አይሄድም፣ እንደገና ይሞከራል፣ እስከዚያ PIN-ብቻ መንገድ ይዘጋል (`forcedSignOutPending`)፤ navigator ከሌለ startup ያሳያል፤ አዲስ OTP ማስታወሻውን ይዘጋል።
- ✅ ከApp Settings ፍቃድ ተሰጥቶ ሲመለስ Home ካርዱ ሲሙን በራሱ ይመዘግባል (`replace: false`)፤ «ፍቃድ የለም» እና «ሲም አልተመዘገበም» ተለይተው ይታያሉ።
- ✅ `ExistingUserPinScreen` 5ኛ ስህተት → `mounted` + `uid == expectedUid` ከተረጋገጠ በኋላ ብቻ መውጫ።
- ✅ `LoginPage` «ቀጥል» ድግግሞሽ መከላከያ (`_submitting`) ከመጀመሪያው await በፊት እስከ OTP መላክ።
- ✅ OTP → role/ሱቅ ማዋቀሪያ መንገድ፦ OTP በዚህ ሩጫ ከተረጋገጠ (`noteOtpVerified`) የሱቅ ማዋቀሪያው ምዝገባም የድሮውን ዝርዝር ይተካል።
- ✅ ዝርዝሩ ፍቃድና ምዝገባ ካለ PIN ሲከፈት ሁለተኛ የregister ጥሪ አይደረግም።
- ማረጋገጫ፦ ✅ `flutter test` አዲሱ 19/19 · ሙሉው 644 አለፉ / 2 ወደቁ (O156, O157 — በ`main` ላይም) · `dart format` (አዲስ መስመሮች ንጹሕ) · `git diff --check` · 📋 Kotlin አልተቀናበረም።

**§7h ሦስተኛ ዙር ግምገማ እርማቶች (2026-12-04፤ incremental base = local `c46ae80`፣ ይህም ሁለተኛውን ዙር ይዟል)፦**
- ✅ የሲም መለያዎች ከአጠቃላይ የአፕ ማከማቻ ወጥተው ወደ ራሳቸው የተመሰጠረ `paybirr_sim_lock` ፋይል ተዛወሩ። Migration የድሮውን ዝርዝር ብቻ ያዛውራል፤ በዚያን ጊዜ ያለውን ሲም አይቆጥብም። የመጻፍ/migration ስህተት የድሮውን የmemory ሁኔታ ይመልሳል፤ «አልተረጋገጠም» ማቆሚያው ይቆያል (`EncryptedPrefsManager.kt`)።
- ✅ የሲም ዝርዝርና የ«አዲስ ሲም» ማስታወሻ በ`backup_rules.xml` (Android ≤11) እና `data_extraction_rules.xml` (Android 12+) ከcloud backup/device transfer ተከልክለዋል። ሌላ የአፕ ዳታ አልተነካም።
- ✅ OTP ከተረጋገጠ በኋላ የሲም ዝርዝር መተካት ከጀመረ የሚቆም **የተቀመጠ pending ምልክት** መጀመሪያ ይጻፋል። OTP + PIN እስኪጨርስ ድሮ ዝርዝር አይታመንም፤ ፍቃድ/ንባብ/መጻፍ ካልተሳካ capture ይቆማል፤ ማስገቢያው እንደገና ይሞክራል።
- ✅ የSQLite መጻፊያው የመጨረሻውን ሲም ፍተሻ ከscope ፍተሻ እና ከinsert ጋር በአንድ መቆለፊያ ይይዛል። ከዚያም በመለየት፣ reconcile፣ publish፣ side-write፣ downgrade እና append በፊት የሲም ፍተሻዎች ታጠናቅቀዋል። ሲም/ፍቃድ/ማከማቻ ማንበብ ካልተሳካ ማቆም ብቻ፤ SQLite ክፍያዎች አይሰረዙም።
- ✅ አዲስ ያልተመዘገበ ሲም ካለ፣ መውጫውን ከማከናወኑ በፊት የተገደደው UID ማስታወሻው ውስጥ ይጻፋል። ጊዜያዊው የጀርባ መውጫ scope/workers ይጠራል፤ Firebase sign-out ይሞከራል፤ ክፍያዎቹ ይቆያሉ።
- ✅ ማስታወሻው የሚጸዳው መውጫ + local cleanup ከተጠናቀቀ፣ usable `LoginPage` ከተዘጋጀ በኋላ፣ እና ተወሳኹን UID ካነጻጸረ በኋላ ብቻ ነው። የA መዘግዮ የBን አዲስ ማስታወሻ አያጠፋም። የንባብ ስህተት በKotlin `result.error` ሆኖ ይላካል፤ Dart «ማስታወሻ የለም» ብሎ አይቆጥረውም።
- ✅ ከAndroid Settings ፍቃድ ተመልሶ ሲመጣ listener/ፍተሻ/visible-notification recovery እንደገና ይጀምራሉ። App Lock ግን capture አያቆምም፤ Force/Soft update UIም capture አያቆምም።
- ✅ 5ኛ የተሳሳተ PIN (local ወይም server) የUID ምልክት ከመውጫ በፊት ይጽፋል። መውጫ/cleanup ከተቋረጠ startup ይጨርሳል፤ የB አዲስ መለያ በA ምልክት አይወጣም። OTP + PIN መመለስ ላይ የስህተት ቆጠራው መጀመሪያ፣ የUID ምልክቱ መጨረሻ ይሰረዛል፤ ስለዚህ መቋረጥ የድሮውን count+owner fallback እንደገና አያስነሳም።
- ✅ Delete Account የራሱን UID የሲም ዝርዝር/pending ብቻ ይሰረዛል። የPIN recovery መጀመሪያው ሳጥን ባዶ ነው፤ ሌላ ቁጥር አይቀበልም፤ የforced-exit ምልክት ሳለ PIN-ብቻ አቋራጭ ይዘጋል።

| ሁኔታ | አደጋ | ጥበቃ | ማረጋገጫ/ፈተና |
|---|---|---|---|
| አዲስ ሲም + ኢንተርኔት የለም | ያልተፈቀደ ክፍያ/ማጋራት | UID notice → scope ዝጋ → workers አቁም → Firebase sign-out · SQLite ይቆያል | Kotlin decision tests ተጽፈዋል፤ **አልተሰሩም** + ስልክ ፈተና |
| ፍቃድ ወይም ሲም ዝርዝር አይነበብም | ስህተት «አዲስ ሲም» ብሎ መውሰድ | ማቆም ብቻ፤ መውጫ/ዝርዝር መተካት የለም | decision tests ተጽፈዋል፤ አልተሰሩም |
| OTP ተረጋግቦ መተካት አልተጠናቀቀም | የድሮ ሲም እንደገና መታመን | የተቀመጠ pending + መጻፍ rollback + fail-closed | ስልክ interruption ፈተና በባለቤቱ |
| መውጫ/cleanup መቋረጥ | ማስታወሻ ጠፍቶ ስህተት መደበቅ | UID compare-and-clear ከusable LoginPage በኋላ ብቻ | ስልክ interruption ፈተና በባለቤቱ |
| የA ምልክት ቆይቶ B ገብቷል | A ማስታወሻ/ፈተና Bን ማውጣት | ሁለቱም recovery መንገዶች UID ያነጻጽራሉ | 3 አዲስ Dart tests ተጽፈዋል፤ **አልተሰሩም** |
| App Lock / update | ክፍያ ማንበብ መቋረጥ | UI ብቻ ይቆለፋል/ይገደባል፤ native capture አይነካም | ስልክ ፈተና በባለቤቱ |

**የፈተና ውጤት መለያየት፦** ከላይ ያሉት 19/19 እና 644/646 የሁለተኛው ዙር **ቀደም ሲል** የተሰሩ ውጤቶች ናቸው፤ የአሁኑን ሦስተኛ ዙር ለውጦች አያረጋግጡም። በዚህ ዙር የተፈቀዱት ብቻ ተሰርተዋል፦ ✅ `git diff --check` · ✅ Manifest + 2 backup XML parse · ✅ `dart format -o none` (10 ተነክተው የተቀየሩ Dart ፋይሎች parse፤ ከእነዚህ `pin_service.dart`፣ `sim_lock_service.dart`፣ `pr2_sim_lock_app_lock_test.dart` 0 changed፤ ሌሎቹ ነባር ፋይሎች ላይ formatter የቅርጸት ልዩነት አሳይቷል፣ ምንም ፋይል አልጻፈም)። 📋 አሁን ፋይሉ 22 tests ይዟል (3ቱ አዲስ)፤ ነገር ግን `flutter test` በባለቤቱ ህግ አልተሰራም። Kotlin test/compile፣ `flutter analyze`፣ build፣ emulator/physical-phone ፈተና አልተሰሩም። Opus 5.5 ግምገማ በprovider ገደብ ስላልተቻለ እንደተጠናቀቀ አይቆጠርም።

**§7h አራተኛ ዙር — የገምጋሚዎች ግኝቶች (Gemini + CodeRabbit) + የባለቤቱ የስልክ ሙከራ (2026-12-04፤ base `93d8757`)፦**

| # | ሁኔታ | አደጋ | ጥበቃ (የተሰራው) | ማረጋገጫ |
|---|---|---|---|---|
| ሀ1 | 5ኛ PIN ወይም አዲስ ሲም ምልክት ማጽዳቱ ከሸፈ፣ ባለቤቱ በOTP + PIN ገባ | አዲሱ ሴሽን ደጋግሞ ይወጣል (የመግቢያ ወጥመድ) | ምልክቶቹ `uid|auth_time` ይይዛሉ። የመጨረሻው OTP+PIN ሴሽን `auth_time` በስልኩ ይቀመጣል (`pb_otp_pin_session`)፤ ከእሱ የቆየ ምልክት ኢንተርኔት ሳይኖርም አዲሱን ሴሽን አይነካም። ሰዓት የሌለው የድሮ ምልክት = ከOTP በፊት። አንድ ህግ፦ `PinService.forcedExitApplies` | Dart pure tests ተጽፈዋል · **አልተሰሩም** |
| ሀ2 | ምልክቱ ወይም `currentUser` አይነበብም | PIN-only መክፈት / የሌላ መለያ መውጣት | Dart፦ `ForcedExit.unknown` → PIN-only ይታገዳል፣ OTP+PIN ይሰራል። Kotlin፦ ማንንም አያስወጣም፤ ያ ማሳወቂያ አይመዘገብም | የስልክ ፈተና |
| ሀ3 | መውጫ በstartup አልተሳካም | የድሮው ሴሽን recovery/listener/watcher ይጀምራል | `_startupForcedExit` ሶስቱንም ያግዳል | የስልክ ፈተና |
| ሀ4 | migration እና ምዝገባ በአንድ ጊዜ | አዲሱ ዝርዝር በድሮው ይተካል | `simLockStoreLock` (leaf lock) + በlock ውስጥ ድጋሚ ፍተሻ · `invalidateCache()` በ`finally` | Kotlin አልተቀናበረም |
| ሀ5 | የሌላ መለያ ምልክት ሲኖር | ቆጣሪው በየሙከራው ይጸዳ ነበር → ያልተገደበ PIN ግምት | ቆጣሪው ከuid ጋር ይታሰራል (`pin_attempt_uid`)፤ የሚጸዳው አንድ ጊዜ ብቻ፤ በመውጣት አይጸዳም | Dart tests ተጽፈዋል |
| ሀ6 | ሰርቨር ሳይደረስ `reached=true` | «ኢንተርኔት ያረጋግጡ» በውሸት ይጠፋል | `PaymentMatchRunner` + `OfferPublisher` → `reached=false` · LoginPage `mounted` + `currentUser` ከ`await` በኋላ | Kotlin አልተቀናበረም |
| ለ1/ለ2 | የሲም ፍቃድና «ይህን ስልክ ንቁ አድርግ» PIN ገጹ ላይ ነበሩ | ቀርፋፋ መግቢያ፤ ኔትዎርክ ይጠበቃል | PIN ካለፈ በኋላ ወዲያው ዋና ገጹ ላይ (`OwnerAfterLoginGate`)። «አዎ» እስኪባል `ensureOwnerCaptureScope` አይሰራም (pending ጥበቃ፣ በmemory ጭምር)። «ተወው» offline ይሰራል → LoginPage፤ «አዎ» ያለ ኢንተርኔት → «እባክዎ ኢንተርኔትዎን ያረጋግጡ» (0 ንባብ፣ connectivity listener፣ አንድ ሙከራ በአንድ ጊዜ)። ልዩ፦ ሱቁ ገና በማዋቀር ላይ ያለ እና «PIN ረሳሁ» (PIN ከመቀየሩ በፊት) እንደነበሩ ይቀራሉ | የስልክ ፈተና |
| ለ3 | ፍጥነት | — | ኔትዎርክ/መስኮቶች ከመግቢያ መንገድ ወጥተዋል · Keystore በአንድ ሂደት አንድ ጊዜ (O158) · `[PERF] login step=… ms=…` logs | **አልተለካም** — ባለቤቱ በlogcat ይለካል |
| ለ4 | የጤና ካርድ | ረጅም ቁልፍ፣ የተለያየ አቀማመጥ | ጽሁፉ በማስጠንቀቂያው ውስጥ · ቁልፉ «ፍቃድ ስጥ» (ለሶስቱም) · አንድ አቀማመጥ | 320×568 widget test ተጽፏል |
| ለ5 | በራስ «ውጣ» (ባለቤትና ሰራተኛ) | በፊት OTP ይጠየቅ ነበር | ታማኝ መውጫ (`signOutToPin`) ተመልሷል፤ ለባለቤት የሲም ፍተሻ `OK` ሲሆን ብቻ (ሲወጣና ሲመለስ)። አዲስ ሲም/5 ስህተት/displaced/ሲም አይነበብም/ፍቃድ የለም/ሌላ ቁጥር → OTP። ቆጣሪው በመውጣት አይጸዳም | የስልክ ፈተና |
| ለ6 | 5ኛ ስህተት መልዕክት | — | «የይለፍ ቃልዎን ከረሱ … «የይለፍ ቃል ረሳሁ» …» + እንግሊዝኛ · `ExistingUserPinScreen` የአማርኛ ቁልፍ «የይለፍ ቃል ረሳሁ» | የስልክ ፈተና |
| O158 | `getPrefs`/`encryptedPrefsOrNull` በየጥሪው Keystore | ቀርፋፋነት (በእያንዳንዱ የባንክ ማሳወቂያም) | የተመሰጠረው instance በሂደት አንድ ጊዜ ብቻ ይፈጠራል፤ plain fallback አይቀመጥም | Kotlin አልተቀናበረም |
| O159 | የPIN ቆጣሪ ማንበብ/መጻፍ ሲከሽፍ | `1` ይመለስ ነበር → ያልተገደበ ግምት | fail closed → 5ኛ ስህተት መውጫ (OTP + ትክክለኛ PIN ይሰራል) | — |
| ሀ1 (ተጨማሪ) | የሲም ማሳወቂያ ያለ ሰዓት ተቀምጧል (native token አልተነበበም) እና የድሮው መለያ ገና signed in | በሰዓት ህጹ «ድሮ» ተብሎ ሊታይ ነበር → እውነተኛ መውጫ አይሠራም (በራሱ ፈለግ) | ሰዓቶቹ ማዘዝ ከማይችሉ የሲም ህጉ ራሱ ይወስናል (`pinReturnDecision`): `SIGN_OUT_NEW_SIM` ወይም ያልተነበበ → መውጫ ይሠራል (fail closed); ሌላ ስም → ድሮ ምልክት (ወጥመድ የለም) | Dart pure test ተጽፏል · **አልተሰራም** |
| O158 (ተጨማሪ) | አንድ encrypted ፋይል በሁለት thread በአንድ ጊዜ ቢከፈት | Keystore race → read error | `encryptedPrefsCreateLock` (cache ሁለት ጊዜ ይፈተሻል); lock ቅደም ተከተል createLock → cacheLock ብቻ | Kotlin አልተቀናበረም |

**በራሱ ፈለግ — ያልተቀየሩና ለባለቤቱ የተገለጹ፦** (1) OTP በኋላ የሱቅ id ባዶ ሲሆን (የrole ልዩነት ወይም ሱቅ ገና በማዋቀር) እና ኢንተርኔት ከሌለ «ኢንተርኔት ደካማ ነው…» እንደፊቱ በPIN ገጹ ላይ ይታያል (`pin_login_screen.dart`፤ የሱቅ id ሲታወቅ ጥያቄው ወደ ዋና ገጹ ይሄዳል)። (2) `OwnerAfterLoginGate.run` በስህተት ከተወጣ የactive-device watcher በዚያ ጊዜ አይጀምርም (captureም አይሰራም)። (3) «PIN ረሳሁ» (Forgot PIN) ፍሰቱ «ይህን ስልክ ንቁ…» እንደነበሩ በዚያው ገጽ ይጠይቃል።

**የፈተና ውጤት፦** `flutter test`፣ `flutter analyze`፣ `./gradlew :app:testDebugUnitTest` **አልሮጡም** (Flutter/Java በስራው ማሽን የለም + CLAUDE.md ህግ 14)። `git diff --check` + `git apply --check` ብቻ ተሰርተዋል።

**§7h አምስተኛ ዙር — ሁለት ትዕዛዞች ብቻ፦ የተሳሳተ ፋይል ማጥፋት + Home ካርድ እስከምላሽ መጠበቅ (2026-12-05፤ base `fed19da`)፦**

| # | ሁኔታ | አደጋ | ጥበቃ (የተሰራው) | ማረጋገጫ |
|---|---|---|---|---|
| 1 | በrepo ስር `ecurity)…` የሚል ፋይል (የ25 ፋይል ስሞች ዝርዝር) | በPowerShell commit ትዕዛዝ ስህተት የተፈጠረ | በ`git rm` ተጠፍቷል፤ ሌላ ፋይል አልተነካም | `git status` → አንድ `D` ብቻ |
| 2 | OTP + PIN በኋላ ዋና ገጹ ፈንታ ሲከፈት፣ ባለቤቱ «ይህን ስልክ ንቁ አድርግ» ከመመለሱ በፊት | `healthForHomeCard()` → `_register(replace: false)`፤ native `effectiveReplace = replace \|\| pending` → የድሮው ሲም ዝርዝር ይተካል፤ «ተወው» ቢልም ቀድሞ ተቀይሮ ይቀራል | `hasPendingOtpActivation(uid)` እውነት ከሆነ → `notRegistered`፤ `_register` አይጠራም። ምዝገባው በ`OwnerAfterLoginGate` (`prepareForCapture` + `notifyHealthChanged`) ብቻ | 7 Dart tests ተጽፈዋል፤ **አልተሰሩም** |
| O160 | ባለቤቱ በዚያ ጊዜ ውስጥ የካርዱን «ሲሙን መዝግብ» ቁልፍ ከተነካ | `fixFromHealthCard` → `_register(replace: false)` → ዝርዝሩ ይተካል | — (ከታዘዙት ሁለት በስተቀር → አልተስተካከለም) | → `SIDE_TASKS.md` O160 · የባለቤቱ ውሳኔ |

**የፈተና ውጤት፦** `flutter test`፣ `flutter analyze` **አልሮጡም** (Flutter በስራው ማሽን የለም + CLAUDE.md ህግ 14)። `git diff --check` + `git apply --check` ብቻ። Kotlin፣ `pubspec`፣ `firestore.rules` አልተነኩም።

## 9. ➡️ ቀጣይ

**ለቀጣዩ AI መነሻ (Handoff — 2026-12-03)፦** PR 1 («አንድ ንቁ የባለቤት ስልክ ብቻ») በ `feat/single-active-owner-device` ላይ ተጽፎ በ `gpt-6.2-sol` ተገምግሟል፤ ባለቤቱ merge + `firebase deploy --only firestore:rules` + የ2-ስልክ ፈተና ካደረገ በኋላ፣ ቀጣዩ የተለየው ስራ **PR 2፦ የሲም ካርድ መቆለፊያ (`subscriptionId`) + የ«አፑን ቆልፍ» `LoginPage` ስልክ ቁጥር መሸፈኛ** ነው (ከመጀመርህ በፊት ለባለቤቱ ዕቅድ አቅርበህ ፈቃድ ጠብቅ)።

## 10. 📚 ትምህርት

1. **Legacy path (ያረጀ መንገድ)** — ኮዱ ተቀይሮ የቀረ የቆየ መሳቢያ። ለምሳሌ ክፍያ ወደ `paymentEvents` መላክ ከ 2026-11-03 ቆሟል፣ መሳቢያው ግን አሁንም Console ላይ ይታያል።
2. **Catch-all rule** — `firestore.rules` መጨረሻ ላይ "ያልተጠቀሰ ሁሉ ይከለከል" የሚል ህግ። ለዚህ ነው `payment_events` እና `users/{uid}/payments` መጻፍ የማይችሉት።
