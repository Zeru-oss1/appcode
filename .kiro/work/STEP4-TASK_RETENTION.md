# STEP 4 / TASK RETENTION — የክፍያ መልዕክቶች ከ7/14 ቀን በኋላ ከስልኩ መሰረዝ (+ Task 10 Step 3 + የሰራተኛ ታሪክ)

| | |
|---|---|
| **Step / Task** | Step 4 / MASTER_GUIDE §5.5.1 Task 2 (retention prerequisite) + Task 10 Step 3 + `O87` (a, c) + `O137`–`O140` |
| **ቀን** | 2026-11-24 |
| **ሁኔታ** | 🔄 **R1 + review ማስተካከያ (F1 / F2 / F3) + R2 ኮድ ተጽፏል** (ዙር 5፣ 2026-11-24 — §17፣ [R1_REVIEW §16.7](STEP4-TASK_RETENTION_R1_REVIEW.md)) — አልተኮምፓይልም፣ አልተሞከረም። ባለቤቱ: «አሁን ይዋሃድ» (`retention-7-14` → `main`፣ ባለቤቱ ራሱ)። R3–R4 አልተጀመሩም። |
| **የሰራው** | Claude (Langdock) |
| **Branch** | `retention-7-14` (ከ `main` `c01c2e9`) — **አንድ branch፣ ለሁሉም ደረጃዎች** (ባለቤቱ 2026-11-24)። ⚠️ R1 በስህተት `main` ላይ ገብቷል (`adf95e5` + `9a46d37`)፤ ባለቤቱ፦ `main` ላይ ይቆይ፣ branch ከ `main` ጋር ይስተካከል፣ ከዚህ በኋላ ስራ በ branch ላይ ብቻ (§15.1) |

---

## 0. 🤖 ለሚቀጥለው AI — እንዴት እንደሚቀጥል (መጀመሪያ ይህን አንብብ)

1. `AGENTS.md` / `CLAUDE.md` ደንቦች ይሰራሉ: አንድ ስራ በአንድ ጊዜ · ከኮድ በፊት በአማርኛ (ችግሩ · ምን እንደምሰራ · አሁን→በኋላ ሰንጠረዥ · የማይቀየረው) · `flutter test/analyze/build` እና Gradle **አታሂድ** · refactor እና አዲስ library የለም · ገንዘብ = integer minor units · ሁሉም query LIMIT + pagination · 7/14/20/50 በኮድ አትጻፍ (RDP-43/48) — `Entitlements.retentionDays` አንብብ።
2. ይህ branch ላይ ብቻ push አድርግ። **`main` ላይ በፍጹም አትግፋ።**
3. ደረጃዎቹ §4 ላይ ናቸው: **R1 → R2 → R3 → R4**። እያንዳንዱ ደረጃ = አንድ commit + የባለቤቱ ፈቃድ። ከአንዱ ደረጃ በኋላ **ቁም**፣ ለባለቤቱ በአማርኛ አስረዳ፣ ፈቃድ ጠብቅ።
4. የትኛው ደረጃ እንዳለቀ ለማወቅ: §11 «የደረጃዎች ሁኔታ» ሰንጠረዥን እና የ `PROGRESS.md` የመጨረሻ ረድፍን አንብብ። ደረጃ ሲያልቅ §11 ን አዘምን።
5. §5 ላይ ያሉት ውሳኔዎች (`D-R1`…`D-R6`) ባለቤቱ ካልመለሰ R1 ኮድ አይጀመርም።
6. R1 ዳታ ይሰርዛል → **አንድ የውጭ review ዙር ግዴታ** (ገንዘብ/ደህንነት ደንብ)።
7. **የመጨረሻውን ሁኔታ ለማወቅ §15 ን አንብብ** (የባለቤቱ የ2026-11-24 ሁለተኛ ዙር መልሶች + የ branch ሁኔታ)።
8. **R1 review እና ማስተካከያ (ዙር 4):** [`STEP4-TASK_RETENTION_R1_REVIEW.md`](STEP4-TASK_RETENTION_R1_REVIEW.md) §16.7 — R1ን የሚዘጋው ቅደም ተከተል እዚያ ነው (§16.7.7)።
9. **የመጨረሻው ሁኔታ (ዙር 5): §17** — R2 ተጽፏል፣ ባለቤቱ merge አዟል፣ ቀጣዩ = **R3** (§17.9)። §17.2 ላይ ያሉትን ውሳኔዎች AI ራሱ ነው የወሰናቸው — ባለቤቱ ሊቀይራቸው ይችላል።

---

## 1. የተሰራው — በቀላል ቋንቋ

ዛሬ ስልኩ የተቀበለውን **ማንኛውንም የክፍያ መልዕክት ለዘላለም ያስቀምጣል** — ምንም አይሰረዝም። ፖሊሲው (RDP-41/44) ግን «ነፃ ሱቅ 7 ቀን፣ Premium 14 ቀን፣ ከዚያ ይጠፋል» ይላል። ይህ ዕቅድ:

- **R1** — ቀኑ ሲደርስ የድሮ ክፍያዎች ከስልኩ በራሳቸው ይጠፋሉ (በጀርባ፣ ስልኩን ሳያቀዘቅዝ)።
- **R2** — የክፍያ መልዕክቶች ገጽ ላይ «የ{n} ቀን ክፍያዎች» ማስጠንቀቂያ — **ባለቤቱ 2026-11-24: ካላንደሩ (ቀን መምረጫው) ሲነካ የሚወጣ ነው**፣ ቋሚ ሳጥን አይደለም (§15.4)።
- **R3** — Task 10 Step 3: የቀን ዝርዝሩ በ`created_at` (ስልኩ የተቀበለበት ሰዓት) በገጽ በገጽ (15 በ15) ይነበባል፤ ዝርዝሩና ጠቅላላው አንድ ይሆናሉ።
- **R4** — የሰራተኛ ታሪክ ስልኩ ሲዘጋ አይጠፋም (`O87`)፣ ቀኑ በኢትዮጵያ ቀን ዝርዝር፣ ገንዘብ በ integer፣ ርዕሱ ትክክል (`O137`–`O140`)።

## 2. ለምን አስፈለገ

- ፖሊሲ: RDP-41/44 (የዕድሜ መሰረዣ ለሁሉም ሁኔታ)፣ RDP-45 (10,000 ረድፍ ገደብ — ማስጠንቀቂያ ብቻ)፣ RDP-45a/b (በጀርባ ብቻ፣ LIMIT)፣ RDP §8.6 (ቋሚ AM/EN ማስጠንቀቂያ)፣ PREMIUM_SPEC §10.3 (VACUUM፣ ከመነሻ 30 ሰከንድ በኋላ ወይም ወደ ጀርባ ሲሄድ)።
- MASTER_GUIDE §5.5.1 Task 2 (መስመር ~547): retention የ Task 10 ቅድመ ሁኔታ ነው።
- የባለቤቱ ውሳኔዎች (2026-11-24):
  - Q1 = **«መ»** — መጀመሪያ የ7/14 ቀን መሰረዣ + ማስጠንቀቂያ። «7/14 ቀን» = ቀኑ ሲደርስ ክፍያው ከስልኩ ይጠፋል።
  - Q2 = **`created_at`** — ዝርዝሩና ጠቅላላው በትክክል እንዲገጥሙ።
  - Q3 = `o95-awash` እና `o95-boa-premium-bank` ተዋህደዋል፤ **አንድ branch**፣ ዕቅዱ branch ላይ።
  - Q4 = 4ቱ የሰራተኛ-ታሪክ ግኝቶች **አብረው** ይሰራሉ።

## 3. 📁 የሚነኩ ፋይሎች (ዕቅድ — አልተነኩም)

### 🆕 አዲስ (በዚህ commit)
- `.kiro/work/STEP4-TASK_RETENTION.md` — ይህ ሰነድ (Rule 15)።

### ✏️ ተዘጋጅተው ባለቤቱ የሚጭናቸው (ሰነድ ብቻ — በዚህ commit አልገቡም)
- `.kiro/work/SIDE_TASKS.md` — `O137`–`O140` (§10)። ✅ ገብቷል (2026-11-24፣ §15)
- `.kiro/PROGRESS.md` — አንድ ረድፍ (ዕቅዱ የት እንዳለ)። ✅ ገብቷል (2 ረድፍ፣ 2026-11-24፣ §15)

### 📋 በኋላ የሚነኩ (በደረጃ፣ በፈቃድ)
| ደረጃ | ፋይል | ምን |
|---|---|---|
| R1 | `android/.../NativePaymentDatabase.kt` | የተገደበ (bounded) መሰረዣ፣ የ resurrection ጥበቃ በ `storeCapturedPayment`፣ ቆጠራ |
| R1 | አዲስ `RetentionWorker.kt` ✅ | one-time unique WorkManager ስራ፣ 30 ሰከንድ መዘግየት + ንጹህ ህጎች (`RetentionPolicy`) + ትንሽ ማስታወሻ (`RetentionStore`) |
| R1 | `MainActivity.kt` | አዲስ channel method `setRetentionDays(businessId, days)`፣ `onResume` ላይ ስራውን መመዝገብ |
| R1 | ~~`EncryptedPrefsManager.kt`~~ **አልተነካም** (§14.3 ልዩነት 1) | የተረጋገጠ `retentionDays` በ `RetentionStore` (በ `RetentionWorker.kt` ውስጥ) ይቀመጣል |
| R1 | Dart: entitlements service | ከአገልጋይ የተረጋገጠ ንባብ በኋላ `retentionDays` ወደ Kotlin መላክ |
| R1 | `android/app/src/test/.../RetentionCutoffTest.kt` | pure-function JUnit (ተጽፎ፣ አይሄድም) |
| R2 | የክፍያ መልዕክቶች ገጽ (Dart) + ~~የትርጉም ፋይሎች~~ ✅ ዙር 5: `messages_day_picker.dart`፣ `notifications_log_page.dart`፣ `test/task10_step2_history_days_test.dart` (§17.4) | ~~ቋሚ ማስጠንቀቂያ~~ ቀን መምረጫው ሲከፈት የሚታይ መስመር + «አሳድግ» |
| R3 | `NativePaymentDatabase.kt`፣ `MainActivity.kt`፣ `owner_local_ledger_service.dart`፣ የመልዕክቶች ገጽ | `getOwnerIncomingRange` + cursor |
| R4 | `shared_transaction_service.dart`፣ `employee_history_page.dart`፣ `messages_day_picker.dart` (ዳግም መጠቀም ብቻ) | ቋሚ የሰራተኛ ታሪክ + `O137`–`O140` |

