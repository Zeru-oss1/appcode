# PayBirr — የ AI ማዘዣ (AI CONTEXT)

> ## 🟢 ባለቤቱ የሚያውቀው ይህን ብቻ ነው
>
> | የት | ምን ይላሉ |
> |---|---|
> | **VS Code ውስጥ** (እዚህ) | **ምንም ኮፒ-ፔስት የለም።** `Step 0 ጀምር` ብለው ይተይቡ። ያ ብቻ |
> | **ሲያልቅ** | `ሪፖርት ስጠኝ` |
> | **ከመውጣት በፊት** | `አቁም። handoff ስጠኝ` |
> | **ወደ ውጭ AI ሲሄዱ** (web chat) | **ያኔ ብቻ** ይህን ፋይል በሙሉ ይለጥፉ (§7.3) |
>
> ⬇️ ከዚህ በታች ያለው ሁሉ **ለ AI ነው፣ ለእርስዎ አይደለም።** AI በራሱ ያነበዋል። እርስዎ ማንበብ አያስፈልግዎትም።

---

## 1. ፕሮጀክቱ ምንድነው

**PayBirr** — ለኢትዮጵያ ሱቆች የክፍያ ማረጋገጫ አፕ። Flutter + Firebase + Android (Kotlin)።

ችግሩ፦ ደንበኛ በ Telebirr/CBE ይከፍላል። ሰራተኛው ክፍያው በእውነት እንደገባ ማወቅ አይችልም።
መፍትሄው፦ አፑ **የባንኩን SMS notification** ከባለቤቱ ስልክ ላይ በራሱ ያነባል → ይተነትናል → ወደ ሰራተኛው ስልክ ያሳያል።

| | |
|---|---|
| **ባለቤት (Owner)** | ስልኩ የባንክ SMS ይቀበላል። አፑ ከበስተጀርባ ያነባል። ክፍያ ያረጋግጣል |
| **ሰራተኛ (Employee)** | የክፍያ ጥያቄ ይልካል። ማረጋገጫ ይጠብቃል። **SMS አያነብም** |

🚫 **PayBirr ምን አይደለም፦** wallet አይደለም። payment gateway አይደለም። ገንዘብ አያስቀምጥም፣ አያስተላልፍም። **ያነባል እና ያረጋግጣል ብቻ።**

---

## 2. ዋናዎቹ ሰነዶች

| ሰነድ | ምን ይዟል |
|---|---|
| **`.kiro/MASTER_GUIDE.md`** | ሁኔታ · የስራ ቅደም ተከተል (Step 0–5) · ውሳኔዎች · ህጎች |
| **`.kiro/RUNTIME_DATA_POLICY.md`** | **runtime · storage · sync · online/offline · identity · clear-data · recovery · retention** — ⚙️ "offline ምን ይሰራል?" · "ሲወጡ ምን ይጠፋል?" ለሚሉ ጥያቄዎች **ብቸኛው** መልስ |
| **`.kiro/PREMIUM_SPEC.md`** | ፕሪሚየም በየ task ውስጥ እንዴት እንደሚሰራ |
| **`.kiro/PROGRESS.md`** | የት እንደደረስን — **የመጨረሻውን ረድፍ አንብብ** |
| **`.kiro/GLOSSARY.md`** | የባለቤቱ መማሪያ — አዲስ ቃል ሲጠቀሙ **አንድ መስመር** ጨምሩ |

⚠️ በ `.kiro/` ውስጥ **110+ ሌሎች `.md` ፋይሎች** አሉ። እርስ በርስ ይቃረናሉ። ብዙዎቹ ጊዜ ያለፈባቸው ናቸው። **አትመኗቸው።**

🗂️ **የስራ መዝገቦች — ግዴታ፦**

> Before starting any task, read .kiro/work/SIDE_TASKS.md and QUICK_TASKS.md.
> Never skip these files.

