# [Step 4 / SIDE `O143` + `O54`] — የፕሪሚየም ማብቂያ ራስ-ሰር መውረድ፣ የመጨረሻ ቀን ማስታወሻ እና የ2ኛ ሰራተኛ/ግብዣ ማስተካከያ

| | |
|---|---|
| **Step / Task** | SIDE `O143` + `O54` (+ More ገጽ እና የመጨረሻ ቀን ማስታወሻ ዲያሎግ) |
| **ቀን** | 2026-11-25 |
| **ሁኔታ** | ✅ ተዘግቷል (2026-11-25 በባለቤቱ መመሪያ — የስልክ ሙከራ ተደርጓል፤ `O143` + `O54` `[x]`) |
| **ብራንች / መነሻ** | `feat/o143-o54-premium-expiry-fallback` (`4dc4b3e` GitHub ላይ ተገፍቷል — `employee-history-queue-polish` 8 ፋይሎች አብረው ገብተዋል፤ የግምገማ እርማት ዲፍ `o143-o54-review-fixes.diff` በ`4dc4b3e` ላይ ይተገበራል፤ `main` `b42e2380`) |

---

## 1. የተሰራው — በቀላል ቋንቋ

1. ፕሪሚየም ዕቅድ ጊዜው ሲያበቃ (በFirebase Console ላይ `subscriptionTier` ወደ `"free"` ባይቀየርም) የባለቤቱም ሆነ የሰራተኛው ስልክ በሰርቨር ሰዓት ብቻ ታሪኩን ከ14 ቀን ወደ 7 ቀን ያወርዳል። ቀኑ ከማብቂያ በፊት ከተራዘመ ወዲያውኑ አዲሱ ቀን ይዘምናል።
2. ፕሪሚየም ከማለቁ 1 ቀን (24 ሰዓት) ሲቀረው ለባለቤቱ «የፕሪሚየም ፕላንዎ ዛሬ ያልቃል» የሚል ማስታወሻ ዲያሎግ (ነፃ እና ፕሪሚየምን ጎን ለጎን በሁለት ረድፍ የሚያነጻጽር) አንድ ጊዜ ይታያል፤ በ«ተጨማሪ (More)» ገጽ ላይም «ዛሬ ያበቃል» ይላል።
3. ፕሪሚየም ሲያበቃ (በሰርቨር ሰዓት ተረጋግጦ) ከነፃው ገደብ (1 ሰራተኛ) በላይ ያለ በመጠባበቅ ላይ ያለ ግብዣ ቀድሞ ይሰረዛል፤ 2 የተቀበሉ ሰራተኞች ካሉ መጀመሪያ የተገናኘው ቆይቶ 2ኛው በነባሩ አወጋገድ (`removed`) ይወጣል። በባለቤቱ Home ገጽ ላይ «ወደ ነፃው ዕቅድ ተመልሰዋል» ካርድ ይታያል፤ የክፍያ መዝገቦች አይሰረዙም።

## 2. ለምን አስፈለገ

ከዚህ በፊት `subscriptionTier: "premium"` ሆኖ `premiumExpiresAt` ሲያልፍ (1) የባለቤቱና የሰራተኛው ታሪክ 14 ቀን ላይ ይቆይ ነበር፣ (2) 2ኛው ሰራተኛ ወይም ተጨማሪ pending ግብዣ አብሮ አይወርድም ነበር፣ (3) የMore ገጽ በመጨረሻው ቀን «ቀሪ 0 ቀናት» ሊያሳይና የተቆለፉ ባንኮችን እንደ ንቁ ሊቆጥር ይችል ነበር።

---

## 3. 📁 የተነኩ ፋይሎች (በዚህ `.diff` ውስጥ)

### 🆕 አዲስ ተፈጠረ
| ፋይል | ምንድነው |
|---|---|
| `lib/owner_screens/widgets/home/premium_expiry_reminder_dialog.dart` | የመጨረሻ ቀን (≤24 ሰዓት) ማስታወሻ ዲያሎግ — ነፃ እና ፕሪሚየምን ጎን ለጎን በሁለት ረድፍ ያሳያል |
| `test/o54_premium_downgrade_test.dart` | የO54 ሰራተኛ/ግብዣ ምርጫ፣ የሰርቨር ሰዓት ማረጋገጫ፣ የመጨረሻ ቀን ማስታወሻ እና ካርድ ፈተናዎች |
| `.kiro/work/STEP4-TASK_O143_O54.md` | የዚህ ስራ ዝርዝር ሰነድ |

