# Step 5 / SIDE `O97` — Force update እና Soft update (የአፕ ማዘመኛ ቁጥጥር)

| | |
|---|---|
| **Step / Task** | Step 5 (Pre-launch §5.6.1 Critical) / SIDE `O97` |
| **ቀን** | 2026-11-29 (v2 — የውጭ ግምገማ B1–B3 · W1–W4 እርማቶች) |
| **ሁኔታ** | ✅ `[x]` ተዘግቷል (2026-11-30፣ ባለቤቱ በስልክ አረጋግጧል) — የመጨረሻ የጽሁፍ ማስተካከያ §11 |
| **መነሻ** | `origin/main` `f34b2f4` (Task 9 + O6 + O132 መዝጊያ) |
| **የሰራው** | Darting AI (ከቀደመው ውይይት የጸደቀውን ዕቅድ ቀጥሎ) |

---

## 1. የተሰራው — በቀላል ቋንቋ

Firebase Console ላይ ሁለት ቁጥሮች አሉ። **Force** ቁጥሩ ላይ `5` ከጻፉ፣ APK ቁጥሩ ከ5 በታች የሆነ ስልክ ልክ እንደ ጥገናው ይዘጋል፤ «አዘምን» እና «እንደገና ሞክር» ብቻ ይቀራሉ። **Soft** ቁጥሩ ላይ `5` ከጻፉ፣ የቆየ ስልክ «አዲስ ስሪት አለ — [አዘምን] [በኋላ]» የሚል ትንሽ መልዕክት ያያል፤ አፑ አይዘጋም። ሰውዬው APK 5ን ሲጭን በራሱ ይከፈታል፤ ባለቤቱ ምንም ማጥፋት አያስፈልገውም።

**እንደ ጥገናው ነው የሚሰራው፦** ምንም የFirestore ንባብ የለም። ለውጡን የሚያመጣው ያው የTask 9 Real-time Remote Config ሊስነር ነው (ለውጥ ሲኖር ብቻ)። የመጨረሻው ዋጋ በስልኩ ውስጥ ይቀመጣል፤ አፑ ሲከፈት ኢንተርኔት ሳይጠብቅ ከስልኩ ያነበዋል።

## 2. ለምን አስፈለገ

የቆየ APK ያለው ሰራተኛ ወይም ባለቤት rules ወይም matching ከተቀየረ በኋላም ይሰራ ነበር (ለምሳሌ §7p፦ የቆየ ሰራተኛ APK ፖፕ-አፕ ሳያሳይ ካርድ ሊያበራ ይችላል)። ከዚህ በፊት ምንም የስሪት ፍተሻ አልነበረም።

## 3. የFirebase Console መመሪያ (ለባለቤቱ)

Firebase Console → **Run → Remote Config** (Project `paybirr-e2f5b`)፦ ቁልፎቹን አንድ ጊዜ ይፍጠሩ።

| ቁልፍ | ዓይነት | ነባሪ | ምን ያደርጋል |
|---|---|---|---|
| `app_min_supported_build` | Number | `0` | **Force** — ከዚህ ቁጥር በታች ያለ APK ይዘጋል። `0` = ጠፍቷል |
| `app_latest_build` | Number | `0` | **Soft** — ከዚህ ቁጥር በታች ያለ APK «አዲስ ስሪት አለ» ያያል። `0` = ጠፍቷል |
| `app_update_url` | String | `""` | «አዘምን» የሚከፍተው ሊንክ — ለV1 **`https://t.me/Etpaybirr`**። **ባዶ ከሆነ Force/Soft አይሰሩም** (fail open) |
| `app_update_message_am` | String | `""` | አማራጭ፤ የአማርኛ ጽሁፍ (ከፍተኛ 300 ፊደል)። ባዶ = የአፑ ውስጣዊ ጽሁፍ |
| `app_update_message_en` | String | `""` | አማራጭ፤ የእንግሊዝኛ ጽሁፍ (ከፍተኛ 300 ፊደል)። ባዶ = የአፑ ውስጣዊ ጽሁፍ |

