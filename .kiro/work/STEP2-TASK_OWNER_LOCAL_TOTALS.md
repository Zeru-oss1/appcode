# Step 2 / Owner local ledger — ባለቤቱ የገባ ክፍያ ከስልኩ ያያል

| | |
|---|---|
| **Step / Task** | Step 2 / Owner local ledger |
| **ቀን** | 2026-10-01 |
| **ሁኔታ** | ⚠️ በከፊል — B2/B3 በባለቤቱ ስልክ ተረጋግጠዋል፤ full PaymentRequest → Firestore regression ገና ይቀራል |
| **የሰራው** | AI (Notion AI "AB"), branch `feature/owner-local-totals` |

**የወደፊት UI specification:** [Payment History UI architecture and impact](#payment-history-ui-architecture-and-impact-specification) — specification only, not implemented; Step 2 remains current.

---

## 1. የተሰራው — በቀላል ቋንቋ

ባለቤቱ የደረሰው ክፍያ ወደ Firestore ባይሄድም (ኔትዎርክ ሲጠፋ ወይም server ሲከለክል) በስልኩ ላይ ተቀምጧል። አሁን Home ገጹ ያንን ከስልኩ ያነባል፦ ጠቅላላ ብዛት፣ የብር ድምር፣ እና ስንቱ ተላልፏል / ይጠበቃል / አልተላለፈም። ገንዘብ የላክህበት ("ተልኳል") SMS እና ያልተነበበ SMS አይቆጠርም።

## 2. ለምን አስፈለገ

በፊት Home ከFirestore ብቻ ያነብ ነበር። Firestore `PERMISSION_DENIED` ሲመልስ ክፍያው ስልክ ላይ ቢኖርም UI ባዶ ነበር። ከዚያም ድምሩ ከ20 አይበልጥም ነበር (list limit)፣ የብር ድምር የለም ነበር፣ እና Firestore ላይ የደረሰ ሁሉ "ተላልፏል" ይባል ነበር። Firestore ማንበብ ደግሞ ሁልጊዜ ወጪ (reads) አለው፤ ስልክ ማንበብ ወጪ 0 ነው።

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ
| ፋይል | ምንድነው |
|---|---|
| `lib/services/owner_local_ledger_service.dart` | ከ native SQLite የባለቤቱን ገቢ ዝርዝርና የዛሬ ድምር ያነባል። ስህተት ሲኖር ባዶ ይመልሳል (አይወድቅም) |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/.../NativePaymentDatabase.kt` | አዲስ `getIncomingForOwner` (business+auth ማጣሪያ፣ LIMIT፣ parse-failed ተገልሏል) እና `getOwnerTotals` (COUNT/SUM integer minor)። ነባሩ `getAllForDisplay` `@Deprecated` ተደረገ (አልተሰረዘም) |
| `android/.../MainActivity.kt` | አዲስ channel methods `getOwnerIncoming`, `getOwnerTotals`። `businessId`/`authUid` ከ Dart አይወሰድም — በ native (FirebaseAuth + EncryptedPrefs) ይፈታል፤ ከሌለ ባዶ (fail closed)። የድሮው `getPaymentEvents` አሁን በዚሁ scoped ጥያቄ ይሰራል (በፊት ያለ ማጣሪያና LIMIT ሁሉን ይመልስ ነበር) |
| `lib/owner_screens/today_payments_page.dart` | ድምር ከ local ledger። የብር ድምር መስመር ታክሏል። Recent list ከ local። Firestore ዝርዝር ከ local ጋር **አይዋሃድም**። Refresh፦ ገጹ ሲከፈት፣ pull-to-refresh፣ app resume፣ እና Firestore stream ሲንቀሳቀስ |
| `.kiro/MASTER_GUIDE.md`, `.kiro/PROGRESS.md`, `.kiro/GLOSSARY.md` | ምዝገባ |

### 🗑️ ተሰረዘ
ምንም።

### 📋 ለውጭ ግምገማ
1. `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt`
2. `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`
3. `lib/services/owner_local_ledger_service.dart`
4. `lib/owner_screens/today_payments_page.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | ምንም። (Rule 14 — build/test አልተሄደም) |
| 📋 **ኮድ ተጽፏል ብቻ** | ሁሉም ከላይ ያሉት ለውጦች። የ Kotlin/Dart compile አልተረጋገጠም |
| 🧪 **ባለቤቱ የሚሞክረው** | 1) `git fetch` + `git checkout feature/owner-local-totals` 2) `flutter run` 3) አፑ ክፍት ሆኖ 10 ብር+ ተቀበል 4) Home ላይ ጠቅላላ=1፣ ብር ድምር=ተቀበልከው፣ ሁኔታ ይታያል 5) ኔትዎርክ አጥፍተህ ሌላ ተቀበል → "ይጠበቃል" ይጨምራል፣ ድምር ይጨምራል 6) "ተልኳል" SMS ቁጥሩን አይጨምርም 7) ተመሳሳይ SMS ሁለቴ ድምሩን አይጨምርም |

---

## 5. 💎 Premium ማረጋገጫ

- [x] ምንም entitlement አያነብም፤ ቋሚ ቁጥር (20/50/7/14/1/2) አልተጻፈም። `limit: 20` ለ list መጠን ብቻ ነው (የ plan ገደብ አይደለም)
- [ ] የ plan ገደብ ማስፈጸም የለም (የዚህ task ወሰን አይደለም)

## 6. 🔴 ክራሽ እና ደህንነት

- [x] ሁሉም አዲስ MethodChannel handler በ try/catch፤ `finally` ውስጥ `db.close()`፤ ስህተት log ይደረጋል (ባዶ catch የለም)
- [x] Dart ጎን፦ ማንኛውም ስህተት → ባዶ ውጤት + sanitized log (`runtimeType` ብቻ፣ payment data የለም)
- [x] Fail closed፦ auth ወይም business_id ከሌለ ባዶ ዝርዝር
- [x] Rule 18፦ ማጣሪያ በ `business_id` AND `auth_uid`፤ identity ከ Dart አይመጣም
- [x] Rule 9/11፦ ሁሉም query LIMIT አለው (≤200)፣ ጥሬ SMS አይመረጥም
- [ ] ⚠️ SQLite ንባብ በ main thread (MethodChannel handler) ይሰራል — ነባሩ ንድፍ ተመሳሳይ ነው፤ ጥያቄው ትንሽና indexed ነው። በስልክ <300ms አልተለካም

---

## 7. ⚠️ ያልተሰራ / የቀረ

- ከሰራተኛ **payment request ጋር የተዛመዱ** ክፍያዎችን መለየት — Task 6 (matching/claims) ገና አልተሰራም (`lib/models/` ባዶ ነው)፤ ስለዚህ አሁን በ UI "ለሰራተኛ ተዛምዷል" ማለት አይቻልም። ሲገነባ በ `sync_status` ጎን ሌላ ስቴት ይታከላል
- UI ላይ "ተላልፏል" ቃል አሁንም ከ Firestore የደረሰ ማለት ነው (ለሰራተኛ ማረጋገጫ ማለት አይደለም)፤ ቃሉን መቀየር የ UI ቅጂ ውሳኔ ይፈልጋል
- Messages tab እና `notifications_log_page` አሁንም ከ Firestore ያነባሉ
- Home አሁንም `PaymentMessagesService().init(...)` (Firestore listener) ይጀምራል፤ የ Home ገጽ በዚህ አይመካም ግን reads ይቀጥላሉ። ባለቤቱ listener እንዲቆም ከፈለገ የተለየ ውሳኔ
- አዲስ SMS ሲመጣ ገጹ ክፍት ከሆነ ወዲያው አይታደስ ይሆናል (resume / pull / Firestore tick ብቻ)። native→Dart event ወደፊት
- ባንክ ማጣሪያ (ባለቤቱ ያነቃቸው ባንኮች ብቻ) በ native listener ውስጥ አልታየም — `TRUSTED_SENDERS` ሁሉንም ባንኮች ይቀበላል
- Firestore rules፣ 10 ብር minimum፣ parser፣ sync ኮድ አልተነኩም

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| ባንክ ማጣሪያ በ native ደረጃ የለም (Free 2 / Premium 5 ባንክ በ listener አይፈጸምም) | `PaybirrNotificationListenerService.kt` | 🟠 |
| `getAllForDisplay` አሁንም አለ (deprecated)። መሰረዝ የባለቤቱን ፈቃድ ይፈልጋል | `NativePaymentDatabase.kt` | 🟡 |
| ሁለት local DB (Dart `paybirr.db` እና Kotlin `paybirr_native.db`) | `local_database.dart` | 🟠 |
| 1 ብር ክፍያ Firestore rule (min 10 ብር) ስለሚከለክል `PERMISSION_DENIED` → አሁን local ላይ "አልተላለፈም/ይጠበቃል" ሆኖ ይቆያል፤ በ retry ይቀጥላል | `firestore.rules` | 🟡 |
| `FirestoreSyncManager` retry `PERMISSION_DENIED`ን እስከ 5 ጊዜ ይደግማል (ወጪ) | `FirestoreSyncManager.kt` | 🟠 |

## 9. ➡️ ቀጣዩ ስራ

ባለቤቱ branch ላይ build አድርጎ ይፈትን። ከዚያ `main` ጋር ማዋሃድ። ቀጥሎ Foreground SMS → Firestore regression (10 ብር+)።

## 10. 📚 ትምህርት

| ቃል | ምንድነው | በዚህ task |
|---|---|---|
| **source of truth** | ሁለት ቦታ ሲኖር የቱን እናምናለን የሚለው | ባለቤቱ ገቢ = ስልክ SQLite፤ Firestore = ለሰራተኛ ማጋራት |
| **fail closed** | እርግጠኛ ካልሆነ ባዶ/ውድቅ | auth ከሌለ ዝርዝር ባዶ |
| **integer minor units** | ብርን በሳንቲም መቁጠር | ድምሩ `SUM(amount_minor)`፣ ማሳያ ላይ ብቻ ወደ ብር |

- [x] አዲስ ቃላት GLOSSARY ላይ ተጨምረዋል

---

**✔️ ከመዝጋት በፊት፦**
- [x] `MASTER_GUIDE.md` §5.3 — checkbox + ሊንክ (`[ ]` ምክንያቱም አልተፈተነም)
- [x] `PROGRESS.md` — አንድ ረድፍ
- [x] `GLOSSARY.md` — ተጨምሯል

