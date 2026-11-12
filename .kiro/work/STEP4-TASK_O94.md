# [STEP 4 / TASK O94 + O120] — CBE ክፍያን ማንበብ + የመልዕክቱ የራሱ ሰዓት

> Base: `main` `2c4681b` · Branch: `hoplite/ialysos-2f63f7ec` · ቀን: 2026-11-10 · ባለቤቱ D1–D3ን ፈቅዷል (2026-11-10)
> Registry: [SIDE_TASKS `O94`](SIDE_TASKS.md) · [`O120`](SIDE_TASKS.md) · አዲስ የተገኘ: `O121`

## 1. የተሰራው — በቀላል ቋንቋ

- **CBE ተከፈተ፦** «CBE» የሚል ርዕስ ያለው SMS notification አሁን እንደ ቴሌብር ይነበባል፣ SQLite ላይ ይጻፋል፣ ከሰራተኛው ጥያቄ ጋር ይገጥማል።
- **ሰራተኛው CBE መምረጥ ይችላል፦** የክፍያ ጥያቄ ሲፈጥር «ንግድ ባንክ (CBE)» chip ይታያል።
- **O120፦** በአንድ notification ውስጥ የቆየ SMS ከአዲሱ SMS ጋር ቢታይ፣ የቆየው በራሱ ሰዓት ይመዘገባል።

## 2. ለምን አስፈለገ

CBE በFree ፕላን ውስጥ አለ (`entitlements.dart` `freeBanks`) ግን ኮዱ ዘግቶት ነበር (`NativePaymentParser.kt` «disabled», ላኪው ዝርዝር ውስጥ አልነበረም)። CBE SMS ሰዓት ስለሌለው የደረሰበት ሰዓት ብቻ ነው የክፍያ ሰዓቱ — ስለዚህ O120 ከCBE በፊት/ጋር መስተካከል ነበረበት።

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
- `android/app/src/main/kotlin/com/example/paybirr/CbeSms.kt` — የCBE SMS ንባብ (pure JVM፣ ሊፈተን የሚችል)
- `android/app/src/test/kotlin/com/example/paybirr/CbeSmsTest.kt` — 3ቱ እውነተኛ ናሙናዎች + አደጋ ጉዳዮች

### ✏️ ተቀየረ
- `NativePaymentParser.kt` — `parseCbe` (የተዘጋው ቅርንጫፍ ተተካ)
- `PaybirrNotificationListenerService.kt` — ላኪ `"cbe" to "cbe"` · route label · `Segment` (ጽሑፍ + የራሱ ሰዓት) · O120 በማከማቻ ጊዜ
- `BankEventTime.kt` — `ownMessageArrivalMs` + `ownArrivalForPayment` (pure)
- `BankEventTimeCaptureTest.kt` — 10 የO120 ፈተናዎች
- `lib/models/payment_request.dart` — `capturableBanks` = telebirr + cbe
- `test/task2_models_and_entitlements_test.dart` — የchip ፈተና
- `.kiro/work/SIDE_TASKS.md` (O94/O120 status + O121) · `.kiro/PROGRESS.md` · `.kiro/GLOSSARY.md`

### 🗑️ ተሰረዘ
- የለም

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `CbeSms.kt` 2. `NativePaymentParser.kt` (parseCbe) 3. `PaybirrNotificationListenerService.kt` (capture + extractSegments) 4. `BankEventTime.kt`

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | |
|---|---|
| ✅ | `git diff --check` · `dart format -o none` (parse ብቻ) · 1 ዙር ግምገማ በ`opus 5.5`፦ blocker የለም፤ 9 ነጥቦች — 2/3/4/7 ተስተካክለዋል (newest ከሁሉም መልዕክቶች፣ mirror በreference፣ pure function + ፈተና፣ ደረሰኝ ID ከኋላው ክፍተት ግዴታ፣ log `OWN_TIME`)፤ 1 እና 6 የባለቤቱ ውሳኔ (D4/D5፣ §11)፤ 5/8/9 ተመዝግበዋል |
| 📋 | Kotlin አልተሰራም (compile አልተደረገም — kotlinc/Gradle በህግ ተከልክሏል፤ Gradle unit tests O119 ምክንያት አይሮጡም) · Dart tests አልተሮጡም · የስልክ ፈተና የለም |