---

## 4. ደረጃዎቹ — አሁን → በኋላ

### R1 — ከስልኩ መሰረዝ (Kotlin) 🔴 review ዙር ግዴታ

**ዛሬ ኮዱ ውስጥ ያለው (main `c01c2e9`፣ ተነቦ የተረጋገጠ):**
- `NativePaymentDatabase.kt` (DB v12፣ ሰንጠረዥ `payment_events`): retention DELETE የለም፣ VACUUM የለም፣ ገደብ (cap) የለም። ብቸኛው delete `deleteEvent(id)` ነው — ማንም አይጠራውም።
- Indexes: `idx_created(created_at DESC)`፣ `idx_business`፣ `idx_auth`፣ `idx_sync`፣ `idx_match`፣ `idx_offer`።
- **የመመለስ (resurrection) አደጋ:** `storeCapturedPayment` «dedup marker አለ ግን ረድፍ የለም» ሲያገኝ እንደ የድሮ ኮድ ቅሪት ቆጥሮ ረድፉን **እንደገና ያስገባል** (comment: "events are never deleted")። ከተሰረዘ በኋላ የድሮ SMS እንደገና ቢታይ (recovery / notification ዳግም ማሳየት) ክፍያው ይመለሳል።
- Worker updates ሁሉ `WHERE id=? AND state=?` ናቸው → የተሰረዘ ረድፍ ላይ ዘግይቶ የሚመጣ callback 0 ረድፍ ይቀይራል፣ ረድፉን መፍጠር አይችልም። **ብቸኛው የመመለሻ መንገድ insert ነው።**
- `created_at` = የስልኩ ሰዓት። recovered ረድፎች `created_at` = postTime።
- `PROCESSING_LEASE_MS` 15 ደቂቃ፤ `OfferPublisher` `GIVE_UP_AFTER_MS` 24 ሰዓት → 7 ቀን ያለፈው ረድፍ ህያው ስራ አይደለም። ከ part C ወዲህ ሁሉም `local_only` ወይም `dead_letter` — ወደ `paymentEvents` ምንም አይጫንም።
- **Kotlin entitlements አያውቅም** — `retentionDays` በ Dart ብቻ (`lib/models/entitlements.dart`: Free 7 / Premium 14፣ fail-closed ወደ Free)።
- የታመነ ሰዓት ዘዴ አለ (`O104`): `PaymentMatchRunner.cachedServerOffsetMs(authUid)` ወይም AUTO_TIME በርቷል።
- `PaymentMatchWorker`: one-time unique ስራዎች ብቻ (`paybirr_payment_match_now` / `_recheck`)፤ periodic work አይፈቀድም (CONSTRAINT 3)።

| | አሁን | በኋላ |
|---|---|---|
| የድሮ ክፍያዎች | ለዘላለም ይቀመጣሉ | ከ cutoff በፊት የገቡት (`created_at` < cutoff) ይጠፋሉ — **ሁሉም ሁኔታ** (የተጋራ፣ ያልተጋራ፣ dead_letter…) RDP-44። (ባለቤቱ 2026-11-24: እነዚህ ሁኔታዎች — ተጋርቷል/ያልተጋራ… — ቀድሞ ተሰርተዋል፤ R1 ሁሉንም ይሰርዛል — §15.3) |
| Cutoff | — | የዛሬ − (`retentionDays` − 1) ቀን **የአካባቢ እኩለ ሌሊት** (ባለቤቱ «9 ሰዓት?» ብሎ ጠይቆ፣ መልሱ፦ ክፍያዎች አሁን በሚቀመጡበት/በሚቆጠሩበት መንገድ — እኩለ ሌሊት — ይቀጥል፤ §15.2) → ስልኩ በቀን ዝርዝሩ ላይ የሚታዩትን ቀናት በትክክል ያስቀምጣል (ነፃ: ዛሬ + 6 ቀን) |
| የቀን ብዛት ምንጭ | — | Dart ከአገልጋይ የተረጋገጠ ንባብ በኋላ `retentionDays`ን ይልካል → Kotlin በሱቅ ያስቀምጣል (EncryptedPrefs)። **ያልታወቀ → ምንም አይሰረዝም** (D-R1) |
| ሰዓት | — | የታመነ ሰዓት ብቻ (cached server offset ወይም AUTO_TIME)። ያልታመነ → ይዘለላል፣ ሌላ ጊዜ |
| መቼ | — | one-time unique WorkManager `paybirr_retention`፣ `KEEP`፣ 30 ሰከንድ መዘግየት፣ መተግበሪያ ሲከፈት (`onResume`) ይመዘገባል፣ በ N ሰዓት (ሀሳብ 6) አንድ ጊዜ ብቻ። UI thread ላይ ወይም startup ላይ በፍጹም |
| መጠን | — | በ batch: LIMIT 200 id × እስከ 10 batch በአንድ ሩጫ (2,000)፤ የቀረው በሚቀጥለው ሩጫ |
| ከ matching ጋር | — | match ሩጫ ከያዘው lock ጋር አንድ ላይ አይሮጥም (lock የት እንዳለ ኮድ ሲጻፍ አረጋግጥ — `MatchKick`/`PaymentMatchRunner`)፤ `state = processing` ሆኖ lease ያልጨረሰ ረድፍ አይሰረዝም |
| የመመለስ ጥበቃ | marker አለ + ረድፍ የለም → ይገባል | marker ይቀመጣል (`processed_transactions` አይሰረዝም)። marker ከ cutoff በፊት ከሆነ እና ረድፍ ከሌለ → `DUPLICATE` (አይገባም)። schema አይቀየርም |
| VACUUM | የለም | ከ ≥1,000 ጠቅላላ መሰረዣ በኋላ አንድ ጊዜ፣ በጀርባ (PREMIUM_SPEC §10.3) |
| 10,000 ገደብ | የለም | **ቆጠራ + ማስጠንቀቂያ log ብቻ** — ጊዜው ያልደረሰ ረድፍ አስቀድሞ አይሰረዝም (RDP-45) |
| Logs | — | ቁጥሮች ብቻ: `RETENTION_DONE deleted=N remaining=M skipped=reason` — ስም፣ ገንዘብ፣ ማጣቀሻ የለም |
| Tests | — | pure-function `cutoffMs(nowMs, days, zone)` JUnit: እኩለ ሌሊት፣ ጳጉሜ፣ timezone መቀየር (ተጽፎ፣ **አይሄድም**) |

### R2 — ቋሚ ማስጠንቀቂያ (የክፍያ መልዕክቶች ገጽ)

| | አሁን | በኋላ |
|---|---|---|
| ማስጠንቀቂያ | የለም | **ባለቤቱ 2026-11-24 (§15.4): ካላንደሩ (ቀን መምረጫው) ሲነካ ይወጣል** — ~~ገጹ ላይ ሁልጊዜ የሚታይ ትንሽ ሳጥን~~ (RDP §8.6 «ቋሚ» ከዚህ ጋር ሲጋጭ R2 ሲጀመር ይጠየቅ)። `{n}` = `Entitlements.retentionDays`። **D-R4 (ባለቤቱ 2026-11-24):** ጽሑፉ «የ{n} ቀን ክፍያዎች»፣ አጠገቡ «አሳድግ» — መነሻ (Home) ገጽ ላይ ባለው የ Premium ቀለም/ቁልፍ። Premium ሱቅ ላይ «አሳድግ» አይታይም (ሀሳብ — R2 ሲጀመር ይረጋገጥ) |
| አማርኛ | — | «የ{n} ቀን ክፍያዎች» **[አሳድግ]** (ባለቤቱ D-R4)። ~~የቀድሞ ረቂቅ: «የክፍያ መልዕክቶች ከ{n} ቀን በኋላ ከዚህ ስልክ ይጠፋሉ…»~~ |
| English (draft) | — | "{n} days of payments" **[Upgrade]** — ቃሉ R2 ሲጀመር ከባለቤቱ ጋር ይረጋገጥ |

### R3 — Task 10 Step 3: በቀን + በገጽ ንባብ (`created_at`)

| | አሁን | በኋላ |
|---|---|---|
| ዝርዝር | `getOwnerIncoming(limit)`: `created_at DESC`፣ 1..200፣ የቀን ክልል ወይም cursor የለም | አዲስ `getOwnerIncomingRange(fromMs, toMs, limit, cursorCreatedAt, cursorId)`፣ ገጽ = 15፣ `(created_at, id)` cursor |
| ጠቅላላ | `getOwnerTotals(fromMs, toMs)` በ `created_at` | **አይቀየርም** — ዝርዝሩ አሁን በተመሳሳይ መሰረት ስለሚነበብ ይገጥማሉ |
| Index | `idx_created` አለ | ያው — migration የለም |
| የሚታየው ሰዓት | የባንክ ሰዓት | **አይቀየርም** (D-R3) — መቧደኑ ብቻ በ `created_at` |
| ገደብ | — | ቀኖች ከ `retentionDays` ውጪ አይጠየቁም (Premium ቀናት 🔒 እንደ ዛሬው) |

### R4 — የሰራተኛ ታሪክ (`O87` a + c፣ `O137`–`O140`)

