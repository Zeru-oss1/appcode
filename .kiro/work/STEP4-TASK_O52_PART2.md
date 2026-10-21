# Step 4 / O52 ክፍል 2 + Separate clocks (የሰርቨር ክፍል) + O56 + O28

| | |
|---|---|
| **Step / Task** | Step 4 / SIDE `O52` ክፍል 2 · MASTER_GUIDE §5.5.1 "Separate clocks" (ሰርቨር) · SIDE `O56` · SIDE `O28` |
| **ቀን** | 2026-10-19 |
| **ሁኔታ** | ⚠️ ኮድ ተጽፏል + rules በ emulator ተፈትኗል — Flutter analyze/test እና የስልክ ፈተና አልተደረገም |
| **የሰራው** | Hoplite (Claude) — ባለቤቱ እቅዱን 2026-10-19 አጽድቋል |

---

## 1. የተሰራው — በቀላል ቋንቋ

- ሰራተኛው የሚልከው የክፍያ ጥያቄ አሁን Firebase ላይ ይቀመጣል። አፑ ቢዘጋ፣ ስልኩ ቢጠፋ ወይም ስልኩ አፑን ቢገድለው፣ አፑ ሲከፈት ንቁ ጥያቄዎቹ ይመለሳሉ።
- አንድ ሰራተኛ በአንድ ጊዜ ከ3 በላይ ንቁ ጥያቄ መላክ አይችልም። ይህን የሚወስነው ሰርቨሩ ነው፤ የተቀየረ (hacked) አፕ ወይም የስልክ ሰዓት መቀየር አያልፈውም።
- ሰራተኛው አሁን እንደ ባለቤቱ "አፑን ቆልፍ" እና "ከአካውንት ሙሉ በሙሉ ውጣ" አለው። ከወጣ በኋላ ለመመለስ OTP ይጠየቃል።
- ባለቤቱ የሰረዘውን ግብዣ "እንደገና ሲልክ" አሁን አዲስ ግብዣ ይፈጠራል። ከዚህ በፊት "ስህተት፣ እንደገና ይሞክሩ" ይል ነበር።

## 2. ለምን አስፈለገ

- **O52:** ወረፋው በስልኩ ማህደረ ትውስታ (memory) ውስጥ ብቻ ነበር የሚቀመጠው። ስልኩ አፑን ሲገድለው ሰራተኛው [እሺ] ያለበት ጥያቄም ጭምር ይጠፋ ነበር።
- **Separate clocks:** RDP §8.7 "ቢበዛ 3 ንቁ ጥያቄ፣ በሰርቨር የሚጠበቅ" ይላል። ከዚህ ስራ በፊት የሚጠብቀው UI ብቻ ነበር።
- **O28:** ሰራተኛው "ውጣ" ሲል ከ Firebase አይወጣም ነበር (`clearSession` ብቻ)። G1 የሸፈነው ባለቤቱን ብቻ ነበር።
- **O56:** ደንቡ ባለቤቱ ግብዣን pending→cancelled ብቻ እንዲቀይር ይፈቅዳል፤ ስለዚህ የተሰረዘን ግብዣ "ማስነሳት" ሁሌም ይከለከል ነበር።

## 3. ዲዛይን — ሶስት "ቦታ" (slot)

- Firestore rules ሰነዶችን መቁጠር አይችሉም። ስለዚህ እያንዳንዱ ሰራተኛ በሱቁ ስር ሶስት ቋሚ ቦታዎች አሉት፦ `businesses/{businessId}/requestSlots/{uid}_1`, `_2`, `_3` (ባለቤቱ እንዳዘዘው፤ Rule 18)።
- የቦታው መስኮች፦ `employeeId`, `slot`, `requestId`, `createdAt` (= የሰርቨር ሰዓት)።
- ጥያቄ (`paymentRequests/{id}`፣ አዲስ መስክ `slotId`) እና ቦታው **በአንድ commit** ይጻፋሉ። ደንቡ ሁለቱንም አቅጣጫ ያረጋግጣል (`getAfter`/`existsAfter`)። ቦታ ያለ ጥያቄ፣ ጥያቄም ያለ ቦታ አይጻፍም። ቦታ ወደ ቆየ ጥያቄ ማመልከትም አይችልም።
- የተያዘን ቦታ እንደገና መያዝ የሚፈቀደው፦ ጥያቄው ከ `pending` ሲወጣ (`cancelled`፣ ወይም `matched`/`confirmed`/`rejected` — **የባለቤቱ ውሳኔ 2026-10-19፦ matched ሲሆን ቦታውን ይለቃል፤ የጥያቄው ሰነድ ግን ባለበት ይቀመጣል**)፣ **ወይም** `request.time > createdAt + 30 ደቂቃ` ሲሆን። የስልክ ሰዓት ምንም አይወስንም።
- ሁለት ስልኮች አንድን ቦታ በአንድ ጊዜ ቢይዙ፦ ሁለተኛው ጽሁፍ የተያዘ ቦታን ማሻሻል (update) ይሆናል፤ ስለዚህ ይከለከላል። በ emulator ተፈትኗል።
- **ሁለቱ ሰዓቶች፦** 30 ደቂቃው የሚለካው በሰርቨሩ `createdAt` ነው። 5 ደቂቃው/"+5" በስክሪኑ ላይ ብቻ ነው (አልተቀየረም)።
- **የ client ምርጫ፦** `PaymentRequestService.create` በ transaction ውስጥ 3ቱን ቦታዎች ያነባል፤ ባዶ ቦታን ወይም ጥያቄው `pending` ያልሆነበትን ቦታ ይመርጣል። ያ ከሌለ **ጥያቄው በጣም የቆየበትን** ቦታ "በግምት" ይሞክራል (የስልክ ሰዓት አይታመንም — ተቺ 2026-10-19)። ሰርቨሩ ከከለከለው `noFreeSlot` ይመለሳል። ውሳኔው የደንቡ ነው። ቢበዛ 6 ንባብ ይጠቀማል። `maxAttempts: 1` ነው፤ ምክንያቱም ምላሹ ከጠፋ በኋላ መድገም ሁለተኛ ጥያቄ ሊፈጥር ይችላል።
- **ለ Task 6፦** ባለቤቱ ጥያቄውን `matched` ሲያደርግ ቦታው ወዲያው ይለቀቃል — ደንቡ አሁኑኑ ዝግጁ ነው። Task 6 የሚጨምረው የባለቤቱን `pending → matched` የመጻፍ ፈቃድ ብቻ ነው።
- **የተቺው ማስተካከያዎች (2026-10-19)፦** (1) የስልክ ሰዓት ቦታ ምርጫን አይዘጋም (ከላይ)፤ (2) ማንሸራተት → Undo ጊዜ ውስጥ ስክሪኑ ቢዘጋ ወይም አዲስ ጥያቄ ቢላክ ሰርቨር cancel ወዲያው ይላካል (`_undoPendingCancels`)፤ (4) ሰርቨር cancel ሲወድቅ ሰራተኛው መልዕክት ያያል፤ (5) slot ቁጥር `split('_').last`። (3) የ restore/ማሳያ ሰዓት → `O59` ተመዝግቧል፤ ባለቤቱ "ይስተካከል" ብሎ ስለወሰነ ተስተካክሏል (ከታች)።
- **O59 (2026-10-19)፦** አፑ ሲከፈት የ Firebase Auth token በግድ ይታደሳል (`getIdTokenResult(true)`)፤ የሰርቨሩ የ token መፍጠሪያ ሰዓት (`issuedAtTime`) ከስልኩ ሰዓት ጋር ተነጻጽሮ ልዩነቱ ይሰላል። ይህ Firestore ንባብ አይደለም፤ ስለዚህ የ Spark ኮታ አይነካም። የተመለሱ ጥያቄዎች በሰርቨር ሰዓት ይጣራሉ፤ ሰዓቶቻቸውም ወደ ስልኩ ሰዓት ይቀየራሉ፤ ስለዚህ የስክሪን ቆጣሪዎች ትክክል ይሆናሉ። ኢንተርኔት ከሌለ የስልኩ ሰዓት ይጠቀማል (እንደበፊቱ)። ትክክለኛነቱ ከ1–2 ሰከንድ ነው።