**ከCBE ጋር ያለው የጊዜ ህግ (አልተቀየረም):** CBE በ`BANKS_WITH_TIME` ውስጥ የለም → የደረሰበት ሰዓት = የክፍያ ሰዓት (`BankEventTime.kt:55`)።

## 5. 💎 Premium ማረጋገጫ

ምንም ቁጥር አልተጻፈም። የባንክ ዝርዝሩ ከ`entitlements` (`allowedBanks`) ∩ `capturableBanks` ነው። የመጠን ጣሪያ ያለው `MAX_AMOUNT_ETB` (አልተቀየረም) ነው።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- `parseCbe` በነበረው `parse()` try/catch ውስጥ ነው (ስህተት → `PARSE_FAILED`)፤ `CbeSms` I/O የለውም።
- Fail-closed: ደረሰኝ ሊንክ የሌለው / ስም የሌለው / መጠኑ የተቆረጠ → ክፍያ አይሆንም (unread row ብቻ)።
- Logs: ይዘት፣ ስም፣ ቁጥር፣ መለያ አይጻፍም (status/መኖር ብቻ)።
- ⚠️ D1 (ባለቤቱ ተቀብሏል): በስልክ ውስጥ «CBE» ተብሎ የተቀመጠ contact ሐሰተኛ መልዕክት ሊያሳልፍ ይችላል — ልክ እንደ O41 «127»።

## 7. ⚠️ ያልተሰራ / የቀረ

- የስልክ ፈተና (§9)። የCBE ወጪ (debit) SMS ናሙና የለም — ወጪ መልዕክት «you have received … from account» ስለሌለው ክፍያ አይሆንም፤ በስልክ ይረጋገጥ።
- InboxStyle/BigText የሚጠቀሙ SMS appዎች (ለአንድ መልዕክት ሰዓት የለም) ላይ O120 አይሰራም — የቀደመው ባህሪ ይቀጥላል።

## 8. 🐛 የተገኘ ግን ያልተነካ

- `O121` 🔴 — የቴሌብር እንግሊዝኛ መጠን በ`Double` ይለወጣል፤ ለአንዳንድ ሳንቲሞች 1 ሳንቲም ሊጠፋ ይችላል።
- `O40` ረድፍ ያረጀ ነው፦ ኮዱ አሁን ትክክለኛ ስም ብቻ ይቀበላል (`PaybirrNotificationListenerService.kt:46-54`)፤ «contains» የሚለው `senderCategory` diagnostic ብቻ ነው።
- UX፦ ሁለት ባንክ ሲኖር chip በራሱ አይመረጥም (`employee_home_tab.dart:173`) — ሰራተኛው በእያንዳንዱ ጥያቄ ባንክ ይመርጣል።

## 9. ➡️ ቀጣዩ ስራ — 🧪 የባለቤቱ የስልክ ፈተና (owner APK + employee APK፤ rules አልተቀየሩም)

1. ሰራተኛው CBE chip መርጦ 10+ ብር ጥያቄ ይፍጠር → ደንበኛው በCBE ይክፈል → ክፍያው በሰራተኛው ስልክ ይታይ፣ ይገጥም።
2. የተቀበለው ሰው ስም (በቅንፍ ያለው) እና የሂሳብ መጨረሻ 4 ቁጥር ትክክል ይሁኑ፤ ያንተ ስም/ሂሳብ አይሁን።
3. መጠኑ በሳንቲም ትክክል ይሁን (ለምሳሌ 10.50)።
4. ተመሳሳይ SMS ሁለት ጊዜ → አንድ ክፍያ ብቻ።
5. ከCBE ገንዘብ ስታወጣ (debit SMS) → ክፍያ አይሆንም።
6. O120፦ PayBirrን Force stop → CBE ክፍያ ይድረስ → ከ5+ ደቂቃ በኋላ ሌላ CBE SMS ይድረስ → አፑን ክፈት → የመጀመሪያው ክፍያ በራሱ ሰዓት ይታይ።
7. ቴሌብር እንደበፊቱ ይስራ (አንድ ክፍያ)።

## 10. 📚 ትምህርት (ለባለቤቱ)

