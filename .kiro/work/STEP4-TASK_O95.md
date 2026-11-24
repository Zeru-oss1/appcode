# [STEP 4 / SIDE O95 + O128] — BOA (አቢሲኒያ ባንክ) — Premium ባንክ፣ በሰርቨር የተጠበቀ

> Base: `main` `99d2692` · Branch: `o95-boa-premium-bank` · ቀን: 2026-11-20 · ባለቤቱ ዕቅዱን እና ውሳኔዎቹን ፈቅዷል (2026-11-20 «ጀምር አሁን»)

| | |
|---|---|
| **Step / Task** | Step 4 / SIDE `O95` (BOA ክፍል) + `O128` |
| **ቀን** | 2026-11-20 |
| **ሁኔታ** | ☑ በባለቤቱ ትዕዛዝ ተዘግቷል 2026-11-21 (PR #16 ወደ `main`) — ⚠️ ሙሉ ፈተና ገና ይቀራል፣ በተለይ አዋሽ (ክፍል 14) |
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
- `android/app/src/test/kotlin/com/example/paybirr/BoaSmsTest.kt` — 20 ፈተናዎች (2ቱ እውነተኛ ናሙናዎች + አደጋ ጉዳዮች)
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
- `lib/services/owner_local_ledger_service.dart` — በባለቤቱ ዝርዝር «Abyssinia» (በ`boa` ፈንታ፤ የባለቤቱ የባንክ ማጣሪያ የሚጠቀመው ያው ቁልፍ)
- `test/task2_models_and_entitlements_test.dart` — የchip/የባንክ ዝርዝር ፈተናዎች
- `test/firestore_payment_requests/payment-requests-rules.test.cjs` (+6 ፈተና፣ 1 ተስተካከለ) · `offers-rules.test.cjs` (+3) · `test/firestore_entitlements/entitlements-rules.test.cjs` (+3, `O128`)
- `.kiro/bank_message_sample.md` (2 ናሙና + ላኪ ስም) · `SIDE_TASKS.md` · `PROGRESS.md` · `GLOSSARY.md`

### 🗑️ ተሰረዘ
- ፋይል የለም። ከዝርዝሮች የወጣ፦ `dashen` (ባለቤቱ ፈቅዷል)።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
`BoaSms.kt` · `BoaSmsTest.kt` · `NativePaymentParser.kt` · `firestore.rules` (ከላይ ያሉት መስመሮች) · 3ቱ `.cjs` ፈተናዎች · `PaymentMatcher.kt:251-300` (ኮድ ደንብ፣ አልተቀየረም)

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

- ✅ `git diff --check` · `node --check` (3ቱ rules ፈተና ፋይሎች) · `dart format -o none` (parse ብቻ፣ የተነኩ Dart ፋይሎች)
- ✅ የ`BoaSms` regex አመክንዮ (ከግምገማው እርማቶች በኋላ) በ37 ጉዳዮች በተለየ ስክሪፕት (ከrepo ውጭ፣ ተመሳሳይ patterns) ተፈትሿል፦ ሁሉም እንደተጠበቀው። ⚠️ ይህ Kotlin አይደለም።
- 📋 **Kotlin አልተቀናበረም** (`kotlinc`/Gradle አይሮጡም)፤ `BoaSmsTest` (20) አልተሮጠም
- 📋 Firestore emulator አልተሮጠም (rules ፈተናዎች፦ `O95:` 9 + `O128:` 3 አዲስ፣ 1 የተስተካከለ)
- 📋 `flutter analyze` / `flutter test` አልተሮጡም (ባለቤቱ፦ «analyze አታካሂድ»)
- 📋 ስልክ ላይ አልተሞከረም

## 5. 💎 Premium ማረጋገጫ

- ቋሚ የፕላን ቁጥር (20/50/7/14/1/2) አልተጻፈም። የባንክ ዝርዝሮች፦ app → `Entitlements.freeBanks/premiumBanks`፤ rules → `bankAllowedForShop` (ያው ዝርዝር)።
- **3 ግድግዳ፦** (1) app፦ የ«አቢሲኒያ» chip = የሱቁ `allowedBanks` ∩ `capturableBanks` (ነፃ ሱቅ አያየውም)። (2) **ሰርቨር፦** ሰራተኛው `boa` ጥያቄ ሲፈጥር (`firestore.rules:878`)። (3) **ሰርቨር፦** የባለቤቱ ስልክ `boa` ክፍያ ሲያጋራ (`:1115`)። 2 እና 3 ከapp ውጭ ስለሆኑ mod አያልፋቸውም።
- **Premium ማለት app ራሱ የሚያሳየው ነው፦** tier `premium` + `premiumExpiresAt` መስኩ **አለ** (`null` = ማብቂያ የለውም፣ ወይም ወደፊት ያለ ሰዓት)። መስኩ ከሌለ ወይም ከተበላሸ = ነፃ (እንደ `EntitlementsService`)።
- Premium ጊዜው ካለፈ → ቀጣዩ `boa` ጥያቄ ይከለከላል (እንደ ነፃ)፤ `O128` ስለተዘጋ ባለቤቱ ቀኑን ራሱ ማራዘም አይችልም።
- ነፃ ባንኮች (Telebirr፣ CBE) ላይ ተጨማሪ የrules ንባብ የለም (`||` አጭር መንገድ)፤ ለPremium ባንክ የሱቁ ሰነድ በዚያው ግምገማ ውስጥ ቀድሞም ይነበባል (`isActiveEmployee` / `offerDailyLimit`)።
- ⚠️ (1ሀ፣ የባለቤቱ ውሳኔ) ነፃ ሱቅ ላይ ስልኩ BOA ክፍያን በራሱ ዝርዝር ይመዘግባል («ጥያቄ የሌለው»)፤ ለሰራተኛ አይጋራም።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- `parseBoa` በ`NativePaymentParser.parse` try/catch ውስጥ ነው (→ `PARSE_FAILED`)፤ `incomingCount` የራሱ try/catch + log አለው (→ fail closed)። ባዶ catch የለም።
- **ገንዘብ፦** መጠኑ በ`MoneyText.toMinor` (integer minor units፣ `Double` የለም)። 3 አስርዮሽ ወይም ከጣሪያ በላይ → መጠን የለም → ክፍያ አይደለም።
- **አይደገም (Rule 7)፦** መለያው የደረሰኝ ቁጥሩ ነው። የሚወሰደው የእውነተኛ ናሙናዎቹ **ሙሉ ቅርጽ** ብቻ ነው (`FT` + 5 አሃዝ + 5 ፊደል/አሃዝ + 5 አሃዝ)፤ የተቆረጠ ወይም የተሰበረ ሊንክ አጭር ቁጥር ሆኖ አይወሰድም፤ አንድ ክፍያ የቀጣዩን ክፍያ ደረሰኝ አይወስድም (`BoaSms.read`)፤ የ`Feedback` ሊንክ ቁጥር (`CFT…`) አይወሰድም።
- **አይጠፋ (Rule 6)፦** ደረሰኝ ሊንክ የሌለው የBOA ገቢ ጽሁፍ እንደ CBE «ያልታወቀ» ረድፍ ሆኖ በስልኩ ይቀመጣል (ገቢ አይቆጠርም)።
- **ሰዓት፦** BOA ሰዓት አይጽፍም → የCBE መንገድ (`BankEventTime.bankPrintsTime("boa") == false` → `noBankTimeArrival`)፦ የSMS app ሰዓት፣ ካልታመነ → ግምገማ፣ matching አይገባም። አልተቀየረም።
- **የግል መረጃ፦** አዲስ log መስመሮች ይዘት/ስም/ቁጥር የላቸውም (`PARSE_BOA_PARSED balancePresent=…`)። ጥሬ SMS ከስልኩ አይወጣም።
- **rules አልላሉም፦** ሁለቱ የባንክ ዝርዝሮች ጠበቡ (Dashen ወጣ፣ Premium ባንኮች በፕላን ታሰሩ)፤ `O128` አንድ ቀዳዳ ዘጋ።
- ⚠️ የውሸት ላኪ (`O41`)፦ ስሙ «BOA» ተብሎ የተቀመጠ contact ሐሰተኛ መልዕክት ሊያሳልፍ ይችላል — ለ«127» እና «CBE» ያለው ያው አደጋ (አልተቀየረም፣ አልጨመረም)።
- ⚠️ Remote Config regex (`regex_boa_*`) እንደ Telebirr/CBE ያልተፈረመ ነው (የTask 9 ነባር TODO)።

**360° (ሁኔታ → አደጋ → መከላከያ → ማረጋገጫ)፦**

| ሁኔታ | አደጋ | መከላከያ | ማረጋገጫ |
|---|---|---|---|
| mod APK፣ ነፃ ሱቅ፣ `bank:'boa'` | Premium በነፃ | rules `bankAllowedForShop` በጥያቄም በofferም | rules ፈተና `O95: a free shop is refused…` · `O95: a free shop cannot share…` · `O95: the bank of a request can never be changed…` |
| Premium ጊዜው አልፏል | BOA መቀጠል | `exp > request.time` | `O95: expired or malformed Premium…` |
| ባለቤቱ የማብቂያ ቀኑን ራሱ መቀየር | Premium ማራዘም | `O128` የተከለከሉ መስኮች | `O128:` (3 ፈተና) |
| ባንኩ `Fayda`/`Feedback`/help መስመር ቢያወጣ | app መቆም | እነዚያ መስመሮች አይነበቡም | `withoutTheFaydaLine…` · `…ReceiptIsTheLastThing` |
| notification ጽሁፉ ቢቆረጥ | አጭር ቁጥር → 2 ጊዜ መቁጠር · የተቆረጠ ስም | `receiptId` ሙሉ ሊንክ ብቻ · የተቆረጠ ስም = ስም የለም | `aCutOrWrappedReceiptLinkIsNotAReference` · `aCreditNeverTakesTheNextPaymentsReceipt` · `aPreviewCutInsideTheName…` |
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
- **`O132` (ሁሉም ባንኮች፣ ከBOA በፊትም የነበረ)፦** አንድ notification ሁለት SMS በአንድ ረጅም ጽሁፍ (BigText) አጣምሮ ካሳየ፣ የሚነበበው የመጀመሪያው ክፍያ ብቻ ነው (`extractSegments` አጫጭሮቹን «ቅጂ» ብሎ ይጥላል፣ እያንዳንዱ ማንበቢያ የመጀመሪያውን ገቢ ብቻ ይወስዳል)። ተመዝግቧል፣ አልተነካም።
- **`O133` (ከBOA በፊትም የነበረ)፦** tier `premium` ሆኖ `premiumExpiresAt` መስክ ከሌለ፣ app ሱቁን ነፃ ያሳያል (20/1)፣ ሰርቨሩ ግን በ`offerDailyLimit`/`maxEmployeesOf` Premium ይቆጥረዋል (50/2)። ተመዝግቧል፣ አልተነካም (የBOA በር ከapp ጋር እንዲስማማ ተደርጓል)።
- (1ሀ ውጤት) ነፃ ሱቅ BOA SMS ሲደርሰው matcher-ው እንደማንኛውም ክፍያ አንድ ጊዜ ጥያቄዎችን ይፈልጋል (ጥቂት Firestore ንባብ፣ ውጤት «ጥያቄ የለም»)።

## 9. ➡️ ቀጣዩ ስራ — 🧪 የባለቤቱ ፈተና

**ቅደም ተከተል፦** rules ፈተና → Kotlin ፈተና → rules ማሰራጨት → የባለቤት APK → የሰራተኛ APK።

1. **rules ፈተና (emulator)፦** `test/firestore_payment_requests` እና `test/firestore_entitlements` ውስጥ `npm test` → ስማቸው `O95:` (9) እና `O128:` (3) የሚጀምሩ ሁሉም ✔፤ የቀድሞ ውድቀቶች ዝርዝር ከ`main` ጋር አንድ አይነት።
2. **Kotlin ፈተና፦** `BoaSmsTest` (20) ✔ + ነባሮቹ (`CbeSmsTest`፣ `PaymentMatcherTest`…) እንደበፊቱ።
3. `flutter analyze` → 0 error · `flutter test test/task2_models_and_entitlements_test.dart` ✔።
4. `firebase deploy --only firestore:rules` (**ከAPK በፊት**)።
5. **Premium የሙከራ ሱቅ** (console ላይ `subscriptionTier` = `premium`፣ `premiumExpiresAt` = ወደፊት ቀን — ⚠️ መስኩ **መኖር አለበት**፤ ከሌለ ሱቁ ነፃ ነው)፦ የሰራተኛው «አቢሲኒያ» chip **ይታያል**።
6. 10 ብር በBOA ይላኩ (አንድ ሰራተኛ፣ አንድ ጥያቄ፣ ከ300 በታች) → ሰራተኛው ላይ የከፋዩ ስም ይታያል → ✅ → ተረጋግጧል።
7. 300 ብር ወይም ከዚያ በላይ (ወይም 2 ተመሳሳይ ጥያቄ) → መስኮቱ «አቢሲኒያ፦ … የደረሰኝ ቁጥር (FT…) የመጨረሻ 2 ቁጥሮች» ይላል → ትክክለኛ 2 → ተረጋግጧል፤ የተሳሳተ 2 → አይቀበልም።
8. በባለቤቱ ዝርዝር ክፍያው «Abyssinia» ተብሎ ይታያል፣ መጠኑ በሳንቲም ትክክል (ለምሳሌ 10.50)። በሰራተኛው ታሪክ «BOA» (Telebirr አይደለም)።
9. ዳታ አጥፍተው BOA ይቀበሉ → ዳታ ሲበራ ክፍያው ይታያል/ይገጥማል (እንደ CBE)።
10. ከBOA ገንዘብ **ይላኩ** (ወጪ) → እንደ ገቢ **አይቆጠርም**።
11. **ነፃ የሙከራ ሱቅ** (ወይም `premiumExpiresAt` ያለፈ ቀን)፦ የ«አቢሲኒያ» chip **አይታይም**፤ BOA SMS ሲደርስ በባለቤቱ ዝርዝር «Abyssinia … ጥያቄ የሌለው» ሆኖ ይታያል።
12. Telebirr እና CBE እንደበፊቱ ይሰራሉ (regression)።
13. log፦ `CAPTURE_PROVIDER_ROUTE route=BOA` · `PARSE_BOA_PARSED` · `CAPTURE_NO_BANK_TIME trust=MESSAGE_TIME|NOTIFICATION_WHEN`።

## 10. 📚 ትምህርት (ለባለቤቱ)

- **የሰርቨር በር (server-side gate)፦** app ውስጥ ያለ መቆለፊያ በተቀየረ APK ይከፈታል፤ ሰርቨር (rules) ላይ ያለው አይከፈትም። ለዚህ ነው «BOA በPremium ብቻ» የሚለው rules ላይ የተጻፈው።
- **አንድ ባንክ = አንድ ትንሽ ፋይል፦** BOA የገባው `BoaSms.kt` + አንድ የላኪ መስመር በመጨመር ነው፤ ማዛመዱ አልተነካም። Awashም እንዲሁ ይሆናል።
- **የሚያስፈልገውን ብቻ ማንበብ፦** ማንበቢያው «was credited with … by …» እና `Receipt:` ሊንኩን ብቻ ያያል፤ ስለዚህ ባንኩ `Link your Fayda`ን ቢያወጣ ምንም አይሰበርም።

## 11. ግምገማ (2026-11-20)

**የራሴ ምርመራ፦** ከማንበቢያው እስከ claim ያለውን መንገድ በኮዱ ተከታትያለሁ (`PaybirrNotificationListenerService.kt:435-530` → `BankEventTime` → `NativePaymentDatabase` → `PaymentMatcher.verificationCode` → `OfferPublisher.kt:189`, `:481-493` → rules)፦ ለBOA የተለየ ግምት የለም። offer/request ከተፈጠረ በኋላ `bank` ሊቀየር አይችልም (rules `hasOnly` ዝርዝሮች)።

**GPT-6.1 Sol (session `session_CyPhfyolvesZwdy4mrIuIVJE4TGNYGP4ML16HAZa`፣ $0.61፣ ማንበብ ብቻ፣ commit `c00710f`)፦ ውሳኔው «DO NOT MERGE»፤ 6 ግኝቶች።**

| # | ግኝት | የኔ ውሳኔ (ከኮዱ ጋር አመሳክሬ) |
|---|---|---|
| 1 HIGH | ስሙ «BOA» የሆነ contact የውሸት ክፍያ ያሳልፋል | ⏳ ትክክል ነው፣ ግን ይህ ነባሩ `O41` ነው (ለ«127»/«CBE» ያው)፤ ባለቤቱ ያውቀዋል፤ የራሱ ስራ ነው |
| 2 HIGH | (ሀ) 2 SMS በአንድ ጽሁፍ → የመጀመሪያው ብቻ · (ለ) ደረሰኝ የሌለው ክፍያ የቀጣዩን ደረሰኝ ይወስዳል | (ለ) ✅ ተስተካከለ፦ ደረሰኙ የሚፈለገው በዚያው ክፍያ ክፍል ውስጥ ብቻ (`BoaSms.read`) + ፈተና። (ሀ) ⏳ የሁሉም ባንኮች የቆየ ባህሪ → `O132` |
| 3 HIGH | ከደረሰኝ ቁጥሩ በኋላ ክፍተት መኖሩ «ሙሉ ነው» አያሰኝም (የተሰበረ ሊንክ → አጭር ቁጥር → 2 ጊዜ መቁጠር) | ✅ ተስተካከለ፦ ሙሉ ቅርጽ ብቻ (`BoaSms.RECEIPT`) + ፈተናዎች። ልዋጭ፦ BOA ቅርጹን ቢቀይር ክፍያዎቹ «ያልታወቀ» ሆነው ይቀመጣሉ (አይጠፉም፣ አይገመቱም) |
| 4 MEDIUM | «Available Balance» ቢወጣና ጽሁፉ በአንድ መስመር ቢሆን የከፋዩ ስም ቀጣይ ዓረፍተ ነገሮችን ይውጣል | ✅ ተስተካከለ፦ ስሙ በመጀመሪያው «ነጥብ + ክፍተት» ያልቃል። ልዋጭ፦ «A. Kebede» አይነት ስም አይነበብም (አይገመትም) |
| 5 MEDIUM | የባለቤቱ ዝርዝር «BOA»፣ ማጣሪያው «Abyssinia» → ማጣሪያው BOAን ይደብቃል | ✅ ተስተካከለ፦ «Abyssinia» |
| 6 MEDIUM | `premiumExpiresAt` መስክ ከሌለ፦ rules Premium፣ app ነፃ | ✅ ለBOA በር ተስተካከለ (መስኩ መኖር አለበት) + ፈተናዎች። ለቀን ገደብ/ሰራተኛ ቁጥር ያለው የቆየ ልዩነት → `O133` |

**በግምገማው ትክክል የተባሉ፦** የKotlin compile ስህተት በንባብ አልተገኘም (አልተቀናበረም) · 2ቱ ናሙናዎች · ወጪ/Feedback አይቆጠሩም · no-bank-time መንገድ · REFERENCE ኮድ · የrules በሮች (batch ጨምሮ) · `O128` · Telebirr/CBE አልተነኩም · የrules ፈተና slot/counter ቅደም ተከተሎች። **የጎደሉ ያላቸው ፈተናዎች፦** bank መቀየር ✅ ተጨመረ · missing/null/malformed ማብቂያ ለoffer ✅ ተጨመረ · setup/accept መንገድ Premium መንካት እና BOA reference-code claim ❌ አልተጨመሩም (ነባር ህጎች `hasOnly` ናቸው፤ ነባር claim ፈተናዎች ኮዱን ይሸፍናሉ)።

**ከእርማቶቹ በኋላ ሁለተኛ ዙር ግምገማ አልተደረገም** (ህጉ፦ 1 ዙር)።

## 12. የሰራተኛው የባንክ መስመር (ባለቤቱ 2026-11-20 «ጀምር»)

**የባለቤቱ ቃል (አጭር)፦** «የተቆለፉ ባንኮች» የሚል ርዕስ የለም፤ እንደሌሎቹ ምርጫዎች ይቀመጡ፣ ልዩነቱ ቁልፍ ብቻ ነው · በአንድ መስመር (ወደ ታች አይውረዱ) · አማርኛው «ንግድ ባንክ (CBE)» እንዲበቃ ሁሉም በእኩል መጠን · ቁልፉ ቢጫ ሳይሆን ግራጫ · አዋሽ በUI ይታይ፤ Premium ሲሆን ይከፈት ግን ሲነካ ምንም አይኑር (አዋሽ ማንበብ በኋላ)።

| | በፊት | አሁን |
|---|---|---|
| ነፃ ሱቅ | ቴሌብር · CBE | ቴሌብር · CBE · 🔒አቢሲኒያ · 🔒አዋሽ (አንድ መስመር) |
| Premium ሱቅ | ቴሌብር · CBE · አቢሲኒያ | ቴሌብር · CBE · አቢሲኒያ · አዋሽ (አዋሽ ሲነካ ምንም) |
| 🔒 ሲነካ | — | «አዋሽ/አቢሲኒያ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።» — አይመረጥም |

**ኮድ፦** `payment_input_section.dart` — `bankRow` (ቅደም ተከተል) · `lockedBanksFor` · `lockedBankMessage` · `sharedChipFontSize` (ለ4ቱም አንድ የፊደል መጠን ≤ 13፣ ረጅሙ ስም በእኩል ድርሻው እንዲበቃ፤ የመጨረሻ መከላከያ `FittedBox`) · `_buildBankRow` (`Row` + እኩል `Expanded`) · ቁልፍ = `Icons.lock_outline_rounded` `AppColors.greyMedium`። `employee_home_tab.dart` — `_allowedBanks` · `_lockedBanks` · `rowBanks`/`lockedBanks` ይተላለፋሉ። የሚመረጡት ባንኮች (`_shopBanks` = allowed ∩ capturable) እና በራስ መምረጥ አልተቀየሩም።

**ያልተቀየረ፦** rules · Kotlin · matching · ቆጣሪ · የባንክ ስሞች በካርድ/ታሪክ (`bankLabel` ጽሁፍ አልተቀየረም — ታሪክ «CBE»ን በስሙ ያውቃል)። የተቆለፈ ባንክ ጥያቄ አይፈጥርም፤ ቢሞከርም `bankAllowedForShop` ይከለክላል።

| ሁኔታ | አደጋ | መከላከያ | ማረጋገጫ |
|---|---|---|---|
| ጠባብ ስልክ (320) / ትልቅ የስልክ ፊደል | መስመሩ መቆረጥ/መፍሰስ | የጋራ መጠን (≥ 9) + `FittedBox` | ፈተና (320) + የስልክ ደረጃ 3 |
| Premium አዋሽ ሲነካ ምንም | ሰራተኛው «ተበላሸ» ሊል | ባለቤቱ የወሰነው፤ አዋሽ ሲነበብ ይከፈታል | የስልክ ደረጃ 4 |
| ፕላኑ ገና አልተጫነም (ጅምር) | — | fail closed = ነፃ → ለአፍታ 🔒 ከዚያ ይከፈታል | — |
| Premium ያበቃል፣ አቢሲኒያ ተመርጦ ነበር | — | ነባሩ `_effectiveBank` ምርጫውን ይጥላል | — |

**ፈተና፦** `test/o95_bank_row_test.dart` (ቅደም ተከተል · ነፃ=2 ቁልፍ/Premium=0 · የባለቤቱ መልዕክት · አንድ የፊደል መጠን · 320 ላይ አንድ መስመር ያለ overflow · 🔒 ሲነካ መልዕክት ብቻ · Premium አዋሽ ምንም · አቢሲኒያ ይመረጣል) — ተጽፏል፣ **አልሮጠም**። `dart format -o none` (parse ብቻ) · `git diff --check`።

**🧪 የስልክ ደረጃዎች (employee APK)፦** 1) ነፃ ሱቅ፦ 4 ባንኮች በአንድ መስመር፣ አቢሲኒያና አዋሽ ግራጫ 🔒። 2) 🔒አዋሽ ንካ → «አዋሽ ባንክን ለማጣራት…»፣ ምንም አይመረጥም። 3) የስልኩን ፊደል ትልቅ አድርግ → አሁንም አንድ መስመር። 4) Premium ሱቅ (`subscriptionTier` = `premium`፣ `premiumExpiresAt` = **timestamp** የወደፊት ቀን)፦ ቁልፍ የለም፤ አቢሲኒያ ይመረጣል፤ አዋሽ ሲነካ ምንም። ⚠️ «Plan unavailable» ከወጣ የፕላኑ መረጃ አልተጫነም → `O134` (ቅድሚያ)።

