# [Step 2 / SIDE `O132`] — Multi-SMS በአንድ Notification + Burst ክፍያ-መያዣ

| | |
|---|---|
| **Step / Task** | Step 2 / SIDE `O132` (Multi-SMS + ተደራርበው የሚመጡ ክፍያዎች) |
| **ቀን** | 2026-11-26 → ተዘግቷል 2026-11-29 |
| **ሁኔታ** | ✅ ተዘግቷል (2026-11-29 በባለቤቱ የስልክ ፈተና እና መመሪያ — ኮድ `main` `5ed19af` / `edf5f17` ላይ አለ) |
| **የሰራው** | AI (በውጭ የንድፍ ግምገማ + የባለቤቱ 2026-11-26 ውሳኔ ተሻሽሎ) |

---

## 1. የተሰራው — በቀላል ቋንቋ

አሁን የባለቤቱ ስልክ የSMS አፕ ሁለትና ከዚያ በላይ የባንክ SMS በአንድ Notification ጽሁፍ (`BigText`) ወይም በፈጣን ተከታታይ update ሲያጣምር፣ 1ኛውን ብቻ ሳይሆን **ሁሉንም** ገቢ ክፍያዎች (Telebirr እንግሊዝኛና አማርኛ፣ CBE፣ BOA፣ Awash) ለየብቻው አንብቦ SQLite ላይ ይመዘግባል።

የተናጠል `MessagingStyle` እና `InboxStyle` መልዕክቶች ከዚህ በኋላ በረዥሙ የተጣመረ `BIG_TEXT` ምክንያት አይጣሉም፤ ወጪ እና ገቢ SMS ቢቀላቀሉም ገቢው አይጠፋም፤ አንድ ክፍያ የሌላውን ደረሰኝ/ስም/ሰዓት አይሰርቅም፤ እንዲሁም በባለቤቱ ውሳኔ ከሱቁ መታሰሪያ ሰዓት በፊት የታተመ የTelebirr/Awash የባንክ ሰዓት ያለው SMS ይጣላል።

## 2. ለምን አስፈለገ

