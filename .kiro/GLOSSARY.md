# PayBirr — መዝገበ ቃላት (ለባለቤቱ)

> 📚 **ይህ ፋይል የባለቤቱ የመማሪያ ፋይል ነው።**
>
> **ለ AI፦** አዲስ ቃል ሲጠቀሙ **አንድ መስመር** ብቻ ጨምሩ። ነባሩን **አትቀይሩ**። ፍቺው በአማርኛ፣ ምሳሌው ከ PayBirr ራሱ ይውጣ።
> **ለባለቤቱ፦** ያልገባዎት ቃል ሲያጋጥም "ይህ ምንድነው? በ GLOSSARY ጨምረው" ይበሉ።

---

## 🧱 መሰረታዊ

| ቃል | ምንድነው | በ PayBirr ውስጥ |
|---|---|---|
| **Flutter / Dart** | አፑ በሁለቱም (Android/iOS) እንዲሰራ የሚያደርግ መሳሪያ። Dart = የሚጻፍበት ቋንቋ | `lib/` ውስጥ ያለው ሁሉ |
| **Kotlin** | የ Android ራሱ ቋንቋ። Flutter የማይችለውን ስራ ይሰራል | SMS notification ማንበብ (`android/` ውስጥ) |
| **function** | አንድ የተወሰነ ስራ የሚሰራ የኮድ ክፍል። ስም አለው፣ ተጠርቶ ይሰራል | `parsePayment()` — SMS ወስዶ ብሩን ያወጣል |
| **class / model** | አንድ ነገርን የሚወክል ቅርጽ። "ክፍያ = ቀን + መጠን + ቁጥር" | `PaymentEvent` · `Entitlements` |
| **library / package** | ሌላ ሰው የጻፈውን ኮድ መጠቀም። ራስህ እንዳትጽፍ | `sqflite` (local DB) · `firebase_auth` |

## 🗄️ ውሂብ ማስቀመጥ

| ቃል | ምንድነው | በ PayBirr ውስጥ |
|---|---|---|
| **Firestore** | በ internet ላይ ያለ ውሂብ ማስቀመጫ (Google)። ሁሉም ስልክ ያየዋል | ሱቆች · ሰራተኞች · የተረጋገጡ ክፍያዎች |
| **SQLite (local DB)** | **በስልኩ ውስጥ** ብቻ ያለ ውሂብ ማስቀመጫ። internet አያስፈልገውም | `local_database.dart` — ገደብ ሲያልፍ ክፍያ እዚህ ይቀራል |
| **collection / doc / field** | Firestore ቅርጽ፦ collection = ማህደር · doc = ፋይል · field = በውስጡ ያለ መረጃ | `businesses` (collection) → `abc123` (doc) → `subscriptionTier` (field) |
| **query** | "እነዚህን ብቻ አምጣልኝ" ብሎ መጠየቅ | "የዚህ ሱቅ የዛሬ ክፍያዎች" |
| **LIMIT / pagination** | በአንዴ ስንት ብቻ ይመጣ። 1000 ክፍያ በአንዴ ከመጣ አፑ ይቀዘቅዛል | ታሪክ ገጽ — 20 ብቻ፣ ሲሸብልል ተጨማሪ |
| **index** | ውሂብ በፍጥነት ለማግኘት የሚሰራ አቋራጭ። ግን ማስቀመጥን ያዘገየዋል | `local_database.dart` ላይ 5 index አሉ |
| **VACUUM** | የተሰረዘ ውሂብ የያዘውን ቦታ በእውነት ማስለቀቅ | በወር አንዴ · **በፍጹም** ባለቤቱ አፑን ሲጠቀም አይሰራ |

## 🔐 ደህንነት እና ገንዘብ