| | አሁን | በኋላ |
|---|---|---|
| ማስቀመጫ | `_transactions` RAM ብቻ — መተግበሪያው ሲዘጋ ወይም uid ሲቀየር ይጠፋል | የዚህ ስልክ ብቻ የተመሰጠረ JSON፤ `uid + businessId` ወሰን፣ ከAndroid backup ውጭ (§18) |
| ገደብ | — | ከ cutoff (ያው የ R1 ቀመር) በፊት ያሉ ይሰረዛሉ፤ ብዛቱ ≤ `retentionDays × dailyPaymentLimit` (ከ Entitlements፣ በኮድ ቁጥር አይጻፍም) |
| ገንዘብ (`O138`) | `fold<double>` + `t.amount` | integer minor units (Rule 5) |
| የቀን ምርጫ (`O137`) | ዛሬ/ትናንት/ሳምንት/ወር/የፈረንጅ ቀን እስከ 1 ዓመት | `historyDayOptions(now, allowedDays, premiumDays)` — የኢትዮጵያ ቀን፣ Premium ቀናት 🔒 (እንደ ባለቤቱ ገጽ) |
| የካርድ ርዕስ (`O139`) | ሁልጊዜ «የዛሬ ጠቅላላ ገቢ» | የተመረጠውን ቀን ይከተላል (ለምሳሌ «የትናንት ጠቅላላ ገቢ») |
| የእንግሊዝኛ ስም (`O140`) | filter "Failed"፣ ካርድ "Expired" | አንድ ቃል። **አማርኛው ትክክል ነው** — አይቀየርም። enum ስሞቹ አይቀየሩም (refactor የለም) — comment ብቻ |
| ስም (`O87` c) | server confirm ላይ senderName አይዘምንም | ይዘምናል |
| ሲወጡ (sign-out) | ይጠፋል (RAM) | **D-R5 (ባለቤቱ 2026-11-24):** አይጠፋም። ያው ሰው በዚያው ስልክ ሲገባ ይታያል (እንደ ዛሬው የመግቢያ አሰራር)፤ በዚያ ስልክ **ሌላ** መለያ ከገባ የቀደመው ታሪክ ይጠፋል፤ ሌላ ስልክ ላይ አይታይም (በስልኩ ብቻ ስለሚቀመጥ) |

### በኋላ — በዚህ branch አይደለም
- **Firestore cleanup** (RDP-42 / §7.3 / `O86`): `offers`፣ `offerSecrets`፣ `offerReceipts` (ሙሉ የከፋይ ስም + ማጣቀሻ)፣ `offerHints`፣ `offerIndex`፣ `dailyCounters`፣ `paymentRequests` ለዘላለም ይቀመጣሉ። ይህ rules ለውጥ + የታመነ server timestamp ይፈልጋል → **የራሱ task፣ የራሱ review**።
- Task 10 Step 4።

---

## 5. ❓ የባለቤቱ ውሳኔዎች (ከ R1 ኮድ በፊት)

| ID | ጥያቄ | ምክሬ |
|---|---|---|
| **D-R1** | ስልኩ ሱቁ ነፃ ወይም Premium መሆኑን ከአገልጋይ ማረጋገጥ ካልቻለ? | **ምንም አትሰርዝ** — ቀጣዩ የተረጋገጠ ንባብ ድረስ ጠብቅ። (Premium ባለቤት offline ሆኖ በስህተት ወደ 7 ቀን ወርዶ ቀን 8–14 እንዳይጠፋ) |
| **D-R2** | በዚህ ስልክ ላይ የሌላ መለያ (account) ረድፎች (`O19`) ካሉ? | የዚያ ሱቅ የተረጋገጠ ቀን ብዛት ከሌለ — **Premium ርዝመት (14)** ተጠቀም፣ ከዚያ በኋላ ሰርዝ (ለዘላለም እንዳይቀመጡ) |
| **D-R3** | መቧደን በ `created_at`፣ ካርዱ ላይ የሚታየው ሰዓት የባንክ ሰዓት ሆኖ ይቀጥል? | አዎ — እኩለ ሌሊት አካባቢ ያለ ክፍያ ብቻ ሊለያይ ይችላል |
| **D-R4** | የማስጠንቀቂያው ጽሑፍ (R2) ትክክል ነው? | ረቂቁን ይቀበሉ ወይም ያስተካክሉ |
| **D-R5** | ሰራተኛ ሲወጣ (sign-out) ታሪኩ ይቀመጥ ወይስ ይጥፋ? | **ይጥፋ** — የከፋይ ስሞች ስላሉበት፣ ስልኩ የሌላ ሰው ሊሆን ይችላል |
| **D-R6** ⚠️ | **የመጀመሪያው ሩጫ ከ7/14 ቀን በላይ የሆኑትን የድሮ የሙከራ ክፍያዎች ሁሉ ለዘላለም ይሰርዛል** (እስካሁን ምንም ተሰርዞ ስለማያውቅ)። ይስማማሉ? | የሙከራ ስልኩ ላይ የሚፈልጉት የድሮ ክፍያ ካለ አስቀድመው ፎቶ ያንሱ |

### የባለቤቱ መልሶች (2026-11-24)

| ID | መልስ |
|---|---|
| **D-R1** | ✅ ምክሩ ተቀብሏል — ካልተረጋገጠ **ምንም አይሰረዝም** |
| **D-R2** | ✅ ምክሩ ተቀብሏል — የሌላ መለያ ረድፎች በ **Premium ርዝመት** ይሰረዛሉ |
| **D-R3** | ✅ አዎ — መቧደን በ `created_at`፣ ካርዱ ላይ የባንክ ሰዓት። (የ `STEP5-TASK10.md` §3 «list grouped by `source_event_time`» ውሳኔን ይተካል — R3 ሲሰራ እዚያ ማስታወሻ ይጨመር) |
| **D-R4** | ✏️ ተቀይሯል — «የ{n} ቀን ክፍያዎች» + አጠገቡ «አሳድግ» በ Home የ Premium ቀለም (§4 R2) |
| **D-R5** | ✏️ ተቀይሯል — ሲወጣ አይጠፋም፤ ያው ሰው በዚያው ስልክ ሲገባ ይታያል፤ ሌላ መለያ/ሌላ ስልክ → አይታይም (§4 R4) |
| **D-R6** | ✅ ተስማምተዋል — የመጀመሪያው ሩጫ የድሮ የሙከራ ክፍያዎችን ይሰርዛል |

- «sign-out ካደረጉ በኋላ በዚያው ስልክ ሲገቡ OTP አይጠየቅም» — ባለቤቱ (2026-11-24): **ይህ ሆን ተብሎ የተሰራ ነው፣ ችግር አይደለም**፤ ለ D-R5 እንደ ምሳሌ ነው የቀረበው። **አልተመዘገበም።**
- Awash (`o95-awash`): GitHub ላይ ተረጋግጧል — ከ `main` ጋር ሲነጻጸር 0 አዲስ commit፣ 20 ወደ ኋላ → ሙሉ በሙሉ `main` ውስጥ ገብቷል። የሚዋሃድ የለም።

## 6. ⚠️ አደጋዎች

- **የተሳሳተ/በእጅ የተቀየረ ሰዓት** → የታመነ ሰዓት ከሌለ አይሰረዝም።
- **Premium ሲያልቅ** → ቀን 8–14 ይጠፋሉ (ፖሊሲው ይህ ነው፤ R2 ማስጠንቀቂያው ይነግራል)።
- **Offline Premium ባለቤት** ወደ Free ቢወድቅ → D-R1 ይከላከላል።
- **እኩለ ሌሊት፣ ጳጉሜ፣ timezone** → pure-function tests።
- **10,000 ገደብ** → ማስጠንቀቂያ ብቻ፤ የእውነት ገደብ አያያዝ ሌላ ውሳኔ።
- **የመመለስ (resurrection)** → marker ይቀመጣል + `DUPLICATE` ጥበቃ።

## 7. 🚫 የማይቀየረው

- የጠቅላላ ገቢ ስሌት (`getOwnerTotals`)፣ matching፣ የ SMS መያዝ (capture)፣ Firestore / rules፣ entitlements ሎጂክ፣ የመነሻ (Home) ገጽ።
- **በአገልጋዩ (Firestore) ላይ ምንም አይሰረዝም።**
- DB schema / version (v12) አይቀየርም።

## 8. ✅ የተረጋገጠ vs 📋 ያልተረጋገጠ

| ✅ ተነቦ የተረጋገጠ (main `c01c2e9`) | 📋 ገና ያልተረጋገጠ |
|---|---|
| ምንም retention DELETE የለም | ~~match lock በትክክል የት እንዳለ~~ → ✅ `PaymentMatchRunner.withRunLock` (`runLock` Mutex) |
| `storeCapturedPayment` የመመለስ መንገድ | ~~`processed_transactions` marker ላይ timestamp አምድ መኖሩ~~ → ✅ **አለ** (`timestamp INTEGER NOT NULL`፣ `NativePaymentDatabase.kt` `COL_DEDUP_TS`) |
| updates ሁሉ `WHERE id=? AND state=?` | `CompletedTransaction.amount` አይነት (R4 ሲጻፍ) |
| `retentionDays` በ Dart ብቻ | ምንም ኮድ አልተሰራም፣ አልተሞከረም |

## 9. 💎 Premium እና 🔴 ደህንነት ማረጋገጫ

- 7/14 በኮድ አይጻፍም — `Entitlements.retentionDays` ብቻ (RDP-43/48)።
- Fail-closed: ያልታወቀ = አይሰረዝም (መሰረዝ የማይመለስ ስለሆነ ከ "Free" fail-closed ይለያል — D-R1)።
- ክራሽ: worker ሁሉ `try/catch`፣ ስህተት = `success()` + log (እንደ `PaymentMatchWorker`)፤ UI thread ላይ ምንም የለም።
- R1 → አንድ የውጭ review ዙር።

## 10. 🐛 የተገኘ ግን ያልተነካ (የተመዘገበ)

| ID | ከባድነት | ምን |
|---|---|---|
| `O137` | 🟡 | የሰራተኛ የቀን ምርጫ ከ `retentionDays` ጋር አልተያያዘም (የፈረንጅ ቀን፣ እስከ 1 ዓመት) |
| `O138` | 🟠 | የሰራተኛ ጠቅላላ በ `double` ይደመራል (Rule 5) |
| `O139` | 🟢 | የሰራተኛ ካርድ ርዕስ ሁልጊዜ «የዛሬ ጠቅላላ ገቢ» |
| `O140` | 🟢 | እንግሊዝኛ "Failed"/"Expired" አይገጥሙም፤ enum ስሞች ግራ ያጋባሉ — **አማርኛው ትክክል ነው** |

> 🤖 **ለሚቀጥለው AI:** እነዚህ 4 ረድፎች በ `SIDE_TASKS.md` ቅርጸት ተዘጋጅተዋል (`O138` → «🟠 Next» መጨረሻ፣ `O137` → «🟡 Low» መጨረሻ፣ `O139`/`O140` → «🟢 Minor» መጨረሻ)፣ እና አንድ `PROGRESS.md` ረድፍም ተዘጋጅቷል። ፋይሎቹ ትልቅ ስለሆኑ (~147 KB / ~159 KB) በዚህ commit አልገቡም — ባለቤቱ ራሱ ይጭናቸዋል። **`SIDE_TASKS.md` ላይ `O137` ከሌለ አስገባቸው**፤ ቀጣዩ ነፃ ID ከዚያ በኋላ `O141` ነው። ✅ **2026-11-24 ገብተዋል** (§15)።