## 4. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `test/firestore_payment_requests/package.json` | የ emulator ሙከራ ማስኬጃ (እንደ `test/firestore_entitlements`) |
| `test/firestore_payment_requests/payment-requests-rules.test.cjs` | 23 የ rules ሙከራዎች (cap፣ ሰዓት፣ ውድድር፣ መለያየት፣ O56) |
| `.kiro/work/STEP4-TASK_O52_PART2.md` | ይህ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `firestore.rules` | `requestSlots` ደንብ፤ ጥያቄ `slotId` ይፈልጋል፤ `isActiveEmployee` አሁን `conn.ownerBusinessId == businessId` ያረጋግጣል (ጥብቅ ማድረግ እንጂ ማላላት አይደለም) |
| `lib/services/payment_request_service.dart` | `create` ጥያቄውን + ቦታውን በአንድ transaction ይጽፋል፤ `PaymentRequestCreateResult` ይመልሳል (`noFreeSlot` / `failed` / `invalidInput`) |
| `lib/employee_screens/employee_main_screen/employee_home_tab.dart` | መጀመሪያ በሰርቨር ይፈጠራል፣ ከዚያ ወረፋ ውስጥ ይገባል፤ ሲከፈት ይመለሳል፤ [ይቅር] እና ማንሸራተት (Undo ጊዜው ካለፈ በኋላ) በሰርቨር ይሰርዛሉ፤ ለቆየ ግብዣ "እንደገና ይጋብዙ" መልዕክት |
| `lib/employee_screens/employee_main_screen/pending_payment.dart` | `businessId` መስክ ተጨምሯል (ነባሪው `''`) |
| `lib/services/firebase_service.dart` | O56፦ "Check 3" (የተሰረዘን ግብዣ ማስነሳት) ተወግዷል → ሁሌም አዲስ ግብዣ ይፈጠራል |
| `lib/owner_screens/widgets/owner_session_actions.dart` | `confirmFullSignOut(forEmployee:)` — ለሰራተኛ የሚስማማ ጽሁፍ ብቻ ይቀይራል |
| `lib/employee_screens/more/employee_more_page.dart` | "ውጣ" → "አፑን ቆልፍ" + "ከአካውንት ሙሉ በሙሉ ውጣ" |
| `lib/employee_screens/drawer/employee_drawer.dart` | ያው ሁለት ቁልፎች፤ አዲስ `isAmharic` |
| `lib/employee_screens/employee_main_screen.dart` | `isAmharic`ን ለ drawer ያስተላልፋል |
| `lib/screens/offline_gate_screen.dart` | ውጣ → `AppSession.signOutFully()` (native scope + businessId ይጸዳሉ፤ Firebase ካልወጣ ስክሪኑ ላይ ይቆያል) |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| `showLogoutConfirmDialog` (`employee_more_dialogs.dart`) | ባለቤቱ 2026-10-19 አጽድቋል፤ ከአሁን በኋላ ማንም አይጠቀመውም |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `firestore.rules`
2. `lib/services/payment_request_service.dart`
3. `lib/employee_screens/employee_main_screen/employee_home_tab.dart`
4. `test/firestore_payment_requests/payment-requests-rules.test.cjs`
5. `lib/owner_screens/widgets/owner_session_actions.dart` · `lib/employee_screens/more/employee_more_page.dart` · `lib/employee_screens/drawer/employee_drawer.dart` · `lib/screens/offline_gate_screen.dart` · `lib/services/firebase_service.dart`

---

## 5. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | Firestore emulator (firebase-tools 13.35.1)፦ `test/firestore_payment_requests` **23/23** (3 ጊዜ ተደግሟል፤ የውድድሩ ሙከራ ሁሌም 1 ብቻ አልፏል)፤ `test/firestore_entitlements` **21/21** (ምንም አልተሰበረም)። በቆየው rules ላይ ሲሞከር 11/23 ወድቀዋል፤ ይህም ሙከራዎቹ አዲሱን ደንብ እንደሚፈትሹ ያሳያል። 11 የተቀየሩት Dart ፋይሎች በ `dart format` parse ተደርገዋል (syntax ስህተት የለም)። |
| 📋 **ኮድ ተጽፏል ብቻ** | ሁሉም Dart ለውጦች። `flutter analyze`/`flutter test`/build/ስልክ አልተሞከሩም (AGENTS ህግ 14)። Rules + index አልተሰማሩም (deploy አልተደረገም)። |
| 🧪 **ባለቤቱ የሚሞክረው** | 1) `firebase deploy --only firestore:rules,firestore:indexes` 2) `flutter analyze` + `flutter test` 3) ሰራተኛ 3 ጥያቄ ይላክ ✅ → 4ኛው "ከ3 በላይ አይቻልም" ❌ 4) አንዱን [ይቅር] → 4ኛው ይሄዳል ✅ 5) ጥያቄ ልኮ አፑን ከ recent apps ማስወገድ → ሲከፈት ጥያቄው ተመልሶ ይታያል ✅ 6) ከ30 ደቂቃ በኋላ ሲከፈት አይመለስም፤ አዲስ ይፈቀዳል ✅ 7) ሰራተኛ "አፑን ቆልፍ" → PIN → ይመለሳል ✅ 8) ሰራተኛ "ሙሉ በሙሉ ውጣ" → ስልክ ቁጥር + OTP ይጠየቃል ✅ 9) ባለቤቱ ግብዣ ይሰርዝ → እንደገና ይላክ → ስህተት የለም፤ ሰራተኛው አዲሱን ግብዣ ይቀበላል ✅ 10) ከ O52 በፊት የተላከ ግብዣ ያለው ሰራተኛ → "ያረጀ ግብዣ" መልዕክት |

