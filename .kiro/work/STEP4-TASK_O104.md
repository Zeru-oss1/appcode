# [Step 4 / SIDE O104] — ቀሪ ጠርዞች፦ የባለቤቱ ስልክ ሰዓት «Automatic» ግዴታ + የ[አቋርጥ] የሰዓት ዘብ

| | |
|---|---|
| **Step / Task** | Step 4 / SIDE `O104` (ቀሪ ጠርዞች ① እና ②) |
| **ቀን** | 2026-11-27 (ፖፕ አፕ ማስተካከያ እና መዝጊያ፦ 2026-11-28) |
| **ሁኔታ** | ✅ ተዘግቷል (`[x]`) — በባለቤቱ ሙከራና መመሪያ መሠረት (መነሻ `main` `2dfbde1` + `paybirr-O104-popup-and-close.diff`) |
| **የሰራው** | Claude (Opus 5.5)፤ መነሻ `main` `6b5a09b` |

---

## 1. የተሰራው — በቀላል ቋንቋ

- የባለቤቱ ስልክ ሰዓት «Automatic» ካልሆነ፣ አፑ ሲከፈትም ሆነ ሲመለስ ሙሉ ገጽ ይታያል። ሰዓቱ ሲበራ ገጹ በራሱ ይጠፋል።
- ክፍያ ከበስተጀርባ መቀበል ግን አይቆምም።
- ሰዓቱ ገና ያልተፈተሸ ክፍያ ላይ [አቋርጥ] ሲነካ መጀመሪያ ሰዓቱ ይፈተሻል። ቢስማማ ይቋረጣል። ካልተስማማ «⚠️ ግምገማ የሚፈልግ» ይሆንና ከገቢ ይወጣል። መፈተሽ ካልተቻለ ምንም አይቀየርም።
- ትናንሽ (<10 ብር)፣ ትልልቅ (>50,000) እና reference የሌላቸው ክፍያዎችም ሰዓታቸው ይፈተሻል።

## 2. ለምን አስፈለገ

ሰዓቱ በእጅ ሲሞላና ኢንተርኔት ሳይኖር፣ የቆየ ወይም የተቀየረ SMS በ[አቋርጥ] ለዘለቄታው በዛሬ ገቢ ውስጥ ይቀር ነበር (ጠርዝ ①)። ትናንሽ ክፍያዎች ደግሞ ሰዓታቸው በፍጹም አይፈተሽም ነበር (ጠርዝ ②)። በዚህም የባለቤቱ የዛሬ ገቢ በውሸት ይጨምር ነበር (O93 ቤተሰብ)።

### ኮዱ ከስራው በፊት (ማስረጃ፣ `6b5a09b`)
- `NativePaymentDatabase.kt:661-670` — በcapture ጊዜ ፍተሻው የሚደረገው የታመነ ሰዓት ካለ ብቻ ነው።
- `NativePaymentDatabase.kt:1312-1328` — [አቋርጥ] `NULL` እና `ineligible` ረድፎችን ያለ ፍተሻ ይቀበላል።
- `NativePaymentDatabase.kt:806-822` — matcher `NULL` እና `retry` ብቻ ያነባል፤ `skipped`ን መልሶ አያይም።
- `PaymentMatchRunner.kt:316-333` — `ineligible` የሚባለው ከሰዓት ፍተሻው (`:359-379`) **በፊት** ነው።
- `owner_local_ledger_service.dart:344` — `suspect` ያልሆነ ሁሉ በገቢ ይቆጠራል።

## 2a. የባለቤቱ ውሳኔዎች (2026-11-27)

| # | ውሳኔ |
|---|---|
| 1ሀ | አዲሶቹ 2 መልዕክቶች `AppColors.black` + `clearSnackBars()`፤ የነበሩት 2 መልዕክቶች አልተቀየሩም |
| 2ሀ | ሙሉ ገጹ በroot navigator ላይ ከሁሉም ገጾች በላይ ይከፈታል፤ Back አይዘጋውም |
| 3ሀ | reboot ከተደረገ በኋላ ሰዓት የማይጽፍ ባንክ → ምንም አይቀየርም + የኢንተርኔት መልዕክት |
| 4 | የእንግሊዝኛ ጽሑፍ በ`isAmharic ? … : …`፤ ገጹ ቆንጆና ባለሙያዊ፣ የአፑ ቀለሞች ብቻ፣ **ቀይ የለም** |
| — | ለግምገማ መልዕክት አዲስ ቃል የለም፤ ነባሩ ስያሜ `⚠️ ግምገማ የሚፈልግ` ይጠቀማል (ውስጣዊ ምክንያቱ አይነገርም)። ሰዓቱ ሲያልታወቅ፦ «ማረጋገጥ አልተቻለም። እባክዎ ኢንተርኔት ይፈትሹ።» |

