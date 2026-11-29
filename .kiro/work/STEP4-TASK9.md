# Step 4 / Task 9 (+ O6 / G20 + Maintenance) — Remote Config የተፈረመ የባንክ SMS Regex

| | |
|---|---|
| **Step / Task** | Step 4 / Task 9 (`+ O6 / G20` + Maintenance Mode) |
| **ቀን** | 2026-11-28 → ተዘግቷል 2026-11-29 |
| **ሁኔታ** | ✅ ተዘግቷል (2026-11-29 በባለቤቱ መመሪያ — **⚠️ በደንብ መሞከር ያለበት**) |
| **መነሻ** | `origin/main` `edf5f17` (`O104: popup dialog polish and close task`) |

---

## 1. የተሰራው — በቀላል ቋንቋ

ባንኮች የSMS አጻጻፋቸውን ቢቀይሩ አዲስ አፕ ሰርቶ Play Store ሳይጠበቅ ከFirebase ላይ በዲጂታል ፊርማ የተረጋገጠ አዲስ የንባብ መመሪያ በሰከንዶች ወደ ስልኮች መላክ ይቻላል። ሁሉም ነገር መጀመሪያ **OFF** ሆኖ ይጀምራል (1 ዋና ON/OFF + ለእያንዳንዱ ባንክ የራሱ ON/OFF)፤ ወደፊት አዲስ ባንክ መጨመርንም ይደግፋል። በተጨማሪ የደህንነት ችግር ሲኖር በ1 ንካት አፑን «ለጥገና ተዘግቷል» ማድረግ ይቻላል (የባለቤቱ ስልክ ክፍያ እንዳይጠፋ በውስጡ ብቻ በዝምታ እየመዘገበ)።

## 2. ለምን አስፈለገ

