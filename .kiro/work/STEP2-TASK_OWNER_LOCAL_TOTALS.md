# Step 2 / Owner local ledger — ባለቤቱ የገባ ክፍያ ከስልኩ ያያል

| | |
|---|---|
| **Step / Task** | Step 2 / Owner local ledger |
| **ቀን** | 2026-10-01 |
| **ሁኔታ** | ⚠️ በከፊል — ኮድ ተጽፏል 📋፣ build እና የስልክ ፈተና ይቀራል |
| **የሰራው** | AI (Notion AI "AB"), branch `feature/owner-local-totals` |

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
- UI ዝርዝር አይጠፋም፤ Firestore/forwarded መዝገብ ብቻ በ7/14 ቀን ይጠፋል። ⚠️ D26 (local DELETE + 10,000 cap) ጋር ያጋጫል — ባለቤቱ ያረጋግጥ።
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
- **ሰርዝ ዘላቂ**: local ብቻ + ወደ Firestore እንዳይሰቀል (sync_status='dismissed')። Firestore ላይ መሰረዝ አይቻልም (rules update/delete ይከለክላል፤ rules አይላላም፤ D27: ያልተገናኘ አይሰቀልም)።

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
