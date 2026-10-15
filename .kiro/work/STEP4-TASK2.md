# STEP 4 / TASK 2 — Models & Entitlements (`Entitlements`, `PaymentRequest`, `PaymentEvent`, `Claim`)

| | |
|---|---|
| **Step / Task** | Step 4 / Task 2 — MASTER_GUIDE §5.5.1 · PREMIUM_SPEC §4.1 |
| **ቀን** | 2026-10-15 |
| **ሁኔታ** | 📋 ኮድ እና unit test ተጽፈዋል (የባለቤቱ `flutter test` ማረጋገጫ ይጠበቃል) |
| **የሰራው** | ClickUp Brain (Gemini 4 Argon) — በባለቤቱ ምርጫ (O41 ተዘሏል) |

---

## 1. የተሰራው — በቀላል ቋንቋ

ባዶ የነበረው `lib/models/` ማህደር ተሞልቷል፦ የሱቁን ፕሪሚየም/ነፃ ገደብ የሚይዘው `Entitlements`፣ የሰራተኛ የክፍያ ጥያቄ (`PaymentRequest`)፣ የባለቤቱ የባንክ ክፍያ (`PaymentEvent`) እና የሁለቱ ማዛመጃ (`Claim`) ተፈጥረዋል።
በተጨማሪም አፑ የሱቁን ገደቦች (20/50 ክፍያ፣ 7/14 ቀን፣ 1/2 ሰራተኛ፣ 2/5 ባንክ) ከአንድ ቦታ ብቻ (`businesses/{businessId}`) እንዲያነብ እና ሲወጡ (logout) ጠባቂው እንዲቆም `EntitlementsService` ተገንብቷል።

## 2. ለምን አስፈለገ

ከዚህ በፊት `lib/models/` ባዶ ነበር እና የፕሪሚየም ምልክት በሶስት የተለያዩ ቦታዎች ተበታትኖ ነበር (`PREMIUM_SPEC.md` §2.1)። ከ Task 4 እስከ Task 11 ያሉት ስራዎች ሁሉ የሚቆሙት በእነዚህ 4 ሞዴሎች እና በ `EntitlementsService` ላይ ስለሆነ መጀመሪያ መሰራት ነበረባቸው።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `lib/models/entitlements.dart` | የሱቅ ገደቦች ሞዴል (Free: 20/7/1/2 · Premium: 50/14/2/5 · fail-closed default `Entitlements.free`) |
| `lib/models/payment_request.dart` | የሰራተኛ ክፍያ ጥያቄ ሞዴል (`amountMinor` በሳንቲም፣ 30-ደቂቃ TTL፣ 10–50,000 ብር ክልል) |
| `lib/models/payment_event.dart` | የባለቤት የባንክ ክፍያ ሞዴል (`eventId == referenceId` idempotency፣ ጥሬ SMS እና ቀሪ ሂሳብ ወደ Firestore አይልክም) |
| `lib/models/claim.dart` | የክፍያ ጥያቄ እና የገባ ክፍያ ማዛመጃ ሞዴል (`CLAIM_{eventId}` deterministic ID፣ `pendingVerification`) |
| `lib/services/entitlements_service.dart` | `businesses/{businessId}` ላይ አንድ listener የሚያስኬድ፣ ሲወጡ `stop()` የሚደረግ፣ ስህተት ሲፈጠር ወደ `Entitlements.free` የሚመለስ service |
| `test/task2_models_and_entitlements_test.dart` | ለ `Entitlements` (free, valid premium, expired, missing doc/field) እና ለ3ቱ ሞዴሎች የተጻፈ unit test |
| `.kiro/work/STEP4-TASK2.md` | ይህ የስራ ሪፖርት |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/services/app_session.dart` | `_stopPaymentListeners()` ውስጥ `EntitlementsService().stop()` ተጨመረ (logout/lock/switch/delete ላይ listener እንዳይፈስ — RDP-25 ④) |
| `.kiro/MASTER_GUIDE.md` | §5.5.1 ስር የ Task 2 models & EntitlementsService checkbox + ወደ `work/STEP4-TASK2.md` ሊንክ |
| `.kiro/PROGRESS.md` | የ"አሁን ያለንበት" ሳጥን እና የ 2026-10-15 አዲስ ረድፍ ከታች ተጨመረ |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| ምንም | ምንም ፋይል አልተሰረዘም (ህግ 4) |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/models/entitlements.dart`
2. `lib/services/entitlements_service.dart`
3. `lib/models/payment_request.dart`
4. `lib/models/payment_event.dart`
5. `lib/models/claim.dart`
6. `lib/services/app_session.dart`
7. `test/task2_models_and_entitlements_test.dart`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | Static code & contract verification፦ የ4ቱ ሞዴሎች fields ከ `firestore.rules` እና `PREMIUM_SPEC.md` §3/§4.1 ጋር መስማማታቸው፣ `git apply --check` ንጹህ መሆኑ |
| 📋 **ኮድ ተጽፏል ብቻ** | `flutter test` እና `flutter analyze` አልተሄዱም (ህግ 14 — ባለቤቱ ያስኬዳል) |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. በ VS Code ተርሚናል `git apply step4_task2_models_entitlements.patch` ማድረግ<br>2. `flutter test test/task2_models_and_entitlements_test.dart` ማስኬድ (ሁሉም 9 tests ማለፍ አለባቸው)<br>3. `flutter analyze lib/models lib/services/entitlements_service.dart` ማስኬድ (ምንም error መኖር የለበትም) |

