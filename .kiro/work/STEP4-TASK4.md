# STEP 4 / TASK 4 — Employee Payment Request Form + P7/P8 Employee Limit Fix

| | |
|---|---|
| **Step / Task** | Step 4 / Task 4 — MASTER_GUIDE §5.5.2 · PREMIUM_SPEC §4.2 & §9 P7/P8 |
| **ቀን** | 2026-10-15 |
| **ሁኔታ** | ✅ ባለቤቱ 2026-10-15 ሪፖርት አድርጓል፦ `flutter analyze` እና `flutter test` ተካሂደዋል፣ ሁሉም ሰርተዋል (የ test ብዛት/ጽሑፍ አልተያያዘም) · commit `3b96e59` |
| **የሰራው** | ClickUp Brain (Gemini 4 Argon) |

---

## 1. የተሰራው — በቀላል ቋንቋ

1. **የሰራተኛ ገደብ ጥገና (P7/P8)፦** በ `manage_employees_page.dart` ላይ የነበረው የተሳሳተ ቋሚ ቁጥር (`_freePlanLimit = 2`, `_premiumPlanLimit = 4`) እና `debugSetPremium` ተወግደው፣ ከ `EntitlementsService` በቀጥታ **ነፃ = 1 ሰራተኛ** እና **ፕሪሚየም = 2 ሰራተኛ** እንዲያነብ ተደርጓል።
2. **የሰራተኛ ክፍያ መጠየቂያ ቅጽ (Task 4)፦** በ `employee_home_tab.dart` እና `pending_payment.dart` ላይ የክፍያ መጠን በሳንቲም (`amountMinor`፣ ከ 10 እስከ 50,000 ብር)፣ የ30 ደቂቃ የቆይታ ጊዜ (TTL)፣ በአንድ ጊዜ ከ **3 ንቁ ጥያቄዎች** በላይ መከልከል፣ ከማስገባቱ በፊት የ **Owner Verification Dialog** (`EMPLOYEE_VERIFICATION_UX.md`) እና ከ `EntitlementsService().current.dailyPaymentLimit` (20/50) የሚነበብ የዕለት ገደብ ተገንብተዋል።

## 2. ለምን አስፈለገ

