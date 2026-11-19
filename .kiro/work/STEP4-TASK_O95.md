# [STEP 4 / SIDE O95 + O128] — BOA (አቢሲኒያ ባንክ) — Premium ባንክ፣ በሰርቨር የተጠበቀ

> Base: `main` `99d2692` · Branch: `o95-boa-premium-bank` · ቀን: 2026-11-20 · ባለቤቱ ዕቅዱን እና ውሳኔዎቹን ፈቅዷል (2026-11-20 «ጀምር አሁን»)

| | |
|---|---|
| **Step / Task** | Step 4 / SIDE `O95` (BOA ክፍል) + `O128` |
| **ቀን** | 2026-11-20 |
| **ሁኔታ** | ⚠️ ኮድ ተጽፏል — Kotlin አልተቀናበረም፣ emulator/ስልክ አልተሞከረም |
| **የሰራው** | Claude (Fable 5.2) · ግምገማ፦ ራሴ + GPT-6.1 Sol (ክፍል 11) |

**የባለቤቱ ውሳኔዎች (2026-11-20)፦** የSMS ላኪ ስም = `BOA` · ከፋዩ የሚያየው የደረሰኝ ቁጥር ከሱቁ ጋር አንድ ነው · (1ሀ) ነፃ ሱቅም ቢሆን ስልኩ BOA ክፍያን ይመዘግባል፣ ለሰራተኛ ማረጋገጥ ግን በPremium ብቻ · `O128` በዚሁ ስራ · Dashen ከኮድ ይውጣ · የኮድ ርዝመት ለአሁኑ **2** (3 ማድረግ ለኋላ ቀርቷል) · `flutter analyze` አይሮጥም · ግምገማ በGPT-6.1 Sol።

## 1. የተሰራው — በቀላል ቋንቋ

- **BOA SMS ይነበባል፦** «BOA» የሚል ርዕስ ያለው SMS notification አሁን እንደ CBE ይነበባል፦ መጠን፣ የከፋዩ ስም፣ የደረሰኝ ቁጥር (`Receipt:` ሊንኩ ውስጥ ያለው `FT…`)። SQLite ላይ ይጻፋል፣ ከሰራተኛው ጥያቄ ጋር ይገጥማል።
- **ሰራተኛው «አቢሲኒያ» መምረጥ ይችላል — በPremium ሱቅ ብቻ።**
- **ኮዱ፦** BOA SMS የከፋዩን ስልክ/አካውንት ስለማያሳይ፣ ሰራተኛው የሚጠይቀው **የደረሰኝ ቁጥሩን የመጨረሻ 2** ነው (ነባሩ ደንብ፤ አዲስ አልተሰራም)። መስኮቱ ለBOA «አቢሲኒያ፦ ደንበኛው ያገኘውን የደረሰኝ ቁጥር (FT…) የመጨረሻ 2 ቁጥሮች ያስገቡ።» ይላል። ከ300 ብር በታች፣ አንድ ሰራተኛ፣ አንድ ጥያቄ ከሆነ እንደበፊቱ በስም ብቻ።
- **Premium በሰርቨር ተጠብቋል፦** `firestore.rules` አሁን `boa`/`awash` ጥያቄንም ማጋራትንም የሚፈቅደው ሱቁ Premium ሲሆንና ጊዜው ሳያልፍ ብቻ ነው። የተቀየረ (mod) app ሊያልፈው አይችልም።
- **`O128` ተዘጋ (ኮድ)፦** ባለቤቱ የራሱን `premiumExpiresAt` / `premiumPlan` መቀየር፣ ማስቀመጥ ወይም ማጥፋት አይችልም።
- **Dashen ወጣ፦** ከrules፣ ከ`Entitlements.premiumBanks` እና ከ`PaymentMatcher.bankForProvider`።
- **`Link your Fayda` ቢወጣ ምንም አይቀየርም፦** ማንበቢያው ያንን መስመር፣ `Feedback`ን እና «For help»ን ጨርሶ አያይም።

## 2. ለምን አስፈለገ

