# ከMASTER_GUIDE ውጭ የተገኙ ስራዎች

> **ዓላማ፦** MASTER_GUIDE task እየተሰራ የተገኘ፣ ግን ከዚያ task **ውጭ** የሆነ ስራ መዝገብ።
> **የተፈጠረ፦** 2026-10-11 (በባለቤቱ አንድ-ጊዜ ፈቃድ) · ምንጭ፦ [`STEP2-OPEN_ISSUES.md`](STEP2-OPEN_ISSUES.md) (frozen) + የባለቤቱ ዝርዝር 2026-10-11
> ⚠️ ይህ **ስራ መከታተያ** ብቻ ነው። ህግ/ፖሊሲ ምንጭ **አይደለም**። ከታች ያለው አንዱም በዚህ ሰነድ አልተስተካከለም።

## 🕐 መቼ ይሰራል (WHEN-TO-DO)

| | ህግ |
|---|---|
| 🔴 | cross-account ውሂብ · ገንዘብ/ውሂብ መጥፋት · ደህንነት → **የአሁኑን task አቁም፤ አሁን በራሱ task ሁን** |
| 🟠 | MASTER_GUIDE task merge ከተደረገ በኋላ፣ ቀጣዩ ከመጀመሩ **በፊት** — ባለቤቱ **ከአንድ ያልበለጠ** ይመርጣል (ወይም "አሁን የለም") |
| QUICK | → [`QUICK_TASKS.md`](QUICK_TASKS.md)። 🛑 **ማንኛውም ቁጥር ሲደርስ — ወዲያው አትስራ።** (ከ2026-10-11፦ **ለ3–5 ብቻ አይደለም**) 1. ባለቤቱን አሳውቅ (ሙሉውን ዝርዝር አሳየው — 🚫 በአንድ መስመር አታጥረው) 2. ፈቃድ ጠብቅ 3. ከዚያ ብቻ ስራ። አንድ ጉዳይ = አንድ commit፤ ይፈተናል፤ merge |
| 🔎 | ከወሰን ውጭ ጉዳይ ካገኘህ፦ **አሁን አታስተካክለው፣ በጸጥታም አትመዝግበው።** 1. በመጀመሪያ ባለቤቱን ሙሉ በሙሉ አሳውቅ (ምን · የት · ለምን — 🚫 በአንድ መስመር አታጥረው) 2. ከዚያ መዝግብ (ቀጣዩ ነፃ ID) 3. **ምን እንደመዘገብክ አሳየው** (ID + ረድፉ) |
| Step | MASTER_GUIDE Step "አልቋል" የሚባለው የራሱ 🔴/🟠 ካለቁ **ወይም ባለቤቱ በግልጽ ካስተላለፋቸው** ብቻ |
| Branch | **ባንድ ጊዜ አንድ ያልተ-merge branch ብቻ** (ከ2026-10-11 ጀምሮ፤ ነባሮቹ → `O30`) |

## 📏 የ ID እና የረድፍ ህጎች

1. **ID በፍጹም አይቀየርም፣ አይሰረዝም፣ አይዋሃድም።** ሁለት ተመሳሳይ ጉዳይ ካሉ — ሁለቱም ይቀራሉ፣ በ `ማስታወሻ` ይገናኛሉ።
2. አዲስ ጉዳይ → **ቀጣዩ ነፃ ቁጥር** (`O31`፣ `S8`፣ `R7` …)። ነባር ቁጥር አይደገምም።
3. ☑ የሚሆነው **በባለቤቱ የስልክ ፈተና በኋላ ብቻ** ነው፣ **ከ commit hash ጋር**። ያለቀ ወደ **✅ የተጠናቀቁ** ይወርዳል — አይሰረዝም።
4. ⚠️ የዚህ ሰነድ `S1`/`S2` ከ [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md) `S1-1`…`S2-10` (= Stage 1/2) **ጋር አንድ አይደሉም**። global find-and-replace አታድርግ።
5. `O24` **ጥቅም ላይ አልዋለም** (withdrawn 2026-10-11, unverified)።