- **Exact match (ትክክለኛ ስም)፦** «CBE» ብቻ ነው የሚቀበለው፤ «CBE Bank» ወይም «MyCBE» አይቀበልም። ምሳሌ፦ `"cbe" to "cbe"`።
- **Minor units (ሳንቲም)፦** 3,000.12 ብር = 300012 ሳንቲም፤ በ`Double` ቢሰላ 1 ሳንቲም ሊጠፋ ይችላል (O121)።
- **Fail-closed፦** ጥርጣሬ ካለ ክፍያ አይቆጠርም፤ ደረሰኝ ሊንክ የሌለው CBE መልዕክት «ያልታወቀ» ሆኖ ይቀመጣል።

## 11. ❓ የባለቤቱ ውሳኔ የሚጠብቁ (ከopus ግምገማ)

- **D4 (O120 ቀሪ)፦** notification አዲስ SMS ሳይኖረው እንደገና ቢለጠፍ (ስልክ ሲነሳ፣ restore)፣ ገና ያልተያዘው *አዲሱ* መልዕክት የተያዘበትን ሰዓት ይወስዳል። መፍትሄ፦ `postTime − የመልዕክቱ ሰዓት` > X ደቂቃ ከሆነ የራሱን ሰዓት መጠቀም — X ያንተ ውሳኔ ነው (ሀሳብ፦ 2 ደቂቃ)።
- **D5፦** የ50,000 ብር ጣሪያ (`MAX_AMOUNT_ETB`) ለCBEም ይሠራል — ከዚያ በላይ የሆነ CBE ክፍያ አይቆጠርም።
- ሌሎች (ያልተነኩ)፦ የCBE OTP/ማስታወቂያ SMS እያንዳንዱ አንድ «ያልታወቀ» local row ይፈጥራል (ገቢ አይሆንም)፤ `logRealSenderShape` diagnostic ለCBE ሁልጊዜ false ያሳያል።

## 12. ክፍል 2 (2026-11-10፣ ባለቤቱ አጽድቋል) — C · B (D5) · A0 · O105

- **C (O121) — ለሁሉም ባንኮች አንድ የሳንቲም helper፦** 🆕 `MoneyText.kt` (pure)። ቴሌብር እንግሊዝኛ (መጠን + ቀሪ ሂሳብ)፣ ቴሌብር አማርኛ፣ CBE እና ወደፊት የሚጨመሩ ባንኮች ይጠቀሙበታል፤ `Double` ተወግዷል (4.35 → 435)። `CbeSms` የራሱን ቅጂ ትቶ ይህንኑ ይጠቀማል። matcher፦ መጠኑ ትክክል ከመሆኑ በቀር አልተቀየረም።
- **B (D5) — ከ50,000 በላይ የተቀበለ ክፍያ አይጠፋም፦** `NativePaymentParser.MAX_AMOUNT_ETB` = 300,000 (ለሙከራ ጊዜ)። ባለቤቱ «መመዝገቡ ችግር የለውም፣ ወደ ማቺንግ እንዳይገባ» ስላለ፦ `PaymentMatcher.matchableAmount` (10–50,000) ከዚያ ውጭ ያለውን ከኔትወርክ በፊት `INELIGIBLE` ያደርጋል (`PaymentMatchRunner.kt:326`፣ `PaymentMatcher` decide)። ባለቤቱ በገቢ ዝርዝሩ «ጥያቄ የሌለው» ሆኖ ያየዋል (`owner_local_ledger_service.dart:145-148`)፤ ሰራተኛ አያየውም፤ offer የለም።
- **A0 (D4) — ማስረጃ ብቻ፦** `CAPTURE_TIME_EVIDENCE source=MESSAGE|WHEN|NONE age=… readDelay=… whenAge=… sms=… recovery=…` (debug build ብቻ፣ ይዘት ወይም ትክክለኛ ሰዓት የለም)። ቀረጻው አልተቀየረም። ባለቤቱ ከዚህ X ይመርጣል → A1።
- **O105፦** በባለቤቱ ቃል ተከፍቷል (ሁለተኛ ሰራተኛ አልተፈተነም)።
- **D (O119)፦** በሌላኛው AI ይሠራል — እዚህ አልተነካም።
- ✅ `git diff --check` · 1 ዙር ግምገማ በ`opus 5.5`፦ blocker የለም፤ ተስተካከሉ፦ የCBE ፈተና ጣሪያ 300,000 · `MoneyText` መጨረሻ ላይ ያለ ኮማ (`1250,`) ይታገሣል (የድሮው እንግሊዝኛ መንገድ ይቀበለው ነበር) · A0 log የSMS ቁጥርን ከdedup በፊት ይቆጥራል። ተመዝግበዋል (አልተስተካከሉም)፦ `O122` (በ"..." የተቆረጠ የቴሌብር መጠን፣ ቀድሞ የነበረ)፣ `O123` (ከ50,000 በላይ ክፍያ ምክንያቱ ሳይገለጽ «በመፈተሽ ላይ» ይታያል)። · 📋 Kotlin አልተሰራም፤ `MoneyTextTest`፣ `PaymentMatcherTest` (አዲስ 1)፣ `BankEventTimeCaptureTest` (አዲስ 3)፣ `CbeSmsTest` (ተስተካከለ) ተጽፈዋል፣ አልተሮጡም (O119)።
- 🧪 የስልክ ፈተና (debug APK)፦ (1) ቴሌብር/CBE በሳንቲም (ለምሳሌ 10.15) → መጠኑ ትክክል · (2) ከ50,000 በላይ ገቢ (ካለ) → በገቢ ዝርዝር ይታያል፣ ከጥያቄ ጋር አይገናኝም · (3) A0፦ መደበኛ SMS፣ ከዚያ Force stop → SMS → ስልኩን አስነሳ → `CAPTURE_TIME_EVIDENCE` መስመሮችን ለAI ስጥ።