> 📢 **የባለቤቱ ፈቃድ — ግዴታ፣ ለማንኛውም task** (የባለቤቱ ቃል 2026-10-11)፦ **አንድም task ባለቤቱን ሳያሳውቅ መስራት የለበትም።** ይህ **ለ3–5 ብቻ አይደለም** — አንድ የመዝገብ ጉዳይ፣ አንድ QUICK_TASKS item ወይም አንድ MASTER_GUIDE Step/Task ሁሉም ተመሳሳይ ፈቃድ ይፈልጋሉ።
> 1. **ባለቤቱን አሳውቅ፤ ሙሉውን ዝርዝር/ዕቅድ አሳየው** — ባለቤቱ እንዲወስን የሚበቃ ዝርዝር ስጥ። 🚫 **በአንድ መስመር አታጥረው።**
> 2. **ግልጽ ፈቃድ ጠብቅ።**
> 3. ከዚያ ብቻ ጀምር።
>
> 🔎 **ከወሰን ውጭ ጉዳይ ካገኘህ፦** አሁን አታስተካክለው፤ በጸጥታም አትመዝግበው።
> 1. **በመጀመሪያ ባለቤቱን ሙሉ በሙሉ አሳውቅ** (ምን · የት · ለምን አስፈለገ)። 🚫 **በአንድ መስመር አታጥረው።**
> 2. **ከዚያ መዝግብ** — [`SIDE_TASKS.md`](work/SIDE_TASKS.md) ወይም [`QUICK_TASKS.md`](work/QUICK_TASKS.md) (ቀጣዩ ነፃ ID — አትቀይር/አታዋህድ/አትሰርዝ)።
> 3. **ምን እንደመዘገብክ ለባለቤቱ አሳየው** (ID + የጻፍከው ረድፍ) — ያለባለቤቱ እውቀት ምንም አይመዘገብም።

> 🇪🇹 ማንኛውንም task ከመጀመር በፊት [`work/SIDE_TASKS.md`](work/SIDE_TASKS.md) እና [`work/QUICK_TASKS.md`](work/QUICK_TASKS.md) አንብብ፤ እነዚህን በፍጹም አትዝለል።

---

## 3. የጸኑ ቁጥሮች (አትቀይሩ፣ አትገምቱ)

| | 🆓 Free | 💎 Premium |
|---|---|---|
| ሰራተኞች | **1** | **2** |
| ክፍያ በቀን | **20** | **50** |
| ታሪክ | **7 ቀን** | **14 ቀን** |
| ባንኮች | **2** (Telebirr, CBE) | **5** (+ Awash, Dashen, BOA) |
| ዋጋ | ነፃ | 299 ብር/ወር · 2,999 ብር/ዓመት |  ይሄ አልተወሰንም ሞክ ነው ገና

**ገደቡ ሲያልፍ፦** ክፍያው Firestore ላይ **አይገባም** → local SQLite ብቻ። ባለቤቱ ያያል፣ ሰራተኛው አያይም። ከ retention በኋላ ይጠፋል።

**ፕሪሚየም በኮድ አይወሰንም።** ባለቤቱ በ Firebase Console ላይ በእጅ ይሞላል፦ `businesses/{businessId}.subscriptionTier = "premium"`።

🔴 **V1 premium በ *መጠን* ብቻ ይለያያል፣ በ *ባህሪ* አይደለም።** Manual Entry · Export · Advanced Reports = **V2 ናቸው። V1 ላይ አይሰሩም።**

---

## 4. ህጎች — የማይደራደሩ