## 2b. እንዴት ተሰራ

- **A — Kotlin:**
  - `NativePaymentDatabase.phoneClockTrusted(context)` ነባሩን `BankEventTime.phoneClockUsable(AUTO_TIME==1, now)` ይጠቀማል። ማንበብ ካልተሳካ log + `false` ይመልሳል።
  - `MainActivity` ውስጥ ሁለት ዘዴዎች፦ `isPhoneClockTrusted` እና `openDateSettings` (`ACTION_DATE_SETTINGS`፤ ካልተሳካ `ACTION_SETTINGS`)።
- **A — Dart:**
  - `auto_time_gate_page.dart`፦ `PhoneClockGate.check` (አንድ ገጽ ብቻ፣ በroot navigator ላይ) እና `AutoTimeGatePage` (`PopScope(canPop:false)`፤ resume እና «እንደገና ፈትሽ» ላይ እንደገና ይፈትሻል)።
  - `OwnerMainScreen` ገጹን በ`initState` (post-frame) እና resume ላይ ይጠራል።
- **B — Kotlin:**
  - `NativePaymentDatabase.skipPaymentForOwnerChecked` በአንድ transaction ውስጥ ይሰራል። ረድፉን በነባሩ ወሰን (ሱቅ + uid + id + `offer_state IS NULL`) ያነባል፤ ከዚያ ይወስናል።
  - `retry`/`none`/`late` እንደበፊቱ `skipped` ይሆናሉ።
  - `NULL`/`ineligible` ረድፎች በ`BankEventTime.localTimeVerdict` ይፈረዳሉ፦ KNOWN → `skipped` · SUSPECT → `suspect` · UNKNOWN → ምንም አይቀየርም።
  - `moveMatchStatus` ያነበበውን ሁኔታ እንደገና አረጋግጦ ብቻ ያዘምናል።
  - የሚመልሰው፦ `skipped` / `suspect` / `need_clock` / `refused`።
  - ሰዓቱ፦ `offlineOffsetMs` = cached server offset፤ ከሌለ Automatic ሰዓት ከሆነ `0`፤ ከሌለ `null`።
  - ነባሩ `skipPaymentForOwner` አልተሰረዘም (ህግ 4)፤ ደዋይ ግን የለውም።
- **B — Dart:**
  - `skipPayment` አሁን `OwnerSkipOutcome` ይመልሳል (4 ውጤቶች)። የድሮው native `true`/`false` መልስ ተቀባይነት አለው።
  - `canSkipRow` አልተቀየረም።
