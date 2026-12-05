# [STEP 7 / TASK 1] — O109 (+O64) + የሰራተኛ «ለጊዜው አቁም (Pause employee)» እና ንጹሕ UI

| | |
|---|---|
| **Step / Task** | Step 7 / Task 1 (የባለቤቱ ትዕዛዝ 2026-12-05፤ `MASTER_GUIDE` §5 ላይ የራሱ ረድፍ የለውም) |
| **ቀን** | 2026-12-05 |
| **ሁኔታ** | ⚠️ በከፊል — ኮድና ሙከራ አልቋል፤ የስልክ ፈተናና rules deploy ይቀራሉ |
| **የሰራው** | Hoplite (Claude) |
| **Branch / base** | `step7/o109-employee-pause` ← `main` `e7fcf88` (PR 2 ከተዋሃደ በኋላ) |

---

## 1. የተሰራው — በቀላል ቋንቋ

- «ሰራተኛ ጨምር» ቅጹ አሁን 3 ነገር ብቻ ይጠይቃል፦ ስልክ፣ ስም፣ (አማራጭ) የስራ ድርሻ። ባለቤቱ የጻፈው ስምና ድርሻ ከግብዣው ጋር ይቀመጣል፤ ሰራተኛው ሲቀበል አይጠፋም።
- በሰራተኛ ካርድ ላይ ⋮ ምናሌ ገባ፦ አስተካክል · ለጊዜው አቁም / ሥራውን ቀጥል · አስወግድ (Pending ላይ «ጥያቄውን ሰርዝ» ብቻ)።
- «ለጊዜው አቁም» አሁን በእውነት ይሠራል፦ ሰርቨሩ የቆመ ሰራተኛ ክፍያ እንዳይጠይቅና እንዳያረጋግጥ ይከለክላል፤ የሰራተኛው አፕም ቅጹን ዘግቶ «አገልግሎትዎ ለጊዜው ቆሟል። እባክዎ ባለቤቱን ያነጋግሩ።» ያሳያል።

## 2. ለምን አስፈለገ

