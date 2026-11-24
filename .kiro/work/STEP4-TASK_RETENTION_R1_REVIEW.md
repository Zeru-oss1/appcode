# STEP 4 / TASK RETENTION — R1 የውጭ review ጥያቄ (§16)

> ይህ ፋይል የ [`STEP4-TASK_RETENTION.md`](STEP4-TASK_RETENTION.md) **§16** ነው። ለብቻው የተቀመጠው ዋናው ሰነድ ትልቅ ስለሆነ (\~42 KB) እና የ GitHub መጻፊያ መሳሪያው ፋይልን ሙሉ በሙሉ ስለሚተካ ነው — ዋናው ሰነድ እንዳይበላሽ። ዕቅዱ፣ የባለቤቱ ውሳኔዎች እና የ R1 መግለጫ እዚያ ናቸው (§4፣ §5፣ §14፣ §15)።


|                     |                                                                                                     |
| ------------------- | --------------------------------------------------------------------------------------------------- |
| **ቀን**              | 2026-11-24 (ዙር 3)                                                                                   |
| **ሁኔታ**             | ✅ የ review ጥያቄ ተዘጋጅቷል · 📋 review **ገና አልተደረገም** · ኮድ **አልተነካም**                                    |
| **የሰራው**            | Claude (Langdock)                                                                                   |
| **Branch / commit** | `retention-7-14` — R1 ኮድ = commit `adf95e5` (በ `e7cbbce` ላይ ያለው፤ ከ `main` `9a46d37` ጋር አንድ አይነት ኮድ) |
| **Reviewer**        | አንድ የውጭ ዙር — ዳታ የሚሰርዝ ኮድ ስለሆነ ግዴታ ነው (AGENTS: ገንዘብ/ደህንነት ደንብ)                                       |


---

## 16.1 ለባለቤቱ — ምን ማድረግ

1. ከሌላ AI (reviewer) ጋር **አዲስ ውይይት** ይክፈቱ።
2. ከታች ያለውን **§16.3** ሙሉውን ይቅዱና ይለጥፉ።
3. በ **§16.2** ያሉትን ፋይሎች በቅደም ተከተል ያያይዙ (ቡድን «ሀ» ግዴታ፣ ቡድን «ለ» ደጋፊ)።
4. መልሱን ወደዚህ ስራ (ወደ ሚሰራው AI) ይዘው ይምጡ። **ከባለቤቱ ፈቃድ በፊት ምንም ኮድ አይቀየርም።** ማስተካከያ የሚገባው በ `retention-7-14` ላይ ብቻ ነው።
5. ⚠️ እስከዚያ ድረስ ከ `main` ወይም ከዚህ branch የተሰራ APK **እውነተኛ ክፍያ ባለበት ስልክ ላይ አይጫን**።

## 16.2 📋 የሚቀዱ ፋይሎች (በቅደም ተከተል)

**ሀ — ግዴታ (R1 የነካቸው)**


| #   | ፋይል                                                                        | የሚታየው                                                                                                                                                                                                          |
| --- | -------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `android/app/src/main/kotlin/com/example/paybirr/RetentionWorker.kt`       | ሙሉው (አዲስ ፋይል): `RetentionPolicy` · `RetentionStore` · `RetentionRunner` · `RetentionWorker`                                                                                                                    |
| 2   | `android/app/src/main/kotlin/com/example/paybirr/NativePaymentDatabase.kt` | `storeCapturedPayment` (\~L465፣ አዲሱ `else if` \~L527) · `removedByRetention` (\~L584) · `deleteExpiredBatch` (\~L1587) · `countPaymentRows` · `vacuum` (\~L1645) · `onConfigure` (\~L180፣ WAL + busy\_timeout) |
| 3   | `android/app/src/main/kotlin/com/example/paybirr/MainActivity.kt`          | `setRetentionDays` (\~L289) · `onResume` (\~L525) · `resolveOwnerScope` (\~L579)                                                                                                                               |
| 4   | `lib/services/entitlements_service.dart`                                   | `_sendRetentionDays` (\~L205) · `_publishMap` (\~L329) · listener (\~L415–431)                                                                                                                                 |
| 5   | `android/app/src/test/kotlin/com/example/paybirr/RetentionCutoffTest.kt`   | ሙሉው (9 tests — አልሄዱም)                                                                                                                                                                                          |
| 6   | `.kiro/work/STEP4-TASK_RETENTION.md`                                       | §4 R1 · §5 · §14 · §15                                                                                                                                                                                         |


**ለ — ደጋፊ (R1 አልነካቸውም፣ ግን ይጠቀማቸዋል)**