- **C:** `PaymentMatchRunner.runInternal` ደረጃ 1 ላይ፣ `ineligible` ከመባሉ በፊት `localTimeVerdict` ይጠራል። SUSPECT ከሆነ `MATCH_SUSPECT`፤ ያለበለዚያ እንደበፊቱ። ሰዓቱ አንድ ጊዜ ብቻ ይነበባል (`LocalClock`)፤ ስህተት ቢፈጠር `ineligible` ይሆናል። log ላይ `earlySuspect` (ቁጥር ብቻ) ተጨምሯል።
- **ብቸኛው መጋራት፦** `PaymentMatchRunner.arrivalServerMs` ውስጡ ወደ `BankEventTime.arrivalServerMs` (pure) ተዛወረ። ደንቡ አልተቀየረም፤ matcher ያንኑ ይጠራል።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `lib/owner_screens/widgets/auto_time_gate_page.dart` | ሙሉ ገጹ + አንድ-ጊዜ መክፈቻ |
| `android/app/src/test/kotlin/com/example/paybirr/O104SkipTimeGuardTest.kt` | 12 JUnit (ፍርድ፣ ሰዓት፣ arrival፣ ክፍል C) |
| `test/o104_auto_time_gate_test.dart` | 16 Flutter ፈተና (ገጹ + 4ቱ የ[አቋርጥ] ውጤቶች) |
| `.kiro/work/STEP4-TASK_O104.md` | ይህ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/.../BankEventTime.kt` | `arrivalServerMs` · `offlineOffsetMs` · `localTimeVerdict` (pure) |
| `android/.../PaymentMatchRunner.kt` | ክፍል C፤ arrival ወደ pure function ተዛወረ |
| `android/.../NativePaymentDatabase.kt` | `phoneClockTrusted` · `skipPaymentForOwnerChecked` · `moveMatchStatus` |
| `android/.../MainActivity.kt` | `skipOwnerPayment` አዲሱን ዘዴ ይጠራል · `isPhoneClockTrusted` · `openDateSettings` |
| `lib/services/owner_local_ledger_service.dart` | `OwnerSkipOutcome` · `skipOutcomeOf` · `isPhoneClockTrusted` · `openDateSettings` |
| `lib/owner_screens/widgets/messages/message_card.dart` | 2 አዲስ መልዕክቶች |
| `lib/owner_screens/owner_main_screen.dart` | በከፈተና resume ላይ የሰዓት ፍተሻ |
| `.kiro/work/SIDE_TASKS.md` · `.kiro/PROGRESS.md` · `.kiro/GLOSSARY.md` | Status መስመር + `O146` · አንድ ረድፍ · አንድ ቃል |

### 🗑️ ተሰረዘ
የለም።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `android/.../NativePaymentDatabase.kt` (`skipPaymentForOwnerChecked`)
2. `android/.../BankEventTime.kt`
3. `android/.../PaymentMatchRunner.kt`
4. `android/.../MainActivity.kt`
5. `lib/owner_screens/widgets/auto_time_gate_page.dart`
6. `lib/owner_screens/widgets/messages/message_card.dart` · `lib/services/owner_local_ledger_service.dart` · `lib/owner_screens/owner_main_screen.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | `dart format -o none` (parse) · `git diff --check` · በንጹህ `6b5a09b` ላይ LF እና CRLF `git apply --check` · የኮድ ንባብ ራስን-መገምገም |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin **አልተቀናበረም** (ህግ 14)። JUnit እና Flutter ፈተናዎች፣ `flutter analyze` አልተሮጡም። የSQLite transaction በJUnit አልተሸፈነም (Robolectric የለም)። `OwnerMainScreen` ገጹን መጥራቱ በፈተና አልተሸፈነም (Firebase ይፈልጋል)። |
| 🧪 **ባለቤቱ የሚሞክረው** | §11 ይመልከቱ |

## 5. 💎 Premium ማረጋገጫ
- ምንም entitlement አልተነበበም፤ ቋሚ የፕላን ቁጥር የለም።
- `firestore.rules` አልተነካም።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ
- [x] አዲስ MethodChannel ዘዴዎች ሁሉ በtry/catch ውስጥ ናቸው፤ የtransaction ስህተት → log + `refused`።
- [x] ባዶ `catch` የለም።
- [x] Fail closed፦ ሰዓት ማንበብ ካልተሳካ ገጹ ይታያል · የ[አቋርጥ] ስህተት → ምንም አይቀየርም · የክፍል C ስህተት → እንደበፊቱ `ineligible`።
- [x] log ላይ ቁጥሮች/ሁኔታዎች ብቻ ይጻፋሉ (ስም፣ መጠን፣ id፣ SMS የለም)።
- [x] capture/listener/WorkManager/publisher አልተነኩም።
- [x] አዲስ query በ`LIMIT 1` ብቻ ነው።
- [ ] UI thread፦ የ[አቋርጥ] SQLite ስራ እንደ ዛሬው በMethodChannel ላይ ይሰራል (አንድ ረድፍ፣ ትንሽ)። አልተቀየረም።

## 6a. `offer/request/claim` ጥበቃዎች
- ተመሳሳይ ኮድ (§3q)፣ ONE_TAP (Q3)፣ overflow/quarantine፣ 10 ደቂቃ መስኮት፣ 1 claim እና የሱቅ/ሰራተኛ መለያየት **አልተነኩም**።
- [አቋርጥ] የሚነካው `offer_state IS NULL` ረድፍ ብቻ ነው። `suspect` ረድፍ በፍጹም አይታተምም (ነባሩ `getRowsToPublish`)።

## 6b. 360°