**ግምገማ፦** መካከለኛ (UI ብቻ) → ራሴ (ህግ v3 §5)።

## 13. Awash (ባለቤቱ 2026-11-20 ማዘዣ፤ branch `o95-awash` በ`aba988a` ላይ)

**ናሙና፦** 2 የከፋይ + 2 የተቀባይ SMS → `.kiro/bank_message_sample.md` (Awash) + `AwashSmsTest.kt`። **የላኪ ስም አልተሰጠም** → የላኪ መስመሩና `capturableBanks` += `awash` አልገቡም (Rule 2፤ እስከዚያ Awash SMS በላኪ በሩ ይመለሳል፣ Premium ላይ አዋሽ ሲነካ ምንም)።

| ከቴሌብር የተከተልኩት | ለአዋሽ ያስማማሁት |
|---|---|
| የከፋይ ወጪ SMS መጀመሪያ ውድቅ (`OUTGOING_REJECTED`) | «You have sent ETB» |
| መጠን (integer minor) + የከፋይ ስም + ማጣቀሻ ግዴታ | ማጣቀሻ = Txn ID (ሙሉ መሆን አለበት፦ « .» ይከተለዋል) |
| የባንክ ሰዓት → `bankTimeMs`፤ ከደረሰበት ጋር [−2 ሰዓት, +5 ደቂቃ]፤ የለም = ግምገማ | ቅርጹ `on : YYYY-MM-DD HH:MM:SS` (EAT ተገምቷል)፤ `BANKS_WITH_TIME` += `awash`፤ ከTxn ID አይገመትም |
| dedup = ማጣቀሻ · offer id = SHA256(shop\|ማጣቀሻ) · Q3 · quarantine · 10 ደቂቃ · 1 claim · ቆጣሪ | አልተቀየሩም |
| ኮድ፦ የከፋይ ስልክ መጨረሻ 4 (`phone`) | የTxn ID መጨረሻ 4 ቁጥሮች፤ ዓይነቱ `phone` (rules አልተቀየሩም)፤ አካውንት ሆኖ አይቀመጥም (`senderAccount` = null)፤ እኩል ኮዶች → ግምገማ (`fromReference`) |
| የሰራተኛ መስኮት | መስክ «የTxn ID መጨረሻ 4 ቁጥሮች» + «Transaction ID»ን ይመልከቱ |
| ዝርዝር ገጽ «አካውንት» | Awash፦ «Txn ID» + ሙሉ ቁጥሩ (ባለቤት `MessageDetailSheet`፣ ሰራተኛ `TransactionDetailSheet`)፤ ሌሎች ባንኮች አልተቀየሩም |
| Premium (ከBOA) | `bankAllowedForShop` (ቀድሞ አለ) · ነፃ ሱቅ 🔒 |