| #   | ፋይል                                                                             | የሚታየው                                                                                                           |
| --- | ------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| 7   | `android/.../PaymentMatchRunner.kt`                                             | `withRunLock` (L102) · `CLOCK_CACHE_MS` (L65) · `cachedServerOffsetMs` (L547) · `serverOffsetMs` (L552) · `run` |
| 8   | `android/.../BankEventTime.kt`                                                  | `MIN_PLAUSIBLE_PHONE_MS` (L70) · `phoneClockUsable` (L73)                                                       |
| 9   | `lib/models/entitlements.dart`                                                  | `retentionDays` · `fromBusinessMap` (L93)                                                                       |
| 10  | `android/.../EncryptedPrefsManager.kt`                                          | `getScopedBusinessId`                                                                                           |
| 11  | `android/.../PaybirrNotificationListenerService.kt`                             | `StoreOutcome.LOCKED` እንዴት እንደሚያዝ (ትልቅ ፋይል — reviewer ከጠየቀ)                                                     |
| 12  | `android/.../OfferStatusWatch.kt`፣ `OfferPublisher.kt`፣ `PaymentMatchWorker.kt` | የአካባቢው ረድፍ ሲጠፋ ምን እንደሚሆን (reviewer ከጠየቀ)                                                                        |


---

## 16.3 Review request — copy from here to the end of §16.3

**You are the external reviewer of one change ("Retention R1") in the PayBirr app.** This is a read-only review: do not rewrite the code, report findings.

**The app in one paragraph.** PayBirr is Flutter + Firebase with a native Android/Kotlin part. The shop owner's phone reads bank SMS notifications, stores every payment in a local SQLite table (`payment_events`, DB v12) and offers it to employees for confirmation. Before R1 nothing was ever deleted from the phone.

**What R1 does.** Payment rows older than the plan's history length are really deleted from the owner's phone. The length comes from Dart (`Entitlements.retentionDays`, Free / Premium); the plan numbers must never be written in Kotlin. The work is background only: one-time unique WorkManager work `paybirr_retention`, enqueued on app resume and when Dart hands over the length, starts 30 s later, 200 rows × at most 10 batches per run, a full run at most every 6 h, inside the matcher's lock (`PaymentMatchRunner.withRunLock`). A deleted payment must never be stored again when the same SMS is seen again (dedup markers are kept + a device-wide "high-water" cut-off). VACUUM once after ≥ 1,000 deleted rows. Every doubt (length not confirmed, phone clock not trusted, no sign-in, guard not saved, any error) must end the run without deleting.

**Owner decisions — fixed, do not reopen:**

- D-R1: history length unknown / not confirmed by the server → delete nothing.
- D-R2: rows of another account on the same phone → deleted at the longest plan length.
- Cut-off = device-local midnight; today + (days − 1) full days are kept (same day start as the totals and the day list). Rows are judged by `created_at` (phone clock at capture).
- RDP-44: every state is deleted (shared, not shared, dead\_letter …).
- D-R6: the first run deletes the old test payments.
- Nothing is deleted on the server.

**Must not change:** DB schema / version, `firestore.rules`, Firestore data, `getOwnerTotals`, matching, SMS capture (except the one `else if` in `storeCapturedPayment`), `EncryptedPrefsManager.kt`. No refactor, no new library, no periodic work, nothing heavy on the UI thread. Logs carry counts and fixed words only (no id, name, amount, reference).

**Important state.** The code was written by an AI and has NEVER been compiled, run or tested on a phone; `RetentionCutoffTest` (9 tests) has not been run. Please also list anything that would not compile. Deleting is irreversible, so a wrong delete is worse than a late delete.

**Files.** Group A (changed by R1): `RetentionWorker.kt`, `NativePaymentDatabase.kt`, `MainActivity.kt`, `lib/services/entitlements_service.dart`, `RetentionCutoffTest.kt`, `STEP4-TASK_RETENTION.md` (§4 R1, §5, §14, §15). Group B (used, not changed): `PaymentMatchRunner.kt`, `BankEventTime.kt`, `lib/models/entitlements.dart`, `EncryptedPrefsManager.kt`; on request `PaybirrNotificationListenerService.kt`, `OfferStatusWatch.kt`, `OfferPublisher.kt`, `PaymentMatchWorker.kt`.

**Questions**

