# PayBirr — ክፍት ጉዳዮች መዝገብ (Step 2)

> 🧊 **Frozen 2026-10-11 — active items moved to [`SIDE_TASKS.md`](SIDE_TASKS.md) / [`QUICK_TASKS.md`](QUICK_TASKS.md).** `S4` `S5` `S6` `S7` `O9` (መረጃ — ስራ አይጠይቁም) እና `## G1 owner decision` እዚህ ይቀራሉ። ረድፍ አልተሰረዘም፣ ID አልተቀየረም።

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
| O12 | **G1 — stale cross-account native scope (2026-10-09)**፦ ወደ B ከተቀየረ በኋላ ledger query በ `(stale native businessId, B uid)` scope `recentIncoming count=15` መለሰ፤ `deleteAccount()` "ALL data deleted" ካለ በኋላም `count=15` ቀጠለ። 15ቱ ረድፎች የማን እንደሆኑ በrecord-level ማስረጃ አልተረጋገጠም፤ የA ናቸው አይባል። የcount መጥፋት/መመለስ ሙሉ ምክንያት ገና አልተረጋገጠም። የሌላ account ክፍያ ለቅጽበትም መታየት የለበትም | 🔴 | ⏳ **አሁን ያለው ብቸኛ Task**፤ [የጸናው ውሳኔና ቅደም ተከተል](#g1-owner-decision)። የቀረበው code diff ያልተሟላ/ያልተፈተሸ ነው፤ G1 አልተዘጋም |
| O13 | H1 — `[MANDATORY]` validation `businessId=""` መጻፉ በሎግ ታይቷል (`lib/services/global_error_handler.dart`፤ `primaryBusinessId` vs `businessId`) | 🟠 | ⏳ ከO12 በኋላ፤ proposed diff አለ፣ መተግበሩና መፈተሹ አልተረጋገጠም። በG1 ውስጥ አይሰራም |
| O14 | PIN reset፦ terminal `PIN saved securely` ይላል፣ UI ግን አይቀበልም፤ login/አዲስ PIN ላይ ረጅም spinner። የተጠቃሚው ሪፖርት፤ root cause ገና አልተረጋገጠም | 🟠 | ⏳ የተለየ PIN/UX task፤ በG1 ውስጥ አይሰራም |
| O15 | የሌላ AI 29-ችግር audit (2026-10-09)፦ ሙሉ ዝርዝሩ ከ `fcb6399` ጋር አልተረጋገጠም። ችግር 1 ↔ O13፤ ችግር 16 ↔ O12። ችግር 15 ያለው 2/4 ገደብ ከተወሰነው Free 1 / Premium 2 ጋር ይጋጫል፤ ቁጥሮች ከentitlements ይነበባሉ | 🟡 | ⏳ 29ቱ በተናጠል መመዝገብና ማረጋገጥ ይቀራል። ይህ ረድፍ ብቻ ሙሉ audit መዝገብ አይደለም፤ የጎደለ ዝርዝር አትፍጠር |
| O16 | Drawer እና More logout ሁለቱም `clearSession()` መጥራታቸው ተዘግቧል። ይህ ብቻ የlogout ደህንነትን አያረጋግጥም | 🟠 | ⏳ የO12/G1 ክፍል፤ በሁለቱም UI መንገዶች “አፑን ቆልፍ” እና “ሙሉ Sign out” በግልጽ ይለዩ፤ Sign out warning ይታይ |

## G1 owner decision

**የባለቤቱ የጸና ውሳኔ — 2026-10-10። Documentation only; implementation and device verification pending.** የቀድሞው ሀ/ለ ጥያቄ ተተክቷል፤ እንደገና አታስመርጥ። [MASTER_GUIDE](../MASTER_GUIDE.md) §5.3 · [RUNTIME_DATA_POLICY](../RUNTIME_DATA_POLICY.md) RDP-14/15/25/26/27/30/31 ጋር አንብብ።

### 1. 🔒 አፑን ቆልፍ — Logout አይደለም

- Firebase session እና የተረጋገጠ owner/business binding ይቀራሉ።
- UI ይቆለፋል፤ ወደ አፑ ለመመለስ PIN ያስፈልጋል። Back navigation/የቆየ route በመጠቀም PIN መዝለል የለበትም።
- ፈቃዱ ትክክል እስከሆነ capture እና authorized background processing ይቀጥላሉ። Swipe-away መውጣት አይደለም፤ OS/Doze/force-stop ገደቦችን ተለይተው ፈትሽ፣ ያልተረጋገጠ ዋስትና አትስጥ።
- UI፦ **አፑን ቆልፍ** — “ክፍያዎችን መቀበል ይቀጥላል። ወደ አፑ ለመመለስ PIN ያስፈልጋል።”

### 2. 🚪 ከአካውንት ሙሉ በሙሉ ውጣ — እውነተኛ Sign out

- `FirebaseAuth.signOut()`፤ active native/in-memory businessId እና capture binding ይጸዳሉ፤ capture/sync/queue draining ፈቃድ እና ንቁ payment listeners ይቆማሉ። Queue draining ማቆም ማለት የተቀመጡ payment rows መሰረዝ አይደለም።
- Valid authenticated owner + confirmed businessId + matching owner/business binding ከሌለ፣ payment content አታንብብ/አትparse/አታስቀምጥ/አታሳይ/አትqueue/አትsync/አትupload። Android የsystem-bound listener callback ቢሰጥም የPayBirr ስራ በscope gate ይውደቅ።
- Capture ከvalid login/scope establishment በኋላ ብቻ ይመለስ። የቀድሞ owner fallback የለም፤ logged-out ክፍያ ለቀጣዩ login አይመደብ፤ grouped/reposted notifications ያረጀ የlogged-out content እንዳያስገቡ ይመርመሩ።
- Existing legitimate local payments በመጀመሪያው `(businessId, authUid)` scope ይቀራሉ፤ logout/switch ምክንያት global delete/reassignment የለም። Existing retention policy አይቀየርም፤ retention implementation ተሰርቷል ብለህ አትግለጽ። 15ቱ ረድፎች የA ናቸው አትበል፣ አትዘዋውር።
- Confirmation፦ **ከአካውንት ይውጡ?** — “ከወጡ በኋላ PayBirr በዚህ ስልክ አዲስ ክፍያዎችን አይመዘግብም።” Buttons፦ **ይቅር** / **ውጣ**።
- Full sign-out ከተደረገ PIN ብቻ Firebase session አይፈጥርም። RDP-28 ያለው PIN/phone preservation የFirebase re-authentication ምትክ አይደለም፤ trusted-session PIN unlock የLock መንገድ ነው።

### የስራ ተራና ወሰን — ለቀጣዩ AI

1. **አሁን O12/G1 + O16 ብቻ**፦ logout፣ delete-account session teardown፣ account switch፣ app restart፣ stale native/in-memory scope እና delayed callbacks/results ይሸፈኑ። Actual `NotificationProcessor`/immediate sync/worker/login/UI paths መርምር። Auth/business binding መጻፍ ብቻ server-confirmed ownership ማስረጃ አይደለም።
2. የቀድሞ chat code diff **ያልተሟላ ነው፤ እንዳለ አትተግብር**። Recheck-at-entry/cancel request ብቻ race-free logout ዋስትና አይደለም፤ in-flight SDK writes፣ scope generation፣ durable disable/clear failures፣ per-row dual-key filtering፣ cancellation completion ይመርመሩ። Teardown ካልተሳካ successful sign-out ተብሎ አይታወጅ።
3. **ከG1 በኋላ O13/H1** — በራሱ ግምገማና ፈቃድ። H1፣ Task 6፣ PIN UX፣ Firestore rules ወይም unrelated refactor ከG1 ጋር አትቀላቅል። G1 በH1/ሌላ prerequisite ከተጋጨ ዘግበህ አቁም፣ ደህንነት አታላላ።
4. **O14/PIN UX በኋላ**፤ **O15/audit 29 እያንዳንዱ ከመሰራቱ በፊት ይረጋገጥ**። Existing rules/security/storage/Task 6/Task 9 issues በ [MASTER_GUIDE](../MASTER_GUIDE.md) የተወሰነውን ተራ ይከተሉ፤ ይህ መዝገብ አዲስ blanket implementation approval አይደለም።
5. G1 acceptance፦ A capture/lock/PIN፣ logout no content/no insert/no upload፣ same-owner re-login retention፣ A→B zero A-data exposure፣ delete-account no active scope፣ restart while locked vs signed-out፣ delayed UI callback/read፣ in-flight immediate/worker sync፣ prefs/signOut failure፣ grouped notification replay። Owner-run build/device tests፤ no `flutter test/analyze/build` or Gradle by AI።

**O15 follow-up:** 29ቱ የውጭ audit ዝርዝሮች ሙሉ ምንጭ ተመልሶ እስኪገኝ በተናጠል E1–E29 አትፍጠር። Known mapping only፦ issue 1→O13፣ issue 16→O12፣ issue 7 channel mismatch→G9 ([PROGRESS](../PROGRESS.md) 2026-10-06፣ already corrected in code)፣ issue 15→RDP-50/entitlements።
