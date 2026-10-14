# PayBirr — ለ AI የሚሰጥ ቋሚ መመሪያ

> ይህ ፋይል **በራሱ** ይነበባል። ባለቤቱ መንገር አያስፈልገውም።

## 🛑 STOP — ይህን ሳታነብ ስራ አትጀምር

**የተዘረዘሩትን ብቻ አንብብ — 110+ ሌሎች `.md` ፋይሎችን በሙሉ አታንብብ (context ይጨርሳል):**

1. [`.kiro/PROGRESS.md`](.kiro/PROGRESS.md) — **የመጨረሻው ረድፍ ብቻ**
2. [`.kiro/work/SIDE_TASKS.md`](.kiro/work/SIDE_TASKS.md) + [`QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md) — ሙሉ ዝርዝር (አጫጭር ናቸው)
3. [`.kiro/MASTER_GUIDE.md`](.kiro/MASTER_GUIDE.md) §5 (የዚያ Step/Task ብቻ) + [`.kiro/RUNTIME_DATA_POLICY.md`](.kiro/RUNTIME_DATA_POLICY.md) (storage/sync/offline/logout ከነካ ብቻ)
4. [`.kiro/PREMIUM_SPEC.md`](.kiro/PREMIUM_SPEC.md) §4 — premium · `entitlements` · 20/50/7/14 ከነካ **ብቻ**፤ ካልሆነ እለፈው
5. [`.kiro/AI_CONTEXT.md`](.kiro/AI_CONTEXT.md) — **ሙሉውን አታንብብ** (356 መስመር፣ አብዛኛው ከዚህ ፋይል ጋር ተደጋግሟል)። **§5** (የሪፖርት ቅርጸት) ስራ ሲያልቅ፣ **§7** handoff ሲደረግ፣ **§7.4** (ሶስቱ የወርቅ ህጎች) ሁሌም አንብብ። ሌሎቹን ከ MASTER_GUIDE እና ከ PROGRESS የመጨረሻ ረድፍ ጋር ከተስማሙ ብቻ አንብብ፤ ከተጋጩ MASTER_GUIDE §0.2 ያሸንፋል።
   ⚠️ **በ `AI_CONTEXT.md` ውስጥ ጊዜ ያለፈበት፦** §8 "የአሁኑ ሁኔታ" background crash loop እንዳለ እና በመሳሪያ ምንም እንዳልተሞከረ ይላል — ሁለቱም ያለፈባቸው ናቸው (PROGRESS ይመልከት)። ዋጋዎቹ (299/2,999 ብር) mock ናቸው። ሁኔታም ሆነ ቁጥር ከዚያ አትቅዳ።
6. [`.kiro/README.md`](.kiro/README.md) — **አዲስ AI ከሆንክ** የአፑን አላማ (PayBirr ምን እንደሆነና ምን እንዳልሆነ) ለመረዳት አንድ ጊዜ አንብብ። ⚠️ **የታወቀ ስህተት፦** FCM ይላል — V1 የሚጠቀመው **Firestore listeners** ነው፤ FCM ለ V2 ነው። ከ MASTER_GUIDE / PREMIUM_SPEC ጋር ሲጋጭ እነሱ ያሸንፋሉ፤ ቁጥሮችን ከዚህ አትውሰድ።

አንብበህ ከጨረስክ ብቻ ስራ ጀምር። ⚠️ `COMPLETE_PROJECT_STATUS.md` እና `WHERE_WE_ARE.md` ጊዜ ያለፈባቸው ናቸው (ወደ `.kiro/archive/` ተዛውረዋል) — አትመናቸው።

## 🧭 መጀመሪያ ይህን አድርግ (በየ session)

1. [`.kiro/PROGRESS.md`](.kiro/PROGRESS.md) — **የመጨረሻውን ረድፍ** አንብብ። የት እንዳለን ያ ይነግርሃል
2. [`.kiro/AI_CONTEXT.md`](.kiro/AI_CONTEXT.md) — ማዘዣ (ፕሮጀክቱ፣ ቁጥሮች፣ ህጎች፣ ሪፖርት ቅርጸት) — ⚠️ ሙሉ አይነበብ፤ ከላይ ባለው 🛑 STOP ነጥብ 5 መሰረት ብቻ
3. [`.kiro/MASTER_GUIDE.md`](.kiro/MASTER_GUIDE.md) §5 — የዚያ Step/Task ክፍል **ብቻ**
4. [`.kiro/RUNTIME_DATA_POLICY.md`](.kiro/RUNTIME_DATA_POLICY.md) — ⚙️ task-ው **storage · sync · offline · logout · clear-data · retention** ከነካ **ግዴታ**። §10 CURRENT GAPS ያሉት የታወቁ ጉድለቶች ናቸው — 🚫 **አትቅዳቸው**
5. [`.kiro/PREMIUM_SPEC.md`](.kiro/PREMIUM_SPEC.md) §4 — የዚያ task premium contract
6. የ task ዝርዝር requirements → [`.kiro/task_specs/`](.kiro/task_specs/)
7. ስራ ሲያልቅ → [`.kiro/GLOSSARY.md`](.kiro/GLOSSARY.md) ላይ አዲስ ቃላት ጨምር (ህግ 16)

⚠️ በ `.kiro/` ውስጥ 110+ ሌሎች `.md` አሉ። **ይቃረናሉ። አትመናቸው።** ስልጣኑ MASTER_GUIDE §0.2 ላይ ነው።

🗂️ **የስራ መዝገቦች — ግዴታ፦**

> Before starting any task, read .kiro/work/SIDE_TASKS.md and QUICK_TASKS.md.
> Never skip these files.

> 🇪🇹 ማንኛውንም task ከመጀመር በፊት [`work/SIDE_TASKS.md`](.kiro/work/SIDE_TASKS.md) እና [`work/QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md) አንብብ፤ እነዚህን ፋይሎች በፍጹም አትዝለል።