BOA የPremium ባንክ ነው (ባለቤቱ 2026-11-03፦ Premium = Telebirr · CBE · Awash · BOA)። እስከዛሬ ማንበቢያ አልነበረውም። በተጨማሪ ሰርቨሩ የባንኩን ስም ብቻ ነበር የሚያየው (`'boa'` ከማንኛውም ሱቅ ይቀበል ነበር) — Premium የሚጠበቀው በapp ብቻ ነበር።

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
- `android/app/src/main/kotlin/com/example/paybirr/BoaSms.kt` — የBOA SMS ንባብ (pure JVM)
- `android/app/src/test/kotlin/com/example/paybirr/BoaSmsTest.kt` — 17 ፈተናዎች (2ቱ እውነተኛ ናሙናዎች + አደጋ ጉዳዮች)
- `.kiro/work/STEP4-TASK_O95.md` — ይህ ፋይል

### ✏️ ተቀየረ
- `NativePaymentParser.kt` — `parseBoa` (`:335`) · `parse` ቅርንጫፍ (`:116`) · `incomingCount` ለBOAም (`:267-283`)
- `PaybirrNotificationListenerService.kt` — ላኪ `"boa" to "boa"` (`:57`) · route label (`:787`)
- `PaymentMatcher.kt` — `bankForProvider`፦ `dashen` ወጣ (`:255`)
- `firestore.rules` — `shopIsPremiumNow` (`:800`) + `bankAllowedForShop` (`:810`) · ጥያቄ መፍጠር (`:878`) · offer መፍጠር (`:1115`) · `O128` (`:782`)
- `lib/models/payment_request.dart` — `capturableBanks` + `boa` (`:56`)
- `lib/models/entitlements.dart` — `premiumBanks`፦ `dashen` ወጣ (4 ባንክ፣ `:41`)
- `lib/employee_screens/employee_main_screen/offer_dialog.dart` — የBOA የኮድ መመሪያ ጽሁፍ (`:1486`)
- `lib/employee_screens/shared_transaction_service.dart` · `employee_home_tab.dart` · `employee_payment_card.dart` — BOA ክፍያ በታሪክ/ካርድ ላይ «Telebirr» ተብሎ እንዳይታይ
- `lib/services/owner_local_ledger_service.dart` — በባለቤቱ ዝርዝር «BOA» (በ`boa` ፈንታ)
- `test/task2_models_and_entitlements_test.dart` — የchip/የባንክ ዝርዝር ፈተናዎች
- `test/firestore_payment_requests/payment-requests-rules.test.cjs` (+4 ፈተና፣ 1 ተስተካከለ) · `offers-rules.test.cjs` (+2) · `test/firestore_entitlements/entitlements-rules.test.cjs` (+3, `O128`)
- `.kiro/bank_message_sample.md` (2 ናሙና + ላኪ ስም) · `SIDE_TASKS.md` · `PROGRESS.md` · `GLOSSARY.md`

### 🗑️ ተሰረዘ
- ፋይል የለም። ከዝርዝሮች የወጣ፦ `dashen` (ባለቤቱ ፈቅዷል)።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
`BoaSms.kt` · `BoaSmsTest.kt` · `NativePaymentParser.kt` · `firestore.rules` (ከላይ ያሉት መስመሮች) · 3ቱ `.cjs` ፈተናዎች · `PaymentMatcher.kt:251-300` (ኮድ ደንብ፣ አልተቀየረም)

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

- ✅ `git diff --check` · `node --check` (3ቱ rules ፈተና ፋይሎች) · `dart format -o none` (parse ብቻ፣ የተነኩ Dart ፋይሎች)
- ✅ የ`BoaSms` regex አመክንዮ በ23 ጉዳዮች በተለየ ስክሪፕት (ከrepo ውጭ፣ ተመሳሳይ patterns) ተፈትሿል፦ ሁሉም እንደተጠበቀው። ⚠️ ይህ Kotlin አይደለም።
- 📋 **Kotlin አልተቀናበረም** (`kotlinc`/Gradle አይሮጡም)፤ `BoaSmsTest` (17) አልተሮጠም
- 📋 Firestore emulator አልተሮጠም (rules ፈተናዎች 9 አዲስ/የተስተካከሉ)
- 📋 `flutter analyze` / `flutter test` አልተሮጡም (ባለቤቱ፦ «analyze አታካሂድ»)
- 📋 ስልክ ላይ አልተሞከረም

## 5. 💎 Premium ማረጋገጫ

