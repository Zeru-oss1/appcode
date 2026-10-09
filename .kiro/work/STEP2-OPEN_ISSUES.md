# PayBirr — ክፍት ጉዳዮች መዝገብ (Step 2)

> **ዓላማ፦** በውይይት የተገኙ ግን ገና ያልተሰሩ ችግሮች እንዳይረሱ። ረድፍ አይሰረዝም፤ ሲሰራ "ሁኔታ" ብቻ ይቀየራል።
> **የተፈጠረ፦** 2026-10-07 · ምንጭ፦ sync-recovery (`95f4f86`) ግምገማ + `firestore.rules` ንባብ።
> ⚠️ ይህ ሰነድ ብቻ ነው፤ ከታች ያሉት ጉዳዮች ውስጥ አንዱም በዚህ ሰነድ አልተስተካከለም።

## ሀ) Sync / Worker

| # | ጉዳይ | ደረጃ | ሁኔታ |
|---|---|---|---|
| S1 | Kotlin compile / Gradle / `flutter build` ለ`6155c1f`፣ `95f4f86` እና sync-hardening **አልተሄደም** | 🔴 | ⏳ ባለቤቱ በVS Code build ያድርግ |
| S2 | የስልክ ሙከራ፦ offline→online worker፣ 1 ብር rejection፣ logout | 🔴 | ⏳ (STEP2-TASK_SYNC_HARDENING §6) |
| S3 | `failed` የሆኑ ክፍያዎችን እንደገና የመላኪያ መንገድ የለም (ለምሳሌ በቀን ገደብ የተከለከሉ) | 🟡 | ⏳ የባለቤቱ ውሳኔ፤ አይሰረዙም |
| S4 | patch ከተጫነ በኋላ የቆዩ `pending` ክፍያዎች (≥10 ብር) አንድ ጊዜ ይሰቀላሉ (በቀን 20/50) | 🟡 | መረጃ |
| S5 | Worker chain ከተቋረጠ (`failure`) በኋላ የቀሩ `pending` ቀጣዩ enqueue ይጠብቃሉ (አዲስ ክፍያ፣ login `setBusinessId`፣ `triggerSync`) | 🟡 | መረጃ |
| S6 | Firebase SDK የራሱ `W/Firestore` መስመር document path (businessId/reference) ያሳያል | 🟡 | ከኛ ኮድ አይደለም፤ log ወደ repo አይግባ |
| S7 | Immediate sync (`FirestoreSyncManager`) ሁሉንም ስህተት `pending`+schedule ያደርጋል (ትክክል፣ ግን 3s timeout ብዙ ጊዜ ወደ worker ይልካል) | 🟢 | መረጃ |

## ለ) `firestore.rules` — የደህንነት ግኝቶች (አልተቀየሩም፤ የባለቤቱ ውሳኔ ያስፈልጋል)