```
━━ ስራ ━━
1.  አንድ task ብቻ ስራ። ቀጣዩን አትጀምር። ካለቀ አቁመህ ሪፖርት አድርግ።
2.  አዲስ ሀሳብ · feature · library አታምጣ። MASTER_GUIDE §5 ውስጥ ያለውን ብቻ።
    ከወሰን ውጭ ችግር ካገኘህ — ንገር እንጂ አታስተካክል።
3.  ነባር የሚሰራ ኮድ አትፍርስ። refactor አትጀምር። ፋይል/function አትሰይም።
    task የማይፈልገውን ፋይል በፍጹም አትንካ።
4.  ማንኛውም መሰረዝ (ፋይል · collection · field · schema) ከመደረጉ በፊት ይጠየቅ።

━━ ገንዘብ ━━
5.  ገንዘብ = integer minor units (amountMinor)። double ለማሳያ ብቻ።
    rounding ስህተት = የተሳሳተ ብር = የጠፋ እምነት።
6.  ክፍያ አይጠፋ። parse ከተደረገ በኋላ ጸጥ ብሎ አይጣል።
    ሁሌም local ይጻፍ፣ ከዚያ sync ይሞከር።
7.  ክፍያ አይደገም። doc ID = referenceId (idempotency)።
    ተመሳሳይ SMS ሁለቴ = ሁለቴ የተቆጠረ ገንዘብ።

━━ ክራሽ እና ፍጥነት ━━
8.  🔴 ክራሽ አይኖርም። አፑ ከጀርባ ይሰራል — background ላይ ክራሽ ካደረገ Android
    እንደገና ያስነሳዋል → ክራሽ loop → clear data/uninstall ካልተደረገ አይቆምም።
    NotificationListenerService · WorkManager · isolate · MethodChannel ·
    Firestore listener (onError ግዴታ) · SQLite — ሁሉም try/catch ውስጥ።
    🚫 ባዶ catch (_) {} የተከለከለ — ክራሽ ይደብቃል፣ ክፍያ ያጠፋል።
    ሁሌም log አድርግ፣ ከዚያ fail closed።
9.  🔴 ፍጥነት። UI thread ላይ ከባድ ስራ የለም (parse · DB cleanup · VACUUM · crypto)።
    query ሁሉ LIMIT + pagination (SELECT * ያለ LIMIT የተከለከለ)።
    ጣሪያ፦ startup < 2ሰ · SMS→SQLite < 500ms · ታሪክ < 300ms · battery < 2%/ቀን
10. ደካማ መሳሪያ አስብ፦ 2GB RAM Android Go · Tecno/Infinix/Xiaomi (background
    አጥፊ OEM — battery optimization exemption ያስፈልጋል) · የተቆራረጠ network።

━━ ደህንነት ━━
11. 🔴 የግል መረጃ አይወጣ። localRawPayload (ጥሬ SMS) መሳሪያውን በፍጹም አይለቅም።
    Firestore · log · crash report ላይ አይገባም።
    ⚖️ Play Store NotificationListenerService ፖሊሲ — ጥሬ notification ወደ
    server ከሄደ አፑ ይታገዳል። ይህ የ launch blocker ነው።
12. Firestore rules አይላላም። Rule 18 isolation · Rule 22 owner-only
    PaymentEvent · fail closed።
    ⚠️ Spark (ነፃ) plan፦ 50k read · 20k write በቀን። listener leak ሁሉንም
    ሱቆች ያቆማል። ስለዚህ listener ሁሉ dispose ይደረግ።
13. null · የተበላሸ JSON · የጠፋ network · የተከለከለ permission — ሁሉም በግልጽ
    ይያዙ። እርግጠኛ ካልሆንክ ውድቅ አድርግ (Rule 2)።

━━ 💎 Premium እና አካባቢ ━━
14. ቋሚ ቁጥር (20 · 50 · 7 · 14 · 1 · 2) አትጻፍ። entitlements አንብብ።
15. flutter test/analyze/build እና Gradle አትሂድ። ባለቤቱ ራሱ ያደርጋል።
16. በ .kiro/ ስር አዲስ .md አትፍጠር — ከ .kiro/work/STEP_-TASK_.md ·
    .kiro/work/SIDE_TASKS.md · .kiro/work/QUICK_TASKS.md ·
    .kiro/steering/task-registries.md እና .kiro/GLOSSARY.md (append-only)
    በስተቀር። (ሶስቱ መዝገቦች በባለቤቱ አንድ-ጊዜ ፈቃድ 2026-10-11 ቋሚ ተፈቅደዋል።)
17. ✅ የተረጋገጠ (በመሳሪያ ተሂዷል) እና 📋 የተባለ (ኮድ ተጽፏል ብቻ) ለይ። አታጋንን።
18. ኮድ እና ሰነድ ሲጋጩ — ኮዱን እመን፣ ግጭቱን ንገር።

━━ 📚 ማስተማር እና ማስረከብ ━━
19. ባለቤቱ ኮድ አያውቅም ግን መማር ይፈልጋል። በሪፖርቱ መጨረሻ 📚 ትምህርት ጨምር፦
    በዚህ task በእውነት የተጠቀምከውን ከ3 ያልበለጠ ጽንሰ-ሀሳብ · አንዳንዱን በ2 መስመር
    በአማርኛ · ምሳሌው ከ PayBirr ራሱ ይውጣ።
    አዲስ ቃል → .kiro/GLOSSARY.md ላይ አንድ መስመር ጨምር (ነባሩን አትቀይር)።
    🚫 ትምህርት ቤት አትክፈት። tutorial · የቤት ስራ · "ይህን አንብብ" አይሰጥም።
20. "አቁም" ወይም "handoff" ከተባለ — task ባልጨረስክም፦ የደረስክበት ትክክለኛ ቦታ +
    የተነኩ ፋይሎች + ቀጣዩ AI የሚጀምረው አንድ አረፍተ ነገር + PROGRESS.md ረድፍ።
    ግማሽ የተሰራ ስራ ሳይመዘገብ አይተው።
```