- O109/O64፦ ቅጹ ባንክና ሰዓት ይጠይቅ ነበር ግን አይቀመጡም ነበር — ባለቤቱ «ገድቤዋለሁ» ብሎ ያምናል፣ አልተገደበም።
- Pause፦ `isPaused` ይቀመጥ ነበር እንጂ ማንም አያስከብረውም ነበር።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `lib/owner_screens/widgets/employees/employee_field_limits.dart` | የስም (40) እና የድርሻ (30) ርዝመት ገደብ — አንድ ቦታ |
| `test/step7_owner_employee_ui_test.dart` | የባለቤት UI ሙከራ (ቅጽ፣ ⋮ ምናሌ፣ አስተካክል ገጽ፣ 320×568) |
| `test/step7_employee_paused_test.dart` | የሰራተኛ pause ሁኔታ ሙከራ |
| `test/firestore_payment_requests/connections-pause-rules.test.cjs` | 22 የrules ሙከራ (ስም/ድርሻ፣ accept፣ pause፣ 2 ሰራተኛ) |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/owner_screens/widgets/employees/add_employee_page.dart` | ባንክና የስራ ሰዓት ተነሱ፤ ስልክ + ስም (≤40) + ድርሻ (≤30) |
| `lib/owner_screens/widgets/employees/invite_flow.dart` | ስምና ድርሻ ወደ ግብዣው ይተላለፋሉ |
| `lib/services/firebase_service.dart` | `createConnectionRequest` ስም/ድርሻ ይጽፋል · አዲስ `setEmployeePaused` (transaction፣ `isPaused` ብቻ) |
| `lib/owner_screens/owner_main_screen.dart` | Pending ረድፍ ስምና ድርሻ ካለው listener ያነባል (አዲስ ንባብ የለም) |
| `lib/owner_screens/widgets/employees/employee_list_card.dart` | የስራ ሰዓትና የባንክ መስመር ተነሱ · ⋮ ምናሌ + የማረጋገጫ dialogs |
| `lib/owner_screens/manage_employees_page.dart` | pause/resume ጥሪ (ድርብ-ንክኪ ጥበቃ) · አንድ ማረጋገጫ ብቻ |
| `lib/owner_screens/employee_settings_page.dart` | ስም፣ ድርሻ፣ የማይቀየር ስልክ ብቻ፤ `employeeDisplayName` እና `role` ብቻ ይጽፋል |
| `firestore.rules` | (1) connections create፦ ስም 1–40፣ ድርሻ 1–30 · (2) ሰራተኛው accept/reject ሲያደርግ `employeeDisplayName`/`role`/`isPaused` መንካት አይችልም · (3) `isPaused == true` ከሆነ request create፣ code-entry እና offer claim ይከለከላሉ |
| `lib/services/app_session.dart` | `employeePaused` — ካለው የconnection listener ብቻ |
| `lib/employee_screens/employee_main_screen/payment_input_section.dart` | `paused` ሁኔታ + `EmployeePausedNotice` |
| `lib/employee_screens/employee_main_screen/employee_home_tab.dart` | ቅጹ ይዘጋል፣ ማስታወቂያ ይታያል፣ ሲፈታ ይከፈታል |
| `lib/employee_screens/employee_main_screen/offer_dialog.dart` | ሲቆም ማረጋገጫ (one-tap እና ኮድ) አይላክም |
| `test/r4_add_employee_submit_test.dart` · `test/firestore_payment_requests/package.json` | ለአዲሱ ቅጽ ማስተካከያ · አዲሱ rules test ወደ script ተጨመረ |

### 🗑️ ተሰረዘ
ምንም።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `firestore.rules` (connections create/update፣ `isActiveEmployee`፣ `requesterConnOk`/`isUnpausedRequester`፣ `isEntryWrite`፣ `isEmployeeClaim`)
2. `test/firestore_payment_requests/connections-pause-rules.test.cjs`
3. `lib/services/firebase_service.dart` (`createConnectionRequest`፣ `setEmployeePaused`)
4. `lib/services/app_session.dart` (`employeePaused`)
5. `lib/employee_screens/employee_main_screen/employee_home_tab.dart` · `offer_dialog.dart` · `payment_input_section.dart`
6. `lib/owner_screens/widgets/employees/employee_list_card.dart` · `add_employee_page.dart` · `lib/owner_screens/employee_settings_page.dart` · `manage_employees_page.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | `flutter test` (ሙሉ)፦ 666 አለፉ፣ 3 ወደቁ — ሦስቱም በ`main` `e7fcf88` ላይ ቀድመው የሚወድቁ ናቸው (`O164`)። አዲሶቹ፦ `step7_owner_employee_ui_test` 30/30፣ `step7_employee_paused_test` 10/10። · Rules (Firestore emulator)፦ 201 ውስጥ 199 አለፉ፤ 2ቱ ውድቀቶች በ`main` ላይም ያሉ የPR1 ሙከራዎች ናቸው (`O164`)፤ አዲሶቹ 22 ሁሉም አለፉ (11ዱ በድሮው rules ላይ ይወድቃሉ = አዲሱን ባህሪ በእውነት ይፈትሻሉ)። · `git diff --check` |
| 📋 **ኮድ ተጽፏል ብቻ** | በእውነተኛ ስልክ/Firestore ላይ አልተሞከረም። የ`AppSession` reset መንገዶች፣ ዳታ ጠፍቶ Save፣ እና በSave ላይ ድርብ ንክኪ Firebase ስለሚፈልጉ በunit test አልተሸፈኑም (በኮድ ንባብ ብቻ)። የrules access-call ብዛት በኮድ ቆጠራ ነው የተረጋገጠው (አዲስ `get()` የለም)። |
| 🧪 **ባለቤቱ የሚሞክረው** | ከታች §4.1 |