**ናሙና ማረጋገጫ (ፈተና ተጽፏል፣ አልሮጠም፤ regex በPython scratch ተፈትሿል — Kotlin አይደለም)፦** 3,500 → 350000 minor · ኮድ 1937 · 20 → 2000 · ኮድ 2063 · ሰዓት 11:47:43 / 11:58:16 EAT · ደረሰኝ ሊንክ `https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M` / `…/-2KK4XB1TSF-6KYS1Z` ይነበባል። 20 ብር ከ300 በታች → ONE_TAP (ኮድ አይጠየቅም፤ ነባር ህግ)።

**ደረሰኝ ሊንክ፦** ይነበባል/ይረጋገጣል ግን **አይቀመጥም**። app ውስጥ ሊንክ የሚከፍት «ነባር የደረሰኝ መክፈቻ» የለም (`grep lib/`፦ `launchUrl` በድጋፍ/መግቢያ ገጽ ብቻ)፤ ጥሬ SMS በSQLite አይቀመጥም። ማስቀመጥ = አዲስ SQLite አምድ (v13)፤ ለሰራተኛ = `offerReceipts` + rules → የባለቤት ውሳኔ።

**ግምገማ — GPT-6.1 Sol (`session_F432pzVcO9ngVkg8TiuT0OHGKN62ArDzz6EHWYtL`፣ $0.57፣ ማንበብ ብቻ፣ `be782eb`)፦**

