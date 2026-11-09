# [SIDE_TASKS O8] — SMS መቀበል ከዋናው thread ውጭ + ድግግሞሽ መከላከል + መልሶ ማንበብ

| | |
|---|---|
| **Step / Task** | SIDE_TASKS `O8` (Step 2 / PROGRESS B1) |
| **ቀን** | 2026-11-08 |
| **ሁኔታ** | ☑ ⏳ **በሂደት የሚሞከር** — ባለቤቱ 2026-11-08 ምልክት እንዲደረግ አዘዘ፤ ኮዱ በ`ab7e575` + ይህ diff፤ **የስልክ ሙከራ ገና አልተደረገም** (§4.1፣ 1–13) |
| **የሰራው** | Claude (Hoplite) |

---

## 1. የተሰራው — በቀላል ቋንቋ

አዲስ SMS ሲመጣ አፑ ከአሁን በኋላ ስክሪኑን በሚያንቀሳቅሰው ዋና thread ላይ አይሠራም። ስራው በወረፋ ገብቶ አንድ በአንድ፣ በመጣበት ቅደም ተከተል ይሠራል። አንድ ክፍያ ሁለት ጊዜ እንዳይገባ ምልክቱና ክፍያው በአንድ ጊዜ ይጻፋሉ። ስልኩ አፑን ከገደለው በኋላ፣ አፑ ሲመለስ አሁንም በnotification መስኮቱ ላይ ያሉት SMSዎች (እስከ 12 ሰዓት፣ እስከ 20) እንደገና ይነበባሉ።

## 2. ለምን አስፈለገ

በፊት ማስገባቱ በዋናው thread ላይ ነበር (Rule 9)፤ የተደራረቡ SMSዎች ሲመጡ አፑ ሊዘገይ ይችል ነበር። የድግግሞሽ ምልክቱ ክፍያው ከመግባቱ በፊት ተለይቶ ይጻፍ ስለነበር፣ ማስገባቱ ከወደቀ ክፍያው ለዘላለም "duplicate" ተብሎ ይታገድ ነበር (Rule 6)።

---

## 3. 📁 የተነኩ ፋይሎች

### በ`ab7e575` (ባለቤቱ ያስገባው)
| ፋይል | ምንድነው |
|---|---|
| 🆕 `android/app/src/main/kotlin/com/example/paybirr/CaptureQueue.kt` | ወረፋ (64)፣ አንድ worker፣ የመለያ (uid) ውሳኔ፣ callback id |
| 🆕 `android/app/src/test/kotlin/com/example/paybirr/CaptureQueueTest.kt` | 15 JVM test |
| ✏️ `NativePaymentDatabase.kt` | `storeCapturedPayment` — ምልክት + ረድፍ በአንድ transaction |
| ✏️ `PaybirrNotificationListenerService.kt` | ዋናው thread ይቀበላል ብቻ፤ worker ያስቀምጣል፤ recovery scan |

### በዚህ ተጨማሪ diff (2026-11-08)
| ፋይል | ምን ተቀየረ |
|---|---|
| ✏️ `NativePaymentDatabase.kt` | `storeCapturedPayment(..., recovered)`፤ recovery የጻፈው ረድፍ `created_at` = notification የደረሰበት ሰዓት (postTime)፣ `capture_elapsed`/`capture_boot` አይጻፉም |
| ✏️ `PaybirrNotificationListenerService.kt` | `recovered = recoveryRunning` ያስተላልፋል፤ log `CAPTURE_SQLITE_INSERTED ... source=LIVE/RECOVERY` |
| ✏️ `.kiro/work/SIDE_TASKS.md` | O8 status |
| ✏️ `.kiro/work/QUICK_TASKS.md` | አዲስ `O119` (የKotlin test እንቅፋት) |
| ✏️ `.kiro/PROGRESS.md` · `.kiro/GLOSSARY.md` | አንድ ረድፍ / አንድ ቃል |
| 🆕 `.kiro/work/STEP2-TASK_O8.md` | ይህ ሰነድ |