| ሁኔታ | አደጋ | መከላከያ | ፈተና |
|---|---|---|---|
| ዳታ OFF / 2G | [አቋርጥ] ኔትወርክ ይጠብቃል | ኔትወርክ አይጠበቅም (cached offset ወይም Automatic ሰዓት) | Dart፦ አንድ native ጥሪ · JUnit |
| Automatic በርቶ ግን ኢንተርኔት የለም | ሰዓቱ የተሳሳተ ሊሆን ይችላል | ስልኩ አንዴ ከተስተካከለ የራሱን ሰዓት ይይዛል (በቀን ጥቂት ሰከንዶች ብቻ ይለያል)። ሰዓቱ ከ2026 በፊት ከሆነ (ባትሪ ከአለቀ በኋላ ሲጀመር) አይታመንም፤ ገጹ ይታያል | JUnit `phoneClockTrustIsTheExistingRule` |
| reboot | ደረሰበት ሰዓት አይታወቅም | የmatcher ህግ ይሰራል፦ bank time ካለ ይፈረዳል፤ ከሌለ ምንም አይቀየርም (3ሀ) | JUnit · ቀሪ አደጋ `O146` |
| sign-out / lock | የሌላ ሰው ረድፍ ሊነካ ይችላል | `resolveOwnerScope` + `WHERE` ሱቅ/uid · lock/sign-out ሁሉንም ገጾች ያስወግዳል (`pushAndRemoveUntil`)፤ ገጹ ሲዘጋ `_open` ይጸዳል | ኮድ ንባብ |
| ሁለቴ ንክኪ / race ከmatcher ጋር | ሁለት ውሳኔ ሊጋጩ ይችላሉ | `_skipping` · exclusive transaction · ያነበበውን ሁኔታ ደግሞ ያረጋግጣል | ኮድ ንባብ |
| DB ተቆልፎ (worker ሲጽፍ) | [አቋርጥ] ሊሳካ አይችልም | ስህተት → `refused` → «ማቋረጥ አልተቻለም…» (ምንም አልተቀየረም፤ ደህና) | ኮድ ንባብ |
| ደካማ ስልክ | ፍጥነት ሊቀንስ ይችላል | አንድ `Settings` ንባብ ብቻ | ግምት |
| Android < 7 / የተመለሱ (recovered) ረድፎች | ደረሰበት ሰዓት = የተቀመጠው የስልክ ሰዓት | ልክ matcher እንደሚያደርገው። ስህተቱ ቢፈጠር ወደ «ግምገማ» ይሄዳል (ደህና አቅጣጫ፤ ክፍያው አይጠፋም) | JUnit `arrivalOnTheServerClock` |

---

## 7. ⚠️ ያልተሰራ / የቀረ
- **ገለልተኛ የሞዴል ግምገማ አልተደረገም፦** subagent በgateway ተከልክሏል (`forbidden_no_live_run`)። በምትኩ ራስን-መገምገም ተደረገ (§7a)። የአዛዡ AI ግምገማ ያስፈልጋል።
- Kotlin መቀናበር፣ ፈተናዎችን ማስኬድ እና የስልክ ሙከራ አልተደረጉም።
- `O104` ገና `[ ]` ሆኖ ይቆያል።

## 7a. ራስን-መገምገም (1 ዙር)

| ግኝት | ውሳኔ |
|---|---|
| በሙከራዎች መካከል `_open` ተቆልፎ ሊቀር ይችላል (navigator ሲጠፋ push አይጨርስም) | 🔧 ተስተካክሏል፦ `dispose` ላይ `_open = false` |
| `minHeight` አሉታዊ ሊሆን ይችላል (በትንሽ ስክሪን) | 🔧 ተስተካክሏል፦ `clamp` |
| ዝም ያለ መዝለል ይቀራል? | ✅ የለም፦ የድሮው ዘዴ ደዋይ የለውም (grep) |
| Race | ✅ በአንድ transaction ውስጥ ነው፤ ያነበበው ሁኔታ ደግሞ ይረጋገጣል |
| የDB መቆለፍ «ቀርቦ ሊሆን ይችላል» ይላል | ❌ አይቀየርም፦ ደህና ነው (ምንም አልተቀየረም)፤ በጣም አልፎ አልፎ ብቻ |
| ከ2026 በፊት የሆነ ሰዓት ከAutomatic ጋር → ገጹ «ያብሩ» ይላል | ❌ አይቀየርም፦ ኔትወርክ ሲመጣ «እንደገና ፈትሽ» ይሰራል፤ አዲስ ጽሑፍ አልተጨመረም (የባለቤቱ ቃል) |

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| ከreboot በኋላ ያልተፈረደ ረድፍ በbank time ብቻ ያለ ፍተሻ ይቀበላል | `BankEventTime.kt:50-52` → `O146` | 🟡 |