| # | ግኝት | ውሳኔ (ከኮዱ ጋር አመሳክሬ) |
|---|---|---|
| 1 HIGH | ሰራተኛው offer id (SHA256(shop\|Txn ID))፣ shop id እና `paidAt` ያያል፤ የTxn ID መጀመሪያ 10 ቁጥሮች = YYMMDDHHMM → ቀሪ 100,000 በሰከንድ ይሞከራሉ → ኮዱ ከclaim በፊት ይታወቃል | ✅ ትክክል (`OfferPlanner.kt:174`)። **የባለቤት ውሳኔ** (keyed offer id)፤ Awash ገና አልበራም |
| 2 HIGH | `phone` ዓይነት እኩል ኮዶችን ክፍት ይተዋል (P1)፤ የTxn ID መጨረሻ መመሳሰል አንድ ከፋይ አያሳይም | ✅ ተስተካከለ፦ `VerificationCode.fromReference` → `equalCodeNeedsReview` = ግምገማ |
| 3 HIGH | የተቆረጠ preview + ሌላ ሙሉ SMS በአንድ መስመር → የመጀመሪያው መጠን ከሁለተኛው Txn ID ጋር | ✅ ተስተካከለ፦ ስሙ ፊደል/. ' ’ - / ክፍተት ብቻ ≤ 80 (ኮማ/ቁጥር አያልፍም) + ፈተና |
| 4 MEDIUM | 2 ሙሉ SMS በአንድ ጽሁፍ → ሁለተኛው አይነበብም | ⏳ ነባሩ `O132` (ሁሉም ባንኮች) |
| 5 MEDIUM | ሰዓት ከሌለ ክፍያው ይጠፋል (AMOUNT_MISSING) | ✅ ተስተካከለ፦ ሰዓት አማራጭ → null → Suspect (ቴሌብር ህግ) + ፈተና |
| 6 MEDIUM | ReDoS (ያልተገደበ ስም) | ✅ ተስተካከለ (ገደብ 80)፤ Python ሙከራ 5,000 ክፍተት 0.03 ሰ |

