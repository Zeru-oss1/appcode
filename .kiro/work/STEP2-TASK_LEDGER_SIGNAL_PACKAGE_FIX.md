# [STEP 2 / O2] — የ"ወዲያው አድስ" ምልክት ወደ ትክክለኛው አፕ ይላክ (ledger signal package fix)

| | |
|---|---|
| **Step / Task** | Step 2 — Device Verification / O2 (`packageName` shadowing — refresh broadcast) |
| **ቀን** | 2026-10-09 |
| **ሁኔታ** | ⚠️ በከፊል — 📋 ኮድ ተጽፏል፣ **አልተcompile ተደረገም**፣ በስልክ አልተፈተነም |
| **የሰራው** | Claude (Opus 5) — VS Code |

---

## 1. የተሰራው — በቀላል ቋንቋ

ክፍያ ሲገባ አፑ በስልኩ መዝገብ ላይ ካስቀመጠ በኋላ "ገጹን ወዲያው አድስ" የሚል **ምልክት** ይልካል።
ያ ምልክት ግን በስህተት ወደ **የመልዕክት (SMS) አፑ** ይላክ ነበር — ወደ PayBirr አልነበረም።
የ SMS አፑ ውስጥ ይህን ምልክት የሚቀበል ምንም የለም፣ ስለዚህ ምልክቱ **ጸጥ ብሎ ይጠፋ** ነበር።

አሁን ምልክቱ ወደ **PayBirr ራሱ** ይላካል።

## 2. ለምን አስፈለገ

ምልክቱ ስለሚጠፋ "ክፍያ ገብቷል → ገጹ **ወዲያው** ይታደስ" የሚለው አልሰራም። የቀረው ማደሻ፦
ገጹን መክፈት · ወደ አፑ መመለስ (resume) · **በየ1 ደቂቃው** timer · በእጅ መጎተት (pull-to-refresh)።
ስለዚህ ባለቤቱ ክፍያ ገብቶ ቁጥሩ እስኪቀየር **እስከ አንድ ደቂቃ** ሊጠብቅ ይችላል።

> ⚠️ **ማስተካከያ ለቀድሞ መዝገብ፦** 2026-10-06 ላይ "immediate refresh በስልክ ተረጋግጧል"
> ተብሎ ተመዝግቧል። ኮዱ እንደሚያሳየው የ broadcast መንገዱ **ሊሰራ አይችልም** ነበር
> (ወደ ሌላ አፕ ይላክ ነበር) — ስለዚህ ያኔ የታየው መታደስ ከ1-ደቂቃው timer / ገጽ መክፈት
> ሊሆን ይችላል። ይህ **ኮድ-ንባብ ነው፣ የስልክ ማስረጃ አይደለም**፤ የቀድሞው ረድፍ አልተሰረዘም።