## ውሳኔ D27 — የላይ ወደ Firestore መስቀል (ለወደፊት Task 6/7)
- **ተወስኗል:** local-first። ወደ Firestore የሚሰቀለው ከሰራተኛ ጥያቄ ጋር የተገናኘ ወይም በባለቤቱ የተረጋገጠ/"አስተላልፍ" የተባለ ክፍያ ብቻ።
- **ለምን:** ግላዊነት (immutable events)፣ ኮታ ትክክለኛ ቆጠራ፣ ወጪ። "ጥብቅ Kotlin ማጣሪያ" የግል እና የንግድ ክፍያ በአንድ ሂሳብ መለየት አይችልም።
- **አደጋዎች (ተቺው ትክክል):** ስልክ ከጠፋ local ledger ይጠፋል (ምትኬ ወደፊት) · ባለቤቱ offline/Doze ከሆነ ተዛማጅ ይዘገያል።
- **አሁን የተደረገው ለውጥ የለም:** sync ኮድ እና rules አልተነኩም። እስካሁን PERMISSION_DENIED የሚደርሱ pending ረድፎች ይቀራሉ — Task 6/7 ላይ ይፈታል።

## ቀጣይ ሥራ ዝርዝር (ባለቤቱ 2026-10-01 የነገረው + AB ያገኘው) — ማንም AI አይርሳ
### ሥራ A (Dart UI)
- Home = ዋና ዋና (highlight) · መልዕክቶች ገጽ = ዋናው ሙሉ ዝርዝር፣ ሁለቱም ከlocal ledger ያነባሉ።
- መልዕክቶች ገጽ ላይ ልክ እንደ Home: "ያልተላለፈ" ምርጫ + ድምር።
- ሁኔታ ቃላት: "ተላልፏል/forwarded" ማለት አሁን Firestore ደርሷል (ለሰራተኛ አይደለም) → ቃሉ ይቀየር፤ ለሰራተኛ ማለት ከጥያቄ ጋር ሲገናኝ ብቻ።
- "Phone" → "Account" (ተደብቆ ከመጣ ተደብቆ ይቀመጥ፤ ቴሌብር = ስልክ ቁጥር)።
- Sender "A" ብቻ የሚያሳይ ስህተት — ሙሉ ስም ይታይ (ምክንያት ገና አልተገኘም)።
- "Received by" = ተዛማጅ ሰራተኛ + "pending ለስንት ደቂቃ" (በአፑ ህግ ጊዜ፤ ቁጥር hardcode አይደለም)።
- UI ጽሑፍ አማርኛ፤ የባንክ መልዕክት ጽሑፍ እንደደረሰ (አይቀየርም)።
- **የታረመ ወሰን:** Firestore physical retention 7/14 ቀን ነው፤ local D26 DELETE + 10,000 cap የተለየና የጸና ነው። UI የተጠበቀውን date window ያሳይ፣ ዘላቂ ዝርዝር/audit ዋስትና የለም። Future UI contract ከታች ያለውን Payment History specification ይከተል።
### ሥራ B (Kotlin)
- ባለቤቱ ያበራቸው ባንኮች ብቻ ይቀመጡ/ይታዩ (Free 2 / Premium 5፣ ቁጥር hardcode አይደለም)።
- ያልታወቀ የባንክ መልዕክት ቅርጽ → ባለቤቱ notification ይደርሰው + UI ላይ "ያልታወቀ መልዕክት" ይታይ (አሁን ይደበቃል)።
- ከ10 ብር በታች pending ሆነው 5× PERMISSION_DENIED retry — ይፈታ (D27 ጋር)።
- አዲስ SMS ሲመጣ Home ወዲያው ይታደስ።
### ሥራ C (ወደፊት)
- ለእያንዳንዱ ባንክ የራሱ parser ፋይል/ፎልደር (አሁን አንድ `NativePaymentParser.kt`)።
- Remote Config regex ፊርማ ማረጋገጫ (Task 9)።
### ተፈትሸው ያላለቁ
- ሁለት local SQLite ፋይሎች (ልዩነት አደጋ) · local ጽሑፍ ማመስጠር አለመኖሩ ያልተረጋገጠ · የ"ሪጀክስ አልተጣራም" ናሙና መልዕክት ገና አልተገኘም።

### ሥራ A — ማስተካከያ 1 (ባለቤቱ ከስልክ ሙከራ በኋላ) 📋
- ያልተላለፈ ሕግ: ክፍያ ለ**30 ደቂቃ** `pending` ("ጥያቄ በማየት ላይ · N ደቂቃ" + ሰርዝ አዝራር)፤ ከዚያ በኋላ `notforwarded` ("አልተላለፈም"፣ ሰርዝ የለም)። 30 የሚኖረው በ**አንድ ቦታ** (`OwnerLocalLedgerService.pendingWindowMinutes`)፤ Task 6 ላይ ወደ settings/Remote Config ይሄዳል። ገጾች በየ1 ደቂቃ ይታደሳሉ።
- Detail: "የተቀበለ ሰራተኛ" (ባዶ OK፤ pending=በመጠባበቅ ላይ፣ 30 ደቂቃ በኋላ=ጥያቄ የለም) · ሁኔታ = በመጠባበቅ ላይ·N ደቂቃ / ተሰርዟል / መልዕክቱ ተጋርቷል / አልተላለፈም።
- Parser: ከ2 ፊደል በታች ስም አይቀበልም (የድሮ/Remote Config regex ቢሆንም generic fallback)። የድሮ "A" ረድፎች አይስተካከሉም (raw SMS አይቀመጥም)።
### ወደ ሥራ B ተጨማሪ
- **አካውንት ቁጥር** (ከ regex "(2519****7951)"): አዲስ column `sender_account` + DB migration ያስፈልጋል → ባለቤቱ ፈቃድ ይስጥ (crash አደጋ፣ በጥንቃቄ)።
- **Historical dismiss proposal — NOT an approved transition:** የeligible source states ውሳኔ ይቀራል፤ manual early pending/processing dismissal remains unapproved; automatic all-status 7/14-day expiry deletion is owner-approved. Manual UI hide ከRDP-42 owner-client expired Firestore cleanup የተለየ ነው። Current rules delete ይከለክላሉ፤ safe retention enforcement በተለየ approved implementation task ይገነባ።

### ሥራ A — ማስተካከያ 2 (የላኪ ስም "A" ሥር መሠረት ተገኘ) 📋
**ባለቤቱ 2026-10-03 በስልክ ፈተነ፦** 30-ደቂቃ ሕግ ✅ · labels ✅ · Home=Messages ድምር ✅ · **ስም አሁንም "A"** ❌

**ሥሩ** (ከእውነተኛ መልዕክት ተረጋገጠ — `You have received ETB 10.00 from Abebaw Abebe(2519****7951)`)፦
የተቀመጠው regex ልክ ነበር። ችግሩ `extractDeepText` ነው — grouped/summary notification
**የተቆረጠ preview** (`...from A…`) **እና** ሙሉውን ጽሑፍ አንድ ላይ ያጣምራል። `find()` **መጀመሪያውን**
ይወስዳል = የተቆረጠው። `"A…"` 2 ቁምፊ ስለሆነ የ `length >= 2` ጥበቃ አላገደውም።

**🔴 ተያያዥ የገንዘብ አደጋ (ከስሙ ጋር አንድ ሥር)፦** ያው የተቆረጠ preview **ብሩንም** ሊቆርጥ ይችላል —
`1,250.00` → `1,2…` → **12 ብር**። Rule 5 ጥሰት። ስለዚህ አብሮ ተዘጋ።

**የተደረገው** (`NativePaymentParser.kt` **ብቻ** — listener/DB/UI አልተነኩ)፦
| ለውጥ | ምን ያደርጋል |
|---|---|
| `preferUntruncated()` | ellipsis ያለባቸው መስመሮች ይጣላሉ — ሙሉ ግጥጥሞሽ ከቀረ ብቻ። ካልቀረ ጽሑፉ እንዳለ ይቀራል (fail-safe) |
| `firstUntruncatedAmount()` | ብሩ ወደ `…` የሚገባ ግጥጥሞሽ **ይዘለላል** (አይጠጋጋም) |
| `extractTelebirrSender()` | `find()` → `findAll()` + **ረዘሙ** ይመረጣል (የተቆረጠ ቢያመልጥም) |
| `cleanSenderCandidate()` | `…`/`.`/`,` ይላጣል፤ **ቢያንስ 2 ፊደል** ይጠይቃል (`"A…"`, `"A."` ይወድቃሉ) |
| `INVISIBLE_MARKS` | የ Samsung bidi/zero-width ምልክቶች ከጽሑፉ ይጠረጋሉ |

`rawText` **አልተቀየረም** → hash/dedupe (idempotency) እንዳለ ነው።

**ያልተነካ / የተገኘ ግን ያልተሠራ፦**
- 🟠 **outgoing + incoming በአንድ notification** ከመጡ `regexOutgoing.containsMatchIn` **ሙሉውን ይጥላል** → ክፍያ ይጠፋል (Rule 6)። ባለቤቱ በአንድ ስልክ ከሲም ወደ ሲም ስለሚፈትን አደጋው እውነተኛ ነው። ገና አልተነካም (ወሰን ውጭ)
- 🟠 **Remote Config ሞቷል**፦ `fetchAndActivate` / `setDefaultsAsync` **በፕሮጀክቱ ውስጥ የለም** (ተረጋግጧል)። ስለዚህ `getString()` ሁሌም ባዶ → **የተቀመጠው (hardcoded) regex ብቻ** ይሰራል። "ባንክ መልዕክቱን ቢቀይር ያለ app-update ማስተካከል" **አሁን አይሰራም** → Task 9 / ሥራ C
- የድሮ `"A"` ረድፎች አይስተካከሉም — **ጥሬ SMS አይቀመጥም** (hash ብቻ)፤ እንደገና parse ማድረግ አይቻልም
- አንድ notification ሁለት የተለያዩ ክፍያዎች ከያዘ "ረዘሙን ስም ምረጥ" የተሳሳተ ሊመርጥ ይችላል (አሁን አንድ event በአንድ notification ይገመታል)

**🧪 ባለቤቱ የሚፈትነው፦** `flutter run` → ከ10 ብር በላይ አዲስ ክፍያ → **ሙሉ ስም** (`Abebaw Abebe`) ይታይ

### ሥራ B1 — "ተልኳል + ገብቷል በአንድ notification" (ባለቤቱ 2026-10-03 ፈቃድ ሰጠ) 📋
**ባለቤቱ ያለው፦** "አንድ ጊዜ ቢቀበል አንድ ጊዜ ቢልክ እንደዚህ መሆን የለበትም · መልዕክቱ ቢቆረጥ እንኳን
ሙሉውን ማንበብ ሚችልበት ነገር ሊኖር ይገባል · ፈጣን መሆን አለበት · በየሰው ሊያጋጥም ይችላል"