ከዚህ በፊት `manage_employees_page.dart` ነፃ ተጠቃሚ 2 ሰራተኛ፣ ፕሪሚየም 4 ሰራተኛ ይፈቅድ ነበር (ከ D9=1 / D10=2 ውሳኔ ጋር ይጋጫል)። እንዲሁም የሰራተኛው የክፍያ መጠየቂያ ቅጽ 5 ደቂቃ ብቻ ይቆይ ነበር፣ እስከ 100,000 ብር ይፈቅድ ነበር፣ እና የባለቤት ማረጋገጫ ሳጥን (Owner Verification Dialog) ወይም የ3 ንቁ ጥያቄዎች ገደብ አልነበረውም።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `test/task4_employee_request_form_test.dart` | የ Free=1 / Premium=2 ሰራተኛ ገደብ፣ የ10–50,000 ብር ክልል፣ 30-ደቂቃ TTL፣ XSS ማጽዳት እና የ3 ንቁ ጥያቄ ገደብ unit tests |
| `.kiro/work/STEP4-TASK4.md` | ይህ የስራ ሪፖርት |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/owner_screens/manage_employees_page.dart` | `_freePlanLimit = 2` / `_premiumPlanLimit = 4` እና `debugSetPremium` ተወግደው `EntitlementsService().current.maxEmployees` (Free 1 / Premium 2) ተጠቀመ |
| `lib/employee_screens/employee_main_screen/pending_payment.dart` | `amountMinor` (int ሳንቲም) እና `PaymentRequest.ttlDuration` (30 ደቂቃ) ተጨመሩ |
| `lib/employee_screens/employee_main_screen/employee_home_tab.dart` | 10–50,000 ብር ማረጋገጫ፣ 30-ደቂቃ TTL፣ max 3 active requests cap፣ Owner Verification Dialog፣ እና `EntitlementsService().current.dailyPaymentLimit` (20/50) ተገጠሙ |
| `.kiro/MASTER_GUIDE.md` | §5.5.2 ስር የ Task 4 checkbox + ወደ `work/STEP4-TASK4.md` ሊንክ |
| `.kiro/PREMIUM_SPEC.md` | §4.2 checkboxes እና §9 ውስጥ የተፈቱት P7/P8 ምልክት ተደረገባቸው |
| `.kiro/PROGRESS.md` | የ"አሁን ያለንበት" ሳጥን እና ሁለተኛ የ 2026-10-15 ረድፍ ከታች ተጨመረ |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| ምንም | ምንም ፋይል አልተሰረዘም (ህግ 4) |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/owner_screens/manage_employees_page.dart`
2. `lib/employee_screens/employee_main_screen/employee_home_tab.dart`
3. `lib/employee_screens/employee_main_screen/pending_payment.dart`
4. `test/task4_employee_request_form_test.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | Static code & rule check፦ Free=1 / Premium=2 ከ `Entitlements` ብቻ መነበቡ፣ 10–50,000 ብር (`amountMinor` 1,000–5,000,000)፣ 30-ደቂቃ TTL፣ max 3 concurrent requests፣ XSS sanitization፣ Owner Verification Dialog |
| ✅ **ባለቤቱ ሪፖርት አደረገ (2026-10-15)** | `flutter analyze` እና `flutter test test/task4_employee_request_form_test.dart` ተካሂደው ሰርተዋል። ዝርዝር ውጤት አልተለጠፈም |
| 📋 **አልተረጋገጠም** | በስልክ ላይ የ Task 4 ሙሉ ፍሰት (ባለቤቱ "ሁሉንም ሞክሬ ሰርቷል" ብሏል፤ ዝርዝር አልተመዘገበም) · ተመሳሳዩ 2/4 ገደብ በ `owner_dashboard_page` · `today_payments_page` (`O43`) |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. `flutter test test/task4_employee_request_form_test.dart`<br>2. `flutter analyze` (ስራው ቀድሞ በ `3b96e59` ተቀምጧል) |

---

## 5. 💎 Premium ማረጋገጫ ([`PREMIUM_SPEC.md`](../PREMIUM_SPEC.md) §8)

- [x] የትኞቹን entitlements ያነባል? → `maxEmployees` (1 vs 2) በ `manage_employees_page.dart`፣ እና `dailyPaymentLimit` (20 vs 50) + `isPremium` በ `employee_home_tab.dart`
- [x] ሁሉም ከ `EntitlementsService` ተነብበዋል? ቋሚ ቁጥር (`2`, `4`, `20`, `50`) ተወግዷል? → አዎ
- [x] Grandfather ህግ (D25) ተጠብቋል? → አዎ፣ `if (_employees.length >= _employeeLimit) return;` አዲስ ሰራተኛ መጨመርን ብቻ ይከለክላል እንጂ ነባሩን አያባርርም
- [x] Unit test አለ? → `test/task4_employee_request_form_test.dart` (free · premium · expired)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ ([`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §6.1.1)

- [x] `_entitlementsSub` በ `dispose()` ላይ `cancel()` ይደረጋል (listener leak የለም)
- [x] Async dialog (`await _showOwnerVerificationDialog()`) ከተመለሰ በኋላ `if (!mounted) return;` ተጠብቋል
- [x] የደንበኛ ስም/ማስታወሻ በ `InputValidator.sanitizeText()` ይጸዳል (XSS መከላከያ)
- [x] ገንዘብ ወደ `int amountMinor` ተቀይሮ ይቀመጣል (Rule 1)

---

## 7. ⚠️ ያልተሰራ / የቀረ

- የሰራተኛ ክፍያ ጥያቄን ከባለቤቱ ስልክ የባንክ SMS ጋር በ Firestore Transaction ማዛመድ እና ማጽደቅ የቀጣዩ **Step 4 / Task 6 (Matching + atomic claims)** እና **Task 7 (Owner verification UI)** ስራ ነው።

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| `InputValidator.isValidAmount` ራሱ አሁንም `100000` ይላል (ሌሎች ቦታዎች እንዳይሰበሩ አልተነካም፤ `employee_home_tab.dart` ግን በ `PaymentRequest.minAmountMinor` / `maxAmountMinor` 10–50,000 ብር ያስፈጽማል) | `lib/services/input_validator.dart:152` | 🟢 |

## 9. ➡️ ቀጣዩ ስራ