### 📋 ለውጭ ግምገማ
1. `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` (`storeCapturedPayment`, `eventValues`)
2. `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt`
3. `android/app/src/main/kotlin/com/example/paybirr/PaymentMatchRunner.kt` (`arrivalServerMs` — ያልተቀየረ፣ ለማነጻጸር ብቻ)

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | `CaptureQueue.kt` + `CaptureQueueTest.kt` በ kotlinc 2.3.20 (ፕሮጀክቱ የሚጠቀመው ስሪት) + JUnit 4.13.2 ተጠናቅረው 15/15 አለፉ፣ 6 ጊዜ ተደጋግሞ (ከGradle ውጭ — Gradle አልተሮጠም)። ⚠️ ይህ የተሮጠው ከ2026-11-08 ቋሚ መመሪያ (`CLAUDE.md` v3፣ `kotlinc` ክልክል) **በፊት** ነው፤ ከአሁን በኋላ አይሮጥም |
| 📋 **ኮድ ተጽፏል ብቻ** | `NativePaymentDatabase.kt` እና `PaybirrNotificationListenerService.kt` አልተጠናቀሩም (Android SDK ያስፈልጋቸዋል)፤ ምንም የስልክ ሙከራ የለም |
| 🧪 **ባለቤቱ የሚሞክረው** | ከታች §4.1 |

### 4.1 የስልክ ሙከራ (`flutter run`፣ debug log ውስጥ `PaybirrCaptureDiag` ይፈልጉ)

1. **አንድ ክፍያ** → አንድ ረድፍ፤ log፦ `CAPTURE_SQLITE_INSERTED status=PARSED source=LIVE`
2. **5 ተከታታይ ክፍያዎች (በፍጥነት)** → 5 ረድፍ፣ ምንም አይጎድልም፣ አይደገምም
3. **ተመሳሳይ notification ደግሞ ሲመጣ** (ለምሳሌ SMS አፑ ቡድኑን ሲያድስ) → አዲስ ረድፍ የለም፤ log `CAPTURE_DEDUP_REJECTED reason=DUPLICATE`
4. **Offline → online** → ክፍያው offline ሆኖም ይገባል
5. **Logout / SIM መቀየር** → ሌላ መለያ ረድፍ አያገኝም
6. **App Lock** → መቀበል ይቀጥላል
7. **Notification access አጥፋ → SMS ተቀበል → አብራ** → አንድ ጊዜ ብቻ፤ log `source=RECOVERY`
8. **Force stop → SMS → አፑን ክፈት** → `CAPTURE_RECOVERY_SCAN` ከዚያ `source=RECOVERY`
9. **Reboot** → ከላይ እንዳለው
10. **(አዲስ) ከ2 ሰዓት በላይ የቆየ recovery፦** notification access አጥፋ → እውነተኛ Telebirr ክፍያ ተቀበል (notificationኑን አታጥፋ) → ከ2 ሰዓት በላይ ጠብቅ → access አብራ → ክፍያው አንድ ጊዜ፣ **notificationኑ በደረሰበት ቀን ገቢ ውስጥ** መታየት አለበት (እኩለ ሌሊት ከተሻገረ፣ የትናንቱ ክፍያ የዛሬ መሆን የለበትም — ሙከራ 11)፤ "⚠️ ግምገማ የሚፈልግ" (suspect) መሆን የለበትም
11. **(አዲስ) እኩለ ሌሊት፦** 23:50 አካባቢ access አጥፋ → ክፍያ ተቀበል → ከ00:00 በኋላ access አብራ → ክፍያው በ**ትላንትናው** (notificationኑ በደረሰበት ቀን) ገቢ ውስጥ ይቆጠራል፤ በዛሬው ገቢ ውስጥ መታየት የለበትም
12. **(አዲስ) ድጋሚ recovery፦** ከሙከራ 10 በኋላ access እንደገና አጥፍተህ አብራ → አዲስ ረድፍ የለም፤ log `CAPTURE_DEDUP_REJECTED reason=DUPLICATE`
13. **(አዲስ) የቆየ ክፍያ አዲስ ጥያቄ አይወስድም፦** access አጥፋ → 500 ብር Telebirr ክፍያ ተቀበል → ከ10 ደቂቃ በኋላ ሰራተኛው 500 ብር ጥያቄ ይላክ → access አብራ → የቆየው ክፍያ ለሰራተኛው **መቅረብ የለበትም** (በባለቤቱ ገጽ "ያልተጋራ · ጥያቄ ያልተገኘለት")