**እርማት (ለባለቤቱ):** ቀደም ብዬ «የአማርኛ ስሞቹ ተገለባብጠዋል» ብዬ ነበር — ስህተት ነበር። አማርኛው ትክክል ነው፤ ግራ የሚያጋቡት የኮዱ ውስጥ ስሞች (`pending` → `expired`) እና የእንግሊዝኛው ቃላት ናቸው።

## 11. 📊 የደረጃዎች ሁኔታ (ለሚቀጥለው AI — ደረጃ ሲያልቅ አዘምን)

| ደረጃ | ሁኔታ | Commit | ማስታወሻ |
|---|---|---|---|
| ዕቅድ | ✅ ተጽፏል | (ከ R1 ጋር በአንድ commit) | ውሳኔዎች D-R1…D-R6 ተመልሰዋል (§5) |
| R1 | 🔄 ኮድ GitHub ላይ — 📋 አልተኮምፓይልም፣ አልተሞከረም | `adf95e5` (+ `9a46d37` ማስታወሻ) — **`main` ላይ** (§15.1) | **የውጭ review ዙር ገና** → ከዚያ የባለቤቱ tests + የስልክ ሙከራ (§14) |
| ሰነዶች (ዙር 2) | ✅ ተጽፏል | (ባለቤቱ በ branch ላይ ሲጭን) | PROGRESS 2 ረድፍ · `O137`–`O140` · §15 |
| R1 review + ማስተካከያ (ዙር 4) | 🔄 Kotlin ክፍል branch ላይ (`e1496f4`)፤ Dart ክፍል (F3) በ `retention-r2.patch` — 📋 አልተኮምፓይልም፣ አልተሞከረም | `e1496f4` + (ባለቤቱ `retention-r2.patch` ሲጭን) | F1 አገልጋይ ሰዓት ግዴታ · F2 የባንክ ሰዓት ጥበቃ · F3 ግልጽ snapshot ብቻ → [R1_REVIEW §16.7](STEP4-TASK_RETENTION_R1_REVIEW.md)። **R1 የሚዘጋው:** የባለቤቱ tests + የሙከራ ስልክ (§14.6) |
| R2 | 🔄 ኮድ ተጽፏል (ዙር 5) — 📋 አልተኮምፓይልም፣ አልተሞከረም | (ባለቤቱ `retention-r2.patch` ሲጭን) | §17 — የባለቤቱ tests + የስልክ ሙከራ §17.7 ሲያልፉ ✅ |
| R3 | 🔄 ኮድና ፈተና ተጽፈዋል፤ በስልክ አልተሞከረም | `c7e6cea` መነሻ → `paybirr-retention-r3-r4-v2.diff` | የቀን ፍለጋ ከመጀመሪያው ገጽ በላይ፤ §18 |
| R4 | 🔄 ኮድና ፈተና ተጽፈዋል፤ በስልክ አልተሞከረም | በዚያው `.diff` | በስልኩ ብቻ የሚቀመጥ ታሪክ፤ `O87(a,c)`፣ `O137`–`O140` ክፍት ናቸው፤ §18 |

## 12. ➡️ ቀጣዩ ስራ

ባለቤቱ D-R1…D-R6 ይመልሳል → R1 ዝርዝር (ችግሩ · ምን · አሁን→በኋላ · የማይቀየረው) በአማርኛ → ፈቃድ → ኮድ → review → የስልክ ሙከራ።

**የስልክ ሙከራ (R1፣ ለባለቤቱ):** ሰዓቱን በእጅ አይቀይሩ (ያኔ ሰዓቱ «ያልታመነ» ይሆንና ምንም አይሰረዝም)። ስልኩ ላይ የድሮ (ከ7 ቀን በላይ) የሙከራ ክፍያዎች ስላሉ፣ አዲሱን ስሪት ጭነው ከከፈቱ ከ ~30 ሰከንድ በኋላ log ላይ `RETENTION_DONE deleted=N` ይታያል።

**2026-11-24 ዙር 5:** R2 ተጽፏል (§17)። ቀጣዩ ስራ = **R3** — §17.9።

## 13. 📚 ትምህርት (ለባለቤቱ)

- **Cutoff** = «ከዚህ ሰዓት በፊት የገባ ይጠፋል» የሚል መስመር።
- **Resurrection** = የተሰረዘ ነገር በስህተት ተመልሶ መምጣት — እዚህ የድሮ SMS ዳግም ቢታይ።
- **Batch** = ስልኩ እንዳይቀዘቅዝ በትንሽ በትንሽ (200 በ200) መስራት።
- **VACUUM** = ከተሰረዘ በኋላ ባዶውን ቦታ ለስልኩ መመለስ።

---

## 14. R1 — የተሰራው (2026-11-24፣ Claude / Langdock)

### 14.1 በቀላል ቋንቋ

የባለቤቱ ስልክ አሁን የድሮ የክፍያ መልዕክቶችን **በራሱ ይሰርዛል**፦ ነፃ ሱቅ ዛሬን + ያለፉትን 6 ቀናት፣ Premium ዛሬን + ያለፉትን 13 ቀናት ያስቀምጣል (ቁጥሮቹ ከ `Entitlements.retentionDays` ይመጣሉ — ኮዱ ውስጥ 7/14 የለም)። ስራው በጀርባ ነው፦ መተግበሪያው ከተከፈተ ከ30 ሰከንድ በኋላ፣ 200 በ200፣ በአንድ ሩጫ እስከ 2,000። የተሰረዘ ክፍያ ያው SMS ዳግም ቢታይ **ተመልሶ አይገባም**። ጥርጣሬ ካለ (የቀን ብዛቱ ከአገልጋይ አልተረጋገጠም፣ የስልኩ ሰዓት አይታመንም፣ ባለቤቱ አልገባም፣ ስህተት) **ምንም አይሰረዝም**።

### 14.2 አሁን → በኋላ

| | አሁን | በኋላ |
|---|---|---|
| የድሮ ክፍያዎች | ለዘላለም ይቀመጣሉ | `created_at` < cutoff የሆኑ ሁሉ ይጠፋሉ (ሁሉም ሁኔታ፣ RDP-44) |
| Cutoff | — | የስልኩ ዛሬ − (`retentionDays` − 1) ቀን፣ የአካባቢ እኩለ ሌሊት = የቀን ዝርዝሩ የሚያሳያቸው ቀናት በትክክል |
| የቀን ብዛት | Dart ብቻ ያውቃል | Dart ከ**አገልጋይ የተረጋገጠ** snapshot በኋላ ብቻ ይልካል (`setRetentionDays`)፤ Kotlin የሚቀበለው ለዚሁ ስልክ የባለቤት scope ብቻ ነው፤ ያልታወቀ → አይሰረዝም (D-R1) |
| የሌላ መለያ ረድፎች | ለዘላለም | በረጅሙ ዕቅድ ርዝመት (`Entitlements.premium().retentionDays`) ይሰረዛሉ (D-R2) |
| መቼ | — | `paybirr_retention` (one-time unique፣ `KEEP`፣ 30 ሰከንድ)፤ `onResume` እና የቀን ብዛቱ ሲደርስ ይመዘገባል፤ ሙሉ ሩጫ በ6 ሰዓት አንዴ፤ ያላለቀ ሩጫ በሚቀጥለው መክፈቻ ይቀጥላል |
| ከ matching ጋር | — | በ `PaymentMatchRunner.withRunLock` ውስጥ ይሮጣል፤ lease ያልጨረሰ `processing` ረድፍ አይሰረዝም |
| የመመለስ ጥበቃ | marker አለ + ረድፍ የለም → ይገባል | marker ወይም SMSው ከመጨረሻው cutoff በፊት ከሆነ → `DUPLICATE` (`STORE_SKIPPED reason=RETENTION_EXPIRED`)። markers አይሰረዙም፤ schema አልተቀየረም |
| VACUUM | የለም | ከ ≥1,000 መሰረዣ በኋላ አንዴ፣ በጀርባ |
| 10,000 ገደብ | የለም | ቆጠራ + `RETENTION_ROW_LIMIT_WARNING` ብቻ |
| Logs | — | `RETENTION_DONE deleted=N remaining=M more=… failed=… vacuum=… skipped=reason` — ቁጥርና ቋሚ ቃላት ብቻ |

### 14.3 ከዕቅዱ የተለዩ (ለባለቤቱና ለ reviewer)

1. **`EncryptedPrefsManager.kt` አልተነካም።** ዕቅዱ የቀን ብዛቱን እዚያ አስቀምጥ ይል ነበር። ያ ፋይል የ G1 (መግቢያ/መውጫ) ደህንነት ፋይል ስለሆነ አልነካሁትም፤ ቁጥሮቹ በተለየ ትንሽ ማስቀመጫ (`RetentionStore`፣ `paybirr_retention`) ናቸው — ቁጥር ብቻ፣ የሱቅ መለያው በ hash።
2. **ሰዓት፦** cutoff የሚሰላው **በስልኩ ሰዓት** ነው (ምክንያቱም `created_at` የስልኩ ሰዓት ነው)፤ ግን የሚሰረዘው የስልኩ ሰዓት ከአገልጋዩ ሰዓት ጋር በ10 ደቂቃ ውስጥ ሲስማማ፣ ወይም የአገልጋይ ንባብ ከሌለ «automatic time» ሲበራ ብቻ ነው። በእጅ የተሳሳተ ሰዓት (ለምሳሌ ዓመቱ በኢትዮጵያ አቆጣጠር የተሞላ ስልክ) → **ምንም አይሰረዝም**። (የአገልጋይ ሰዓትን በቀጥታ መጠቀም ሰዓቱ ወደ ኋላ በተሞላ ስልክ ላይ የዛሬ ክፍያዎችን ይሰርዝ ነበር።) ⚠️ **ዙር 4 (`e1496f4`):** «automatic time» አማራጩ ተወግዷል — የአገልጋይ ሰዓት ንባብ ከሌለ አይሰረዝም ([R1_REVIEW §16.7](STEP4-TASK_RETENTION_R1_REVIEW.md))።
3. **የመመለስ ጥበቃ** በአንድ የስልክ-አቀፍ «የመጨረሻ cutoff» (high-water) ነው፣ ከመጀመሪያው ረድፍ መሰረዝ **በፊት** ይቀመጣል (ካልተቀመጠ አይሰረዝም)። ከ marker ሰዓት በተጨማሪ የ SMSው ሰዓትም ይታያል (ዘግይቶ recover የተደረገ ረድፍ)።
4. **D-R2፦** የሌላ መለያ ረድፎች ሁልጊዜ በረጅሙ ዕቅድ ርዝመት ይሰረዛሉ (የዚያ ሱቅ የራሱ ቁጥር ቢታወቅም) — ቀላል እና ከማንኛውም ዕቅድ ቀድሞ አይሰርዝም።
5. **ማን ይልካል፦** Dart ከማንኛውም የተረጋገጠ snapshot በኋላ ይልካል፤ «ባለቤት ነው?» የሚለውን Kotlin ራሱ (`resolveOwnerScope`) ይወስናል — የሰራተኛ ስልክ ላይ ውድቅ ይሆናል።