- ቋሚ የፕላን ቁጥር (20/50/7/14/1/2) አልተጻፈም። የባንክ ዝርዝሮች፦ app → `Entitlements.freeBanks/premiumBanks`፤ rules → `bankAllowedForShop` (ያው ዝርዝር)።
- **3 ግድግዳ፦** (1) app፦ የ«አቢሲኒያ» chip = የሱቁ `allowedBanks` ∩ `capturableBanks` (ነፃ ሱቅ አያየውም)። (2) **ሰርቨር፦** ሰራተኛው `boa` ጥያቄ ሲፈጥር (`firestore.rules:878`)። (3) **ሰርቨር፦** የባለቤቱ ስልክ `boa` ክፍያ ሲያጋራ (`:1115`)። 2 እና 3 ከapp ውጭ ስለሆኑ mod አያልፋቸውም።
- Premium ጊዜው ካለፈ → ቀጣዩ `boa` ጥያቄ ይከለከላል (እንደ ነፃ)፤ `O128` ስለተዘጋ ባለቤቱ ቀኑን ራሱ ማራዘም አይችልም።
- ነፃ ባንኮች (Telebirr፣ CBE) ላይ ተጨማሪ የrules ንባብ የለም (`||` አጭር መንገድ)፤ ለPremium ባንክ የሱቁ ሰነድ በዚያው ግምገማ ውስጥ ቀድሞም ይነበባል (`isActiveEmployee` / `offerDailyLimit`)።
- ⚠️ (1ሀ፣ የባለቤቱ ውሳኔ) ነፃ ሱቅ ላይ ስልኩ BOA ክፍያን በራሱ ዝርዝር ይመዘግባል («ጥያቄ የሌለው»)፤ ለሰራተኛ አይጋራም።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- `parseBoa` በ`NativePaymentParser.parse` try/catch ውስጥ ነው (→ `PARSE_FAILED`)፤ `incomingCount` የራሱ try/catch + log አለው (→ fail closed)። ባዶ catch የለም።
- **ገንዘብ፦** መጠኑ በ`MoneyText.toMinor` (integer minor units፣ `Double` የለም)። 3 አስርዮሽ ወይም ከጣሪያ በላይ → መጠን የለም → ክፍያ አይደለም።
- **አይደገም (Rule 7)፦** መለያው የደረሰኝ ቁጥሩ ነው። የተቆረጠ ሊንክ በፍጹም አጭር ቁጥር ሆኖ አይወሰድም (`BoaSms.receiptId`)፤ የ`Feedback` ሊንክ ቁጥር (`CFT…`) አይወሰድም።
- **አይጠፋ (Rule 6)፦** ደረሰኝ ሊንክ የሌለው የBOA ገቢ ጽሁፍ እንደ CBE «ያልታወቀ» ረድፍ ሆኖ በስልኩ ይቀመጣል (ገቢ አይቆጠርም)።
- **ሰዓት፦** BOA ሰዓት አይጽፍም → የCBE መንገድ (`BankEventTime.bankPrintsTime("boa") == false` → `noBankTimeArrival`)፦ የSMS app ሰዓት፣ ካልታመነ → ግምገማ፣ matching አይገባም። አልተቀየረም።
- **የግል መረጃ፦** አዲስ log መስመሮች ይዘት/ስም/ቁጥር የላቸውም (`PARSE_BOA_PARSED balancePresent=…`)። ጥሬ SMS ከስልኩ አይወጣም።
- **rules አልላሉም፦** ሁለቱ የባንክ ዝርዝሮች ጠበቡ (Dashen ወጣ፣ Premium ባንኮች በፕላን ታሰሩ)፤ `O128` አንድ ቀዳዳ ዘጋ።
- ⚠️ የውሸት ላኪ (`O41`)፦ ስሙ «BOA» ተብሎ የተቀመጠ contact ሐሰተኛ መልዕክት ሊያሳልፍ ይችላል — ለ«127» እና «CBE» ያለው ያው አደጋ (አልተቀየረም፣ አልጨመረም)።
- ⚠️ Remote Config regex (`regex_boa_*`) እንደ Telebirr/CBE ያልተፈረመ ነው (የTask 9 ነባር TODO)።

**360° (ሁኔታ → አደጋ → መከላከያ → ማረጋገጫ)፦**