**ሥሩ፦** `extractDeepText` ሁሉንም የ notification ጽሑፍ **አንድ ላይ አጣምሮ** ይመልስ ነበር። ከዚያ፦
1. `regexOutgoing.containsMatchIn(blob)` — **አንድ** "transferred" መስመር ካለ **ሙሉው notification ይጣል**
   → አብሮ የመጣ "received" ክፍያ **ይጠፋል** (Rule 6 ጥሰት)
2. የተቆረጠው preview እና ሙሉው ተጣምረው አንድ መልዕክት ይመስሉ ነበር → የተቆረጠው ቀድሞ ይነበብ ነበር

**የተደረገው** (`PaybirrNotificationListenerService.kt`)፦
| ለውጥ | ምን ያደርጋል |
|---|---|
| 🆕 `extractSegments()` | አንድ notification ውስጥ ያለው **እያንዳንዱ መልዕክት ለብቻው** ይወጣል። ምንጮች፦ MessagingStyle (API 24+, try/catch) · `EXTRA_TEXT_LINES` · `BIG_TEXT` · `TEXT` · `SUB_TEXT` · `INFO_TEXT` |
| | **ረዘሙ ይቀድማል**፤ የሌላው **የተቆረጠ ቅጂ** የሆነ ይጣላል (`compareForm` — ellipsis ይላጣል፣ whitespace ይጨመቃል ምክንያቱም preview `\n` በ space ይተካል) |
| ✏️ parse loop | ለ**እያንዳንዱ segment** `parse` ይጠራል። outgoing የሆነው **ያ segment ብቻ** ይተዋል — incoming አይጠፋም |
| ✏️ ማስቀመጥ ፖሊሲ | PARSED ያሉት **ሁሉም** ይቀመጣሉ (ሁለት ክፍያ በአንድ notification ቢመጣ አንዱ አይጠፋም) · ምንም ካልተነበበ **ረዘሙ አንድ** ረድፍ ብቻ ይቀመጣል (ያልታወቀ መልዕክት እንዳይደበቅ) · ንጹህ outgoing ብቻ ከሆነ እንደ በፊቱ ይተዋል |
| ✏️ `db.close()` | ወደ `finally` ገባ (በፊት insert ቢወድቅ DB ክፍት ይቀር ነበር) · DB **አንድ ጊዜ** ይከፈታል ለሁሉም segment |
| ✏️ `extractDeepText` | **አልተሰረዘም** — `extractSegments` ምንም ካላገኘ fail-safe ሆኖ ይቀራል |

**ፍጥነት (Rule 9)፦** ሁሉም በ memory ላይ string ስራ ነው — network/disk የለም። የ DB መክፈቻ ቁጥር
አልጨመረም (1 በ notification)። ⚠️ insert አሁንም በ listener callback (main thread) ላይ ነው —
**ነባር ንድፍ**፣ አልተቀየረም፣ አልተለካም።

**ID / dedupe አልተነካም፦** PARSED = `transactionId` · ያልተነበበ = `COMPOSITE_..._SHA256(segment)_minute`።
አሁን hash የሚሰራው ከ**segment** ነው (ከበፊቱ blob አይደለም) — የድሮ ረድፎች ID አይቀየርም፤ PARSED ረድፎች
ID (txn) ምንም አልተቀየረም።

**ያልተነካ፦** Firestore rules · sync · UI · መረጃ ቤት schema · 10 ብር ገደብ · ባንክ ማጣሪያ (Free 2/Premium 5)

**🧪 ባለቤቱ የሚፈትነው፦** (a) ከሲም ወደ ሲም 10 ብር+ ላክ → **ገቢው ይመዝገብ**፣ የተላከው አይመዝገብ
(b) ሙሉ ስም `Abebaw Abebe` ይታይ (c) ድምሩ አንድ ጊዜ **ብቻ** ይጨምር

**ገና ያልተሰራ፦** አዲስ SMS ሲመጣ Home **ወዲያው** መታደስ (native→Dart event) — የባለቤቱ ፈቃድ ይጠብቃል

### 🔴 ቀጣይ ቅድሚያ — **የአማርኛ የባንክ መልዕክት አይነበብም** (ባለቤቱ 2026-10-03 ጠቆመ) ❌ አልተሰራም
ቴሌብር መልዕክቱን **በአማርኛም** ይልካል (የተጠቃሚው የቋንቋ ምርጫ)። አሁን ያለው ሁሉም regex
**እንግሊዝኛ ብቻ** ነው (`you have received ETB`, `transaction number is`, `balance is`,
`you have transferred`)። ስለዚህ የአማርኛ መልዕክት፦
- ❌ ገቢ ክፍያ **አይነበብም** → `AMOUNT_MISSING`/`PARSE_FAILED` → ባለቤቱ ድምር ላይ አይቆጠርም
- 🔴 **የባሰ፦** የአማርኛ **"ተልኳል"** መልዕክት `FALLBACK_OUTGOING` አያውቀውም → **ገቢ መስሎ ሊቆጠር** ይችላል
  (የወጣ ገንዘብ እንደ ገቢ = የተሳሳተ ድምር። Rule 5/6)

**ከመስራት በፊት የሚያስፈልግ፦** ባለቤቱ **እውነተኛ የአማርኛ ቴሌብር መልዕክት** (ገቢ **እና** የተላከ፣
ቁጥሮች በ `x` ተሸፍነው) ይስጥ። ያለ ናሙና regex መገመት **የተከለከለ** ነው።

---

## Payment History UI Architecture and Impact Specification

**Status: SPECIFICATION ONLY — NOT IMPLEMENTED.** Prepared 2026-10-04 from code inspection of `feature/owner-local-totals` at `07e21d6bf8aab523dad5a5a010a3901f421dcdad`. No application was run. This section owns the future Payment History UI specification; do not create a duplicate `PAYMENT_HISTORY_UI_SPEC.md`.

### 1. Purpose and scope

Specify the smallest safe change to the existing Owner Payment Messages screen and its local-income/status summaries. Preserve PayBirr's FinTech shell, navigation, hierarchy, theme, colors, cards, AM/EN structure and native capture architecture. This is a documentation/design/code-inspection deliverable, not permission to implement UI, queries, models, statuses, cleanup, sync, rules or entitlement services.

### 2. Current project position and inspection limits

**Step 2 — Device Verification remains current.** The next active owner test remains `Foreground Telebirr SMS -> Firestore regression test` with the exact checkpoint chain:

```text
Foreground Telebirr SMS
-> Kotlin capture/parser
-> native SQLite
-> Firestore paymentEvents subcollection
-> owner dashboard
```

**DEVICE-VERIFICATION GAP:** the owner is actively testing implemented code; final end-to-end verification evidence is not recorded here. Earlier partial device observations remain historical evidence, not proof of this future history UI.

**Pre-edit Git evidence:** `git status --short --branch` in the available workspace reported `fatal: not a git repository`; the uncommitted diff could not be inspected. A read-only clone attempt failed because private-repository Git authentication was unavailable. Authenticated GitHub reads confirmed the branch/SHA above. The owner's VS Code working tree is inaccessible: cleanliness, local HEAD and unrelated uncommitted work are **unknown**, not clean. Initial preparation produced a proposed documentation diff without committing. The owner subsequently approved combining both documentation proposals with the existing GitHub code on feature/owner-local-totals. Remote integration is documentation-only; the owner's local tree remains inaccessible. Recheck local status/diff/HEAD before pulling; do not overwrite unrelated local work.

GitHub code search returned `incomplete_results: true` and no matches; this is not evidence of no callers. Inventory below follows pinned directory listings, actual imports, route constructors, widget builders, service methods and Kotlin SQL. Do not claim an exhaustive whole-repository caller census or visual/device verification. Owner active paths and adjacent employee history were inspected; inspect fresh callers again before implementation.

### 3. Authority and mandatory reads

Read [AI_CONTEXT](../AI_CONTEXT.md), [MASTER_GUIDE](../MASTER_GUIDE.md), [RUNTIME_DATA_POLICY](../RUNTIME_DATA_POLICY.md), [PREMIUM_SPEC](../PREMIUM_SPEC.md), [PAYBIRR_RULES](../PAYBIRR_RULES.md), [PROGRESS](../PROGRESS.md) last row and [GLOSSARY](../GLOSSARY.md). Also read this file's historical implementation notes and [STEP2-TASK_D16](STEP2-TASK_D16.md) / [STEP2-TASK_FIRESTORE_PATH](STEP2-TASK_FIRESTORE_PATH.md).

Authority: explicit final owner decisions, then MASTER_GUIDE product decisions, RUNTIME_DATA_POLICY runtime/storage contracts, PREMIUM_SPEC entitlement contracts, then lower-ranked rules corrected by MASTER_GUIDE. Historical notes in this work file are not new authorization. The earlier claim that Messages still reads Firestore and the earlier unlimited-local-UI promise are superseded by CURRENT CODE below and settled D26. The historical age-based request-looking/dismiss UI is a current defect, not a PaymentEvent state-machine rule.

Classification used throughout:
- **CURRENT CODE:** inspected implementation, not proof of correct runtime behavior.
- **SETTLED PRODUCT DECISION:** final 7/14 physical Firestore retention, D26 and V1 scope.
- **FUTURE POLICY TARGET:** required later implementation contract.
- **BLOCKED/DEFERRED:** cannot truthfully expose a feature before prerequisites exist.
- **DEVICE-VERIFICATION GAP:** no completed device sign-off from this inspection.

### 4. Current UI inventory and impact classification

All paths are repository-relative. Pure presentation widgets own no DB queries/listeners; their parent/service supplies data. Page-shell reconstruction is rejected.