### 4.1 የስልክ ፈተና (rules ከተዘረጉ በኋላ)
1. ሰራተኛ ጨምር → ስልክ + ስም + ድርሻ → Pending ካርድ ላይ ስምና ድርሻ ይታያሉ።
2. ሰራተኛው ይቀበል → በባለቤቱ ካርድ ላይ ባለቤቱ የጻፈው ስም እንዳለ ይቀራል።
3. ⋮ → ለጊዜው አቁም → አቁም፦ ካርዱ «Paused» ያሳያል፤ የሰራተኛው ስልክ ላይ ቅጹ ተዘግቶ ማስታወቂያው ይታያል።
4. ⋮ → ሥራውን ቀጥል፦ የሰራተኛው ቅጽ ሳይዘጋ/ሳይከፈት ወዲያው ይከፈታል።
5. የባለቤቱን ዳታ አጥፍተው «አቁም»፦ «አልተቀመጠም» ማለት አለበት።
6. የሰራተኛውን ዳታ አጥፍተው ባለቤቱ ያቁመው፣ ከዚያ ሰራተኛው ዳታ ይክፈት፦ ጥያቄው መላክ የለበትም።
7. ሰራተኛው አፑን ዘግቶ ይክፈት / Calculator ከፍቶ ይመለስ፦ ማስታወቂያው እንዳለ ይቀራል።
8. Premium፣ 2 ሰራተኛ፦ 1ኛውን ያቁሙ፤ 2ኛው መጠየቅና ማረጋገጥ መቀጠል አለበት።
9. ⋮ → አስወግድ እና Pending ላይ ⋮ → ጥያቄውን ሰርዝ፦ አንድ ማረጋገጫ ብቻ ይምጣ።

### 4.2 360° ሰንጠረዥ
| ሁኔታ | አደጋ | መከላከያ | ሙከራ |
|---|---|---|---|
| ባለቤቱ ዳታ ጠፍቶ ያቆማል | ሳይቀመጥ «ተቀምጧል» | `setEmployeePaused` transaction + timeout፤ `true` ሲመለስ ብቻ ስኬት | 📋 ስልክ §4.1-5 |
| ሰራተኛው ዳታ ጠፍቶ/ቀርፋፋ | UI ክፍት ሆኖ መጠየቅ | rules ይከለክላሉ | ✅ rules test |
| Restart / Calculator | ሁኔታው መረሳት | የመጀመሪያው የሰርቨር ሰነድ + ያለው listener | 📋 ስልክ §4.1-7 |
| 2 ሰራተኛ | ሁለቱም መቆም | pause በየራሱ የconnection ሰነድ | ✅ rules test |
| `isPaused` የሌለው የድሮ ሰነድ | ሁሉም መታገድ | boolean `true` ብቻ ያግዳል | ✅ rules + unit |
| ሰራተኛው ራሱን መፍታት | pause ማለፍ | `isPaused` የባለቤቱ ብቻ | ✅ rules test |
| ሌላ አካውንት በዚያው ስልክ | የpause ሁኔታ መተላለፍ | scope ሲቆም/ሲከለከል ወደ `false` | 📋 ኮድ ንባብ |
| 320×568 | overflow | — | ✅ widget test (ማስታወሻ፦ `O165`-4) |

---

## 5. 💎 Premium ማረጋገጫ