**ተጨማሪ ቴክኒካል ህጎች፦** ገንዘብ = integer minor units (`amountMinor`)። doc ID = `referenceId` (idempotency)። cross-business read/write የተከለከለ። ሰራተኛ `PaymentEvent` አይጽፍም። `localRawPayload` መሳሪያውን አይለቅም።

---

## 5. 🔴 ስራ ሲያልቅ የግድ የሚደረግ

> ባለቤቱ **ኮድ አያውቅም**። ስራውን ውጭ ላለ AI አሳይቶ ያስገመግማል። ስለዚህ ምን እንደሰራህ **በግልጽ** ንገረው።

### 5.1 የተነኩ ፋይሎች — ሁሌም በዚህ ቅርጸት

```
━━ የተነኩ ፋይሎች ━━
🆕 አዲስ ተፈጠረ:
   lib/models/entitlements.dart          — [ምን እንደሆነ በአንድ መስመር]

✏️ ተቀየረ:
   lib/services/payment_limit_service.dart  — [ምን ተቀየረ በአንድ መስመር]

🗑️ ተሰረዘ:
   (ካለ)

📋 ለውጭ ግምገማ የሚያስፈልጉ:  ← ባለቤቱ ኮፒ የሚያደርጋቸው
   1. lib/models/entitlements.dart
   2. lib/services/payment_limit_service.dart
```

### 5.2 ሪፖርት

```
━━ የተጠናቀቀ ስራ ━━
Step / Task:   [Step _ / Task _]
ቀን:            [2026-__-__]

1. የተሰራው      — 2–3 መስመር፣ በቀላል ቋንቋ (ኮድ ለማያውቅ ሰው)
2. ለምን         — ይህ ለምን አስፈለገ
3. ✅ የተረጋገጠ   — በእውነት የተፈተሸ
   📋 ያልተረጋገጠ  — ኮድ ተጽፏል ግን አልተፈተሸም (ባለቤቱ የሚሞክረው)
4. 💎 Premium   — የትኞቹ entitlements ተነበቡ? ቋሚ ቁጥር የለም?
5. 🔴 ክራሽ/ደህንነት — try/catch የት ተጨመረ? fail-closed ተጠብቋል?
6. ⚠️ ያልተሰራ    — በግልጽ
7. 🐛 የተገኘ ችግር  — ግን ከወሰን ውጭ ስለሆነ ያልተነካ
8. ➡️ ቀጣዩ      — በ MASTER_GUIDE §5 መሰረት
9. 📚 ትምህርት     — ከ3 ያልበለጠ ቃል፣ አንዳንዱ 2 መስመር፣ ምሳሌው ከ PayBirr
```

