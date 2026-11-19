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

> ⚠️ **ግምገማ 4 (2026-11-18)፦** ከታች ያሉት የ«ንባብ» ደረጃዎች (8–13 እና `O125 counter read` የሚሉት) **ተተክተዋል** → [ግምገማ 4 ደረጃዎች](#o125-review4)። ቆጣሪው አሁን አዳማጭ ነው፤ `O125 counter read` የሚል መስመር ከእንግዲህ አይወጣም።

**🧪 የባለቤቱ ፈተና (ግምገማ 2 ላይ ተስተካክሏል 2026-11-17 — የቀድሞዎቹን 8 ደረጃዎች ይተካል)፦**

> ⚠️ **ከመጀመርዎ በፊት ያንብቡ (ግምገማ 2፣ GPT-6.1)፦** ደረጃ 5–7 እና 12 የሱቁን የዛሬ ቆጣሪ በእጅ ይቀይራሉ። **በሙከራ ሱቅ ብቻ** ያድርጉት — እውነተኛ ደንበኛ የማይከፍልበት፣ የሙከራ ባለቤትና የሙከራ ሰራተኛ ስልክ ያለው ሱቅ። **በእውነተኛ ሱቅ አያድርጉት**፦ በፈተናው መሃል እውነተኛ ክፍያ ቢገባ ቆጣሪው ይጨምራል፣ መልሰው ሲያስተካክሉት ያ ጭማሪ ይጠፋል፤ ቆጣሪው ገደቡ ላይ እያለ ደግሞ እውነተኛ ክፍያ ለሰራተኛው አይደርስም። የሙከራ ሱቅ ከሌለዎት ደረጃ 5–8፣ 11 እና 12ን ይዝለሉ (rules-ው በደረጃ 1 ይረጋገጣል) እና ይንገሩኝ።

1. **rules ፈተና — ከ`main` ጋር ያወዳድሩ፦** (ሀ) `git checkout main` → `cd test/firestore_payment_requests` → `npm install` → `npm test` → የወደቁትን ፈተናዎች ስም (✖ ያለባቸው መስመሮች) ይጻፉ። (ለ) `cd ../..` → `git checkout o125-counter-review-fixes` → `cd test/firestore_payment_requests` → `npm test` → ስማቸው `O125:` የሚጀምሩ 2 ፈተናዎች ✔ መሆን አለባቸው፣ የወደቁት ስሞች ደግሞ (ሀ) ላይ ከጻፉት ዝርዝር ጋር **አንድ አይነት** መሆን አለባቸው። አዲስ ስም ከወደቀ ወይም የተጻፈው ዝርዝር ከተለወጠ → **አቁመው ይንገሩኝ** (O125 ምክንያት ሊሆን ይችላል)። ℹ️ የ2026-11-15 PROGRESS ረድፍ በዚሁ ፎልደር 4 የቆዩ ውድቀቶችን መዝግቧል (142/146)፤ ስማቸው ግን አልተመዘገበም — ስለዚህ የሚታመነው የ(ሀ) ዝርዝር ነው።
2. `flutter analyze` → 0 errors · `flutter test test/o125_employee_daily_counter_test.dart` → **24/24** (6 የቀድሞ + 6 የ«ከሌላ app ሲመለስ» + 5 የ«ላክ» + 3 የ«ጥያቄ ከተፈጠረ በኋላ» + 4 የ«ቀኑ በሰርቨር ሰዓት» ፈተናዎች) · `flutter test test/task4b_shared_today_counter_test.dart` → ሁሉም pass (የባለቤቱ ገጽ አልተቀየረም)።
3. `firebase deploy --only firestore:rules` (**ከ APK በፊት**)። ℹ️ ይህ ከ`main` ገና ያልተሰራጩ ሌሎች የrules ለውጦችንም አብሮ ያሰራጫል (ለምሳሌ Issue #14 — PROGRESS 2026-11-15)።
4. ሰራተኛ Home፣ ቆጣሪው ከገደቡ ሩቅ ሲሆን (ነፃ ሱቅ ከ17 በታች · Premium ሱቅ ከ47 በታች) → ምንም ሳጥን የለም።
5. Firebase console → Firestore → `businesses` → የሱቁ ሰነድ → `dailyCounters` → `offers`፦ `day` = **20774** (ይህ 2026-11-17 ነው፤ ለሌላ ቀን 20774 + ከ2026-11-17 ወዲህ ያለፉ ቀናት፣ ለምሳሌ 2026-11-18 = 20775። ቀኑ **ሌሊት 9 ሰዓት በኢትዮጵያ አቆጣጠር (3:00 AM)** ላይ ይቀየራል) · `count` = **17**። ሁለቱም **ሙሉ ቁጥር** ይሁኑ (`17` እንጂ `17.0` አይደለም፤ አይነቱ `number`)፤ አለበለዚያ app «ያልታወቀ» ብሎ ምንም አያሳይም። → Home ወደ ታች ይጎትቱ → ቢጫ «ዛሬ 3 ክፍያ ብቻ ይቀራል (17/20)»። «ላክ» → ቢጫ ማስጠንቀቂያ ከታች ይወጣል፣ ጥያቄው ግን ይሄዳል። (አማራጭ፣ ግምገማ 3) ቢጫው ማስጠንቀቂያ ተከፍቶ እያለ የሙከራ ክፍያ ቢደርስ «ክፍያ መጣ» መስኮቱ **አይከፈትም**፤ «እሺ» ሲጫኑ ወዲያውኑ (ከ1 ሰከንድ በታች) ይከፈታል።
6. `count` = **20** → «ላክ» → ቀይ «የዛሬውን ገደብ ጨርሰዋል። እባክዎ ባለቤቱን ያነጋግሩ።»፣ ጥያቄው **አልተላከም**፣ Premium ቁልፍ የለም።
7. (Premium ሱቅ ካለ ብቻ፤ ከሌለ ይዝለሉ) `count` = **47** → ቢጫ «(47/50)» · `count` = **50** → «ላክ» ይቆማል።
8. **ንባቡ መቼ እንደሚደረግ (ግምገማ 3)፦** ስልኩን በ USB አገናኝተው app-ውን ከ VS Code ያስኪዱ (Debug Console ይታያል፤ ወይም `adb logcat` ውስጥ `O125 counter read` ይፈልጉ)። መጀመሪያ `count` = **10** (ከገደቡ ሩቅ) ያድርጉ፣ Home ወደ ታች ይጎትቱ፣ ከዚያ፦
   - ሀ. ሌላ app (ለምሳሌ ካልኩሌተር) ከፍተው **ከ5 ሰከንድ በፊት** ይመለሱ → አዲስ `O125 counter read` መስመር **አይታይም**።
   - ለ. ለ1–4 ደቂቃ ወጥተው ይመለሱ → መስመር **አይታይም** (ከገደቡ ሩቅ ሲሆን ክፍተቱ 5 ደቂቃ ነው)። ከ **5 ደቂቃ በላይ** ቆይተው ይመለሱ → **አንድ** `O125 counter read: ok` መስመር።
   - ሐ. ንባቡ ከተደረገ 1 ደቂቃ ሳይሞላ «ላክ» → **ምንም መስመር የለም**፣ ካርዱ ወዲያውኑ ይታያል። ከ1 ደቂቃ በኋላ ሌላ «ላክ» → ካርዱ ወዲያውኑ ይታያል፣ **ከዚያ በኋላ** አንድ መስመር በጀርባ ይታያል። (አንድ ሰራተኛ በአንድ ጊዜ ከ3 በላይ ጥያቄ መያዝ ስለማይችል ካርዶቹን ሰርዘው ይቀጥሉ።)
   - መ. `count` = **15** (5 ቦታ ቀርቷል) → ወደ ታች ይጎትቱ → «ላክ» → **አንድ** መስመር ከካርዱ **በፊት** (ቢበዛ 2 ሰከንድ)። ከ1 ደቂቃ በፊት ወጥተው ሲመለሱ መስመር የለም፤ ከ1 ደቂቃ በላይ ቆይተው ሲመለሱ አንድ መስመር (ቅርብ ሲሆን ክፍተቱ 1 ደቂቃ ነው)።
   - ሠ. ወደ ታች መጎተት → የሚሽከረከረው ምልክት ቆጣሪውን አይጠብቅም፤ አንድ መስመር ይታያል (ንባብ እየሄደ ከሆነ ሁለተኛ አይጀመርም)።
   - ረ. ኢንተርኔት አጥፍተው ከ1 ደቂቃ በላይ ወጥተው ይመለሱ → አንድ `O125 counter read: unknown` መስመር። ወዲያውኑ (ከ1 ደቂቃ በፊት) እንደገና ወጥተው ቢመለሱ → **አዲስ መስመር የለም** (ያልተሳካ ንባብም ለ1 ደቂቃ አይደገምም)።
9. **ኢንተርኔት ሲጠፋ (ግምገማ 3)፦** `count` = 17 ሆኖ ቢጫው ሳጥን «(17/20)» እየታየ ኢንተርኔት ያጥፉ → ከ1 ደቂቃ በላይ ወደ ሌላ app ሄደው ይመለሱ → ቢጫው ሳጥን **አይጠፋም** (የዛሬው የታወቀ ቁጥር ይቆያል፤ የውሸት 0 አይደለም)። app-ውን ከ Recent apps ሙሉ በሙሉ ዘግተው ኢንተርኔት ሳይኖር ቢከፍቱት → ሳጥን የለም (ቁጥሩ ዛሬ በዚህ ክፍለ ጊዜ አልታወቀም)። «ላክ» → የቀድሞው መልዕክት «ኢንተርኔት የለም ወይም የባለቤቱ መረጃ አልተገኘም። ጥያቄው አልተላከም…»።
10. **ደካማ ኔትወርክ (2G ወይም በጣም ደካማ ሲግናል፤ ግምገማ 3)፦** «ላክ» → ከገደቡ ሩቅ ሲሆን (ከ5 በላይ ቦታ፣ ቁጥሩ ከ10 ደቂቃ ያልበለጠ) ቆጣሪው **ምንም አያስጠብቅም** (ከ`main` ጋር አንድ)። 5 ወይም ከዚያ በታች ሲቀር፣ ቁጥሩ ሳይታወቅ ወይም ከ10 ደቂቃ በላይ ካረጀ **ቢበዛ 2 ሰከንድ** ተጨማሪ ሊቆይ ይችላል፤ መልስ ካልመጣ ጥያቄው **አይቆምም**። app አይዘጋም፣ ሁለት ጥያቄ አይላክም።
11. **የ«ላክ» ፍጥነት ከ`main` ጋር (ግምገማ 3፣ በሙከራ ሱቅ)፦** (ሀ) ከ`main` APK ገንብተው በሰራተኛው ስልክ ይጫኑ። `count` ከገደቡ ሩቅ (ለምሳሌ 10) ይሁን፤ app-ውን ከከፈቱ በኋላ Home ላይ 10 ሰከንድ ይጠብቁ። **ጥሩ ኔትወርክ** ላይ 5 ጊዜ «ላክ» → በሌላ ስልክ stopwatch ከመጫኑ እስከ ካርዱ መታየት ይለኩ፣ 5ቱን ቁጥሮች ይጻፉ (ከእያንዳንዱ በኋላ ካርዱን ይሰርዙ)። ከዚያ **ደካማ ኔትወርክ** ላይ 5 ጊዜ። (ለ) ከ`o125-counter-review-fixes` APK ገንብተው ተመሳሳዩን 10 ልኬት ያድርጉ። ✅ የሚጠበቀው፦ ልዩነት የለም (በእጅ stopwatch ±0.5 ሰከንድ ይሳሳታል — ግምት፤ በኮድ ንባብ ሩቅ ሲሆን ምንም የኔትወርክ ጥሪ አልተጨመረም)። ℹ️ 5 ወይም ከዚያ በታች ሲቀር (`count` = 15) branch ላይ በደካማ ኔትወርክ ቢበዛ 2 ሰከንድ ሊጨምር ይችላል — ይህ የተፈቀደው ነው (ደንብ 1ለ)። ከmain ልዩነት ሩቅ ሆኖ ከታየ አቁመው ይንገሩኝ።
12. **የስልክ ቀን ስህተት (ግምገማ 2፣ GPT-6.1)፦** በሙከራ ሱቁ ቆጣሪ `day` = ትናንት (ለምሳሌ 20773)፣ `count` = 20 ያድርጉ። በሰራተኛው ስልክ Settings → Date & time → «Automatic» ያጥፉ፣ ቀኑን **ትናንት** ያድርጉ → app-ውን ኢንተርኔት እያለ ይክፈቱ → Home ወደ ታች ይጎትቱ → **ቀይ ሳጥን የለም**፣ «ላክ» **አይቆምም** (ሰርቨሩ አዲስ ቀን ስለሆነ ይፈቅዳል)። ከዚያ `day` = ዛሬ (20774)፣ `count` = 20 → **Home ወደ ታች ይጎትቱ** (አዲሱን ቁጥር እንዲያነብ) → «ላክ» → **ይቆማል** (የስልኩ ቀን ቢሳሳትም)። ሲጨርሱ «Automatic» ቀን/ሰዓት መልሰው ያብሩ።
13. sign-out → በሌላ ሰራተኛ ስልክ ቁጥር ይግቡ → የቀድሞው ሱቅ ሳጥን/ቁጥር **አይታይም**።
14. (አማራጭ) ሰራተኛን ማስወገድ — ⚠️ **ማስወገድ የመጨረሻ ነው**፤ ሰራተኛው እንዲመለስ **አዲስ ግብዣ** መላክና መቀበል ያስፈልጋል። **በሙከራ ሰራተኛ ብቻ** ያድርጉት → ሳጥን አይታይም፤ ሌሎች ነገሮች እንደበፊቱ። ℹ️ «ሳጥን የለም» ማለት rule እንደከለከለ አያረጋግጥም (app ቀድሞ ሊቆም ይችላል)፤ rule-ው የሚረጋገጠው በደረጃ 1 ነው (ፈተናው `cancelled` ይጠቀማል፤ ህጉ `accepted` ያልሆነውን ሁሉ ስለሚከለክል `removed`ም ይከለከላል — በኮድ ንባብ ብቻ የተረጋገጠ)።
15. **ፈተናው ሲያልቅ (ግዴታ)፦** የሙከራ ሱቁ ቆጣሪ `count` = 0 ያድርጉ (ሰነዱን **አይሰርዙት**)፤ የሰራተኛው ስልክ ቀን/ሰዓት «Automatic» መሆኑን ያረጋግጡ።

<a id="o125-review2"></a>
### O125 — ግምገማ 2 እና እርማቶች (2026-11-17፤ ባለቤቱ «ፈቅጃለሁ» — ቆጣሪው ብቻ)

**የተስተካከለ (📋 ኮድ ብቻ — አልተሮጠም፤ branch `o125-counter-review-fixes`)፦**
1. **ከሌላ app ሲመለስ የሚደረግ ንባብ ተገደበ (Spark ኮታ)፦** ቢያንስ 5 ሰከንድ ርቆ ከቆየ **እና** የመጨረሻው ጥሩ መልስ 60 ሰከንድ ካለፈው ብቻ (`shouldReadSharedTodayOnResume`)። ሲከፈት · ሲመለስ · ሲጎተት በአንድ ጊዜ ቢደርሱ አንድ ንባብ ይጋራሉ። «ላክ» **እንደበፊቱ** ሁሌም አዲስ ያነባል — ማቆም የሚደረገው እዚያ ብቻ ነው።
2. **የቀኑ ቁጥር ከሰርቨር ጋር ከተስተካከለው ሰዓት ብቻ (GPT-6.1 ግኝት 1)፦** በፊት የስልኩ ቀን ትናንት ከሆነ (ወይም ወደ ድሮ ዓመት ከተመለሰ) app የትናንቱን 20/20 «የዛሬ» ብሎ ቀኑን ሙሉ «ላክ»ን ያቆም ነበር — ሰርቨሩ ግን አዲስ ቀን ስለሆነ ይፈቅድ ነበር። አሁን ቀኑ የሚወሰደው ከ`RequestClock` (በሰርቨር ሰዓት የተስተካከለው፣ Firestore read የማይፈጅ) ብቻ ነው (`counterUtcDay`)። ሰዓቱ ገና ካልታመነ ቁጥሩ «ያልታወቀ» ነው → አይቆምም፣ ሳጥን የለም፣ read አይወጣም (ውሳኔ 2)።
3. **ለስልክ ፈተና አንድ log መስመር**፦ `O125 counter read: ok` / `unknown` / `skipped (time not trusted)` — ቁጥር፣ መለያ ወይም ስም የለውም።
4. **የስልክ ፈተና ደረጃዎች (ከላይ 1–14)፦** በሙከራ ሱቅ ብቻ · የrules ፈተና ውድቀቶችን ከ`main` ጋር በስም ማወዳደር · `day` = 20774 · ማስወገድ የመጨረሻ ነው · Premium / sign-out / 2G / የስልክ ቀን ደረጃዎች · ሲያልቅ `count` = 0።
5. **+8 Dart ፈተናዎች** (ጠቅላላ 14)፦ የ«ሲመለስ» ደንብ 4 · የ«ቀኑ በሰርቨር ሰዓት» 4።

**ያልተነኩ፦** `firestore.rules` · Kotlin · SQLite · matching · offer/claim · ክፍያ ማረጋገጫ · ወረፋ · የoffers resume refresh · የባለቤቱ ገጽ · ገንዘብ። ጽሁፎቹ (ውሳኔ 3) አልተቀየሩም።

**ውጭ ግምገማ (ባለቤቱ የጠየቀው)፦**
- **Gemini 4 Argon** (Gemini 4 Carbon በመድረኩ የለም)፦ «merge» አለ፤ ግን ፋይሎቹን ከቀድሞው `main` አነበበ (branch-ውን checkout አላደረገም) → በኮዱ የሌሉ ስሞችን ጠቀሰ (`_refreshSharedTodayCoalesced`, `_sharedTodayAt`, `counter_read`)፣ «`removed` እና የተሰረዘ connection ተፈትነዋል» አለ (አልተፈተኑም)። ስለዚህ ድምዳሜው **አልተመካበትም**። ግኝቶቹ፦ (ሀ) የስልክ ሰዓት ወደፊት → ✅ ከላይ 2 ተሸፍኗል · (ለ) ክፍያ ሲረጋገጥ (`_applyServerConfirm`) ሳጥኑ አይታደስም → ❌ አያስፈልግም (የማረጋገጫ ኮድ አይነካም፤ «ላክ» ሁሌም አዲስ ያነባል) · (ሐ) የPROGRESS የላይኛው ሳጥን ያረጀ ነው → ❌ ከወሰን ውጭ (ከO125 በፊትም የነበረ)።
- **GPT-6.1 Sol** («GPT 6.1 Astra» የለም፤ ተመሳሳዩ 6.1)፦ branch `a346183` checkout አድርጎ አነበበ፤ «merge after fixes»። ✅ 1 የስልክ ቀን → ከላይ 2 · ✅ 2 በእውነተኛ ሱቅ መፈተን ቆጣሪውን ያበላሻል → የሙከራ ሱቅ ግዴታ · ✅ 3 ደረጃ 1 አዲስ ውድቀትን ሊደብቅ ይችላል → ከ`main` ጋር ማወዳደር · ⏳ 4 `O128` (HIGH) → የራሱ ታስክ (ተመዝግቧል)።

**የቀሩ (አልተሰሩም — ባለቤቱ ከፈቀደ ብቻ)፦** 🟢 «ላክ» በ2G እስከ 8 ሰከንድ ይዘገያል · 🟢 `premiumExpiresAt` የሌለው Premium ሱቅ በapp 20 ይታያል (ከ`O128` ጋር ይያያዛል) · 🟢 ገደቡ ሲሞላ ወደ ክፍት offer የሚጨመር ጥያቄም ይቆማል (በጣም ብርቅ) · 🟢 እንግሊዝኛ «1 payments» · 🟢 ንባብ ሲከሽፍ የታወቀው ቁጥር ይጠፋል · 🟢 rules ፈተና ለ`removed`፣ ለተሰረዘ connection እና ለውሸት connection መጻፍ የለም · 🟢 የባለቤቱ Home ቆጣሪ አሁንም የስልኩን ቀን ይጠቀማል (ማሳያ ብቻ፣ አያቆምም) · ℹ️ 60 ሰከንዱ፦ ሰራተኛው ለ12 ሰዓት በየደቂቃው ቢወጣና ቢመለስ ≈ 2,880 read/ቀን (GPT ግምት) — ባለቤቱ ቢፈልግ ወደ 5 ደቂቃ ሊቀየር ይችላል · ❓ ውሳኔ፦ የተላከ ግን ሰራተኛው ያልወሰደው offer ይቆጠር? (አሁን ይቆጠራል፤ RDP §8.7 #2)

**ፋይሎች (ግምገማ 2)፦** ✏️ `lib/employee_screens/shared_transaction_service.dart` · ✏️ `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · ✏️ `test/o125_employee_daily_counter_test.dart` · ✏️ `.kiro/work/STEP4-TASK4.md` · ✏️ `.kiro/work/SIDE_TASKS.md` (O125 ሁኔታ + 🆕 `O128`) · ✏️ `.kiro/PROGRESS.md` · ✏️ `.kiro/GLOSSARY.md`

**✅ የተሮጠ፦** `git diff --check` · `node --check` (የrules ፈተና ፋይል፣ አልተቀየረም)። **📋 ያልተሮጠ፦** `dart format` (dart የለም) · `flutter analyze`/`test` · emulator · ስልክ።

<a id="o125-review3"></a>
### O125 — ግምገማ 3 (2026-11-17፤ ባለቤቱ፦ «ቆጣሪው «ላክ»ን አያዘግይ፣ ተደጋጋሚ ንባብ አይኑር»)

**ግብ፦** ከ«ላክ» እስከ ካርዱ መታየት ያለው ጊዜ ከ`main` (`563a9ce`) ጋር አንድ ይሁን። **ወሰን፦** ቆጣሪው ብቻ — rules፣ Kotlin፣ matching፣ offer/claim አልተነኩም። ⚠️ **ይህ branch `firestore.rules`ን ይቀይራል** (ከ`e7ba808` ጀምሮ፦ `isCounterEmployee`፣ `allow get`/`allow list`)፤ ግምገማ 3 ራሱ rules አልነካም።

| # | ምን ተሰራ (📋 ኮድ ብቻ) | `ፋይል:መስመር` | ፈተና | የስልክ ደረጃ |
|---|---|---|---|---|
| 1 ሀ–ሐ | «ላክ»፦ ቁጥሩ ታውቆ ≤10 ደቂቃ ከሆነና ከ5 በላይ ቦታ ከቀረ → ንባብ የለም፣ መጠበቅ የለም። አለበለዚያ አንድ አዲስ ንባብ፣ ቢበዛ 2 ሰከንድ፤ መልስ ከሌለ = ያልታወቀ = አይቆምም። «ሞልቷል» የሚወሰነው ከአዲስ ንባብ ብቻ | `shared_transaction_service.dart:70` (`submitCounterStep`) · `employee_home_tab.dart:2341`, `:2445-2455` | `what «ላክ» does with the counter` (5) | 8ሐ · 8መ · 10 · 11 |
| 1 መ | ጥያቄው ከተፈጠረ (ካርዱ ከታየ) በኋላ፣ የመጨረሻው ሙከራ ከ60 ሰከንድ በላይ ከሆነ አንድ ንባብ በጀርባ | `shared_transaction_service.dart:87` · `employee_home_tab.dart:2660-2664` | `read after a request is created` (3) | 8ሐ |
| 2 | አንድ ንባብ ብቻ በአንድ ጊዜ፤ «ላክ»ም እየሄደ ያለውን ይጋራል (ቢበዛ 2 ሰከንድ ይጠብቃል) | `shared_transaction_service.dart:260-274` | የንጹህ ፈተና የለም (Firebase ይፈልጋል) | 8ሠ · 8መ |
| 3 | ያልተሳካ ንባብ የዛሬውን ጥሩ ቁጥር አያጠፋም፤ ዕድሜው ብቻ ይጨምራል | `shared_transaction_service.dart:337-346` | የንጹህ ፈተና የለም | 9 |
| 4 | የመመለሻ ክፍተቱ ከመጨረሻው **ሙከራ** ይቆጠራል (ያልተሳካውም) | `shared_transaction_service.dart:229`, `:332-335` · `employee_home_tab.dart:268-276` | `read on return to the app` → unknown | 8ረ |
| 5 | ከ5 በላይ ቦታ → 5 ደቂቃ፤ 5 ወይም ከዚያ በታች / ያልታወቀ → 1 ደቂቃ | `shared_transaction_service.dart:42-55` | `read on return to the app` (6) | 8ለ · 8መ |
| 6 | ወደ ታች መጎተት ቆጣሪውን አይጠብቅም | `employee_home_tab.dart:2049` | — | 8ሠ |
| 7 | የገደብ sheet ሲዘጋ «ክፍያ መጣ» መስኮቱ ወዲያውኑ ይሞከራል (`_scheduleAutoOpen`)። ℹ️ ticker-ው (`_tick` → `_maybeAutoOpenOffer`) ቀድሞም በየሰከንዱ ይሞክራል፤ ስለዚህ ጥቅሙ ≤1 ሰከንድ → ≈0.3 ሰከንድ ብቻ ነው። sheet ተከፍቶ እስካለ ድረስ መስኮቱ አይከፈትም — sheet-ውን በ«ላክ» ጊዜ ማስቀረት የUI ለውጥ ስለሆነ **የባለቤቱ ውሳኔ ይጠበቃል** | `employee_home_tab.dart:2164-2166` | — | 5 (አማራጭ) |
| 8 | ደረጃ 8፣ 9፣ 10 ተቀየሩ · አዲስ ደረጃ 11 (ፍጥነት ከ`main` ጋር) · ደረጃ 12 ከ«ላክ» በፊት መጎተት · «ሌሊት 9 ሰዓት በኢትዮጵያ አቆጣጠር (3:00 AM)» | ይህ ፋይል | — | 1–15 |

**ፍጥነት (በኮድ ንባብ፤ አልተለካም)፦** ከገደቡ ሩቅ ሲሆን «ላክ» ላይ የተጨመረው አንድ ንጹህ ስሌት ብቻ ነው (የኔትወርክ ጥሪ የለም) → ከ`main` ጋር አንድ መሆን አለበት (ደረጃ 11 ያረጋግጣል)። ቅርብ ሲሆን / ያልታወቀ ሲሆን (ለምሳሌ app ከተከፈተ በኋላ የመጀመሪያው «ላክ»፣ የመክፈቻ ንባብ ገና ካላለቀ) ቢበዛ +2 ሰከንድ።

**ንባቦች (ግምት፤ አልተለካም)፦** አንድ ንባብ ≈ 4 Firestore reads (ቆጣሪው + rules ውስጥ 3)። ከሌላ app መመለስ፦ ሩቅ ሲሆን በሰዓት ቢበዛ 12 ንባብ፣ ቅርብ ሲሆን ቢበዛ 60 (ይህ የሚሆነው በቀኑ መጨረሻ ብቻ ነው)። «ላክ» ሩቅ ሲሆን 0፤ ከጥያቄ በኋላ ቢበዛ በደቂቃ 1። መጎተት ገደብ የለውም (ባለቤቱ አልጠየቀም)፤ ግን እየሄደ ያለውን ንባብ ይጋራል።

**የታወቀ ልዋጭ (trade-off) — ደንብ 1ሀ፦** ቁጥሩ ሩቅ ሆኖ ከታወቀ ለ10 ደቂቃ «ላክ» አያነብም። በዚያ ጊዜ ውስጥ ቆጣሪው ከ6 በላይ ቢጨምር (ለምሳሌ Premium ሱቅ 2 ሰራተኛ ስራ ሲበዛ)፣ «ላክ» አይቆምም — ሰርቨሩ ገደቡን ይጠብቃል (ውሳኔ 2)፤ ከጥያቄው በኋላ ያለው የጀርባ ንባብ ቁጥሩን ያድሳል።

**ግምገማ፦** Fable 5.2 አልተጠቀምኩም — ባለቤቱ «ከብዶኛል ወይም ርዳታ ስትፈልግ» ብሎ ስለገደበው፣ እና ለውጡ ንጹህ functions + አንድ የጋራ ንባብ ብቻ ስለሆነ። ባለቤቱ ከፈለገ ሊደረግ ይችላል።

**ፋይሎች (ግምገማ 3)፦** ✏️ `lib/employee_screens/shared_transaction_service.dart` · ✏️ `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · ✏️ `test/o125_employee_daily_counter_test.dart` (24 ፈተናዎች) · ✏️ ይህ ፋይል · ✏️ `.kiro/work/SIDE_TASKS.md` · ✏️ `.kiro/PROGRESS.md` · ✏️ `.kiro/GLOSSARY.md`

**✅ የተሮጠ፦** `git diff --check` · `node --check`። **📋 ያልተሮጠ፦** `dart format` (dart የለም) · `flutter analyze`/`test` · emulator · ስልክ · የፍጥነት ልኬት።

<a id="o125-review4"></a>
### O125 — ግምገማ 4 (2026-11-18፤ ባለቤቱ፦ «አዲስ ነገር ሲኖር ብቻ ይነበብ» + የ20/20 ጽሁፍ)

**የባለቤቱ ጥያቄ (ቃሉ)፦** «ከላይ ወደታች በጎተትኩት ቁጥር ይነበባል … ምንም አዲስ ነገር ባይኖርም … ሰራተኛውም ላይ ሆነ ባለቤቱ ላይ መሆን ያለበት ግን አዲስ ነገር ብቻ ሲኖር እንዲነበብ» · «ባክግራውንድ ወጥቼም ብገባ ወይም እዛውም ብቆይ አዲስ ነገር ከሌለ ባያነብስ» · የ20/20 ጽሁፍ፦ «ዛሬ 20/20 … ገደብዎን ጨርሰዋል እባክዎ እስከነገ ይጠብቁ አለበለዚያም የንግዱን ባለቤት ወደ ፕሪሚየም እንዲያሳድግ ያነጋግሩ»። ባለቤቱ «አሁን ጀምር … በባለሙያ እይታህ ስራቸው … ሳታስገመግም በራስህ ሰርተህ ጨርስ» ብሏል።

**ወሰን፦** ቆጣሪው ብቻ (ሰራተኛ Home + ባለቤት Home)። `firestore.rules`፣ Kotlin፣ SQLite፣ matching፣ offer/claim፣ ክፍያ ማረጋገጫ **አልተነኩም**። Branch `o125-counter-on-change` (በ`o125-counter-review-fixes` `f971c6b` ላይ፤ `main` = `563a9ce`)።

**ዋናው ለውጥ — ንባብ → አዳማጭ (listener)፦** እስከ ግምገማ 3 ድረስ app-ው ቆጣሪውን «ሄዶ ይጠይቅ» ነበር (ሲከፈት፣ ሲመለስ፣ ሲጎተት፣ «ላክ» ላይ)፤ ጥያቄው አዲስ ነገር ባይኖርም ንባብ ይበላል። አሁን በአንድ ሰነድ (`businesses/{ሱቅ}/dailyCounters/offers`) ላይ **አንድ አዳማጭ** አለ፦ ሰርቨሩ ሰነዱን አንድ ጊዜ ይልካል፣ ከዚያ **ቁጥሩ ሲቀየር ብቻ** እንደገና ይልካል። ይህ ክፍያ ሲመጣ ካርዱን ከሚያዘምነው ጋር አንድ አይነት ዘዴ ነው (`OfferService`፣ `EntitlementsService` ቀድሞም እንዲሁ ይሰራሉ)።

| # | ምን ተሰራ (📋 ኮድ ብቻ) | `ፋይል:መስመር` | ፈተና | የስልክ ደረጃ |
|---|---|---|---|---|
| 1 | ሰራተኛ፦ አንድ አዳማጭ፤ ሲከፈት ይጀምራል፣ Home ሲዘጋ/ሲወጡ/ሱቅ ሲቀየር ይቆማል። የሰርቨር መልስ ብቻ ይወሰዳል (cache አይወሰድም) | `shared_transaction_service.dart:247` (`startSharedTodayListening`) · `:296` · `:303` · `:320` | የንጹህ ፈተና የለም (Firebase ይፈልጋል) | 5 · 6 · 13 |
| 2 | ወደ ታች መጎተት፣ ከሌላ app መመለስ፣ «ላክ»፦ **ንባብ የለም**። አዳማጩ ካልተያያዘ ብቻ እንደገና ይጀመራል (ቀድሞ ከወደቀ)፤ ከውድቀት በኋላ 60 ሰከንድ ሳይሞላ አይሞከርም | `today_payments_page.dart:1546` (`counterListenerMayStart`) · `employee_home_tab.dart:269`, `:2047`, `:2441` | `when the counter listener may start` (4) | 7 · 8 · 9 |
| 3 | «ላክ» **ምንም አይጠብቅም** (የ2 ሰከንዱ መጠበቅም ወጥቷል)፦ አዳማጩ የያዘውን ቁጥር ይጠቀማል። ያልታወቀ = አይቆምም (ውሳኔ 2 አልተቀየረም) | `employee_home_tab.dart:2434-2442` | — | 10 · 11 |
| 4 | የቀን ለውጥ ያለ ንባብ፦ የተያዘው ሰነድ የትናንት ከሆነ ቁጥሩ 0 ተብሎ ይነበባል (ቀኑ በታመነ ሰዓት፣ ቁጥሩ በተጠየቀ ቁጥር) | `shared_transaction_service.dart:200` (`sharedTodayOn`) | `a kept document of an older day = 0 used` · `no document yet …` | — |
| 5 | ባለቤት Home፦ ያው አዳማጭ። በፊት ሲከፈት + ሲመለስ + ሲጎተት + **በእያንዳንዱ የledger ምልክት** ያነብ ነበር፤ አሁን ሲቀየር ብቻ | `today_payments_page.dart:293`, `:336`, `:375`, `:417`, `:520` | `task4b_shared_today_counter_test.dart` (አልተቀየረም) | 14 · 15 |
| 6 | የ20/20 ጽሁፍ (ባለቤቱ 2026-11-18)፦ ርዕስ «የዛሬው ገደብ ሞልቷል» → «ዛሬ 20/20» → «ገደብዎን ጨርሰዋል። እባክዎ እስከ ነገ ይጠብቁ፤ አለበለዚያም የንግዱን ባለቤት ወደ ፕሪሚየም እንዲያሳድግ ያነጋግሩ።» Premium ሱቅ (50/50) ላይ ሁለተኛው አማራጭ **አይታይም** («…እባክዎ እስከ ነገ ይጠብቁ።») — ቀድሞውኑ Premium ስለሆነ። ጽሁፍ ብቻ ነው፤ የPremium ቁልፍ/ገጽ የለም | `shared_transaction_service.dart:37` (`employeeDailyLimitFullBody`) · `employee_home_tab.dart:2087-2165` | `what the employee reads when the limit is full` (3) | 12 |
| 7 | የወጡ (ከእንግዲህ አያስፈልጉም)፦ `refreshSharedToday`፣ `submitCounterStep`፣ `shouldReadSharedTodayOnResume`፣ `shouldReadSharedTodayAfterRequest`፣ የ8/2 ሰከንድ timeout፣ የ5 ደቂቃ/1 ደቂቃ/10 ደቂቃ ገደቦች እና 14 ፈተናዎቻቸው | — | ጠቅላላ አሁን 19 | — |

**«ሞልቷል» ከተያዘ ቁጥር መወሰን ለምን ደህና ነው (ግምገማ 3 «ከአዲስ ንባብ ብቻ» ይል ነበር)፦** (1) ቁጥሩ በአንድ ቀን ውስጥ ወደ ላይ ብቻ ይሄዳል — ቆጣሪው የሚጻፈው ከአዲስ offer ጋር በአንድ commit ብቻ ነው፣ በ+1 (`firestore.rules:1067-1074` `countsThisOffer`፣ `:1436-1445`)፤ ስለዚህ አንዴ የሞላ ዛሬ አይጎድልም። (2) ቀኑ ሁሌም በታመነ ሰዓት ይመዘናል (ደረጃ 4)። (3) ገደቡ (20/50) በተጠየቀ ቁጥር ከ`Entitlements` ይነበባል፤ ሱቁ Premium ከሆነ ወዲያውኑ ይከፈታል። (4) አዳማጩ የያዘው ቁጥር የሰርቨሩ የመጨረሻ መልስ ነው — ከ«ላክ» ጊዜ ንባብ አያንስም፦ ጥያቄው የሚላከው ደንበኛው **ከመክፈሉ በፊት** ስለሆነ፣ የ«ላክ» ጊዜ ንባብም ቢሆን ከዚያ በኋላ የሚመጡ ክፍያዎችን አያውቅም። ያልሞላ የመሰለ ግን በእውነት የሞላ ከሆነ → እንደበፊቱ ሰርቨሩ ያስከብራል።

**ንባቦች (ግምት፤ አልተለካም)፦** አዳማጩ ሲጀምር ≈ 4 reads ለሰራተኛ (ሰነዱ 1 + rules 3)፣ ≈ 2 ለባለቤት፤ ከዚያ **በአንድ ለውጥ 1 read** በአንድ ስልክ። ቆጣሪው በቀን ቢበዛ ገደቡን ያህል ጊዜ ብቻ ስለሚቀየር (20/50)፣ አንድ ስልክ በቀን ቢበዛ ≈ ገደቡ + የመክፈቻ ንባቦች ይበላል። ኢንተርኔት ተቋርጦ ከ30 ደቂቃ በታች ቢመለስና ምንም ካልተቀየረ ተጨማሪ ንባብ የለም (Firestore resume token)፤ ከ30 ደቂቃ በላይ ከሆነ አንድ ጊዜ እንደ አዲስ ይቆጠራል። ⚠️ rules ውስጥ ያሉት `get` ንባቦች አዳማጩ እንደገና ሲገናኝ እንደገና ይቆጠሩ እንደሆነ **አልተረጋገጠም**።

**360° (ሁኔታ → አደጋ → መከላከያ → ማረጋገጫ)፦**

| ሁኔታ | አደጋ | መከላከያ | ማረጋገጫ |
|---|---|---|---|
| ዳታ OFF / 2G / ተቆራረጠ | የቆየ ቁጥር ወይም መዘግየት | «ላክ» ቆጣሪውን አይጠብቅም፤ Firestore ራሱ እንደገና ይገናኛል፤ cache መልስ አይወሰድም፣ የመጨረሻው የሰርቨር ቁጥር ይቀራል | ደረጃ 11 |
| rules አልተሰራጩም / ሰራተኛው ተወግዷል | አዳማጩ ይከለከላል → የንባብ ድግግሞሽ | `onError` → ይቆማል፣ ቁጥሩ «ያልታወቀ» (አይቆምም)፣ 60 ሰከንድ ሳይሞላ አይሞከርም | `counterListenerMayStart` ፈተናዎች |
| sign-out / ሌላ ሰራተኛ / ሌላ ሱቅ | የቀድሞው ሱቅ ቁጥር መታየት · listener leak | Home `dispose` ያቆመዋል፤ እያንዳንዱ መልስ uid + scope ይፈትሻል፣ ካልተስማማ ይቆማል ቁጥሩም ይጠፋል | ደረጃ 13 |
| ሁለት Home በአንድ ጊዜ (አንዱ እየተዘጋ) | አሮጌው የአዲሱን አዳማጭ ማቆም · በdispose ጊዜ `setState` | «ባለቤት» ምልክት (`_counterOwner`)፦ የጠየቀው ብቻ ያቆማል፤ ከdispose `notify: false` | በኮድ ንባብ |
| የስልክ ቀን/ሰዓት ስህተት | የትናንት 20/20 «ዛሬ» መባል | ቀኑ በታመነ ሰዓት ብቻ (ግምገማ 2፣ አልተቀየረም)፤ ሰዓቱ ካልታመነ = ያልታወቀ | `counter day from trusted time` |
| ሌሊት 9 ሰዓት (3:00 AM) ቀን ሲቀየር | የትናንቱ ቁጥር መቅረት | የቆየ ቀን ሰነድ = 0 (ያለ ንባብ) | ፈተና `a kept document of an older day` |
| ባክግራውንድ ረጅም ጊዜ | ባትሪ / ኮታ | አዲስ ግንኙነት አይከፈትም (የ`EntitlementsService` አዳማጭ ቀድሞም ቋሚ ነው)፤ ንባብ የሚኖረው ቁጥሩ ሲቀየር ብቻ | ደረጃ 8 |
| ክራሽ | callback ውስጥ exception | ሁሉም callback በ`try/catch` + log፤ `onError` አለ፤ ባዶ catch የለም | በኮድ ንባብ |

**offer/request/claim ጥበቃዎች፦** ይህ ለውጥ የቆጣሪውን **ማንበቢያ** ብቻ ነካ። ተመሳሳይ ኮድ (§3q)፣ ONE_TAP (Q3)፣ quarantine/overflow፣ የ10 ደቂቃ መስኮት፣ 1 claim፣ የሱቅ/ሰራተኛ መለያየት፣ የስም ፖሊሲ እና የቀን ቆጣሪው **አጻጻፍ** (`OfferPublisher.kt`፣ rules) አልተነኩም።

**ከጥያቄው የተለዩ (3)፦** (1) Premium ሱቅ ላይ «ወደ ፕሪሚየም እንዲያሳድግ» የሚለው አይታይም (ትርጉም ስለሌለው)። (2) በ3 ቀሪ ማስጠንቀቂያው ውስጥም ቅደም ተከተሉ አንድ ሆኗል («ዛሬ 17/20» ከላይ፣ «3 ክፍያ ብቻ ይቀራል።» ከታች — «ዛሬ» እንዳይደገም)። (3) Home ላይ ያለው ቀይ **ሳጥን** ጽሁፍ («የዛሬውን ገደብ ጨርሰዋል (20/20) — እባክዎ ባለቤቱን ያነጋግሩ») **አልተቀየረም** — ባለቤቱ የጠየቀው የ«ላክ» መልዕክቱን ነው።

**ያልተነካ / የቀረ፦** የባለቤቱ Home ቆጣሪ ቀን አሁንም የስልኩን ቀን ይጠቀማል (ማሳያ ብቻ፣ ቀድሞም የነበረ)። `RUNTIME_DATA_POLICY §10.1` የአዳማጮች መዝገብ ላይ ሁለቱ አዲስ አዳማጮች **አልተጨመሩም** (የፖሊሲ ፋይል ነው — ባለቤቱ ከፈቀደ አንድ ረድፍ ይጨመራል)። `O128`፣ `O129`፣ `O130` እንዳሉ ናቸው።

**ግምገማ፦** ባለቤቱ «ሳታስገመግም በራስህ ሰርተህ ጨርስ» ስላለ የውጭ ግምገማ አልተደረገም። ለውጡ መካከለኛ ነው (cache/ፍጥነት/UI)፤ rules እና የገንዘብ መንገድ አልተነኩም።

**ፋይሎች (ግምገማ 4)፦** ✏️ `lib/employee_screens/shared_transaction_service.dart` · ✏️ `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · ✏️ `lib/owner_screens/today_payments_page.dart` · ✏️ `test/o125_employee_daily_counter_test.dart` (19 ፈተናዎች) · ✏️ ይህ ፋይል · ✏️ `.kiro/work/SIDE_TASKS.md` · ✏️ `.kiro/PROGRESS.md` · ✏️ `.kiro/GLOSSARY.md`

**✅ የተሮጠ፦** `dart format -o none` በ4ቱ Dart ፋይሎች (parse ብቻ) · `git diff --check` · **`flutter analyze` (ባለቤቱ 2026-11-18 «አንተ analyze ብቻ አድርግ» ብሎ ፈቅዶ፤ Flutter 3.50.0 / Dart 3.14.0፣ ሙሉ ፕሮጀክት፣ commit `4674e71`)፦ 0 error · 449 info · 22 warning = 471። ከቀድሞው branch (`f971c6b`) ጋር ዝርዝሩ አንድ አይነት ነው (471፣ መስመር ቁጥር ሳይቆጠር) → ግምገማ 4 አዲስ info/warning አላመጣም።** ℹ️ Flutter 3.50 `pub get` በራሱ `pubspec.lock`፣ `analysis_options.yaml` እና 2 የwindows ፋይሎችን ይቀይራል — እነዚህ commit **አልተደረጉም**። **📋 ያልተሮጠ፦** `flutter test` · emulator · ስልክ · የንባብ ቆጠራ።

**🧪 የባለቤቱ ፈተና — ግምገማ 4 (በሙከራ ሱቅ ብቻ፤ የቀድሞዎቹን የንባብ ደረጃዎች ይተካል)፦**

ማወቅ ያለብዎት፦ `count` = Firebase ላይ «ዛሬ ስንት ክፍያ ተላከ» የሚለው ቁጥር · ጥቁሩ መስኮት = `flutter run` የጻፉበት Terminal · አዲሶቹ ጽሁፎች፦ `O125 counter listen: started` (አዳማጩ ጀመረ) እና `O125 counter update: ok` (ቁጥሩ ተቀይሮ መጣ)።

*ዝግጅት*
1. `flutter analyze` → 0 errors · `flutter test test/o125_employee_daily_counter_test.dart` → **19/19** · `flutter test test/task4b_shared_today_counter_test.dart` → ሁሉም pass።
2. rules ቀድመው ካሰራጩ እንደገና አያስፈልግም (ግምገማ 4 rules አልነካም)፤ ካላሰራጩ፦ `firebase deploy --only firestore:rules`።
3. የሰራተኛውን ስልክ በገመድ አገናኝተው `flutter run --android-skip-build-dependency-validation`።
4. Firebase → Firestore → `businesses` → የሙከራ ሱቅ → `dailyCounters` → `offers`፦ `day` = የዛሬ ቁጥር (2026-11-18 = **20775**፤ በየቀኑ +1፤ ቀኑ ሌሊት 9 ሰዓት በኢትዮጵያ አቆጣጠር = 3:00 AM ይቀየራል)፣ `count` = **10**።

*ሰራተኛ*
5. app ሲከፈት ጥቁሩ መስኮት ላይ **አንድ** `O125 counter listen: started` እና **አንድ** `O125 counter update: ok` ይወጣል። ስልኩ ላይ ባለቀለም ሳጥን የለም።
6. **ስልኩን ሳይነኩ** Firebase ላይ `count` = **17** ያድርጉ → በ1–3 ሰከንድ ውስጥ ስልኩ ላይ **በራሱ** ቢጫ ሳጥን ይታያል «ዛሬ 3 ክፍያ ብቻ ይቀራል (17/20)»፤ ጥቁሩ መስኮት ላይ አንድ አዲስ `O125 counter update: ok`።
7. Home ገጹን ወደ ታች **5 ጊዜ** ይጎትቱ → **አንድም አዲስ `O125` ጽሁፍ አይወጣም።**
8. ካልኩሌተር ከፍተው **ከ5 ደቂቃ በላይ** ቆይተው ይመለሱ → **አዲስ `O125` ጽሁፍ አይወጣም**፣ ሳጥኑ እንዳለ ነው።
9. ካልኩሌተር ውስጥ እያሉ Firebase ላይ `count` = **18** ያድርጉ → ሲመለሱ ሳጥኑ «(18/20)» ይላል (ጽሁፉ አንድ `update: ok` ብቻ)።
10. `count` = **10** ያድርጉ → ሳጥኑ በራሱ ይጠፋል → «ላክ» ይጫኑ → **ካርዱ ልክ እንደበፊቱ ወዲያውኑ ይታያል**፤ አዲስ `O125` ጽሁፍ የለም። ካርዱን ይሰርዙት።
11. የስልኩን ኢንተርኔት አጥፍተው 1 ደቂቃ ቆይተው ያብሩ → ምንም ሳይቀየር ከሆነ **አዲስ `update` ጽሁፍ አይወጣም**። (ኢንተርኔት ጠፍቶ እያለ «ላክ» → የቀድሞው «ኢንተርኔት የለም…» መልዕክት።)
12. `count` = **20** ያድርጉ → ሳጥኑ በራሱ ቀይ ይሆናል → «ላክ» ይጫኑ → መስኮቱ፦ **«የዛሬው ገደብ ሞልቷል»** → **«ዛሬ 20/20»** → **«ገደብዎን ጨርሰዋል። እባክዎ እስከ ነገ ይጠብቁ፤ አለበለዚያም የንግዱን ባለቤት ወደ ፕሪሚየም እንዲያሳድግ ያነጋግሩ።»**፤ ካርድ አይታይም፣ የPremium ቁልፍ የለም። (Premium ሱቅ ካለዎት፦ `count` = 50 → «…እባክዎ እስከ ነገ ይጠብቁ።» ብቻ።)
13. sign-out → ጥቁሩ መስኮት ላይ `O125 counter listen: stopped`። በሌላ ሰራተኛ ቁጥር ሲገቡ የቀድሞው ሱቅ ሳጥን አይታይም።

*ባለቤት (የባለቤቱን ስልክ አገናኝተው `flutter run`)*
14. Home ላይ «ዛሬ ለሰራተኛ የተላኩ ክፍያዎች» የሚለው መስመር «20 / 20 ሞልቷል» ይላል፤ ጥቁሩ መስኮት ላይ አንድ `[TodayPaymentsPage] counter listen: started` + አንድ `counter update`። ወደ ታች 5 ጊዜ ይጎትቱ፣ ወጥተው ይመለሱ → **አዲስ `counter` ጽሁፍ አይወጣም።**
15. **ስልኩን ሳይነኩ** Firebase ላይ `count` = **0** ያድርጉ → መስመሩ በራሱ «0 / 20» ይሆናል (አንድ `counter update`)። ይህ የመጨረሻ ማጽጃም ነው፦ `count` = 0 ሆኖ ይቅር (ሰነዱን አይሰርዙት)።

ውጤቱን «5 ✅ 6 ✅ 7 ❌ …» ብለው ይላኩ፤ ❌ ላለው ስልኩ ላይ ያዩትን ይጻፉ።

**O125 ተዘጋ (2026-11-19፣ ባለቤቱ «አሁን ይዘጋ … ቀጥታ main ላይ ስራው»)፦** `o125-counter-on-change` (`8225978`) ወደ `main` ተዋህዷል (`8989d56`)። የግምገማ 4 የስልክ ደረጃዎች ውጤት ለAI **አልተነገረም** (ባለቤቱ app-ውን አስኪዷል፤ የመጀመሪያ ሙከራው ሳጥን ያላሳየው የሙከራ ሰነዱ `day` የትናንት 20775 ስለነበረ ነው — ትክክለኛ ባህሪ)።

<a id="o131"></a>
## O131 — መጎተትና መመለስ ሰርቨርን ደጋግመው አይጠይቁም (2026-11-19)

**የባለቤቱ ቃል፦** «ኮኔክሽኑን ሰርቨር ነው የሚፈትሸው በተደጋጋሚ … ወደታች ሳንሸራትተው … ሰርቨር ከሆነ ወጪ እንዳይኖር እንዲስተካከል» · «`Notifying id token listeners` … ይሄ ጽሁፍም በተደጋጋሚ ይመጣል» · «ያልከኝን ትንሽ ስራ ስራ አዳማጩን እና ቀጥታ main ላይ ስራው»።

**ችግሩ (በኮድ ንባብ፤ አልተለካም)፦** የሰራተኛው Home ወደ ታች በተጎተተ ቁጥር ≈3 Firestore ንባብ + አንድ የመግቢያ token ማደስ ያደርግ ነበር፤ ከሌላ app በተመለሰ ቁጥር (ከ30 ሰከንድ በኋላ) ደግሞ አንድ የግንኙነት ፍተሻ — ምንም አዲስ ነገር ባይኖርም።

| # | በፊት | አሁን (📋 ኮድ ብቻ) | `ፋይል:መስመር` |
|---|---|---|---|
| 1 | መጎተት → «አሁንም ሰራተኛ ነኝ?» ብሎ ሰርቨር ይጠይቃል (በ10 ሰከንድ አንድ ጊዜ) | አዳማጩ ተያይዞ እያለ **አይጠይቅም**። ባለቤቱ ሰራተኛውን ሲያስወግድ `AppSession` ውስጥ ቀድሞ ያለው የግብዣ አዳማጭ ያሳውቃል → አንድ የሰርቨር ፍተሻ → «ተወግደዋል» ማስታወቂያ **ወዲያውኑ** (ሳይጎተት) | `app_session.dart:94`, `:98`, `:117`, `:243-255` · `employee_main_screen.dart:65`, `:80` · `employee_home_tab.dart:2067` |
| 2 | ከሌላ app መመለስ (≥30 ሰከንድ) → ያው ፍተሻ | አዳማጩ ተያይዞ እያለ **አይጠይቅም** | `employee_main_screen.dart:99` |
| 3 | መጎተት → ግብዣው እንደገና ይነበባል (ድግግሞሽ) | በዚህ session የተነበበው ጥቅም ላይ ይውላል | `employee_home_tab.dart:1377-1395` |
| 4 | መጎተት → የሰርቨር ሰዓት ይጠየቃል (token ማደስ = `Notifying id token listeners`) | ሰዓቱ ካልታወቀ ብቻ | `employee_home_tab.dart:1388` · `employee_entitlement_scope.dart:62` |
| 5 | መጎተት → በመጠባበቅ ያሉ ጥያቄዎች ይነበባሉ | **አልተቀየረም** (መጎተት «እውነተኛውን አሳየኝ» ማለት ነው) | — |

**መከላከያዎች፦** አዳማጩ **ካልተያያዘ** (bind ወድቋል፣ ያለ ኢንተርኔት ተከፍቷል) ሁሉም እንደበፊቱ ይጠየቃል — የ2026-11-08 ውሳኔ («የተወገደ ሰራተኛ ሲጎትት ይነገረዋል») እንዳለ ነው። ሰርቨሩ ጥያቄን እምቢ ሲል ፍተሻው እንደበፊቱ ይደረጋል። ፍተሻ እየሄደ እያለ ምልክት ከመጣ አንድ ተጨማሪ ፍተሻ ይከተላል (`_checkAgain`፣ `employee_main_screen.dart:84`, `:138`)። rules የተወገደን ሰራተኛ ጥያቄ እንደበፊቱ ይከለክላሉ። app ሲከፈት ሁሉም እንደበፊቱ ይነበባል።

**ያልተቀየረ፦** rules · Kotlin · ማዛመድ · offer/claim · የጊዜ ገደቦች · ቆጣሪው (O125) · ከሌላ app ሲመለስ የሚደረገው የሰዓት ማረጋገጫ (`_resumeClock` — ስለዚህ `Notifying id token listeners` ሲመለሱ እና app ሲከፈት አሁንም አንድ ጊዜ ይወጣል፤ Firestore ኮታ አይበላም)።

**✅ የተሮጠ፦** `flutter analyze` (ባለቤቱ በፈቀደው መሰረት፣ Flutter 3.50.0)፦ 0 error፣ 471 info/warning — ከO125 ጋር አንድ አይነት ዝርዝር · `dart analyze` በተቀየሩት ፋይሎች፦ No issues · `git diff --check`። **📋 ያልተሮጠ፦** `flutter test` (5 አዲስ ፈተናዎች `test/o131_employee_pull_test.dart`) · ስልክ · የንባብ ቆጠራ። **ግምገማ፦** የውጭ ግምገማ የለም (መካከለኛ፦ cache/ፍጥነት)።

**ፋይሎች፦** ✏️ `lib/services/app_session.dart` · ✏️ `lib/services/employee_entitlement_scope.dart` · ✏️ `lib/employee_screens/employee_main_screen.dart` · ✏️ `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · 🆕 `test/o131_employee_pull_test.dart` · ✏️ ይህ ፋይል · ✏️ `SIDE_TASKS.md` · ✏️ `PROGRESS.md` · ✏️ `GLOSSARY.md`

**🧪 የባለቤቱ ፈተና (የሰራተኛ ስልክ፣ `flutter run`)፦**
1. app ሲከፈት ጥቁሩ መስኮት ላይ **አንድ** `connection check: connected` ይወጣል (ይህ ትክክል ነው)።
2. Home ወደ ታች **5 ጊዜ** ይጎትቱ (በየ10 ሰከንዱ) → **አዲስ `connection check` አይወጣም**፣ **አዲስ `Notifying id token listeners` አይወጣም**።
3. ጥያቄ ይላኩ («ላክ») → ካርዱ ሲታይ ወደ ታች ይጎትቱ → ካርዱ **እንዳለ ይቆያል**። ካርዱን ይሰርዙት።
4. ካልኩሌተር ከፍተው 1 ደቂቃ ቆይተው ይመለሱ → **አዲስ `connection check` አይወጣም** (`Notifying id token listeners` አንድ ጊዜ ይወጣል — የሰዓት ማረጋገጫ ነው፣ ትክክል ነው)።
5. (**በሙከራ ሰራተኛ ብቻ** — ማስወገድ የመጨረሻ ነው፤ እንዲመለስ አዲስ ግብዣ ያስፈልጋል) የሰራተኛው app ክፍት ሆኖ ሳለ ባለቤቱ ሰራተኛውን ያስወግድ → ሰራተኛው **ሳይጎትት** በጥቂት ሰከንድ ውስጥ «ተወግደዋል» ማስታወቂያው ይታያል፤ ጥቁሩ መስኮት ላይ `connection check: removed`።