- ቀድሞ አፑ ከFirebase Remote Config 18 ቁልፎችን ያለ `fetchAndActivate`፣ ያለ ዲጂታል ፊርማ፣ ያለ ReDoS መከላከያ እና ያለ `allowedBanks` ገደብ ያነብ ነበር (`G20` / `O6`)።
- ባንክ የSMS አጻጻፉን ሲቀይር Play Store 2–7 ቀን ሳይጠበቅ ክፍያ እንዳይጠፋ እና የተጠለፈ regex ሐሰተኛ ክፍያ እንዳይፈጥር ለመከላከል።
- የአደጋ ጊዜ «In Maintenance» ማገጃ ለባለቤትና ለሰራተኛ አፕ ለመጨመር።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/StrictJson.kt` | Pure-JVM ጥብቅ RFC-8259 JSON parser (duplicate-key & depth cap) እና RFC-4648 Base64 codec |
| `android/app/src/main/kotlin/com/example/paybirr/PatternPublicKey.kt` | የባለቤቱ ECDSA P-256 የህዝብ ቁልፍ (ባዶ ሆኖ ይጀምራል → fail-closed) |
| `android/app/src/main/kotlin/com/example/paybirr/PatternSignatureVerifier.kt` | Pure-JVM ECDSA P-256 (`SHA256withECDSA`) የፊርማ ማረጋገጫ |
| `android/app/src/main/kotlin/com/example/paybirr/BoundedCharSequence.kt` | በruntime ReDoS መከላከያ (200k እርምጃ / 150ms ገደብ) |
| `android/app/src/main/kotlin/com/example/paybirr/SignedPatternValidator.kt` | Schema፣ static ReDoS፣ capture-group ኮንትራት እና ለወደፊት ባንኮች ክፍት የሆነ ማረጋገጫ |
| `android/app/src/main/kotlin/com/example/paybirr/SignedPatternStore.kt` | Pure-JVM `PatternStoreEngine` (anti-downgrade፣ auto-rollback፣ Master+per-bank ON/OFF፣ `allowedBanks`፣ compiled cache) |
| `android/app/src/main/kotlin/com/example/paybirr/RemotePatternSync.kt` | Firebase Real-time Remote Config ሊስነር (`addOnConfigUpdateListener`) + 12h ረዳት fetch + Maintenance ሁኔታ |
| `lib/services/maintenance_service.dart` | Native ↔ Flutter Maintenance ድልድይ (`com.example.paybirr/remote_config`) |
| `lib/shared_widgets/maintenance_gate.dart` | ለባለቤትና ለሰራተኛ ሙሉ አፑን የሚሸፍን የጥገና ማገጃ ገጽ + «እንደገና ሞክር» |
| `scripts/sign_parser_patterns.mjs` | ኦፍላይን Node የቁልፍ መፍጠሪያ እና የመፈረሚያ CLI (`keygen`, `export-defaults`, `sign`, `verify`) |
| `android/app/src/test/kotlin/com/example/paybirr/SignedPatternStoreTest.kt` | የTask 9 JUnit ፈተናዎች (ፊርማ፣ ReDoS፣ rollback፣ ON/OFF፣ `allowedBanks`፣ አዲስ ባንክ) |
| `test/task9_maintenance_gate_test.dart` | የMaintenance Gate Flutter widget ፈተናዎች |
| `.kiro/work/STEP4-TASK9.md` | ይህ የስራ ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/NativePaymentParser.kt` | ያልተፈረመ `FirebaseRemoteConfig.getInstance().getString()` ተወግዶ በ`RemotePatternSync.resolveRegex` + `BoundedCharSequence` guard + automatic rollback ተተካ |
| `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` | `RemotePatternSync.start()` በ`onCreate`፤ በMaintenance ጊዜ SQLite ንባብ/መመዝገብ ቀጥሎ ወደ ሰርቨር/ማዛመድ መላክ ይቆማል |
| `android/app/src/main/kotlin/com/example/paybirr/PaymentMatchRunner.kt` | Maintenance ON ሲሆን Firestore ማዛመድ/ማተም ወዲያው ይዘለላል |
| `android/app/src/main/kotlin/com/example/paybirr/OfferStatusWatch.kt` | Maintenance ON ሲሆን የforeground offer listener ይቆማል |
| `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` | `RemotePatternSync` ጅምር/resume፣ `setAllowedBanks` (owner-scoped)፣ `clearAuthData` reset፣ `com.example.paybirr/remote_config` ቻናል |
| `lib/services/entitlements_service.dart` | ከሰርቨር የተረጋገጠ `allowedBanks` ወደ Kotlin `setAllowedBanks` ይልካል |
| `lib/main.dart` | `MaintenanceService.instance.initialize()` + `MaterialApp.builder` ውስጥ `MaintenanceGate` |
| `.kiro/MASTER_GUIDE.md` | የ`STEP4-TASK9.md` ሊንክ (checkbox ከስልክ ፈተና በኋላ ይዘጋል) |
| `.kiro/work/SIDE_TASKS.md` | የ`O6` ሁኔታ ማስታወሻ (checkbox ከስልክ ፈተና በኋላ ይዘጋል) |
| `.kiro/PROGRESS.md` | 1 ረድፍ ተጨመረ |
| `.kiro/GLOSSARY.md` | 3 አዲስ ቃላት ተጨመሩ |

### 🗑️ ተሰረዘ
- ምንም አልተሰረዘም።

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `PatternSignatureVerifier.kt` + `StrictJson.kt`
2. `SignedPatternValidator.kt` + `BoundedCharSequence.kt`
3. `SignedPatternStore.kt` + `RemotePatternSync.kt`
4. `NativePaymentParser.kt` + `MainActivity.kt` + `PaybirrNotificationListenerService.kt` + `PaymentMatchRunner.kt`
5. `lib/services/maintenance_service.dart` + `lib/shared_widgets/maintenance_gate.dart` + `lib/services/entitlements_service.dart` + `lib/main.dart`
6. `scripts/sign_parser_patterns.mjs`

---

## 4. Firebase Remote Config ቁልፎች (ነባሪ ሁሉም OFF)