| ሁኔታ | አደጋ | መከላከያ | ማረጋገጫ |
|---|---|---|---|
| mod APK፣ ነፃ ሱቅ፣ `bank:'boa'` | Premium በነፃ | rules `bankAllowedForShop` በጥያቄም በofferም | rules ፈተና `O95: a free shop is refused…` (2) |
| Premium ጊዜው አልፏል | BOA መቀጠል | `exp > request.time` | `O95: expired or malformed Premium…` |
| ባለቤቱ የማብቂያ ቀኑን ራሱ መቀየር | Premium ማራዘም | `O128` የተከለከሉ መስኮች | `O128:` (3 ፈተና) |
| ባንኩ `Fayda`/`Feedback`/help መስመር ቢያወጣ | app መቆም | እነዚያ መስመሮች አይነበቡም | `withoutTheFaydaLine…` · `…ReceiptIsTheLastThing` |
| notification ጽሁፉ ቢቆረጥ | አጭር ቁጥር → 2 ጊዜ መቁጠር · የተቆረጠ ስም | `receiptId` ሙሉ ሊንክ ብቻ · የተቆረጠ ስም = ስም የለም | `aCutReceiptLinkIsNotAReference` · `aPreviewCutInsideTheName…` |
| ወጪ (debit) / OTP SMS | እንደ ገቢ መቁጠር | «was credited with» ግዴታ | `aDebitOrAnotherBoaTextIsNeverIncome` |
| 2 SMS በአንድ notification | የተሳሳተ ሰዓት | `incomingCount` (እንደ CBE) | `twoCreditSmsInOneTextAreCountedAsTwo` |
| ዳታ OFF / 2G | ጥያቄ/offer አለመድረስ | ነባር መንገድ (ያልተለወጠ)፦ ክፍያው በSQLite ይቀራል፣ ይደገማል | የስልክ ደረጃ 9 |
| ሁለት BOA ክፍያ ተመሳሳይ መጠን + ተመሳሳይ መጨረሻ 2 | የተሳሳተ ሰው መውሰድ | ነባር §3q፦ እኩል ኮድ → የባለቤት ግምገማ (`equalCodeNeedsReview`) | ነባር `OfferPlannerTest` |
| የድሮ APK / ያልተሰራጩ rules | ግማሽ ለውጥ | የድሮ APK BOAን አያነብም/አያሳይም፤ rules ቀድመው ይሰራጫሉ | ቅደም ተከተል (ክፍል 9) |

**offer/request/claim ጥበቃዎች (አልተነኩም፣ ለBOAም ይሰራሉ)፦** ተመሳሳይ ኮድ (§3q) · ONE_TAP ብቸኝነት (Q3) · quarantine/overflow · የ10 ደቂቃ መስኮት · 1 claim ብቻ · የሱቅ/ሰራተኛ መለያየት · የስም ፖሊሲ · የቀን ቆጣሪ። BOA የጨመረው አንድ `bank` እሴት እና አንድ የSMS ማንበቢያ ብቻ ነው፤ `PaymentMatcher`፣ `OfferPlanner`፣ `OfferPublisher`፣ claim rules አልተቀየሩም (ከ`dashen` መውጣት በቀር)።

## 7. ⚠️ ያልተሰራ / የቀረ

- **Awash** — ናሙና SMS እና የላኪ ስም የለም። ሲመጣ፦ አንድ `AwashSms.kt` + አንድ የላኪ መስመር + `capturableBanks`፤ የrules በሩ (`bankAllowedForShop`) ቀድሞ አለ። `O95` ለዚህ ክፍት ይቆያል።
- **የኮድ ርዝመት 3/4** — ባለቤቱ ለኋላ አቆይቶታል (matching + rules + መስኮቱን ይነካል)።
- **ነፃ ሱቅ ላይ BOA ጨርሶ አለማንበብ (1ለ)** — አልተመረጠም።
- Dashen ስም በአሮጌ የማሳያ ዝርዝሮች ውስጥ አለ (ተግባር የለውም)፦ `payment_input_section.dart:41` · `transaction_model.dart` (enum `Bank.dashen`) · `employee_history_page.dart:226` · `employee_settings_page.dart:38` · `add_employee_page.dart:11` · `bank_filter_service.dart:53` · `premium_models.dart:110`። አልተነኩም (ህግ 3)።

## 8. 🐛 የተገኘ ግን ያልተነካ

- ንግድ (business) ሰነድ **ሲፈጠር** `premiumExpiresAt`/`premiumPlan` ማስቀመጥ አልተከለከለም (`firestore.rules` create)። ቀዳዳ አይደለም (`subscriptionTier` ሲፈጠር ተከልክሏል → ሁሌም free)፤ ለንጽህና ብቻ።
- (1ሀ ውጤት) ነፃ ሱቅ BOA SMS ሲደርሰው matcher-ው እንደማንኛውም ክፍያ አንድ ጊዜ ጥያቄዎችን ይፈልጋል (ጥቂት Firestore ንባብ፣ ውጤት «ጥያቄ የለም»)።