**ከእርማቱ በኋላ ሁለተኛ ዙር ግምገማ አልተደረገም (1 ዙር)፤ ራሴ ደግሜ ፈትሻለሁ።**

**🧪 የስልክ ደረጃዎች (የላኪ ስም ከገባ በኋላ)፦** 1) Premium ሱቅ፦ ሰራተኛ «አዋሽ» 3,500 ጥያቄ → ደንበኛ ይከፍላል → መስኮት «የTxn ID መጨረሻ 4 ቁጥሮች» → 1937 → ✅። 2) 20 ብር → አንድ ንክኪ። 3) ባለቤት ዝርዝር፦ «Txn ID 261120…» (አካውንት የለም)። 4) ሰራተኛ ታሪክ፦ «Txn ID» + ሙሉ ቁጥር። 5) የከፋይ «You have sent» SMS በባለቤት ስልክ ቢደርስ ገቢ አይሆንም። 6) ነፃ ሱቅ፦ 🔒 አዋሽ + መልዕክት።

**2026-11-20 — የላኪ ስም (ባለቤቱ)፦ «AWASH BANK» (ካፒታል)።** የላኪ መስመር `"awash bank" to "awash"` (ከ`normalizeSender` በኋላ ትንሽ ፊደል፤ ትክክለኛ እኩልነት ብቻ) + `capturableBanks` += `awash` → Premium ሱቅ ላይ «አዋሽ» ይመረጣል፤ ነፃ ሱቅ 🔒። ፈተናዎች ተስተካከሉ (`o95_bank_row_test`፣ `task2_models_and_entitlements_test`)፣ አልሮጡም። ⚠️ ግኝት 1 (Txn ID ከoffer id መገመት) አሁንም ክፍት → በሙከራ ሱቅ ብቻ፤ ወደ `main`/እውነተኛ ሱቅ ከውሳኔው በኋላ። የቀረ አደጋ፦ ስሙ እንደ contact «AWASH BANK» የተቀመጠ ሰው (ልክ እንደ `O41`)።