### 14.4 የታወቁ ገደቦች (አልተነኩም)

- ማጣቀሻ (txn id) **የሌላቸው** ረድፎች (በአብዛኛው ያልተተነተኑ `dead_letter`) marker ስለሌላቸው ጥበቃው አይሸፍናቸውም፤ ከተሰረዙ በኋላ recovery ዳግም ቢያገኛቸው በድሮ ቀናቸው ይገባሉ እና በሚቀጥለው ሩጫ እንደገና ይጠፋሉ። ገቢ ተብለው አይቆጠሩም።
- ስልኩ ሰዓቱ ተሳስቶ በነበረ ጊዜ የተያዙ ክፍያዎች `created_at`ቸው የተሳሳተ ስለሆነ ቀድመው ወይም ዘግይተው ሊጠፉ ይችላሉ (የቀን ዝርዝሩም በዚያው ቀን ነው የሚያሳያቸው)።
- ነፃ ሱቅ Premium ገዝቶ ስልኩ ገና ከአገልጋይ ካላረጋገጠ (offline)፣ ስልኩ የመጨረሻውን የተረጋገጠ ቁጥር (ነፃ) ይጠቀማል።
- VACUUM ከ matching ጋር በአንድ lock ውስጥ ነው፤ DB ከተያዘ ይወድቃል እና ሌላ ጊዜ ይሞከራል።
- የ 10,000 ገደብ እውነተኛ አያያዝ (RDP-45) አልተሰራም — ማስጠንቀቂያ ብቻ።

### 14.5 📁 የተነኩ ፋይሎች

| | ፋይል | ምን |
|---|---|---|
| 🆕 | `android/app/src/main/kotlin/com/example/paybirr/RetentionWorker.kt` | `RetentionPolicy` (ንጹህ ህጎች) · `RetentionStore` · `RetentionRunner` · `RetentionWorker` |
| 🆕 | `android/app/src/test/kotlin/com/example/paybirr/RetentionCutoffTest.kt` | 9 JUnit tests: እኩለ ሌሊት፣ ጳጉሜ/ወር/ዓመት፣ timezone፣ DST፣ የማይጠቅም ግቤት፣ 6 ሰዓት፣ የታመነ ሰዓት፣ የመመለስ ጥበቃ |
| ✏️ | `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` | `deleteExpiredBatch` · `countPaymentRows` · `vacuum` · `removedByRetention` + በ `storeCapturedPayment` አንድ `else if` |
| ✏️ | `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` | channel method `setRetentionDays` · `onResume` ላይ `RetentionWorker.schedule` |
| ✏️ | `lib/services/entitlements_service.dart` | ከተረጋገጠ snapshot በኋላ `_sendRetentionDays` |
| 🆕 | `.kiro/work/STEP4-TASK_RETENTION.md` | ይህ ሰነድ (branch ላይ ለመጀመሪያ ጊዜ) |

**አልተነኩም:** `firestore.rules`፣ Firestore ዳታ፣ DB schema/version (v12)፣ `getOwnerTotals`፣ matching፣ SMS መያዝ (ከአንዱ `else if` በስተቀር)፣ `EncryptedPrefsManager.kt`፣ Home ገጽ፣ የክፍያ መልዕክቶች ገጽ፣ የሰራተኛ ገጾች።

### 14.6 ✅ / 📋 / 🧪

| | |
|---|---|
| ✅ የተረጋገጠ | ነባር ፋይሎቹ ከ branch ጋር byte-ለ-byte አንድ መሆናቸው (git blob SHA) · ለውጦቹ በፕሮግራም ተደርገዋል (እያንዳንዱ መልሕቅ በትክክል አንዴ) · `git diff --check` · `git apply --check` በንጹህ base ላይ · የ DELETE ትዕዛዙ በእውነተኛ SQLite ላይ በ10 ረድፍ ተሞክሯል (የቆየ ይጠፋል፣ ጠርዝ/አዲስ/ህያው-lease ይቀራል፣ `idx_created` ይጠቀማል) · የ test የሚጠበቁ ቀኖች በተለየ ስሌት (Python) |
| 📋 የተጻፈ ብቻ | Kotlin **አልተኮምፓይልም** · `RetentionCutoffTest` (9) አልሄደም · `dart format`/`flutter analyze`/`flutter test` አልሄዱም (AGENTS rule 14) · ስልክ ላይ አልተሞከረም · **የውጭ review ዙር ገና** |
| 🧪 የባለቤቱ ሙከራ | ① tests: Kotlin unit tests → `flutter analyze` → `flutter test` ② የባለቤት APK ጭነው ይክፈቱ (internet በርቶ፣ ሰዓቱን በእጅ **ሳይቀይሩ**) ③ ከ ~30–40 ሰከንድ በኋላ log ላይ `RETENTION_DAYS_SAVED committed=true` ከዚያ `RETENTION_DONE deleted=N …` ④ የክፍያ መልዕክቶች ገጽ: ከ7 (ነፃ) / 14 (Premium) ቀን በላይ የሆኑ አይታዩም፣ የዛሬ ጠቅላላ አልተቀየረም ⑤ መተግበሪያውን ዘግተው ወዲያው ይክፈቱ → `skipped=NOT_DUE` ⑥ ሰዓቱን በእጅ ወደ ኋላ ቀይረው ይክፈቱ → `skipped=CLOCK_UNTRUSTED` ወይም `NOT_DUE`፣ ምንም አይጠፋም ⑦ የሰራተኛ ስልክ: `RETENTION_DAYS_REJECTED reason=SCOPE`፣ ምንም አይቀየርም |

### 14.7 📋 ለውጭ review የሚቀዱ ፋይሎች

1. `android/app/src/main/kotlin/com/example/paybirr/RetentionWorker.kt`
2. `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` (`storeCapturedPayment`፣ `removedByRetention`፣ `deleteExpiredBatch`)
3. `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt` (`setRetentionDays`፣ `onResume`)
4. `lib/services/entitlements_service.dart` (`_sendRetentionDays`)
5. `android/app/src/test/kotlin/com/example/paybirr/RetentionCutoffTest.kt`
6. ይህ ሰነድ

**ለ reviewer ጥያቄዎች:** (ሀ) የተሰረዘ ክፍያ ተመልሶ የሚገባበት መንገድ ቀርቷል? (ለ) ገና ያልደረሰ ክፍያ የሚሰረዝበት መንገድ አለ (ሰዓት፣ timezone፣ የቀን ብዛት)? (ሐ) ከ matching/publish ጋር ውድድር (race)? (መ) UI thread ላይ ከባድ ስራ አለ?

### 14.8 `PROGRESS.md` ረድፍ (✅ 2026-11-24 ገብቷል — በ `main` ሁኔታ ተስተካክሎ፤ §15)

`PROGRESS.md` ~155 KB ስለሆነ በዚህ patch አልተነካም (የመጨረሻ ረድፉ ከ branch ጋር አንድ መሆኑ አልተረጋገጠም)። ቀጣዩ AI ወይም ባለቤቱ ይህን አንድ ረድፍ መጨረሻ ላይ ይጨምር፦

```
| 2026-11-24 | Step 4 / retention R1 (owner «አዎ፣ ጀምር» + D-R1…D-R6; branch `retention-7-14`; base `main` `c01c2e9`; no rules / schema change) | Owner phone deletes payment rows older than `Entitlements.retentionDays` (all states, RDP-44): one-time unique background work 30 s after app open, 200 × ≤10 per run, under the match lock; days handed over by Dart only from a server snapshot (unknown → no delete, D-R1); other accounts' rows at the longest plan length (D-R2); phone clock must be trusted; deleted payment never stored again (dedup marker kept + high-water cut-off); VACUUM after ≥1,000; 10,000 = warning only. Plan + owner answers D-R1…D-R6 in the work doc. `O137`–`O140` still to be added to SIDE_TASKS. → [STEP4-TASK_RETENTION §14](work/STEP4-TASK_RETENTION.md) | file identity by git blob SHA · scripted edits · `git diff --check` · `git apply --check` on a clean base · DELETE statement run on real SQLite (10 rows) · test dates recomputed in Python | Kotlin not compiled; `RetentionCutoffTest` (9), `flutter analyze`/`test`, phone: not run; external review round NOT done | Owner: apply patch on `retention-7-14` → external review of R1 → Kotlin tests → analyze/test → owner APK → phone steps §14.6. Then R2 (owner approval) |
```

### 14.9 ➡️ ቀጣዩ

R1 የውጭ review → ግኝቶች ካሉ እዚሁ branch ላይ ይስተካከላሉ → የባለቤቱ tests + የስልክ ሙከራ → ከዚያ ብቻ **R2** (ማስጠንቀቂያ፣ D-R4) በባለቤቱ ፈቃድ። ቀጣዩ AI: `SIDE_TASKS.md` ላይ `O137`–`O140` ከሌሉ ከ §10 አስገባ፤ ቀጣዩ ነፃ ID `O141` ነው።

---

## 15. 2026-11-24 ዙር 2 — የባለቤቱ መልሶች እና የሰነድ ስራ (Claude / Langdock)

### 15.1 Branch ሁኔታ (GitHub ላይ ተረጋግጧል)