| ቃል | ምንድነው | በ PayBirr ውስጥ |
|---|---|---|
| **minor units** | ገንዘብን በሳንቲም መቁጠር። 19.99 ብር = **1999** | `amountMinor` — 19.99 ብሎ ማስቀመጥ ሳንቲም ያጠፋል |
| **idempotency** | አንድ ነገር ሁለቴ ቢመጣም አንዴ ብቻ መቆጠር | doc ID = `referenceId` → ተመሳሳይ SMS ሁለቴ ሽያጭ አያስመስልም |
| **fail closed** | እርግጠኛ ካልሆኑ **ወደ ያነሰው ፈቃድ** መመለስ | Firebase ካልተነበበ "ነፃ" ይባል፣ "ምናልባት ፕሪሚየም" አይባል |
| **Firestore rules** | በ server ላይ ያለ ጠባቂ። ስልኩ ቢሰበርም ማንም ማለፍ አይችልም | ሰራተኛ ክፍያ አይጽፍም · የሌላ ሱቅ አያይም |
| **Entitlements** | "ይህ ሱቅ ምን ያህል ይፈቀድለታል" የሚል አንድ ዝርዝር | ሰራተኛ 1/2 · ክፍያ 20/50 · ታሪክ 7/14 |

## ⚙️ ከበስተጀርባ መስራት

| ቃል | ምንድነው | በ PayBirr ውስጥ |
|---|---|---|
| **NotificationListenerService** | Android ላይ የሚመጡ notification ማንበብ የሚፈቅድ | የባንክ SMS ማንበቢያው። ⚖️ ጥሬውን ወደ internet ከላከ Google አፑን **ያግዳል** |
| **WorkManager** | አፑ ተዘግቶም ስራ የሚያሰራ Android መሳሪያ | ያልተላኩ ክፍያዎችን በኋላ መላክ |
| **MethodChannel** | Flutter እና Kotlin የሚነጋገሩበት "የስልክ መስመር"። ስሙ **ፊደል በፊደል** መመሳሰል አለበት | `setBusinessId` — ስሙ ከተሳሳተ ጥሪው ጸጥ ብሎ ይወድቃል፣ native capture ይሞታል |
| **background / foreground** | foreground = አፑ ተከፍቶ · background = ተዘግቶ ግን እየሰራ | ክራሹ የሚሆነው **background** ላይ ነው |
| **UI thread** | ስዕሉን የሚሰራው መስመር። እዚህ ላይ ከባድ ስራ ከተሰራ አፑ **ይቀዘቅዛል** | parse · DB cleanup · VACUUM — ሁሉም ከዚህ ውጭ |
| **isolate** | ለብቻው የሚሰራ ሁለተኛ መስመር። UI እንዳይቀዘቅዝ | SMS parsing |
| **listener** | "ይህ ሲቀየር ንገረኝ" ብሎ የሚቀመጥ ጠባቂ | ፕሪሚየም ወደ free ሲቀየር አፑ ራሱ ያውቃል። ⚠️ ስራው ሲያልቅ `dispose` መደረግ አለበት |
| **try / catch** | "ቢሳሳት አፑ አይውደቅ" ብሎ ኮድ መጠቅለል | ሁሉም background ስራ በዚህ ውስጥ። 🚫 ባዶ `catch (_) {}` **የተከለከለ** |
| **crash loop** | አፑ ወደቀ → Android እንደገና አስነሳው → እንደገና ወደቀ → ... | አሁን ያለው ችግር። clear data ካልተደረገ አይቆምም |
| **log** | "ምን ተፈጠረ" ብሎ ኮዱ የሚጽፈው ማስታወሻ። ችግር ለማግኘት | `adb logcat` ብለው ያዩታል |
| **regex** | ጽሁፍ ውስጥ ቅርጽ የሚፈልግ ቀመር | SMS ውስጥ "1,250.00 ብር" የሚለውን ማግኘት |
| **Remote Config** | አፕ ሳያዘምኑ ከ Firebase ቅንብር መቀየር | ባንኩ የ SMS ቅርጹን ሲቀይር regex ማዘመን |
| **quota** | ነፃ plan የሚፈቅደው ጣሪያ | Spark፦ 50,000 read / 20,000 write **በቀን** |

## 🛠️ የስራ ቃላት