## 6. 💎 Premium
- `Entitlements.maxConcurrentActiveRequestsPerEmployee` (=3፣ በሁለቱም tier) በ UI ይነበባል። ደንቡ ውስጥ `_1.._3` ቋሚ ነው፤ ምክንያቱም RDP §8.7 "በሁለቱም tier 3" ይላል። ይህ premium ገደብ አይደለም። ሌላ ቁጥር አልተጻፈም።

## 7. 🔴 Crash / security
- አዲሶቹ የ service ጥሪዎች try/catch አላቸው፤ ሲወድቁ በዝግ (fail closed) ይቀራሉ (`null`/`false`/ባዶ)። logs የሚይዙት `runtimeType` ብቻ ነው። ባዶ `catch` የለም።
- restore እና ሰርቨር cancel `unawaited` ናቸው፤ ውስጣቸው try/catch አለ፤ `mounted`/uid/`scopeGeneration` ይፈትሻሉ።
- ደንቡ አልላላም፤ ጥብቅ ሆኗል (`ownerBusinessId == businessId`)።

## 8. ⚠️ ያልተሰራ / ገደቦች
- ቀድሞ የተሰማሩ (`slotId` የሌላቸው) pending ጥያቄዎች ቦታ አይዙም። በ30 ደቂቃ ውስጥ ይጠፋሉ።
- የ demo `_confirmPayment` (በረዥም ንክኪ) ሰርቨሩን አይነካም፤ ቦታው በ30 ደቂቃ ይለቀቃል። እውነተኛው ማረጋገጫ Task 6 ነው።
- ሰርቨር cancel ቢወድቅ እንደገና አይሞከርም (ሰራተኛው ይነገረዋል)፤ ቦታው በ30 ደቂቃ ይለቀቃል።
- አፑ በ Undo 2 ሰከንድ ውስጥ በግድ ቢገደል (dispose ሳይሮጥ) ጥያቄው ሲከፈት ይመለሳል — ገንዘብ አይጠፋም፤ ሰራተኛው እንደገና ይሰርዘዋል።
- `O59`፦ ተስተካክሏል። ቀሪው ገደብ፦ ጥያቄ በሚላክበት ሰዓት የሚፈጠረው አዲስ ካርድ እንደበፊቱ በስልኩ ሰዓት ይቆጥራል (በሰርቨሩ መሰረት ከ30 ደቂቃ ጋር እኩል ነው፤ ልዩነቱ የኔትወርክ መዘግየት ብቻ ነው)።
- 🔁 **ከ diff 6 በኋላ ሙከራዎቹ አልተሮጡም** (ባለቤቱ 2026-10-19፦ ሙከራ/analyze ሌላ AI ያስኬዳል)። ከላይ ያለው 23/23 የ diff 5 ውጤት ነው፤ diff 6 ፋይሉን ወደ 25 ሙከራ ይቀይረዋል።
- "ለባለቤቱ ከመስመር ውጪ" → `O57` ተመዝግቧል (ባለቤቱ እንዳዘዘው አልተሰራም)።

---

## 9. O60 — ሰራተኛ ማስወገድ እና "ግንኙነት ተቋርጧል" (2026-10-19፣ ባለቤቱ በስልክ ፈተና አገኘው)

**ችግሩ፦** የባለቤቱ "አስወግድ" ቁልፍ ሰራተኛውን ከስክሪኑ ዝርዝር ብቻ ያጠፋ ነበር፤ Firebase ላይ ምንም አይጽፍም ነበር። ስለዚህ ሰራተኛው አሁንም እንደተገናኘ ይቀጥል ነበር። በተጨማሪም የሰራተኛው drawer "አለሙ ተስፋዬ" እና "+251 91 123 4567" ያሳይ ነበር፤ እነዚህ በኮዱ ውስጥ በእጅ የተጻፉ የሙከራ (placeholder) ዋጋዎች ነበሩ።

**አሁን፦**
- ባለቤቱ "አስወግድ" ሲል ግብዣው Firebase ላይ `removed` ይሆናል (አይሰረዝም፤ ታሪኩ ይቀመጣል)። ሰራተኛው ወዲያው መብቱን ያጣል፤ ምክንያቱም ሁሉም ደንብ `accepted`ን ይፈትሻል። ያልተቀበለ ግብዣ ሲሰረዝ `cancelled` ይሆናል (ይህም ከዚህ በፊት በስክሪኑ ብቻ ነበር)።
- ሰራተኛው አፑን ሲከፍት 1 የሰርቨር ፍተሻ ይደረጋል። ከተወገደ፦ "ከንግዱ ጋር ያለዎት ግንኙነት ተቋርጧል…" የሚል መልዕክት ይታያል፤ ብቸኛው ቁልፍ [እሺ] ነው። [እሺ] ሲጫን Firebase ላይ `role: 'pending'` ይሆናል (`connectedOwnerUid` እና `entitlementConnectionId` ይወገዳሉ)። አካውንቱ፣ PIN-ኡ እና Firebase መግቢያው ይቀራሉ። ከዚያ ወደ Role Selection ይወስደዋል። ኢንተርኔት ከሌለ ምንም አይቀየርም።
- drawer-ኡ ትክክለኛውን የባለቤት ስም፣ ስልክ እና የሱቅ ስም ከተቀበለው ግብዣ ያሳያል። መረጃው ካልተገኘ "—" ያሳያል።
- የባለቤቱ የሰራተኞች ዝርዝር `accepted` የሆኑትን ብቻ ያሳያል (`rejected` የሆኑትም ቀደም ብለው ይታዩ ነበር)።