## 13. ክፍል 3 (2026-11-10፣ የባለቤቱ ህግ፣ ጸድቋል) — የራሱ ሰዓት የሌለው ባንክ (CBE) በSMS app ሰዓት

- **ህጉ (ባለቤቱ)፦** CBE SMS ሰዓት ስለሌለው የSMS app-ው ለመልዕክቱ የሚሰጠው ሰዓት ይጠቀማል። (1) PayBirr ሱቁን ከተያያዘ በኋላ የመጣ ብቻ (ያለው G1 ድንበር)፤ ለጊዜው ቆሞ ሲመለስ በመሃል የመጣ (በnotification ላይ ካለ) አይጠፋም (O8 recovery)። (2) እውነተኛ ሰዓት ካልተሰጠ → ይመዘገባል፣ matching አይገባም።
- **የተሠራው፦** `BankEventTime.noBankTimeArrival` (pure)፦ ማስረጃ = የMessagingStyle ሰዓት (mirror ከሆነ በreference) → ለ1 SMS `when`። የሚታመነው፦ አውቶማቲክ ሰዓት (`phoneClockUsable`) + ≤ postTime + ≥ ሱቁ የተያያዘበት ሰዓት። ታማኝ → በዚያ ሰዓት (O8 recovered row) → matching። ያልታመነ → `storeCapturedPayment(forceSuspect)` → `suspect`፦ matcher አይመርጠውም (`NativePaymentDatabase.kt:784-785`)፣ ገቢ አይደለም፣ ግምገማ ውስጥ ይታያል።
- ቴሌብር አልተቀየረም (የባንክ ሰዓት)። X አያስፈልግም። CBE አንድ-ንክኪ እንዳለ (ባለቤቱ)።
- **ዲያግኖስቲክ፦** `CAPTURE_NO_BANK_TIME trust=MESSAGE_TIME|NOTIFICATION_WHEN|NO_EVIDENCE|CLOCK_NOT_AUTO|BEFORE_SCOPE|AFTER_POST` · `CAPTURE_SQLITE_INSERTED source=SMS_TIME|UNTRUSTED_TIME|…` · `CAPTURE_TIME_EVIDENCE … alerted=NEVER|LT10S|…` (Android 10+፤ ድምፅ/ንዝረት)።
- **የማይፈታ ገደብ፦** የቆየ SMS-ን እንደገና ሲያሳይ *አዲስ* ሰዓት የሚሰጥ SMS app ከሰዓቱ ብቻ አይታወቅም — ስልክ ማስነሳት ፈተና + `alerted=` ይነግረናል። Notification ከተጠረገ (swipe/ተነቦ) PayBirr ሊያነበው አይችልም (SMS inbox አይነበብም — Play policy)።
- ✅ `git diff --check` · 1 ዙር ግምገማ በ`opus 5.5`፦ blocker የለም። ተስተካከሉ፦ (1) የSMS ቁጥር «SIM1» የመሰለ መለያን አይቆጥርም (MessagingStyle/InboxStyle ብዛት + በBigText ውስጥ ያሉ የCBE ገቢ ዓረፍተ ነገሮች — `CbeSms.incomingCount`)፤ (3) ሱቁ ከተያያዘበት በፊት `when` ያለው SMS **ይጣላል** (ባለቤቱ ህግ (1) + G1፣ `CAPTURE_REPLAY_BEFORE_SCOPE source=WHEN`)፤ (6) `alerted=AT_POST|BEFORE_POST_…|NEVER`። ለባለቤቱ የቀሩ፦ (2) የመልዕክት ሰዓት ከnotification በኋላ ቢሆን (ጥቂት ሰከንድም) → ግምገማ (ጥብቅ ተትቷል፤ log `age=NEGATIVE` ካሳየ እንወስናለን)፤ (4) suspect የሆነ ክፍያ በኋላ በተሻለ ማስረጃ ቢመጣ አይቀየርም (DUPLICATE)። 📋 Kotlin አልተሰራም፤ `BankEventTimeCaptureTest` (አዲስ 6) + `CbeSmsTest` (አዲስ 1) ተጽፈዋል፣ አልተሮጡም (O119)።
- 🧪 የስልክ ፈተና (debug APK)፦ (1) ተራ CBE ክፍያ → `trust=MESSAGE_TIME` ወይም `NOTIFICATION_WHEN` → ይገናኛል · (2) Force stop → CBE SMS → PayBirr ክፈት → ክፍያው ይታያል፣ ሰዓቱ የSMS ሰዓት · (3) Force stop → CBE SMS → ስልኩን አስነሳ → `source=` እና `alerted=` መስመሮችን ላክ · (4) የስልክ ሰዓት «automatic» አጥፍተህ CBE → `CLOCK_NOT_AUTO` → በግምገማ ዝርዝር ብቻ፣ ሰራተኛው አያየውም · (5) ቴሌብር እንደበፊቱ።

