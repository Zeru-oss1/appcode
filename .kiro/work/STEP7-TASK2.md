# STEP 7 / TASK 2 — O163 የባንኮች ON/OFF መቆጣጠሪያ (ባለቤት + ሰራተኛ + Android + firestore.rules)

| | |
|---|---|
| **Step / Task** | Step 7 / Task 2 (`O163`) |
| **ቀን** | 2026-12-06 |
| **ሁኔታ** | ⚠️ በከፊል (ኮድና ፈተናዎች ተጽፈዋል፤ የስልክ ፈተናና rules deploy ይቀራል) |
| **የሰራው** | Gemini 4 Carbon / OpenAgents (branch `step7/o163-bank-on-off`፤ base `main` `e63ea5e`) |

---

## 1. የተሰራው — በቀላል ቋንቋ

ባለቤቱ በHome ወይም በSettings ላይ ባንክ ON/OFF ሲያደርግ ምርጫው በሱቁ ሰነድ (`businesses/{businessId}.disabledBanks`) ላይ ተጽፎ በሁሉም ቦታ ወዲያውኑ ይሠራል። የጠፋ ባንክ በባለቤቱ ስልክ አይነበብም፣ ለሰራተኛውም እንደተዘጋ ታይቶ ሲነካ «ይህ ባንክ አልተፈቀደልዎትም፤ እባክዎ ባለቤቱን ያነጋግሩ።» ይላል፣ ሰርቨሩም ጥያቄና ማጋራት (offer) ይከለክላል።

## 2. ለምን አስፈለገ

በፊት የባለቤቱ ባንክ ማብሪያ በስልኩ ማህደረ ትውስታ (RAM) ብቻ ስለነበር አፑ ሲዘጋ ይጠፋ ነበር፣ ስልኩ የጠፋውን ባንክ ማንበቡን ይቀጥል ነበር፣ ሰራተኛውም የባለቤቱን ምርጫ አያውቅም ነበር።

---