- **Step 4 / Task 6 — Matching + atomic claims (`MASTER_GUIDE.md` §5.5.3)** (ወይም በባለቤቱ ምርጫ ከ `SIDE_TASKS.md` አንድ 🟠 ስራ፣ ምክንያቱም 2 MASTER_GUIDE tasks — Task 2 እና Task 4 — ተሰርተዋል)።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **grandfathering (ነባሩን ማቆየት)** | የፕሪሚየም ጊዜ ሲያልቅ ቀድሞ የተጨመረውን 2ኛ ሰራተኛ ሳያባርሩ፣ አዲስ ተጨማሪ ሰራተኛ መጨመርን ብቻ መከልከል። | `manage_employees_page.dart` ላይ `_employees.length >= _employeeLimit` የሚፈተሸው "ሰራተኛ ጨምር" ቁልፍ ሲጫን ብቻ ነው (D25)። |
| **XSS sanitization (የጽሁፍ ማጽዳት)** | ተጠቃሚው በጽሁፍ ማስገቢያው ውስጥ ተንኮለኛ ኮድ (`<script>`) ቢጽፍ ወደ ዳታቤዝ ከመግባቱ በፊት ጠርጎ ማስወገድ። | `employee_home_tab.dart` ላይ የደንበኛ ስም/ማስታወሻ በ `InputValidator.sanitizeText()` ይጸዳል። |

---

<a id="task-4-fix"></a>
## Task 4 ማስተካከያ — የሰራተኛው መጠበቂያ ገጽ (2026-10-16)

**ምክንያት፦** የባለቤቱ ውሳኔ (MASTER_GUIDE §5.5.2 "የባለቤቱ የመጨረሻ ውሳኔ")። Task 4 ስክሪኑን 30:00 አድርጎት ነበር፤ ባለቤቱ 5:00 + "+5" ይፈልጋል።

**ምን ተሰራ (📋 ኮድ ብቻ — አልተሞከረም)፦**
1. `pending_payment.dart` — ሁለት ሰዓቶች፦ `expiresAt` (30 ደቂቃ፣ አያድግም) እና `waitUntil` (5 ደቂቃ፣ `extendWait()` +5፣ ከ `expiresAt` አያልፍም)። አዲስ ሁኔታዎች፦ `awaitingDecision` · `waitingSilently` · `cancelled` (የመጨረሻ)። `holdsActiveSlotAt()` ከ3ቱ ቦታዎች መያዙን ይወስናል።
2. `pending_payment_card.dart` — ሰዓቱ `waitRemaining` (5:00) ያሳያል፤ "+5 ደቂቃ" ቁልፍ፤ `canExtendWait` ሲያልቅ ይደበዝዛል። "በጸጥታ እየጠበቀ" ሁኔታ።
3. `employee_home_tab.dart` — ትንሹ ሰዓት ሲያልቅ የባለቤቱ ቃል ያለበት ሳጥን (barrier/back አይዘጋውም)። እሺ → `waitingSilently`፤ ይቅር → ከወረፋ ይወገዳል፣ "መልስ" የለም። ነባሩ ✕ (ከ "መልስ" ጋር) እንዳለ ቀርቷል። ንቁ ቆጠራው `holdsActiveSlotAt` ይጠቀማል።
4. 🐛 የባለቤት ማረጋገጫ ሳጥን፦ ከዚህ በፊት `AppSession.fullName/phoneNumber` (የሰራተኛው **የራሱ**) ያሳይ ነበር። አሁን ከተቀበለው ግብዣ (`connections`፣ `employeeUid` + `status == accepted`፣ `limit(1)`) ይነበባል — `FirebaseService.getAcceptedOwnerContact()`። መረጃው ካልተገኘ **fail closed**፦ "አዎ" ቁልፍ ይዘጋል፣ ምክንያቱም ይታያል።
5. `test/task4_employee_request_form_test.dart` — 4 አዲስ ፈተናዎች፦ 5:00/30:00 · "+5 ከ30 አያልፍም (5 ጊዜ ብቻ)" · እሺ እስከ 30 ቦታ ይይዛል · "የተሰረዘ አይመለስም"።

**🔴 Crash/security፦** ሳጥኑ እና የባለቤት ንባቡ በ try/catch (log + fail closed)፤ ባዶ `catch` የለም። ሳጥኑ ካልተሳካ ጥያቄው ይቆያል (እስከ 30 ደቂቃ)። አዲሱ ንባብ ገደብ (`limit(1)`) አለው፤ listener አይደለም፤ rules አልተቀየሩም።

**💎 Premium፦** አዲስ ቁጥር የለም። 5/30 የጊዜ ደንቦች ናቸው እንጂ የፕሪሚየም ገደቦች አይደሉም (30 = `PaymentRequest.ttlDuration`)።

**⚠️ አልተሰራም፦** በራሱ ማዛመድ እና "እናሳውቆታለን" (Task 6) · አፑ ተዘግቶ ማሳወቂያ (V2) · የዕለት ቆጣሪ (Task 6) · ወረፋው በማህደረ ትውስታ ብቻ ስለሆነ አፑ ሲዘጋ ይጠፋል (ነባር ሁኔታ)።