1. **O132 (ህግ 6):** ከአንድ Notification ጽሁፍ 1ኛው ክፍያ ብቻ ይነበብ ነበር፤ 2ኛውና ቀጣዮቹ በዝምታ ይጠፉ ነበር።
2. **የ`extractSegments` መዋጥ:** `MessagingStyle` / `InboxStyle` የተናጠል መልዕክቶች በረዥሙ `BIG_TEXT` ውስጥ ሲካተቱ «አጭር ቅጂ» ተብለው ይጣሉ ነበር።
3. **የመረጃ መደባለቅ (ህግ 5/7):** `CbeSms.kt` ደረሰኝና ቀሪ ሂሳብን ከሙሉ ጽሁፍ ይፈልግ ነበር (የ2ኛውን ደረሰኝ የመስረቅ አደጋ)፤ Telebirr ረዘም ያለውን የላኪ ስም ከሙሉ ጽሁፍ ይመርጥ ነበር።
4. **ወጪ + ገቢ መጣል (ህግ 6):** Telebirr እና Awash ወጪ ቃል በሙሉ ጽሁፍ ሲገኝ ገቢውንም አብረው ይጥሉ ነበር።
5. **የG1 replay ክፍተት (የባለቤቱ 2026-11-26 ውሳኔ):** በBigText-ብቻ ውስጥ ከሱቁ መታሰሪያ በፊት የታተመ Telebirr/Awash SMS ከአዲስ SMS ጋር ቢጣመር እንዳይገባ መጣል አለበት።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/TelebirrSms.kt` | ንጹህ pure-JVM Telebirr (EN+AM) multi-SMS አንባቢ (ለእያንዳንዱ ክፍያ የራሱ slice፣ ወጪ+ገቢ ድንበር፣ O121/O122 ጥበቃ) |
| `android/app/src/main/kotlin/com/example/paybirr/NotificationSegments.kt` | ንጹህ pure-JVM segment መምረጫ (`MessagingStyle`/`InboxStyle` አለመዋጥ)፣ `(provider, reference)` dedup + mirror conflict detection፣ fail-closed `computeSmsCount` |
| `android/app/src/test/kotlin/com/example/paybirr/MultiSmsBurstCaptureTest.kt` | 15 ንጹህ synthetic JUnit 4 ፈተናዎች (4ቱ ባንኮች multi-SMS፣ ድንበር፣ ወጪ+ገቢ፣ truncation፣ segments፣ conflict፣ smsCount፣ G1 bank-time drop፣ 8 KB noise) |
| `.kiro/work/STEP4-TASK_O132.md` | ይህ የስራ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/CbeSms.kt` | `readAll` ተጨመረ፤ እያንዳንዱ CBE ክፍያ በራሱ ድንበር (ቀጣዩ ገቢ / `Dear `) ውስጥ ብቻ ደረሰኝና ቀሪ ሂሳብ ያነባል (`read` እንደነበረ ይቀጥላል) |
| `android/app/src/main/kotlin/com/example/paybirr/BoaSms.kt` | `readAll` ተጨመረ፤ እያንዳንዱ BOA ክፍያ በራሱ ድንበር (ቀጣዩ ገቢ / `Dear `) ውስጥ ይነበባል (`read` እንደነበረ ይቀጥላል) |
| `android/app/src/main/kotlin/com/example/paybirr/AwashSms.kt` | `readAll` ተጨመረ፤ እያንዳንዱ Awash ክፍያ በቀጣዩ ገቢ / ወጪ (`You have sent ETB`) / `Dear ` ይገደባል (`read` እንደነበረ ይቀጥላል) |
| `android/app/src/main/kotlin/com/example/paybirr/BankEventTime.kt` | `isBankTimeBeforeScope(bankTimeMs, scopeEstablishedAtMs)` ተጨመረ (የባለቤቱ 2026-11-26 ውሳኔ) |
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentParser.kt` | `parseAll` ለ4ቱም ባንኮች ተጨመረ (`parse` ለተኳኋኝነት ይቀጥላል)፤ Telebirr ወደ `TelebirrSms` ተዛወረ፤ ወጪ+ገቢ ሲጣመሩ ገቢው ይያዛል፤ per-slice `rawText`፤ `preferUntruncated` ሙሉ reference ያለውን መስመር አይጥልም |
| `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` | `NotificationSegments` + `parseAll` + `timedRefs` multi-SMS + fail-closed `smsCountOf` + G1 `BANK_TIME` drop + `CAPTURE_MIRROR_CONFLICT` (`forceSuspect`) + `CAPTURE_PARTIAL_SKIPPED` + safe batched signals በ`finally` ውስጥ (1×/notification፣ በከፊል ስኬት/exception ጊዜም ይላካል) |
| `.kiro/work/SIDE_TASKS.md` | የ`O132` ሁኔታ ብቻ ተዘመነ (`[ ]` ይቆያል፤ አዲስ side task አልተመዘገበም) |
| `.kiro/PROGRESS.md` | 1 ረድፍ ከታች ተጨመረ |

### 🗑️ ተሰረዘ
| ፋይል | ለምን |
|---|---|
| ምንም | — |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `android/app/src/main/kotlin/com/example/paybirr/TelebirrSms.kt`
2. `android/app/src/main/kotlin/com/example/paybirr/NotificationSegments.kt`
3. `android/app/src/main/kotlin/com/example/paybirr/CbeSms.kt`
4. `android/app/src/main/kotlin/com/example/paybirr/BoaSms.kt`
5. `android/app/src/main/kotlin/com/example/paybirr/AwashSms.kt`
6. `android/app/src/main/kotlin/com/example/paybirr/BankEventTime.kt`
7. `android/app/src/main/kotlin/com/example/paybirr/NativePaymentParser.kt`
8. `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt`
9. `android/app/src/test/kotlin/com/example/paybirr/MultiSmsBurstCaptureTest.kt`

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | የመነሻ 8 ፋይሎች git blob SHA ከ`main` `5923cde` ጋር 100% አንድ መሆኑ · `git diff --check` · በንጹህ LF እና CRLF `5923cde` ላይ `git apply --check` · Python static regex + ቅንፍ/syntax + Rule 8 (ባዶ `catch` የለም) + Rule 11 (ምንም PII log የለም) + Rule 13 (ቋሚ ፕላን ቁጥር የለም) ፍተሻ |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin አልተቀናበረም (ህግ 14) · `./gradlew :app:testDebugUnitTest` (`MultiSmsBurstCaptureTest` + `CbeSmsTest` + `BoaSmsTest` + `AwashSmsTest` + `BankEventTimeCaptureTest`) አልተሮጠም · `flutter analyze` / APK build አልተሄደም · በእውነተኛ ስልክ ፈተናና ፍጥነት (`storeMs`/`sincePostMs`) አልተለካም |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. `./gradlew :app:testDebugUnitTest` አስኪዶ ሁሉም ፈተናዎች (አዲሱ `MultiSmsBurstCaptureTest` 15 + ነባሮቹ) PASS መሆናቸውን ማረጋገጥ። 2. Owner debug APK ጭኖ 2–3 Telebirr (EN/AM) ክፍያዎችን በሰከንዶች ልዩነት (burst) መላክ → ሁሉም ረድፎች Home/Messages ላይ ይታዩ፣ `CAPTURE_NOTIFICATION_SHAPE` / `CAPTURE_SQLITE_INSERTED` / `CAPTURE_TIMING` በlogcat ማረጋገጥ። 3. 2 CBE (እና Premium ሱቅ ላይ BOA/Awash) ክፍያዎችን በሰከንዶች ልዩነት መላክ → ሁሉም ይመዝገቡ (`CAPTURE_TIME_EVIDENCE sms=` ለ1 CBE = 1)። 4. ወጪ («ተልኳል») + ገቢ ከአንድ ባንክ በተከታታይ ሲመጡ ገቢው አለመጣሉን ማረጋገጥ። 5. ዳታ OFF አድርጎ 2–3 burst ክፍያዎችን መቀበል → ሁሉም SQLite/Home ላይ መታየታቸውን፣ ዳታ ሲመለስ መዛመዳቸውን ማረጋገጥ። 6. Full Sign out → Telebirr/Awash SMS → ዳግም መግባት → ከመግባት በፊት የነበረ SMS አለመያዙን (`CAPTURE_REPLAY_BEFORE_SCOPE source=BANK_TIME` / `MESSAGE_TIME`) ማረጋገጥ። |

---

## 5. 💎 Premium ማረጋገጫ

- [x] የትኞቹን entitlements ያነባል? → **ምንም** (ይህ ስራ የnotification capture/parsing ንብርብር ብቻ ነው)
- [x] ቋሚ የፕላን ቁጥር (`20` `50` `7` `14` `1` `2`) አልተጻፈም (Rule 13)
- [x] `firestore.rules` አልተነካም (Rule 12)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] background callback / `parseAll` / `smsCountOf` / `emitPostStoreSignals` / `db.close()` ሁሉም `try/catch` ውስጥ ናቸው
- [x] ባዶ `catch` የለም — ሁሉም ቋሚ ኮድ + `e.javaClass.simpleName` ብቻ log ያደርጋሉ
- [x] fail closed ተጠብቋል (O41 exact sender · G1 scope + `BANK_TIME` drop · O120/D4 fail-closed `smsCount` · mirror conflict → `suspect`)
- [x] UI/main thread ላይ ምንም አዲስ ስራ አልተጨመረም (O8 `CaptureQueue` እንዳለ)
- [x] ጥሬ SMS፣ ስም፣ ስልክ፣ ብር ወይም reference ወደ log/Firestore አይወጣም (Rule 11)

---

## 7. ⚠️ ያልተሰራ / የቀረ

- `EncryptedPrefsManager` cache + scope-read retry + sign-out fallback (በውጭ ግምገማ ምክር ከዚህ ታስክ ተለይቷል — G1 ደህንነት ታስክ ነው)
- `MatchKick.MAX_PASSES` 3→6 (በውጭ ግምገማ ምክር ተትቷል — አንድ pass 20 ረድፍ ይወስናል፣ Spark ኮታ ይጠበቃል)
- የባለቤቱ የስልክ ፈተና ገና ስላልተደረገ `O132` በ`SIDE_TASKS.md` `[ ]` ሆኖ ይቆያል

## 8. 🐛 የተገኘ ግን ያልተነካ (በባለቤቱ ትዕዛዝ SIDE_TASKS ላይ አልተመዘገበም)

| ችግር | የት | ደረጃ |
|---|---|---|
| `onCreate` ላይ `FirebaseAuth.getInstance()` ቢወድቅ `firebaseAuth` ለዚያ service instance ሙሉ `null` ይቆያል | `PaybirrNotificationListenerService.kt:285-290` | 🟡 |
| `EncryptedPrefsManager.getPrefs` fallback ላይ `clearBusinessScope` የተመሰጠረውን scope ላይሰርዝ ይችላል + Keystore ውድቀት ላይ recovery አይጠየቅም | `EncryptedPrefsManager.kt:96-113, 176-184` | 🟠 |

## 9. ➡️ ቀጣዩ ስራ

ባለቤቱ ዲፉን ተግብሮ `./gradlew :app:testDebugUnitTest` + የስልክ burst/multi-SMS ፈተናዎችን (1–6) ያስኬድ፤ ካለፉ `O132` `[x]` ይዘጋል።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **Slice (ቁራጭ ድንበር)** | አንድ ረዥም ጽሁፍ ውስጥ ያሉ ብዙ መልዕክቶችን እያንዳንዱን ከመጀመሪያው እስከ ቀጣዩ መልዕክት ድረስ ብቻ መቁረጥ ነው። የአንዱ ክፍያ መረጃ ወደ ሌላኛው እንዳይዘል ይከላከላል። | `TelebirrSms.kt`፣ `CbeSms.kt`፣ `BoaSms.kt`፣ `AwashSms.kt` (`readAll`) |
| **Fail-closed (ሲጠራጠር ዝግ)** | መረጃው ግልጽ ካልሆነ ወይም 2 ምንጮች ከተጋጩ እንደ «ትክክል ነው» ብሎ ሳያልፍ ወደ ጥበቃ/ግምገማ መምራት ነው። የተሳሳተ ብር ወይም ያልተረጋገጠ ክፍያ እንዳይጸድቅ ይጠብቃል። | `NotificationSegments.kt` (`computeSmsCount` እና `mirrorConflict → suspect`) |
| **Idempotency / Dedup (ድርብ መከላከያ)** | አንድ ክፍያ ከ2 የተለያዩ የNotification ክፍሎች ወይም በድጋሚ ቢመጣ በመለያ ቁጥሩ (reference) አንድ ጊዜ ብቻ እንዲቆጠር ማድረግ ነው። ገንዘብ ሁለቴ እንዳይደመር ይከላከላል። | `NotificationSegments.deduplicateParsed` + SQLite `storeCapturedPayment` |