**ደንቦች፦** ባለቤቱ የራሱን ግብዣ `accepted → removed` ማድረግ ይችላል (`status` + `removedAt` ብቻ፤ ከዚያ መመለስ አይቻልም)። ተጠቃሚው `employee → pending` ማድረግ የሚችለው የሱቁን ጠቋሚዎች (`connectedOwnerUid`፣ `entitlementConnectionId`) በዚያው ጽሁፍ ሲያስወግድ ብቻ ነው። `employee → owner` አሁንም ይከለከላል።
⚠️ **ገደብ፦** ደንቡ "በእርግጥ ተወግዷል ወይ" የሚለውን ማረጋገጥ አይችልም (rules መፈለግ/query ማድረግ አይችሉም)። ስለዚህ የተገናኘ ሰራተኛ ራሱን ወደ `pending` መመለስ ይችላል። ግን ይህ ሌላ ሱቅ ማየት አይፈቅድለትም፤ በዚህ ሱቅ ያለው መብቱም የሚወሰነው በግብዣው ነው (ባለቤቱ ሲያስወግደው ያልቃል)።

**ፋይሎች፦** `firestore.rules` · `lib/services/firebase_service.dart` (`removeEmployeeConnection`, `checkEmployeeConnection`, `leaveRemovedBusiness`) · `lib/services/app_session.dart` (`leaveRemovedBusiness`) · `lib/owner_screens/manage_employees_page.dart` · `lib/owner_screens/owner_main_screen.dart` · `lib/employee_screens/employee_main_screen.dart` · ሙከራዎች፦ 3 አዲስ (→ 28)።

**✅ የተረጋገጠ፦** የ Dart parse (`dart format`) ብቻ። **📋** ሙከራዎችም analyze-ም በ AI አልተሮጡም (ባለቤቱ 2026-10-19)።

**🧪 የስልክ ፈተና (O60)፦**
- ⚠️ ከዚህ ማስተካከያ በፊት "የተወገደው" ሰራተኛ Firebase ላይ አሁንም `accepted` ነው። ስለዚህ ባለቤቱ **እንደገና** ያስወግደው።
- 14) ባለቤቱ ሰራተኛውን ያስወግድ → ዝርዝሩ ላይ አይታይም ✅
- 15) ሰራተኛው አፑን ይክፈት → መልዕክቱ ይታያል፤ [እሺ] ብቻ አለ፤ በ back አይዘጋም ✅ → [እሺ] → Role Selection ✅ → አፑን ዘግቶ ሲከፍት Role Selection ይመጣል (ዳሽቦርድ አይመጣም) ✅
- 16) ባለቤቱ ያንኑ ስልክ እንደገና ይጋብዝ → ሰራተኛው "ሰራተኛ" role መርጦ ግብዣውን ይቀበል → ዳሽቦርድ ✅
- 17) የሰራተኛው drawer → የባለቤቱ ትክክለኛ ስም እና ስልክ ይታያሉ (አለሙ ተስፋዬ አይታይም) ✅
- 18) ያልተቀበለ ግብዣ "ሰርዝ" → ሰራተኛው ስልክ ላይ ግብዣው ይጠፋል ✅

---

## 10. O63 — ባለቤቱ ከ main ገጽ "ሰራተኛ ጨምር" ሲል ግብዣ አይላክም ነበር (2026-10-19)

**ችግሩ፦** ሁለት "ሰራተኛ ጨምር" መንገዶች አሉ። መጀመሪያ የመግቢያ ገጽ (`OwnerDashboardPage`) እውነተኛ ግብዣ Firebase ላይ ይፈጥራል፤ ያኛው ይሰራል። ከዚያ በኋላ በ main ገጽ ላይ ያለው "ሰራተኞች → ሰራተኛ ጨምር" (`AddEmployeePage`) ግን ሰራተኛውን በስክሪኑ ዝርዝር ላይ ብቻ ይጨምር ነበር፤ ምንም ግብዣ አይፈጥርም ነበር። ስለዚህ ሰራተኛው ምንም አያይም ነበር። (ይህ ከ O60 ጋር አንድ አይነት ችግር ነው፦ ስክሪን ብቻ የሚቀይር ኮድ።)

**አሁን፦** ፎርሙ ሲሞላ እና [ሴቭ] ሲጫን ግብዣው በ `createConnectionRequest` Firebase ላይ ይፈጠራል። መልዕክቶቹ ከመግቢያው ገጽ ጋር አንድ ናቸው፦ ስልክ ልክ አይደለም / የራስዎ ስልክ ነው / ሰራተኛው ከሌላ ባለቤት ጋር ተገናኝቷል / ከሌላ ባለቤት ጥያቄ አለው / ስህተት / "ጥያቄዎ ተልኳል…" (አረንጓዴ)። ዝርዝሩ ላይ "በመጠባበቅ ላይ" ረድፉ የሚመጣው ከ Firebase listener ነው፤ ስለዚህ የሚታየው በእርግጥ የተላከ ብቻ ነው። አዲሱ ግብዣ `ownerBusinessId` ይይዛል (ሰራተኛው ጥያቄ መላክ እንዲችል ያስፈልጋል)።

**⚠️ ገደብ (O64)፦** ፎርሙ ስም፣ ስራ (role)፣ ባንኮች እና የስራ ሰዓት ይጠይቃል፤ ግን የሚላከው ስልክ ቁጥር ብቻ ነው። የተጻፈው ስም አይቀመጥም (ሰራተኛው ሲቀበል የራሱ ስም ይታያል)። ለዚህ ውሳኔ ያስፈልጋል።

**ፋይል፦** `lib/owner_screens/manage_employees_page.dart` ብቻ። **📋** አልተሞከረም (parse ብቻ)።

**🧪 ፈተና 19)** ባለቤቱ ከ main ገጽ → ሰራተኞች → ሰራተኛ ጨምር → ስልክ ያስገባ → አረንጓዴ "ጥያቄዎ ተልኳል" ✅ → ዝርዝሩ ላይ "በመጠባበቅ ላይ" ✅ → ሰራተኛው ስልክ ላይ ግብዣው ይታያል ✅ → ተቀብሎ ሲገባ ዳሽቦርድ ✅። ተመሳሳይ ስልክ እንደገና ቢላክ ስህተት አይሰጥም ✅ (ያለውን ግብዣ ይመልሳል)።

---

## 11. ክትትል — ሁለት የስልክ ፈተና ችግሮች (2026-10-19፣ ከ push በኋላ)