**2026-11-20 — ግኝት 1 (ሀ) ተሰራ (`2f572ea`) + ግምገማ 2 (GPT-6.1 Sol `session_3DKieKrm6lF2e9DkJvvmZGyzFNDhSpo9N2yPoHNP`፣ $0.39)፦** በባለቤቱ ስልክ የሚቀመጥ ሚስጥር (`OfferKey.kt`) + HMAC offer id · BOA በአካውንት ቦታ «የደረሰኝ ቁጥር» · Awash የቴሌብርን `preferUntruncated` ይጠቀማል። ግምገማው፦ (1 HIGH) ቁልፉ ቢጠፋ (reinstall/clear data እና ያው SMS በrecovery እንደገና ሲነበብ፣ ወይም ከ`857e217` build ማሻሻል) ያው ክፍያ በአዲስ id ሁለት ጊዜ ሊላክ ይችላል — ቴሌብር ይህ የለበትም (id ከSMS ብቻ ስለሚወጣ ሰርቨሩ ይይዘዋል) ✅ ትክክል · (2 MEDIUM) `commit()` ሲወድቅ ቁልፉ በmemory ይቀራል ✅ · (3 MEDIUM) ቁልፉ በAndroid backup ይካተታል ✅። **ውሳኔ፦ የ(ሀ) መንገድ ቆሟል፤ አዲስ ዕቅድ (ሐ) ለባለቤቱ ቀርቧል — offer id = SHA-256(ሱቅ | Txn ID | የደረሰኝ ሊንኩ ኮድ)፣ በcapture ጊዜ በrow ይቀመጣል፤ ሚስጥር ፋይል የለም።** እስከ ፈቃድ `2f572ea` በባለቤት ስልክ ላይ አይጠቀም/merge አይደረግም።