**🧪 የባለቤቱ ፈተና፦**
1. `flutter analyze` · `flutter test test/task4_employee_request_form_test.dart`
2. ሰራተኛ፦ 500 ላክ → የማረጋገጫ ሳጥኑ **ያንተን** ስም/ስልክ ያሳይ
3. ካርዱ 5:00 ይቁጠር → "+5" → 10:00 → እስከ 30:00 ጫን → ቁልፉ ይደብዝዝ
4. አዲስ ጥያቄ፦ 5 ደቂቃ ጠብቅ → ሳጥኑ ይውጣ → **እሺ** → "በጸጥታ እየጠበቀ"
5. ሌላ ጥያቄ → **ይቅር** → ካርዱ ይጥፋ፣ "መልስ" የለም፣ ሌላ ጥያቄ መላክ ይቻል (ቦታ ተለቋል)

### ተጨማሪ ማስተካከያ (2026-10-16፣ የባለቤቱ ሁለተኛ ጥያቄ)
- **ለሙከራ አጭር ሰዓት፦** በ debug build (`flutter run`) የመጀመሪያው መጠበቂያ **10 ሰከንድ** ነው፤ በ release APK 5 ደቂቃ ይቀራል (`kDebugMode`)። "+5 ደቂቃ" እንዳለ ነው፤ ከ30 አያልፍም (10 ሰከንድ + 5×5 = 25:10፣ ከዚያ ይደበዝዛል)።
- **ኢንተርኔት ሲኖር ብቻ፦** ጥያቄ ከመፈጠሩ በፊት (1) `connectivity_plus` እና (2) ግብዣውን **ከ server ብቻ** ማንበብ (8 ሰከንድ ገደብ)። ሁለቱም ካልተሳኩ ጥያቄ አይፈጠርም፣ መልእክት ይታያል። ያነበብነው የባለቤቱ ስም/ስልክ ወደ ማረጋገጫ ሳጥኑ ይሄዳል (በአንድ ጥያቄ 1 ንባብ)።
- ⚠️ ኢንተርኔት ቢኖርም ጥያቄው ዛሬም ወደ ባለቤቱ አይላክም (Task 6 · `O52`)። አፑ ተዘግቶ ማሳወቂያ = `O53` (የባለቤቱ ውሳኔ)።
- 🧪 ተጨማሪ ፈተና፦ ኢንተርኔት አጥፋ → 500 ላክ → "ኢንተርኔት የለም… ጥያቄው አልተላከም" ይውጣ፣ ካርድ አይፈጠር። ኢንተርኔት አብራ → ይሰራ። ካርዱ ከ10 ሰከንድ በኋላ ሳጥኑን ያሳይ።

---

<a id="o43"></a>
## `O43` — የሰራተኛ ገደብ በ Dashboard እና Home (2026-10-16)

**ምን ተሰራ (📋 ኮድ ብቻ — አልተሞከረም)፦** "ሌላ ሰራተኛ ጨምር" (የምዝገባው Dashboard) እና "ሰራተኛ ይመዝግቡ" (Home) ገደቡን አሁን ከ `EntitlementsService().current.maxEmployees` ያነባሉ፦ ነፃ **1** · ፕሪሚየም **2** · ጊዜው ያለፈ ፕሪሚየም **1**። የተሳሳቱት ቋሚዎች `_freePlanLimit = 2` / `_premiumPlanLimit = 4` ተወግደዋል። ከዚህ በፊት የድሮውን `PaymentLimitService().isPremium` (ሁሌም "አዎ" — `O49`) ይጠቀሙ ስለነበር ማንም እስከ 4 ሰራተኛ ይጨምር ነበር።

**ውሳኔ፦** የቀደመው AI ሁለት አማራጭ አቀረበ (ሀ `O43` ብቻ / ለ `O43`+`O49`)፤ ባለቤቱ "ካቆመበት ቀጥል" ብሎ የሚመከረውን **ሀ** ተከትያለሁ፣ እና PR #6 መጀመሪያ merge ተደርጓል (`82ca28e`)። `O49` ክፍት ነው፦ መወገዱ ፕሪሚየም ሱቆችን በ Home/Drawer/More/ባንኮች ላይ "ነፃ" ያሳይ ነበር።

**ፋይሎች፦** `lib/owner_screens/owner_dashboard/owner_dashboard_page.dart` · `lib/owner_screens/today_payments_page.dart`