### 4.2 የ360° ሰንጠረዥ (ሁኔታ → አደጋ → መከላከያ → ማረጋገጫ)

| ሁኔታ | አደጋ | መከላከያ | ማረጋገጫ |
|---|---|---|---|
| ከ2 ሰዓት በላይ ቆይቶ የተመለሰ እውነተኛ ክፍያ | `suspect` ሆኖ ከዕለቱ ገቢ ይወጣ ነበር | የደረሰበት ሰዓት = postTime (`NativePaymentDatabase.kt` `eventValues`)፤ matcher fallback `PaymentMatchRunner.kt:529-533` | ሙከራ 10 |
| ማታ የደረሰ፣ ጠዋት የተመለሰ | በሚቀጥለው ቀን ይቆጠር ነበር | `created_at` = postTime | ሙከራ 11 |
| ስልኩ ሰዓት ወደ ኋላ ተቀይሮ | `created_at` ወደፊት → ከዛሬ ገቢ ይጠፋል | `minOf(postTime, now)` (ግምገማ nit) | ኮድ ብቻ (📋) |
| ስልኩ ሰዓት በመሀል >5 ደቂቃ ተቀይሮ | የተሳሳተ arrival | `suspect` → ለሰራተኛ አይቀርብም፣ owner ይመረምራል | ግምገማ §3 (📋) |
| ተመሳሳይ notification ደግሞ | 2 ጊዜ መቆጠር | ምልክት + ረድፍ በአንድ transaction (ያልተቀየረ) | ሙከራ 3፣ 12 |
| Recovery ወረፋ ውስጥ ከlive ቀድሞ | live ረድፉ `recovered` ሆኖ ይገባል | postTime ≈ arrival፤ ጉዳቱ የelapsed ጥበቃ መጥፋት ብቻ፣ አይደገምም አይጠፋም | ግምገማ §4 (ተቀባይነት ያለው) |
| ONE_TAP ብቸኝነት (Q3) | `created_at` ከlookback ወጥቶ ሁለተኛ ONE_TAP | ሊቀርብ የሚችል recovery ረድፍ ከ`OFFER_LOOKBACK_MS` ውስጥ ነው (6 ደቂቃ ትርፍ) | ግምገማ §2 (ስሌት፣ 📋) |
| የቆየ ክፍያ (8:00፣ SMS 8:04) አፑ 9:00 ሲነሳ፣ 9:00 ላይ ተመሳሳይ 500 ብር ጥያቄ (ባለቤቱ 2026-11-08) | የ8:00 ክፍያ ለ9:00 ጥያቄ ይቀርባል | ጥያቄ የሚወስደው `createdAt − 3 ደቂቃ ≤ paidAt` ብቻ (`PaymentMatcher.kt:107-108`)። Telebirr፦ paidAt = የባንኩ ሰዓት 8:00 → አይገጥምም። ሰዓት የሌለው ባንክ፦ paidAt = arrival (`BankEventTime.kt:55`)፤ በፊት arrival = 9:00 ስለነበር **ይገጥም ነበር**፣ አሁን = 8:04 → አይገጥምም። ቀሪ፦ notificationኑ በአዲስ SMS ከታደሰ → `O120` | ሙከራ 13 |
| Logout / ሌላ ሱቅ | የሌላ መለያ ረድፍ | `queuedScopeDecision` + `isScopeStillCurrent` (ያልተቀየረ) | ሙከራ 5 |
| ከreboot በኋላ፣ ወይም notificationኑ በአዲስ SMS ታድሶ | postTime አዲሱ ሰዓት ነው → አሁንም `suspect` ሊሆን ይችላል | ከፊቱ አይብስም (በፊት "now" ነበር) | ሙከራ 9 (ቀሪ አደጋ) |

### 4.3 ግምገማ (1 ዙር፣ `claude-opus-5-5`፣ 2026-11-08)