የጽሁፍ ቁልፎቹ ለForce ገጽም ለSoft መልዕክትም ያገለግላሉ — በወቅቱ ለሚታየው።

**አዲስ APK ሲለቁ (ደረጃ በደረጃ)፦**
1. `pubspec.yaml` ውስጥ `version: 1.0.0+1` → `1.0.0+2` (የ`+` ቁጥሩ = የAPK ቁጥር)። ሁሌም ከበፊቱ ይበልጥ።
2. APK ሰርተው በ`t.me/Etpaybirr` ያጋሩ።
3. `app_update_url = https://t.me/Etpaybirr` መኖሩን ያረጋግጡ።
4. **Soft ብቻ፦** `app_latest_build = 2` → Publish changes።
5. **ግዴታ ከሆነ፦** `app_min_supported_build = 2` → Publish changes።
6. **በስህተት ካበሩት፦** ቁጥሩን `0` አድርገው Publish።

**ለውጡ መቼ ስልኮቹ ጋር ይደርሳል?** ስልኩ ኢንተርኔት ላይ ሆኖ ሊስነሩ ጤናማ ሲሆን — በሰከንዶች። ሊስነሩ ካልሰራ፦ አፑ ሲከፈት/ሲመለስ (በ30 ደቂቃ አንድ ጊዜ የመጠባበቂያ ፍተሻ)፣ ወይም በForce ገጹ «እንደገና ሞክር» ሲነካ (በ15 ሰከንድ አንድ ጊዜ)። ኢንተርኔት የሌለው ስልክ የመጨረሻውን የተቀመጠ ዋጋ ይዞ ይቆያል (Force ከነበረ ተዘግቶ ይቆያል) እስኪገናኝ ድረስ።

⚠️ `app_min_supported_build` ከ`app_latest_build` ቢበልጥ (ለምሳሌ 99 vs 2) አፑ እንደ Console ስህተት ቆጥሮ **ምንም አይዘጋም**።

**የሚፈቀዱ ሊንኮች (V1 — በAPK ውስጥ የተቆለፉ)፦**
- `https://t.me/Etpaybirr` (መጨረሻ ላይ `/` ይፈቀዳል፤ ሌላ ቻናል፣ `/123` ልጥፍ ወይም `?...` አይፈቀድም)
- `https://play.google.com/store/apps/details?id=<የዚህ አፕ package>` — ለወደፊት Play Store ላይ ሲወጣ ብቻ

ሌላ ማንኛውም ሊንክ (YouTube፣ Facebook፣ Drive፣ ሌላ Telegram ቻናል፣ `http://`) አይከፈትም፣ አፑም **አይዘጋም** (fail open)። አዲስ ሊንክ (ለምሳሌ የራስዎ ድረ-ገጽ) አዲስ APK ያስፈልገዋል → [SIDE `O149`](SIDE_TASKS.md)።

---

