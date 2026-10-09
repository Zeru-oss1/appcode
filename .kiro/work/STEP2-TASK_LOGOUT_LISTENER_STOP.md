# [STEP 2 / G18] — ከወጡ በኋላ የ Firestore listener ይቆም (logout listener stop)

| | |
|---|---|
| **Step / Task** | Step 2 — Device Verification / identity-logout correction (G18 · O7) |
| **ቀን** | 2026-10-09 |
| **ሁኔታ** | ⚠️ በከፊል — 📋 ኮድ ተጽፏል፣ በስልክ **አልተፈተነም** |
| **የሰራው** | Claude (Opus 5) — VS Code |

---

## 1. የተሰራው — በቀላል ቋንቋ

በፊት፦ ባለቤቱ "ውጣ" (logout) ሲል የመግቢያ ገጽ ይመለስ ነበር፣ ግን አፑ **አሁንም** ከ Firebase የዚያ
ሱቅ ክፍያ መዝገብ ላይ "አዲስ ነገር ሲኖር ንገረኝ" ብሎ የቀመጠው ጠባቂ **አልቆመም** ነበር።

አሁን፦ ውጣ ሲባል ያ ጠባቂ **ወዲያው ይቆማል** — ከዚያ በኋላ session ይጠረጋል። ተመሳሳዩ ነገር
"መለያ ቀይር" እና "መለያ ሰርዝ" ላይም ይሰራል።

## 2. ለምን አስፈለገ

ሁለት ጉዳት ነበረው፦

1. **ወጪ** — ጠባቂው (listener) እንዳለ ስለሚቀር በየለውጡ Firebase ላይ ማንበብ ይቆጥራል።
   ነፃው plan (Spark) በቀን 50,000 ማንበብ ብቻ ነው የሚፈቅደው። ብዙ ሱቅ ሲገባና ሲወጣ
   ጠባቂዎቹ ይደራረቡና **የሁሉም ሱቅ** ማንበብ ያቆማል (Rule 12 · Rule 21)።
2. **ማንነት** — ከወጡ በኋላ የቀደመው ሱቅ ክፍያ ወደ UI ሊመጣ ይችላል። "ወጥቻለሁ" እና
   "አፑ አሁንም ያነባል" በአንድ ጊዜ መሆን አይችሉም (RDP-26)።

ይህ በ [`RUNTIME_DATA_POLICY.md`](../RUNTIME_DATA_POLICY.md) §10 ላይ **G18** ተብሎ
የተመዘገበ ጉድለት ነው፦ *"`stop()` method አለ ግን ምንም caller የለውም"*። አሁን caller አለው።