| Component / exact file | Class/function and current appearance | Data / query / LIMIT | Lifecycle / status / totals | Future impact |
|---|---|---|---|---|
| `lib/owner_screens/owner_main_screen.dart` | `OwnerMainScreen.build`, `_openPremiumFlow`, `_showUpgradeTeaser`; Home/Employees/Messages/More bottom navigation, white Messages app bar | AppSession, legacy Premium service, Firestore connections; `pages[2]` constructs `NotificationsLogPage` | Parent owns Premium/connection subscriptions and cancels them; `body: pages[_selectedIndex]`, not a retained tab stack | **REUSE** shell/routes unchanged; entitlement consumer migration belongs to its separate prerequisite |
| `lib/owner_screens/notifications_log_page.dart` | `NotificationsLogPage`, `_pickDate`, `_filteredMessages`, `_groupedMessages`; compact header/calendar, search/chips, white summary, dated cards/detail sheet | **Kotlin SQLite**, `recentIncoming(limit: 200)`; filters applied afterward in Dart; no cursor/range argument | Page owns observer, search controller, minute timer and Firestore tick subscription; cancels these except unretained Premium subscription. Age-based UI `status` drives chips; strip sums today's loaded rows | **MODIFY minimally** coordinator/header/predicates; **ADD** small date/unresolved controls, no new screen |
| `lib/owner_screens/today_payments_page.dart` | `TodayPaymentsPage`, `_reloadLedger`, `_buildTodayStatsContent`, `_buildInsightCard`; blue fixed header, today counters, existing insight, recent cards/quick actions | **Kotlin SQLite**, `todayTotals()` aggregate plus `recentIncoming(limit: 20)` | Owns observer/timer/stream/animation/scroll lifecycle. `forwardedCount=0`, waiting display uses all local count, unsynced combines waiting+failed. Insight percentage/sparkline is placeholder, not actual weekly totals | **REUSE** hierarchy/insight unchanged; **MODIFY** status labels/aggregate consumer only after data prerequisites; do not add charts |
| `lib/owner_screens/widgets/home/recent_messages_section.dart` | `RecentMessagesSection.build`, `_openDetail`; title, View all, shared MessageCard/detail | Parent's local list; `messages.take(3)` is preview size, not history pagination | Stateless; age-based card status, session ignore mutates row UI hint | **REUSE** layout/View all; **MODIFY** canonical status consumption and pre-expiry manual-action guard and retention-race awareness |
| `lib/owner_screens/widgets/messages/messages_search_filter_section.dart` | `MessagesSearchFilterSection`, `_chip`, `_bankChip`; existing horizontal chips/search | Parent list plus BankFilterService stream; no query itself | Stateless; All/Forwarded/Pending and bank filter share one selected string; pending combines UI pending/notforwarded | **MODIFY** inputs/labels minimally; reuse chip visual language, separate status selector from bank selector |
| `lib/owner_screens/widgets/messages/messages_stats_strip.dart` | `MessagesStatsStrip.build`; existing total/forwarded/pending card with eye toggle | Passed `double totalIncome`, counts | No listener; fixed Today label and `toStringAsFixed(0)` hides minor-unit fraction | **MODIFY** label/format and typed minor-unit input; reuse card/eye style |
| `lib/owner_screens/widgets/messages/message_card.dart` | `MessageCard`, `_StatusChip`, `StatusBadge`, `elapsedLabel`, `formatAmountEtb` | Parent local UI map; display amount only | Age/request-looking pending card offers Dismiss; normal-card statuses collapse unknown to Not forwarded; StatusBadge fallback differs. Server status shown only on pending layout | **MODIFY** status/validity inputs and safe actions; retain card geometry, bank badge and amount formatting |
| `lib/owner_screens/widgets/messages/message_detail_sheet.dart` | `MessageDetailSheet`, `_statusText`, `_employeeFallback`; bank/amount/sender/account/employee/status/time/ref, Copy/Share | Same supplied map; rawSms is empty in active service | No listener; age-based request fallback, Share is coming-soon, masked account absent | **REUSE** sheet/copy structure; **MODIFY** explicit recorded/notification time and separate sharing/request status. Do not activate raw-SMS sharing |
| `lib/owner_screens/widgets/messages/messages_empty_and_loading.dart` | `MessagesEmptyState`, `MessagesSkeletonLoading`; inbox/refresh and static skeleton | Parent state only | Empty copy assumes Today; skeleton dismissal is currently fixed-delay page logic, no distinct error | **REUSE** visuals; **MODIFY** range-aware strings/state inputs; **ADD** small inline retry/error state |
| `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart` | `OwnerDashboardPage`; business/employee onboarding, Skip/Continue | Firestore connections/business setup, not payment income | Owns controllers/connection stream/action guards | **REUSE unchanged**; this is onboarding, not the Home income dashboard |
| `lib/owner_screens/owner_more_page.dart` and `more/widgets/premium_status_card.dart` | `OwnerMorePage`, `PremiumStatusCard`; existing plan/status/upgrade card | AppSession + legacy PaymentLimitService; remaining days placeholder | More owns/cancels Premium stream; no payment-history aggregate | **REUSE** navigation/layout; entitlement/status repair is **DEFERRED** to Task 2/11, not a history rewrite |
| `lib/owner_screens/payment_premium_page.dart` and `widgets/premium/step1_choose_plan.dart` | `PaymentPremiumPage`, `Step1ChoosePlan`; three-step plan/payment/success flow | `dummyPremiumPlans`, `dummyBankAccounts`; delayed simulated submission | Local state; not verified subscription purchase/approval | **DEFER** purchase integration; history must not route a teaser into mock-price/mock-success flow |
| `lib/owner_screens/widgets/premium/upgrade_bottom_sheet.dart` | `showUpgradeBottomSheet`; existing compact teaser/See Plans | Static benefits and callback | No query; old employee/bank/report claims are not current authoritative benefits | **MODIFY** optional benefit-only inputs later; reuse container/style, not stale benefit copy |
| `lib/owner_screens/widgets/premium/premium_models.dart` and `benefits_list.dart` | `PremiumColors`, `PremiumPlan`, `dummyPremiumPlans`, `PremiumBenefitsList` | Design tokens + mock prices/accounts/static report claims | No history logic; mock data is non-authoritative | **REUSE** applicable tokens only; **REJECT** mock pricing/reports in history CTA |
| `lib/owner_screens/widgets/recent_message_tile.dart`, `notification_log_tile.dart`, `lib/shared_widgets/transaction_tile.dart` | `RecentMessageTile`, `NotificationLogTile`, `TransactionTile` | Supplied data; older simpler status/whole-ETB display | No active caller in the inspected Owner Messages/Home path; whole-repo absence not proved | **REUSE unchanged / do not delete**; do not replace active MessageCard with these older alternatives |
| `lib/employee_screens/employee_main_screen.dart` and `history/employee_history_page.dart` | `EmployeeMainScreen` calls `EmployeeHistoryScreen`; sliver history with preset date sheet/search/status/bank chips | **Memory**, SharedTransactionService; loads all memory transactions then reveals 20 more at a time | Owns scroll/search controllers; today/yesterday/week/month/custom-day filter, no entitlement bounds; success-only `fold<double>`; summary label remains Today for other ranges | **DEFER** employee data repair to its owners; **REJECT** copying this page/data model into Owner UI |
| `lib/employee_screens/history/history_search_filter_bar.dart`, `history_summary_card.dart`, `history_states.dart`, `transaction_list_card.dart`, `transaction_detail_sheet.dart`, `transaction_model.dart` | `HistorySearchBar`, `HistoryFilterChips`, `HistorySummaryCard`, `EmptyHistoryState`, `HistorySkeletonList`, `TransactionListCard`, `TransactionDetailSheet`, `TransactionModel` | Passed employee memory models; model includes mock generator and double amounts | Employee screen inspected uses its own inline filter/card/empty/summary builders and imports detail/model; standalone helpers not active there. Pending is mapped to expired elsewhere, labels inconsistent | **REUSE unchanged** outside Owner scope; only SDK picker/chip patterns are reference, not shared financial/status semantics |
| `lib/core/core/app_colors.dart`, `lib/app_theme.dart`, `lib/main.dart` | Active Owner `AppColors`; alternative theme/token file; `PayBirrApp` | Presentation/startup only | Main currently constructs ThemeData directly, not `buildAppTheme()` | **REUSE unchanged**; no theme consolidation, global color replacement, new navigation or startup changes |

### 5. Current data-source map and service registry

| Exact file / symbol | Source and current query | Bound / lifecycle / authority | Required future change |
|---|---|---|---|
| `lib/services/owner_local_ledger_service.dart`: `OwnerLocalLedgerService.recentIncoming`, `_mapRow` | MethodChannel `com.example.paybirr/notification_listener` → `getOwnerIncoming`; source_event_time preferred for UI date, created_at fallback | List limit caller-supplied; maps age to UI pending/notforwarded/ignored; syncStatus retained separately; session-only static ignoredIds | **MODIFY** to typed scoped/ranged/cursor results with validity, sharing and request axes; no UI age inference for sync state |
| Same file: `todayTotals`, `OwnerLedgerTotals`, `_bucket` | Local calendar-day fromMs/toMs → `getOwnerTotals`; integer counts/sums | Aggregate not limited to preview rows; only today wrapper, no amount-per-status fields; unknown statuses default to waiting; platform errors return empty/zero | **MODIFY** general range aggregate and explicit result/error categories; unknown status needs review, not guessed waiting |
| `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`: `resolveOwnerScope`, channel handlers | FirebaseAuth UID + EncryptedPrefs businessId, not Dart identity; getOwnerIncoming/getOwnerTotals | Nonempty scope fail-closed; DB closed in finally; handlers currently synchronous. `getFailedEvents` separate legacy handler lacks equivalent scope/LIMIT | **MODIFY later** bounded history/review read API, native range validation and background DB execution; **REJECT** reusing unscoped getFailedEvents |
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt`: `getIncomingForOwner`, `getOwnerTotals`, `incomingOnlyClause` | Native `paybirr_native.db.payment_events`, scope business_id + auth_uid; aggregate on created_at; list ordered created_at DESC | List 1..200, no range/cursor; SQL SUM/COUNT grouped sync_status. Positive amount plus exclusion of dead_letter with exact Permanent parse failure reason, not explicit PARSED predicate | **MODIFY later** common validity/range/filter predicate, projection and stable cursor; preserve native source of truth |
| `lib/services/payment_messages_service.dart`: `PaymentMessagesService.init`, `_mapToUi`, `stop`, `dispose` | Firestore `businesses/{businessId}/paymentEvents`, orderBy createdAt DESC, limit(20), no range/cursor; maps every doc to UI forwarded | Shared singleton; same-business init no-op, generation guard; pages subscribe for refresh ticks. stop for logout/reset, permanent dispose app-owner only. Error emits [] | **DEFER/MODIFY** only approved bounded server-sharing queries; never use its 20-row list or business daily counter as owner-income total |
| `lib/services/payment_limit_service.dart`: `initialize`, `_checkPremiumValid`, `_cleanOldPayments` | Legacy users/{uid}.isPremium and users/{uid}/payments; retention-window success count, wrong daily-limit constants | Unbounded count/cleanup query, no proper error callbacks; missing expiry treated as indefinite Premium; singleton streams | **NON-AUTHORITATIVE for future history entitlements**; callers/rules migration separate Task 2. Do not activate/reuse its cleanup |
| `lib/services/bank_filter_service.dart`: `BankFilterService` | In-memory bank config/broadcast, legacy free/enabled flags | Singleton; no native entitlement enforcement | Reuse display-name/filter patterns; future allowed-bank enforcement from shared Entitlements, not duplicated widget logic |
| `lib/services/app_session.dart`: `AppSession` | SharedPreferences + memory; legacy Premium defaults true and debug propagation | Not authority for subscription; account-switch reset leaves Premium flag untouched | **DEFER** prerequisite migration; history must not trust debugSetPremium/isPremium |
| `lib/services/local_database.dart`: `LocalDatabase` | Separate Dart `paybirr.db`, legacy status/TTL/deletion methods | Deprecated/non-authoritative queue under current Kotlin architecture; multiple unbounded reads | **REJECT** switching Owner history to this DB or reviving Dart sync |
| `lib/employee_screens/shared_transaction_service.dart`: `SharedTransactionService.toTransactionModels`, addTransaction | In-memory completed transactions; optional legacy users/payments write | No owner-ledger authority; seedDemoData is no-op; pending→expired mapping, unknown bank→Telebirr fallback | **REJECT** source/model reuse for owner income; no employee PaymentEvent writer |
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentParser.kt` / `PaybirrNotificationListenerService.kt` | Capture/parse/dedupe/native insertion before sync | PARSED and OUTGOING_REJECTED explicit; CBE unsupported in current parser; Telebirr AM amount pattern exists but sender extraction inspected remains EN/from-based. Native source_event_time is notification postTime, not parsed bank receipt date | **REUSE unchanged in this task**; defects/parser verification belong to Step 2/Step 3, never guessed by UI |
| `android/app/src/main/kotlin/com/example/paybirr/FirestoreSyncManager.kt` / `FirestoreSyncWorker.kt` | Immediate set(merge)/worker batch, then markSynced after acknowledged completion | No authoritative counter transaction despite transaction comments; no native local_only_over_limit transition; timestamps from local rows, not server-authenticated age | **BLOCKED prerequisite**; don't implement sync from history UI; RDP-57 transaction contract remains separate |
| `firestore.rules` | PaymentEvent read/create owner only, update/delete denied | No employee membership-safe event read, no physical-retention deletes, timestamp type-only validation | **REUSE unchanged in this task**; later rule enforcement is required, never simply loosened |