**ሀ) ተወግዶ ተመልሶ ሲገባ ወደ main ገጽ ይወስዳል፤ መልዕክት አይታይም።**
- **የሚቻል ምክንያት 1 (ይህ በኮድ አይስተካከልም)፦** ባለቤቱ ሰራተኛውን ያስወገደው በ**አሮጌው** ኮድ ከሆነ (ስክሪን ብቻ የሚቀይረው)፣ ግብዣው Firebase ላይ አሁንም `accepted` ነው፤ ሰራተኛው በእውነት እንደተገናኘ ነው። መፍትሄ፦ ባለቤቱ በአዲሱ ኮድ **እንደገና ያስወግደው**።
- **የሚቻል ምክንያት 2 (ተስተካክሏል)፦** የሰርቨር ፍተሻው በ VPN/proxy ምክንያት ቢዘገይ አንድ ጊዜ ብቻ ሞክሮ ዝም ይል ነበር። አሁን አንዴ ይደግማል። እንዲሁም "ተወግዷል" የሚለውን ከ `removed` ግብዣው ራሱ ያውቃል (መገለጫው ላይ ያለ ጠቋሚ ባይኖርም ይሰራል)።
- **አዲስ (O61)፦** አፑ ክፍት ሆኖ ወይም ከበስተጀርባ እያለ ሰራተኛው ቢወገድ፣ ወደ አፑ ሲመለሱ (ቢበዛ በ30 ሰከንድ አንዴ) መልዕክቱ ይታያል።
- Debug Console ውስጥ `[EmployeeMainScreen] connection check: ...` የሚል መስመር ይታያል፦ `connected` = አሁንም ተገናኝቷል (ምክንያት 1)፤ `removed` = መልዕክቱ መታየት አለበት፤ `null` = ፍተሻው አልተሳካም (ኢንተርኔት)፤ `notConnected` = ምንም ግብዣ የለም (O62)።

**ለ) ባለቤቱ ከ main ገጽ ሰራተኛ ሲጨምር "ስህተት ተፈጥሯል"።** ግብዣው የሱቅ መለያ (businessId) ይፈልጋል። ከስልኩ ማህደረ ትውስታ የተወሰደው መለያ ባዶ ወይም የሌላ አካውንት ከሆነ ደንቡ ይከለክላል (ይህ በ rules ደረጃ "ስህተት" ብቻ ነው የሚሰጠው)። አሁን መለያው ከ Firebase በቀጥታ ይወሰዳል (የመግቢያው ገጽ የሚጠቀመው ተመሳሳይ ጥሪ)።

**ፋይሎች፦** `employee_main_screen.dart` · `firebase_service.dart` · `manage_employees_page.dart`። **📋** አልተሞከረም።

## 11. Batch 1 (2026-10-20) — O59 እንደገና · O65 · O67 (ባለቤቱ ስልክ ላይ ሞክሮ ያገኛቸው)

**ለምን:** ባለቤቱ 2026-10-20 ስልክ ላይ ሲሞክር፦ (1) የስልኩን ሰዓት 1 ሰዓት ወደፊት ሲያደርግ ጥያቄዎቹ ወዲያው "ጊዜው አልፏል" አሉ (O59 አልሰራም)፤ (2) አፑ ሲከፈት የጥያቄው ቦታ ባዶ ሆኖ ቆይቶ ጥያቄዎቹ ዘግይተው መጡ (O65)፤ (3) "ክፍያ ጠብቅ" ሲጫን ምንም የመጫኛ ምልክት የለም፤ "በጸጥታ እየጠበቀ" ምንም ጊዜ አያሳይም (O67)።

**ምክንያቱ (O59):** የ2026-10-19 ጥገና የሰራው አፑ ሲከፈት ብቻ ነበር። ስክሪኑ ላይ ያሉት ሰዓት ቆጣሪዎች ግን የስልኩን ጥሬ ሰዓት (`DateTime.now()`) ይጠቀሙ ስለነበር፣ አፑ ክፍት/ከበስተጀርባ ሆኖ ሰዓቱ ሲቀየር ጥያቄዎቹ ወዲያው ያልፉ ነበር።

**የተሰራው:**
- 🆕 `request_clock.dart` — `RequestClock`፦ "አሁን" = የስልክ ሰዓት + የሰርቨር ልዩነት (offset)። ስክሪኑ ፊት ለፊት ሆኖ ሰዓቱ ቢቀየር፣ monotonic stopwatch ስላልዘለለ ልዩነቱ ወዲያው ይካካሳል። ከበስተጀርባ ሲሆን ስልኩ ሊተኛ ስለሚችል ማጣራቱ ይቆማል።
- `employee_home_tab.dart` — ሁሉም የጥያቄ ቆጣሪዎች `_clock.now()` ይጠቀማሉ፤ ከሰርቨር የተመለሱ ጊዜዎች በሰርቨር ሰዓት ይቀመጣሉ (ከእንግዲህ ወደ ስልክ ሰዓት አይቀየሩም)። አፑ ከበስተጀርባ ሲመለስ ሰርቨር ሰዓት እንደገና ይነበባል (ID-token refresh፤ Firestore read የለም)፤ እስኪነበብ ድረስ ምንም ጥያቄ "አልፏል" አይባልም (`_timersHeld` + generation)። ሰርቨር ሰዓት ካልታወቀ አዲስ ጥያቄ ሲላክ የራሱ ሰርቨር `createdAt` አንድ ጊዜ ይነበባል (`fetchCreatedAt`) እና ልዩነቱ ከዚያ ይሰላል።
- O65 — የግብዣ ንባብ እና የሰርቨር ሰዓት ንባብ በአንድ ጊዜ (parallel) ይሄዳሉ፤ የመጀመሪያው መመለስ እስኪያልቅ "የክፍያ ጥያቄዎችዎን በመጫን ላይ…" ከspinner ጋር ይታያል፤ ወደታች መጎተት (pull-to-refresh) ጥያቄዎቹን እንደገና ያመጣል። የተሰረዙ/Undo የሚጠብቁ ጥያቄዎች በዚህ መንገድ አይመለሱም (`_closedRequestIds`)። የባለቤቱ ሀሳብ "ጥያቄዎቹ እስኪመጡ ዋናው ገጽ አይከፈት" አልተወሰደም፤ ኔትወርክ ሲዘገይ ሙሉ ስክሪኑ ይዘጋ ነበር።
- O67 — "ክፍያ ጠብቅ" ሲጫን spinner + "በመላክ ላይ…" (ሁለቴ መጫን አይቻልም)፤ በጸጥታ መጠበቅ → spinner + "በማረጋገጥ ላይ" + ከ30 ደቂቃው የቀረው ጊዜ (ደቂቃ:ሰከንድ)።
- ትንሽ ጥገና (አብሮ የተሰራ)፦ `_fetchOwnerContactOnline` log ሙሉ error ይጽፍ ነበር → አሁን `runtimeType` ብቻ (ህግ 11)።
- `payment_request_service.dart` — `fetchCreatedAt()` (አዲስ፣ አንድ server read፣ 8s timeout፣ fail → null)፤ `loadActive(now:)` ሰዓቱን ከኔትወርክ መልስ በኋላ ያነባል።

