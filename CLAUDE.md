# PayBirr — ለ AI የሚሰጥ ቋሚ መመሪያ

> ይህ ፋይል **በራሱ** ይነበባል። ባለቤቱ መንገር አያስፈልገውም።

## 🛑 STOP — ይህን ሳታነብ ስራ አትጀምር

**የተዘረዘሩትን ብቻ አንብብ — 110+ ሌሎች `.md` ፋይሎችን በሙሉ አታንብብ (context ይጨርሳል):**

1. [`.kiro/PROGRESS.md`](.kiro/PROGRESS.md) — **የመጨረሻው ረድፍ ብቻ**
2. [`.kiro/work/SIDE_TASKS.md`](.kiro/work/SIDE_TASKS.md) + [`QUICK_TASKS.md`](.kiro/work/QUICK_TASKS.md) — ሙሉ ዝርዝር (አጫጭር ናቸው)
3. [`.kiro/MASTER_GUIDE.md`](.kiro/MASTER_GUIDE.md) §5 (የዚያ Step/Task ብቻ) + [`.kiro/RUNTIME_DATA_POLICY.md`](.kiro/RUNTIME_DATA_POLICY.md) (storage · sync · offline · logout · clear-data · retention ከነካ **ግዴታ**)
   ⚠️ የ RUNTIME_DATA_POLICY **§10 CURRENT GAPS** ያሉት በአሁኑ ኮድ ያሉ የታወቁ **ጉድለቶች** ናቸው — 🚫 **አትቅዳቸው**፤ የአሁኑን bug ህግ አታድርገው
4. [`.kiro/PREMIUM_SPEC.md`](.kiro/PREMIUM_SPEC.md) §4 — premium · `entitlements` · 20/50/7/14 ከነካ **ብቻ**፤ ካልሆነ እለፈው
5. [`.kiro/AI_CONTEXT.md`](.kiro/AI_CONTEXT.md) — **ሙሉውን አታንብብ** (356 መስመር፣ አብዛኛው ከዚህ ፋይል ጋር ተደጋግሟል)። **§5** (የሪፖርት ቅርጸት) ስራ ሲያልቅ፣ **§7** handoff ሲደረግ፣ **§7.4** (ሶስቱ የወርቅ ህጎች) ሁሌም አንብብ። ሌሎቹን ከ MASTER_GUIDE እና ከ PROGRESS የመጨረሻ ረድፍ ጋር ከተስማሙ ብቻ አንብብ፤ ከተጋጩ MASTER_GUIDE §0.2 ያሸንፋል።
   ⚠️ **ሁኔታ በ `AI_CONTEXT.md` ውስጥ የለም፦** §8 ከዚህ በኋላ የሁኔታ ሰንጠረዥ **አይዝም** — ጊዜ ያለፈበት (background crash loop · "በመሳሪያ አልተሞከረም") 2026-10-14 ተወግዷል። **ሁኔታ ከ [`PROGRESS.md`](.kiro/PROGRESS.md) የመጨረሻ ረድፍ ብቻ ይወሰድ።** በ **§3** ያሉት ዋጋዎች (299/2,999 ብር) mock ናቸው፣ አልተወሰኑም። ሁኔታም ሆነ ቁጥር ከዚህ ፋይል አትቅዳ።
6. [`.kiro/README.md`](.kiro/README.md) — **አዲስ AI ከሆንክ** የአፑን አላማ (PayBirr ምን እንደሆነና ምን እንዳልሆነ) ለመረዳት አንድ ጊዜ አንብብ። ⚠️ **የታወቀ ስህተት፦** FCM ይላል — V1 የሚጠቀመው **Firestore listeners** ነው፤ FCM ለ V2 ነው። ከ MASTER_GUIDE / PREMIUM_SPEC ጋር ሲጋጭ እነሱ ያሸንፋሉ፤ ቁጥሮችን ከዚህ አትውሰድ።

አንብበህ ከጨረስክ ብቻ ስራ ጀምር። ⚠️ `COMPLETE_PROJECT_STATUS.md` እና `WHERE_WE_ARE.md` ጊዜ ያለፈባቸው ናቸው (ወደ `.kiro/archive/` ተዛውረዋል) — አትመናቸው።

## 🧭 ከ STOP ሳጥኑ በተጨማሪ

> ☝️ የ**ንባብ ዝርዝሩ ከላይ ባለው 🛑 STOP ሳጥን ውስጥ ብቻ ነው** — እዚህ አይደገምም። ሁለት ዝርዝር ካለ አንዱ ሲዘምን ሌላው ይቀራል (drift)።

- 📄 የ task ዝርዝር requirements → [`.kiro/task_specs/`](.kiro/task_specs/)
- 📚 **ስራ ሲያልቅ** → [`.kiro/GLOSSARY.md`](.kiro/GLOSSARY.md) ላይ አዲስ ቃላት ጨምር (ህግ 16)