| ቃል | ምንድነው | ለምን ያገለግላል |
|---|---|---|
| **commit** | የተሰራውን ስራ "አስቀምጥ" ብሎ በ git መዝገብ | ችግር ሲፈጠር ወደኋላ መመለስ ይቻላል |
| **refactor** | ባህሪውን ሳይቀይሩ ኮዱን ማስተካከል | ⚠️ AI ራሱ ወስኖ **እንዳያደርገው** — የሚሰራውን ይሰብራል |
| **test (unit test)** | ኮዱ ትክክል መስራቱን የሚፈትን ሌላ ኮድ | "ነፃ ሱቅ 20 ብቻ ይፈቀድለታል" ብሎ ማረጋገጥ |
| **build / APK** | ኮዱን ወደ ስልክ ሚጫን ፋይል መቀየር | `flutter build apk` |
| **deploy** | rules/config ወደ Firebase መላክ | `firebase deploy --only firestore:rules` |
| **commit ሳይደረግ የቀረ (uncommitted)** | የተሰራ ግን ያልተመዘገበ ስራ | አደገኛ — ሊጠፋ ይችላል |
| **local ledger** | የባለቤቱ ገቢ ክፍያ መዝገብ **በስልኩ SQLite** ውስጥ። internet ባይኖርም ይታያል፤ Firestore አያነብም (ወጪ 0) | Home ላይ ያለው ጠቅላላ ብዛት እና ብር ድምር |
| **source of truth** | ሁለት ቦታ ሲኖር "የቱን ነው የምናምነው" የሚለው አንድ ቦታ | ባለቤቱ ገቢ → ስልክ SQLite · ለሰራተኛ ማረጋገጫ → Firestore |
| **`git mv`** | ፋይል ሲዛወር git "ያው ፋይል ነው፣ ቦታው ተቀየረ" ብሎ እንዲረዳ ማድረግ። ታሪኩ አይጠፋም፤ አዲስ ፈጥሮ ነባሩን መሰረዝ **አይደለም** | `COMPLETE_PROJECT_STATUS.md` ወደ `.kiro/archive/` ሲዛወር (2026-10-14) diffstat `{ => archive}/… \| 0` አሳየ — `\| 0` = አንድም መስመር አልተቀየረም |
| **three-dot diff (`...`)** | `git diff main...branch` = "ከተለያዩበት ጊዜ ጀምሮ **ብራንቹ ላይ** ምን ተጨመረ"። ሁለት ነጥብ (`..`) ግን `main` ላይ ያለውን አዲስ ስራም እንደ "ተቀነሰ" ያሳያል | `docs-cleanup` ን ለመገምገም ተጠቅሟል — በሁለት ነጥብ ቢሆን የ `main` አዲስ commit-ቹ እንደ ጥፋት ይታዩ ነበር |
| **drift (መንሸራተት)** | አንድ እውነት በሁለት ቦታ ከተጻፈ አንዱ ሲዘምን ሌላው ይቀራል። መድሃኒቱ፦ **አንድ ቦታ** እውነቱ ይኑር፣ ሌሎቹ ሊንክ ብቻ | `CLAUDE.md` ሁለት "አንብብ" ዝርዝር ነበረው → አንዱ ተወገደ። `.github/copilot-instructions.md` መዘመን ስለቀረ አሁን ተንሸራቷል |
| **sync status** | ክፍያው ወደ server ደርሷል ወይስ አልደረሰም የሚል ምልክት | `pending` በስልክ ብቻ · `synced` Firestore ደርሷል · `failed`/`dead_letter` አልተሳካም |
| **truncated preview (የተቆረጠ ቅጂ)** | ስልኩ notification ላይ ለማሳየት መልዕክቱን ቆርጦ `…` የሚጨምርበት አጭር ቅጂ። ሙሉው ለብቻው ይመጣል | የላኪ ስም `"A…"` ሆኖ የቀረው ከዚህ ነው — አሁን እነዚህ መስመሮች ይጣላሉ |
| **steering / `inclusion: always`** | በ `.kiro/steering/` ስር ያሉ ፋይሎች ራስ ላይ `inclusion: always` config ካላቸው **በየ session በራሳቸው** ወደ AI አውድ ይካተታሉ | `.kiro/steering/task-registries.md` — ⚠️ የ Kiro ብቻ ባህሪ፤ Copilot/Claude/Cursor አያነቡትም |
| **auto-read (በራሱ የሚነበብ)** | ባለቤቱ ሳይነግረው AI በራሱ የሚያነበው ፋይል | `AGENTS.md` (Codex/Cursor/Jules) · `.github/copilot-instructions.md` (Copilot) · `CLAUDE.md` (Claude Code) · `.kiro/steering/*` (Kiro ብቻ) |
| **notify-before-register (ከመመዝገብ በፊት ማሳወቅ)** | ከ task ውጭ ጉዳይ ሲገኝ **በጸጥታ ከመመዝገብ በፊት** ባለቤቱን ማሳወቅ፣ ከዚያ መዝገብ፣ ከዚያ የተመዘገበውን ማሳየት | 🔎 ረድፍ በ `SIDE_TASKS.md` · `QUICK_TASKS.md` — ህጉ 2026-10-11 |
| **fail-safe** | ማስተካከያው እርግጠኛ ካልሆነ **ወደ ነባሩ ባህሪ** ይመለሳል (ይልቅ ምንም አያጠፋም) | ellipsis ከተጣለ በኋላ ሙሉ ግጥጥሞሽ ከጠፋ ጽሑፉ እንዳለ ይቀራል |
| **Remote Config** | የ regex ፊርማዎችን ከ Firebase ላይ ያለ app-update መቀየር የሚያስችል | ⚠️ አሁን **አይሰራም** — fetch የለም፤ Task 9 ላይ ይነቃል (ፊርማ ማረጋገጫ ጋር) |
| **segment (ክፍል)** | አንድ notification ውስጥ ያለ **አንድ** መልዕክት። የስልክ notification ብዙ SMS አንድ ላይ ያጠቃልላል | "ተልኳል" እና "ገብቷል" አንድ ላይ ሲመጡ እያንዳንዱ ለብቻው ይነበባል — አለበለዚያ ገቢው ይጠፋ ነበር |
| **lease (ውሰት)** | ረድፍ **ጊዜያዊ** ተይዞ "አሁን እየተሰራበት ነው" መባሉ። ጊዜው ካለፈ **ይለቀቃል** | `processing` lease ነው፦ sync ቢቋረጥ ረድፉ ወደ `pending` ይመለስ እንጂ ለዘለዓለም አይቆም |
| **deprecated (የተተወ)** | ኮዱ አሁንም አለ ግን **አይሰራም**፣ አዲስ ስራ ላይ አይጠቀምም። ለመሰረዝ ፈቃድ ይፈልጋል | የ Dart queue/DB መንገድ — Kotlin ተክቶታል |
| **policy vs gap** | **policy** = መሆን ያለበት ህግ · **gap** = አሁን ኮዱ የሚያደርገው ስህተት | `RUNTIME_DATA_POLICY.md` ሁለቱን ለይቶ ይይዛል — bug መኖሩ ህግ አያደርገውም |
| **merge (ማዋሃድ)** | በሁለት branch ላይ የተሰራውን ስራ **አንድ ላይ መሶባሰብ**። ግጭት (conflict) ማለት ሁለቱም branch አንዱን መስመር ቀይረውት — ያንጂዜ ማን ያሸናል መመራን አለባት። PayBirr ላይ፦ `fix/step2-sync-hardening` → `main`፤ 3 ሰነድ ቦታ ተጋጭተው። |
| **command substitution** | በ shell ውስጥ በ backtick («`») ወይም `$(...)` የተክበበ ፣ንዛ፣ መልዕክት አይደለም — **ትዕዛዝ ሆኖ ይፈፅማል**። PayBirr ላይ፦ 2026-10-08 በ Markdown ጵሑፍ ውስጥ የነበረ «`git push`» ተፈፅሞ ሳይፈቀድ push አድሯል። መፍትሓው፦ ጵሑፉን ከ shell ውጪ በ `.py` ፋይል ላይ መጻፍ። |
| **listener leak (የ listener ፍሳሽ)** | ጠባቂው ስራው ካለቀ በኋላ ሳይቆም መቅረት — ዝም ብሎ ያነባል፣ quota ይበላል፣ የአሮጌ ውሂብ ያመጣል | `stop()` ተጽፎ ነበር ግን ማንም አይጠራውም ነበር፤ 2026-10-09 logout ላይ ተጠራ (G18) |
| **choke point (አንድ መውጫ)** | ተመሳሳይ ስራ በብዙ ቦታ ከመድገም ይልቅ ሁሉም የሚያልፍበት አንድ ቦታ ላይ መጻፍ | "ውጣ" በ4 ገጽ አለ፤ listener ማቆሚያው ሁሉም የሚጠራው `AppSession.clearSession()` ውስጥ አንድ ጊዜ ተጻፈ |
| **shadowing (ሽፋን)** | አንድ ስም በሁለት ትርጉም ሲኖር **ቅርቡ** ያሸንፋል። ኮዱ ይሰራል ግን የተሳሳተውን እቃ ይይዛል — compiler ስህተት አይሰጥም | `packageName` በ Android "የራሴ አፕ" ማለት ነው፤ ኮዱ ግን "የ SMS አፑ" ብሎ ሰይሞታል → የማደሻ ምልክቱ ወደ ሌላ አፕ ሄደ (O2) |
| **broadcast (ጥሪ)** | በስልኩ ውስጥ "ይህ ተፈጠረ" ብሎ የሚለቀቅ መልዕክት፤ ማን እንደሚቀበለው በግልጽ መወሰን ይቻላል | Kotlin "ክፍያ ተቀመጠ" ይላል → MainActivity ይቀበላል → ወደ Flutter ያሻግራል → Home ወዲያው ይታደሳል |
| **immutable (የማይቀየር)** | አንድ እቃ ከተፈጠረ በኋላ በውስጡ ያሉት ቁጥሮች በስህተት እንዳይቀየሩ `final` አድርጎ መቆለፍ | `Entitlements`፣ `PaymentRequest`፣ `PaymentEvent` እና `Claim` ሁሉም `const` እና `final` ናቸው |
| **TTL (Time-To-Live / የአገልግሎት ጊዜ)** | አንድ ጥያቄ የሚቆይበት የጊዜ ገደብ፤ ጊዜው ካለፈ በኋላ በራሱ `expired` ይሆናል | የሰራተኛ `PaymentRequest` ከተፈጠረ ከ30 ደቂቃ በኋላ (`expiresAt`) ያበቃል፤ ከ7/14 ቀን የክፍያ ታሪክ ቆይታ የተለየ ሰዓት ነው |
| **grandfathering (ነባሩን ማቆየት)** | የፕሪሚየም ጊዜ ሲያልቅ ቀድሞ የተጨመረውን 2ኛ ሰራተኛ ሳያባርሩ፣ አዲስ ተጨማሪ ሰራተኛ መጨመርን ብቻ መከልከል | `manage_employees_page.dart` ላይ `_employees.length >= _employeeLimit` የሚፈተሸው "ሰራተኛ ጨምር" ቁልፍ ሲጫን ብቻ ነው (D25) |
| **XSS sanitization (የጽሁፍ ማጽዳት)** | ተጠቃሚው በጽሁፍ ማስገቢያው ውስጥ ተንኮለኛ ኮድ (`<script>`) ቢጽፍ ወደ ዳታቤዝ ከመግባቱ በፊት ጠርጎ ማስወገድ | `employee_home_tab.dart` ላይ የደንበኛ ስም/ማስታወሻ በ `InputValidator.sanitizeText()` ይጸዳል |
| **idempotent (ድግግሞሽ የማይጎዳው)** | አንድን ትዕዛዝ አንድ ጊዜ ወይም አስር ጊዜ ብትጠራው ተመሳሳይ ውጤት የሚሰጥ፤ ስለዚህ "ሁለቴ ተጠራ" ብሎ መፍራት አያስፈልግም | `EntitlementsService.init()` ተመሳሳይ `businessId` ላይ ወዲያው ይመለሳል — ስለዚህ የ`AppSession` ጥሪ ሲጨመር የሁለቱ ገጾች ጥሪዎች ሳይወገዱ ቀሩ (O44) |
| **request slot (የጥያቄ ቦታ)** | Firestore rules ሰነዶችን መቁጠር ስለማይችሉ፣ "ቢበዛ 3" ለማስጠበቅ ለእያንዳንዱ ሰራተኛ የሚሰጡ ሶስት ቋሚ ሰነዶች፤ ጥያቄ የሚፈጠረው አንዱን ቦታ ይዞ ብቻ ነው | `businesses/{id}/requestSlots/{uid}_1..3`፤ 4ኛ ጥያቄ ነፃ ቦታ ስለሌለው ሰርቨሩ ይከለክለዋል |
| **server clock frame (የሰርቨር ሰዓት)** | የስልኩ ሰዓት ሊሳሳት ወይም ሊቀየር ስለሚችል፣ የጥያቄ ቆጣሪዎች "የስልክ ሰዓት + ከሰርቨር ያለው ልዩነት" ይጠቀማሉ፤ ሰዓቱ ቢቀየርም monotonic stopwatch (የማይዘል ቆጣሪ) ለውጡን ይይዛል | `RequestClock` በ `employee_home_tab.dart` — ሰዓቱ 1 ሰዓት ወደፊት ቢደረግም ጥያቄው በ30 ደቂቃው ይቆያል (O59) |
| **matching (ማዛመድ)** | የባለቤቱ ስልክ የደረሰውን ክፍያ ከሰራተኛው ጥያቄ ጋር በመጠን፣ በባንክና በሰዓት የሚያገናኝበት ስራ፤ ማዛመድ ማረጋገጥ አይደለም — ሰራተኛው ስሙን ጠይቆ ማረጋገጥ አለበት። |
| **clock anchor (የሰዓት መልህቅ)** | ክፍያው ሲደርስ የስልኩ "ከበራ ጀምሮ ያለፈ ጊዜ" (elapsedRealtime) ይመዘገባል፤ በኋላ የስልኩ ሰዓት ቢቀየርም ክፍያው የደረሰበትን ትክክለኛ ሰዓት በሰርቨር ሰዓት እንደገና ለማስላት ያገለግላል። |
| **ONE_TAP (አንድ-ንክኪ ማረጋገጫ)** | 1 ሰራተኛ ብቻ፣ ከ500 ብር በታች፣ 1 ጥያቄ ከ1 ክፍያ ጋር ሲገጣጠም ሰራተኛው የከፋዩን ስም አይቶ በአንድ ንክኪ የሚያረጋግጥበት መንገድ | ደንበኛው "ዘሪሁን" ብሎ ራሱ ሲናገር ሰራተኛው [✅ አረጋግጥ] ይጫናል |
| **LAST_FOUR (የመጨረሻ 4 ቁጥሮች)** | ሌሎቹ ሁኔታዎች ላይ የደንበኛው ስልክ/አካውንት መጨረሻ 4 ቁጥሮች ከ SMS ጋር የሚገጣጠሙበት ማረጋገጫ፤ ሰራተኛው ቁጥሩን በፍጹም አያይም | `2519****1641` → ደንበኛው "1641" ይላል |
| **server-counted extension (በሰርቨር የሚቆጠር +5)** | [+5 ደቂቃ ጨምር] የሚቆጠረው ሰርቨሩ ሲቀበለው ብቻ ነው (ቢበዛ 2 ጊዜ)፤ የስልኩ ሰዓት ጊዜ መጨመር አይችልም | ጥያቄ 5 → 10 → 15 ደቂቃ፣ ከዚያ በላይ rules ይከለክላሉ |