**የሚያሟላው policy፦** RDP-25 ④ (logout ሁሉንም ንቁ listener ያቁም) · RDP-29 ②
(ማንነት/ንግድ ሲቀየር የአሮጌው listener ይቆም) · §4.1 ሠንጠረዥ "Firestore listener = ይቆም"
ለ logout · role መቀየር · ንግድ መቀየር · መለያ መቀየር · መለያ መሰረዝ።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `.kiro/work/STEP2-TASK_LOGOUT_LISTENER_STOP.md` | ይህ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `lib/services/app_session.dart` | `payment_messages_service.dart` import · አዲስ private `_stopPaymentListeners(reason)` (try/catch + debugPrint) · በ `clearSession()` · `clearAccountScopedLocalState()` · `deleteAccount()` **መጀመሪያ መስመር** ላይ ጥሪ |
| `.kiro/MASTER_GUIDE.md` | §5.3 ላይ አንድ ረድፍ (ሊንክ ብቻ) |
| `.kiro/PROGRESS.md` | አንድ ረድፍ + "አሁን ያለንበት" ሳጥን |
| `.kiro/work/STEP2-OPEN_ISSUES.md` | O7 ሁኔታ ተቀየረ (ረድፍ አልተሰረዘም) |
| `.kiro/GLOSSARY.md` | አንድ አዲስ ቃል (append) |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| — | ምንም አልተሰረዘም |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/services/app_session.dart`  ← **ዋናው** (ይህ ብቻ ነው የኮድ ለውጥ)
2. `lib/services/payment_messages_service.dart`  ← አልተቀየረም፣ ግን `stop()` ምን እንደሚያደርግ ለማየት

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | **Static inspection ብቻ**፦ (a) `PaymentMessagesService` በ repo ውስጥ **አንድ** ጊዜ ብቻ ተገልጿል — ሌላ ተመሳሳይ ስም የለም · (b) `clearSession()` 4 caller አለው (owner drawer · owner more/logout_section · employee more dialogs · offline gate) — አራቱም አሁን በ choke point ተሸፍነዋል · (c) `AccountSwitchService.switchAccount()` `clearSession()` **አይጠራም** ስለዚህ ለብቻው `clearAccountScopedLocalState()` ውስጥ ተሸፍኗል · (d) `stop()` ምንም Firestore ጥሪ አያደርግም (`FirebaseFirestore.instance` አይነካም) ስለዚህ Firebase ገና ባልተነሳበት ጊዜ ቢጠራም አያወድቅም · (e) import cycle የለም (`payment_messages_service.dart` `dart:async` + `cloud_firestore` ብቻ ያመጣል) |
| 📋 **ኮድ ተጽፏል ብቻ** | `flutter analyze` · `flutter build` · `flutter test` **አልተሄዱም** (ህግ 14 — ባለቤቱ ያደርጋል)። በስልክ አልተፈተነም። ⚠️ VS Code Dart analyzer የ"unused import" ማስጠንቀቂያ **አሳይቷል** — ያ snapshot የተነሳው helper ከመጨመሩ **በፊት** ነው (import የተጨመረበት ቅጽበት)፤ import አሁን `app_session.dart:128` ላይ ተጠቅሟል። ባለቤቱ analyze ሲሄድ ይረጋገጣል |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. `flutter analyze` → በ `app_session.dart` ላይ ስህተት/unused-import **አለመኖሩን** ያረጋግጡ<br>2. `flutter run` → እንደ ባለቤት ይግቡ → Messages/Home ገጽ ይክፈቱ<br>3. "ውጣ" (logout) ይጫኑ → መግቢያ ገጽ ይምጣ<br>4. log ላይ `[AppSession] Firestore payment listener stopped — clearSession() — logout` የሚል **አንድ** መስመር ይታይ<br>5. ዳግም በ PIN ይግቡ → Messages ገጽ ክፍያዎቹ **እንደተለመደው ይታዩ** (listener እንደገና መጀመሩ ማረጋገጫ ይህ ነው)<br>6. (debug build ላይ) "🧪 Switch Account" ይጫኑ → ተመሳሳይ መስመር `clearAccountScopedLocalState()` ተብሎ ይታይ |

---

## 5. 💎 Premium ማረጋገጫ ([`PREMIUM_SPEC.md`](../PREMIUM_SPEC.md) §8)

- [x] የትኞቹን entitlements ያነባል? → **ምንም**። ይህ task lifecycle ብቻ ነው
- [x] ቋሚ ቁጥር የለም — ምንም ቁጥር አልተጻፈም (ነባሩ `limit(20)` በ `payment_messages_service.dart` ላይ **አልተነካም**)
- [x] ገደብ አያስፈጽም — `firestore.rules` **አልተነካም**
- [x] Test፦ የለም (ህግ 14 — ባለቤቱ analyze/test ያሄዳል)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ ([`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §6.1.1)

- [x] **try/catch** — `_stopPaymentListeners()` ሙሉ በሙሉ try/catch ውስጥ ነው። listener teardown ቢወድቅ **logout አይቆምም**
- [x] **ባዶ catch የለም** — `catch (e)` ይይዛል፣ ከዚያ `debugPrint` ያደርጋል። log ላይ `e.runtimeType` ብቻ — ጥሬ SMS · ስም · ገንዘብ · businessId **አይገባም** (Rule 11)
- [x] **fail closed** — ቅደም ተከተል፦ **መጀመሪያ listener ይቆም፣ ከዚያ session ይጠረግ**። ግማሽ የተጠረገ ማንነት ላይ callback አይደርስም። `stop()` ራሱ generation++ ያደርጋል → የዘገዩ callback ይወድቃሉ
- [x] **UI thread** — ከባድ ስራ የለም። `stop()` = subscription cancel + list clear (sync፣ microsecond)
- [x] **query LIMIT** — አዲስ query አልተጨመረም። ነባሩ `limit(20)` እንዳለ ነው
- [x] **ክፍያ አይጠፋም (Rule 6)** — ይህ ለውጥ **Firestore ማንበቢያ** ላይ ብቻ ነው። native SQLite · capture · sync worker · `paymentEvents` መጻፍ **ምንም አልተነካም**። RDP-27 (logout ያልተላኩ ክፍያዎችን አይሰርዝ) ተጠብቋል