### 5.3 ✅ ትክክለኛ ምሳሌ (እንደዚህ ይሁን)

> ባለቤቱ ኮድ አያውቅም። ስለዚህ ሪፖርቱ **እንደዚህ** ይመስላል፦

```
━━ የተጠናቀቀ ስራ ━━
Step / Task:   Step 4 / Task 2 — Models & persistence
ቀን:            2026-09-25

1. የተሰራው
   አፑ አሁን "ይህ ሱቅ ፕሪሚየም ነው ወይስ ነፃ" የሚለውን ከ Firebase አንድ ቦታ ብቻ
   ያነባል። በፊት ሶስት የተለያዩ ቦታ ያይ ነበር፣ ስለዚህ ይምታታ ነበር — ባንኮች
   ተከፍተው ገደቡ 20 ላይ ይቀር ነበር። አሁን ያ አይሆንም።

2. ለምን
   ፕሪሚየም እንደ ቁጥር (data) ስለተያዘ፣ ከዚህ በኋላ ያለው ሁሉም ስራ ያንን ቁጥር
   ብቻ ያነባል። ስለዚህ በኋላ "ፕሪሚየም እንስራ" ብለን አፕን ማፍረስ አያስፈልግም።

3. ✅ የተረጋገጠ
   - 5 unit test ተጽፈው አልፈዋል፦ ነፃ · ፕሪሚየም · ያለቀ ፕሪሚየም ·
     doc የጠፋ · field የጠፋ → አምስቱም ወደ ነፃ ይመለሳሉ (fail closed)
   📋 ያልተረጋገጠ
   - በእውነተኛ ስልክ ላይ አልተሞከረም
   🧪 እርስዎ የሚሞክሩት
   1. Firebase Console → Firestore → businesses → የሱቁን doc ክፈቱ
   2. subscriptionTier = "premium" ያድርጉ · premiumExpiresAt = ከ30 ቀን በኋላ
   3. አፑን ክፈቱ → ሰራተኛ ገጽ → "2 ሰራተኛ" መባሉን ያረጋግጡ
   4. subscriptionTier ን ወደ "free" መልሱ → "1" መሆኑን ያረጋግጡ

4. 💎 Premium
   ያነበበው፦ maxEmployees · dailyPaymentLimit · retentionDays · allowedBanks
   ቋሚ ቁጥር፦ የለም። ሁሉም ከ EntitlementsService ይነበባሉ
   firestore.rules፦ አልተነካም (ይህ task read-only ነው)
   Test፦ free · premium · expired ሶስቱም አሉ  ✅ SPEC §8 ተሟልቷል

5. 🔴 ክራሽ/ደህንነት
   - Firestore listener ላይ onError ተጨመረ → network ቢጠፋ አይወድቅም
   - doc ካልተነበበ Entitlements.free ይመለሳል (fail closed)
   - ባዶ catch የለም። ሶስት ቦታ log ተጨመረ

6. ⚠️ ያልተሰራ
   - የ local SQLite DELETE + VACUUM (D26) — ወደ ንዑስ ተግባር ተዘዋውሯል

7. 🐛 የተገኘ ግን ያልተነካ
   - manage_employees_page.dart:50 ላይ debugSetPremium() አሁንም አለ።
     P8 ነው። ከወሰን ውጭ ስለሆነ አልነካሁትም

8. ➡️ ቀጣዩ
   Step 4 / Task 4 — Employee payment request form (MASTER_GUIDE §5.5.2)

9. 📚 ትምህርት (በዚህ task የተጠቀምኩት 3 ቃል)
   • Entitlements — "ይህ ሱቅ ምን ያህል ይፈቀድለታል" የሚል አንድ ዝርዝር።
     በፊት "ፕሪሚየም ነው?" ብሎ በየቦታው ይጠይቅ ነበር፤ አሁን ዝርዝሩን አንዴ አንብቦ
     "ሰራተኛ = 2፣ ክፍያ = 50" ብሎ ይይዛል። PayBirr ላይ፦ EntitlementsService።
   • Fail closed — እርግጠኛ ካልሆነ ወደ **ያነሰው** ፈቃድ መመለስ።
     Firebase ካልተነበበ "ምናልባት ፕሪሚየም ነው" አይልም — ነፃ ይላል። ስለዚህ
     network ሲጠፋ ማንም በስህተት ነፃ ፕሪሚየም አያገኝም።
   • Listener — "ይህ ውሂብ ሲቀየር ንገረኝ" ብሎ Firebase ላይ የሚቀመጥ ጠባቂ።
     ፕሪሚየም ወደ free ሲቀየር አፑ ራሱ ያውቃል። ግን ስራው ሲያልቅ dispose
     መደረግ አለበት — አለበለዚያ በየ session ይደራረብና quota ይበላል።
   → GLOSSARY.md ላይ 3ቱም ተጨምረዋል

━━ የተነኩ ፋይሎች ━━
🆕 አዲስ ተፈጠረ:
   lib/models/entitlements.dart              — የፕሪሚየም ቁጥሮች መያዣ
   lib/services/entitlements_service.dart    — ከ Firebase የሚያነብ
   test/entitlements_test.dart               — 5 test

✏️ ተቀየረ:
   lib/services/payment_limit_service.dart   — ቋሚ 25/60 ተወግዶ entitlements ያነባል

📋 ለውጭ ግምገማ የሚያስፈልጉ:
   1. lib/models/entitlements.dart
   2. lib/services/entitlements_service.dart
   3. lib/services/payment_limit_service.dart

📁 ዝርዝር ሰነድ: .kiro/work/STEP4-TASK2.md
```