**📁 ፋይሎች:** 🆕 `lib/employee_screens/employee_main_screen/request_clock.dart` · ✏️ `employee_home_tab.dart` · ✏️ `pending_payment_card.dart` · ✏️ `payment_input_section.dart` · ✏️ `lib/services/payment_request_service.dart`። `firestore.rules` አልተነካም (ሰራተኛ የራሱን ጥያቄ `get` ማድረግ ቀድሞ ተፈቅዷል)።

**✅ የተረጋገጠ:** Dart parse (`dart format --output=none`) ለ5ቱ ፋይሎች · `git diff --check` · ሁለት ዙር የተቺ (critic) ግምገማ — የተገኙት 1 high + 6 medium ሁሉም ተስተካክለዋል (stale offset ከ resume በኋላ፣ refresh የተሰረዘ ጥያቄን መመለስ፣ submit race፣ ያልተስተካከለ ሰዓት፣ captured offset፣ lifecycle generation፣ createdAt frame)።
**📋 ያልተረጋገጠ:** `flutter analyze`/`flutter test`/build/ስልክ — አልተሄዱም (የባለቤቱ ህግ)። ለ`RequestClock` unit test አልተጻፈም።

**🧪 የባለቤቱ የስልክ ሙከራዎች:**
20. ሰራተኛ ጥያቄ ይልካል → የስልኩን ሰዓት 1 ሰዓት ወደፊት ያደርጋል (Settings) → ወደ አፑ ይመለሳል → ጥያቄው **አያልፍም**፤ ቆጣሪው ትክክለኛ ጊዜ ያሳያል።
21. ሰዓቱ 1 ሰዓት ወደፊት እንዳለ አፑን ዘግቶ ይከፍታል → ጥያቄዎቹ ይመለሳሉ፤ አያልፉም። ሰዓቱን መልሶ ያስተካክላል → አሁንም ትክክል።
22. ሰዓቱ ተሳስቶ አዲስ ጥያቄ ይልካል → 30 ደቂቃ ይቆጥራል፣ ወዲያው አያልፍም።
23. አፑ ሲከፈት "የክፍያ ጥያቄዎችዎን በመጫን ላይ…" ይታያል፤ ጥያቄዎቹ ከበፊቱ ፈጥነው ይመጣሉ። ወደታች ሲጎተት ጥያቄዎቹ ይታደሳሉ፤ የተሰረዘ ጥያቄ አይመለስም።
24. "ክፍያ ጠብቅ" ሲጫን spinner + "በመላክ ላይ…" ይታያል። እሺ ከተባለ በኋላ ካርዱ "በማረጋገጥ ላይ" + የሚቀንስ ደቂቃ:ሰከንድ ያሳያል።

**የባለቤቱ ተቺ (2026-10-21):** High ተቀባይነት አግኝቷል፦ ኢንተርኔት ሳይኖር ከበስተጀርባ ሲመለስ የቆየው offset ይቀር ነበር → አሁን ሰርቨር ሰዓት እስኪገኝ ምንም ጥያቄ "አልፏል" አይባልም፤ በየ15 ሰከንዱ እንደገና ይሞከራል። Medium ሁለቱ ተፈትሸዋል፤ ችግር የለም፦ `PendingPaymentCard` የሚጠቀመው የተሰጠውን `now` ብቻ ነው፤ `extendWait()` ሰዓት አያነብም (`_waitUntil + 5`)። Low (`_closedRequestIds` ማደግ) አልተሰራም፤ በአንድ ስክሪን ቢበዛ ጥቂት ደርዘን id ነው።

**⚠️ ገደቦች:** ኢንተርኔት ሳይኖር ሰዓቱ ከበስተጀርባ ቢቀየር፣ ኢንተርኔት እስኪመጣ ጥያቄዎቹ አያልፉም (ቆጣሪው ግን የተሳሳተ ቁጥር ሊያሳይ ይችላል)፤ ሰርቨሩ ገደቡን በራሱ ሰዓት ስለሚያስከብር ገንዘብ/ቦታ አይጎዳም። የ`createdAt` ዘዴ ስህተት ≈ የላኪው ጥሪ ጊዜ (1–2 ሰከንድ)። አንዴ "አልፏል" የተባለ ካርድ ራሱ አይመለስም (pull-to-refresh ከሰርቨር ያመጣዋል — ስክሪኑ ላይ ካለ ግን አይደገምም)።
**💎 Premium:** ምንም የ premium ቁጥር አልተነካም፤ 3ቱ ጥያቄ ገደብ በ`Entitlements` እንዳለ ነው። ባለቤቱ ያየው "Premium አይቀየርም" የኮድ ስህተት አይደለም፦ business ሰነዱ ላይ `isPremium: true` ነበር፤ አፑ የሚያነበው `subscriptionTier: "premium"` (string) ብቻ ነው (`PREMIUM_SPEC.md` §4)።

## 12. Batch 2 (2026-10-21) — O69 · O70 · O66 (ከTask 6 በፊት፣ ባለቤቱ "አስተካክለው" ብሏል)

**የተሰራው በቀላል ቋንቋ:**
- **O69 🔴** — ሰራተኛ ሲጋበዝ የሱቅ መለያ ከሰርቨር **ይነበባል ብቻ**፤ ፈጽሞ አዲስ ሱቅ አይፈጠርም። ካልተገኘ (ኢንተርኔት የለም) ግብዣ አይላክም፣ "ንግድዎን ማግኘት አልተቻለም…" ይላል። በምዝገባ (onboarding) ጊዜ "ሱቅ አለ ወይ" የሚለው ፍተሻም ከሰርቨር ብቻ ሆኗል — ኢንተርኔት ሳይኖር ሁለተኛ ሱቅ መፍጠር አይቻልም (ስህተት መልዕክት ያሳያል)።
- **O66** — የሰራተኞች ገጽ፦ ዝርዝሩ ከሰርቨር እስኪረጋገጥ "ሰራተኞችን በመጫን ላይ…"፤ ባዶ cache "ሰራተኛ የለም" አያሳይም። በ12 ሰከንድ ካልመጣ ወይም ስህተት ካለ "መጫን አልተቻለም፣ ወደታች ይጎትቱ" እና "ሰራተኛ ጨምር" ይዘጋል (ያልታወቀ ዝርዝር ≠ ባዶ ዝርዝር)። ግብዣ ሲላክ ቁልፉ "ግብዣ በመላክ ላይ…" ያሳያል፤ በአንድ ጊዜ አንድ ግብዣ ብቻ (tab ቢቀየርም)።
- **O70** — የ"ተወግደዋል" መስኮት ስህተት ቢገጥመው ማሳወቂያው ለዘላለም አይዘጋም (`finally`)።
- አብሮ፦ የconnections listener log ሙሉ error ይጽፍ ነበር → `runtimeType` ብቻ።

