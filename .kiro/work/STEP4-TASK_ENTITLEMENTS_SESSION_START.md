# STEP 4 / SIDE TASK `O44` — Session-level entitlements start

| | |
|---|---|
| **Step / Task** | Step 4 side task — [`SIDE_TASKS.md`](SIDE_TASKS.md) `O44` (🟠 በር ምርጫ፣ ከ Task 2 + Task 4 በኋላ) |
| **ቀን** | 2026-10-15 |
| **ሁኔታ** | ✅ ባለቤቱ 2026-10-15 ሪፖርት አድርጓል፦ `flutter analyze` ተካሂዷል እና የስልክ ፈተናዎች (ደረጃ 2–5) ሁሉም ሰርተዋል · commit `1c836c3` |
| **ፈቃድ** | ባለቤቱ 2026-10-15፦ "እሺ አንድ ታስክ ስራ" (ዕቅዱ ቀድሞ ታይቶ ተቀብሏል) |

---

## 1. የተሰራው — በቀላል ቋንቋ

የ `EntitlementsService` (ነፃ 20/1/7 vs ፕሪሚየም 50/2/14 የሚወስነው) ከዚህ በፊት **የሚጀምረው ከሁለት ገጽ ብቻ** ነበር — "ሰራተኞች አስተዳድር" እና የሰራተኛው Home። ስለዚህ ባለቤቱ ያንን ገጽ **ሳይከፍት** ሌሎቹ ገጾች ሁሉ "ነፃ ተጠቃሚ" ነው ብለው ያነቡ ነበር፤ **የከፈለ ፕሪሚየም ባለቤት የነፃ ቁጥር (20) ያይ ነበር**።

አሁን ማንነቱ **ሲረጋገጥ** (አፑ ሲከፈት · ሲገባ · app-lock ከተከፈተ በኋላ) listener-ው በአንድ ቦታ ይጀምራል።

መውጫው (`_stopPaymentListeners`) **አስቀድሞ አንድ ቦታ ነበረው**፤ የጎደለው **የመግቢያው ጎን** ነበር። አሁን ጥንድ ሆነዋል።

## 2. ለምን እዚህ ተቀመጠ

`ensureOwnerCaptureScope()` ተመርጧል ምክንያቱም በዚያ ነጥብ ላይ **አራቱም** ተረጋግጠዋል፦ ባለቤት መሆኑ (`role == 'owner'`) · የ Firebase `uid` · ባዶ ያልሆነ `businessId` · `generation` ትኩስ መሆኑ (ከወጣ/ከቀየረ አይሰራም)። ከሶስት ቦታ ይጠራል፦ `main.dart:313` (app start) · `pin_login_screen.dart:112` · `existing_user_pin_screen.dart:164`።

🚫 **በ `load()` ውስጥ ሆን ተብሎ አልተቀመጠም** — `load()` የሚሰራው Firebase Auth ከመመለሱ በፊት ነው፤ listener በዚያ ጊዜ ከተጀመረ `firestore.rules` (R1፦ owner-only get) **ይከለክለዋል** → ያለ ጥቅም denied read + fail-closed ወደ free።

`lockApp()` listener-ውን ያቆማል፤ ከተከፈተ በኋላ የ PIN ገጹ `ensureOwnerCaptureScope()` ይጠራል → እንደገና ይጀምራል (G1፦ Lock ≠ Logout ተጠብቋል)።

---