| | ሁኔታ |
|---|---|
| `main` | `c01c2e9` → `adf95e5` «Retention R1…» (6 ፋይሎች፣ +956/−3) → `9a46d37` «rentantion» (በዚህ ሰነድ ላይ የባለቤቱ 3 ማስታወሻዎች) |
| `retention-7-14` | አሁንም `c01c2e9` — **0 ወደ ፊት፣ 2 ወደ ኋላ** (R1 የለውም) |
| ባለቤቱ (2026-11-24) | **`main` ላይ ይቆይ** (revert የለም)፤ `retention-7-14` ከ `main` ጋር አንድ ይደረግ (fast-forward)፤ ከዚህ በኋላ ሁሉም ስራ በ branch ላይ ብቻ |
| ⚠️ ማስጠንቀቂያ | `main` ያልተገመገመ መሰረዣ ኮድ ይዟል → ከ `main` የተሰራ APK እውነተኛ ክፍያ ባለበት ስልክ ላይ **አይጫንም** እስከ review + tests። የሙከራ ስልክ: D-R6 ተቀብሏል |

### 15.2 የመሰረዣው ሰዓት (ባለቤቱ: «9 ሰዓት?»)

- ባለቤቱ: «ሰዓቱ አሁን ክፍያዎችን እንደሚያስቀምጠው አይነት ይሁን፣ አዲስ ሳትፈጥር — ወይም የተሻለ ካለ ተጠቀም»።
- ተነቦ የተረጋገጠ (`main`): Home «የዛሬ ጠቅላላ» (`todayTotals`)፣ የክፍያ መልዕክቶች የቀን ዝርዝር (`historyDayOptions`፣ `dayTotals`) እና `getOwnerTotals` ሁሉም ቀኑን የሚጀምሩት **በስልኩ የአካባቢ እኩለ ሌሊት** (ከሌሊቱ 6 ሰዓት) ነው፤ ቡድኑም በ `created_at`። 03:00 EAT (ከሌሊቱ 9 ሰዓት = UTC ቀን) የሚጠቀመው **የ Firestore የሰራተኛ-offer ቆጣሪ ብቻ** ነው (`dailyCounters`፣ Task 6 part B)።
- **ውሳኔ: R1 ያለው (የአካባቢ እኩለ ሌሊት) ይቀጥላል — ኮድ አይቀየርም።** ምክንያት: 9 ሰዓት ቢሆን የመጨረሻው የሚታይ ቀን ከ6–9 ሰዓት ያሉት ክፍያዎች ይጠፋሉ ግን ቀኑ በዝርዝሩ ይታያል → ዝርዝሩና ጠቅላላው አይገጥሙም። የተሻለ አማራጭ አልተገኘም።
- የሰዓት ትክክለኛነት ፍተሻ ቀድሞ ያለውን የ capture ዘዴ (O104: `PaymentMatchRunner.cachedServerOffsetMs` ወይም `BankEventTime.phoneClockUsable`) ይጠቀማል። R1 የጨመረው ብቸኛ አዲስ ነገር «ከአገልጋዩ በ10 ደቂቃ ውስጥ» ገደብ ነው (`MAX_CLOCK_SKEW_MS`) — reviewer ይመልከተው።

### 15.3 «ይሄ ተሰርቷል መሰለኝ፣ ታስክ 8»

- ባለቤቱ: «ታስክ 8 አስቀድሞ የተሰራ ነው፣ ተጋርቷል ምናምን የሚሉ ጽሑፎች»።
- ትርጉም: በ R1 ሰንጠረዥ ላይ ያሉት **ሁኔታዎች** (ተጋርቷል / ያልተጋራ / ግምገማ…) ቀድሞ የተሰሩ ናቸው። **መሰረዙ** ከ R1 በፊት አልነበረም (`main` `c01c2e9` ተነቧል)። R1 ሁሉንም ሁኔታዎች ይሰርዛል (RDP-44) — ለውጥ የለም።

### 15.4 R2 ማስጠንቀቂያ — መቼ ይታያል

- ባለቤቱ: «ካላንደሩ ሲነካ የሚወጣ ነው»።
- R2 ዕቅድ ተቀይሯል: ማስጠንቀቂያው («የ{n} ቀን ክፍያዎች» + «አሳድግ»፣ D-R4) **ቀን መምረጫው ሲከፈት** ይታያል፤ ቋሚ ሳጥን አይደለም።
- **R2 ሲጀመር ባለቤቱን የሚጠየቁ:** (ሀ) በቀን መምረጫው ላይኛው ክፍል ይሁን ወይስ ከመከፈቱ በፊት ትንሽ መልዕክት? (ለ) Premium ሱቅ ላይ ጽሑፉ ይታይ (ያለ «አሳድግ») ወይስ ምንም? (ሐ) RDP §8.6 «ቋሚ ማስጠንቀቂያ» ይላል — ፖሊሲው ይዘመን? (መ) ዛሬ የተቆለፈ ቀን ሲነካ የሚወጣው SnackBar ይቆይ?
- ✅ **ዙር 5 (2026-11-24):** ባለቤቱ «ራስህ ገምግመህ ስራ» ስላለ አራቱን AI ወስኗል — (ሀ) ላይኛው ክፍል · (ለ) Premium ላይ ጽሑፉ ያለ «አሳድግ» · (ሐ) ፖሊሲው ይዘመን → `O144` · (መ) እንዳለ ይቆያል። ዝርዝር: §17.2።

### 15.5 የተሰራው (ሰነድ ብቻ)

| ፋይል | ለውጥ |
|---|---|
| `.kiro/PROGRESS.md` | 2 ረድፍ መጨረሻ ላይ (R1 + ይህ ዙር) |
| `.kiro/work/SIDE_TASKS.md` | `O138` → 🟠 Next መጨረሻ · `O137` → 🟡 Low መጨረሻ · `O139`/`O140` → 🟢 Minor መጨረሻ። ቀጣዩ ነፃ ID **`O141`** |
| ይህ ሰነድ | ራስጌ፣ §0፣ §1፣ §3፣ §4 (የባለቤቱ ማስታወሻዎች በንጹህ ጽሑፍ)፣ §10፣ §11፣ §14.8፣ §15 |

✅ ከማስተካከሉ በፊት PROGRESS / SIDE_TASKS ከ `main` ጋር byte-ለ-byte አንድ (git blob SHA)፤ `git diff --check`። **ኮድ አልተነካም።**

### 15.6 ➡️ ቀጣዩ (በቅደም ተከተል)

1. ባለቤቱ: `retention-7-14` ← `main` (fast-forward) + እነዚህ 3 ሰነዶች በ branch ላይ commit/push።
2. **R1 የውጭ review** (§14.7 ፋይሎች + ጥያቄዎች፤ ተጨማሪ: §15.2 የ10 ደቂቃ ገደብ)።
3. ግኝቶች → በ `retention-7-14` ላይ ይስተካከላሉ።
4. ባለቤቱ: Kotlin tests → `flutter analyze` → `flutter test` → የሙከራ APK → §14.6 ደረጃዎች።
5. R2 (§15.4 ጥያቄዎች መጀመሪያ) → R3 → R4 — እያንዳንዱ በባለቤቱ ፈቃድ።
6. **በኋላ (በዚህ branch አይደለም):** Firestore cleanup (`O86`)፣ የ10,000 ረድፍ እውነተኛ አያያዝ (RDP-45)፣ `main` ሲለቀቅ (release) R1 review + tests መጠናቀቃቸው ይረጋገጥ።

---

## 17. R2 — የተሰራው (2026-11-24 ዙር 5፣ Fable 5.2 / Langdock)

**የባለቤቱ ትዕዛዝ (2026-11-24):** «አሁን ይዋሃድ» · ጊዜው ያለፈ Premium ለ R1 እንዲሁ ይቆይ፣ በኋላ «በራሱ እንዲሰራ ይሁን» (→ `O143`) · «ይሄንንም ስራ» (R2) — ያገኘኸውን አብረህ፣ ራስህ ገምግመህ · ሰነዶቹን አዘምን · ያልተዘጋ ካለ ዝጋ · ቀጣዩን ስራ ንገረኝ።

### 17.1 በቀላል ቋንቋ

ባለቤቱ በየክፍያ መልዕክቶች ገጽ ላይ ካላንደሩን (ቀን መምረጫውን) ሲነካ፣ ከቀኖቹ ዝርዝር በላይ አሁን አንድ መስመር ይታያል፦ **«የ7 ቀን ክፍያዎች»** (ነፃ ሱቅ) ወይም **«የ14 ቀን ክፍያዎች»** (Premium)። ነፃ ሱቅ ላይ ከጎኑ ወርቃማ **«አሳድግ»** ቁልፍ አለ፤ ሲነካ ዝርዝሩ ይዘጋና የ Premium ገጹ ይከፈታል። ቁጥሩ ከ `Entitlements.retentionDays` ይመጣል — በኮዱ ውስጥ 7 ወይም 14 አልተጻፈም።

### 17.2 AI ራሱ የወሰናቸው (ባለቤቱ: «ራስህ ገምግመህ ስራ» — ሊቀይራቸው ይችላል)

| §15.4 ጥያቄ | ውሳኔ | ለምን |
|---|---|---|
| (ሀ) የት ይታይ? | በቀን መምረጫው **ላይኛው ክፍል** (ከ«ቀን ይምረጡ» በታች) | ባለቤቱ: «ካላንደሩ ሲነካ የሚወጣ ነው»፤ ተጨማሪ ንክኪ አይጠይቅም |
| (ለ) Premium ሱቅ | መስመሩ ይታያል፣ **«አሳድግ» የለም** | ስንት ቀን እንደሚቀመጥ ማወቁ ለሁሉም ይጠቅማል፤ የሚያድግበት ስለሌለ ቁልፍ የለም |
| (ሐ) RDP §8.6 «ቋሚ» | ፖሊሲው መዘመን አለበት → **`O144`** | ፖሊሲው በዚህ ስራ አልተነበበም፣ አልተነካም |
| (መ) የተቆለፈ ቀን መልዕክት | **እንዳለ ይቆያል** («የ14 ቀን ታሪክ ለማየት የፕሪሚየም ተጠቃሚ ይሁኑ») | ሌላ ነገር ያስረዳል (ለምን እንደተቆለፈ) |
| ፕላኑ ገና እየተጣራ ሲሆን | መስመሩ ይታያል፣ **«አሳድግ» የለም** | Premium ሱቅ ለአፍታ እንደ ነፃ ቢታይ የተሳሳተ ቁልፍ እንዳይወጣ |
| «አሳድግ» ምን ይከፍታል? | `PaymentPremiumPage` (የ Home ገጹ የሚከፍተው ያው ገጽ) | አዲስ ገጽ አልተሰራም። ⚠️ ገጹ ገና የማሳያ (mock) ነው — `O136` |