| ቁልፍ | ዓይነት | ነባሪ | ሚና |
|---|---|---|---|
| `remote_patterns_enabled` | Boolean | `false` | ዋና ON/OFF — `false` ከሆነ ሁሉም ባንክ hardcode ይጠቀማል |
| `remote_bank_telebirr_enabled` | Boolean | `false` | የቴሌብር Remote regex ON/OFF |
| `remote_bank_cbe_enabled` | Boolean | `false` | የንግድ ባንክ Remote regex ON/OFF |
| `remote_bank_boa_enabled` | Boolean | `false` | የአቢሲኒያ ባንክ Remote regex ON/OFF |
| `remote_bank_awash_enabled` | Boolean | `false` | የአዋሽ ባንክ Remote regex ON/OFF |
| `remote_bank_<newbank>_enabled` | Boolean | `false` | ለወደፊት የሚጨመር ማንኛውም አዲስ ባንክ (በራሱ ይነበባል) |
| `parser_patterns` | String (JSON) | `""` | የተፈረመው የባንክ መመሪያዎች JSON |
| `parser_patterns_sig` | String (Base64) | `""` | የባለቤቱ ECDSA P-256 ዲጂታል ፊርማ |
| `maintenance_enabled` | Boolean | `false` | የጥገና ማገጃ ON/OFF (ባለቤት + ሰራተኛ) |
| `maintenance_message` | String | `""` | አማራጭ የጥገና መልዕክት (እስከ 300 ፊደል) |

---

## 5. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | `node --check scripts/sign_parser_patterns.mjs` + ሙሉ `keygen → export-defaults → sign → verify` (minified እና pretty-printed JSON) + ReDoS/sample ሙከራ · `git diff --check` · LF `git apply --check` እና pure-CRLF `git apply --check --ignore-whitespace` በንጹህ `edf5f17` ላይ · 1 ዙር ውስጣዊ የደህንነት ግምገማ + የውጭ AI ግምገማ እርማቶች |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin አልተቀናበረም (ህግ 14) · `.\gradlew.bat :app:testDebugUnitTest` (`SignedPatternStoreTest`) · `flutter analyze` · `flutter test test/task9_maintenance_gate_test.dart` · የስልክ ፈተና |
| 🧪 **ባለቤቱ የሚሞክረው** | 1) ዲፉን ተግብሮ `flutter analyze`, `flutter test test/task9_maintenance_gate_test.dart`, `.\gradlew.bat :app:testDebugUnitTest` ያስኬድ። 2) በራሱ ኮምፒውተር `node scripts/sign_parser_patterns.mjs keygen --out-dir ../paybirr-keys` አስኪዶ የህዝብ ቁልፉን `PatternPublicKey.kt` ውስጥ ያስገባ (የግል ቁልፉ git ውስጥ በፍጹም አይገባም)። 3) በስልክ፦ (ሀ) ሁሉም OFF ሲሆን መደበኛ ክፍያ መስራቱን (ለ) `maintenance_enabled=true` በሰከንዶች ባለቤትና ሰራተኛን መዝጋቱንና SMS በባለቤቱ ስልክ ብቻ መመዝገቡን፣ `false` ሲሆን በሰከንዶች ወይም በ«እንደገና ሞክር» መከፈቱን (ሐ) የተፈረመ `parser_patterns` ጭኖ `remote_patterns_enabled=true` + 1 ባንክ `true` ሲሆን መስራቱን፣ ያልተፈረመ/የተቀየረ ፊርማ ሲገባ ወደ hardcode መመለሱን ያረጋግጥ። |

---

## 6. 💎 Premium እና 🔴 ደህንነት ማረጋገጫ