### ቅርጸት

```
- [ ] **ID** ደረጃ | ተራ: N | የተገኘው: <Step/Task> | ቀን: YYYY-MM-DD
      አንድ መስመር መግለጫ። ማስታወሻ: አጭር ማስታወሻ → ሊንክ
```

---

## 🔴 አስቸኳይ

- [ ] **O1** 🔴 | ተራ: 1 | የተገኘው: Step 2 / session ጽዳት | ቀን: 2026-10-07
      በ chat የተጋሩ GitHub tokens በሙሉ ይሻሩ። ማስታወሻ: ከ repo ውጭ የባለቤቱ እርምጃ — ወዲያው
- [ ] **R1** 🔴 | ተራ: 2 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      `businesses/{id}` read፦ `isOwnerQuery()` ማንኛውም የገባ user `limit ≤ 10` query ካደረገ የ**ሌሎች** business documents ማንበብ ያስችላል። ማስታወሻ: የተለየ rules task · Rule 18 isolation → [RDP §10](../RUNTIME_DATA_POLICY.md) `G7`
- [ ] **R2** 🔴 | ተራ: 3 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      Owner የራሱን business document ሲያዘምን `isPremium` ብቻ ተጠብቋል፤ `subscriptionTier`፣ `todayEventCount`፣ `lastSyncTimestamp` መቀየር ይችላል → የቀን ገደብ ማለፍ + premium (50) ማስመሰል። ማስታወሻ: የተለየ rules task · ህግ 13
- [ ] **O5** 🔴 | ተራ: 4 | የተገኘው: Step 2 / PROGRESS 2026-10-03 | ቀን: 2026-10-07
      የአማርኛ የባንክ SMS አይነበብም፤ የአማርኛ "ተልኳል" እንደ ገቢ ሊቆጠር ይችላል። ማስታወሻ: የአማርኛ ናሙና ያስፈልጋል (ህግ 5/6) → [RDP §10](../RUNTIME_DATA_POLICY.md) `G23`
- [ ] **S2** 🔴 | ተራ: 5 | የተገኘው: Step 2 / sync-hardening §6 | ቀን: 2026-10-07
      የስልክ ሙከራ ይቀራል፦ **offline→online worker** እና **1 ብር rejection**። ማስታወሻ: የ logout ክፍል በ2026-10-10 ተፈትኗል፤ ሁለቱ **አልተፈተኑም** → [SYNC_HARDENING §6](STEP2-TASK_SYNC_HARDENING.md)

## 🟠 ቀጣይ

- [ ] **O28** 🟠 | ተራ: 6 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N12) | ቀን: 2026-10-11
      የሰራተኛ logout (`clearSession`) — G1 ባለቤትን **ብቻ** ሸፍኗል። ማስታወሻ: **ከማንኛውም የሰራተኛ feature ፈተና ወይም release በፊት መሰራት አለበት።** `employee_more_dialogs.dart:92` `clearSession()` ይጠራል፤ የ G1 teardown ሽፋን አልተረጋገጠም
- [ ] **R4** 🟠 | ተራ: 7 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      `connections` ማንኛውም የገባ user ያነባል (`employeePhoneNumber` ይዟል)። ማስታወሻ: privacy → [RDP §10](../RUNTIME_DATA_POLICY.md) `G7`
- [ ] **R3** 🟠 | ተራ: 8 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      `todayEventCount` በማን እንደሚጨመር አልተረጋገጠም፤ ማንም ካልጨመረው የቀን ገደቡ በጭራሽ አይሰራም። ማስታወሻ: መጀመሪያ ማረጋገጥ → [RDP §10](../RUNTIME_DATA_POLICY.md) `G2`
- [ ] **R6** 🟠 | ተራ: 9 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      Rules Playground ሙከራ (owner allow / employee deny / cross-business deny)። ማስታወሻ: simulator error line 244 → [DEFERRED_TASKS](../DEFERRED_TASKS.md) #2
- [ ] **O3** 🟠 | ተራ: 10 | የተገኘው: Step 2 / Task 6 ወሰን | ቀን: 2026-10-07
      አሁን **ሁሉም** ክፍያ ይሰቀላል (`senderName` ጨምሮ)፤ `FirestoreSyncWorker` ውሳኔ **D27 ይጥሳል**። ማስታወሻ: ውሳኔው አለ (D27፣ 2026-10-01)፤ ጥገናው የተለየ በባለቤቱ የጸደቀ Task 6 → [MASTER_GUIDE §5.5.3](../MASTER_GUIDE.md)