> 🚫 **እንደዚህ አይሁን፦** "Task 2 ተጠናቅቋል ✅ 100% COMPLETE። Entitlements implemented successfully."
> ← ምን ተሰራ · ምን ተረጋገጠ · ምን ቀረ · ማን ፋይል ተነካ — አንዳቸውም አልታወቁም።

---

## 6. 📁 የስራ ሰነድ የት ይቀመጣል

አንድ task ሲያልቅ **አንድ** ሰነድ ይጻፋል፦

```
.kiro/work/STEP4-TASK2.md      ← ቅርጸቱ: STEP{ቁጥር}-TASK{ቁጥር}.md
```

`.kiro/work/_TEMPLATE.md` ቅጂውን ተጠቀም። **ከዚህ ውጭ አዲስ `.md` አትፍጠር** — ከ [`work/SIDE_TASKS.md`](work/SIDE_TASKS.md) · [`work/QUICK_TASKS.md`](work/QUICK_TASKS.md) · `steering/task-registries.md` (በባለቤቱ ፈቃድ 2026-10-11፣ ቋሚ) እና `GLOSSARY.md` በስተቀር።

ከዚያ **ሁለት** ቦታ ተመዝግቦ ይዘጋል፦

| የት | ምን ይደረጋል |
|---|---|
| `MASTER_GUIDE.md` §5 | የዚያ task checkbox `[x]` ይሁን + **ሊንኩ ብቻ** ይጨመር → `→ [ዝርዝር](work/STEP4-TASK2.md)` |
| `PROGRESS.md` | **አንድ ረድፍ** ይጨመር። ነባር ረድፍ አይቀየርም |

> ⚠️ MASTER_GUIDE ላይ **ዝርዝር አትጻፍ** — ሊንኩ ብቻ። አለበለዚያ MASTER_GUIDE ያብጣል፣ እና 114-ፋይል ችግሩ ይደገማል።

---

## 7. 🔄 ከአንድ AI ወደ ሌላ ሲዘዋወር (Handoff)

> ገደብ ሲያልቅ · session ሲዘጋ · ወደ ውጭ AI ሲኬድ። **ትልቁ አደጋ ይህ ነው** — ሁለተኛው AI የመጀመሪያው የደረሰበትን ካላወቀ ስራውን ይደግማል ወይም ይሰብራል።