**💎/🔴፦** ቋሚ ቁጥር የለም (ህግ 13)። አዲስ listener ወይም Firestore read የለም (`O44` session listener የያዘውን ዋጋ ያነባል)። Entitlements ካልተጫነ ነባሪው ነፃ (1) ነው = fail closed። D25 grandfather፦ ገደቡ "አዲስ ጨምር" ላይ ብቻ፤ ያለ ሰራተኛ አይወጣም። የባንክ ቺፖች (`today_payments_page.dart` `_limitService.isPremium`) አልተነኩም።

**🧪 የባለቤቱ ፈተና፦**
1. `flutter analyze`
2. ነፃ ሱቅ፣ 1 ሰራተኛ → Home → "ሰራተኛ ይመዝግቡ" → "1/1" ሳጥን ይውጣ
3. ሱቁን ፕሪሚየም አድርግ (`subscriptionTier = premium` + `premiumExpiresAt` የወደፊት ቀን) → 2ኛ ሰራተኛ መጨመር ይቻል፤ 3ኛ አይቻል
4. `premiumExpiresAt` ያለፈ ቀን → ገደቡ 1 (አዲስ መጨመር አይቻልም)። 2ኛው ሰራተኛ **ዛሬ ገና ይቆያል** — ባለቤቱ 2026-10-16 "2ኛው መውጣት አለበት" ብሎ ወሰነ፤ ያ `O54` ውስጥ ይሰራል (በዚህ PR አይደለም)
5. አዲስ ባለቤት በምዝገባው Dashboard ላይ 2ኛ ቦታ ለመጨመር ሲሞክር የፕሪሚየም ሳጥን ይውጣ

<a id="task4b"></a>
## Task 4 B — የባለቤቱ የዛሬ ቆጣሪ «N / ገደብ» (2026-11-12)

**ምን ተሰራ (📋 ኮድ ብቻ — አልተሞከረም፣ compile አልተደረገም)፦** በባለቤቱ ዋና ገጽ (Home፣ `today_payments_page.dart`) ላይ፣ ከስርዓት ማስጠንቀቂያው በታች እና ከ«የዛሬ የክፍያ መልዕክቶች» ካርድ በላይ፣ አንድ ነጭ መስመር ተጨመረ፦ «ዛሬ ለሰራተኛ የተላኩ ክፍያዎች   N / ገደብ»።
- **N** = `businesses/{id}/dailyCounters/offers` (አንድ ሰነድ፣ `Source.server`፣ query የለም)። ቀኑ የዛሬ UTC ቀን ካልሆነ ወይም ሰነዱ ከሌለ = 0። ሰነዱ የተበላሸ ከሆነ ወይም ማንበብ ካልተሳካ = «— / ገደብ  አልታወቀም» (በፍጹም የውሸት 0 አይደለም)።
- **ገደብ** = `Entitlements.dailyPaymentLimit` (Free 20 · Premium 50)፤ ቋሚ ቁጥር አልተጻፈም።
- N ≥ ገደብ → ቁጥሩ እና ድንበሩ ቀይ፣ «ሞልቷል»።
- የሚነበብበት ጊዜ፦ ገጹ ሲከፈት፣ ከሌላ app ሲመለስ፣ ወደ ታች ሲጎተት (refresh)፣ እና አዲስ ክፍያ/ሁኔታ ሲቀየር (የነበረው `OwnerLocalLedgerService.changes` ምልክት)።

**ሰራተኛው፦** አልተነካም → `O125` (ባለቤቱ «ሀ» መረጠ፤ rules አይላሉም)።

**ፋይሎች፦** ✏️ `lib/owner_screens/today_payments_page.dart` · 🆕 `test/task4b_shared_today_counter_test.dart`

**💎/🔴፦** ገደቡ ከ Entitlements ብቻ። catch ባዶ አይደለም (`debugPrint` + null = «አልታወቀም»)። Firestore rules፣ Kotlin፣ SQLite፣ sync፣ ገንዘብ አልተነኩም። የንባብ ወጪ፦ በአንድ ጊዜ 1 ሰነድ።

**✅ የተሮጠ፦** `dart format -o none` (ለሁለቱም ፋይሎች፣ ምንም አልቀየረም) · `git diff --check`። **📋 ያልተሮጠ፦** `flutter analyze`፣ `flutter test`፣ build፣ የስልክ ፈተና።