## 4. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `lib/services/app_update_service.dart` | «ምንም / Soft / Force» ውሳኔ (integer ቁጥር ብቻ)፣ የሊንክ allowlist፣ «በኋላ» 24 ሰዓት፣ ክፍት ፖፕ-አፕ መቁጠሪያ፣ የመጀመሪያ local ንባብ (`isReady`) |
| `lib/shared_widgets/app_update_gate.dart` | የForce ገጽ (ልክ እንደ ጥገናው) + የSoft መልዕክት፤ ንክኪ/focus/ኪቦርድ ማገጃ |
| `test/o97_app_update_test.dart` | ውሳኔ፣ B1 ባዶ ሊንክ፣ W3 allowlist፣ 24 ሰዓት፣ B2 cold start፣ B3 ኪቦርድ/focus፣ W1 resume፣ ሰራተኛ/sign-out/EN ጽሁፍ፣ Try again፣ Back፣ Force+Maintenance፣ ፖፕ-አፕ መጠበቅ፣ browser የሌለው ስልክ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/.../SignedPatternStore.kt` | 5 ቁልፍ ስሞች + `AppUpdateState` |
| `android/.../RemotePatternSync.kt` | ቁልፎቹ በdefaults (0/"")፤ በ`applyActivatedConfig` ይነበባሉ፣ ሲቀየሩ ብቻ በ`AndroidPatternPersistence` ይቀመጣሉ፤ `ensureLoadedSync` ውስጥ ወዲያው ይነበባሉ (ልክ እንደ Maintenance)፤ ክፍተት 12 ሰዓት → **30 ደቂቃ**፣ «እንደገና ሞክር» 5 → **15 ሰከንድ** (ለTask 9ም የጋራ) |
| `android/.../MainActivity.kt` | አዲስ `com.example.paybirr/app_update` channel፦ `getAppUpdateState` (local ብቻ) · `refreshAppUpdateState` · `onAppUpdateStateChanged` |
| `lib/shared_widgets/maintenance_gate.dart` | `MaintenanceBackGuard.didPopRoute` ላይ «Force ON ከሆነ Back አያልፍም» — አንድ ሁኔታ ብቻ |
| `lib/main.dart` | `AppUpdateService` ማስጀመር፣ `AppUpdateGate` ከ`MaintenanceGate` በላይ፣ `navigatorObservers` |

### 📋 ለውጭ ግምገማ የሚያስፈልጉ
1. `lib/services/app_update_service.dart`
2. `lib/shared_widgets/app_update_gate.dart`
3. `android/.../RemotePatternSync.kt` (`ensureLoadedSync` + `applyActivatedConfig` ክፍል 4 + ቋሚዎቹ)
4. `android/.../MainActivity.kt` (`configureAppUpdateChannel`)

---

## 5. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | **ምንም** — v2 በባለቤቱ ጥያቄ ምንም ትዕዛዝ ሳይሮጥ ተጽፏል (`dart format`፣ `git diff --check`፣ `git apply --check` እንኳን አልተሄዱም) |
| 📋 **ኮድ ተጽፏል ብቻ** | Kotlin አልተቀናበረም፤ `flutter test` / `analyze` / Gradle አልተሄዱም (ህግ 14)። `test/o97_app_update_test.dart` ውስጥ ያሉት ሁሉም ፈተናዎች **አልተሮጡም** |
| 🧪 **ባለቤቱ የሚሞክረው** | (1) `git apply --check` ከዚያ `git apply` (2) `flutter test test/o97_app_update_test.dart test/task9_maintenance_gate_test.dart` (3) APK `+1` ጭነው `app_update_url = https://t.me/Etpaybirr` + `app_latest_build = 2` → መልዕክት ይታያል፤ «በኋላ» → ይጠፋል (4) `app_min_supported_build = 2` → ይዘጋል፤ Back አያልፍም፤ «አዘምን» Telegram ይከፍታል (5) Force ON ሆኖ ወደ ባለቤቱ ስልክ SMS ይላኩ → Force ሲጠፋ ክፍያው ታሪክ ውስጥ አለ (6) Force ON → Airplane Mode → አፑን ከRecent Apps አጥፍተው ይክፈቱ → ከመጀመሪያው ንክኪ ተዘግቷል (7) `app_update_url` ባዶ → ምንም አይዘጋም (8) ቁጥሩን `0` → ኢንተርኔት ላይ በሰከንዶች ይከፈታል (9) APK `+2` ጭነው → ምንም አይታይም |

---

## 6. 360° ሰንጠረዥ