- Blocker የለም። 1–6 (correctness፣ offer/request/claim፣ ሰዓት፣ `recoveryRunning`፣ compile በንባብ፣ ድግግሞሽ) — "no finding"፣ ከሁለት nit በስተቀር።
- 🔧 እቀበላለሁ፦ `created_at` ወደፊት እንዳይሆን `minOf` — ተስተካክሏል።
- ✅ እቀበላለሁ (ሰነድ ብቻ)፦ recovery ከlive ቀድሞ ሲሠራ live ረድፍ `recovered` ይሆናል — ገንዘብ አይነካም።
- 🔧 የtest ክፍተት፦ የ`recovered` ቅርንጫፍ JVM test የለውም (Android `ContentValues` ስለሚፈልግ፣ `O119`)፤ በስልክ ሙከራ 10–12 ይሸፈናል።

---

## 5. 💎 Premium ማረጋገጫ

- ምንም entitlement አይነበብም፤ 20/50/7/14 አልተነኩም። `64`, `20`, `12 h` የወረፋና recovery ገደቦች ናቸው፣ premium አይደሉም።

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] worker፣ recovery፣ store ሁሉ try/catch ውስጥ ናቸው፤ ስህተቱ log ይደረጋል (ባዶ catch የለም)
- [x] fail closed፦ scope ከሌለ ወይም መለያ ከተቀየረ ይጣላል (G1)
- [x] ዋናው thread ላይ parse/DB የለም
- [x] recovery ≤ 20 notification
- [x] ጥሬው SMS ወደ log አይሄድም

---

## 7. ⚠️ ያልተሰራ / የቀረ

- የAndroid ፋይሎች መጠናቀር እና የስልክ ሙከራ (ባለቤቱ)
- `O119` — Gradle ውስጥ የKotlin test መሮጥ አይችልም (ውሳኔ ያስፈልጋል)
- የተሰረዘ notification አይመለስም፤ process ተገድሎ notificationኑም ከተሰረዘ ክፍያው ይጠፋል (ዋስትና የለም)

### 7.1 የባለቤቱ ጥያቄዎች (2026-11-08)

- **በአንድ notification የተጠቃለሉ SMSዎች፦** ከO8 በፊት ተሠርቷል (`extractSegments`፣ በ`59672f4` ውስጥ አለ)። እያንዳንዱ SMS ለብቻው parse ይደረጋል፣ እያንዳንዱ ክፍያ በራሱ reference ይጠበቃል። O41 (የውሸት `127` contact ስም) የተለየ ጉዳይ ነው፤ አልተነካም። PayBirr የሚያነበው **notificationኑን ብቻ** ነው (`NotificationListenerService`)፤ የSMS ሳጥኑን አያነብም፣ SMS permissionም የለውም (`AndroidManifest.xml:49` — `BIND_NOTIFICATION_LISTENER_SERVICE` ብቻ፤ `PaybirrNotificationListenerService.kt:221` የSMS አፑን ስም ብቻ ይጠይቃል)። የቀረ ክፍተት (አልተረጋገጠም)፦ በስልኩ ላይ የሚወጣው **notification ራሱ** "3 new messages" ብቻ ቢይዝና የመልዕክቱን ጽሑፍ ባይይዝ፣ PayBirr የሚያነበው ጽሑፍ የለም (`extractSegments` የሚያነበው የnotificationኑን extras ብቻ ነው፣ `:802-861`)። በየትኛው ስልክ እንዲህ እንደሚሆን አልታየም — ሙከራ 2 ይህን ያሳያል።
- **Recovery 12 ሰዓት፦** ባለቤቱ እንዳለ ይቆይ ብሏል፤ አልተቀየረም።
- **Recovery እንደ "አሁን የደረሰ" ይቆጠር ነበር (ተስተካክሏል፣ matcher አልተነካም)፦** `capture_elapsed` የሚጻፈው ረድፉ ሲገባ ነው፤ matcherኡ (`PaymentMatchRunner.arrivalServerMs`) ይህን "የደረሰበት ሰዓት" ይለዋል። ከ2 ሰዓት በላይ የዘገየ recovery ረድፍ ስለዚህ `suspect` ይሆን ነበር፣ `countsAsIncome` (`owner_local_ledger_service.dart:238`) ደግሞ suspectን ከዕለት ገቢ ያስወጣል። `created_at` = የrecovery ሰዓት ስለነበር፣ ማታ የደረሰ ክፍያ በሚቀጥለው ቀን ገቢ ይቆጠር ነበር። ማስተካከያው በማስቀመጫ በኩል ብቻ ነው፤ matcherኡ፣ የ2 ሰዓቱ ህግና የጊዜ ገደቦቹ አልተቀየሩም።
  - የቀረ ገደብ፦ ለrecovery ረድፍ የደረሰበት ሰዓት የስልኩ ሰዓት (postTime) ነው። ባለቤቱ በመሀል የስልኩን ሰዓት በእጅ ከቀየረ ሊሳሳት ይችላል (ለቀድሞዎቹ ረድፎች ያለው fallback ተመሳሳይ ነው)።