- **Q1 — resurrection.** Is there any path left by which a payment deleted by age is stored again as a new payment? Look at `storeCapturedPayment` / `removedByRetention` / `RetentionPolicy.expiredAtCapture`. In particular: (a) the guard runs only when a dedup marker already existed — rows without a reference have no marker; (b) a row recovered late has `created_at` = notification postTime but a marker written at recovery time: if the same SMS is re-posted with a NEW postTime after the row was deleted, neither the marker time nor the SMS time is older than the high-water cut-off — is it then stored with `created_at` = now and shown as today's payment?
- **Q2 — deleting too early.** Is there any path by which a row that is still inside the kept days is deleted (clock, timezone change, DST, day count, `business_id IS NULL` rows in the "other accounts" pass, numeric values bound as strings in `deleteExpiredBatch`)?
- **Q3 — clock trust (most important).** `RetentionRunner.phoneClockTrusted` (RetentionWorker.kt \~L289) uses `PaymentMatchRunner.cachedServerOffsetMs` — an in-memory sample, at most 30 min old, taken only while a payment is being matched. On a normal app open, or in a fresh WorkManager process, there is no sample, so the only check left is `BankEventTime.phoneClockUsable` = "automatic time is on AND the clock is ≥ 2026-01-01". Can a phone with automatic time on but a clock that is wrong in the future delete everything? Should the cleanup take its own server reading (`PaymentMatchRunner.serverOffsetMs`: one ID-token refresh, no Firestore read) and delete only when a real reading exists and agrees — no reading → skip? Is the 10-minute limit (`MAX_CLOCK_SKEW_MS`) sensible?
- **Q4 — rows captured while the phone clock was wrong.** Such a row has a wrong `created_at` and can be deleted early. Is an extra guard worth it (for example: never delete a row whose bank-printed time, where the bank prints one, is inside the kept days)?
- **Q5 — day count after a fail-closed fallback.** Dart sends `_current.retentionDays` after EVERY server snapshot with data (entitlements\_service.dart \~L424–431), including when the plan fell back to Free because the `premiumExpiresAt` key was missing, a field was malformed, parsing threw, or the expiry was judged with the phone clock (`_now()`). A Premium shop could then be handed the Free length as "server-confirmed" and lose the extra days at the next run. Does this break D-R1? What is the smallest safe rule (for example: send only when the snapshot is unambiguous, otherwise keep the last confirmed value)?
- **Q6 — race with matching / publishing.** The cleanup runs inside `withRunLock`. Is every other writer of `payment_events` covered or harmless (capture insert, `OfferStatusWatch`, `OfferPublisher`, recovery scan)? Is the `processing`-lease exception in `deleteExpiredBatch` correct?
- **Q7 — lock time and VACUUM.** Up to 2,000 deletes + `COUNT(*)` + VACUUM run while the matcher's lock is held, on a second `NativePaymentDatabase` instance. Other connections wait at most `busy_timeout` = 5 s. Can a bank SMS capture be lost (is `StoreOutcome.LOCKED` always retried)? Should VACUUM run outside the lock or be left out?
- **Q8 — a local row that vanishes while its server offer is open.** Only possible with a wrong `created_at`. Does anything crash, loop or keep retrying when the local row is gone (`OfferStatusWatch`, `OfferPublisher`, the Dart ledger after `LedgerSignal.send`)?
- **Q9 — UI thread.** The `setRetentionDays` handler (MainActivity.kt \~L289) runs on the main thread: an encrypted-prefs read (`resolveOwnerScope`), SHA-256 and a synchronous `SharedPreferences.commit()` on every server snapshot. Acceptable, or skip when the value did not change / move off the main thread?
- **Q10 — scope.** Can an employee's phone, a signed-out phone or a foreign `businessId` ever cause a delete or change the stored day count?
- **Q11 — worker behaviour.** `ExistingWorkPolicy.KEEP`, 30 s delay, every outcome `success()`, `isDue` with a clock that went back, an unfinished run continuing at the next app open: any loop, starvation or never-running case?
- **Q12 — tests.** Do the 9 tests in `RetentionCutoffTest` really prove the rules (midnight, month / year / Pagume boundaries, timezone, DST, unusable input, 6 h interval, trusted clock, resurrection guard)? What is missing?

**Answer format**

1. Findings, most serious first. For each: `[BLOCKER | SHOULD-FIX | NOTE]` · `file:line` · a concrete scenario of what goes wrong · the smallest fix that respects "Must not change".
2. Q1–Q12 answered one by one (yes / no + reason).
3. A "would not compile" list (or "none seen").
4. Verdict: is it safe to install this build on a phone that holds real payments? (yes / only after fixes …)

*(end of §16.3)*

---

## 16.4 የራሴ ቅድመ-ግኝቶች (በማንበብ ብቻ — አልተኮምፓይለም፣ አልተሞከረም፣ ኮድ አልተነካም)