---

## 5. 💎 Premium ማረጋገጫ ([`PREMIUM_SPEC.md`](../PREMIUM_SPEC.md) §8)

- [x] የትኞቹን entitlements ይገነባል? → `maxEmployees` (1/2), `dailyPaymentLimit` (20/50), `retentionDays` (7/14), `allowedBanks` (2/5), `canManualEntry` (false), `canExportData` (false), `reportsLevel` (basic)
- [x] ሁሉም ከ `businesses/{businessId}` (`subscriptionTier` + `premiumExpiresAt`) ይነበባሉ፤ `premiumExpiresAt` ካለፈ ወይም doc ከጠፋ በራሱ ወደ `Entitlements.free` ይመለሳል (fail-closed)
- [x] `firestore.rules` አልተነካም (R1+R2 ቀድሞ deployed ናቸው)
- [x] Unit test ተጽፏል (`test/task2_models_and_entitlements_test.dart`፦ free default, valid premium, expired premium, missing doc/field, `stop()` reset)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ ([`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §6.1.1)

- [x] `EntitlementsService` snapshot callback፣ `onError`፣ `init()` እና `stop()` ሁሉም በ `try/catch` ተጠቅልለዋል
- [x] ባዶ `catch (_) {}` በ service/listener ላይ የለም — ሁሉም `runtimeType` ብቻ log ያደርጋሉ (ጥሬ SMS ወይም ሚስጥራዊ ID ወደ log አይገባም — RDP-21)
- [x] Fail closed ተጠብቋል (`Entitlements.free`፣ invalid model map `null` ይመልሳል)
- [x] UI thread ላይ ከባድ ስራ የለም
- [x] `PaymentEvent.toFirestoreCreateMap()` `localRawPayload`፣ `balanceMinor` እና ያልተሸፈነ አካውንት ቁጥር በፍጹም አያካትትም (RDP-19 · RDP-20)

---

## 7. ⚠️ ያልተሰራ / የቀረ

- ነባር ስክሪኖችን (`manage_employees_page.dart`, `payment_limit_service.dart`, `bank_filter_service.dart`) ከ `EntitlementsService` ጋር ማገናኘት በየራሳቸው Tasks (Task 4, 6, 7, 8, 10, 11) እና በ `O36`/`O37` የሚሰራ ነው (ህግ 3፦ ያልተጠየቀ ነባር ኮድ አልተነካም)።
- የ D26 native SQLite all-status 7/14-day physical delete እና bounded owner-client Firestore cleanup (` §5.5.1` persistence/retention prerequisites) ራሳቸውን የቻሉ ቀጣይ ንዑስ ስራዎች ናቸው።
- Step 3 የቀሩት ነጥቦች (የአማርኛ outgoing sample እና parser header alignment) እንዳሉ ይጠበቃሉ።

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| አዲስ ከወሰን ውጭ የተገኘ ችግር የለም (`O36`, `O37`, `O38` ቀድሞ በ `SIDE_TASKS.md` ተመዝግበዋል) | — | — |

## 9. ➡️ ቀጣዩ ስራ

- ባለቤቱ `flutter test test/task2_models_and_entitlements_test.dart` አሂዶ ካረጋገጠ በኋላ፦ የ §5.5.1 ቀሪ persistence/retention ስራ ወይም **Step 4 / Task 4 — Employee payment request form (§5.5.2)**።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **immutable (የማይቀየር)** | አንድ እቃ ከተፈጠረ በኋላ በውስጡ ያሉት ቁጥሮች በስህተት እንዳይቀየሩ `final` አድርጎ መቆለፍ። መቀየር ሲያስፈልግ አዲስ እቃ ይፈጠራል እንጂ ነባሩ አይነካም። | `Entitlements`፣ `PaymentRequest`፣ `PaymentEvent` እና `Claim` ሁሉም `const` እና `final` ናቸው። |
| **TTL (Time-To-Live / የአገልግሎት ጊዜ)** | አንድ ጥያቄ የሚቆይበት የጊዜ ገደብ፤ ጊዜው ካለፈ በኋላ በራሱ "አገልግሎቱ አብቅቷል (expired)" ይባላል። | `PaymentRequest` ከተፈጠረ ከ30 ደቂቃ በኋላ (`expiresAt`) ያበቃል፤ ከ7/14 ቀን የክፍያ ታሪክ ቆይታ የተለየ ሰዓት ነው። |