- **Matching ያልተሳካለት ክፍያ በዕለት ገቢ ይቆያል፦** አልተቀየረም፤ ይህ ማስተካከያ recovery ረድፎችንም እዚያው ያስቀምጣል።
- **የባለቤቱ ውሳኔ 2026-11-08 (ሀ)፦** የቆየ ክፍያ አይጣልም፤ በገቢ ውስጥ ይቆያል፣ ለሰራተኛ አይቀርብም። ተጨማሪ "recovery ፈጽሞ አይቀርብም" ህግ **አልተጨመረም**። ዛሬ ያለው ጥበቃ፦ ክፍያ የሚቀርበው ተመሳሳይ መጠን + ባንክ፣ `createdAt − 3 ደቂቃ ≤ paidAt ≤ expiresAt`፣ `arrival ≤ expiresAt`፣ `now ≤ expiresAt + 2 ደቂቃ` ሲሆን ብቻ ነው (`PaymentMatcher.kt:107-118`)፤ ስለዚህ የሚቀርበው recovery ክፍያ ቢበዛ ~20 ደቂቃ የቆየና ጥያቄው በተከፈለበት ጊዜ የነበረ ብቻ ነው (የ5+5+5 ደቂቃ ጥያቄ + 2 + 3)።

## 8. 🐛 የተገኘ ግን ያልተነካ

| ችግር | የት | ደረጃ |
|---|---|---|
| Kotlin unit test በGradle አይሮጥም | `android/app/build.gradle.kts`፣ `NotificationQueueHelperTest.kt`፣ `NotificationFilterTest.kt` | `O119` 🟢 |
| የ127 ክፍያ ያልሆኑ SMSዎች ተደብቀው ይቀመጣሉ | `PaybirrNotificationListenerService.kt` (nothing parsed → one row) | ያለው `O18` — ከO8 ጋር አልተቀላቀለም |

## 9. ➡️ ቀጣዩ ስራ

ባለቤቱ diffኡን ያስገባል → `flutter run` → §4.1 ሙከራዎች። ሙከራው እስኪያልፍ ሌላ task አይጀመርም።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| ወረፋ (queue) | ስራዎች በመጡበት ቅደም ተከተል ተሰልፈው አንድ በአንድ ይሠራሉ። ዋናው thread ይቀበላል ብቻ፣ ስለዚህ ስክሪኑ አይቆምም። | 5 ተከታታይ Telebirr SMS → አንድ worker አንድ በአንድ ያስቀምጣል |
| transaction | ብዙ ጽሑፍ ወይ ሁሉም ይገባል ወይ አንዱም አይገባም። | የድግግሞሽ ምልክቱና ክፍያው በአንድ ይገባሉ፤ ግማሽ የቀረ የለም |
| Recovery scan | አፑ ሲመለስ አሁንም በnotification መስኮቱ ያሉትን SMSዎች እንደገና ያነባል። | Force stop በኋላ የደረሰ ክፍያ አፑ ሲከፈት ይገባል፣ በደረሰበት ሰዓት |

- [x] አዲስ ቃል በ [`GLOSSARY.md`](../GLOSSARY.md) ላይ ተጨምሯል