- [ ] **O17** 🟠 | ተራ: 11 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N1) | ቀን: 2026-10-11
      Sender filter ወደ **127 ብቻ** ይጥበብ፤ የ Telebirr promo/PIN መልዕክት ይዘለል። ማስታወሻ: አሁን `TRUSTED_SENDERS` **8 ላኪ** ይቀበላል (`PaybirrNotificationListenerService.kt:41`)፤ **የ127 እውነተኛ ናሙና መጀመሪያ ያስፈልጋል** · `O4` · [RDP §10](../RUNTIME_DATA_POLICY.md) `G25`
- [ ] **O11** 🟠 | ተራ: 12 | የተገኘው: Step 2 / DEFERRED_TASKS #1 | ቀን: 2026-10-07
      Gradle heap + APK build። ማስታወሻ: የባለቤቱ build → [DEFERRED_TASKS](../DEFERRED_TASKS.md) #1
- [ ] **O4** 🟠 | ተራ: 13 | የተገኘው: Step 2 / SMS-filter | ቀን: 2026-10-07
      ያልተሞከሩ፦ default SMS app መቀየር፣ ስልክ restart፣ የTelebirr *መተግበሪያ* notification። ማስታወሻ: `O17` ጋር አንድ ላይ ይፈተን
- [ ] **O7** 🟠 | ተራ: 14 | የተገኘው: Step 2 / PROGRESS D16 | ቀን: 2026-10-07
      `clearSession()` callers `stop()` መጥራታቸው analyze/device test ይቀራል። ማስታወሻ: ኮድ ተጽፏል 2026-10-09 (choke point፣ try/catch) → [LOGOUT_LISTENER_STOP](STEP2-TASK_LOGOUT_LISTENER_STOP.md) · [RDP §10](../RUNTIME_DATA_POLICY.md) `G18`
- [ ] **O13** 🟠 | ተራ: 15 | የተገኘው: Step 2 / G1 ግምገማ | ቀን: 2026-10-09
      H1 — `[MANDATORY]` validation `businessId=""` መጻፉ በሎግ ታይቷል (`lib/services/global_error_handler.dart`፤ `primaryBusinessId` vs `businessId`)። ማስታወሻ: proposed diff አለ፣ መተግበሩና መፈተሹ አልተረጋገጠም። በራሱ ግምገማና ፈቃድ
- [ ] **O14** 🟠 | ተራ: 16 | የተገኘው: Step 2 / የባለቤቱ ሪፖርት | ቀን: 2026-10-09
      PIN reset፦ terminal `PIN saved securely` ይላል፣ UI ግን አይቀበልም፤ login/አዲስ PIN ላይ ረጅም spinner። ማስታወሻ: root cause ገና አልተረጋገጠም። የተለየ PIN/UX task
- [ ] **O27** 🟠 | ተራ: 17 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N11) | ቀን: 2026-10-11
      `FirestoreSyncManager.kt:239` → `"userUid" to resolvedBusinessId` — `userUid` የሚባል field ውስጥ **businessId** ይገባል። ማስታወሻ: በ repo **አንድ** ቦታ ብቻ፤ የ Firestore field ስለሆነ ከ rules/schema ጋር ይረጋገጥ (sync path)
- [ ] **O23** 🟠 | ተራ: 18 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N7) | ቀን: 2026-10-11
      owner scope የሌላቸው ሌሎች `NativePaymentDatabase` functions። ማስታወሻ: ምሳሌ፦ `getFailedEvents()` (`:768`) scope የለውም፤ `getFailedEventsForOwner(businessId, authUid, limit)` (`:529`) አለው · `O25` · [RDP §10](../RUNTIME_DATA_POLICY.md) `G8`