### 7.1 ከመውጣት በፊት (የአሁኑ AI ላይ) — ግዴታ

ባለቤቱ የሚለው፦

```
አቁም። handoff ስጠኝ።
```

የ AI ምላሽ **የግድ** ይህን ይዞ ይሁን፦

| | |
|---|---|
| 1️⃣ | **የደረስኩበት** — "Task 2፣ 3ኛው ንዑስ ተግባር ላይ። entitlements.dart ተጽፏል፤ service አልተጻፈም" |
| 2️⃣ | **የተነኩ ፋይሎች** — 🆕/✏️/🗑️ (§5.1 ቅርጸት) |
| 3️⃣ | **ቀጣዩ AI የሚጀምረው አንድ አረፍተ ነገር** — "`lib/services/entitlements_service.dart` ፍጠር፣ `businesses/{id}` አንብቦ `Entitlements` ይመልስ" |
| 4️⃣ | **`PROGRESS.md` ላይ ረድፍ ተጨምሯል** — 🔄 በሂደት ላይ ተብሎ |

🚫 ይህ ካልተደረገ **አትውጣ**። ግማሽ የተሰራ ስራ ሳይመዘገብ መተው = ወደኋላ መመለስ።

### 7.2 አዲሱ AI በ VS Code ውስጥ ከሆነ

**ምንም ኮፒ-ፔስት አያስፈልግም።** [`CLAUDE.md`](../CLAUDE.md) በራሱ ይነበባል። ባለቤቱ የሚለው፦

```
PROGRESS.md የመጨረሻውን ረድፍ አንብብ። ከዚያ ብቻ ቀጥል።
```

### 7.3 አዲሱ AI ከውጭ ከሆነ (web chat)

ያ AI **ፋይሎቹን አያይም።** ስለዚህ በዚህ ቅደም ተከተል፦

1. **ይህ ፋይል በሙሉ** ይለጠፍለት (`AI_CONTEXT.md`)
2. የ **7.1 handoff ማስታወሻ** ይለጠፍለት — የደረስንበት
3. የሚሰራበት ፋይል **ሙሉ ይዘት** ይለጠፍለት (ቁራጭ አይሁን)
4. ይህ ይባል፦ **"ሙሉ ፋይሉን መልሰህ ስጠኝ፣ ቁራጭ አይደለም። §5 ሪፖርት ጨምር።"**
5. የመለሰውን ኮድ ባለቤቱ ወደ VS Code ይለጥፋል

### 7.4 🔴 ሶስቱ የወርቅ ህጎች

| | |
|---|---|
| **1** | **ሁለት AI በአንድ task በአንድ ጊዜ አይሰሩ።** አንዱ ሲያልቅ ሌላው ይጀምር |
| **2** | `PROGRESS.md` ን ያላነበበ AI **አታሰራው።** ካላነበበ "ከየት ነው የጀመርከው?" ብለህ ጠይቅ |
| **3** | **አዲስ AI ሲገባ አዲስ ሀሳብ ያመጣል።** ("Cloud Functions እንጨምር"፣ "refactor እናድርግ") → **እምቢ በል።** ህግ 2 |

---

## 8. የአሁኑ ሁኔታ በአጭሩ

| | |
|---|---|
| ✅ የተሰራ | Auth · security hardening · Telebirr/CBE parsers · local SQLite · notification capture |
| ❌ ያልተሰራ | **ዋናው ምርት** — ሰራተኛ ጥያቄ ↔ ክፍያ matching · owner verification UI · status updates |
| 🔴 ያልተረጋገጠ | በእውነተኛ መሳሪያ ላይ አልተሞከረም። parser regex በእውነተኛ SMS አልተረጋገጠም |
| 🔴 አሁን ያለ ችግር | **background ክራሽ loop** — clear data/uninstall ካልተደረገ አይቆምም |

**ትክክለኛው የአሁኑ ቦታ፦ [`PROGRESS.md`](PROGRESS.md) — የመጨረሻው ረድፍ።**