### ✏️ ተቀየረ
| ፋይል | ምን ተቀየረ |
|---|---|
| `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` | `setRetentionDays` `freeDays`/`isPremium`/`premiumExpiresAtMs` ወደ `RetentionStore.saveConfirmedPlan` ያስተላልፋል |
| `android/app/src/main/kotlin/com/example/paybirr/RetentionWorker.kt` | `isStepDownPending` catch ላይ `Log.w` ተጨመረ (ህግ 8) |
| `lib/services/entitlements_service.dart` | `ConfirmedRetentionPlan` + `confirmedRetentionPlanFromSnapshot` + `_sendRetentionPlan` + `confirmedPlanFor`/`employeeConfirmedRetentionPlan` |
| `lib/services/employee_confirmed_history.dart` | በሰርቨር ሰዓት (`learnServerTime`) ከ`ConfirmedRetentionPlan` ወደ ነፃ 7 ቀን መውረድ |
| `lib/services/app_session.dart` | `confirmedRetentionPlan`ን ለ`EmployeeConfirmedHistory.bind` ማስተላለፍ |
| `lib/services/premium_downgrade_service.dart` | Pending-first `pickExcessConnections`፣ ባለ-3 ሁኔታ `verifyPlanStatus`፣ `isWithinLastDayReminderWindow`፣ `remindedKey` + `try/catch` (ህግ 8) |
| `lib/owner_screens/widgets/home/free_plan_downgrade_card.dart` | የተሰረዘ pending ግብዣ ማሳወቂያ መጨመር |
| `lib/owner_screens/more/widgets/premium_status_card.dart` | ቀሪ ቀናት ብቻ + በመጨረሻው ቀን «ዛሬ ያበቃል» |
| `lib/owner_screens/owner_more_page.dart` | `_premiumEndsToday` + ወደ ነፃ ሲወርድ `BankFilterService().lockPremiumBanks()` |
| `lib/owner_screens/more/widgets/payment_sources_card.dart` | `activeCount` የተቆለፉ የፕሪሚየም ባንኮችን እንዳይቆጥር ማስተካከል |
| `lib/owner_screens/owner_main_screen.dart` | `respondedAtMs`/`requestedAtMs`/`employeeSlot`፣ server-confirmed gate፣ የመጨረሻ ቀን ማስታወሻ ዲያሎግ እና O54 pending-first/2nd-employee ማስወገድ |
| `lib/owner_screens/today_payments_page.dart` | `FreePlanDowngradeCard`ን በHome ገጽ ላይ ማሳየት |
| `test/premium_scope_and_expiry_test.dart` | O143 plan handoff፣ More status card እና bank count ፈተናዎች |
| `test/retention_r4_employee_history_test.dart` | የሰራተኛ ታሪክ O143 step-down እና ቀን ማራዘም ፈተና |
| `.kiro/PROGRESS.md` | 1 ረድፍ ተጨመረ |
| `.kiro/work/SIDE_TASKS.md` | `O143` እና `O54` ሁኔታ ማስታወሻ |
| `.kiro/GLOSSARY.md` | 2 አዲስ ቃላት ተጨመሩ |

### 🗑️ ተሰረዘ
የለም።

---