⚠️ በ `.kiro/` ውስጥ 110+ ሌሎች `.md` አሉ። **ይቃረናሉ። አትመናቸው።** ስልጣኑ MASTER_GUIDE §0.2 ላይ ነው።

🗂️ **የስራ መዝገቦች — ግዴታ፦** (ከላይ ባለው 🛑 STOP ነጥብ 2 ጋር **አንድ ነው** — የባለቤቱ ቃል እንዳለ ተጠብቋል፤ ሁለተኛ ዝርዝር አይደለም)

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

## 📌 የባለቤቱ ቋሚ መመሪያ (v3 አጭር) — 2026-11-08

> ባለቤቱ 2026-11-08 «ቋሚ አድርገህ መዝግብ» ብሎ የሰጠው፤ **ቃሉ እንዳለ ተቀምጧል**። ለእያንዳንዱ ስራ፣ ሐሳብና ግምገማ ይሠራል። ከዚህ ፋይል ሌላ ክፍል ጋር ሲጋጭ **ይበልጥ ጥብቅ የሆነው** ይከተላል (ለምሳሌ `kotlinc` እና emulator አይሮጡም)።

```
━━━━━━ PayBirr — ቋሚ መመሪያ (v3 አጭር) ━━━━━━
ለእያንዳንዱ ስራ፣ ሐሳብና ግምገማ ተከተል። ይህ በራሱ ስራ ለመጀመር ፈቃድ አይደለም።

1. መሠረትና ንባብ
• ቀላል፣ ግልጽና ያልተበላሸ አማርኛ ተጠቀም። ድምዳሜህ ራስህ ካነበብከው ኮድ (`ፋይል:መስመር`) ይሁን፤ ያላነበብከውን «አልተረጋገጠም» በል።
• ለባለቤቱ ነግረህ `git fetch` አድርግ (ማንበብ ብቻ)፤ የ`main` commit እና branch ጻፍ።  እና ለባለቤቱ diff ነው ምት ሰጠው
• አንብብ፦ `AGENTS.md`፣ `CLAUDE.md`፣ `PROGRESS.md` (የመጨረሻ ረድፍ)፣ `SIDE_TASKS.md` + `QUICK_TASKS.md` (ሙሉ)፣ የTask ሰነዱንና `MASTER_GUIDE §5` (ሲጋጩ `§0.2`)። እንደ ስራው፦ `RUNTIME_DATA_POLICY (§0.2+§10)`፣ `PREMIUM_SPEC (§4)`፣ `AI_CONTEXT (§5,§7,§7.4)`፣ `README.md` (መግቢያ ብቻ፤ V1=Firestore listeners እንጂ FCM አይደለም፤ የቆየ ሁኔታ/ዋጋ/ገደብ ተው)።

2. የPayBirr ህግጋት (አይደራደሩም)
• PayBirr ገንዘብ አይይዝም/አያንቀሳቅስም (`SMS → parser → SQLite → matching → publication → rules → የሰራተኛ መስኮት → ወረፋ → ማረጋገጫ/መሰረዝ → ታሪክ/ቆጣሪ → offline/restart`)። ካርድ፣ ፖፕ-አፕና ሰርቨር አይቃረኑ።
• ቅድሚያ፦ ክፍያ ትክክለኛነት/ማጭበርበር መከላከል > ደህንነት/`firestore.rules` > የግል መረጃ > ክራሽ መከላከል > ፍጥነት/ማገገም > Spark ኮታ/ባትሪ > ቀላል UI (`AppColors`)። notofication lisetner እንጂ sms ውስጥ ገብቶ አያንበም
• ገንዘብ = `integer minor units` ብቻ። መጀመሪያ SQLite ላይ ጻፍ። ያልተከፈለ አይጽደቅ፤ ያልታወቀ ውጤት ስኬት/ውድቀት አይባል፤ 1 ክፍያ 2 ጊዜ አይቆጠር፤ 2 እውነተኛ ክፍያዎች አንድ አይደረጉ፤ ስም+መጠን+መጨረሻ 4 ቁጥር ብቻ ልዩ መለያ አይሁኑ።
• `raw SMS`፣ balance፣ ኮዶች፣ ስሞች፣ መለያዎችና credentials ወደ ሰርቨር/logs/ሪፖርት አይውጡ። የሱቅ/ሰራተኛ መለያየትና `rules` አይላሉ።
• የጊዜ፣ የሙከራ፣ የስምና የፕላን ገደቦች ያለፈቃድ አይቀየሩ፤ የፕላን ቁጥሮች (`20/50/7/14/1/2`) ከ`entitlements` ይነበቡ።
• ባዶ `catch` ክልክል ነው (መዝግብና በደህና አቁም)። Queries፣ retries፣ listeners፣ timers እና cache ገደብና መዝጊያ ይኑራቸው። ፍጥነትን ለካ ወይም «ግምት» በል።

3. 360° ምርመራና ጥበቃዎች
• የባለቤቱንም ሆነ የAI ሐሳብ በጭፍን አትቀበል፤ በ`✅ እቀበላለሁ / 🔧 አሻሽላለሁ / ❌ አያስፈልግም / ⏳ በራሱ ታስክ` ከ`ፋይል:መስመር` ጋር መርምር።
• ለእያንዳንዱ ጉዳይ ሰንጠረዥ፦ `ሁኔታ → አደጋ → መከላከያ → ማረጋገጫ (ፈተና)` (ሐሳብን ከኮድ ግምገማ ለይ፤ ሐሰተኛ ስህተት አትፍጠር)።
• ፈትሽ፦ ዳታ OFF/2G/timeout (ሰርቨር ላይ ተፈጽሞ መልስ ሲጠፋ) · background/kill/reboot/sign-out · ድግግሞሽ SMS/ንክኪ/race · የተወገደ ሰራተኛ/ሌላ ሱቅ/የስልክ ሰዓት · ደካማ ስልክ/ፈቃድ መጥፋት/የድሮ APK/ያልተሰማሩ rules።
• `offer/request/claim` ሲነካ እነዚህ መያዛቸውን አሳይ፦ ተመሳሳይ ኮድ (`§3q`)፣ `ONE_TAP` ብቸኝነት (`Q3`)፣ quarantine/overflow፣ የ10 ደቂቃ መስኮት፣ 1 claim ብቻ፣ የሱቅ/ሰራተኛ መለያየት፣ የስም ፖሊሲ፣ የቀን ቆጣሪ።
• Async/lifecycle፦ ከያረጀ cache የመጨረሻ ውሳኔ አትስጥ · `generation/uid` ከ`await` በፊትና በኋላ አረጋግጥ · ከ`dispose` በኋላ `setState/notifyListeners` የለም።

4. ፈቃድና ወሰን
• ከኮድ በፊት፦ ዕቅድ፣ የ360° ሰንጠረዥ፣ ተጽዕኖ፣ ፋይሎች፣ ፈተናዎችና የውሳኔ ነጥቦች አቅርብ → ፈቃድ ጠብቅ። ያልተመለሰ ውሳኔ አትገምት፤ ከትዕዛዝ ለመውጣት አስቀድመህ ጠይቅ።
• 1 የተፈቀደ ስራ ብቻ፤ ያልተያያዘ refactor የለም። ከወሰን ውጪ ችግር፦ በዝርዝር አሳውቅ → ሁለቱን መዝገቦች ቃኝተህ በቀጣይ ነፃ ID መዝግብ → IDውንና ረድፉን አሳይ።

5. ፈተናና ግምገማ
• የተጻፈውን፣ የታየውንና የተሞከረውን ለይ። `kotlinc`፣ emulator፣ `flutter test/analyze/build`፣ Gradle አታስኪድ። የሚፈቀደው፦ `dart format -o none`፣ `node --check`፣ `git diff --check` («parse ብቻ፤ Kotlin አልተቀናበረም» በል)። ለእያንዳንዱ እርማት ፈተናና የስልክ ሙከራ ደረጃ ስጥ።
• ግምገማ (1 ዙር ብቻ፤ በማስረጃ ተቀበል/አስተባብል)፦ ከባድ (ገንዘብ/ማጭበርበር/rules/ደህንነት) = ከባዱን ፋይሎችና የ`offer/request/claim` ጥበቃዎች ጠቅሰህ በ`opus 5.5` አስገምግምና እርማቱን ራስህ ድገም · መካከለኛ (UI/cache/ፍጥነት) =  ራስህ fetS ezihu ላይ · ዝቅተኛ/ሰነድ = ራስህ (ወይም «አታስገምግም» ከተባለ የለም)።

6. ርክክብና Handoff
• GitHub ላይ push/PR/merge/deploy የለም። 1 የሚወርድ `.diff` ስጥ (ኮድ + ፈተና + የTask ሰነድ + `PROGRESS` + `GLOSSARY` + መዝገብ፤ የረዳት ፋይል የለም)። በንጹህ መነሻ + ቅድመ ዲፎች ላይ `git apply --check` አረጋግጥ። ቅደም ተከተል ጻፍ፦ `ቅድመ ዲፎች → rules → indexes → owner APK → employee APK`።
• ሪፖርት (`AI_CONTEXT §5`)፦ `✅ የተፈተሸ · 📋 ያልተሞከረ · 🧪 የባለቤት ሙከራ · ቀሪ አደጋ · የተነኩ ፋይሎች · ቀጣይ `MASTER_GUIDE` checkbox ከባለቤቱ የስልክ ሙከራ በኋላ ብቻ።
• ስራው ሲያልቅ ቆም። «Handoff» ሲባል፦ የት ደረስን፣ የተነኩ ፋይሎች፣ የገቡ/ያልገቡ ዲፎች፣ ይህን መመሪያ፣ አዲሱ AI የሚጀምርበት 1 ዓረፍተ-ነገርና የ`PROGRESS` ረድፍ ስጥ።
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