**🧪 የባለቤቱ ፈተና፦**
1. `flutter analyze` → 0 issues፤ `flutter test test/task4b_shared_today_counter_test.dart` → 4/4።
2. ነፃ ሱቅ፣ ዛሬ ምንም አልተላከም → Home → «0 / 20»።
3. ሰራተኛ ጥያቄ ይላክ፣ ደንበኛ ይክፈል፣ ክፍያው ለሰራተኛው ይድረስ → Home ወደ ታች ይጎትቱ → «1 / 20»።
4. ኢንተርኔት ያጥፉ → ወደ ታች ይጎትቱ → «— / 20  አልታወቀም»።
5. Premium ሱቅ → «N / 50»።
6. (አማራጭ) በ Firebase console `dailyCounters/offers` `count` = ገደቡ → «20 / 20  ሞልቷል» በቀይ።

<a id="o125"></a>
## O125 — የሰራተኛው የዛሬ ቆጣሪ «N / ገደብ» (2026-11-17)

**ባለቤቱ የወሰነው (2026-11-17)፦** O125 ተመረጠ · ጠባብ rules ለውጥ ተፈቀደ (ሰራተኛ ማንበብ ብቻ) · ቁጥሩ ካልታወቀ መላክ አይቆምም (ሰርቨሩ ገደቡን ያስከብራል) · ሰራተኛው ላይ Premium/«ያሳድጉ» **አይታይም** — ሙሉ ሲሆን «የዛሬውን ገደብ ጨርሰዋል። እባክዎ ባለቤቱን ያነጋግሩ።» · ያልተሳኩ ክፍያዎች አይቆጠሩም። ውሳኔ 3 አልተመለሰም → ያለው ንድፍ ቀረ (ሳጥኑ 3 ሲቀር ብቻ ይታያል)።

**ምን ተሰራ (📋 ኮድ ብቻ — አልተሮጠም)፦**
- `firestore.rules` → `match /dailyCounters/{counterId}`፦ `allow read` ወደ `allow get` + `allow list` ተከፈለ። ባለቤቱ እንደበፊቱ ሁለቱንም ይችላል። አዲስ `isCounterEmployee()`፦ የሰራተኛው profile የሚጠቁመው ግብዣ `accepted` · የራሱ uid · OTP ስልክ · **ይህ** ሱቅ · የዚህ ሱቅ ባለቤት ሲሆን ብቻ `offers` ሰነዱን `get`። list/create/update/delete ለሰራተኛ የለም። ሰነዱ `day` `count` `lastOfferId` `updatedAt` ብቻ ይዟል።
- `shared_transaction_service.dart`፦ `refreshSharedToday()` (አንድ `Source.server` get፣ 8 ሰከንድ timeout፣ uid/scope ከ await በፊትና በኋላ)፣ `sharedToday` (የዛሬ UTC ቀን + ተመሳሳይ ተጠቃሚ/ሱቅ ብቻ፤ ካልሆነ null)፣ `employeeDailyLimitState()` (null → ምንም፤ ≤3 ቀሪ → ማስጠንቀቂያ፤ ሞልቷል → ይቆማል)። Task 4 B `sharedTodayFromCounter` እንደገና ጥቅም ላይ ዋለ (አልተንቀሳቀሰም)።
- `employee_home_tab.dart`፦ ቆጣሪው ሲከፈት/ከሌላ app ሲመለስ/ወደ ታች ሲጎተት ይነበባል፤ «ላክ» ሲጫን **አዲስ** ይነበባል (የቆየ ዋጋ ለውሳኔ አይውልም)። Premium sheet እና «ያሳድጉ» ጽሁፍ ከሰራተኛው የገደብ መንገድ ወጥተዋል (`_openPremiumFlow`፣ `_isPremium` እና 2 imports ጥቅም ስለሌላቸው ተወግደዋል)፤ ቀላል `_showDailyLimitSheet` (እሺ ብቻ) ገብቷል። ገደቡ ከ `Entitlements` ነው።
- የቀደመው `PaymentLimitService` እና ያልተጠራው `addTransaction` **አልተነኩም**።