### 6. Current totals logic and inclusion audit

**CURRENT CODE — Home:** `todayTotals()` sends device-local calendar-day bounds. Native SQL filters `business_id AND auth_uid AND created_at >= fromMs AND created_at < toMs AND incomingOnlyClause`, then COUNT/SUM by sync_status. Dart sums integer minor units across all buckets. This is not computed from the 20-row recent preview.

**CURRENT CODE — Messages:** `_reloadLedger()` loads latest 200 local incoming rows without a date predicate. `_filteredMessages` applies selected single date/search/bank/UI-status afterward. `_totalIncome`, `_todayPendingCount`, `_forwardedCount` instead use `_todayMessages` from the unfiltered loaded list. `_pendingCount` covers all loaded dates. `_totalIncome` adds integer amountMinor then divides only for display; MessagesStatsStrip rounds display to whole ETB.

| Candidate inclusion | Home native aggregate | Messages strip / list | Finding / future requirement |
|---|---|---|---|
| Previous days outside selected range | Excluded for today's created_at range | Strip stays Today regardless selected list date; recent list defaults all loaded dates | Confirmed selected-range/list-summary mismatch; no claim Home counts all previous days |
| Outgoing | Positive-only predicate does not explicitly check parse_status/direction; normal capture rejects supported outgoing | Same incoming list predicate | Normal capture exclusion exists; SQL itself is not a complete validity proof; no demonstrated device overcount asserted |
| Duplicates | id primary key + persistent dedupe upstream | Same records, no local/Firestore union | Same-ID duplicate row prevented; weak fallback/global dedupe/insert-race risks remain, no universal uniqueness guarantee |
| Malformed / unknown / unparsed | Exact permanent-parse-failure dead_letter excluded; no general PARSED whitelist | List cannot show excluded parse failures, projection lacks validity/reason | Review evidence invisible; stronger predicate/projection required |
| dead_letter | Other reasons with positive amount can enter income and failed bucket | Such records may enter list; age UI status hides distinction | Status alone never confirms income; independently valid PARSED income and diagnostic records must be distinguished |
| pending / processing / syncing | Included when incoming predicate passes; default bucket waiting | Included but UI status determined by elapsed 30-minute request-looking window | Inclusion in local income is not inherently wrong; collapsing sharing and request states is wrong |
| failed sharing | Included when incoming predicate passes | Included; same age-based UI status as other records | Valid payment may be failed sharing; do not label failed customer payment |
| local_only_over_limit | Native status/transition absent; unknown status would default waiting | No real local-only bucket | BLOCKED; never infer from count threshold, age or permission-denied alone |
| Other business/account | Both native ledger reads dual-key scoped | Same scoped bridge | Existing isolation predicate present; maintain it and reject stale responses after identity changes |
| Outside entitlement retention | Today wrapper not entitlement-gated; list no cutoff | Single-date picker starts 2024; no entitlement bound | Confirmed missing history entitlement gate, not a query-driven deletion mechanism; all-status age cleanup is separately owner-approved |
| PaymentRequest / request expiry | Native ledger table has no PaymentRequest rows in inspected path | Age UI pending/notforwarded is not a real request relation | Never inject requests/expired requests into income totals |

### 7. Confirmed current defects and limits

1. Messages sums/counts only the loaded 200-row slice; a busy day can be undercounted. Home native aggregate is not capped by its 20-row preview.
2. Selected date/search/bank/status list filters do not control Messages Today summary; all-loaded pending badge has another scope.
3. Native totals filter created_at; list/UI dates prefer source_event_time. Late notification/insert around midnight can disagree; notification time is not guaranteed bank transaction time.
4. UI status is age/request-looking pending/notforwarded/ignored, not persisted sync status. Home forwarded is hardcoded zero; waiting is all totalCount; failed display combines waiting+failed.
5. No per-status monetary breakdown, no local-only native state, and no bounded owner review reader for excluded parse failures. Current data cannot support six truthful money chips by simply relabeling widgets.
6. Unknown sync status falls into waiting; amount/reason predicate is weaker than explicit payment-validity validation. No demonstrated actual cross-business/outgoing/duplicate overcount is claimed without device evidence.
7. No local/remote cursor history pagination. Employee visibleCount slicing is not DB pagination and must not be copied.
8. Errors can appear as empty/zero; Messages loading ends after a fixed delay and its Premium listen handle is not retained/cancelled. No generation token on the inspected ledger page reloads.
9. Messages summary rounds cents away; shared/card/detail labels are inconsistent; Dismiss marks in-memory ignored, not a persisted deleted/resolved state, and does not authorize early manual pending/processing dismissal.
10. Legacy Premium/debug/mock-price/benefit flow is not an entitlement authority; history CTA cannot truthfully inherit it unchanged.
11. Physical local cleanup removes rows available to SUM and audit detail. A retained-window total is not lifetime income; no audit/restore/aggregate-preservation guarantee is made. Summary preservation is NOT added to V1 by this spec.
12. Retention/timestamp/rule/transaction prerequisites are not implemented by this task. Static inspection cannot certify no crashes or complete runtime correctness.

### 8. Settled UX requirements and review decisions

| Review question | Decision | Reason and smallest accepted change |
|---|---|---|
| 7/14 presets or one complex control? | **APPROVE** one compact row with 7-day and 14-day choices | Fits existing horizontal chip language; Free sees locked 14-day Premium, Premium can select either; one controller, no duplicate calendars |
| Custom date range worth V1 complexity? | **MODIFY** SDK-based optional range selection after query/entitlement prerequisites | Reuse existing calendar affordance; Flutter SDK showDateRangePicker only, inside allowed bounds. Presets ship first; no new package or custom calendar |
| Status summaries chips/cards/tabs/expandable? | **MODIFY** existing stats card plus one small expandable unresolved section with chips | No six large money cards or new tabs; count-first chips, correct amount summaries only when real aggregate fields exist |
| Same screen or linked unresolved route? | **APPROVE** same Messages screen, separate clearly titled expandable subsection | No new navigation; always-visible unresolved counts prevent false impression all shared; bounded reader for details |
| Show locked 14-day option to Free? | **APPROVE** always visible in the compact row | Discoverable benefit without attempting older unauthorized reads |
| Upgrade CTA harm flow? | **MODIFY** tap-triggered benefit-only sheet, not blocking banner or modal on entry | Reuse visual style after removing stale claims; no mock price, fake activation or automatic navigation to mock purchase |
| Current model/query misleading? | **DEFER** truthful status amounts/full history until backend read/status contracts exist | Avoid false completeness, list-derived totals, fake local-only/shared buckets and permission-denied relabeling |
| What waits for EntitlementsService? | **DEFER** all live history window/gating/expiry behavior | Shared business entitlement source and fail-closed normalization required; no local debug Premium replacement |
| What preserves layout? | **APPROVE** header row/range label, chip input changes, existing card/sheet states, bounded coordinator | No shell/dashboard/theme/navigation rebuild; no new charts/animations |

**REJECT:** copying EmployeeHistoryScreen wholesale, adding another owner history route, reviving legacy Dart DB/sync, mock pricing/advanced reports/manual entry/export, age-derived sync statuses, arbitrary dismiss/delete transitions, and correctness through deletion. LATEST OWNER AMENDMENT accepts all-status physical age deletion at Free 7/Premium 14; it supersedes the previous protected-status exemption. No early manual dismissed transition is invented.

### 9. Free behavior

Entitlements.retentionDays supplies the effective Free history window, centrally defined as 7 days. Default selects latest allowed window. Show its explicit effective From/To. Existing single-day selection may remain within the same window; range selection need not be enabled for Free. Locked 14-day Premium choice shows a brief benefit explanation only; no older query, subscription write, mock price or fake Premium activation. Upgrade cannot restore previously physically deleted 8–14-day records.

### 10. Premium behavior

Valid business Premium entitlement permits 7-day or full 14-day preset, plus an optional custom range entirely inside currently retained entitlement bounds. Labels derive from central entitlement/preset definitions, not repeated widget literals/booleans. Do not promise all 14 days are populated on first upgrade; local hard-cap/retention, delayed capture and clear-data/uninstall can mean history is incomplete.