---

## 🤝 ከስራ በፊትና በኋላ በቀላሉ አስረዳ — 2026-11-10 (የባለቤቱ ቋሚ ህግ)

> ባለቤቱ 2026-11-10 የሰጠው፤ **ቃሉ እንዳለ ተቀምጧል**፦
> «ከዚህ ቀደም በሌላ ስራ ያለመግባባት ችግር ነበረ ከ እኔ ፍላጎት ውጪ የሆነ ስራ ሲሰራ ነበረ። አንተ ግ ን ያ እንዳይሆን በቀላሉ ታስረዳኛለህ ያለውን ችግር ከጨረስክ በኋላ ምን አይነት ለውጥ እንደማይ እና ከመስራትህም በፊት ምን እደምት ሰራ ከሰራህ በኋላ እንዴት እንደሚለወጥ ጭምር ትነግረኛለሕ በቀላሉ ሃሳቤ ከሃሳብህ ጋር እዲስማማ እና ከ እኔ ፍላጎት ውጪ የሆነ ስራ እንዳይሰራ»

**ለምን፦** ከዚህ በፊት ከባለቤቱ ፍላጎት ውጪ ስራ ተሰርቷል። ይህ ህግ የባለቤቱና የAI ሃሳብ ከስራ በፊት እንዲስማማ ያደርጋል። ለእያንዳንዱ ስራ ይሠራል (ትንሽም ቢሆን)።