### 17.3 አሁን → በኋላ

| | በፊት | አሁን |
|---|---|---|
| ቀን መምረጫ — ነፃ ሱቅ | «ቀን ይምረጡ» + ቀኖች | «ቀን ይምረጡ» + **«የ7 ቀን ክፍያዎች» [አሳድግ]** + ቀኖች |
| ቀን መምረጫ — Premium | «ቀን ይምረጡ» + ቀኖች | «ቀን ይምረጡ» + **«የ14 ቀን ክፍያዎች»** + ቀኖች |
| «አሳድግ» ሲነካ | — | ዝርዝሩ ይዘጋል → የ Premium ገጽ → ተመለስ ሲባል የክፍያ መልዕክቶች ገጽ |
| English | "Pick a day" | + "7 days of payments" **[Upgrade]** |
| የተቆለፈ ቀን ሲነካ | መልዕክት | አልተቀየረም |

### 17.4 📁 የተነኩ ፋይሎች

| ፋይል | ለውጥ |
|---|---|
| `lib/owner_screens/widgets/messages/messages_day_picker.dart` | `historyRetentionNotice` · `historyUpgradeOffered` · `showHistoryDayPicker(onUpgrade:)` (አማራጭ፤ ካልተሰጠ ቁልፍ የለም) · የመስመሩ ረድፍ (key `messages_day_picker_retention_notice`፣ ቁልፍ `messages_day_picker_upgrade`) |
| `lib/owner_screens/notifications_log_page.dart` | `onUpgrade` ማስተላለፍ (የራሱ session ሲሆንና ፕላኑ ሲታወቅ ብቻ) · `_openPremiumFromDayPicker` |
| `test/task10_step2_history_days_test.dart` | አዲስ ቡድን: 2 tests + 4 widget tests (ነፃ: መስመር + ቁልፍ፣ ንክኪ ዝርዝሩን ይዘጋል እና አንድ ጊዜ ይጠራል · Premium: ቁልፍ የለም · action የለም: ቁልፍ የለም · English) |
| `lib/services/entitlements_service.dart` · `test/premium_scope_and_expiry_test.dart` | **R1 F3 (ዙር 4)** — branch ላይ ስላልገባ በዚሁ patch ዳግም ([R1_REVIEW §16.7](STEP4-TASK_RETENTION_R1_REVIEW.md)) |

የትርጉም ፋይል የለም (ጽሑፎቹ በኮዱ ውስጥ `isAmharic ? … : …` ናቸው) — §3 «የትርጉም ፋይሎች» ያለው ልክ አልነበረም።

### 17.5 🚫 ያልተቀየረ

Kotlin · SQLite · `firestore.rules` · የመሰረዣው ህግ (R1) · የቀኖቹ ዝርዝር እና መቆለፊያው · የተቆለፈ ቀን መልዕክት · `PaymentPremiumPage` · Home ገጽ · የሰራተኛ ገጾች። አዲስ library የለም።

### 17.6 ✅ / 📋

| | |
|---|---|
| ✅ የተረጋገጠ | መነሻ ፋይሎቹ ከ `retention-7-14` `e1496f4` ጋር አንድ ናቸው (git blob SHA) · `git apply --check` በንጹህ ቅጂ እና በ CRLF (Windows) ቅጂ ላይ · `git diff --check` · የቅንፍ ሚዛን (3ቱ Dart ፋይሎች) · R2 የሚጠቀማቸው ስሞች በኮዱ ውስጥ አሉ (በንባብ) |
| 📋 ያልተረጋገጠ | `flutter analyze` · `flutter test` (አዲሶቹ 6 + F3 2) — **AI አላሄዳቸውም** · የስልክ ሙከራ · በጠባብ ስልክ / ትልቅ ፊደል መስመሩ እንዴት እንደሚታይ (ጽሑፉ ወደ ሁለተኛ መስመር ይወርዳል፣ ቁልፉ አይጨመቅም — በንባብ ብቻ) |
| ግምገማ | የጸሐፊው የራሱ ንባብ ብቻ (ባለቤቱ: «ራስህ ገምግመህ») — UI ብቻ፣ ገንዘብ / ዳታ አይነካም |

### 17.7 🧪 የስልክ ሙከራ (ባለቤቱ፣ የባለቤት APK)

1. ነፃ ሱቅ → የክፍያ መልዕክቶች → ካላንደሩን ይንኩ → ከላይ **«የ7 ቀን ክፍያዎች»** እና ወርቃማ **«አሳድግ»** ይታያሉ።
2. «አሳድግ» ይንኩ → ዝርዝሩ ይዘጋል፣ የ Premium ገጽ ይከፈታል → ተመለስ → የክፍያ መልዕክቶች ገጽ።
3. የተቆለፈ ቀን ይንኩ → የቀድሞው መልዕክት ይወጣል (አልተቀየረም)።
4. Premium ሱቅ → ካላንደር → **«የ14 ቀን ክፍያዎች»**፣ «አሳድግ» **የለም**።
5. ትንሽ ስልክ ወይም ትልቅ ፊደል: መስመሩ አይቆረጥም፣ ቁልፉ ይነካል።
6. ቋንቋ English: "7 days of payments" + "Upgrade"።

### 17.8 🐛 በመንገድ የተገኘ / የተዘጋ / የተመዘገበ

| ID | ምን | ሁኔታ |
|---|---|---|
| — | ባለቤቱ የገፋው `e1496f4` የ R1 ማስተካከያውን **Kotlin ክፍል ብቻ** ይዟል፤ Dart ክፍሉ (F3) እና የዙር 3–4 ሰነዶች አልገቡም | ✅ በ `retention-r2.patch` ውስጥ ዳግም ተሰጥተዋል |
| `O142` 🟢 | የ `O133` / `O134` / `O95` ሰነዶች `o134-plan-hint` ላይ ቀርተው `main` አልደረሱም (ኮዱ ደርሷል) | ✅ በዚሁ patch መጥተዋል (ጽሑፉ ሳይቀየር)፤ `main` ሲደርስ ☑ |
| `O143` 🟠 | ጊዜው ያለፈ Premium በራሱ ወደ ነፃ ርዝመት እንዲወርድ (ባለቤቱ) | 📋 ተመዝግቧል — የራሱ ዕቅድ + review |
| `O144` 🟢 | RDP §8.6 «ቋሚ ማስጠንቀቂያ» ቃል ከባለቤቱ ውሳኔ ጋር ይስተካከል | 📋 ተመዝግቧል |
| `O141` 🟢 | `OfferStatusWatch.kt` 14 ቀን በቁጥር (ዙር 4) | 📋 ተመዝግቧል |

ቀጣዩ ነፃ ID: `O145`።

### 17.9 ➡️ ቀጣዩ ስራ

1. **ባለቤቱ:** `retention-r2.patch` → `flutter analyze` → 2ቱ Dart tests → Kotlin test → commit / push → `retention-7-14` → `main` (ባለቤቱ ብቻ) → የሙከራ ስልክ: §14.6 (R1) እና §17.7 (R2) → ውጤቱን ለ AI።
2. **R3 — Task 10 Step 3** (§4): በቀን + በገጽ ንባብ በ `created_at` — አዲስ `getOwnerIncomingRange` (cursor፣ ገጽ 15) በ Kotlin + Dart። ዳታ ንባብ ስለሆነ **መጀመሪያ ዕቅድ በአማርኛ**፣ ከዚያ የባለቤቱ ፈቃድ። ከ merge በኋላ ስራው በ `retention-7-14` ላይ ይቀጥላል (branch = `main`)።
3. **R4** — የሰራተኛ ታሪክ (`O87` a + c፣ `O137`–`O140`)።
4. ለብቻቸው: `O143` (ጊዜው ያለፈ Premium) · `O144` (ፖሊሲ ቃል) · `O141`።

## 18. R3 + R4 (2026-11-25)

**መነሻ:** GitHub `retention-7-14` — `c7e6cea91ff5431b11c75997f3ca3659dce37461` (R2)። ከዚህ መነሻ መኖሩ R1/R2 በስልክ ተፈትነዋል ማለት አይደለም። R3 እና R4 በአንድ `paybirr-retention-r3-r4-v2.diff`፤ GitHub ላይ ለውጥ የለም። §17.9 የቀድሞውን የሥራ ቅደም ተከተል ይመዘግባል፤ የአሁኑ ሁኔታ §18 ነው።

### 18.1 R3 — የባለቤት መልዕክቶች