እነዚህ በ §16.3 ጥያቄዎች ውስጥ ገብተዋል። **ማስተካከያ የሚወሰነው reviewer ከመለሰ እና ባለቤቱ ከፈቀደ በኋላ ነው።** የ R1 ራሱ ግኝቶች ስለሆኑ በ `SIDE_TASKS.md` አልተመዘገቡም (ቀጣዩ ነፃ ID አሁንም `O141`)።


| #      | ከባድነት (ግምት) | ግኝት                                                                                                                                                                                                                                                                                                                       | ጥያቄ |
| ------ | ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --- |
| **F1** | 🟠          | **የሰዓት እምነት ሰነዱ ከሚለው ደካማ ነው።** «ከአገልጋይ በ10 ደቂቃ ውስጥ» የሚሰራው የአገልጋይ ሰዓት ናሙና በማስታወሻ (RAM) ሲኖር ብቻ ነው (≤30 ደቂቃ፣ ክፍያ ሲዛመድ ብቻ ይወሰዳል)። በተለመደ መክፈቻ ናሙና የለም → የሚቀረው ፍተሻ «automatic time በርቷል + ሰዓቱ ≥ 2026» ብቻ። automatic time በርቶ ሰዓቱ ወደ ፊት የተሳሳተ ስልክ ሁሉንም ሊሰርዝ ይችላል (ብርቅ፣ ግን የማይመለስ)። ሀሳብ: መሰረዣው ራሱ የአገልጋይ ሰዓት ያንብብ፤ ንባብ ከሌለ አይሰርዝ። | Q3  |
| **F2** | 🟡          | ስልኩ ሰዓቱ ተሳስቶ በነበረ ጊዜ የተያዙ ክፍያዎች (`created_at` የተሳሳተ) ቀድመው ሊጠፉ ይችላሉ (§14.4 የታወቀ ገደብ)። ሀሳብ: ባንኩ ያተመው ሰዓት በሚቀመጡት ቀናት ውስጥ ከሆነ አይሰረዝ።                                                                                                                                                                                          | Q4  |
| **F3** | 🟠          | **የቀን ብዛት በጥርጣሬም ይላካል።** Dart ከማንኛውም የአገልጋይ snapshot በኋላ ይልካል — ዕቅዱ በጥርጣሬ ወደ ነፃ ሲወድቅም (`premiumExpiresAt` ቁልፍ ሲጎድል፣ የተበላሸ መስክ፣ የ parse ስህተት፣ ማብቂያው በስልኩ ሰዓት ሲፈረድ)። Premium ሱቅ የነፃውን ርዝመት «የተረጋገጠ» ተብሎ ሊቀበልና ቀን 8–14 ሊያጣ ይችላል → ከ D-R1 መንፈስ ጋር አይሄድም።                                                                      | Q5  |
| **F4** | 🟡          | የመመለስ ጥበቃ ክፍተቶች: (ሀ) ማጣቀሻ የሌለው ረድፍ marker የለውም (§14.4)፤ (ለ) ዘግይቶ recover የተደረገ ረድፍ ከተሰረዘ በኋላ ያው SMS **በአዲስ postTime** ዳግም ቢለጠፍ ጥበቃው ላይይዘው ይችላል → የዛሬ ክፍያ መስሎ ሊገባ ይችላል።                                                                                                                                                    | Q1  |
| **F5** | 🟡          | መሰረዣው (እስከ 2,000 + ቆጠራ + VACUUM) የ matcher lock ይዞ ይሮጣል → በዚያ ቅጽበት የገባ ክፍያ ማዛመድ ይጠብቃል፤ VACUUM ከ5 ሰከንድ በላይ ከወሰደ የ SMS መያዣው `LOCKED` ያገኛል — ዳግም መሞከሩ **አልተረጋገጠም** (`PaybirrNotificationListenerService.kt` አልተነበበም)።                                                                                                        | Q7  |
| **F6** | 🟢          | `setRetentionDays` በ UI thread ላይ ትንሽ የዲስክ ስራ ይሰራል (encrypted prefs ንባብ + `commit()`) በእያንዳንዱ snapshot። ትንሽ ነው፤ ቁጥሩ ካልተቀየረ መዝለል ይቻላል።                                                                                                                                                                                     | Q9  |
| **F7** | 🟢          | የአገልጋይ offer ገና ክፍት ሆኖ የአካባቢው ረድፍ ቢጠፋ (በ F2 ብቻ የሚቻል) ከባለቤቱ ዝርዝር/ጠቅላላ ይጠፋል፤ የሚከተሉት updates ምንም አይቀይሩም — ክራሽ/loop አለመኖሩ ይረጋገጥ።                                                                                                                                                                                              | Q8  |