| ሁኔታ | አደጋ | መከላከያ | ፈተና |
|---|---|---|---|
| በForce ጊዜ ወደ ባለቤቱ ስልክ SMS ይመጣል | ክፍያ ይጠፋል | gate የFlutter ገጽ ብቻ፤ `NotificationListenerService` + matching አይነኩም | 🧪 ደረጃ 5 |
| ሰራተኛ የቆየ APK አለው | የተሳሳተ ካርድ | Force የሰራተኛውን UI ይዘጋል | widget + 🧪 |
| Force ባለበት cold start (B2) | ከመዘጋቱ በፊት አንድ ንክኪ ያልፋል | የመጨረሻው ዋጋ በ`AndroidPatternPersistence`፤ `ensureLoadedSync` ውስጥ ይነበባል፤ ንባቡ እስኪያልቅ ገጹ ንክኪ አይቀበልም | widget (B2) + 🧪 ደረጃ 6 |
| ኢንተርኔት የሌለው የመጀመሪያ ጅምር | ሱቅ ይታሰራል | config ከሌለ = 0 = fail open፤ local ንባብ ካልተሳካም fail open | widget |
| ክፍት ኪቦርድ በForce ጊዜ (B3) | ከForce ስር መጻፍ | `ExcludeFocus` + `unfocus()` + focus ወደ «አዘምን»፤ የስር ገጹ state ይቆያል | widget (B3) |
| Console ስህተት (ለምሳሌ 99) | ሁሉም ሱቆች ይታሰራሉ | min > latest → fail open | unit + 🧪 |
| ባዶ `app_update_url` (B1) | ወደሌለ Play ገጽ መላክ | null → fail open | unit |
| ሌላ ሊንክ / http / intent (W3) | ተንኮል-አዘል ሊንክ | `t.me/Etpaybirr` + የራሱ Play ገጽ ብቻ | unit |
| «በኋላ» ተነክቷል (W1) | መረበሽ / ፈጽሞ አለመመለስ | 24 ሰዓት ከ`app_latest_build` ጋር፤ resume ላይ እንደገና ይፈተሻል | unit + widget |
| Soft መልዕክት በክፍያ ፖፕ-አፕ ላይ | ማረጋገጫ ይሸፈናል | ክፍት dialog/bottom sheet ሲኖር ይጠብቃል | widget |
| Force + Maintenance ሁለቱም ON | ግራ መጋባት | Force ከላይ፤ Back በአንድ የጋራ guard | widget |
| ከTask 9 ጋር መኖር | የቅንብር ግጭት | አንድ አስተዳዳሪ (`RemotePatternSync`)፣ አንድ listener፣ አንድ ቅንብር | `task9_maintenance_gate_test` + 🧪 |
| browser የሌለው ስልክ | ክራሽ | try/catch + «ሊንኩን መክፈት አልተቻለም» | widget |
| Clear Data | Force ይጠፋል | እስከሚቀጥለው online ድረስ fail open (ተቀባይነት ያለው ቀሪ አደጋ) | 📋 |

**ቀሪ አደጋ፦** (1) በForce ጊዜ የቆየ ሰራተኛ APK ከgate ስር Firestore listeners ማስኬዱን ይቀጥላል — ኮታ ይበላል፣ ገንዘብ አይነካም። (2) የመጀመሪያው local ንባብ እስኪያልቅ (ግምት < 0.5 ሰከንድ፤ አልተለካም፤ ከፍተኛው 6 ሰከንድ timeout ከዚያ fail open) ገጹ ንክኪ አይቀበልም። (3) Android ≤ 12 ላይ `MainActivity.onBackPressed` ለForce አልተቀየረም፤ Back የሚታገደው በFlutter `MaintenanceBackGuard` ነው (Task 9 ላይ የተፈተሸው መንገድ)።

---

## 7. 💎 Premium · 🔴 ክራሽ

- Premium፦ ምንም entitlements አያነብም።
- ባዶ `catch` የለም — ሁሉም log ያደርጋሉ፤ ንባቡ በ`RemotePatternSync` executor (UI thread አይደለም)፤ Firestore query የለም።

## 8. ከዕቅዱ የተለየ ነገር

- ዕቅዱ «ባለው `remote_config` channel ላይ» ይል ነበር። Dart በአንድ channel አንድ handler ብቻ ስለሚፈቅድና ያንን `MaintenanceService` ስለያዘው፣ የራሱ `com.example.paybirr/app_update` channel ተሰጠው (ግምገማው ተቀብሎታል)። ያው `RemotePatternSync` እና ያው listener ናቸው።
- v2 (የውጭ ግምገማ)፦ B1 ባዶ ሊንክ = fail open · B2 persisted cold-start ንባብ + ንክኪ ማገጃ · B3 focus/ኪቦርድ · W1 resume · W2 `app_update_message_am/en` (ለForce እና Soft አንድ ጥንድ) · W3 ጠባብ allowlist · W4 ፈተናዎች።