## 3. 📁 የተነኩ ፋይሎች

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/services/app_session.dart` | **+37 መስመር · −0**። አዲስ `_startPaymentListeners(String reason)` (የ `_stopPaymentListeners` ነጸብራቅ፣ try/catch፣ `EntitlementsService().init(businessId)`) + በ `ensureOwnerCaptureScope()` ውስጥ `BEFORE_NATIVE` staleness ፍተሻ ካለፈ በኋላ **አንድ ጥሪ** |

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `.kiro/work/STEP4-TASK_ENTITLEMENTS_SESSION_START.md` | ይህ ሪፖርት |

### 🗑️ ተሰረዘ
ምንም — ምንም ፋይል/function/field አልተሰረዘም (ህግ 4)።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/services/app_session.dart` — **ይህ ብቻ** (ኮድ የተቀየረው አንድ ፋይል ነው)

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **Static ብቻ ተረጋግጧል** | `git diff --numstat` = **1 ፋይል · 37+ · 0−** (ጨምሮ ብቻ) · `_startPaymentListeners` ↔ `_stopPaymentListeners` ጥንድ በ `grep` ተረጋግጧል (1 start · 5 stop) · የ `init()` idempotency ከ [`entitlements_service.dart:57-59`](../../lib/services/entitlements_service.dart#L57-L59) ተነቧል · ባዶ `businessId` → `init()` ራሱ `stop()` ይጠራል ([:50-55](../../lib/services/entitlements_service.dart#L50-L55)) · log ላይ `businessId`/payload **አይገባም** (RDP-21) · ባዶ `catch` **የለም** (ህግ 8) |
| ✅ **ባለቤቱ ሪፖርት አደረገ (2026-10-15)** | `flutter analyze` ተካሂዶ ሰርቷል፤ ከታች የተዘረዘሩት የስልክ ፈተናዎች ሁሉም ሰርተዋል። ዝርዝር log/ቁጥር አልተለጠፈም |
| 📋 **ማስታወሻ** | Unit test **አልተጨመረም** — Firestore listener wiring በ unit test አይረጋገጥም፤ መለኪያው የስልክ ፈተና ነው |
| 🧪 **ባለቤቱ የሚፈትነው** | 1. `flutter analyze lib/services/app_session.dart`<br>2. **ፕሪሚየም ሱቅ** ገብተህ "ሰራተኞች አስተዳድር" **ሳትከፍት** በቀጥታ ወደ Dashboard/የዛሬ ክፍያዎች ሂድ → ገደቡ **50** መሆኑን አረጋግጥ (ከዚህ በፊት 20 ነበር)<br>3. log ላይ `ENTITLEMENTS_LISTENER_STARTED` ይታይ<br>4. **ሙሉ ውጣ** → log ላይ `Firestore payment listener stopped` ይታይ፣ ከዚያ ዳግም ግባ → እንደገና `STARTED` ይታይ<br>5. **app-lock** → ከፈታ በኋላ ገደቡ 50 እንደቀጠለ አረጋግጥ |

---

## 5. 💎 Premium ማረጋገጫ

- [x] የትኞቹን entitlements ይነካል? → **ሁሉንም** (`dailyPaymentLimit` · `maxEmployees` · `retentionDays` · `allowedBanks`) — ምንጩ ቀድሞ ይጀምራል እንጂ አንድም ቁጥር አልተቀየረም
- [x] ቋሚ ቁጥር ተጽፏል? → **አይ**። በዚህ ለውጥ ውስጥ አንድም ቁጥር (`20` `50` `1` `2` `7` `14`) የለም
- [x] Fail-closed ተጠብቋል? → አዎ፦ ባዶ `businessId` → `stop()` → `Entitlements.free` · listener error → `onError` → free

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] `try/catch` + log (`runtimeType` ብቻ) — listener መጀመር ቢወድቅ **login አይቆምም**
- [x] ባዶ `catch (_) {}` **የለም** (ህግ 8)
- [x] log ላይ `businessId` · payload · ጥሬ SMS **የለም** (ህግ 11 · RDP-21)
- [x] `generation`/staleness ፍተሻ **ከጥሪው በፊት** ያልፋል — ከወጣ/ሂሳብ ከቀየረ listener አይጀምርም (G1 cross-account መከላከያ)
- [x] UI thread ላይ ከባድ ስራ የለም — `init()` listener መመዝገብ ብቻ ነው (ህግ 9)
- [x] አንድ doc · አንድ listener — የ Spark quota ተጨማሪ ጫና የለም (ህግ 12)

---

## 7. ⚠️ ያልተሰራ / የቀረ

- `PaymentMessagesService()` አሁንም ከገጾቹ `initState` ይጀምራል (`notifications_log_page.dart:79` · `today_payments_page.dart:139`) — **ሆን ተብሎ አልተነካም** (ህግ 2፦ ከወሰን ውጭ፤ የሚሰራ ኮድ አልፈርስም)። ባለቤቱ ከፈለገ የተለየ task ይሆናል
- **ሰራተኛ** በዚህ መንገድ አያልፍም (`ensureOwnerCaptureScope` `role != 'owner'` ላይ ይመለሳል) — የሰራተኛው listener አሁንም ከ `employee_home_tab.dart:70` ይጀምራል፣ እና ያ ገጽ የሰራተኛው **መጀመሪያ** ገጽ ነው፣ ስለዚህ ክፍተት የለም
- `O44` **አልተዘጋም** — ☑ የሚሆነው የባለቤቱ የስልክ ፈተና ካለፈ በኋላ፣ ከ commit hash ጋር (SIDE_TASKS ህግ 3)

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| `PaymentLimitService().debugSetPremium()` አሁንም በ `load()` እና `save()` ውስጥ ይጠራል (የ P8 ቅርጽ) | `app_session.dart:102` · `:134` | ቀድሞ ተመዝግቧል → `O43` |

## 9. ➡️ ቀጣዩ ስራ

1. ባለቤቱ `flutter analyze` + የ§4 የስልክ ፈተና ያስኬድ → ካለፈ `O44` ☑ ይሆናል
2. ከዚያ **የዕለት ገደቡ ቆጣሪ** ([MASTER_GUIDE §5.5.2](../MASTER_GUIDE.md) አዲሱ `[ ]` ረድፍ · `O36` · `R3`) — ቁጥሩ አሁን በትክክል ይነበባል፣ የሚቆጥረው ግን ጠፍቷል
3. ከዚያ **Step 4 / Task 6 — Matching + atomic claims**

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **idempotent (ድግግሞሽ የማይጎዳው)** | አንድን ትዕዛዝ አንድ ጊዜ ወይም አስር ጊዜ ብትጠራው ተመሳሳይ ውጤት የሚሰጥ። ስለዚህ "ሁለቴ ተጠራ" ብለህ መፍራት አያስፈልግም። | `EntitlementsService.init()` ተመሳሳይ `businessId` ላይ ወዲያው ይመለሳል — ስለዚህ የሁለቱ ገጾች ጥሪዎች **ሳይወገዱ** ቀሩ (ህግ 3)፤ ሁለተኛ listener አይፈጠርም። |