## 9. ➡️ ቀጣዩ ስራ
የአዛዡ AI ግምገማ → ባለቤቱ ዲፉን ይተገብራል → `flutter analyze` / `flutter test` / `./gradlew :app:testDebugUnitTest` → የስልክ ሙከራ (§11) → `O104` `[x]`።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| Automatic ሰዓት | ስልኩ ሰዓቱን ከኔትወርክ የሚወስድበት ቅንብር ነው። በእጅ የተሞላ ሰዓት የቆየ SMSን «አዲስ» ሊያስመስል ይችላል። | ሙሉ ገጹ |
| Transaction | «አንብብ → ወስን → ጻፍ» በአንድ ጊዜ ይሆናል፤ በመሃል ማንም ሊገባ አይችልም። ወይ ሁሉም ይሆናል፣ ወይ ምንም አይሆንም። | [አቋርጥ] ከmatcher ጋር አይጋጭም |
| Boot clock (elapsedRealtime) | ስልኩ ከበራ ጀምሮ የሚቆጥር ሰዓት ነው፤ ሰዓቱ ቢቀየርም አይነካም። | ሰዓቱ በእጅ በነበረበት ጊዜ የደረሰ SMS እውነተኛ ሰዓቱ ይሰላል |

- [x] አዲስ ቃል በ[`GLOSSARY.md`](../GLOSSARY.md) ላይ ተጨምሯል (Automatic ሰዓት)

## 11. 🧪 የባለቤቱ የስልክ ሙከራ
1. Settings → Date & time → «Automatic date & time» ያጥፉ → አፑን ይክፈቱ → ሙሉ ገጹ መታየቱን ይዩ → «ወደ ቅንብር ሂድ» ቅንብሩን ይከፍታል → Automatic ያብሩ → ወደ አፑ ሲመለሱ ገጹ በራሱ ይጠፋል። Back ገጹን አይዘጋውም።
2. ሰዓቱ በእጅ ሆኖ (Automatic ጠፍቶ) አፑ ተዘግቶ እያለ ትንሽ እውነተኛ ክፍያ (≥10 ብር) ይላኩ → Automatic ያብሩ → አፑን ይክፈቱ → ክፍያው መቀመጡን (አለመጥፋቱን) ይዩ።
3. Automatic በርቶ፦ ጥያቄ → ክፍያ → ሰራተኛ ማረጋገጫ እንደበፊቱ ይሰራል። አንድ ክፍያ በ«ጥያቄ በመፈተሽ ላይ…» እያለ [አቋርጥ] ሲነኩ «ተቋርጧል…» ይላል።
4. `flutter analyze` · `flutter test` · `cd android && ./gradlew :app:testDebugUnitTest` (`O104SkipTimeGuardTest` 12 ፈተና)።

---

**✔️ ከመዝጋት በፊት፦**
- [ ] `MASTER_GUIDE.md` §5 — አልተነካም (በትዕዛዙ፤ SIDE task ነው)
- [x] `PROGRESS.md` — አንድ ረድፍ ተጨምሯል
- [x] `GLOSSARY.md` — አንድ ቃል ተጨምሯል
- [x] `SIDE_TASKS.md` — `O104` `[x]` ተዘጋ + `O146` (አዲስ ረድፍ)

---

## 12. የ2026-11-28 ፖፕ አፕ ማስተካከያ እና መዝጊያ

- ባለቤቱ `O104`ን (`main` `2dfbde1`) ከሞከረ በኋላ በጠየቀው መሠረት፦
  - `AutoTimeGatePage` ከሙሉ ገጽ ወደ ቆንጆ ፖፕ አፕ (`Dialog`, `showDialog`, `barrierDismissible: false`, `PopScope(canPop: false)`) ተቀየረ።
  - «ክፍያዎችን ከበስተጀርባ መቀበል አይቆምም።» የሚለው ጽሁፍ ተነሳ።
  - ማብራሪያው «PayBirr ክፍያዎችን እንዲያረጋግጥ የስልክዎን ሰዓት ኔትወርክ አብርተው Automatic ያድርጉት።» ተደረገ።
  - `test/o104_auto_time_gate_test.dart` ለፖፕ አፑ ተዘመነ፤ `O104` በ`SIDE_TASKS.md` እና `PROGRESS.md` `[x]` ተዘጋ።