- `allowedBanks` ከ`EntitlementsService` (ሰርቨር የተረጋገጠ snapshot ብቻ) ወደ Kotlin ይላካል፤ ነፃ ሱቅ የፕሪሚየም ባንክ remote regex አይጭንም (ቋሚ ቁጥር የለም — ህግ 13)።
- ሁሉም background/MethodChannel/RemoteConfig ኮድ `try/catch` ውስጥ ነው (ባዶ `catch` የለም — ህግ 8)።
- `RemotePatternSync.start()` እና Keystore/SharedPreferences ንባብ ከUI thread ውጭ ይሰራሉ (ህግ 9)፤ background capture/match workers በcold-start ወዲያው ቅድመ-መጫኛ (`ensureLoadedForBackground`) ይጠቀማሉ።
- ጥሬ SMS (`localRawPayload`)፣ ስም፣ መጠን ወይም መለያ ሎግ ውስጥ አይገባም (ህግ 11)።
- `firestore.rules` አልተነካም (ህግ 12)።
- **የ1 ዙር ገለልተኛ የደህንነት ግምገማ (2026-11-28) — ሁሉም 3 🔴 / 6 🟠 / 10 🟡 ተስተካክለዋል፦**
  - Android ICU `Matcher` `CharSequence.charAt()` ስለማይጠራ፣ በስልክ ላይ የ150 ms ጊዜ ገደብ ያለው ራሱን የቻለ daemon thread (`RegexExecutionGuard`) + circuit breaker + የማይጠፋ persisted unhealthy rollback ተጨመረ።
  - ድርብ rollback ወደ ተበላሸው ቅጂ እንዳይመለስ per-bank unhealthy `Set<Long>` + persistence + generation-checked regex cache ተሰራ።
  - `(?x)` comments flag፣ `\Q...\E` እና polynomial overlapping quantifiers በKotlin እና Node signer ሁለቱም ላይ ታገዱ፤ Node signer ከመፈረሙ በፊት በsynthetic sample SMS (amount/sender/reference) ያረጋግጣል።
  - በMaintenance ጊዜ Firestore network (`disableNetwork`/`enableNetwork`) ይቆማል/ይመለሳል፣ headless listener በ15 ደቂቃ ልዩነት ይፈትሻል፣ እና `MaintenanceGate` tree shape ሳይቀይር state ይጠብቃል።
  - `catch (_: ...)` compile ስጋቶች፣ `minSdk` API-24 calls፣ fail-closed `0L` versionCode፣ separate plain prefs file፣ እና `MIN_EMBEDDED_PATTERN_VERSION` ተስተካከሉ።
- **የውጭ AI ግምገማ + ተጨማሪ ጥልቅ ፍተሻ እርማቶች (2026-11-29)፦**
  - `PatternStoreEngine` ኮንስትራክተር ቅደም ተከተል (`publicKeyProvider` መጨረሻ + በሁሉም 9 `SignedPatternStoreTest` ጥሪዎች ላይ named parameter) ተስተካከለ፤ የ`!!` አጠቃቀም ከ`SignedPatternStore` ተነሳ።
  - `MaintenanceBackGuard` በ`lib/main.dart` ከ`MaterialApp` በላይ ተጨምሮ + በ`MainActivity.onBackPressed()` ተደግፎ Back button ከበስተጀርባ ያለውን ገጽ በፍጹም እንዳይዘጋ ተደረገ (+ 2-ገጽ widget ፈተና)።
  - `scripts/sign_parser_patterns.mjs verify` ሁለቱንም (exact እና pretty-printed JSON) በትክክል እንዲያረጋግጥ ተስተካከለ፤ `(a?){30}a{30}` / `(a?)+` ዓይነት optional-in-repeated-group ReDoS በKotlin እና Node ሁለቱም ላይ ታገደ።
  - `RemotePatternSync.start` ውስጥ `setConfigSettingsAsync` → `setDefaultsAsync` በቅደም ተከተል እንዲያልቁ ተያያዙ፤ `onError` የሞተ ሊስነርን እንዲያጸዳ ተደረገ፤ በMaintenance ጊዜ `RequestWatch.stop()` + `MatchKick` guards ተጨመሩ፣ እና ኔትወርክ ሲመለስ headless ስልክ ወዲያው Remote Config እንዲፈትሽ ተደረገ።

---

## 7. ✅ መዝጊያ እና ቀጣይ ፈተና ማስታወሻ (2026-11-29)