## 14. መዝጊያ (ባለቤቱ 2026-11-21፦ «ይዘጋ፤ ግን በደንብ መፈተሽ እንዳለበት ማስታወሻ ይኑረው»)

**O95 ተዘግቷል (2026-11-21፣ PR #16 «Merge o95-awash into main»)** — በባለቤቱ ትዕዛዝ፣ ሙሉ ፈተና **ሳይጠናቀቅ**።

| | |
|---|---|
| ✅ በስልክ የታየ (ባለቤቱ) | አቢሲኒያ (BOA) ክፍያ ሰርቷል |
| ⚠️ ያልተፈተነ — አዋሽ | §13 የስልክ ደረጃዎች 1–6 ሁሉም ይደገሙ (Premium ሱቅ 3,500 → ኮድ · 20 ብር አንድ ንክኪ · የባለቤት/የሰራተኛ ዝርዝር «Txn ID» · «You have sent» ገቢ አይሆንም · ነፃ ሱቅ 🔒) |
| ⚠️ ያልተፈተነ — አዋሽ ተጨማሪ | ረጅም የአዋሽ SMS notification ላይ ተቆርጦ (ሊንኩ ሳይታይ) ሲመጣ፦ ክፍያው ከሙሉ ጽሁፉ ይነበባል ወይስ ይቀራል? ያው SMS ሁለት ጊዜ (notification ቢደገም) → አንድ ክፍያ ብቻ |
| 📋 ያልሮጡ ፈተናዎች | Kotlin አልተቀናበረም · `BoaSmsTest` (20) · `AwashSmsTest` · rules `O95:` (9) · O128 (3) · `test/o95_bank_row_test.dart` · `test/o95_awash_display_test.dart` |
| ቀሪዎች (የራሳቸው ረድፍ) | `O132` · `O133` · `O134` (→ [STEP4-TASK_O134](STEP4-TASK_O134.md)) · `O135` |

**አዋሽ ተመሳሳይ ክፍያ ሁለት ጊዜ እንዳይቆጠር (ለማስታወስ)፦** ሪፈረንሱ የደረሰኝ ሊንኩ ኮድ ነው (`AwashSms.receiptCode`፦ `-2KK4XAE17L-6KYL1M` → `2KK4XAE17L6KYL1M`)፤ offer id = SHA-256(ሱቅ | ሪፈረንስ)። Txn ID ለሰራተኛው ኮድ ብቻ (`****1937`)። ሙሉ ሊንክ የሌለው SMS ክፍያ አይደለም።