## 4. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| | ምን |
|---|---|
| ✅ **በእውነት ተፈትኗል** | የመነሻ ፋይሎች blob SHA ከ`609af993` ጋር ተመሳሳይ · `git diff --check` · `git apply --check` (LF እና CRLF ንጹህ መነሻ ላይ) · የህግ 8 (ባዶ catch የለም) · የህግ 11 (PII በlog የለም) · የህግ 13 (ቋሚ 20/50/7/14/1/2 የለም) static ፍተሻ |
| 📋 **ኮድ ተጽፏል ብቻ** | `flutter analyze` · `flutter test` · Gradle Kotlin `RetentionCutoffTest` · በእውነተኛ ስልክ ሙከራ አልተሄዱም (ህግ 14 — ባለቤቱ ያስኬዳል) |
| 🧪 **ባለቤቱ የሚሞክረው** | 1. ዲፉን ተግብሮ `flutter analyze` እና `flutter test test/premium_scope_and_expiry_test.dart test/retention_r4_employee_history_test.dart test/o54_premium_downgrade_test.dart` እና `cd android && ./gradlew :app:testDebugUnitTest --tests com.example.paybirr.RetentionCutoffTest` ማስኬድ። 2. የሙከራ ሱቅ ላይ `premiumExpiresAt`ን ከ12 ሰዓት በኋላ አድርጎ ባለቤቱን መክፈት → የ«ዛሬ ያልቃል» ዲያሎግ አንድ ጊዜ መታየቱንና More ገጽ ላይ «ዛሬ ያበቃል» ማለቱን ማረጋገጥ። 3. `premiumExpiresAt`ን ወደ +30 ቀን ማራዘም → ዲያሎግ/ካርድ አለመታየቱንና ቀሪ ቀን መታደሱን ማረጋገጥ። 4. (ሀ) 1 accepted + 1 pending ኖሮ ጊዜው ሲያልፍ pending ብቻ መሰረዙን፣ (ለ) 2 accepted ኖረው ጊዜው ሲያልፍ 1ኛው ቆይቶ 2ኛው መውጣቱንና የ2ኛው ስልክ የመወገድ ማሳወቂያ ማየቱን፣ Home ላይ የነፃ ዕቅድ ካርድ መታየቱን እና More ላይ ንቁ ባንኮች 2 መሆናቸውን ማረጋገጥ። 5. ኦፍላይን ላይ ስልክ ሰዓት ወደፊት ገፍቶ ምንም ሰራተኛ አለመውጣቱንና ታሪክ አለመሰረዙን ማረጋገጥ። |

---

## 5. 💎 Premium ማረጋገጫ (`PREMIUM_SPEC.md` §8)

- [x] የትኞቹን entitlements ያነባል? → `maxEmployees` · `dailyPaymentLimit` · `retentionDays` · `allowedBanks`
- [x] ሁሉም ከ`Entitlements` / `EntitlementsService` ተነብበዋል? ቋሚ ቁጥር (`20`/`50`/`7`/`14`/`1`/`2`) የለም? → ✅ አዎ
- [x] `firestore.rules` ተዘምኗል? → አያስፈልግም (ነባሩ `connections` `accepted → removed` / `pending → cancelled`፣ `employeeSlots` እና `bankAllowedForShop` አስቀድመው በቦታቸው ናቸው)
- [x] Test አለ? (free · premium · expired · last-day reminder · extended · offline) → ✅ ተጽፏል (ባለቤቱ ያስኬዳል)

## 6. 🔴 ክራሽ እና ደህንነት ማረጋገጫ

- [x] `MethodChannel` / `WorkManager` / Firestore listener / `SharedPreferences` ሁሉ `try/catch` ውስጥ ናቸው
- [x] ባዶ `catch` የለም — ሁሉም sanitized `runtimeType`/`simpleName` ሎግ ያደርጋሉ
- [x] Fail closed ተጠብቋል — ኦፍላይን/unverified/cache/missing-expiry ላይ ምንም አይሰረዝም፣ ሰራተኛም አይወጣም
- [x] UI thread ላይ ከባድ ስራ የለም (SQLite cleanup በ`RetentionWorker` background ላይ ብቻ)
- [x] `firestore.rules` አልተላላም፤ የክፍያ መዝገቦች ወይም የሰራተኛ መለያ አይሰረዙም

---

## 7. ⚠️ ያልተሰራ / ቀሪ ወሰን

- O54 ሰራተኛን የሚያወጣው የባለቤቱ አፕ ሲከፈት/ክፍት ሆኖ ጊዜው ሲያልፍ ነው (Spark-only፣ Cloud Functions የለም)።
- በ`4dc4b3e` ኮሚት ውስጥ ከO143/O54 ጋር የቀድሞው `employee-history-queue-polish` (8 ፋይሎች) አብሮ ስለተመዘገበ merge ሲደረግ ሁለቱም አብረው ይገባሉ።
- **የውጭ ግምገማ እርማቶች (`o143-o54-review-fixes.diff` በ`4dc4b3e` ላይ):** (1) `employee_confirmed_history.dart` ድርብ `confirmed` ስም → `confirmedPlan` ተስተካከለ (🔴 1)፤ (2) `RetentionWorker.kt` `confirmedAtMs >= premiumExpiresAtMs` ጥበቃ ተጨመረ — በ2G የታደሰ ሱቅ የ8–14 ቀን ታሪኩ አይጠፋም (🔴 2)፤ (3) `premium_downgrade_service.dart` `onError` ሎግ (🟡 3) + በክፍለ ጊዜ 1 ጊዜ ብቻ የሚያረጋግጥ monotonic Stopwatch የሰርቨር ሰዓት መልህቅ (0 Firestore ንባብ፤ የስልክ ሰዓት ወደኋላ መመለስን ይዘጋል — 🟡 6/7)፤ (4) `owner_main_screen.dart` ባንክ መቆለፍና ሲታደስ መክፈት በአንድ ቦታ (`owner_more_page.dart` ድግግሞሽ ተነሳ — 🟡 5)።