---

## 7. ⚠️ ያልተሰራ / የቀረ

- **G1 አልተዘጋም** — `clearSession()` አሁንም፦ `FirebaseAuth.signOut()` አይጠራም · native businessId አያጠራም · `AppSession.businessId` በ memory እና በ prefs **ይቀራል**። ይህ የተለየ በባለቤቱ መፈቀድ ያለበት task ነው (RDP §10.3፦ G1/G8/G18 → Step 2 identity corrections)
- **ሌሎች listener አልተነኩም** — `FirebaseService.listenToOwnerConnections` / `listenToConnectionRequests` (G19፦ `LIMIT` የላቸውም) በ logout ላይ አይቆሙም። የ screen `dispose()` ይሰርዛቸዋል፣ ግን choke point ውስጥ አልገቡም። ለብቻው የተፈቀደ lifecycle task ይፈልጋል
- `OrphanEventChecker.stop()` አልተነካም (የ Firestore listener አይደለም)
- `payment_messages_service.dart` **አልተቀየረም** — `stop()` እንዳለ ነው

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| `clearSession()` businessId አያጠራም · `signOut()` አይጠራም → ከወጡ በኋላ capture/sync ይቀጥላል (G1) | `lib/services/app_session.dart` · native | 🔴 |
| `isPremium = true` hardcoded + `clearSession()` ላይ ሆን ተብሎ አይጠረግም (G3 — fail **open**) | `lib/services/app_session.dart:41` · 228 | 🔴 |
| `connections` listener `LIMIT` የለውም እና logout ላይ አይቆም (G19) | `lib/services/firebase_service.dart` | 🟠 |

> ሶስቱም **ቀድሞ የተመዘገቡ** gap ናቸው (`RUNTIME_DATA_POLICY.md` §10)። በዚህ task አልተነኩም።

## 9. ➡️ ቀጣዩ ስራ

**አልተቀየረም፦** ባለቤቱ VS Code ላይ build ያድርግ፣ ከዚያ የስልክ ፈተና
([STEP2-TASK_SYNC_HARDENING](STEP2-TASK_SYNC_HARDENING.md) §6) — S1 · S2።
ይህ task ያንን **አያስቀርም**፤ ከእሱ ጋር አንድ ላይ ይፈተናል (§4 🧪 ደረጃ 1–6)።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **listener leak (ፍሳሽ)** | ጠባቂው ስራው ካለቀ በኋላ ሳይቆም መቅረት። ዝም ብሎ ያነባል፣ quota ይበላል፣ የአሮጌ ውሂብ ያመጣል | `stop()` ተጽፎ ነበር ግን **ማንም አይጠራውም** ነበር — ያ ነው ፍሳሽ። አሁን logout ይጠራዋል |
| **choke point (አንድ መውጫ)** | ተመሳሳይ ስራ በ4 ቦታ ከመድገም ይልቅ **ሁሉም የሚያልፍበት አንድ ቦታ** ላይ መጻፍ | "ውጣ" 4 የተለያየ ገጽ ላይ አለ። አራቱንም ከመንካት ይልቅ ሁሉም የሚጠራው `clearSession()` ውስጥ **አንድ** መስመር ተጨመረ — ነገ 5ኛ ገጽ ሲጨመር አይረሳም |

- [x] አዲስ ቃላት በ [`GLOSSARY.md`](../GLOSSARY.md) ላይ ተጨምረዋል (2 መስመር append፤ ነባሩ አልተቀየረም)

---

**✔️ ከመዝጋት በፊት፦**
- [x] `MASTER_GUIDE.md` §5.3 — ረድፍ + ሊንክ ተጨምሯል
- [x] `PROGRESS.md` — አንድ ረድፍ ተጨምሯል
- [x] `GLOSSARY.md` — 2 ቃል ተጨምሯል
- [x] `STEP2-OPEN_ISSUES.md` — O7 ሁኔታ ተዘምኗል (ረድፍ አልተሰረዘም)
