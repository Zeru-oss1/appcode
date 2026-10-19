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