## 8. 🐛 የተገኘ ግን ያልተነካ

- **`O145` (🟡 Low):** `firestore.rules:434-437` ሰራተኛ ግብዣ ሲቀበል `respondedAt == request.time` አያስገድድም (በ`SIDE_TASKS.md` ተመዝግቧል፤ ህግ 12 / ራሱን የቻለ rules ታስክ)።

## 9. ➡️ የመዝጊያ UI ማስተካከያ እና ቀጣዩ ስራ

- **የመጨረሻ ማስተካከያዎች (`o143-o54-ui-polish-and-close.diff`):**
  1. የባለቤቱ መልዕክቶች ፍለጋ «በስም ወይም በመጠን ይፈልጉ» ሆኗል (በሰራተኛ መፈለግ ተነስቷል)።
  2. `PremiumExpiryReminderDialog` ለመጨረሻው 24 ሰዓትም ሆነ ፕሪሚየም ሲያልቅ («የፕሪሚየም ፕላንዎን አጠናቀዋል») ተዋህዷል — በጠቅላላ ቢበዛ 2 ጊዜ ብቻ ይታያል (1 ቀን ሲቀረው አንድ ጊዜ + ሲያልቅ አንድ ጊዜ)፣ አይደጋገምም፤ በፕሪሚየም ረድፍ ሰራተኞች/ባንኮች/ታሪክ ላይ ቁጥሮች ወጥተዋል።
  3. ከLogin እስከ መጨረሻ ሁሉም ቀይ SnackBar ማስጠንቀቂያዎች ወደ ረጋ ያለ ጥቁር (`AppColors.black`) + `clearSnackBars()` (ያለ መደራረብ ፈጣን ምላሽ) ተቀይረዋል።
  4. `O143` እና `O54` በባለቤቱ መመሪያ `[x]` ተደርገዋል፤ በ`MASTER_GUIDE.md` ከTask 9 ቀጥሎ `Task 9.5 — Firestore ዲዛይን እና ኮሌክሽን ማስተካከያ` ተመዝግቧል።
- **ቀጣዩ ስራ:** ባለቤቱ `o143-o54-ui-polish-and-close.diff`ን ተግብሮ፣ ፈተናዎችን አስኪዶ፣ ኮሚት አድርጎ ወደ `main` ያዋህድ።

## 10. 📚 ትምህርት (ለባለቤቱ)

| ቃል | ምንድነው (2 መስመር) | በዚህ task የት ተጠቀመ |
|---|---|---|
| **0-ሰዓት እፎይታ (0-hour grace)** | የፕሪሚየም ማብቂያ ሰዓት በሰርቨር ሰዓት እንዳለፈ ያለ ተጨማሪ የመጠበቂያ ሰዓት ወዲያው ወደ ነፃው ገደብ መውረድ። ማስታወሻው የሚሰጠው ቀድሞ (1 ቀን ሲቀረው) እንጂ ካለቀ በኋላ አይደለም። | `RetentionWorker.kt` (`effectiveDays`) እና `EmployeeConfirmedHistory` |
| **ባለ-3 ሁኔታ ማረጋገጫ (tri-state verification)** | መልሱ «አዎ» እና «አይ» ብቻ ሳይሆን «አልተረጋገጠም (ኦፍላይን)» የሚል 3ኛ ሁኔታ መለየት። ኢንተርኔት ሲጠፋ የቀድሞው ቅንብር በስህተት እንዳይጠፋ ይከላከላል። | `PremiumDowngradeService.verifyPlanStatus` (`activePremium` / `expiredOrFree` / `unverified`) |
| **የመጨረሻ ቀን ማስታወሻ (last-day reminder)** | ፕላን ከማለቁ 24 ሰዓት ሲቀረው አንድ ጊዜ ብቻ የሚታይ የማስጠንቀቂያ ዲያሎግ። ባለቤቱ ከማለቁ በፊት ዕቅዱን እንዲያድስና 2ኛ ሰራተኛ/ታሪክ እንዳይቋረጥ ይረዳል። | `PremiumExpiryReminderDialog` + `remindedKey` በ`OwnerMainScreen` |