- [x] የትኞቹን entitlements ያነባል? → ምንም አዲስ። ቋሚ 20/50/7/14/1/2 አልተጨመረም (40 እና 30 የፊደል ርዝመት ገደቦች ናቸው)።
- [x] ገደብ አይቀይርም። `firestore.rules` ተዘምኗል — **ገና አልተዘረጋም (deploy የባለቤቱ ነው)**።
- [x] Test፦ 2 ሰራተኛ ባለበት ሱቅ አንዱ ሲቆም ሌላው ይሠራል።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] `setEmployeePaused` በtry/catch፤ ስህተት = `false` (fail closed)፤ የስህተቱ ዓይነት ብቻ ይመዘገባል (ስም/ስልክ የለም)።
- [x] ባዶ `catch (_) {}` አልተጨመረም።
- [x] አዲስ Firestore listener ወይም `get` የለም (የሰራተኛውም የባለቤቱም ካሉት listeners ያነባሉ)።
- [x] Rules አልላሉም — ጠበቡ፤ አዲስ `get()/exists()/getAfter()` የለም።
- [x] የድሮ የአፕ ስሪቶች፦ ግብዣ መፍጠር፣ መቀበልና ውድቅ ማድረግ እንደነበረ ይሠራሉ።

---

## 7. ⚠️ ያልተሰራ / የቀረ

- የስልክ ፈተና እና rules deploy።
- የ`opus 5.5` ግምገማ ዙር አልተደረገም — ባለቤቱ ራሱ እንደሚያስገመግም ተናግሯል።
- ባለቤቱ ያጠፋው ባንክ ለሰራተኛው በማስጠንቀቂያ እንዲታይ (`O163`) — አልተሠራም፣ የራሱ ዕቅድ ያስፈልገዋል።

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| በ`main` ላይ ቀድመው የሚወድቁ 3 Flutter + 2 rules ሙከራዎች (የrules ሁለቱ የባለቤቱን offer መላክ ይመለከታሉ) | `O164` | 🟠 |
| የመጀመሪያ-ጊዜ dashboard ግብዣ ስም የለውም · የቆመ ሰራተኛ +5 ደቂቃ መጨመር ይችላል · የድሮ አፕ የpause መልእክት የለውም · የእንግሊዝኛ ቅጽ በ320px overflow · ጥቅም አልባ 5 ፋይሎች (አልተሰረዙም) | `O165` | 🟡 |
| ባንክ ምርጫና የስራ ሰዓት ለV2 · የpause ጊዜ/የስራ ሰዓት ማሳወቂያ ሐሳቦች | `O161` `O162` | ⏸️ V2 |

## 9. ➡️ ቀጣዩ ስራ

ባለቤቱ፦ ብራንቹን ማውረድ → ሙከራ → rules deploy → የስልክ ፈተና (§4.1) → ወደ `main` ማዋሃድ። `O164` ከdeploy በፊት መታየት አለበት።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| Transaction | «ሰርቨሩ ካላረጋገጠ አልተደረገም» የሚል የመጻፊያ መንገድ። ዳታ ከጠፋ ይወድቃል እንጂ በስልኩ ላይ ብቻ አያስቀምጥም። | ባለቤቱ «አቁም» ሲል — ሰርቨሩ ካልተቀበለ «አልተቀመጠም» ይላል። |
| Listener | አንድ ሰነድ ሲቀየር ወዲያው የሚነግር ክፍት መስመር። በየጊዜው ደጋግሞ ከማንበብ ይልቅ ርካሽ ነው። | የሰራተኛው አፕ ቀድሞ ያለውን የግብዣ ሰነድ listener ተጠቅሞ pauseን ያውቃል — አዲስ ንባብ የለም። |
| Fail-closed | እርግጠኛ ካልሆንክ ከልክል። | አፑ ቢሳሳትም ሰርቨሩ (rules) የቆመ ሰራተኛን ክፍያ መጠየቅና ማረጋገጥ ይከለክላል። |

- [x] አዲስ ቃላት በ `GLOSSARY.md` ላይ ተጨምረዋል።

---

**✔️ ከመዝጋት በፊት፦**
- [ ] `MASTER_GUIDE.md` §5 — Step 7 የራሱ ረድፍ ስለሌለው አልተነካም (ባለቤቱ ይወስን)።
- [x] `PROGRESS.md` — አንድ ረድፍ ተጨምሯል።