**📁 ፋይሎች:** ✏️ `lib/services/firebase_service.dart` · ✏️ `lib/owner_screens/manage_employees_page.dart` · ✏️ `lib/owner_screens/owner_main_screen.dart` · ✏️ `lib/employee_screens/employee_main_screen.dart` (`dart format` indentation ብቻ ከ try ጋር)። Rules/indexes አልተነኩም (አዲሱ query አንድ equality + limit ነው — composite index አያስፈልግም)።

**✅ የተረጋገጠ:** Dart parse ለ4ቱ ፋይሎች · `git diff --check` · የተቺ ግምገማ (high የለም፤ 4 medium — ያልተያዘ የ`AppSession.save` ስህተት፣ tab ሲቀየር ሁለት ግብዣ፣ listener error "ባዶ" ማስመሰሉ፣ offline ማለቂያ የሌለው loading — ሁሉም ተስተካክለዋል)።
**📋 ያልተረጋገጠ:** analyze/test/build/ስልክ።

**🧪 የባለቤቱ የስልክ ሙከራዎች:**
26. ሰራተኞች ገጽን ይክፈቱ → "ሰራተኞችን በመጫን ላይ…" → ዝርዝሩ ይመጣል (ባዶ "ሰራተኛ የለም" በመሀል አይታይም)።
27. ሰራተኛ ይጋብዙ → ቁልፉ "ግብዣ በመላክ ላይ…" → "ጥያቄዎ ተልኳል" → የሚጠብቅ ረድፍ ይታያል።
28. ዳታ አጥፍተው ሰራተኛ ለመጋበዝ ይሞክሩ → "ንግድዎን ማግኘት አልተቻለም…"፤ Firebase Console → `businesses` ውስጥ **አዲስ ሱቅ አልተፈጠረም** (ዳታ ካበሩ በኋላም)።
29. ዳታ አጥፍተው አፑን አዲስ ከፍተው ሰራተኞች ገጽ → ከ12 ሰከንድ በኋላ "መጫን አልተቻለም…"፤ ዳታ አብርተው ወደታች ይጎትቱ → ዝርዝሩ ይመጣል።

**⚠️ ገደቦች:** cache ውስጥ ሰራተኞች ካሉ ቶሎ ይታያሉ (ከሰርቨር እስኪረጋገጥ የቆየ ሊሆን ይችላል)። ምዝገባ (onboarding) ከአሁን በኋላ ኢንተርኔት ሳይኖር ሙሉ በሙሉ አይሳካም — ይህ የታሰበ ነው።

## 13. Batch 3 (2026-10-21) — O71 (ሰራተኛ ወደ connection ገጽ መመለስ) + O59 boot clock

**ባለቤቱ ያየው:** ሙከራ 1 ✅። ሙከራ 2 — አፑን ሙሉ በሙሉ ዘግቶ ሲከፍት ሰራተኛው ወደ "employee connection" ገጽ ይመለሳል፤ ሌሎቹ ሙከራዎች በዚህ ምክንያት አልተሞከሩም። ሙከራ 5 — ባለቤቱ፦ "ሰዓቱ ቢቀየርም ቆጣሪው ዳታ ሳያስፈልገው ትክክል መሆን አለበት"።

**ምክንያት (O71):** ከሰዓት ጋር አይገናኝም። PIN ከገባ በኋላ የሚሄደው የጀርባ ፍተሻ የሰራተኛውን የሱቅ ስም ከ`users/{uid}` ይገለብጣል፤ ለሰራተኛ እዚያ የሱቅ ስም የለም → ባዶ ይሆናል → በሚቀጥለው መክፈት `main.dart` "ሱቅ የለውም" ብሎ ወደ connection ገጽ ይልከዋል።

**የተሰራው:**
- `global_error_handler.dart` — ለሰራተኛ የሱቅ መስኮች አይገለበጡም።
- `main.dart` — ሰራተኛ የሱቅ ስሙ ባዶ ከሆነ አንድ ጊዜ ሰርቨሩን ይጠይቃል (6 s፤ የባለቤቱ ተቺ 2026-10-21 — ከ12 ተቀንሷል)፦ ተገናኝቷል → ስሙ ይመለሳል፤ ኢንተርኔት የለም ወይም ከ6 ሰከንድ በላይ ከዘገየ → ወደ PIN ይቀጥላል፤ አልተገናኘም/ተወግዷል → connection ገጽ (እንደበፊቱ)። አሁን የተቆለፉ ስልኮችም በዚህ ይድናሉ።
- `employee_main_screen.dart` — ተገናኝቶ ስሙ ባዶ ከሆነ ይመዘግባል፤ ፈጽሞ ያልተገናኘ ሰራተኛ ወደ connection ገጽ ይላካል (O62 online ክፍል)።
- `firebase_service.dart` — `EmployeeConnectionCheck.shopLabel` (ባዶ የማይሆን ስም)።
- **O59 boot clock:** 🆕 Kotlin `MainActivity` → `elapsedRealtime` (ስልኩ ሲተኛም የሚቆጥር፣ ሰዓት ሲቀየር የማይለወጥ የAndroid ቆጣሪ)። `RequestClock` ከዚህ ቆጣሪ ጋር ይታሰራል (anchor)፤ አፑ ሲመለስ ትክክለኛው ጊዜ ያለ ኢንተርኔት ይሰላል፤ ሰርቨር ሲገኝ ብቻ ይታደሳል። የድሮ native build ከሆነ ወደ ድሮው (ሰርቨር ጠብቅ) ይመለሳል።

**📁 ፋይሎች:** ✏️ `android/.../MainActivity.kt` · ✏️ `lib/main.dart` · ✏️ `lib/services/global_error_handler.dart` · ✏️ `lib/services/firebase_service.dart` · ✏️ `lib/employee_screens/employee_main_screen.dart` · ✏️ `employee_home_tab.dart` · ✏️ `request_clock.dart`። Rules አልተነኩም።