## 14. O122 (2026-11-11፣ ባለቤቱ አጽድቋል፤ ግምገማ፦ በራሴ ብቻ — የባለቤቱ ምርጫ) — በ«...» የተቆረጠ የቴሌብር መጠን
- **ችግሩ፦** «ETB 1250...» → የመጀመሪያው ነጥብ እንደ መጠኑ አካል ስለሚወሰድ «..» ብቻ ይቀራል → መቆረጡ አይታወቅም → 1250 ብር (እውነቱ ለምሳሌ 1250.50)።
- **ለውጥ፦** `MoneyText.isCutAfter` (pure) — «…»/«...» ከመጠኑ በኋላ፣ ወይም መጠኑ በ«.» አልቆ «..» ቢከተለው → ተቆርጧል። `NativePaymentParser.firstUntruncatedAmount` ይህን ይጠቀማል።
- **ውጤት፦** ሙሉው መልዕክት (BigText/MessagingStyle) ካለ እንደበፊቱ ከእሱ ይነበባል (`preferUntruncated`)። የተቆረጠው ብቻ ካለ → `AMOUNT_MISSING` (በስልኩ ይቀመጣል፣ ገቢ አይቆጠርም፣ አይገናኝም) — ያነሰ መጠን በፍጹም አይመዘገብም።
- **ያልተቀየረ፦** CBE · የአማርኛ መልዕክት (መጠኑ ከ«ብር» በፊት ስለሚፈለግ የተቆረጠ አይገባም) · matching · rules · ገጾች።
- ✅ `git diff --check` · 📋 Kotlin አልተሰራም፣ `MoneyTextTest` (2 አዲስ ፈተና) አልተሮጠም · ስልክ ላይ አልተፈተነም (የተቆረጠ-ብቻ notification መፍጠር ከባድ ነው፤ ፈተናዎቹ ይሸፍኑታል)።