### 11. Expired/missing/malformed Premium behavior

Use RDP-46/RDP-47/RDP-48/RDP-49: business subscriptionTier + premiumExpiresAt through EntitlementsService. Missing/unreadable/malformed/expired state fails closed to Free. Cancel/invalidate old range work, clear out-of-window cached/history/detail state, reset cursors and clamp selection visibly before another render/query. Lifetime of a screen must include expiry re-evaluation even if a Firestore field does not change. No UI-driven cleanup, tier write or history wipe. Unresolved evidence remains separately visible only within its applicable retention window; it also expires regardless of status.

### 12. Date-range and bounded query contract

**FUTURE POLICY TARGET:** one immutable request descriptor owns effective entitlement window, selected half-open range `[fromMs, toMs)`, scope generation, canonical timestamp, normalized bank/search predicates, status selection and cursor. List and monetary aggregate must not use different financial predicates or clocks.

- Use a rolling entitlement duration for presets, not named calendar week/month. Capture one now per request; intersect every selection with the allowed window and no future instants. Calendar From/To are inclusive labels; query end is exclusive. If a boundary day is partial, show a short partial-day/time note rather than claim a full day.
- **Implementation blocker:** explicitly settle the canonical local history timestamp/timezone before adding SQL. Current created_at totals and source_event_time list cannot remain mismatched. Notification postTime is not a bank receipt timestamp. Keep recorded time and notification time distinct; never silently relabel either as verified bank payment time.
- Custom picker uses SDK controls and allowed first/last dates; validate again in coordinator and native reader. Cancel returns unchanged selection. Invalid or reversed ranges are rejected, not silently broadened. Entitlement downgrade invalidates pending selections.
- Native reader continues resolving businessId/authUid natively; do not trust identity supplied by Dart. Validate date bounds/page size, use parameterized SQL, explicit projection, integer minor units and background execution. No parse/network/cleanup in build().
- Query before applying LIMIT: scope + canonical time + confirmed validity/direction + authorized bank/search + explicit sharing category. Order by canonical time DESC and stable id DESC; next page keyset cursor uses both values. Cursor resets on range/filter/identity/entitlement changes. Page size is a performance parameter, not daily sharing limit.
- A separate aggregate uses the same base range/bank/search/validity predicate over retained rows; it is not SUM of loaded pages. Status-chip selection narrows the displayed list; label the recorded-income card as covering all sharing states in the selected range, and present the selected category/count explicitly. Never imply that a category list equals the full card amount.
- Search must be Unicode-safe and scoped, escape wildcard inputs where SQL LIKE is used, and be bounded/debounced. If full retained-range search is unavailable, label search as loaded-results-only and do not claim global completeness; this is not acceptance for the final query phase.
- Remote reads, if separately approved, use business subcollection + trusted cutoff/range + bounded cursor query; the business daily sharing counter is not an income sum. Rules are not filters; do not query broadly and hide unauthorized docs afterward.
- Review counts/pages use a separate scoped operational predicate within the SAME effective retention age. Expired unresolved records have no indefinite exception; exclude them from display/retry and clean them under the owner-approved backend contract. UI filtering is not deletion and must not run cleanup. No outside-window review archive or hidden unlimited-history bypass.

### 13. Status presentation: independent axes

**LATEST OWNER DECISION:** no eligible request match = native SQLite-only, no Firestore PaymentEvent. Max 3 concurrent active requests per employee; exact admission/cancellation/state enforcement is a model/rules prerequisite. Task 6/7/8 matching, exclusive claim and owner verification remain separate from sharing acknowledgement; runtime §8.7 owns the publication gate.

**Global versus per-record UI:** “መጋራት ለጊዜው ቆሟል / Sharing paused” is a global banner only. Preserve row-level shared/eligible waiting/processing/failed/local-only and separate matching/verification labels. It must never turn all rows into one paused state, erase successful sharing receipts or imply a customer payment failed. Waiting-for-match is not a failed upload and does not initiate blind send retries.

Do not map all concepts into one `status` string. Preserve independently:
1. **Payment validity/direction:** valid parsed incoming versus rejected outgoing/unknown/malformed.
2. **Sharing/sync state:** pending, processing, synced, failed, local_only_over_limit; legacy syncing normalized centrally only after backend mapping is documented.
3. **PaymentRequest/matching state:** separate relationship and its own 30-minute expiry, not inferred from payment age.
4. **Retention eligibility:** physical cleanup authorization, not customer payment success or request expiry.

Use centralized AM/EN copy/status mapping for card, detail, Home and summaries. Unknown persisted status becomes Needs review, not success or guessed pending. `ignored` is currently a session hint only; do not turn it into persistent dismissed or deleted status. No early manual pending/processing dismiss/delete control; automatic all-status age cleanup is a separate backend policy. Dismissed eligibility remains unresolved; this spec invents no transitions.

Main retained history may show valid incoming payments in any sharing state, with explicit labels. Unresolved section contains actionable sharing/review summaries and bounded detail views; a record can appear there and in main history without being counted twice. Retained unresolved counts remain visible even when normal history is empty; do not count already-expired records as indefinitely retained evidence. No request, failed parse or unknown amount enters income because a status label exists.

### 14. Owner recorded income versus server-confirmed/employee-shared totals

Let `Q` be one scoped, selected-range, bank/search predicate with independently confirmed parsed incoming validity, positive integer minor amount and canonical deduplicated event identity. Never add local rows and Firestore copies together.

| Total / control | Source / inclusion | Exclusion / honest label / blocker |
|---|---|---|
| A. Recorded local income | Native Kotlin SQLite aggregate over Q; ALL valid incoming includes request-unmatched local records, pending, processing, confirmed sharing, valid failed sharing and local-only | Exclude outgoing, malformed/unparsed/unknown validity, duplicate, wrong scope/range and PaymentRequests. dead_letter status alone proves nothing; independently confirmed valid payment may still contribute, with Needs review marker |
| B. Server-confirmed sharing | Native aggregate over Q with successful server acknowledgement recorded by sync; synced receipt is the available basis, not UI forwarded | Label **Server-confirmed sharing**, not employee saw/received/claimed it. Acknowledgement/idempotency reconciliation is prerequisite; do not manufacture zero while unavailable |
| Actual employee-shared total | Future business-scoped, membership-validated employee-safe Firestore PaymentEvents/matching view under Tasks 6–8 | Not provided by current employee memory/history service, local UI forwarded, today's business counter or a 20-document snapshot. **BLOCKED/DEFERRED**, no employee writer or owner balance exposure |
| C. Not yet shared | Native Q aggregate for publication-eligible matched pending + processing; count chips may show each separately | Exclude failed/local-only/unknown and age-derived request-looking status; legacy syncing normalization must be defined |
| D. Sharing failed | Native Q aggregate for failed sharing with independently valid payment | Customer payment did not thereby fail. Unparseable/review-only records not counted as valid failed income |
| E. Local only | Native Q records not published: waiting-for-eligible-request-match versus explicit local_only_over_limit must have distinct reasons/counts | No inferred reason from count/error/age; matching reason + over-limit status contracts are **BLOCKED**, not fake zero. Unmatched valid amounts still contribute to A; no matching-based exclusion from local income |
| F. Needs review | Separate native scoped bounded review reader for unknown/unparsed/dead-letter/otherwise unresolved records | Count/evidence, not confirmed-income amount by status. A independently valid row may overlap this operational category; do not assert A=B+C+D+E or add F money to A without a complete disjoint classification |

All monetary calculations stay integer minor units until display. Exclude duplicates by identity, not amount/time heuristics. Totals describe **retained records in the selected range**, not lifetime income or guaranteed complete bank/account income. Show local/device coverage and availability; capture gaps and physical deletion cannot be recovered by a label or pagination.

### 15. Empty, loading, error and partial states

Reuse MessagesSkeletonLoading/MessagesEmptyState visuals. Loading follows actual request state, not a fixed delay. Preserve existing in-scope data during transient refresh and label stale/partial results; immediately clear wrong-account/out-of-entitlement data. Distinguish: no payments in range; no filter matches; no capture permission; no valid auth/business scope; unavailable local read; remote sharing unavailable; needs review; page-more failure. Errors must not become a successful zero-income assertion. Retry is bounded, no full scan, and cannot write/cleanup. Range/bucket changes invalidate late callbacks. Empty history does not erase unresolved counts.

### 16. Accessibility and AM/EN wording

Reuse `isAmharic` patterns, not a new localization framework. One shared copy table for all consumers; accessible text+icon, not color alone. Interactive hit targets at least Flutter's normal 48 logical pixels; flexible rows/wrap/horizontal scrolling at large text scale, avoid truncating financial amounts and date bounds. Test plans include Amharic names, mixed-script refs, bidi-safe date/number layout, screen-reader locked/selected states and amount-hide semantics. Do not normalize or rewrite stored bank evidence. Mask account information; do not invent employee names or phone numbers.

| Meaning | English | Amharic |
|---|---|---|
| Window | Last 7 days / Last 14 days | ያለፉት 7 ቀናት / ያለፉት 14 ቀናት |
| Bounds | From: … To: … | ከ፦ … እስከ፦ … |
| Income A | Recorded local income — selected range | በስልኩ የተመዘገበ ገቢ — በተመረጠው ጊዜ |
| Sharing B | Server-confirmed sharing | በሰርቨር የተረጋገጠ መጋራት |
| Pending | Waiting to share | ለመጋራት በመጠባበቅ ላይ |
| Processing | Sharing in progress | መጋራት በሂደት ላይ |
| Failed sharing | Sharing failed — payment may still be valid | መጋራት አልተሳካም — ክፍያው ትክክል ሊሆን ይችላል |
| Local only | Local only — sharing limit reached | በስልኩ ብቻ — የመጋራት ገደብ ደርሷል |
| Review | Needs review | ግምገማ ያስፈልገዋል |
| Waiting for match | Waiting for request match — local only | ከጥያቄ ጋር መዛመድ ይጠብቃል — በስልኩ ብቻ |
| Unresolved section | Sharing/review needs attention | መጋራት/ግምገማ ያልተጠናቀቀ |
| Lock | 14 days — Premium | 14 ቀናት — Premium |
| CTA | Learn about Premium | ስለ Premium ይወቁ |
| No matches | No payments in this range | በዚህ ጊዜ ክልል ክፍያ የለም |
| Read error | Unable to load payments. Retry. | ክፍያዎችን ማምጣት አልተቻለም። ድጋሚ ይሞክሩ። |
| Quota / sync pause | Sharing paused. Recorded payments remain local until their retention expiry. | መጋራት ለጊዜው ቆሟል። መዝገቦች የማቆያ ጊዜያቸው እስኪሞላ በስልኩ ይቆያሉ። |