- **በባለቤቱ የስልክ ፈተና የታለፉ (2026-11-29)፦**
  - `keygen` ተሰርቶ ECDSA P-256 የህዝብ ቁልፍ (`PatternPublicKey.kt`) ገባ፤ ሚስጥራዊ ቁልፍ ከGit ውጭ ተቀመጠ።
  - Maintenance Mode ON/OFF፣ የBack button መታገድ፣ እና Retry ቁልፍ በስልክ ሰሩ።
  - Fail-closed የፊርማ ፍተሻ ሰራ (ትርፍ ቅድመ-ቃል የነበረበትን payload ውድቅ አደረገ)።
  - የተፈረመ የተቀየረ ቅርጽ (`patternVersion: 2` Telebirr + CBE) በFirebase Remote Config ታትሞ በስልክ ላይ በትክክል ሰራ።
- **⚠️ በደንብ መሞከር ያለበት (ከPlay Store በፊት ተጨማሪ ፈተና ይፈልጋል)፦**
  - 4ቱም ባንኮች (Telebirr EN/AM፣ CBE፣ BOA፣ Awash) በRemote Config ON እና OFF ሁኔታ ላይ በእውነተኛ SMS መሞከር።
  - የተበላሸ ፊርማ (1 ፊደል የተቀየረ) እና downgrade `patternVersion` በስልክ ላይ ወደ built-in parser መመለሳቸውን ማረጋገጥ።
  - Maintenance Mode ኦፍላይን ቆይቶ ኔትወርክ ሲመለስ (headless ስልክ ጭምር) መልቀቁን እና በሰራተኛ ስልክ ላይ ማገዱን ማረጋገጥ።
  - `.\gradlew.bat :app:testDebugUnitTest` (20+ tests) እና `flutter test test/task9_maintenance_gate_test.dart` በኮምፒውተር ላይ ማስኬድ (2026-11-29 የGradle ኔትወርክ timeout ስለነበረ ገና አልተሮጡም)።
- **ወደፊት የባንክ SMS ቅርጽ ሲቀየር ለAI የሚጠቀስ መመሪያ፦** [`.kiro/REMOTE_CONFIG_BANK_UPDATE_GUIDE.md`](../REMOTE_CONFIG_BANK_UPDATE_GUIDE.md)።
- **ቀጣዩ ስራ፦** `O147` (`<10` / `>50,000` ETB) ፈተና እና `Task 9.5 — Firestore ዲዛይን`።

## 8. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **ዲጂታል ፊርማ (ECDSA P-256)** | አንተ ብቻ ባለህ ሚስጥራዊ ቁልፍ መመሪያውን ፈርመህ ስትልክ፣ ስልኮቹ በህዝብ ቁልፍህ በእርግጥ ከአንተ መምጣቱን ያረጋግጣሉ። አንድ ፊደል እንኳ ቢቀየር ውድቅ ያደርጉታል። | `PatternSignatureVerifier.kt` + `scripts/sign_parser_patterns.mjs` |
| **ReDoS መከላከያ** | አንዳንድ መጥፎ የጽሁፍ ማንበቢያ ህጎች ስልኩን ሳይጨርሱ እንዲደርቅ (freeze) ሊያደርጉ ይችላሉ። ቅድመ-ፍተሻ (static) + በስልክ ላይ የ150 ms ጊዜ ገደብ (`RegexExecutionGuard`) + ራስ-ሰር rollback ስልኩ ሳይቆም ወደ hardcode እንዲመለስ ያደርጋል። | `SignedPatternValidator.kt` + `BoundedCharSequence.kt` |
| **Real-time ሊስነር** | አፑ በየሰዓቱ «አዲስ ነገር አለ?» ብሎ ከመጠየቅ ይልቅ Firebase ራሱ ለውጥ ሲኖር ወዲያው መልዕክት እንዲልክለት ማዳመጥ ነው። ዳታ ይቆጥባል፣ ለውጥም በሰከንዶች ይደርሳል። | `RemotePatternSync.kt` (`addOnConfigUpdateListener`) |