- **D-R3:** ቀን፣ መቧደን፣ ቅደም ተከተልና ጠቅላላ ገቢ በስልኩ የመዝገብ ጊዜ (`created_at`)። ካርድና ዝርዝር የባንክ ሰዓት ያሳያሉ። በስልኩ እኩለ ሌሊት የሚጀምር፣ ቀጣዩን እኩለ ሌሊት የማያካትት ንባብ። [Task 10 §12](STEP5-TASK10.md#12-r3--selected-day-lookup-and-pagination-2026-11-25)
- `getOwnerIncomingRange` ለተረጋገጠው Firebase UID እና የስልኩ የባለቤት ሱቅ ብቻ። የተለመደ ገጽ = 15፤ አንድ ተጨማሪ ረድፍ ገጽ መኖሩን ብቻ ይጠቁማል። `created_at` እና `id` አብረው ቀጣዩን ቦታ ይጠቁማሉ። በጽሑፍ፣ በሁኔታ ወይም በባንክ ማጣሪያ በአንድ ጊዜ እስከ 4 ገጾች ይነበባሉ፤ ምንም ባይገኝም የሚቀር ገጽ ካለ «ተጨማሪ ፈልግ» አለ። የቀኑ ጠቅላላ እና ከቅርብ 200 ረድፎች የሚመጣው የግምገማ ቁጥር ፍለጋውን አይከተሉም።
- አዲስ Firestore ንባብ፣ SQLite schema migration፣ አዲስ ላይብረሪ የለም። ሌላ ሱቅ ወይም ሌላ ቀን ሲመረጥ ያረጀ ውጤት እና cursor አይጠቀሙም።

### 18.2 R4 — የሠራተኛ ታሪክ

- የተመዘገቡት በአገልጋዩ የተረጋገጡ የዚህ ሠራተኛ ክፍያዎች ብቻ ናቸው። የጥያቄው ID ድግግሞሽን ይከላከላል፤ መጠኑ በሳንቲም ወዲያውኑ ይጻፋል። የሚገኙት ስም፣ ማጣቀሻ እና የተሸፈነ ሂሳብ ቁጥር በኋላ በዚያው ረድፍ ይሞላሉ። ጥሬ SMS፣ የማረጋገጫ ሚስጥር እና ሙሉ ሂሳብ ቁጥር አይቀመጡም፤ የክፍያ ዝርዝር log ላይ አይወጣም።
- Android `noBackupFilesDir` + Keystore AES-GCM፣ `uid + የተረጋገጠ ሱቅ`። በPIN መቆለፍ/መውጣት ይደበቃል እንጂ አይጠፋም። ሌላ መለያ፣ ሌላ ሱቅ፣ መለያ ሲሰረዝ ወይም ግብዣው መነሳቱ ሲረጋገጥ የቀድሞው ታሪክ ይሰረዛል። ያው ሰው ያው ሱቅ ነው ብሎ ሲረጋገጥ ብቻ ይከፈታል፤ አፑ በአዲስ ሩጫ ከተከፈተ ኢንተርኔት የግብዣ ማረጋገጫ ሊያስፈልግ ይችላል። በሌላ ስልክ ላይ ከbackup ወይም ከድሮ የተረጋገጡ የሰርቨር መዝገቦች አይመለስም።
- ያልተዘጉ የጥያቄ መለያዎች በሌላ ከbackup ውጭ ባለ የተመሰጠረ መዝገብ (እስከ 10) ይቀመጣሉ። ያለ ካርድ ማገገም ይህን ምልክት ይፈልጋል፤ የድሮ `paybirr_known_requests_v1` prefs አይነበብም/አይገባም። የቆየው የመሰረዝ ጥያቄ መዝገብ በቦታው ቀርቷል፣ ብቻውን ታሪክ አይፈጥርም። ጽሑፉ መቀመጡ ካልተረጋገጠ ንቁ የመመለሻ ምልክት በውጤት ምክንያት አይሰረዝም። የጽሑፍ ችግር ቀድሞ የተቀመጠውን ታሪክ አይደብቅም።
- የቀን ወሰን ከታመነው የሠራተኛ ሰዓት እና ከተረጋገጠ ፕላን፤ ከፍተኛ የረድፍ ገደብ `retentionDays × dailyPaymentLimit`። ያልታወቀ ፕላን በስህተት ወደ Free አያሳንስም። እንደ ባለቤት የኢትዮጵያ ቀን ምርጫ፣ የተመረጠው ቀን የገቢ ርዕስና በሳንቲም የተቆጠረ ድምር፤ የእንግሊዝኛ ስያሜ **Expired**። Firestore rules፣ የመክፈያ ጽሑፎች እና ቆጣሪዎች አልተቀየሩም።

### 18.3 ማረጋገጫና በስልክ የሚቀረው

- **ተፈትሿል:** የተነኩት የመነሻ ፋይሎች ከGitHub መነሻ blob ጋር፣ `git diff --check`፣ `git apply --check` እና በንጹህ የመነሻ ፋይሎች ላይ መተግበር። ለብቻው በተሰራ የSQLite ናሙና የR3 መጠይቅ፣ 75+ ረድፎች፣ ተመሳሳይ ሰዓት፣ ከ60 ረድፎች በኋላ የሚገኝ ውጤት፣ እኩለ ሌሊትና የUID/ሱቅ ወሰን ተፈትሸዋል። የAndroid አፕ ፈተና አይደለም።
- **ተጽፏል፣ አልተካሄደም:** `test/retention_r3_owner_range_test.dart`፣ `test/retention_r4_employee_history_test.dart`። Flutter/Gradle build፣ `flutter analyze`፣ የአፑ ፈተናዎች ወይም የስልክ ሙከራ አልተካሄዱም። `O87(a,c)` እና `O137`–`O140` ክፍት ይቆያሉ።
- **የባለቤቱ ሙከራ:** (1) በአንድ ቀን ከ60 በላይ የሙከራ ክፍያ፣ የሚፈለገው ከ60ኛው በኋላ፤ ያንን ቀን ምረጥ፣ በአውሮፕላን ሁኔታ ፈልግና «ተጨማሪ ፈልግ» ተጫን። ድግግሞሽ/የሌላ ቀን ውጤት እንዳይኖር እና ጠቅላላውና የግምገማ ቁጥሩ በፍለጋ እንዳይቀየሩ አረጋግጥ። (2) በሠራተኛው በዚያው Android ላይ ክፍያ አረጋግጥ፣ አፑን ዘግተህ በተመሳሳይ መለያና ሱቅ ክፈት፤ አንድ ረድፍ፣ ልክ የሆነ ሳንቲም እና የዘገየ ደረሰኝ እዚያው መጨመሩን ፈትሽ። (3) ውጣ/በPIN ተመለስ፣ ከዚያ በሌላ መለያ፣ ከግብዣ መነሳት በኋላ እና በሌላ ስልክ የቀድሞው ታሪክ እንደማይታይ ፈትሽ። (4) Free/Premium ቀኖች፣ የተመረጠው ቀን ርዕስ፣ ጠባብ ስክሪን እና **Expired** ፈትሽ።

### 18.4 የቀድሞውን ዲፍ የሚተካ እርማት (R3 + R4)

- **R3፦** በተመሳሳይ መለያ፣ ሱቅና ቀን መረጃው ካልተቀየረ የተያዘው ዝርዝር፣ የቀኑ ድምርና የግምገማ ቁጥር እንደገና አይነበቡም። የ«ዛሬ» ድምር አንድ ንባብ ነው። ለውጥ፣ ቀን/ሰዓት መቀየር ወይም የፍተሻ ጊዜ ማለቅ ጊዜያዊውን ቅጂ ያረጃል፤ ረዥም የጀርባ ቆይታ ካለ አንድ የስልኩ ንባብ ይኖራል። ማስቀጠያና የቀን ድምር፦ [Task 10 §12.1](STEP5-TASK10.md#121-follow-up-review--reuse-unchanged-results)።
- **R4፦** ዋናው ገጽ፣ የቆዩ ጥያቄዎችና ታሪክ `AppSession` ያረጋገጠውን የግብዣ ውጤት ይጋራሉ። በአንድ ጊዜ ቢጠይቁ የጀመረውን ፍተሻ ይጠብቃሉ። ከመለያ መውጣትና አዲስ መግቢያ አዲስ የፈቃድ ፍተሻ ይፈልጋሉ። የተከለከለ ንባብ፣ የተቋረጠ ግንኙነት ወይም ያልተሟላ መልስ ታሪኩን ይደብቃል እንጂ አይሰርዝም፤ የተረጋገጠ ፈቃድ መነሳትና የመለያ/ሱቅ ለውጥን የማጽዳት ሕግ አልተቀየረም።
- **ወሰን፦** Firestore rules፣ የክፍያ አጽዳቂ ጽሑፎች፣ ቆጣሪዎች፣ የፕሪሚየም ገደቦችና የባንክ ሰዓት ማሳያ አልተቀየሩም። የፈተና ኮድ ተጽፏል፤ የአፕ ፈተና፣ በስልክ ግብዣ መነሳት/ኢንተርኔት መቋረጥና የፍጥነት መለካት ገና ናቸው።

### 18.5 የሠራተኛ ታሪክና የወረፋ ሳጥን ማሻሻያ (2026-11-25 — base `b42e238`)

- **የ`pending` ማጣሪያ ተነሳ፦** ከታሪክ ማጣሪያ ቺፖች (`employee_history_page.dart`) እና `filterEmployeeTransactions` (`transaction_model.dart`) «በመጠባበቅ / Pending» ተነስቷል።
- **100% Local-Only `expired` ታሪክ፦** የክፍያ ማረጋገጫ (offer) ደርሶት ነገር ግን በማረጋገጫ ጊዜው ሳይረጋገጥ ጊዜው ያለፈበት pending ካርድ ብቻ (`justExpired` + `_consumeUnverifiedArrivedOffer`፤ ክፍያ ያልደረሰው ጥያቄ በፍጹም አይገባም) በነባሩ የተመሰጠረ የስልክ ፋይል (`EmployeeHistoryFile.kt` — `uid + shop`, `noBackupFilesDir`) ውስጥ ለማሳያ ብቻ ይቀመጣል፤ 0 አዲስ የሰርቨር ግንኙነት፣ በሱቁ `Entitlements.retentionDays` በራሱ ይጠፋል፣ `success` ረድፎችን አይተካም/አይገፋም፣ የታሪክ ገቢና «N ክፍያዎች» ቆጠራ የተሳኩትን ብቻ ይቆጥራሉ።
- **የወረፋ መለየት በስልክ (Phone A vs Phone B)፦** Sign out ሳይቀየር፣ `_restorePendingRequestsOnce` በዚህ ስልክ የተፈጠሩትን (`_knownRequests`) ብቻ ይመልሳል። ራሱ ስልኩ sign out አድርጎ ቢመለስ እንደ ቀድሞው ይቀጥላል፤ ሌላ ስልክ በዚያው አካውንት ሲገባ ግን የቀድሞው ስልክ `pending queue` አይታይም፣ አይደባለቅም፣ offerም አይከፍትም።
- **የወረፋ ሳጥኖች UI፦** ሁሉም ሳጥኖች እኩል ቋሚ መጠን (`194 × 158`)፣ `50,000 ብር` በ1 መስመር + ባንክ badge + የ2 መስመር ማስታወሻ ቦታ እና ረጋ ያለ ዘመናዊ ገጽታ።
- **ያልተነካ፦** Matching፣ Sign out ፍሰትና ማስጠንቀቂያዎች፣ የቀን ገደብ ቆጣሪ (daily limit)፣ Owner APK፣ Firestore rules እና Kotlin ፋይሎች። `O142` `[x]` ተዘግቷል፤ `O87(a,c)` እና `O137`–`O140` ከባለቤቱ የስልክ ሙከራ በኋላ `[x]` ይሆናሉ።