| # | ግኝት | ደረጃ | ሁኔታ |
|---|---|---|---|
| R1 | `businesses/{id}` read፦ `isOwnerQuery()` ማንኛውም የገባ user `limit ≤ 10` query ካደረገ የ**ሌሎች** business documents ማንበብ ያስችላል | 🔴 | ⏳ የተለየ rules task |
| R2 | Owner የራሱን business document ሲያዘምን `isPremium` ብቻ ነው የተጠበቀው፤ `subscriptionTier`፣ `todayEventCount`፣ `lastSyncTimestamp` መቀየር ይችላል → የቀን ገደብ ማለፍ እና premium (50) ማስመሰል | 🔴 | ⏳ የተለየ rules task |
| R3 | `todayEventCount` በማን እንደሚጨመር አልተረጋገጠም፤ ማንም ካልጨመረው የቀን ገደቡ በጭራሽ አይሰራም | 🟠 | ⏳ ማረጋገጥ ያስፈልጋል |
| R4 | `connections` ማንኛውም የገባ user ያነባል (`employeePhoneNumber` ይዟል) | 🟠 | ⏳ privacy |
| R5 | `paymentEvents` comment "Owner and employees" ይላል፤ rule ግን owner ብቻ | 🟢 | ሰነድ |
| R6 | Rules Playground ሙከራ (DEFERRED_TASKS #2) | 🟠 | ⏳ |

## ሐ) ሌሎች የStep 2 ጉዳዮች

| # | ጉዳይ | ደረጃ | ሁኔታ |
|---|---|---|---|
| O1 | **Token revoke** — በchat የተጋሩ GitHub tokens በሙሉ | 🔴 | ⏳ ወዲያው |
| O2 | `packageName` shadowing — refresh broadcast ለSMS app ይላካል (UI ግን በሌላ መንገድ ይታደሳል) | 🟠 | 📋 **ኮድ ተጽፏል 2026-10-09** — `.setPackage(packageName)` → `.setPackage(applicationContext.packageName)` (`PaybirrNotificationListenerService.kt:~311`)። **አልተcompile ተደረገም**፤ device test፦ `UI_LEDGER_SIGNAL_SENT` **እና** `UI_LEDGER_SIGNAL_FORWARDED` ሁለቱም ይታዩ → [Work](STEP2-TASK_LEDGER_SIGNAL_PACKAGE_FIX.md) |
| O3 | Task 6 የupload ወሰን — አሁን ሁሉም ክፍያ ይሰቀላል (`senderName` ጨምሮ)፤ ባለቤቱ የሚፈልገው ከሰራተኛ ጥያቄ ጋር የተዛመደውን ብቻ | 🟠 | ✅ **ውሳኔው አለ — D27** (`MASTER_GUIDE.md`፣ 2026-10-01)፦ ከሰራተኛ ጥያቄ ጋር የተገናኘ ወይም በእጅ "አስተላልፍ" የተባለ **ብቻ** ይሰቀላል። የአሁኑ `FirestoreSyncWorker` ሁሉንም ይሰቅላል = **D27 ይጥሳል**። ⏳ ጥገናው የተለየ በባለቤቱ የጸደቀ Task (Task 6) |
| O4 | SMS-filter ያልተሞከሩ፦ default SMS app መቀየር፣ ስልክ restart፣ የTelebirr *መተግበሪያ* notification | 🟠 | ⏳ |
| O5 | የአማርኛ የባንክ SMS አይነበብም (PROGRESS 2026-10-03) | 🔴 | ⏳ ናሙና ያስፈልጋል |
| O6 | Remote Config `regex_telebirr_received` የለም (Task 9) | 🟢 | አፑ የራሱን regex ይጠቀማል |
| O7 | `clearSession()` callers `stop()` አይጠሩም (PROGRESS D16) | 🟠 | 📋 **ኮድ ተጽፏል 2026-10-09** — `AppSession.clearSession()` · `clearAccountScopedLocalState()` · `deleteAccount()` ውስጥ `PaymentMessagesService().stop()` ተጨመረ (choke point፣ try/catch)። analyze/device test ይቀራል። G1 (`signOut()` · native businessId · in-memory businessId) **አልተዘጋም** → [Work](STEP2-TASK_LOGOUT_LISTENER_STOP.md) |
| O8 | Notification insert main thread ላይ (PROGRESS B1) | 🟡 | ⏳ ፍጥነት |
| O9 | `main` ላይ test/revert commits | 🟢 | እንዳሉ ይቆዩ |
| O10 | PR/merge + MASTER_GUIDE Step 2 checkbox | ⏸️ | 🔀 **merge ተደርጓል** 2026-10-08 (`8449b7e`፣ በባለቤቱ ትዕዛዝ — ከbuild በፊት)፤ §5 checkbox ገና አልተነካም → [Work](STEP2-TASK_MERGE_TO_MAIN.md) |
| O11 | Gradle heap + APK build (DEFERRED_TASKS #1) | 🟠 | ⏳ |