## 3. 📁 የተነኩ ፋይሎች

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/DisabledBanksStore.kt` | የባለቤቱን `disabledBanks` እና የመልሶ-ON ሰዓት (`reEnabledAtMs`) በEncryptedSharedPreferences የሚይዝ native store (V2 dynamic slugs፣ ያልተቀየረ ዝርዝር ላይ ድጋሚ disk write አያደርግም) |
| `android/app/src/test/kotlin/com/example/paybirr/DisabledBanksStoreTest.kt` | JUnit4 ፈተናዎች (OFF/ON፣ restart፣ scope isolation፣ sign-out reset፣ replay guard፣ corrupt fallback፣ V2 slugs፣ duplicate write skip) |
| `test/firestore_payment_requests/disabled-banks-rules.test.cjs` | የ`firestore.rules` ፈተናዎች (active owner write፣ non-owner/displaced deny፣ malformed/delete deny፣ connected + invited employee read፣ request & offer fail-closed) |
| `test/o163_bank_on_off_test.dart` | የDart unit + widget ፈተናዎች (`Entitlements`, `PlanHint`, `resolveOwnerPlanView`, `setBankEnabled`, `BankChipsSection`, `PaymentSourcesCard`, `PaymentInputSection`) |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `firestore.rules` | `isValidDisabledBanks` (≤4፣ ያልተደገመ፣ ከ4ቱ ባንኮች ብቻ)፣ employee + invited-abandoned read allowlists፣ active-owner-only write፣ `bankAllowedForShop` ላይ `disabledBanks` ክልከላ |
| `test/firestore_payment_requests/package.json` | `disabled-banks-rules.test.cjs` ወደ `npm test` ተጨመረ |
| `android/app/src/main/kotlin/com/example/paybirr/PaybirrNotificationListenerService.kt` | የጠፋ ባንክን ከparse/SQLite በፊት መተው + `effectiveNotBeforeMs` (በግሩፕ/BigText SMS ውስጥም ከON በፊት የነበሩ ክፍያዎችን መጣል) |
| `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` | `setDisabledBanks` handler + sign-out reset |
| `android/app/src/main/kotlin/com/example/paybirr/OwnerDeviceDisplacement.kt` | displacement ላይ `DisabledBanksStore.reset` |
| `android/app/src/main/kotlin/com/example/paybirr/SimLock.kt` | SIM sign-out ላይ `DisabledBanksStore.reset` |
| `lib/models/entitlements.dart` | `disabledBanks`, `parseDisabledBanks`, `effectiveAllowedBanks`, `freeWith` |
| `lib/services/plan_hint.dart` | `disabledBanks` በ`PlanHint` cache ውስጥ ተካተተ (0ms ፈጣን ማሳያ) |
| `lib/services/entitlements_service.dart` | `resolveOwnerPlanView`, `setBankEnabled` (auto-`ensureReady` + server-plan check + 7s timeout), `togglingBanksNotifier`, native MethodChannel deduplication, `forgetHint` reset |
| `lib/services/app_session.dart` | በባለቤት `lockApp()` (PIN መቆለፊያ) ወቅት አንዱ የ`businesses/{bid}` listener እንደተያያዘ እንዲቆይ ተደረገ — በPIN ሲከፈት ተደጋጋሚ የሰርቨር ንባብ የለም |
| `lib/services/bank_filter_service.dart` | `syncFromEntitlements` (legacy readers ከሰርቨር እውነት ጋር እንዲናበቡ) |
| `lib/services/payment_limit_service.dart` | ከ`Entitlements` ጋር ማመሳሰል |
| `lib/owner_screens/owner_main_screen.dart` | ከ`Entitlements` ጋር ማመሳሰል |
| `lib/owner_screens/widgets/bank_permission_tile.dart` | `isLoading` spinner |
| `lib/owner_screens/widgets/home/bank_chips_section.dart` | server toggle፣ `PlanHint` 0ms cache፣ snackbars፣ ሁሉም ባንክ OFF ሲሆን የአፑ ኦሬንጅ ማስጠንቀቂያ ባነር |
| `lib/owner_screens/more/widgets/payment_sources_card.dart` | server toggle፣ `PlanHint` 0ms cache፣ loading፣ live active count |
| `lib/employee_screens/employee_main_screen/payment_input_section.dart` | `disabledBanks`, `disabledBanksFor`, `disabledBankMessage` |
| `lib/employee_screens/employee_main_screen/employee_home_tab.dart` | `effectiveAllowedBanks`, `_disabledBanks`, auto-deselect, live update |

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | `node --check test/firestore_payment_requests/disabled-banks-rules.test.cjs` · `git diff --check` · `git apply --check` በንጹህ `e63ea5e` ላይ |
| 📋 **ኮድ ተጽፏል ብቻ** | `flutter test test/o163_bank_on_off_test.dart` · `./gradlew testDebugUnitTest --tests com.example.paybirr.DisabledBanksStoreTest` · `npm test` በ`test/firestore_payment_requests` ውስጥ · የ2 ስልክ ፈተና |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. **መጀመሪያ** `firebase deploy --only firestore:rules` ያድርጉ (ከአዲሱ APK በፊት ግዴታ ነው!) 2. ሁለቱን ስልኮች (ባለቤት + ሰራተኛ) አዲስ APK ይጫኑ 3. ባለቤቱ CBEን OFF ያድርግ → Home እና Settings ወዲያው መጥፋታቸውንና በሰራተኛው ስልክ CBE ተዘግቶ ሲነካ መልእክት ማሳየቱን ያረጋግጡ 4. CBE OFF እያለ የCBE SMS ይላኩ → በባለቤቱ አፕ አለመመዝገቡን ያረጋግጡ 5. ዳታ አጥፍተው ማብሪያ ይንኩ → አለመቀየሩንና የኢንተርኔት መልእክት ማሳየቱን ያረጋግጡ 6. PIN ቆልፈው ይክፈቱ → ያለ መዘግየት የጠፋው ባንክ እንደጠፋ መቆየቱን ያረጋግጡ 7. CBEን መልሰው ON ያድርጉ → ለሰራተኛው ወዲያው መከፈቱንና አዲስ የCBE SMS መነበቡን ያረጋግጡ |