**✅ የተረጋገጠ:** Dart parse · `git diff --check` · የተቺ ግምገማ (ምክንያቱን አረጋግጧል፤ 1 high — የanchor frame ከሰርቨር ማስተካከያ በኋላ — እና 2 medium — background sync፣ ያልተገናኘ ሰራተኛ dashboard ላይ መቅረት — ተስተካክለዋል፤ ከማስተካከያው በኋላ ዳግም አልተገመገመም)።
**📋 ያልተረጋገጠ:** Kotlin compile (Gradle — ባለቤቱ)፣ analyze/test፣ ስልክ። **⚠️ Kotlin ስለተቀየረ ሙሉ rebuild ያስፈልጋል (hot reload በቂ አይደለም)።**

**🧪 የባለቤቱ ሙከራዎች:** 30. ተገናኘ ሰራተኛ አፑን ሙሉ በሙሉ ዘግቶ 2 ጊዜ ይክፍት → ሁለቱም ጊዜ dashboard (connection ገጽ አይደለም)። 31. ዳታ አጥፍቶ ጥያቄ ይዞ ወደ Home → ሰዓቱን 1 ሰዓት ወደፊት → ወደ አፑ → ቆጣሪው ትክክል (ዳታ ሳያበራ)። ከዚያ ሰዓቱን መልሶ → አሁንም ትክክል። ከዚያ የቀደሙት 2–14።

**የባለቤቱ ተቺ (batch 3፣ 2026-10-21):** (1) High "cold start ላይ anchor በስልክ ሰዓት" — አልተቀየረም፦ አፑ ተዘግቶ ሲከፈት ጥያቄዎቹ የሚመለሱት ከሰርቨር ብቻ ነው (ያለ ኢንተርኔት ምንም ጥያቄ አይመለስም፣ አዲስም አይፈጠርም)፤ ኢንተርኔት ካለ ሰርቨር ሰዓት anchor-ውን ያስተካክላል። ስለዚህ የሚቆጠር የተሳሳተ ጥያቄ የለም። (2) Medium "`serverRole == 'owner'` ይሁን" — አልተቀየረም፦ role `pending` (የተወገደ ሰራተኛ) ሲሆን የሱቅ መረጃ መጽዳት አለበት፤ ሀሳቡ የድሮውን የሱቅ ስም ያስቀራል (fail-open)። (3) Medium "12 ሰከንድ" — ተቀብያለሁ፦ 6 ሰከንድ።

## 14. Owner phone test 2026-10-21 + small fixes (batch 4)

**ውጤት (batch 1–3 ከተተገበሩ በኋላ):** 1–11 ✅ (2 = O71 ተስተካክሏል፤ 5 = ያለ ዳታ ቆጣሪ ትክክል)፤ 12 አልተዘገበም፤ 13 ✅ (አዲስ ሱቅ አልተፈጠረም) ግን መልዕክቱ ግልጽ አይደለም፤ 14 Premium ❌ — አፑ ላይ ምንም አይለወጥም (ምክንያቱ ገና አልታወቀም፤ የbusiness ሰነዱ ምስል ተጠይቋል)።
**የተስተካከለ (የተቺ ግምገማ የለም — ባለቤቱ፦ ለትንንሾቹ አታስገምግም):** (1) "ከወረፋ ተወግዷል" snackbar ለረጅም ጊዜ ይቆይ ነበር → ከ3 ሰከንድ በኋላ ይዘጋል። (2) ሰራተኛ ሲወገድ/ግብዣ ሲሰረዝ "በማስወገድ ላይ…" → ሰርቨሩ ሲያረጋግጥ ብቻ "ተወግዷል"፤ ካልተሳካ ምክንያቱ (ኢንተርኔት የለም / ደካማ)። `cancelConnectionRequest` 8 s timeout አገኘ (ያለ ኢንተርኔት ለዘላለም ይጠብቅ ነበር)። ገደብ፦ timeout ከሆነ ጽሁፉ በFirestore ወረፋ ይቀራል እና ኢንተርኔት ሲመጣ ሊፈጸም ይችላል። (3) ግብዣ ሲከሽፍ "ንግድዎን ማግኘት አልተቻለም" ፋንታ "ሰራተኛውን መጋበዝ አልተቻለም፦ ኢንተርኔት የለም" ወይም "…ኢንተርኔቱ ደካማ ነው"።
**ፋይሎች:** `manage_employees_page.dart` · `employee_home_tab.dart` · `firebase_service.dart`። ✅ Dart parse · `git diff --check`። 📋 analyze/ስልክ።

## 15. O72 — ከተወገደ በኋላ ወደ ስልክ ማስገቢያ መመለስ (2026-10-21)

ባለቤቱ፦ ሰራተኛው ከተወገደ በኋላ role selection ላይ ይቀራል፤ back "ከአፑ ውጣ" ብቻ ይል ነበር። አሁን back (የስልኩ ወይም አዲሱ ከላይ ግራ ያለው ቀስት) → ስልክ ማስገቢያ (`LoginPage`)፤ Firebase sign-out አይደረግም። ያው ቁጥር በዚያው ስልክ → PIN ብቻ (ያለው የ"same trusted device" ፍተሻ) → role selection፤ ሌላ ቁጥር → OTP። ፋይል፦ `lib/auth_screens/role_selection_page.dart` (የማይጠቅመው exit dialog import እና `isAmharic` ተወግደዋል)። ✅ Dart parse። 📋 ስልክ። 🧪 32. ሰራተኛውን ያስወግዱ → role selection → back → ስልክ ማስገቢያ → ያው ቁጥር → PIN → role selection። 33. ሌላ ቁጥር → OTP ይጠየቃል።

**የባለቤቱ ተቺ (O72፣ 2026-10-21):** (1) HIGH "ሌላ ቁጥር ሲገባ የድሮው መረጃ ይቀላቀላል" — አልተቀየረም፦ `otp_verification_screen.dart` (L177–183) OTP ሲሳካ `authUid` ከተለየ የድሮውን መለያ local መረጃ (`clearAccountScopedLocalState`) ቀድሞ ያጸዳል፤ OTP ካልተጠናቀቀ ምንም አይቀየርም — አፑ ሲከፈት ወደ ያው (A) PIN መመለሱ የታሰበ ነው (ባለቤቱ፦ "ያው ስልክ ከሆነ የኔ ፍሰት ይጠበቅ")። (2) MEDIUM ሚና እየተመዘገበ back — ተቀብያለሁ፦ `_saving` ሲሆን back እና ቀጥል ይቆለፋሉ። (3) LOW ቋንቋ — ተቀብያለሁ፦ `LoginPage` የ`AppSession.language` ይከተላል።