Wording is a future shared-copy contract, not proof that matching/current status fields exist. Do not call recorded-on-server payments employee-received without independent evidence.

### 17. Reusable design boundaries

**REUSE unchanged:** OwnerMainScreen scaffold/nav/app bar, Home header hierarchy/quick actions, onboarding OwnerDashboardPage, AppColors imported by current Owner widgets, active card/bank-badge/detail-sheet shapes, existing visibility toggle intent, existing SDK calendar styling and pull-to-refresh conventions.

**MODIFY minimally:** Messages coordinator, range label/calendar affordance, MessagesStatsStrip labels/minor-unit formatter, existing search/chip inputs, MessageCard/Detail status-only sections, RecentMessagesSection status consumer, real loading/error state integration. **ADD small:** compact preset/range control, expandable unresolved subsection, bounded Load more/retry affordance. Do not reuse employee success/expired enum as owner sync state. Do not consolidate duplicate theme files or remove older unused-looking widgets without permission. Do not activate the existing Share placeholder or add new animation/chart/navigation.

### 18. Exact files likely to change later, not now

Primary minimal UI scope:
- `lib/owner_screens/notifications_log_page.dart`
- `lib/owner_screens/widgets/messages/messages_search_filter_section.dart`
- `lib/owner_screens/widgets/messages/messages_stats_strip.dart`
- `lib/owner_screens/widgets/messages/messages_empty_and_loading.dart`
- `lib/owner_screens/widgets/messages/message_card.dart`
- `lib/owner_screens/widgets/messages/message_detail_sheet.dart`
- `lib/owner_screens/widgets/home/recent_messages_section.dart`
- `lib/owner_screens/today_payments_page.dart` (only matching status/aggregate presentation, no Home rebuild)

Separate read-contract prerequisite scope:
- `lib/services/owner_local_ledger_service.dart`
- `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`
- `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt`

Conditional future integration, separate approval:
- `lib/services/payment_messages_service.dart` only if approved remote history/query ownership changes.
- `lib/owner_screens/widgets/premium/upgrade_bottom_sheet.dart` only for safe benefit-only reuse; existing purchase flow remains Task 11.
- Entitlements models/service under Task 2, not created here; sync statuses/acknowledgement under their approved backend tasks, not widget code.

Future UI implementation should first consider small private widgets/helpers inside the existing Messages files; authorize a new production file only if needed and within the later approved task. This specification authorizes no package, schema migration or source deletion.

### 19. Files and behavior never to modify as part of the history UI task

Do not change `lib/main.dart`, `lib/app_theme.dart`, `lib/core/core/app_colors.dart`, OwnerMainScreen shell/nav, onboarding OwnerDashboardPage, employee screens, parser/capture/dedupe, identity/PIN/logout/recovery, `firestore.rules`, Gradle/manifests/dependencies or Firebase data. Native read API changes require the separate prerequisite scope; cleanup/sync/schema migration is not a UI change. Do not implement writers, manual entry, exports, claims or business-counter updates in Dart UI. Do not delete, rename, move/archive historical docs or deprecated source.

### 20. Dependencies, blockers and remaining decisions

| Item | Ownership / status | What it blocks |
|---|---|---|
| Full foreground device evidence | **Step 2**, still current | Starting future implementation, not preparing this spec |
| Entitlements/EntitlementsService, legacy caller migration | **Task 2** per PREMIUM_SPEC §4.1; **DEFERRED** | Truthful 7/14 bounds, expiry, bank gates and CTA state |
| Validity/direction/review projection, canonical timestamp and timezone | Approved native/read-model prerequisite; **exact subtask ownership pending** | Consistent date list/totals, malformed exclusion, legitimate review evidence |
| Native local_only_over_limit and complete sharing-state mapping | Approved backend status work before history; Tasks 2/8 contracts, exact subtask to confirm | Local-only chip, disjoint truthful sharing totals |
| Server acknowledgement/idempotency and event/counter transaction | RDP-57 prerequisite; Kotlin transaction reads business, evaluates tier/expiry/counter, writes event+todayEventCount+lastSyncTimestamp atomically; rules validate, do not mutate | Reliable shared receipt and quota handling; not a standalone batch |
| Employee request admission/matching/publication gate | Owner-set max 3 active requests/employee + unmatched SQLite-only; Tasks 2/4/6–8 **DEFERRED** | Native scoped request matching, cancellation/claim races, event/counter atomicity, truthful match/share axes; no employee PaymentEvent writer or circular event-first matching |
| Unresolved retention/display | **OWNER-SET:** same 7/14 age cutoff for every status; no outside-window review archive | Bounded in-window review projection still needed; persistent loss warning, safe backend expiry/race coordination |
| Provider/parser coverage | Step 3 verification/implementation, not here | Supported-bank validity; UI never guesses unknown records are payments |
| Benefits-only CTA versus real purchase route | Benefit-only approved; Task 11 production upgrade/pricing **DEFERRED** | Linking history teaser to a non-mock subscription flow |

No changed Free/Premium values or permanent audit promise. D26 mechanics stay settled; explicit owner amendment now approves automatic ALL-status age deletion at Free 7/Premium 14, not only seven days for both tiers. Canonical history timestamp/timezone and exact native subtask mapping require explicit acceptance before implementation, not guessed defaults. No unconditional historical-total preservation feature is adopted by this spec.

### 21. Required prerequisites and implementation gates

Do not start Task 2, Step 3, Tasks 4/6/7/8/9 or UI implementation in this task. First finish and record Step 2 device verification. Then, under separate owner authorization, build/test business Entitlements, explicit native validity/sharing/review/status contract and bounded ranged reads/aggregates. Only after these exist should the UI expose their values. Missing capability displays unavailable/deferred state, not fabricated money/counts. Entitlement checks in the client never replace independent rules enforcement.

### 22. Minimum future implementation phases

1. **Current:** documentation/spec review only; Step 2 runtime test unchanged.
2. **Separate prerequisite tasks:** Entitlements authority/fail-closed expiry; native validity/status/error/scope and canonical-time read contract; acknowledgement semantics. No UI overhaul.
3. **Read plumbing:** parameterized bounded range/cursor/review queries and full-range integer aggregates off UI thread; generation/in-flight guards; no source cleanup/refactor.
4. **Minimal Messages UI:** preset row and explicit bounds, existing summary/chips/cards/detail/empty states; safe benefit-only locked option; unresolved expandable section. SDK custom range can follow presets once boundary behavior is proven.
5. **Home consistency:** reuse same financial/status contracts for today's header and recent cards while keeping Home structure and Today semantics.
6. **Later owner-run regression/review:** scope/range/expiry/status/pagination/cent-format/device scenarios. Production launch requires that evidence; this task runs none.

### 23. Acceptance criteria for future implementation

- [ ] Existing shell/theme/navigation/cards and AM/EN structure preserved; only approved small controls added.
- [ ] Free locked-14 visibility; no unauthorized older query; valid Premium presets/custom bound; missing/malformed/expired tier fails closed.
- [ ] Explicit effective range on screen; cancel/reversed/partial-day/midnight/expiry behavior documented; same canonical time and predicates for list and aggregate.
- [ ] Income uses integer minor units and valid incoming canonical unique records only; PaymentRequests/expired requests/outgoing/unknown parse excluded.
- [ ] More records than one/two pages do not change full-range aggregate; pagination has stable tie-breaking, no duplicate/omitted identities.
- [ ] Global pause banner never replaces per-record sharing status; matched/verification and sharing receipt remain independent. Unmatched valid payments appear locally and in A, but create NO Firestore event or counter increment.
- [ ] Max 3 active requests/employee is server-enforced; authorized slot release never deletes payment records or resets daily sharing quota. Exclusive claims and cancelled/expired request races cannot publish unauthorized events.
- [ ] Pending, processing, failed sharing, local-only and review are not silently identical; server acknowledgement is not employee receipt.
- [ ] All retained unresolved states are separately summarized; all statuses expire at the effective 7/14-day age. Persistent AM/EN loss warning is visible; no early manual pending/processing dismissal, fabricated expired sync state or invented transition.
- [ ] No local/Firestore double counting, bank-limit/daily-counter-as-income error, list-limit-as-entitlement or fallback-unknown-bank guessing.
- [ ] Zero-history differs from read error/loading/partial coverage; late callbacks cannot restore wrong-scope/out-of-window state.
- [ ] Amounts preserve cents, hidden amounts stay hidden, Unicode/large text/accessibility work without crash.
- [ ] No mock pricing/purchase activation, raw SMS/account/balance leak, manual entry/export/advanced report/new chart.
- [ ] Owner-reviewed device evidence records actual behavior; code inspection alone never marks these complete.

### 24. Regression risks

Time-axis drift and midnight/offline delayed notifications; selected-window cutoff moving between pages; local cap producing incomplete history; obsolete Premium caches/missing expiry; source-event sorting inconsistent with list filters; preview-derived totals; SUM overflow/numeric conversion/display rounding; status+request expiry conflation; malformed positive amounts mistaken for income; duplicate retries or event re-upload after physical deletion; account-switch stale callbacks; database/MethodChannel work on main thread; missing query index; memory growth; shared singleton teardown; retained Premium stream listener; hide/dismiss changing income meaning; mock CTA showing fake activated plan; unauthorized employee reads. Record risks without modifying production in this task.

### 25. Security and privacy checklist

- [ ] Native dual-key scope and verified current owner/business identity, no Dart-supplied identity trust.
- [ ] Scoped bounded review reader, never existing unscoped getFailedEvents/getAllForDisplay.
- [ ] Owner-local records never merged into employee Firestore view; no employee PaymentEvent writer.
- [ ] Only safe membership-validated employee fields under RDP-60/RDP-64; no owner balance/full account/raw payload/other-business data.
- [ ] Parameterized predicates, strict range/cursor/page bounds and stale-generation rejection.
- [ ] Sanitized diagnostics, no real payment identifiers/amounts/sender or raw notification text in production logs/remote payloads.
- [ ] No clipboard/raw-SMS share expansion, fake reference/employee identity or guessing valid payments.

### 26. Firebase cost and lifecycle checklist