- [ ] **O26** 🟠 | ተራ: 19 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N10) | ቀን: 2026-10-11
      `notification_listener_service.dart` ውስጥ ያለው Dart foreground legacy save path (owner-only፤ scope ባዶ ሲሆን ይቆማል)። **ቦታ ይረጋገጥ** — ዝርዝሩ አልተረጋገጠም
- [ ] **O22** 🟠 | ተራ: 20 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N6) | ቀን: 2026-10-11
      LoginPage trusted-device OTP skip / ከ sign-out በኋላ ሊኖር የሚችል redirect loop። **ቦታ ይረጋገጥ** — በፈተና አልታየም
- [ ] **O20** 🟠 | ተራ: 21 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N4) | ቀን: 2026-10-11
      አዲስ build በኋላ ያለ ነባር ቁጥር **የመጀመሪያው** login ወደ profile setup ሄደ፤ ሁለተኛው ትክክል ነበር። **ቦታ ይረጋገጥ** — retest ያስፈልጋል

## 🟡 ዝቅተኛ

- [ ] **O8** 🟡 | ተራ: 22 | የተገኘው: Step 2 / PROGRESS B1 | ቀን: 2026-10-07
      Notification insert main thread ላይ ነው። ማስታወሻ: ፍጥነት — ህግ 9 / C2
- [ ] **S3** 🟡 | ተራ: 23 | የተገኘው: Step 2 / sync-recovery | ቀን: 2026-10-07
      `failed` የሆኑ ክፍያዎችን እንደገና የመላኪያ መንገድ የለም (ለምሳሌ በቀን ገደብ የተከለከሉ)። ማስታወሻ: የባለቤቱ ውሳኔ፤ **አይሰረዙም** (ህግ 6)
- [ ] **O15** 🟡 | ተራ: 24 | የተገኘው: Step 2 / የውጭ audit | ቀን: 2026-10-09
      የሌላ AI 29-ችግር audit — ሙሉ ዝርዝሩ ከ `fcb6399` ጋር አልተረጋገጠም። ማስታወሻ: 29ቱ **በተናጠል** መመዝገብና መረጋገጥ ይቀራል። የታወቀ mapping ብቻ፦ 1→`O13` · 16→`O12` · 7→`G9` (ተስተካክሏል) · 15→RDP-50። 🚫 `E1–E29` አትፍጠር
- [ ] **O18** 🟡 | ተራ: 25 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N2) | ቀን: 2026-10-11
      ክፍያ ያልሆኑ መልዕክቶች ይቀመጣሉ፦ የተሳሳተ-PIN መልዕክት በ SQLite `dead_letter` (`AMOUNT_MISSING`) ተቀምጧል፤ አይታይም፣ አይሰቀልም። ማስታወሻ: `NativePaymentDatabase.kt:246,311` · `FirestoreSyncManager.kt:128`። **የባለቤቱ ውሳኔ፦ ይቀመጥ ወይስ ይጣል?** በ`O17` በአብዛኛው ይፈታል
- [ ] **O19** 🟡 | ተራ: 26 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N3) | ቀን: 2026-10-11
      በጋራ ስልክ ላይ የሌሎች account local ክፍያዎች **ያለ ጊዜ ገደብ** ተደብቀው ይቀራሉ። ማስታወሻ: **የባለቤቱ ውሳኔ ያስፈልጋል**። የቀድሞ handoff "ቢያንስ 7 ቀን" ብሏል። retention ህጉ → [RDP §7](../RUNTIME_DATA_POLICY.md) (D26)

## 🟢 አነስተኛ

- [ ] **O6** 🟢 | ተራ: 27 | የተገኘው: Step 2 / Task 9 | ቀን: 2026-10-07
      Remote Config `regex_telebirr_received` የለም። ማስታወሻ: አፑ የራሱን regex ይጠቀማል። Task 9 → [RDP §10](../RUNTIME_DATA_POLICY.md) `G20`