**ተነቦ የተረጋገጠ (ኮምፓይል ሳይደረግ):** `PaymentMatchRunner.withRunLock` (L102) እና `cachedServerOffsetMs(uid)` (L547) አሉ፣ ፊርማቸው ይገጥማል · `BankEventTime.phoneClockUsable(Boolean, Long)` (L73) አለ · `LedgerSignal.send(context)` በ `PaymentMatchRunner.kt` L163 በተመሳሳይ መንገድ ይጠራል (የተገለጸበት ፋይል አልተፈለገም) · `created_at` / `last_sync` አምዶች `INTEGER` ናቸው (L209 / L212) → በ string የታሰረ ቁጥር ንጽጽር ይሰራል (ነባሩ ኮድ L758 እንዲሁ ያደርጋል)።

## 16.5 ሁኔታ እና ቀጣዩ


|            |                                                                                                                                                                                                                                             |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ✅ የተረጋገጠ   | የ branch ራሶች GitHub ላይ ተነበዋል (`main` `9a46d37`፣ `retention-7-14` `e7cbbce`) · የ3ቱ ሰነዶች እና የ4ቱ Kotlin ፋይሎች (`RetentionWorker`፣ `NativePaymentDatabase`፣ `MainActivity`፣ `PaymentMatchRunner`) የተነበቡት ቅጂዎች ከ branch ጋር አንድ ናቸው (git blob SHA) |
| 📋 ያልተረጋገጠ | ምንም አልተኮምፓይለም፣ አልሄደም · F1–F7 **ከማንበብ ብቻ** የተገኙ ናቸው፣ በስልክ አልታዩም · የውጭ review ገና ነው                                                                                                                                                           |
| 🚫 አልተሰራም  | ኮድ ለውጥ የለም · `PROGRESS.md` (161 KB) እና ዋናው ሰነድ (42 KB) በዚህ commit አልተነኩም — የተዘጋጁ ቅጂዎች ለባለቤቱ ተሰጥተዋል                                                                                                                                          |


**ቀጣዩ (በቅደም ተከተል):**

1. ባለቤቱ: §16.3 + §16.2 ፋይሎች → reviewer።
2. መልሱ ሲመጣ: ግኝቶቹ እዚህ (§16.6 ተብሎ) ይጻፋሉ → ለባለቤቱ በአማርኛ (ችግሩ · ምን እንደምሰራ · አሁን→በኋላ · የማይቀየረው) → ፈቃድ → ማስተካከያ በ `retention-7-14` ብቻ።
3. ባለቤቱ: Kotlin tests → `flutter analyze` → `flutter test` → የሙከራ APK → `STEP4-TASK_RETENTION.md` §14.6 ደረጃዎች።
4. ከዚያ ብቻ R2 (§15.4 ጥያቄዎች መጀመሪያ)።

**ባለቤቱን የሚጠብቁ ውሳኔዎች (ከ review መልስ ጋር አብረው):** (ሀ) F1 — «የአገልጋይ ሰዓት ንባብ ከሌለ አትሰርዝ» የሚለው ጥብቅ ህግ ይግባ? (offline ስልክ ያኔ አያጸዳም፣ ረድፎቹ ይጠብቃሉ) (ለ) F3 — በጥርጣሬ ወደ ነፃ ሲወድቅ የቀን ብዛቱ አይላክ?

**`PROGRESS.md` ረድፍ (መጨረሻ ላይ የሚጨመር — append-only):**

```
| 2026-11-24 | Step 4 / retention — R1 external-review request prepared (session 3, documents only) | Review request for R1 written: [STEP4-TASK_RETENTION_R1_REVIEW](work/STEP4-TASK_RETENTION_R1_REVIEW.md) (= §16 of the work doc; separate file because the GitHub write tool replaces whole files): ready-to-paste request, file list in copy order, 12 questions. The author's own read-only pre-review found 7 points for the reviewer (F1 clock trust falls back to «automatic time on» whenever no server reading is cached — the usual case on app open; F3 Dart also sends the Free length after a fail-closed fallback; resurrection gaps; cleanup + VACUUM under the match lock; …). No app code changed. | branch heads read on GitHub (`main` `9a46d37`, `retention-7-14` `e7cbbce`) · read copies of the 3 documents and 4 Kotlin files identical to the branch (git blob SHA) · symbols R1 uses exist with matching signatures (read only) | Nothing compiled or run; F1–F7 come from reading only; external review NOT done | Owner: request + files to the reviewer → answer back → fixes on `retention-7-14` with owner approval → owner tests → R2 |
```