# PayBirr — የተዘለሉ ስራዎች

> **ዓላማ:** አሁን ያልሰራናቸው፣ ለመጨረሻ የተዘገቡ tasks መዝገብ  
> **የተፈጠረ:** 2026-09-27

---

## የተዘለሉ (2026-09-27 Session)

### 1. Gradle Timeout + APK Build
**የት:** MASTER_GUIDE §5.2 — Step 1, ስራ 1–2 (መስመር 452–453)  
**ምክንያት:** ጊዜ ይወስዳል — መጨረሻ ላይ (Step 5 በኋላ) እንሰራለን  
**ምን መደረግ አለበት:**
- `android/gradle.properties` heap memory ማሻሻል
- `flutter build apk --debug`

### 2. Firestore Rules Playground Test
**የት:** MASTER_GUIDE §5.2 — Step 1, ስራ 4 (መስመር 456)  
**ምክንያት:** Simulator error (line 244 null value error)  
**ምን መደረግ አለበት:**
- `firestore.rules` line 244 አካባቢ null check
- 3 ፈተናዎች: Owner allow / Employee deny / Cross-business deny

**ሁኔታ (2026-11-15, Issue #14):** ✅ **null check ተጨምሯል** — `match /payments/{paymentId}` ውስጥ `allow read` እና `allow update` አሁን `resource != null` ጠባቂ አላቸው። የሌለ ሰነድ ላይ ህጉ «Null value error» ከመፍጠር ይልቅ deny ይመልሳል።
**የተረጋገጠ:** Firestore emulator (firebase-tools 13.35.1)፦ `test/firestore_payments` **12/12**፤ በድሮው ህግ ላይ 3 ወድቀዋል። Employee-other-shop deny እና missing-doc deny አሁን በሙከራ ተሸፍነዋል።
**ያልተረጋገጠ:** Firebase Rules Playground ራሱ (የባለቤቱ ስልክ/console) እና `firebase deploy --only firestore:rules` — ባለቤቱ ያደርጋል።

### 3. Background Crash-Loop — Full Worker Verification

**የት:** MASTER_GUIDE §5.3 — Step 2, የመጀመሪያው checklist  
**ሁኔታ:** ⏸️ Paused — current build ላይ crash አልተደገመም  
**የተረጋገጠ:** NotificationListenerService በ13 ደቂቃ logcat window ሲሠራ ታይቷል፤ FATAL EXCEPTION የለም  
**ያልተረጋገጠ:** FirestoreSyncWorker schedule/getForegroundInfo/doWork path  
**ምክንያት:** Test account የowner + businessId startup path አልደረሰም፤ worker አልተነሳም  
**መመለሻ ሁኔታ:** Crash ተመልሶ ከመጣ ወይም valid owner/businessId account ሲኖር worker path ይፈተናል  
**ማስረጃ:** crash.txt ባዶ፤ full-logcat.txt ውስጥ current-build background FATAL EXCEPTION የለም

## የተዘለሉ (2026-10-13 — የባለቤቱ ውሳኔ)

### 4. O41 — Real SMS sender enforcement (contact-name spoofing)

**የት:** MASTER_GUIDE §5.3 — Junk SMS rejection; [SIDE_TASKS O41](work/SIDE_TASKS.md), related O17/O40. Keep the existing issue ID; no new issue ID.

**ሁኔታ:** ⏸️ Owner explicitly deferred the remaining real-sender blocking work on 2026-10-13 and requested continuing Step 2. **Not fixed, not completed.** The original O41 security finding remains recorded; this is a scheduling decision, not a claim that spoofing is safe.

**ምክንያት:** Owner wants to avoid delaying the main work for a demonstrated scenario that required saving another phone as contact name `127`. This test alone does not prove an outside attacker can do it without owner participation. No universal SMS-authenticity guarantee is claimed.

**የተረጋገጠ (owner's Samsung device, 2026-10-13):**
- Owner applied the diagnostic/exact-title diff; normalized listener blob: `ca38aeef8917d7c8e42745502ac8667733773a99`; app launched. Local branch `fix/o41-exact-sender`; commit/merge/push is **not confirmed**.
- Fake contact named `127`: callback 103, `uriCount=2 kinds=TEL telMatchesTrusted=false telOtherNumber=true`.
- Owner-identified real 127 notifications: callbacks 146/147, `uriCount=2 kinds=TEL telMatchesTrusted=true telOtherNumber=false`.
- Reference-less test was stored locally with `MISSING_REFERENCE`, not counted as payment. `SYNC_ATTEMPT_STARTED` is not proof of cloud publication. The diagnostic only observes URI metadata; it does not enforce sender identity.

**የቀረው:** Enforce exact real-sender identity before parsing/storage, rather than trusting notification title/contact name. Do not just add another name/amount/reference check: those parser checks already exist, and a complete copied payment text can satisfy them. A contact named `127` can still be accepted by the current diagnostic build.

**መመለሻ ሁኔታ:** Revisit with owner approval before enabling additional bank senders or releasing the sender-verification feature; also revisit if abuse appears. Validate per-message sender evidence, conflicting/missing metadata, grouped notifications, default-SMS-app/device variants, privacy and fail-closed handling. The observed TEL metadata is evidence on this phone, not cryptographic authentication or a verified universal Android contract. No READ_SMS permission added.

**ወሰን:** No code/rules/data deletion in this deferral. O3/D27 upload-scope fix remains separate Task 6; diagnostic/exact-title work is not marked merged or complete. The subsequent swipe-away regression was owner-confirmed on 2026-10-13; do not repeat it just because the old checklist is empty. See [device results](work/STEP2-TASK_DEVICE_VERIFICATION_SUMMARY.md).

### 5. S2 / O3 — Online sync verification with employee matching

**ውሳኔ:** Owner explicitly deferred online-sync testing on 2026-10-13 at 15:45 to employee request matching/sharing. Proceed to MASTER_GUIDE §5.4 Step 3 now, not directly to Task 6.
**ሁኔታ:** ⏸️ Deferred, not passed. Local capture/display already confirmed; pending-work enqueue is not proof of worker execution or cloud publication.
**መመለሻ:** Task 6 matching/authorized atomic publication and Task 8 employee-safe status/delivery verification, after their prerequisites (Task 2 models/entitlements and Task 4 requests).
**የቀሩ ፈተናዎች:** Offline -> online worker execution; eligible matched publication; low-amount rejection with local retention; mixed valid/rejected queue; bounded retry/auth recovery; no payment loss; server acknowledgement versus actual employee visibility. Revisit the existing sync-hardening test plan against the new contract rather than blindly uploading unmatched payments.
**ድንበር:** D27 remains in force: unmatched owner payments should stay local; this deferral does not authorize the current all-payment upload behavior, loosen rules, delete records, or claim employee delivery.
**ሊንኮች:** [S2 plan](work/STEP2-TASK_SYNC_HARDENING.md#6-owner-device-test-debug-build-of-this-branch) · [O3/S2 registry](work/SIDE_TASKS.md) · MASTER_GUIDE §5.5.3 / §5.5.5.

### 6. Remaining Step 2 checks — deferred, not completed

**ውሳኔ:** Owner requested recording remaining/skipped checks and continuing on 2026-10-13. Completed capture tests are separately listed in [device results](work/STEP2-TASK_DEVICE_VERIFICATION_SUMMARY.md).
- Doze survival: screen-off capture passed, but controlled Doze evidence is absent.
- Battery drain over 24 hours: not measured.
- Duplicate reference-ID collision and grouped/reposted-notification dedup regression: not established by the latest tests.
- Dead-letter/retry exhaustion: MISSING_REFERENCE local storage is observed, not proof of the full bounded-retry/dead-letter lifecycle. Coordinate with #5.
- Outstanding Firestore path/cloud and logout listener/default-SMS-app regressions remain scoped gaps; local capture PASS does not verify them or employee logout coverage.
**መመለሻ:** Sync-related checks with #5; device robustness/default-SMS/Doze/battery/duplicate checks in the pre-release regression pass, with owner approval. No full Step 2 or release-readiness PASS is claimed. Existing SIDE_TASKS IDs remain unchanged.

### 7. Current local branch and checklist/progress reconciliation

**ሁኔታ:** ✅ **Reconciliation completed 2026-10-13.** MASTER_GUIDE §5.3 checkboxes updated with confirmed local device results and deferral links; PROGRESS.md new row appended. Current listener diagnostic diff (`fix/o41-exact-sender`) applied locally and built/launched; commit/merge/push still unconfirmed — do not discard or open another code branch without owner resolution.
**ሰነድ:** [Device results summary](work/STEP2-TASK_DEVICE_VERIFICATION_SUMMARY.md) documents confirmed tests and deferrals. Owner authorized continuing to Step 3.
**ቀጣይ:** Step 3 Parser Truth — read-only sample/parser review first; no new code branch required for that review.

---

## ማስታወሻ

- Rules **deployed ናቸው** ✅ (397 lines — Console = VS Code)
- Production ላይ ችግር ካላወጣ → በኋላ እንስተካክለዋለን