- [ ] **R5** 🟢 | ተራ: 28 | የተገኘው: Step 2 / `firestore.rules` ንባብ | ቀን: 2026-10-07
      `paymentEvents` comment "Owner and employees" ይላል፤ rule ግን owner ብቻ። ማስታወሻ: ሰነድ/comment ብቻ፤ ግን ፋይሉ security ነው → QUICK አይደለም
- [ ] **O25** 🟢 | ተራ: 29 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N9) | ቀን: 2026-10-11
      ጥቅም ላይ ያልዋለ legacy `getFailedEvents()` (`NativePaymentDatabase.kt:768`)። ማስታወሻ: `MainActivity.kt:137` **scoped**-ኛውን ይጠቀማል። **መሰረዝ ህግ 4 ፈቃድ ይፈልጋል** · `O23`
- [ ] **O21** 🟢 | ተራ: 30 | የተገኘው: Step 2 / የባለቤቱ ዝርዝር (N5) | ቀን: 2026-10-11
      ሰራተኞች የሚዘረዘሩት ክፍያ ሲኖር ብቻ ነው። **ቦታ ይረጋገጥ** — የሰራተኛ ስራ ሲጀመር ይፈተሽ
- [ ] **O29** 🟢 | ተራ: 31 | የተገኘው: Step 2 / G1 ሰነድ follow-up | ቀን: 2026-10-11
      G1 ሰነድ follow-up፦ RDP-25a (Lock ≠ Logout) · RDP-28 ማስተካከያ (full sign-out → OTP ግዴታ) · RDP-30/`G8` ማካተት · replay ህግ (`postTime` ከ binding በፊት → drop + log) · §4.1 ማስታወሻ · `work/STEP2-TASK_G1_CAPTURE_SCOPE.md`። ማስታወሻ: **መመዝገብ ብቻ** — በዚህ task አልተሰራም። `RUNTIME_DATA_POLICY.md` አልተነካም
- [ ] **O30** 🟢 | ተራ: 32 | የተገኘው: Step 2 / branch ቆጠራ | ቀን: 2026-10-11
      ነባር local branches፦ `backup-d16` · `g1-test` · `diag/step2-swipe-away-routing` · `feature/owner-local-totals` · `fix/step2-sms-source-filter` · `fix/step2-swipe-away-diagnostics` · `fix/step2-sync-hardening` (+ `cline/732e7`፣ `laser-air` በሌላ worktree)። ማስታወሻ: **የባለቤቱ ውሳኔ። አይሰረዙም።** "አንድ branch" ህግ ከ2026-10-11 ጀምሮ ይሰራል
- [ ] **O31** 🟢 | ተራ: 34 | የተገኘው: Step 2 / ሰነድ ስራ (ጊት ማጽዳት) | ቀን: 2026-10-11
      `paybirr-safe-diagnostics.txt` (159,853 byte · 3,480 መስመር) በ repo root ላይ **አልተጠቀለለም** (untracked)፤ `.gitignore` ደግሞ **አይይዘውም** (`git check-ignore` = exit 1)። ይዘቱ `PaybirrCaptureDiag` log ነው። ማስታወሻ: **ከወሰን ውጭ** (`O30` የ branch ጉዳይ አይደለም)። ⚠️ ጥሬ SMS/identity መሆኑ **አልተረጋገጠም** — መጀመሪያ ማረጋገጥ፤ በ `.gitignore` ከመጨመሩ በፊት የባለቤቱ ፈቃድ፤ **መሰረዝ ህግ 4 ፈቃድ ይፈልጋል** → [PRIVACY](STEP2-TASK_SWIPE_AWAY_ROUTING_DIAGNOSTICS.md)

## ⏸️ የሚጠብቅ

- [ ] **O10** ⏸️ | ተራ: 33 | የተገኘው: Step 2 / merge to main | ቀን: 2026-10-07
      `MASTER_GUIDE.md` §5 የ Step 2 checkbox ገና አልተነካም። ማስታወሻ: merge ተደርጓል 2026-10-08 (`8449b7e`)። 🚫 **`S2` ሳያልፍ checkbox አይነካም** → [MERGE_TO_MAIN](STEP2-TASK_MERGE_TO_MAIN.md)