ይህ በ [`STEP2-OPEN_ISSUES.md`](STEP2-OPEN_ISSUES.md) ላይ **O2** ተብሎ የተመዘገበ ነው
(`PROGRESS.md` 2026-10-08 "🐛 የተገኙ ግን ያልተነኩ" #5 ላይም አለ)።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `.kiro/work/STEP2-TASK_LEDGER_SIGNAL_PACKAGE_FIX.md` | ይህ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/.../PaybirrNotificationListenerService.kt` | **አንድ መስመር**፦ `.setPackage(packageName)` → `.setPackage(applicationContext.packageName)` + 6 መስመር ማብራሪያ comment |
| `.kiro/MASTER_GUIDE.md` · `.kiro/PROGRESS.md` · `work/STEP2-OPEN_ISSUES.md` (O2) · `.kiro/GLOSSARY.md` | መዝገብ ብቻ |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| — | ምንም አልተሰረዘም |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` (መስመር ~304–318)
2. `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` (መስመር 31–74 — ተቀባዩ፣ **አልተቀየረም**)

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | **Static inspection ብቻ** — ሙሉ ሰንሰለቱ ተከታትሏል፦ ① ላኪ፦ `PaybirrNotificationListenerService.kt:309` — **አንድ ብቻ** ነው (repo ውስጥ ሌላ `sendBroadcast` የለም) · ② `packageName` መስመር 177 ላይ `sbn.packageName` (**የ SMS አፑ**) ነው እና `Context.packageName` ን **ይሸፍናል** (shadowing) — መስመር 178 ላይ ለ `classifySmsSource` መጠቀሙ **ትክክል** ነው፣ 311 ላይ መጠቀሙ ስህተት ነበር · ③ ተቀባዩ፦ `MainActivity.kt:40–74`፣ `RECEIVER_NOT_EXPORTED` — ከራሱ አፕ የሚመጣ broadcast ይቀበላል · ④ ከዚያ `onLocalLedgerChanged` → `notification_listener_service.dart:93` → `OwnerLocalLedgerService.notifyChanged()` → `today_payments_page.dart:149` ያዳምጣል · ⑤ `applicationContext` በዚሁ ፋይል ቀድሞ 3 ቦታ ተጠቅሟል (Service → Context) |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin **አልተcompile ተደረገም** · Gradle/`flutter build` አልሄደም (ህግ 14)። በስልክ አልተፈተነም። ⚠️ `main` ቀድሞም ያልተcompile Kotlin ይዟል (`S1`) — ይህ መስመር ከእሱ ጋር አንድ ላይ ይገነባል |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. build ያድርጉ፣ ስልኩ ላይ ይጫኑ<br>2. አፑን **ክፈት አድርገው** Home ገጽ ላይ ይቆዩ<br>3. አዲስ የ Telebirr ክፍያ SMS ይምጣ (ከ10 ብር በላይ)<br>4. ቁጥሩ **በሰከንድ ውስጥ** (ከ1 ደቂቃ ሳይጠብቅ) መቀየሩን ያዩ<br>5. log ላይ **ሁለቱም** መስመሮች ተከታትለው ይታዩ፦ `UI_LEDGER_SIGNAL_SENT` ከዚያ `UI_LEDGER_SIGNAL_FORWARDED`<br>⚠️ ከዚህ በፊት `..._SENT` ይታይ ነበር ግን `..._FORWARDED` **አይታይም** ነበር — ያ ነበር ማስረጃው |

---

## 5. 💎 Premium ማረጋገጫ ([`PREMIUM_SPEC.md`](../PREMIUM_SPEC.md) §8)

- [x] entitlements፦ **ምንም** አላነበበም — ይህ UI-signal routing ብቻ ነው
- [x] ቋሚ ቁጥር፦ **የለም** (ምንም ቁጥር አልተጻፈም)
- [x] `firestore.rules`፦ **አልተነካም**
- [x] Test፦ የለም (ህግ 14)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ ([`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §6.1.1)

- [x] **try/catch** — ነባሩ `catch (e: Exception)` (መስመር 323) ይህን ጥሪ ይሸፍናል። አዲስ try/catch አላስፈለገም፤ ነባሩ አልተነካም
- [x] **ባዶ catch የለም** — `diagnosticFailure("CAPTURE_PERSISTENCE_FAILED ...")` እንዳለ ነው
- [x] **ግላዊነት (Rule 11)** — broadcast **ምንም payload አይይዝም** (action ብቻ)። ጥሬ SMS · ስም · ገንዘብ · reference · businessId አይላክም። `RECEIVER_NOT_EXPORTED` + explicit package = ከአፑ **አይወጣም**። ⚖️ ከዚህ በፊት ወደ **ሌላ አፕ** (SMS app) intent ይላክ ነበር — payload ስላልነበረው መረጃ አልወጣም፣ ግን አሁን ያም ተዘግቷል
- [x] **ክፍያ አይጠፋም (Rule 6)** — SQLite insert · dedup · sync handoff · parser **ምንም አልተነኩ**። ይህ የ UI ምልክት ብቻ ነው፤ ቢወድቅም ክፍያው በስልኩ ተቀምጧል
- [x] **ፍጥነት** — ተመሳሳይ አንድ broadcast። ተጨማሪ ስራ የለም
- [x] **query LIMIT** — አዲስ query የለም