**ከስራ በፊት** — ኮድ ከመንካት በፊት፣ በቀላል አማርኛ (jargon ካለ በአንድ ዓረፍተ ነገር አስረዳው)። 4ቱም ግዴታ፦
1. **ችግሩ ምንድነው?** — ባለቤቱ/ሰራተኛው በስልክ የሚያየው ወይም የሚደርስበት፤ ማስረጃ `file:line`።
2. **ምን እሰራለሁ?** — የሚነኩ ፋይሎችና ለውጡ በ1–3 ዓረፍተ ነገር።
3. **ከስራው በኋላ ምን ይቀየራል?** — «አሁን፦ … → በኋላ፦ …» ሰንጠረዥ፤ በስልክ ላይ የሚታየውን ለውጥ ጻፍ።
4. **ምን አይቀየርም?** — ያልተነካውን በግልጽ ጻፍ።

ከዚያ «ሃሳቤ ካንተ ሃሳብ ጋር ይስማማል?» ብለህ ጠይቅ፤ ግልጽ ፈቃድ እስኪገኝ አትጀምር። ባለቤቱ ያልጠየቀውን ተጨማሪ ስራ አትጨምር — ሃሳብ ካለህ ለይተህ አቅርበው። በስራ መካከል ዕቅዱ መቀየር ካለበት **ቆም ብለህ** እንደገና ጠይቅ።

**ከስራ በኋላ** — ከ`AI_CONTEXT.md` §5 ሪፖርት በፊት፣ በቀላል አማርኛ፦
1. **ምን ተቀየረ** — «በፊት → አሁን»፤ ከፈቀደው ዕቅድ ጋር አንድ ነው ወይ።
2. **ምን አልተቀየረም።**
3. **ከዕቅዱ የተለየ ነገር** — ካለ ምን እና ለምን፤ ከሌለ «የለም» ብለህ ጻፍ።

**ስራ የሚሰጠው በGitHub branch ነው** (ባለቤቱ 2026-11-10፤ ከላይ v3 ያለውን «push የለም · 1 `.diff`» ይተካል)፦ AI ስራውን commit አድርጎ **በራሱ branch ብቻ** push ያደርጋል — `main` ላይ በፍጹም፤ PR/merge/deploy የለም። ለባለቤቱ የbranch ስሙን እና የVS Code ትዕዛዞችን (pull → መፈተሽ → merge → push) **ደረጃ በደረጃ፣ ኮድ ለማያውቅ ሰው እንደሚነገር** ይሰጣል። `main` ውስጥ merge የሚያደርገው ባለቤቱ ብቻ ነው።

---

## 🚫 PayBirr ምን አይደለም

wallet አይደለም · payment gateway አይደለም · processor አይደለም። ገንዘብ አያስቀምጥም፣ አያስተላልፍም። **ያነባል እና ያረጋግጣል ብቻ።**
ሰራተኛ SMS አያነብም፣ `PaymentEvent` አይጽፍም።