---

## ✅ የተጠናቀቁ

> ረድፍ አይሰረዝም። ☑ የሆነው **በባለቤቱ የስልክ ፈተና** ነው፣ ከ commit hash ጋር።

- [x] **S1** 🔴 | ተራ: — | የተገኘው: Step 2 / sync-hardening | ቀን: 2026-10-07 → **አለቀ 2026-10-10** · `7a2f01a`
      Kotlin compile / Gradle / build። ✅ ባለቤቱ `7a2f01a` ን build አድርጎ በስልክ አሂዷል (2026-10-10)
- [x] **O2** 🟠 | ተራ: — | የተገኘው: Step 2 / ledger signal | ቀን: 2026-10-07 → **አለቀ 2026-10-10** · `7a2f01a`
      `packageName` shadowing — refresh broadcast ለSMS app ይላክ ነበር። ✅ የስልክ log (2026-10-10)፦ `UI_LEDGER_SIGNAL_SENT` **እና** `UI_LEDGER_SIGNAL_FORWARDED` ሁለቱም (`callback=210`) → [LEDGER_SIGNAL_PACKAGE_FIX](STEP2-TASK_LEDGER_SIGNAL_PACKAGE_FIX.md)
- [x] **O12** 🔴 | ተራ: — | የተገኘው: Step 2 / G1 ግምገማ | ቀን: 2026-10-09 → **አለቀ 2026-10-10** · `7a2f01a`
      G1 — stale cross-account native scope። ✅ ባለቤቱ በስልክ ፈትኗል (2026-10-10)፦ lock capture ይቀጥላል · full sign-out capture ያቆማል · ከ sign-out በኋላ OTP ግዴታ · በአንድ ስልክ SIM1/SIM2 መቀያየር **cross-account ክፍያ አላሳየም**። ማስታወሻ: የ RDP ሰነድ ማስተካከያ → `O29`
- [x] **O16** 🟠 | ተራ: — | የተገኘው: Step 2 / G1 ግምገማ | ቀን: 2026-10-09 → **አለቀ 2026-10-10** · `7a2f01a`
      Drawer እና More logout — "አፑን ቆልፍ" ከ "ሙሉ Sign out" ተለይተዋል። ✅ ከ `O12` ጋር አንድ ላይ በስልክ ተፈትኗል (2026-10-10)

---

## 🔗 ሌሎች መዝገቦች — ሊንክ ብቻ

> 🚫 **የእነዚህ ይዘት እዚህ አይገለበጥም።** ይጋጫሉ። ሊንክ ብቻ።

| መዝገብ | የሚይዘው |
|---|---|
| [`RUNTIME_DATA_POLICY.md`](../RUNTIME_DATA_POLICY.md) §10 · §11 | `G1`–`G27` current gaps · `Q-D1`–`Q-D11` ክፍት ፈቃዶች — **POLICY vs GAP** ስልጣን |
| [`DEFERRED_TASKS.md`](../DEFERRED_TASKS.md) | #1 Gradle/APK · #2 Rules Playground · #3 crash-loop worker verification |
| [`AUDIT_FINDINGS.md`](../AUDIT_FINDINGS.md) | `S1-1`…`S2-10` (Stage 1/2) — **የተለየ ID ስርዓት** |
| [`STEP2-OPEN_ISSUES.md`](STEP2-OPEN_ISSUES.md) | 🧊 frozen 2026-10-11። `S4` `S5` `S6` `S7` `O9` (መረጃ — ስራ አይጠይቁም) + `## G1 owner decision` እዚያ ይቀራሉ |
| [`PROGRESS.md`](../PROGRESS.md) | "የት ደረስን" **ብቸኛው** ስልጣን — የመጨረሻው ረድፍ |
| [`MASTER_GUIDE.md`](../MASTER_GUIDE.md) §5.0 | ውሳኔዎች (`D1`–`D27`) — **ይህ ሰነድ ውሳኔ አያስተላልፍም** |
