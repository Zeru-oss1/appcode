# [STEP 4 / SIDE O134] — የሰራተኛው ፕላን (Premium) መጫን፦ የታወቀ ፕላን ወዲያው · ሲወድቅ እንደገና መሞከር · «በማረጋገጥ ላይ»

> Base: `main` (PR #16 ከተዋሃደ በኋላ፣ ፋይሎቹ 2026-11-21 ተነበዋል) · ቀን: 2026-11-21 · ባለቤቱ ሶስቱንም (ሀ + ለ + ሐ) መርጧል

| | |
|---|---|
| **Step / Task** | Step 4 / SIDE `O134` |
| **ሁኔታ** | ⚠️ ኮድ ተጽፏል (patch) — `flutter analyze` / `flutter test` አልሮጡም፣ ስልክ ላይ አልተሞከረም |
| **የባለቤቱ መርህ (2026-11-21)** | ተጨማሪ ወጪ የለም · አፑን የሚያዘገይ የለም · ተደጋጋሚ የሰርቨር ንባብ የለም · listener ሲቀየር ብቻ ያነባል · cache ሲቀየር ብቻ ይጻፋል |

## 1. ችግሩ (በኮድ ንባብ የተገኘ)

- `EntitlementsService.init()` መጀመሪያ **Free** ያሳያል፤ ከ**ሰርቨር** የመጣ መልስ ብቻ ይቀበላል (`isFromCache` ይጣላል)።
- የሰራተኛው ማሰሪያ (`AppSession._bindEmployeeEntitlementScope`) ከሱቁ ሰነድ በፊት 3–4 የሰርቨር ንባብ ይፈልጋል (connections query · `users/{uid}` · `employeePhones` · ከዚያ `businesses/{id}`)፤ እያንዳንዱ 8–10 ሰ ገደብ።
- ቢወድቅ (ደካማ ኔትዎርክ/offline ጅምር) **ማንም እንደገና አይሞክርም** — እስከ pull / ≥5 ሰ ወጥቶ መመለስ / «ክፍያ ጠብቅ»። በዚያ ጊዜ አቢሲኒያ/አዋሽ 🔒 + «ባለቤቱን ያነጋግሩ» — ፕላኑ «Free» ሳይሆን «ገና አልታወቀም» እያለ።

## 2. የተሰራው

| | ምን | ወጪ |
|---|---|---|
| **ሀ** | የዚህ ሰራተኛ + ሱቅ **የመጨረሻው በሰርቨር የተረጋገጠ ፕላን** በስልኩ ይቀመጣል (`PlanHint`፣ SharedPreferences `paybirr_plan_hint_v1`) እና አፑ ሲከፈት ወዲያው ይታያል፤ ሰርቨሩ ሲመልስ ይተካል። ለ**ማሳያ ብቻ**። | 0 ንባብ · ፕላኑ ሲ**ቀየር** ብቻ 1 የስልክ ጽሁፍ |
| **ለ** | ማሰሪያው ቢወድቅ በ3 · 10 · 30 ሰ እንደገና (ቢበዛ 3)፣ ኢንተርኔት ሲመለስ (≥5 ሰ ልዩነት)፣ ፕላኑ ያልተረጋገጠ ሆኖ ወደ አፑ ሲመለሱ። በbackground አይሞከርም። polling የለም። | offline ሙከራ = 0 (ከሰርቨር በፊት ይወድቃል) · የተሳካ ማሰሪያ ይቀራል (ቀጣዩ ጥሪ 0) |
| **ሐ** | ምንም ያልታወቀ ጊዜ Premium ባንኮች ⏳ + «የሱቁ ፕላን እየተረጋገጠ ነው…» — 🔒 እና «ባለቤቱን ያነጋግሩ» አይታዩም። | 0 |

**ደህንነት፦** ትክክለኛው በር ሰርቨሩ ነው — `firestore.rules` `bankAllowedForShop` ለነፃ ሱቅ `boa`/`awash` ጥያቄ/offer ይከለክላል። «ክፍያ ጠብቅ» አሁንም `prepareEntitlements()` (የሰርቨር መልስ) ይጠብቃል፤ **ከዚያ ባንኩን እንደገና ይፈትሻል** — የተረጋገጠው ፕላን ካልፈቀደው አይላክም፣ የ🔒 መልዕክት ይታያል። የተቀየረ APK ስክሪኑን ብቻ ሊቀይር ይችላል።

**የታወቀው ፕላን (hint) ጥበቃ፦** `uid` (FirebaseAuth = `AppSession.authUid`) እና ሱቅ ይመሳሰሉ · ሌላ ሰራተኛ/ሱቅ አያየውም · Premium የሚያልቅበት ጊዜ ካለፈ Free ሆኖ ይታያል (ከሰርቨሩ የበለጠ Premium አይሰጥም) · የተበላሸ ዳታ → ምንም (fail closed) · ግብዣ ሲያበቃ / መውጣት / ሙሉ sign-out / መለያ መሰረዝ → ይጠፋል · የኔትዎርክ ውድቀት (`stop()`) → **አይጠፋም** (ያኔ ነው የሚያስፈልገው) · ባለቤቱ (owner `init` ያለ uid) ምንም አይቀመጥም።

## 2ለ. ማሻሻያ v2 (ባለቤቱ 2026-11-21፦ «ክፍያ ጠብቅ በተባለ ቁጥር ሰርቨር ይነበባል ማለት ነው? … 0 ወጪ፣ ፈጣን፣ ደህንነቱ የተጠበቀ አድርገው»)

**መልሱ (ኮድ ንባብ)፦ አይነበብም።** የሱቁ ፕላን በ**አንድ listener** ይጠበቃል (`businesses/{id}`፦ ሲያያዝ 1 ንባብ + ፕላኑ ሲቀየር 1)። ግንኙነቱ ከታሰረ እና ሰርቨሩ አንዴ ከመለሰ በኋላ «ክፍያ ጠብቅ» → `prepareEntitlements()` → `ensureEmployeeEntitlementScope()` (`Future.value(true)`) → `ensureReady()` (`_snapshotReady` → ወዲያው) = **0 ንባብ፣ 0 መጠበቅ** (ፈተና፦ 5 ጥሪ = 1 attach)። ዝግታው የሚመጣው ፕላኑ **ገና ያልተረጋገጠ** ሲሆን ብቻ ነው (አፑ እንደተከፈተ / ከውድቀት በኋላ)፦ ያኔ እስከ 8 ሰ ይጠበቃል።

| | v2 ለውጥ | ወጪ |
|---|---|---|
| **መ** | **የሞተ listener ይነሳል።** የሱቁ listener በስህተት ካበቃ (`listener error`) ከዚህ በፊት እስከ አፑ መዘጋት ድረስ **ዳግም አይመልስም** ነበር፦ `init()` «ቀድሞ አለ» ብሎ ይመለሳል፣ `ensureReady()` ወዲያው `false` → «የአገልግሎት መረጃ አልተጫነም» ዳታ እያለም ደጋግሞ (የባለቤቱ ምልክት ጋር ይመሳሰላል — **አልተረጋገጠም**)። አሁን ፕላኑን የሚ**ጠብቅ** ጥሪ (`ensureReady`፦ ክፍያ ጠብቅ / pull / የ(ለ) ሙከራዎች) አንድ ጊዜ እንደገና ያያይዛል፤ ከውድቀቱ ≥ 3 ሰ በኋላ ብቻ፤ ተራ `init()` በፍጹም አያያይዝም (የተከለከለ ንባብ አይደጋገምም)። የ(ለ) 3/10/30 ሰ ሙከራዎች ያለዚህ የሞተ listener ላይ ምንም አይጠቅሙም ነበር። | ከስህተት በኋላ ብቻ፦ በአንድ ሙከራ 1 ንባብ (በራሱ ቢበዛ 3፤ ከዚያ በሰራተኛው ንክኪ ብቻ) |
| **ሠ** | **ማሰሪያው አንድ ዙር ያጥራል።** `employeePhones` ማሟያ («best effort» — ቢወድቅም ስራ አይከለክልም) ከዚህ በኋላ የሱቁን listener **አያስጠብቅም** (`unawaited`)፦ ፕላኑ አንድ የሰርቨር ዙር ቀድሞ ይረጋገጣል። | 0 (ያው 1 ንባብ፣ ጎን ለጎን) |

**ያልተደረገ (ሆን ተብሎ)፦** ባልተረጋገጠ (በስልኩ በተቀመጠ) ፕላን ጥያቄ መላክ። ሰርቨሩ ቢከለክለውም፣ የቀን ገደብ ማሳያው እና «ጥያቄው አልተላከም» መልዕክቱ በተሳሳተ ፕላን ይሰራሉ → የባለቤት ውሳኔ የሚፈልግ የራሱ ስራ።

## 3. 📁 የተነኩ ፋይሎች

| ፋይል | ለውጥ |
|---|---|
| `lib/services/plan_hint.dart` (አዲስ) | `PlanHint` · `PlanDisplayState` (confirmed / remembered / checking) · `EmployeePlanView` · `PlanHintStore` |
| `lib/services/entitlements_service.dart` | `isConfirmedFor` · `restoreHint` · `forgetHint` · `employeePlanView` · `init(..., rememberForUid:)` · የሰርቨር መልስ ሲቀየር hint ይጻፋል |
| `lib/services/app_session.dart` | `load()` hint ይመልሳል (ያው prefs) · ማሰሪያ `rememberForUid: uid` · `_employeeScopeEnded` / `leaveRemovedBusiness` / `signOutFully` / `deleteAccount` → `forgetHint()` |
| `.../employee_home_tab.dart` | `_planView` · `_allowedBanks` / `_lockedBanks` / `_checkingBanks` · retry (3/10/30 ሰ + reconnect + resume) · send ላይ ከሰርቨር መልስ በኋላ ባንኩ እንደገና ይፈተሻል |
| `.../payment_input_section.dart` | `checkingBanks` · ⏳ አዶ · `checkingBankMessage` |
| `test/o134_plan_hint_test.dart` (አዲስ) | 13 ፈተና (encode/decode · ጊዜው ያለፈ · ሌላ uid/ሱቅ · ሰርቨር ይተካል · owner አይቀመጥም · stop/forget · ⏳ chip · v2፦ የተረጋገጠ ፕላን 5 ጥሪ = 1 attach · የሞተ listener አንዴ ይነሳል) |

rules · Kotlin · matching · offers · claims **አልተነኩም**።

## 4. 🧪 የባለቤቱ ፈተና

```
git apply .kiro/work/O134.patch      # ወይም በdeliver የተሰጠውን patch
flutter analyze
flutter test test/o134_plan_hint_test.dart test/o95_bank_row_test.dart test/entitlements_readiness_test.dart
```

1. Premium ሱቅ፦ ሰራተኛው አፑን ይክፈት (አንዴ ሰርቨሩ ከመለሰ በኋላ) → ይዝጉ → ይክፈቱ፦ አቢሲኒያ/አዋሽ **ወዲያው** ክፍት (ከዚህ በፊት ለአፍታ 🔒)።
2. Airplane mode ሆኖ ይክፈቱ፦ የታወቀው ፕላን ይታያል (🔒 አይደለም)፤ «ክፍያ ጠብቅ» → «የአገልግሎት መረጃ አልተጫነም…» (እንደበፊቱ)። ኢንተርኔት ያብሩ → በጥቂት ሰከንድ ፕላኑ ይረጋገጣል፣ ምንም ሳይጎትቱ «ክፍያ ጠብቅ» ይሰራል።
3. አዲስ ጭነት (ወይም Clear data) + ደካማ ኔትዎርክ፦ ⏳ + «የሱቁ ፕላን እየተረጋገጠ ነው…» (🔒/«ባለቤቱን ያነጋግሩ» አይደለም) → ሲረጋገጥ ⏳ ይጠፋል።
4. ባለቤቱ Premium ያጥፋ (ወደ free) ሰራተኛው አፑ ዝግ ሆኖ → ይክፈቱ፦ ለአፍታ ክፍት ሊታይ ይችላል → ሰርቨሩ ሲመልስ 🔒። በዚያ ጊዜ አቢሲኒያ መርጦ «ክፍያ ጠብቅ» → **አይላክም**፣ «… ባለቤቱን ያነጋግሩ» ይታያል።
5. ነፃ ሱቅ፦ 🔒 + «ባለቤቱን ያነጋግሩ» እንደበፊቱ።
6. ሰራተኛው ቢወገድ / sign-out ቢያደርግ → ሌላ ቁጥር ሲገባ የቀድሞው ፕላን አይታይም።
7. Log፦ `[AppSession] employee scope bind failed` ከመጣ በኋላ በ3 / 10 / 30 ሰ ሙከራ (ተጨማሪ ብቻ ሲወድቅ)፤ የተሳካ ማሰሪያ ከተደረገ በኋላ pull/resume ምንም አዲስ ማሰሪያ አይጀምርም።
8. (v2) ፍጥነት፦ አፑ ከተከፈተ ጥቂት ሰከንድ በኋላ «ክፍያ ጠብቅ» → የባለቤት ማረጋገጫው/ጥያቄው **ሳይዘገይ** ይሄዳል (ለፕላን መጠበቅ የለም)። Log ላይ `[EntitlementsService] listener error` ከታየ በኋላ «ክፍያ ጠብቅ» እንደገና ሲጫን (≥ 3 ሰ) ይሰራል — አፑን መዝጋት አያስፈልግም።

## 5. ⚠️ ያልተሰራ / የቀረ

- ባለቤቱ (owner) ስልክ ላይ ያለው ተመሳሳይ «ለአፍታ Free» አልተነካም (የዚህ task ወሰን ሰራተኛው ብቻ)።
- ማሰሪያው ራሱ (3–4 ንባብ) አልቀነሰም — ውሳኔ የሚፈልግ የራሱ ስራ።
- «ክፍያ ጠብቅ» ሲጫን አፑ መዘጋቱ (clone app፣ አንዳንድ ጊዜ) **በዚህ አልተመረመረም** — `adb logcat -d > crash.txt` (`FATAL EXCEPTION` / `AndroidRuntime`) ያስፈልጋል።