## 9. ➡️ ቀጣዩ ስራ

ባለቤቱ ፈተናዎቹን አስኪዶ የስልክ ሙከራ ካደረገ በኋላ `O97` `[x]` ይደረጋል። ከዚያ MASTER_GUIDE §5.5.7 Task 9.5።

**2026-11-30፦** ባለቤቱ በስልክ አረጋግጧል → `O97` `[x]` ተዘግቷል (§11)።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **Build number (versionCode)** | እያንዳንዱ APK የሚይዘው ሙሉ ቁጥር (`pubspec.yaml` ላይ ከ`+` በኋላ)። አፑ «እኔ ቁጥር ስንት ነኝ» ብሎ ራሱን የሚያውቀው በዚህ ነው። | Force/Soft ውሳኔ |
| **Fail open** | ቅንብሩ ሲበላሽ «ዝጋ» ሳይሆን «ክፈት» መምረጥ — የConsole ስህተት ሁሉንም ሱቆች እንዳያስር። | min > latest፣ ባዶ/መጥፎ ሊንክ |
| **Cold start** | አፑ ከRecent Apps ተጠፍቶ ከዜሮ ሲከፈት። የመጨረሻው Force ዋጋ በስልኩ ስለተቀመጠ ኢንተርኔት ባይኖርም ከመጀመሪያው ንክኪ ይዘጋል። | `ensureLoadedSync` + `isReady` |

---

## 11. የመጨረሻ የጽሁፍ ማስተካከያ እና መዝጊያ (2026-11-30)

ባለቤቱ በስልክ ካረጋገጠ በኋላ የጠየቀው የጽሁፍና የቁልፍ ማስተካከያ ብቻ (`lib/shared_widgets/app_update_gate.dart`)፦

| | በፊት | አሁን |
|---|---|---|
| Force ጽሁፍ (ነባሪ) | «ይህ የPayBirr ስሪት ከአሁን በኋላ አይሰራም። ለመቀጠል እባክዎ አዲሱን ስሪት ይጫኑ።» | «ለመቀጠል እባክዎ አፑን ያዘምኑ» (EN "Please update the app to continue.") |
| Soft ጽሁፍ (ነባሪ) | «አዲስ የPayBirr ስሪት አለ። ለተሻለ አገልግሎት ያዘምኑ።» | «አዲስ ስሪት አለ» (EN "A new version is available.") |
| Soft ቁልፎች | `[በኋላ] [አዘምን]` በአንድ መስመር (ሁለቱም የጽሁፍ ቁልፍ) | «አዘምን» ከላይ — እንደ Force ገጹ ሰማያዊ የተሞላ ቁልፍ (`AppColors.blue`፣ አንድ የጋራ style)፤ «ለጊዜው ተወው» (EN "Not now") ከስሩ የጽሁፍ ቁልፍ |
| Force ገጽ — የባለቤቱ መስመር | ለገባ ባለቤት «አይጨነቁ፤ ክፍያዎች በስልክዎ ላይ መመዝገባቸውን ይቀጥላሉ።» (EN "Don’t worry — payments keep being recorded on your phone.") | **ተወግዷል (በባለቤቱ ጥያቄ)** — መስመሩ፣ የእሱ ብቻ ክፍተት እና `showOwnerLineOverride` ጠፍተዋል። ርዕሱ፣ ዋናው ጽሁፍ፣ «አዘምን» እና «እንደገና ሞክር» አልተቀየሩም። ክፍያ መቅዳቱ (SMS) በForce ጊዜም እንደበፊቱ ይቀጥላል |

**አልተቀየረም፦** `app_update_message_am`/`_en` ሲኖር እሱ ይታያል · Force «አዘምን»/«እንደገና ሞክር» · «ለጊዜው ተወው» = 24 ሰዓት (ያው `snoozeSoft`) · Kotlin/SMS/SQLite/matching። `test/o97_app_update_test.dart` ተዘምኗል (የባለቤቱ መስመር አሁን `findsNothing`)። `O97` `[x]` (`SIDE_TASKS.md` · `PROGRESS.md`)።