## 9. ➡️ ቀጣዩ ስራ — 🧪 የባለቤቱ ፈተና

**ቅደም ተከተል፦** rules ፈተና → Kotlin ፈተና → rules ማሰራጨት → የባለቤት APK → የሰራተኛ APK።

1. **rules ፈተና (emulator)፦** `test/firestore_payment_requests` እና `test/firestore_entitlements` ውስጥ `npm test` → ስማቸው `O95:` (6) እና `O128:` (3) የሚጀምሩ ሁሉም ✔፤ የቀድሞ ውድቀቶች ዝርዝር ከ`main` ጋር አንድ አይነት።
2. **Kotlin ፈተና፦** `BoaSmsTest` (17) ✔ + ነባሮቹ (`CbeSmsTest`፣ `PaymentMatcherTest`…) እንደበፊቱ።
3. `flutter analyze` → 0 error · `flutter test test/task2_models_and_entitlements_test.dart` ✔።
4. `firebase deploy --only firestore:rules` (**ከAPK በፊት**)።
5. **Premium የሙከራ ሱቅ** (console ላይ `subscriptionTier` = `premium`፣ `premiumExpiresAt` = ወደፊት ቀን)፦ የሰራተኛው «አቢሲኒያ» chip **ይታያል**።
6. 10 ብር በBOA ይላኩ (አንድ ሰራተኛ፣ አንድ ጥያቄ፣ ከ300 በታች) → ሰራተኛው ላይ የከፋዩ ስም ይታያል → ✅ → ተረጋግጧል።
7. 300 ብር ወይም ከዚያ በላይ (ወይም 2 ተመሳሳይ ጥያቄ) → መስኮቱ «አቢሲኒያ፦ … የደረሰኝ ቁጥር (FT…) የመጨረሻ 2 ቁጥሮች» ይላል → ትክክለኛ 2 → ተረጋግጧል፤ የተሳሳተ 2 → አይቀበልም።
8. በባለቤቱ ዝርዝር ክፍያው «BOA» ተብሎ ይታያል፣ መጠኑ በሳንቲም ትክክል (ለምሳሌ 10.50)። በሰራተኛው ታሪክ «BOA» (Telebirr አይደለም)።
9. ዳታ አጥፍተው BOA ይቀበሉ → ዳታ ሲበራ ክፍያው ይታያል/ይገጥማል (እንደ CBE)።
10. ከBOA ገንዘብ **ይላኩ** (ወጪ) → እንደ ገቢ **አይቆጠርም**።
11. **ነፃ የሙከራ ሱቅ** (ወይም `premiumExpiresAt` ያለፈ ቀን)፦ የ«አቢሲኒያ» chip **አይታይም**፤ BOA SMS ሲደርስ በባለቤቱ ዝርዝር «BOA … ጥያቄ የሌለው» ሆኖ ይታያል።
12. Telebirr እና CBE እንደበፊቱ ይሰራሉ (regression)።
13. log፦ `CAPTURE_PROVIDER_ROUTE route=BOA` · `PARSE_BOA_PARSED` · `CAPTURE_NO_BANK_TIME trust=MESSAGE_TIME|NOTIFICATION_WHEN`።

## 10. 📚 ትምህርት (ለባለቤቱ)

- **የሰርቨር በር (server-side gate)፦** app ውስጥ ያለ መቆለፊያ በተቀየረ APK ይከፈታል፤ ሰርቨር (rules) ላይ ያለው አይከፈትም። ለዚህ ነው «BOA በPremium ብቻ» የሚለው rules ላይ የተጻፈው።
- **አንድ ባንክ = አንድ ትንሽ ፋይል፦** BOA የገባው `BoaSms.kt` + አንድ የላኪ መስመር በመጨመር ነው፤ ማዛመዱ አልተነካም። Awashም እንዲሁ ይሆናል።
- **የሚያስፈልገውን ብቻ ማንበብ፦** ማንበቢያው «was credited with … by …» እና `Receipt:` ሊንኩን ብቻ ያያል፤ ስለዚህ ባንኩ `Link your Fayda`ን ቢያወጣ ምንም አይሰበርም።

## 11. ግምገማ
