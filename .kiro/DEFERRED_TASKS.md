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

**ወሰን:** No code/rules/data deletion in this deferral. O3/D27 upload-scope fix remains separate Task 6; diagnostic/exact-title work is not marked merged or complete. Next Step 2 activity: app removed from recents -> new real SMS -> local capture/display regression on the current build; not Android Force stop and not proof of worker/cloud success.

---

## ማስታወሻ

- Rules **deployed ናቸው** ✅ (397 lines — Console = VS Code)
- Production ላይ ችግር ካላወጣ → በኋላ እንስተካክለዋለን