> 📢 **የባለቤቱ ፈቃድ — ግዴታ፣ ለማንኛውም task** (የባለቤቱ ቃል 2026-10-11)፦ **አንድም task ባለቤቱን ሳያሳውቅ መስራት የለበትም።** ይህ **ለ3–5 ብቻ አይደለም** — አንድ የመዝገብ ጉዳይ፣ አንድ QUICK_TASKS item ወይም አንድ MASTER_GUIDE Step/Task ሁሉም ተመሳሳይ ፈቃድ ይፈልጋሉ።
> 1. **ባለቤቱን አሳውቅ፤ ሙሉውን ዝርዝር/ዕቅድ አሳየው** — ባለቤቱ እንዲወስን የሚበቃ ዝርዝር ስጥ። 🚫 **በአንድ መስመር አታጥረው።**
> 2. **ግልጽ ፈቃድ ጠብቅ።**
> 3. ከዚያ ብቻ ጀምር።
>
> 🔎 **ከወሰን ውጭ ጉዳይ ካገኘህ (MASTER_GUIDE/Step/ማንኛውም task)፦** አሁን አታስተካክለው፤ በጸጥታም አትመዝግበው።
> 1. **በመጀመሪያ ባለቤቱን ሙሉ በሙሉ አሳውቅ** (ምን · የት · ለምን አስፈለገ)። 🚫 **በአንድ መስመር አታጥረው።**
> 2. **ከዚያ መዝግብ** — [`SIDE_TASKS.md`](.kiro/work/SIDE_TASKS.md) ወይም [`QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md) (ቀጣዩ ነፃ ID — አትቀይር/አታዋህድ/አትሰርዝ)።
> 3. **ምን እንደመዘገብክ ለባለቤቱ አሳየው** (ID + የጻፍከው ረድፍ) — ያለባለቤቱ እውቀት ምንም አይመዘገብም።

🔄 **ይህ ፋይል ሲቀየር** — [`AGENTS.md`](AGENTS.md) እና [`.github/copilot-instructions.md`](.github/copilot-instructions.md) ም **አብረው ይዘመኑ**። ከ VS Code ውጭ ያሉ AI የሚያነቡት እነሱን ነው።

---

## 🔴 የማይደራደሩ 17 ህጎች

**ስራ**
1. **አንድ task ብቻ።** ቀጣዩን አትጀምር። ካለቀ አቁመህ ሪፖርት አድርግ
2. **አዲስ ሀሳብ/feature/library አታምጣ።** MASTER_GUIDE §5 ውስጥ ያለውን ብቻ። ከወሰን ውጭ ችግር ካገኘህ **ንገር እንጂ አታስተካክል**
3. **ነባር የሚሰራ ኮድ አትፍርስ።** refactor አትጀምር። ፋይል/function አትሰይም። task የማይፈልገውን ፋይል አትንካ
4. **ማንኛውም መሰረዝ (ፋይል · collection · field · schema) ከመደረጉ በፊት ይጠየቅ**

**ገንዘብ**
5. **ገንዘብ = integer minor units** (`amountMinor`)። `double` ለ ማሳያ **ብቻ**። rounding = የተሳሳተ ብር
6. **ክፍያ አይጠፋ።** parse ከተደረገ በኋላ ጸጥ ብሎ አይጣል። ሁሌም local ይጻፍ፣ ከዚያ sync ይሞከር
7. **ክፍያ አይደገም።** doc ID = `referenceId` (idempotency)። ተመሳሳይ SMS ሁለቴ = ሁለቴ የተቆጠረ ገንዘብ

**ክራሽ እና ፍጥነት**
8. **ክራሽ አይኖርም።** `NotificationListenerService` · WorkManager · isolate · MethodChannel · Firestore listener (`onError` ግዴታ) · SQLite — ሁሉም try/catch ውስጥ።
   🚫 ባዶ `catch (_) {}` **የተከለከለ** — ክራሽ ይደብቃል፣ ክፍያ ያጠፋል። ሁሌም log፣ ከዚያ fail closed
9. **ፍጥነት፦** UI thread ላይ ከባድ ስራ የለም (parse · DB cleanup · VACUUM · crypto)። query ሁሉ `LIMIT` + pagination። startup < 2 ሰከንድ
10. **ደካማ መሳሪያ አስብ፦** 2GB RAM Android Go · Tecno/Infinix/Xiaomi (background አጥፊ OEM) · የተቆራረጠ network · battery < 2%/ቀን

**ደህንነት**
11. **የግል መረጃ አይወጣ።** `localRawPayload` (ጥሬ SMS) መሳሪያውን **በፍጹም አይለቅም**። Firestore/log/crash-report ላይ አይገባም። ⚖️ Play Store `NotificationListenerService` ፖሊሲ — ጥሬ notification ወደ server ከሄደ **አፑ ይታገዳል**
12. **Firestore rules አይላላም።** Rule 18 business isolation · Rule 22 owner-only PaymentEvent · fail closed። ⚠️ Spark (ነፃ) plan፦ 50k read / 20k write በቀን — listener leak ሁሉንም ሱቆች ያቆማል

**💎 Premium**
13. ቋሚ ቁጥር (`20` `50` `7` `14` `1` `2`) አትጻፍ → `entitlements` አንብብ። V1 premium በ**መጠን** ብቻ ይለያያል

**⚙️ አካባቢ**
14. `flutter test` / `analyze` / `build` እና Gradle **አትሂድ**። ባለቤቱ ራሱ ያደርጋል
15. በ `.kiro/` ስር አዲስ `.md` አትፍጠር — ከ `.kiro/work/STEP_-TASK_.md` · `.kiro/work/SIDE_TASKS.md` · `.kiro/work/QUICK_TASKS.md` · `.kiro/steering/task-registries.md` እና `.kiro/GLOSSARY.md` (append-only) በስተቀር
    > ℹ️ [`RUNTIME_DATA_POLICY.md`](.kiro/RUNTIME_DATA_POLICY.md) በባለቤቱ **አንድ ጊዜ** ፈቃድ (2026-10-04) ተፈጥሯል። ያ ፈቃድ **አልቋል**።
    > ℹ️ ሶስቱ የስራ መዝገቦች (`SIDE_TASKS` · `QUICK_TASKS` · `steering/task-registries`) በባለቤቱ **አንድ ጊዜ** ፈቃድ (2026-10-11) ተፈጥረዋል፤ አሁን **ቋሚ የተፈቀዱ** ናቸው። ያ ፈቃድ **እነዚህን ሶስት ብቻ** ይሸፍናል — ሌላ አዲስ `.md` አይፈጠር።

**📚 ማስተማር**
16. **ባለቤቱ የኮድ እውቀት የለውም፣ ግን መማር ይፈልጋል።** ስራ ሲያልቅ በሪፖርቱ መጨረሻ `📚 ትምህርት` ጨምር፦ በዚህ task ውስጥ **በእውነት የተጠቀምከውን** ከ**3 ያልበለጠ** ጽንሰ-ሀሳብ · አንዳንዱን **በ2 መስመር በአማርኛ** · ምሳሌው ከ PayBirr ራሱ ይውጣ።
    አዲስ ቃል ከተጠቀምክ → [`.kiro/GLOSSARY.md`](.kiro/GLOSSARY.md) ላይ **አንድ መስመር** ጨምር (ነባሩን አትቀይር)።
    🚫 ትምህርት ቤት አትክፈት። tutorial · የቤት ስራ · "ይህን አንብብ" አትስጥ። ትምህርቱ ከተሰራው ስራ **ብቻ** ይውጣ

**🔄 ማስረከብ (Handoff)**
17. ባለቤቱ **"አቁም"** ወይም **"handoff"** ካለ — task ባልጨረስክም፦ (a) የደረስክበትን ቦታ በትክክል ንገር · (b) የተነኩ ፋይሎች ዝርዝር ስጥ · (c) **ቀጣዩ AI የሚጀምረውን አንድ አረፍተ ነገር** ጻፍ · (d) `PROGRESS.md` ላይ ረድፍ ጨምር። **ግማሽ የተሰራ ስራ ሳይመዘገብ አይተው።**

---

## ✅ ስራ ሲያልቅ (የግዴታ 3ቱም)

ባለቤቱ **ኮድ አያውቅም**። ስራውን ውጭ ላለ AI አሳይቶ ያስገመግማል።

1. **ሪፖርት** → `AI_CONTEXT.md` §5 ቅርጸት። የተነኩ ፋይሎች 🆕/✏️/🗑️ ተለይተው + "ለውጭ ግምገማ የሚያስፈልጉ" ዝርዝር
2. **`.kiro/work/STEP_-TASK_.md`** ይጻፍ (`work/_TEMPLATE.md` ተጠቀም) — **ዝርዝሩ እዚያ ብቻ**
3. **`MASTER_GUIDE.md` §5** — checkbox `[x]` + **ሊንክ ብቻ**  ·  **`PROGRESS.md`** — አንድ ረድፍ

ሁሌም ✅ **የተረጋገጠ** (በመሳሪያ ተሂዷል) እና 📋 **የተባለ** (ኮድ ተጽፏል ብቻ) ለይ። **አታጋንን።**

---

## 🚫 PayBirr ምን አይደለም

wallet አይደለም · payment gateway አይደለም · processor አይደለም። ገንዘብ አያስቀምጥም፣ አያስተላልፍም። **ያነባል እና ያረጋግጣል ብቻ።**
ሰራተኛ SMS አያነብም፣ `PaymentEvent` አይጽፍም።