---

## 7. ⚠️ ያልተሰራ / የቀረ

- `packageName` የሚለው local variable **አልተሰየመም** (Rule 3 — አያስፈልግም)። ሽፋኑ (shadowing) እንዳለ ነው፤ ግን ተጠቂው መስመር አሁን `applicationContext.packageName` ን በግልጽ ይጠቀማል እና comment ያስጠነቅቃል
- ክፍያ **ሳይገባ** (parse ያልተሳካ · dedup · insert ያልተሳካ) ምልክት አይላክም — ነባር ባህሪ፣ አልተቀየረም
- Flutter ሞቶ ሳለ የሚገባ ክፍያ ምልክት አያገኝም (ተቀባዩ MainActivity ላይ ነው) — ነባር ዲዛይን፣ ገጽ ሲከፈት ይጫናል

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| Notification insert አሁንም **main thread** ላይ ነው (O8) | `PaybirrNotificationListenerService.kt` መስመር 276–322 | 🟡 |
| ያልታወቀ መልዕክት ለባለቤቱ አይታይም (G24) — `CAPTURE_NOTHING_ELIGIBLE_TO_STORE` ጸጥ ብሎ ይመለሳል | መስመር 271–274 | 🔴 |
| `TRUSTED_SENDERS` ባንክ ማጣሪያ ከ entitlements አያነብም (G25) | ተመሳሳይ ፋይል | 🟠 |

> ሶስቱም ቀድሞ የተመዘገቡ ናቸው። በዚህ task አልተነኩም።

## 9. ➡️ ቀጣዩ ስራ

**አልተቀየረም፦** ባለቤቱ build ያድርግ፣ ከዚያ `STEP2-TASK_SYNC_HARDENING` §6 የስልክ ፈተና።
ይህ ፈተና (§4 🧪) እና [STEP2-TASK_LOGOUT_LISTENER_STOP](STEP2-TASK_LOGOUT_LISTENER_STOP.md) §4
**በአንድ build** አንድ ላይ ይፈተናሉ።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **shadowing (ሽፋን)** | አንድ ስም በሁለት ትርጉም ሲኖር፣ **ቅርቡ** ያሸንፋል። ኮዱ ይሰራል ግን የተሳሳተውን እቃ ይይዛል — compiler ስህተት አይሰጥም | `packageName` በ Android ላይ "የራሴ አፕ" ማለት ነው፤ ኮዱ ግን ከላይ "የ SMS አፑ" ብሎ ሰይሞታል። ስለዚህ ምልክቱ ወደ ሌላ አፕ ሄደ |
| **broadcast (ጥሪ)** | በስልኩ ውስጥ "ይህ ተፈጠረ" ብሎ የሚለቀቅ መልዕክት። ማን እንደሚቀበለው **በግልጽ መወሰን** ይቻላል | Kotlin "ክፍያ ተቀመጠ" ብሎ ይጠራል፣ MainActivity ይቀበላል፣ ወደ Flutter ያሻግራል → Home ይታደሳል |

- [x] አዲስ ቃላት በ [`GLOSSARY.md`](../GLOSSARY.md) ላይ ተጨምረዋል (2 መስመር append)

---

**✔️ ከመዝጋት በፊት፦**
- [x] `MASTER_GUIDE.md` §5.3 — ረድፍ + ሊንክ
- [x] `PROGRESS.md` — አንድ ረድፍ
- [x] `GLOSSARY.md` — 2 ቃል
- [x] `STEP2-OPEN_ISSUES.md` — O2 ሁኔታ (ረድፍ አልተሰረዘም)