**ያልተሳኩ ክፍያዎች፦** ቆጣሪው የሚጨምረው offer በተሳካ ሁኔታ ሰርቨር ላይ ሲጻፍ **በአንድ commit ውስጥ ብቻ** ነው (`countsThisOffer`፣ `OfferPublisher.kt:64`)። ኢንተርኔት ጠፍቶ ወይም rules እምቢ ብለው ያልተላከ ክፍያ አይቆጠርም። ⚠️ የተላከ ግን ሰራተኛው ያልተቀበለው/ጊዜው ያለፈበት offer **ይቆጠራል** — ይህ ነባሩ ህግ ነው (RDP §8.7 #2)፤ አልተቀየረም።

**ግምገማ (1 ዙር, opus 5.5)፦** ከባድ ችግር አልተገኘም። ✅ ተቀበልኩ፦ (1) የአንድ ባለቤት 2ኛ ሱቅ ግብዣ ፈተና + ሌላ ሱቅ ቆጣሪ ፈተና ተጨመረ · (2) የድሮው ፈተና ርዕስ ተስተካከለ · (3) ገደቡ ከ server መልስ በኋላ ይነበባል። ❌ አልተቀበልኩም፦ `sharedTodayFromCounter`ን ከባለቤቱ ገጽ ማንቀሳቀስ — ህግ 3 (refactor የለም)።

**ፋይሎች፦** ✏️ `firestore.rules` · ✏️ `lib/employee_screens/shared_transaction_service.dart` · ✏️ `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · ✏️ `test/firestore_payment_requests/offers-rules.test.cjs` · 🆕 `test/o125_employee_daily_counter_test.dart`

**💎/🔴፦** ቋሚ ቁጥር የለም። listener የለም፤ ንባብ = 1 ሰነድ + rules ውስጥ ≤3 `get` (profile · connection · shop)። ባዶ catch የለም። ገንዘብ፣ Kotlin፣ SQLite፣ sync አልተነኩም።

**✅ የተሮጠ፦** `node --check` (rules ፈተና) · `git diff --check`። **📋 ያልተሮጠ፦** Firestore emulator (ባለቤቱ መመሪያ)፣ `dart format` (በዚህ ማሽን dart የለም)፣ `flutter analyze`/`test`፣ ስልክ።

**🧪 የባለቤቱ ፈተና (ግምገማ 2 ላይ ተስተካክሏል 2026-11-17 — የቀድሞዎቹን 8 ደረጃዎች ይተካል)፦**

> ⚠️ **ከመጀመርዎ በፊት ያንብቡ፦** ደረጃ 5–7 የሱቁን የዛሬ ቆጣሪ በእጅ ይቀይራሉ። **የሙከራ ሱቅ** ይጠቀሙ። እውነተኛ ሱቅ ከሆነ፦ (ሀ) ስራ በማይበዛበት ሰዓት ያድርጉት · (ለ) ከመቀየርዎ በፊት የ`day` እና `count` ዋጋዎችን ወረቀት ላይ ይጻፉ (ሰነዱ ከሌለ «የለም» ብለው ይጻፉ) · (ሐ) ፈተናው እንዳለቀ **ወዲያውኑ** ደረጃ 13ን ያድርጉ። `count` ገደቡ ላይ (20 ወይም 50) ከቀረ ሰርቨሩ እስከ **ጠዋቱ 3:00** ድረስ ማንኛውንም አዲስ ክፍያ ለሰራተኛው አያጋራም።

1. `cd test/firestore_payment_requests` → `npm install` → `npm test`። ✅ የሚጠበቀው፦ ስማቸው `O125:` የሚጀምሩ 2 ፈተናዎች pass። ⚠️ የ2026-11-15 PROGRESS ረድፍ በዚሁ ፎልደር ከO125 **በፊትም** 4 ውድቀቶች መዝግቧል (142/146)፤ እነሱ ዛሬም ቢታዩ የO125 አይደሉም። ስሙ `O125:` የሚጀምር ፈተና ከወደቀ ብቻ ችግር ነው።
2. `flutter analyze` → 0 errors · `flutter test test/o125_employee_daily_counter_test.dart` → **10/10** (6 የቀድሞ + 4 አዲስ የ«ከሌላ app ሲመለስ» ፈተናዎች)።
3. `firebase deploy --only firestore:rules` (**ከ APK በፊት**)። ℹ️ ይህ ከ`main` ገና ያልተሰራጩ ሌሎች የrules ለውጦችንም አብሮ ያሰራጫል (ለምሳሌ Issue #14 — PROGRESS 2026-11-15)።
4. ሰራተኛ Home፣ ቆጣሪው ከገደቡ ሩቅ ሲሆን (ነፃ ሱቅ ከ17 በታች · Premium ሱቅ ከ47 በታች) → ምንም ሳጥን የለም።
5. Firebase console → Firestore → `businesses` → የሱቁ ሰነድ → `dailyCounters` → `offers`፦ `day` = **20774** (ይህ 2026-11-17 ነው፤ ለሌላ ቀን 20774 + ከ2026-11-17 ወዲህ ያለፉ ቀናት፣ ለምሳሌ 2026-11-18 = 20775። ቀኑ በኢትዮጵያ ሰዓት **ጠዋት 3:00** ላይ ይቀየራል) · `count` = **17**። ሁለቱም **ሙሉ ቁጥር** ይሁኑ (`17` እንጂ `17.0` አይደለም፤ አይነቱ `number`)፤ አለበለዚያ app «ያልታወቀ» ብሎ ምንም አያሳይም። → Home ወደ ታች ይጎትቱ → ቢጫ «ዛሬ 3 ክፍያ ብቻ ይቀራል (17/20)»። «ላክ» → ቢጫ ማስጠንቀቂያ ከታች ይወጣል፣ ጥያቄው ግን ይሄዳል።
6. `count` = **20** → «ላክ» → ቀይ «የዛሬውን ገደብ ጨርሰዋል። እባክዎ ባለቤቱን ያነጋግሩ።»፣ ጥያቄው **አልተላከም**፣ Premium ቁልፍ የለም።
7. (Premium ሱቅ ካለ ብቻ፤ ከሌለ ይዝለሉ) `count` = **47** → ቢጫ «(47/50)» · `count` = **50** → «ላክ» ይቆማል።
8. **ከሌላ app ሲመለስ የሚደረገው ንባብ (ግምገማ 2 እርማት)፦** ስልኩን በ USB አገናኝተው app-ውን ከ VS Code ያስኪዱ (Debug Console ይታያል፤ ወይም `adb logcat` ውስጥ `O125 counter read` ይፈልጉ)።
   - ሀ. ሌላ app (ለምሳሌ ካልኩሌተር) ከፍተው **ከ5 ሰከንድ በፊት** ይመለሱ → አዲስ `O125 counter read` መስመር **አይታይም**።
   - ለ. ከ **1 ደቂቃ በላይ** ቆይተው ይመለሱ → **አንድ** `O125 counter read: ok` መስመር ይታያል።
   - ሐ. ወዲያውኑ (ከ1 ደቂቃ በፊት) እንደገና ለ10 ሰከንድ ወጥተው ይመለሱ → አዲስ መስመር **አይታይም**።
   - መ. «ላክ» ሲጫኑ ሁሌም አንድ `O125 counter read` መስመር ይታያል (ውሳኔው ሁሌም በአዲስ ቁጥር ነው)።
   - ሠ. Home ወደ ታች ሲጎትቱ አንድ መስመር ይታያል።
9. ኢንተርኔት ያጥፉ → ከ1 ደቂቃ በላይ ወደ ሌላ app ሄደው ይመለሱ → ሳጥን የለም (የውሸት 0 የለም)። «ላክ» → የቀድሞው መልዕክት «ኢንተርኔት የለም ወይም የባለቤቱ መረጃ አልተገኘም። ጥያቄው አልተላከም…»።
10. ደካማ ኔትወርክ (2G ወይም በጣም ደካማ ሲግናል) → «ላክ» → ቁልፉ እስከ ~8 ሰከንድ እየጫነ ሊቆይ ይችላል፤ ከዚያ ጥያቄው እንደተለመደው ይቀጥላል ወይም «ኢንተርኔት የለም» ይላል። app አይዘጋም፣ ሁለት ጥያቄ አይላክም።
11. sign-out → በሌላ ሰራተኛ ስልክ ቁጥር ይግቡ → የቀድሞው ሱቅ ሳጥን/ቁጥር **አይታይም**።
12. (አማራጭ) ሰራተኛን ማስወገድ — ⚠️ **ማስወገድ የመጨረሻ ነው**፤ ሰራተኛው እንዲመለስ **አዲስ ግብዣ** መላክና መቀበል ያስፈልጋል። **በሙከራ ሰራተኛ ብቻ** ያድርጉት → ሳጥን አይታይም፤ ሌሎች ነገሮች እንደበፊቱ። ℹ️ «ሳጥን የለም» ማለት rule እንደከለከለ አያረጋግጥም (app ቀድሞ ሊቆም ይችላል)፤ rule-ው የሚረጋገጠው በደረጃ 1 ነው (ፈተናው `cancelled` ይጠቀማል፤ ህጉ `accepted` ያልሆነውን ሁሉ ስለሚከለክል `removed`ም ይከለከላል — በኮድ ንባብ ብቻ የተረጋገጠ)።
13. **ፈተናው ሲያልቅ (ግዴታ)፦** `day` እና `count`ን ወደ ጻፉት የመጀመሪያ ዋጋ ይመልሱ። ሰነዱ ከፈተናው በፊት ካልነበረ፦ **አይሰርዙት** — `count` = 0 ያድርጉ (ቀጣዩ እውነተኛ ክፍያ 1 ሆኖ ይቆጠራል)። ከዚያ ባለቤቱ Home «N / ገደብ» ትክክለኛውን ቁጥር ማሳየቱን ያረጋግጡ።