- [ ] Owner list/income aggregate use native SQLite; no Firestore read for each row/chip/date tap or to recalculate owner totals.
- [ ] No broad collections/full scans/unbounded client aggregate or duplicate listeners; shared PaymentMessagesService not one instance per chip.
- [ ] Session owner manages init/stop and permanent dispose; each screen cancels its subscriber handles/timers/controllers; do not have one screen tear down a singleton used elsewhere.
- [ ] Local refresh signal is independent of Firestore success when separately approved; no new Dart background capture/sync polling. Existing foreground minute refresh is current behavior, not a new sync architecture.
- [ ] Separately approved remote query is cutoff/bounds/cursor/LIMIT scoped; query indexes/read budgets documented; don't query forbidden old records just to show lock.
- [ ] Cleanup stays separate lower-priority owner work, bounded queries/batches and quota-aware retries, never blocks capture.

### 27. Retention, filtering and out-of-scope

**SETTLED PRODUCT DECISION:** Free Firestore PaymentEvents become physically delete-eligible after 7 days, Premium after 14 days; bounded owner-client actual deletion at a safe authenticated opportunity. `retentionDays` comes from Entitlements; server-authenticated timestamps and independent rules deny premature, cross-business and employee deletes. No managed Firestore TTL, Cloud Functions, Blaze or paid cleanup. Failure never blocks capture. No exact-day execution guarantee while owner client is inactive. RDP-42 and runtime §7.3 own implementation; not implemented here.

**D26 mechanics remain separate and settled:** real DELETE, 10,000-row hard cap, background VACUUM, LIMIT/pagination. **LATEST OWNER AMENDMENT:** ALL local payment-message/event statuses expire at Free 7/Premium 14, including pending/processing/failed/local-only/dead_letter/needs-review. The earlier retention exemption is superseded; no manual early deletion because sharing failed. Coordinated native cleanup must stop expired retries/late writes and prevent resurrection; actual deletion runs at a safe execution opportunity, not an exact-second promise. The 10,000-row capacity handling before expiry remains a backend prerequisite and must not silently discard unexpired pending/processing/failed records.

**Required Payment Messages disclosure (persistent, not only in a modal):** AM: “የክፍያ መዝገቦች በFree 7 ቀን፣ በPremium 14 ቀን ሲሞላቸው፣ ተጋርተውም ሆነ ሳይጋሩ ይሰረዛሉ። ያልተጋሩ መዝገቦች ሊመለሱ አይችሉም።” EN: “Payment records expire after 7 days on Free or 14 days on Premium, regardless of sharing or review status. Unshared records may be permanently lost.” Bind the effective days to Entitlements; show From/To, safe-cleanup timing and retained-window—not lifetime—income. This scope is payment records and associated local payloads, not business/account/identity/preferences or phone SMS inbox. PaymentRequest 30-minute expiry remains a separate relationship, not proof that pending payment sharing is invalid.

**Matching prerequisite:** runtime §8.7 owner gate now requires eligible request matching before Firestore PaymentEvent publication. Current immediate sync does not meet it. The existing Step 2 checkpoint chain is not proof of this new target; future positive/negative acceptance must distinguish matched publication from unmatched local-only capture. No UI/backend implementation started.

**Retry/counter prerequisite:** RUNTIME_DATA_POLICY §8.6: one bounded owner/business native drain, stable event IDs, bounded backoff/jitter, quota cooldown, no repeated permission-denied loop; retain RDP-57 business+event Firestore transaction/rules enforcement. Timestamp + count() cannot replace atomic strict-limit enforcement. UI must distinguish sharing pause/error from customer payment failure. No production implementation here.

Filtering does not delete records. Deletion does not make totals correct. Normal history obeys entitlement bounds even if cleanup has not run; operational unresolved handling is separately identified. Physical deletion/clear-data/uninstall/cap can remove audit details; no permanent ledger/full-audit or retroactive-upgrade recovery promise. Employee PaymentRequest 30-minute expiry is its own workflow contract, not managed Firestore TTL and not PaymentEvent retention/income. V2 only: CSV/PDF export/archive, manual entry, advanced reports. Out of scope: production UI/data logic, all cleanup/sync/rules implementation, packages, new navigation/charts/animations, billing/pricing/gateway changes, tests/analyze/build/Gradle/deploy.

### 28. Definition of Done for this specification task

- [x] Authority/current branch snapshot and inaccessible local-tree limitation recorded honestly.
- [x] Existing owning work file reused; no duplicate specification/new repository Markdown file.
- [x] Current active UI/service/native paths and nearby legacy/employee alternatives inspected; search completeness limitations disclosed.
- [x] Actual totals and status/filter/time mismatches documented without claiming device-confirmed wrong amounts.
- [x] All nine UX review decisions classified, small-change scope/prerequisites/source totals specified.
- [x] Future MASTER_GUIDE item and short runtime/Premium links prepared; implementation checkboxes remain unchecked.
- [x] Documentation diff separates earlier pending policy correction from this specification addition; old PROGRESS rows preserved.
- [x] No production code/rules/data/packages or runtime tests/build/deploy changed or run.
- [x] Owner approved combining the earlier policy correction and this specification with the existing GitHub code on feature/owner-local-totals. Documentation-only remote integration authorized; no main merge or production implementation. Local-tree verification/application remains the owner's responsibility.
- [ ] UI/data implementation and device acceptance — NOT performed; not specification completion requirements.

### 29. Future AI implementation prompt template

```text
Implement ONLY the owner-approved phase [phase/name] of the Payment History UI
specification in .kiro/work/STEP2-TASK_OWNER_LOCAL_TOTALS.md, section
"Payment History UI Architecture and Impact Specification".

Read .kiro/AI_CONTEXT.md, MASTER_GUIDE.md, RUNTIME_DATA_POLICY.md,
PREMIUM_SPEC.md, PAYBIRR_RULES.md, PROGRESS.md last row and GLOSSARY.md.
Run git status and inspect existing diff; report branch/HEAD/cleanliness.
Do not overwrite unrelated work. Reinspect callers/current code.
Confirm Step 2 device verification and the phase prerequisites are approved
and complete. If not, stop; do not implement fake entitlement/status fields.
Allowlist: [exact files]. Explicit exclusions: [exact files/behaviors].
Preserve shell, navigation, theme, bilingual structure, Home hierarchy and cards.
Use shared Entitlements, native scoped ranged/cursor reads and integer aggregates.
Separate payment validity, sharing, request status and retention eligibility.
No early manual pending/processing dismiss/delete or invented status transitions;
all-status age cleanup follows separate backend authorization. No owner/employee
source mixing, raw payload leak, preview-derived totals or mock pricing.
Do not alter cleanup/sync/rules/schema/dependencies unless separately authorized.
No tests/analyze/build/Gradle/deploy unless explicitly authorized by owner.
Return exact changes, full diff, unresolved blockers and owner-run test plan.
Do not claim device verification from code inspection. Await review before push.
```

### 30. Final note

**Specification only. Not yet implemented.**

---

## ሥራ B2 — Immediate local-ledger refresh + compact Ethiopian date (2026-10-05) 📋

**ሁኔታ:** ኮድ ተጽፏል፤ build/device test አልተደረገም። Step 2 ይቀጥላል።

### የተሰራው
- Native SQLite insert ከተሳካ በኋላ payment data/identity የሌለው app-scoped refresh signal ይላካል።
- `MainActivity` signal-ውን foreground Flutter MethodChannel callback ያደርገዋል፤ Home እና Messages የscoped local ledger-ቸውን ወዲያው ዳግም ያነባሉ። Firestore success አይጠብቁም።
- የ1-ደቂቃ refresh፣ resume፣ pull-to-refresh እና Firestore tick እንደ fallback ተጠብቀዋል።
- Home recent card ላይ አጭር የኢትዮጵያ ወር+ቀን+ሰዓት ይታያል። Messages date divider/detail የኢትዮጵያ ሙሉ ቀን ይጠቀማሉ፤ Today/Yesterday labels ተጠብቀዋል።
- Dependency/package አልተጨመረም፤ deterministic Gregorian→Ethiopian conversion በአንድ formatter ውስጥ ተያዘ።

### የተነኩ ፋይሎች
- `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt`
- `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`
- `lib/services/notification_listener_service.dart`
- `lib/services/owner_local_ledger_service.dart`
- `lib/services/ethiopian_date_formatter.dart` (አዲስ)
- `lib/owner_screens/today_payments_page.dart`
- `lib/owner_screens/notifications_log_page.dart`
- `lib/owner_screens/widgets/home/recent_messages_section.dart`
- `lib/owner_screens/widgets/messages/message_card.dart`

### ያልተነካ
- `sender_account` extraction/SQLite migration — ሥራ B3፣ የተለየ ፈቃድ ይፈልጋል።
- Firestore sync timeout/worker `0 pending` gap፣ matching፣ retention፣ Payment History redesign፣ rules እና dependencies።

### ማረጋገጫ
- ✅ Static targeted inspection: signal ከsuccessful insert በኋላ ብቻ፤ payload/UID/businessId አይላክም፤ screen subscriptions dispose ላይ ይዘጋሉ።
- 📋 `flutter test/analyze/build` እና Gradle አልተሄዱም።
- 🧪 Owner device test: foreground app ላይ አዲስ Telebirr incoming SMS → Home/Messages ከ1 ደቂቃ በፊት ወዲያው መታደስ፤ Home compact Ethiopian date፤ Messages Ethiopian date divider/detail።

---

## Work B3 — masked Telebirr sender account (device-verified 2026-10-06)

- `ParseResult.senderAccount` እንደ optional field ተጨመረ።
- ከተፈታው sender name ቀጥሎ ያለው already-masked Telebirr account ብቻ ይወሰዳል፤ hidden digits አይገመቱም።
- Native SQLite schema version `7 -> 8`; nullable `sender_account` በnon-destructive `ALTER TABLE ... ADD COLUMN` ተጨመረ። የድሮ ረድፎች `NULL`/“አልተጠቀሰም” ይቆያሉ።
- Field በowner local ledger ብቻ ይታያል፤ Firestore document ላይ አልተጨመረም፣ raw SMS ወደ cloud አይላክም።
- Commits: `c8c3f0a3d1e979adf39c56f8eaea1c27453e0b5a`, compile-constructor correction `43ee3c5dc3b77b876b9cb8b4d7f7cbb4d6d8883b`.
- ✅ Owner device evidence: a genuinely new Telebirr SMS displayed sender name and masked account; B2 immediate refresh and Ethiopian date also displayed correctly.
- 📋 Not proven: PaymentRequest matching, eligible Firestore publication, employee delivery, or end-to-end cloud path. Step 2 remains current.
- 📋 Task 9 remains future work: signed/versioned per-provider Firebase Remote Config patterns with rollback, hardcoded fallback and fail-closed behavior. Do not populate unsigned production regex merely because current code reads individual Remote Config keys.

