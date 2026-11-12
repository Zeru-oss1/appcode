# Step 4 / Task 6 — Matching + atomic claims

- **Status:** ✅ closed 2026-11-05 after the owner's phone test ([§8c](#8c-task-6-closed--owner-phone-test-of-8b--handoff-2026-11-05-documents-only)); 2-employee phone test still pending (`O105`); Task 7 ⏸️ V2 (owner 2026-11-05). Current status: last row of [`PROGRESS.md`](../PROGRESS.md).
- **Date:** 2026-10-21 · **Who:** Hoplite (AI), owner decisions by the owner
- **MASTER_GUIDE:** §5.5.3 · **Registry:** `O3`, `O68`, `R3`, `O36`, `O39`, `O41`

## 1. Owner rules (owner-stated 2026-10-21, kept verbatim)

> 1. የክፍያ ፍሰት እና ባለቤትነት (D27 / Rule 22 / RDP-57)
>    → የባንክ SMS የሚነበበውና በ Local SQLite የሚቀመጠው በባለቤቱ (Owner) ስልክ ብቻ ነው።
>    → ከሰራተኛ ጥያቄ (PaymentRequest) ጋር ያልተዛመደ ወይም ከ 10 ብር በታች የሆነ ክፍያ በባለቤቱ SQLite ብቻ ይቆያል፤ ወደ Firestore አይሰቀልም (O3 / O68)።
>    → Matching የሚካሄደው በባለቤቱ ስልክ ላይ ነው። ሲዛመድ ብቻ የባለቤቱ ስልክ በአንድ Firestore Atomic Transaction ውስጥ፦ (ሀ) `paymentEvents/{referenceId}` ይፈጥራል (ከ 20/50 የዕለት ገደብ ሳያልፍ)፣ (ለ) `todayEventCount` ይጨምራል፣ (ሐ) ጥያቄውን ወደ `matched` (ወይም `Claim` ወደ `pendingVerification`) ያሸጋግራል።
>
> 2. አንድ Payment Request ብቻ ከተገኘ (SINGLE CANDIDATE — SUGGEST & VERIFY)
>    → Amount (`amountMinor` exact integer match) + Time (`createdAt <= eventTime <= expiresAt`) ከተገኘ፣ ወዲያውኑ "Confirmed" አይሆንም (MATCH ≠ CONFIRMED)።
>    → ለሰራተኛው በParser የተገኘው የሰራተኛ-ደህንነቱ የተጠበቀ መረጃ ብቻ ይታያል፦ • የላኪው ስም (`senderName`) • የ Reference Number መጨረሻ እና የላኪው ማስክድ ባንክ አካውንት ቁጥር ብቻ *(በParser ያልተገኘ መረጃ አይጠየቅም፤ ሙሉ አካውንት ቁጥር፣ የባለቤት ቀሪ ሂሳብ እና ጥሬ SMS በፍጹም ለሰራተኛ አይላኩም — RDP-20/64)*
>    → ሰራተኛው ከደንበኛው አረጋግጦ `[ አረጋግጫለሁ ]` ሲጫን ብቻ `confirmed` ይሆናል። `[ የእኔ አይደለም ]` ካለ ወደ Unmatched/Owner Review ይመለሳል።
>
> 3. ከአንድ በላይ Payment Request ካሉ (CONFLICT RESOLUTION)
>    → ሁለት ወይም ከዚያ በላይ ንቁ ጥያቄዎች ተመሳሳይ `amountMinor` ካላቸው፣ Amount + Time + reference ብቻ አይበቃም።
>    → ሁለቱም እኩል ከሆኑ ወይም በቂ Evidence ከሌለ → Auto-Assign አይደረግም! ለሰራተኞቹም ስሙ አይታይም (ቀድሞ የነካ እንዳይወስደው) → ወደ Owner Review (Conflict) ይሄዳል።
>    *(Owner asked for AI recommendations on this section, the bank selector and one employee holding several same-amount requests — see §2.)*
>
> 4. OTHER / UNKNOWN BANK እና BANK-SPECIFIC PARSER
>    → Telebirr, CBE እና ሌሎች የተፈቀዱ ባንኮች (`allowedBanks` ከ Entitlements) የራሳቸው Parser ይኖራቸዋል፤ ግን ሁሉም ወደ አንድ ወጥ `PaymentEvent` ሞዴል ይቀየራሉ።
>    → በባንክ SMS ውስጥ ያልመጣ መረጃ (ለምሳሌ Note) አይፈጠርም፣ አይገመትም (Fail Closed)።
>    → በቂ Evidence ከሌለ + Conflict ካለ → Owner Review ብቻ።
>
> 5. IDENTIFIER — `referenceId` = ብቸኛው ጠንካራ Identifier እና የ Firestore Document ID (Rule 19)። `amountMinor` + `time` = Candidate filter ብቻ። `senderName` = Supporting Evidence።
>
> 6. ATOMIC CLAIM (Rule 23) — መጀመሪያ በባለቤቱ ስልክ ከሰራተኛው ጥያቄ ጋር ከተመሳሰለ **በኋላ** ብቻ። አንድ `PaymentEvent` ከአንድ `PaymentRequest` በላይ ሊይዘው አይችልም (`Claim.deterministicIdForEvent`, `isClaimed == true`)። ሁሉም በአንድ Firestore Transaction (First-claim-wins)። ቀድሞ የተያዘ ክፍያ → "ይህ ክፍያ ቀድሞ ተይዟል"፤ ስም እየገመቱ ደጋግሞ መሞከር አይፈቀድም።
>
> 7. SEPARATE CLOCKS — Request server TTL = 30 ደቂቃ (UI 5 → 30)። ከ30 ደቂቃ በኋላ `EXPIRED` (slot ይለቀቃል)፤ የባለቤቱ Payment Record አይጠፋም (Rule 6)። በ30 ደቂቃው ውስጥ ተከፍሎ ዘግይቶ የደረሰ (owner offline) → `sourceEventTime` በመስኮቱ ውስጥ ስለሆነ ይዛመዳል። ከ30 ደቂቃ በኋላ የተከፈለ → Owner ብቻ ይወስናል።
>
> 8. FAIL CLOSED — በቂ Evidence ከሌለ አይገምትም። የተሳሳተ ክፍያ ለሰራተኛ ከመመደብ UNMATCHED / CONFLICT አድርጎ ለባለቤቱ ማሳየት ይሻላል።

**Earlier owner decisions (handoff 2026-10-21):** O3 sync worker publishes matched only = YES · <10 birr and unmatched stay local (D27/O68) · no customer name → never auto-match, only "ሊሆን ይችላል", employee asks the sender name · employee sees amount, sender name, time, last 4 of reference only (no balance, no raw SMS). Owner rule 2 above adds the **masked** account when the parser found it.

## 2. AI recommendations — ⏳ waiting for owner approval (not decisions)

- **R-A Same employee, several same-amount requests:** not a conflict. Payments fill that employee's requests oldest-first; name confirmation still required for each payment.
- **R-B Different employees, same amount** — tie-breakers in order, each may reduce candidates to one: (1) bank selected on the request = bank of the SMS; (2) customer name typed on the request matches `senderName`. Still more than one → Owner Review (Conflict); employees see only "ባለቤቱ እያረጋገጠ ነው", no name/details. No employee-side "ask full name" warning flow in V1 (owner review is enough).
- **R-C Bank selector on the request (owner idea):** recommended for V1 because it reduces wrong matches (money). Optional, default Telebirr; list comes from the business's allowed banks in `entitlements` (no hard-coded 2/5). Needs a new request field + `firestore.rules` validation.
- **R-D Verification wording:** employee screen says "ደንበኛውን ስሙን ይጠይቁ — ስሙን አይንገሩት", so the customer must say the name, not just answer "yes".
- **R-E 30 minutes:** keep 30 for V1 (rules, slots and the tested O59 timer already use it; a request ends early anyway when paid or cancelled). Revisit after real use.
- **R-F Request made after the customer already paid:** today's rule (`createdAt <= eventTime`) sends such a payment to Owner Review. Owner to decide whether a short grace period (e.g. 2 minutes before the request) is allowed.

## 3. Open owner questions

1. Approve R-A … R-E? Decide R-F.
2. Dialog "ባለቤት ስም እዲታይ" — whose name: the shop owner's account name (so the customer pays the right account) or the customer's name?
3. `O41` (contact named "127" can create a fake payment): fix before / together with Task 6?

## 3a. Owner answers — round 2 (2026-10-21)

- **R-A, R-B, R-D, R-E:** approved. **R-C (bank selector):** approved with owner correction — **no default bank**; the employee chooses. Owner: "do not just follow my orders; argue and propose better". AI recommendation (⏳ owner to confirm): bank is **required** (no default); if the shop has only one allowed bank it is filled automatically (no choice exists); bank on request ≠ bank of SMS → Owner Review, never shown to the employee.
- **R-D wording:** owner wants strict wording + warning; customer must say the name he paid with. AI proposal (⏳): "⚠️ ደንበኛው የከፈለበትን ስም ራሱ ይናገር። ስሙን እርስዎ በፍጹም አይናገሩ።"
- **R-F grace:** owner: try it, keep it simple; request screen should also tell the employee to send the request before the customer pays. AI proposal (⏳): hint "ደንበኛው ከመክፈሉ በፊት ጥያቄውን ይላኩ" + 2-minute grace; earlier payments → Owner Review.
- **Dialog name:** the **business owner's** name (so the customer pays the right account). Source field still to be checked in the part A/UI plan.
- **O41:** owner deferred it until after Task 6 — reading SMS directly (READ_SMS) is blocked by Play policy; the owner sees the attack (a number saved as "127" on the owner's phone) as low risk. AI facts (code read 2026-10-21): only the default SMS app is accepted (not Telegram/WhatsApp) and the sender must be **exactly** "127", so a customer cannot set his own name to pass; the remaining hole needs someone who can save a contact on the owner's phone (e.g. an employee). Cheap follow-up without READ_SMS: the O41 diagnostic `CAPTURE_REAL_SENDER_SHAPE` (already in code) shows whether the SMS app exposes the real number; if a fake shows `telOtherNumber=true`, rejecting it is a small separate task. Owner device log needed.
- **O40 note:** code now uses an exact sender table (no substring), so `O40` looks already fixed — verify before closing; not closed here.

## 3b. Owner answers — round 3 (2026-10-21)

- Owner approved AI proposals 1, 2, 3 (bank required, strict name wording, 2-min grace + "send before customer pays" hint).
- **Correction:** no auto-fill even with one bank — "a shop accepts several banks; that is the situation in Ethiopia". The employee always picks the bank.

## 6. Part A plan — ⏳ waiting for owner approval (no code yet)

- **A1 (Dart + rules):** request form gets a required bank choice (list from `EntitlementsService` `allowedBanks`, no default) + hint "ደንበኛው ከመክፈሉ በፊት ጥያቄውን ይላኩ"; request doc gets `bank`; `firestore.rules` create validates it. Old requests without `bank` = bank unknown (cannot win a tie). Bank ids must be mapped (`cbe` in entitlements vs `cbe_birr` provider).
- **A2 (Kotlin):** new pure matcher (no network): amount exact; `createdAt − 2 min ≤ paymentTime ≤ expiresAt`; bank equal; <10 birr / no reference → not eligible; same employee → oldest request; different employees → bank, then name; still >1 → CONFLICT. Result stored locally (new SQLite columns, DB v8 → v9 migration). Runs inside `FirestoreSyncWorker` (needs internet to read ≤10 pending requests), not in the listener (stays fast/offline). No candidate → one re-check ~3 min later, then stays local for Owner Review. try/catch → any error = no match, payment stays local; logs enums only.
- **Payment time:** today `sbn.postTime` (owner phone clock, arrival time). V1: correct with server offset (O59 approach); bank time from SMS text needs a real sample (format only).
- **Not in part A:** Firestore transaction (B), upload change (C), employee confirm / owner review screens, O41.
- Tests: Kotlin unit tests written; owner runs Gradle. Critic review (money). Phone test after C (A alone changes nothing visible).

## 3c. Owner answers — round 4 (2026-10-21)

- Part A plan approved. Customer name stays **optional** (speed: the customer will not wait); requests also differ by amount. Think crash · double-count · Firebase cost · speed.
- Telebirr samples: `.kiro/bank_message_sample.md`. Use bank SMS time where it exists (Telebirr); other banks print no time — keep it light (no Remote Config work).
- Owner: small issues found on the way may be fixed together, then reported.

## 7. Part A — what was built (2026-10-21)

**Plain language:** the employee must now pick the bank on every request (nothing pre-selected); the confirm dialog shows amount · bank · note and the business owner's name. On the owner's phone, a background job compares each new payment with the shop's open requests and writes the result **only on the phone** (matched / suggested / conflict / none / under-10-birr). Nothing new is sent to the server yet; the old "upload everything" stays until part C.

**Matching rule** (`PaymentMatcher.kt`): exact `amountMinor` · same bank · `createdAt − 2 min ≤ payment time ≤ createdAt + 30 min` · request still `pending` · not already used by another payment. One employee → his oldest request (a typed name that agrees with the SMS sender wins first). Several employees → name decides; still several → CONFLICT. Under 10 birr / no reference / unknown bank → ineligible. Name equality = any word of 3+ letters equal (Amharic vs Latin never equal → no evidence, never a wrong match).

**Payment time:** Telebirr SMS time (English, and Amharic since §3f; `dd/MM/yyyy HH:mm:ss`, East Africa Time UTC+3) when plausible; otherwise the arrival time rebuilt on the server clock (fresh ID-token time + elapsedRealtime/boot-count anchor stored at capture, so a phone clock change does not matter). Phone restarted between capture and matching and no bank time → time not trusted → CONFLICT (owner review). **Amharic Telebirr time is not used** — 24 h or Ethiopian 12 h clock is unconfirmed (owner question).

**When it runs:** `PaymentMatchWorker` right after each captured payment and whenever sync is scheduled; one delayed re-check ≈2.5 min later only while a request may still legally arrive (2-min grace) or a backlog remains. Two overlapping runs cannot give one request to two payments (SQLite check inside one transaction). Never in the listener / UI thread.

**Cost:** per payment 1 ID-token refresh (free) + 1 Firestore query of ≤10 docs (max 3 pages); no composite index needed. Rows from before this version are marked `legacy` and never scanned.

**Files** — 🆕 `PaymentMatcher.kt`, `BankEventTime.kt`, `PaymentMatchRunner.kt`, `PaymentMatchWorker.kt`, `test/.../PaymentMatcherTest.kt` · ✏️ `NativePaymentDatabase.kt` (v9: bank time, match columns, capture clock anchor; guarded migration), `NativePaymentParser.kt` (bank time), `PaybirrNotificationListenerService.kt` (start matching after save), `FirestoreSyncWorker.kt` (schedule/cancel matching; upload unchanged), `firestore.rules` (request `bank` required, fixed list), `payment_request_service.dart`, `payment_input_section.dart`, `employee_home_tab.dart`, `test/firestore_payment_requests/payment-requests-rules.test.cjs`.

**✅ Verified (run by AI):** matcher + bank-time JUnit tests 17/17 on plain JVM (kotlinc, not Gradle); touched Kotlin compiles with kotlinc against Android/Firebase jars (stubs for R / EncryptedPrefsManager / MainActivity); Firestore emulator: payment-request rules 31/31 (2 new), entitlements rules 21/21; Dart files parse (`dart format`). Critic review (other model), pass 1: 1 blocker + 2 should-fix found and fixed (matching never ran on the normal capture path; stranded backlog; clock offset applied to old arrival times). Pass 2: no blockers; 4 should-fix fixed (network error → WorkManager retry with backoff, max 4; phone-clock 48 h filter removed from row selection; untrusted time after restart → owner review).
**📋 Claimed (not run):** `flutter analyze` / `flutter test` / Gradle build / Gradle unit tests; DB v8→v9 upgrade on a real phone; WorkManager behaviour on device; real Telebirr payment matching.

**🧪 Owner tests (after applying the diff):**
1. Build + install the new app on **both** phones, then deploy rules **and indexes** (`firebase deploy --only firestore:rules,firestore:indexes`). Until both are done, requests fail (old app has no bank; old rules reject the new field).
2. Employee: bank chips show (Free: ቴሌብር, CBE; Premium: 5), none selected; send without bank → "እባክዎ ደንበኛው የሚከፍልበትን ባንክ ይምረጡ".
3. Pick bank → dialog shows amount · bank (+ note) and owner name → confirm → request sent; bank selection is empty again.
4. Owner phone on USB, `adb logcat -s PaybirrMatch`: employee requests e.g. 10 birr telebirr, customer pays 10 birr → `MATCH_RUN_DONE … suggested=1` (or `matched=1` if the note has the payer's first name).
5. Same with 5 birr → `ineligible=1`. Request with CBE but pay by telebirr → `none=1` after the re-check (~2.5 min).

**💎 Premium:** bank list from `EntitlementsService.currentForBusiness(...).allowedBanks`; no 20/50/7/14/1/2 hard-coded. 3-slot / 30-min / 10-birr / 2-min are V1 rules (not plan limits).
**🔴 Crash/security:** runner, worker, DB functions, migration columns, bootCount, scheduling all in try/catch with logs (enums/counts only); cancellation re-thrown; any error = row stays undecided (fail closed). No name/amount/reference in logs. Rules tightened only (new required field), never relaxed.
**⚠️ Not done:** part B (Firestore transaction / first-claim-wins / daily counter), part C (publish matched only, stop uploading balance — O74), employee "አረጋግጫለሁ / የእኔ አይደለም" screen with the strict wording (R-D), owner review screen.
**🐛 Found:** (fixed, owner-allowed small fix) SQLite upgrade step `<8` could throw inside `onUpgrade` after the `<7` fallback recreated the table → now guarded (`addColumnIfMissing`). Registered `O75`.

## 3d. Owner answers + external critic — round 5 (2026-10-23)

- **Premium banks:** owner confirmed the intent — the bank chips follow the **owner's shop** plan (Free → telebirr, CBE; Premium → the 5 allowed). Code check: the employee's `AppSession.businessId` is the owner's shop from the accepted invitation (`_bindEmployeeEntitlementScope`), and the chips read `EntitlementsService.currentForBusiness(AppSession.businessId).allowedBanks`.
- **Time:** owner: Telebirr uses East Africa Time (24 h), not the traditional Ethiopian clock; using the server time is fine. Decision: Amharic SMS time stays unread; the server-anchored arrival time is used (no change).
- **Owner idea (conflicts):** a request must not be "after" the payment → implemented as a **conflict-only tie-break**: when several employees fit, a request created at/before the payment time wins over ones created after it (inside the 2-min grace), only if that leaves one employee. A single request inside the grace still matches as before.
- **External critic (owner-supplied) — accepted:** (1) the matching query now filters `status == pending` (new composite index `paymentRequests: status ASC, createdAt ASC`), so cancelled/matched requests no longer fill the 30-doc budget and cause false CONFLICT; (2) `namesAgree` now needs **all** typed name words in the SMS name ("Chala Abebe" ≠ "Mulugeta Abebe").
- **Partly accepted:** (3) the Dart `PaymentRequest` model does not read `bank` — no data is lost (Firestore keeps it; matching reads Firestore directly) and the pending card never showed the bank. Showing it is UX → registered `O76` (V2, owner rule).
- **Verified:** JUnit 21/21 (4 new), Kotlin compile, payment-request rules emulator 31/31 (matching query now with the status filter).
- **Owner must also deploy the index:** `firebase deploy --only firestore:rules,firestore:indexes` (index build takes a few minutes; until then matching waits and retries — fail closed).

## 3e. Owner answers — round 6 (2026-10-23)

- **Correction:** the owner did **not** ask for a conflict rule; the §3d "conflict tie-break" is **removed** (several employees fitting → CONFLICT, as before).
- **What the owner meant — bank date/time check (implemented):** to tell a real payment message from an old or edited copy, the bank's own date/time must agree with when the SMS arrived. Telebirr English: exact time must be within [arrival − 1 day, arrival + 5 min]. Telebirr Amharic: only the **date** is used (hour may be Ethiopian 12-h clock; owner's phone shows GMT+03:00 East Africa Time) — must be the arrival day or the day before. Disagreement → `suspect` (owner review, never matched). Other banks print no time → arrival time, unchecked (protection there = exact sender 127 + reference de-dup + employee name check + owner review; O41 still open). Runs in background; does not slow the app.
- **Names:** optional; first name alone is enough. Rule: every word the employee typed must appear in the SMS name, so "Abebe" alone agrees with "ABEBE KEBEDE"; "Chala Abebe" does not agree with "Mulugeta Abebe".
- **O76 reversed:** owner — V2 is for big changes only; showing the bank on the pending card is needed for V1 → done now (model reads `bank`, card shows "amount · bank", survives restore).
- **Repo state:** GitHub `main` (`16615f2`) has docs up to answers2 only; planA/partA/fix1 were **not** applied. One combined diff on top of `16615f2` delivered.
- **Critic (other model):** no blockers; 2 should-fix fixed — Telebirr SMS with a missing/impossible date (or captured before the date was stored) → `suspect`, not matched.
- **Verified:** JUnit 25/25 (date/time rule now a pure function, tested: delayed 20 h SMS OK; >1 day old or >5 min in future → suspect; Amharic date today/yesterday OK, other days → suspect; CBE unchecked); Kotlin compile; Dart parse. DB now v10 (`bank_event_day`). Not run: flutter analyze/test, Gradle, device.

## 3f. Owner answer — round 7 (2026-10-23)

- Owner: Amharic Telebirr uses the **same clock as English** (24 h East Africa Time). → The Amharic exact time is now read like English (`BankEventTime.telebirrMs`); the "date only" path and the `bank_event_day` column are removed (DB stays **v9**). Rule for every Telebirr SMS: bank time within [arrival − 1 day, arrival + 5 min], else `suspect`; Telebirr with no readable time → `suspect`; CBE unchecked.
- Verified: JUnit 24/24 (Amharic sample 07/10/2026 03:49:37 EAT = 00:49:37 UTC); Kotlin compile.

## 3g. Owner answer — round 8 (2026-10-23): names and the note

- Owner: names are mostly typed in English, often misspelled — a spelling mistake must not throw the evidence away; the field may also hold items ("ጫማ"); the name matters most for conflicts; the note must also reach the owner.
- **Name rule now (`PaymentMatcher.namesAgree`):** some typed word close to the sender's **first name** (first word of the SMS name): doubled letters ignored; ≤1 wrong letter (5–7 letters) or ≤2 (8+); 3–4-letter names exact; a 4+-letter start of the first name counts ("Zeri" → Zerihun). Item words and the father's name are ignored ("Chala Abebe" ≠ "Mulugeta Abebe"). Still only evidence: no agreement never rejects a payment (single employee → "ask the name"; several → owner review).
- Employee hint text: "የደንበኛው ስም (በእንግሊዝኛ) ወይም ማስታወሻ — Abebe, ጫማ".
- **Critic (other model):** fuzzy names could hand ABEBA's payment to a colleague who typed "Abebe" → fixed: typos help only when **one** employee fits; between employees only an **exact** first name decides, and only if no other employee's text is close; otherwise owner review. Verified JUnit 28/28; Kotlin compile.
- **Note to the owner:** the note is saved in the request document, which the owner may already read (`firestore.rules` paymentRequests get/list for the business owner). No owner screen shows requests yet → requirement for the **owner review / incoming-payment screen** (Task 6 follow-up, V1): show the employee's note next to the matched/conflict payment.

## 3h. Owner answer — round 9 (2026-10-23)

- **Bank time check = "real message or old copy" only**, unrelated to employee requests: window **[arrival − 2 h, arrival + 5 min]** (owner: real bank SMS is late 5–10 min at most). Outside → `suspect`, not sent to the employee, owner review. The arrival time is taken when the SMS reaches the phone (works without internet — SMS comes over the mobile network; capture clock anchor), not when internet returns.
- **Names: no change.** Employee warning stays (strict "customer says the name" wording is for the employee confirm screen, not built yet — R-D). Conflict between employees: the one with the correct (exact) first name wins; nobody wrote a name (or not decidable) → owner review as agreed; a payment is never dropped. My round-8 proposal to drop the MATCHED/SUGGESTED label is **withdrawn**.
- **Grace before the request: stays 2 min.**
- Owner has applied nothing yet; one combined diff on `16615f2` (v4) replaces all earlier ones.

## 3i. Owner decision — round 10 (2026-10-23, owner + other AI): final Part A matching rules

**Conflict definition (5 AIs, round 9):** two DIFFERENT employees, same exact amount + bank, payment inside both request windows (−2 min … +30 min). Same minute is NOT required. Same employee is never a conflict.

**Part A rules (implemented in `PaymentMatcher.decide`):**
1. **Name first** (any age inside the 30 min): an exact first name typed by one employee wins (`MATCHED`), unless another employee's text is close → CONFLICT.
2. **Time order / 1-to-1:** a batch (e.g. after offline) is decided together (`PaymentMatcher.decideBatch`): first the name-confirmed payments take their requests, then the rest in payment-time order, one request per payment; a request counts only from 2 min before the payment. Critic found that a plain time-order loop let an unnamed payment take the request carrying a later payer's name → fixed (test `batchKeepsLaterNameEvidence`). If saving one decision fails (another run), the rest of the batch is re-decided later.
3. **Fresh request (10 min):** no name decides → the request of exactly ONE employee with payment ≤ 10 min after it is `SUGGESTED` to him; both fresh / none fresh → CONFLICT (owner review). Old (10–30 min) requests still match when they are the only candidate.
4. **Amharic Telebirr time** read as 24 h EAT — done in §3f.
- **Verified:** JUnit 34/34; Kotlin compile. Critic: no blockers; 1 should-fix (batch) + 1 nit (label tests) fixed.
- **Not taken from the pasted instruction:** `a.any → a.all`. Reason: the current rule (first name, typo-tolerant, exact between employees) already blocks "Chala Abebe" ≠ "Mulugeta Abebe" (tested), while `a.all` would break the owner's round-8 needs ("Abebe ጫማ" with item words, misspellings). Owner may still order `a.all`.

**Part B / C — recorded, not built yet:**
- **Last-2 reference tie-breaker** for a CONFLICT: each employee asks the customer for the last 2 characters of the transaction reference from the customer's own SMS; correct entry claims the payment in the Firestore transaction (first-claim-wins); max 2 attempts per employee per payment; failure → owner review. Constraint: in a conflict the employees must NOT be shown the reference (otherwise the check is meaningless) — they see only "amount · bank · ባለቤቱ/ማረጋገጫ ያስፈልጋል". Attempts counted server-side (rules), not on the phone.
- **"[የእኔ አይደለም]":** the employee's request stays `pending` (keeps waiting for its own payment); the payment goes to the other candidate or to owner review.
- **CBE identifier:** CBE SMS has no transaction number but a receipt link (`https://mbreciept.cbe.com.et/v2-…`). Plan: use the `v2-…` code (or its hash) as CBE `referenceId` for de-duplication when the CBE parser is enabled (it is disabled today: `PROVIDER_UNSUPPORTED`). Needs 2–3 more real CBE samples to confirm the code is unique per payment and whether the payer's own SMS shows it. The link opens a full receipt → never shown to employees, never uploaded raw.
- Receipt photo/OCR → V2.

## 3j. Owner FINAL decision — round 11 (2026-10-24, owner + other AI) — supersedes §3d–§3i where they differ

1. **Request = amount + bank only.** No customer-name input; no default bank (auto-filled only when exactly one bank is allowed). Hint "ደንበኛው ከመክፈሉ በፊት ጥያቄውን ይላኩ".
2. **Time:** server TTL 30 min; first on-screen wait 5 min; window `createdAt − 2 min ≤ paidAt ≤ expiresAt`, earlier → owner review. Telebirr EN + AM time read as 24 h EAT. After 5 min without payment the dialog says: "⏱️ በ5 ደቂቃ ውስጥ ክፍያው አልደረሰም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞 ወይም [+5 ደቂቃ ጨምር] ይጫኑ።" Buttons **[+5 ደቂቃ ጨምር]** / **[ጥያቄውን ሰርዝ]** — no silent 30-min waiting.
3. **Matching:** payments in `paidAt` order, 1-to-1, same `amountMinor` + bank. Other bank / < 10 birr / no request → owner phone SQLite only.
   - **(a) 1-tap name check** only when: accepted employees == 1 **and** amount < 500 birr **and** exactly 1 open request and 1 payment for that amount+bank → shown to that employee with the payer name and "⚠️ ደንበኛው የከፈለበትን ስም ራሱ ይናገር። ስሙን እርስዎ በፍጹም አይናገሩ።" [✅ አረጋግጥ] → CONFIRMED; [❌ የእኔ አይደለም] → request stays pending, payment → owner review.
   - **(b) Last-2 check** when 2+ employees (or count unknown — fail closed), **or** amount ≥ 500 birr, **or** more than one open request / unclaimed payment for that amount+bank.
4. **Last-2:** Telebirr — last 2 of the transaction reference or of the payer's phone; CBE — last 2 of the payer's account (CBE `v2-` receipt code only for idempotency, not asked). The entry is checked against **all** unclaimed payments of that amount+bank; a hit claims it atomically (first-claim-wins) → CONFIRMED; no hit → request stays pending with the entry and matches when the right SMS arrives; max **2** entries per request (counted in Firestore), then owner review.
- **Dropped:** name input, name matching, 10-min fresh rule (§3g–§3i code to be removed).

**AI review (final approver) — amendments proposed, awaiting owner:**
- A1 Secrecy: in last-2 mode the employee sees amount + bank (+ time) only — never reference, phone or account digits (the earlier "last 4 of reference" display would reveal the answer). 1-tap shows the payer name only.
- A2 Where the check runs: Firestore shows whole documents and a hash of 2 characters is trivially guessable, so the digits live in an owner-only doc (`paymentSecrets`), compared by security rules (`get()`); 2 fixed attempt docs per request so rules can count tries. Only 2 characters leave the phone, never the SMS. No Cloud Functions; owner phone need not be online at claim time.
- A3 Telebirr: reference last-2 only (1,296 combinations, customer reads it from the SMS he just got) instead of "reference **or** phone" (each try would test both; phone digits = 100 combinations and may be known for regular customers).
- A4 CBE cannot be matched in V1 yet: CBE capture is disabled (`PROVIDER_UNSUPPORTED`, sender table has only `127`); needs the real CBE sender ID + 2–3 samples. Until then CBE requests always end in owner review.
- A5 The note field stays as an optional note (items), shown to the owner, never used for matching.

## 3k. Review round 12 (2026-10-24) — other AI's critique of A1–A5 + final AI recommendation (awaiting owner)

- Other AI: A1, A4, A5 approved. **A2 critique correct:** a wrong guess denied by rules rolls back the whole write, so an attempt written in the same transaction is never counted → attempts must be a **separate first write** (attempt slot `_1`/`_2`, rules allow max 2, value immutable), then the **claim** (second write) is allowed only if the stored attempt equals the owner-only secret of that payment. Multi-payment: the employee phone tries the claim on each unclaimed payment of that amount+bank (fixed guess → no extra guessing). **A3 refinement correct:** reference last-2 only + "customer has no SMS → call owner" option.
- Other AI's auto-fill claim checked: `BankFilterService` exists but is in-memory on the owner's phone only (not stored, not shared) → the employee cannot see it.
- **Claim path chosen:** other AI's A2 "path 2" — rules-checked two-step (attempt slot write, then claim) → instant, works while the owner phone is offline (owner-phone matching would need it online in background; killed on Tecno/Infinix).
- **AI final recommendations (numbering as shown to the owner):**
  - R1 🔴 The employee-visible payment doc id must NOT be the Telebirr reference (doc ids are visible → last-2 revealed). Employee-visible "offer" id = hash(businessId + reference); secret in owner-only doc with the same id; `paymentEvents/{referenceId}` stays owner-only (Rule 7 idempotency unchanged).
  - R2 Normalize entries: case-insensitive, O≡0, I≡1 (Telebirr references mix letters and digits; customers read them aloud).
  - R3 Known residual risk (accepted for V1, owner sees it): an employee can cancel and recreate requests to get new tries (1/1,296 per try; payment unclaimed only minutes). Owner review list shows wrong tries.
  - R4 Bank chips = banks allowed by entitlements **and** capturable today (Telebirr only until the CBE sender ID is confirmed) → auto-filled now; CBE appears when enabled.
- CBE: real samples exist in `test/payment_notification_parser_test.dart` (~l.899–925, `v2-` reference); missing only the CBE SMS sender name on the owner's phone.

## 3l. HANDOFF STATE (2026-10-24) — start here

- **Status:** design FINAL pending one owner "yes" on §3j + §3k (A1–A5 with the other AI's A2 two-step/A3 no-SMS option, R1–R4). After that: no new ideas (owner rule).
- **Open owner inputs:** (1) that "yes"; (2) CBE SMS sender name as shown on the owner's phone (CBE samples already in `test/payment_notification_parser_test.dart` ~l.899–925).
- **Code state:** the last code (v5) was delivered only as a diff and is **not on GitHub**. It contains: bank on request (+rules, index), owner-phone matcher/runner/worker, SQLite v9 (match columns, bank time, capture clock anchor), Telebirr EN+AM time, 2 h real-SMS check (`suspect`), pending card shows bank, O75 migration guard. v5 also contains rules that §3j **removed** (name input/matching `namesAgree`/`firstNameExact`, 10-min `FRESH_WINDOW_MS`, MATCHED vs SUGGESTED by name). v6 must remove those and add: 1-tap vs last-2 outcome (accepted employees==1 && <500 birr && 1:1, else last-2; unknown count → last-2), 5-min dialog [+5 ደቂቃ ጨምር]/[ጥያቄውን ሰርዝ] (no silent wait), note field = note only, bank chips = allowed ∩ capturable.
- **Part B plan to propose (not approved yet):** owner-phone Firestore transaction per matched payment: owner-only `paymentEvents/{ref}` (create-only) + employee-visible offer `offers/{hash}` (amount, bank, time; payer name only in 1-tap) + owner-only `offerSecrets/{hash}` (normalized last-2) + daily counter (check R3 first: who increments `todayEventCount` today). Employee: attempt slot `{requestId}_1/_2` (rules: max 2, immutable) then claim (rules: attempt == secret, offer unclaimed, request pending, same amount/bank) → CONFIRMED; first-claim-wins. Emulator tests mandatory. Part C: stop upload-everything, never upload balance (O74).
- **Verified for v5:** JUnit 34/34 (kotlinc JVM), Kotlin compile vs Android/Firebase jars, rules emulator 31/31 + 21/21. Never run: flutter analyze/test, Gradle, device.

## 3m. Owner FINAL changes — round 13 (2026-10-25) — supersede §3j/§3k where they differ

Owner approved §3j + §3k **with these 4 changes** ("ይህንን ብቻ ተከተል"), and made this AI the final reviewer.

- **a) Life 5 min, not 30.** Window `createdAt − 2 min ≤ paidAt ≤ expiresAt`. At expiry the employee sees exactly:
  "⏱️ በ5 ደቂቃ ውስጥ ክፍያው አልደረሰም። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞 ወይም [+5 ደቂቃ ጨምር] ይጫኑ።"
  Buttons **only** [+5 ደቂቃ ጨምር] and [ጥያቄውን ሰርዝ]; silent waiting (`waitingSilently`) removed. No tap → ends at 5 min. Server cap 15 min (+5 steps).
- **b) LAST_FOUR replaces last-2 reference.** Customer's phone/account last 4 digits (10,000 options). Asked only after a match (request = amount + bank + optional note). ONE_TAP when 1 accepted employee + < 500 birr + 1 request ↔ 1 payment (payer name + "⚠️ ደንበኛው የከፈለበትን ስም ራሱ ይናገር። ስሙን እርስዎ በፍጹም አይናገሩ።", [✅ አረጋግጥ]/[❌ የእኔ አይደለም]); otherwise (2+ or unknown employees, ≥ 500 birr, several same requests/payments) LAST_FOUR. Employee sees amount, bank, time only (A1). Secret: Telebirr sender phone last 4 (`2519****1641` → `1641`), CBE sender account last 4 (`1**5372` → `5372`); only if no number in the SMS → reference last 4.
- **c) R2 changed:** no O≡0 / I≡1. Entry is 4 digits; only the reference fallback ignores case (a = A).
- **d) Same amount, late SMS:** the 4 digits are checked against **all** unclaimed payments of that amount + bank; hit → atomic first-claim-wins. No hit → the entry is kept in the request's attempt slot and auto-matches when that SMS arrives (no re-typing), without blocking other customers. Max 2 entries per request (slots 1, 2; A2 two-step, server-counted), then owner review.
- CBE stays blocked; Telebirr only until the owner sends the CBE sender name.

## 3n. Final engineering review of §3m (this AI, 2026-10-25) — accepted, with these clarifications

All 4 changes are accepted as better than §3j/§3k. Clarifications already built into v6 (§7b), not new features:
1. **+5 is server-counted** (`extensions` 0→1→2 on the request, checked by rules), never a phone time. The dialog appears exactly at expiry and the tap comes seconds later, so rules accept +5 up to **2 min after expiry**; the slot frees at the same moment, so a dead request can never be revived. The matching window still ends at `expiresAt`.
2. **ONE_TAP is fail-closed:** an earlier same-amount + same-bank offer (≈ last 30 min) or a request already given to a ONE_TAP payment forces LAST_FOUR. Unknown employee count → LAST_FOUR. Incomplete request list → owner review (an offer no request fits would expose a private payment, D27).
3. **Secret extraction** uses only the digits after the mask; fewer than 4 visible digits → reference fallback. Digits only `0–9` (no Ethiopic/other numerals).
4. The owner's debug shortcut (first wait 10 s in debug builds) is removed: with one server clock a 10 s local wait would be wrong. Device tests now take a real 5 min.

Future risks found (for Part B / owner decisions, nothing built):
- **R-a Late SMS after expiry (most important).** §3m d) exists because SMS can be late. If a customer paid at minute 4 but the SMS arrives at minute 9, `paidAt` is inside the window, but the request has already expired. **Recommendation:** a claim stays allowed if `paidAt ≤ expiresAt` and the SMS arrived ≤ 30 min after expiry; later → owner review. Needs owner yes.
- **R-b The employee must know which question to ask.** When the fallback (reference) applies, the customer cannot give "phone digits". **Recommendation:** the offer carries `codeKind` (phone/account vs reference). This reveals no digits; the screen then asks the right question.
- **R-c Guessing.** 2 tries × 10,000 = 0.02 % per request; cancel/recreate (R3) is bounded by the daily request limit from `entitlements`. Accepted; owner review must list wrong attempts.
- **R-d Paid from someone else's phone** (family member): the digits won't match → after 2 tries owner review / "call owner". Expected, not a bug.
- **R-e Privacy:** the 4 digits go to Firestore only in an owner-only secret doc, only for payments that fit a request; never in employee-readable docs or logs. To be written into `RUNTIME_DATA_POLICY.md` with O29.
- **R-f Stored wrong guess:** an attempt kept for auto-match (§3m d) could match a different same-amount customer with the same 4 digits (≈ 1/10,000). Accepted.
- **R-g ONE_TAP then a second same payment:** the earlier ONE_TAP offer must switch to LAST_FOUR before anyone confirms it (Part B, owner-phone transaction).

## 3o. Part B plan — ⏳ written only, waiting for owner approval (no code)

Owner phone (background, after part A decided ONE_TAP / LAST_FOUR), one Firestore transaction per payment:
- `businesses/{b}/paymentEvents/{ref}` — owner-only, create-only (exists; D27: only for payments that fit a request).
- `businesses/{b}/offers/{offerId}` — `offerId = sha256(businessId + ref)` (R1, reference not revealed). Employee-readable: `amountMinor, bank, paidAt, mode, codeKind, status (open/claimed/owner_review), createdAt`; ONE_TAP also `requestId` and payer name. Never phone/account/reference digits.
- `businesses/{b}/offerSecrets/{offerId}` — owner-only `{ code }` (normalized 4). Rules read it with `get()`; employees cannot.
- Daily counter: check first who increments `todayEventCount` today (known blocker: counter never initialized → limits do not block).

Employee phone:
- **Step 1 (A2):** write `attempt1` (then `attempt2`) on own pending request — immutable, max 2, digits only; normalisation per §3m c).
- **Step 2:** one batch per open offer of the same amount + bank: offer `open → claimed` + request `pending → confirmed` (`matchedEventId`). Rules: same employee, same amount/bank, `paidAt` in request window (+ R-a), `attemptN == offerSecrets.code`; ONE_TAP: `requestId` must equal the offer's and no attempt needed. First claim wins (offer must be `open`).
- ONE_TAP [❌ የእኔ አይደለም] → offer `owner_review`, request stays pending (§3j).
- "Customer has no SMS → call owner 📞": text only.

Late SMS (§3m d): when a new payment arrives, the owner-phone runner reads pending requests with attempts. An attempt equal to the new payment's code (window per R-a) → the owner phone writes the same claim batch (owner path in rules).

Round 15 additions (§3q): wrong-entry limit 5/day or 3 in a row (rules-counted); equal codes on open same-amount offers → `owner_review`; Q1 `late` and Q3 downgrade already in part A; offers carry `codeKind` (Q2).

Tests before device: rules emulator for every allow/deny above; JUnit for code/attempt logic. Reads per payment: ≈ 1–3 (bounded `limit`). FCM (O53) stays after Task 6.

**Owner questions before Part B code:** Q1 = R-a (30 min late-SMS limit?) · Q2 = R-b (`codeKind` on offer?) · Q3 = R-g (ONE_TAP → LAST_FOUR switch).

## 3p. Owner decisions — round 14 (2026-10-25, owner + other AI review of the v6 diff)

- **Q1 (late SMS):** a payment fits only if `paidAt ≤ expiresAt` **and** the SMS reached the owner's phone by `expiresAt` (unknown arrival → owner review), and the request is still claimable when matching runs (`now ≤ expiresAt + 2 min`). Otherwise, if it was paid inside a request window → `late` (owner review). After a request ended no late SMS is offered to the employee.
- **Bug #1 (+5 decision race):** while a request's [+5] decision is still open (`expiresAt < now ≤ expiresAt + 2 min`, extensions < 2) and one more +5 would make the payment fit → wait (RETRY until the decision closes): +5 tapped → offered; not tapped → `late`, or private if paid after expiry.
- **Q2:** the offer tells which code to ask (phone/account digits vs reference) — never the digits (part B).
- **Q3:** a new same-amount + same-bank offer turns earlier, still unconfirmed ONE_TAP offers into LAST_FOUR. Once confirmed, never undone.
- **Bug #2:** a failed +5 is never silent: time over / closed → card ends + "ጊዜው አልፏል። ደንበኛው ከፍሎ ከሆነ ለባለቤቱ ይደውሉ 📞"; network failure with time left → card stays, +5 on the card can be tapped again (AI amendment accepted by owner: closing the card at once would send paid customers to the owner for no reason).
- **Delivery (owner rule):** from now on work is delivered as `.diff` only; GitHub is not touched. Payment-related work is reviewed by another AI before delivery. PR #10 closed, remote branch deleted. O77 registered.
- **Open:** reference fallback length (owner proposal: 2 characters) — AI analysis given, owner decision pending.

## 3q. Owner decisions — round 15 (2026-10-25, owner + other AI; final reviewer = this AI)

- **Reference fallback = last 2 characters** (A–Z, 0–9, case ignored; no O≡0 / I≡1), for **every** amount. Phone/account stays 4 digits (0–9). AI first proposed "fallback only < 500 birr"; owner chose all amounts because (1) a payment only fits requests created ≤ 2 min after it, and (2) the wrong-entry limit below caps guessing. AI accepts **on one condition:** the limit is server-counted in part B and ships together with the 2-character code (without it, 2 characters = 1/1,296 per guess is too weak).
- **Wrong-entry limit (part B):** per employee, **5 wrong entries per day or 3 wrong in a row** — whichever comes first. After that every entry of that employee goes to owner review until the next day (a correct entry resets the "in a row" counter, not the daily one). Counted by firestore.rules (attempt docs), never by the phone. Guess chance with 5 tries: 5/1,296 ≈ 0.39 % (reference), 5/10,000 = 0.05 % (phone).
- **Same codes on same-amount payments (AI finding, part B):** two open offers of the same amount + bank can share the same code (2 chars: 1/1,296; 4 digits: 1/10,000 per pair). First-claim-wins would then give one of them to the wrong customer. **Rule:** the owner phone (it knows the secrets) marks every open offer whose code equals another open offer of the same amount + bank as `owner_review` — no employee claim; the employee sees "call the owner 📞".
- How same-amount payments stay unambiguous for the employee (summary): LAST_FOUR whenever 2+ same payments/requests exist (Q3 also downgrades an earlier ONE_TAP) · employee sees amount, bank, time only · the customer's own code picks the payment · equal codes → owner (above) · late SMS → owner (Q1).

## 3r. Part B detailed plan — ⏳ waiting for owner approval (no code) — 2026-10-26

Base: `main` after owner applied v6 final (phone tests passed 2026-10-26: 5-min timer, +5 ×2, airplane mode, Telebirr chip). Rules = §3j + §3k + §3m + §3p + §3q. Nothing from V2.

**Scope decisions (from code facts, not new ideas)**
- **`paymentEvents` and `FirestoreSyncWorker` are NOT touched** (D27: changing the worker is a separate owner-approved task = O3). Part B shares payments through new `offers` docs only. Consequence: the old worker still uploads every payment owner-only (O3/O74 stay open).
- **Daily 20/50 limit gets its own working counter** `businesses/{b}/dailyCounters/offers` (`day`, `count`), +1 per offer in the same transaction. Reason: today's `todayEventCount` never increments (rules deny the update in `sync_queue_service.dart` l.~558) → limits never block; reusing it would also start blocking the old worker's uploads. Limit numbers in rules from `subscriptionTier` (same pattern as `isDailyLimitReached`); the app reads `entitlements.dailyPaymentLimit` for the message only.
- Day = server UTC day (same as existing rules) → resets 03:00 Ethiopian time.

**Firestore (all under `businesses/{b}/`)**
- `offers/{offerId}` — `offerId = sha256(businessId|reference)` (R1). Fields: `amountMinor, bank, paidAt, mode (one_tap|last_four), codeKind (phone|reference), candidateRequestIds[], candidateEmployeeIds[], status (open|claimed|owner_review), claimedRequestId, claimedBy, createdAt`; `payerName` only while `mode == one_tap`. Never phone/account/reference digits. Read: owner, or employee in `candidateEmployeeIds`.
- `offerSecrets/{offerId}` — `{ code }` (4 digits or 2 chars, normalized). Owner-only; rules read it with `get()`.
- `dailyCounters/offers` — owner-only, changed only together with a new offer.
- `entryCounters/{uid}` — `{ day, dayWrong, streak }`; rules-counted wrong entries (§3q).
- `paymentRequests/{id}` gets `attempt1`, `attempt2` (immutable once written), and on success `status: confirmed`, `matchedOfferId`. `confirmed` already frees the slot.

**Owner phone (Kotlin, background, after part A decided ONE_TAP / LAST_FOUR)**
- SQLite v10: `match_candidates` (request ids, ≤10), `offer_id`, `offer_state` (pending|published|limit|owner_review|failed), `publish_attempts`. Migration with `addColumnIfMissing` (O75 pattern).
- `OfferPublisher` — one Firestore transaction per payment: read counter, candidate requests (still pending, still claimable), open offers of same amount+bank (+ their secrets); then:
  1. limit reached → no offer, `offer_state = limit` (owner review);
  2. **equal code** with another open offer of same amount+bank → both `owner_review` (§3q);
  3. **Q3**: an open `one_tap` offer of same amount+bank → becomes `last_four`, `payerName` deleted, candidates merged;
  4. **late-SMS auto-match (§3m d)**: a candidate request already has `attemptN == code` → offer created `claimed` + request `confirmed` in the same transaction (no re-typing);
  5. else create `offer` + `offerSecret` + counter +1.
  Bounded retries (finite backoff, then `failed` → owner review). Runs under the existing match `Mutex`. Logs: counts/enums only.

**Employee phone (Dart)**
- `OfferService`: one listener `offers where candidateEmployeeIds array-contains uid, status == open, limit 10`, only while the employee has an open request; `onError` mandatory; disposed on logout / no open request.
- **ONE_TAP card** (on the matching pending card): payer name + "⚠️ ደንበኛው የከፈለበትን ስም ራሱ ይናገር። ስሙን እርስዎ በፍጹም አይናገሩ።" + [✅ አረጋግጥ] → batch: offer `claimed` + request `confirmed`; [❌ የእኔ አይደለም] → offer `owner_review`, request stays pending.
- **LAST_FOUR card**: amount, bank, time only + "ለማጽደቅ የደንበኛውን ስልክ/አካውንት የመጨረሻ 4 ቁጥሮች ያስገቡ (0–9)" (numeric keypad) or, for `codeKind = reference`, "የክፍያ ቁጥሩን (Reference) የመጨረሻ 2 ፊደላት/ቁጥሮች ያስገቡ"; tries left; [📞 ደንበኛው SMS የለውም → ለባለቤቱ ይደውሉ] (`tel:` via existing `url_launcher`).
  - **Step 1 (A2):** write `attemptN` on own request + `entryCounters/{uid}` +1 (`dayWrong`, `streak`) in one batch. Rules deny when `dayWrong ≥ 5` or `streak ≥ 3` or both attempts used → "call the owner 📞".
  - **Step 2:** try a claim batch on each open offer it can see with same amount+bank: offer `open → claimed` + request `pending → confirmed` + counter `dayWrong −1, streak = 0`. Rules check `attemptN == offerSecrets.code`, request in `candidateRequestIds`, same employee, `request.time ≤ expiresAt + 2 min`. No hit → attempt kept; the owner-phone step 4 auto-matches a late SMS.
- Normalization identical to `PaymentMatcher.normalizeEntry` (Dart copy + shared test vectors).
- **UI clarity (owner request 2026-10-26):** the 5-min dialog's first line shows `#<queue> · <amount> ብር · <bank> (<note>)`, note cut to one line.

**Rules guarantees (emulator tests for each allow + deny)**
First claim wins (offer must be `open`) · claim only with the right code / right ONE_TAP request · an employee can never read secrets, other employees' offers, digits or references · attempts immutable, max 2 per request · wrong-entry limit server-counted · counter only +1 with a new offer, reset only on a new day · Q3 switch and employee confirm cannot both win (transaction) · `owner_review` is terminal for employees.

**Tests:** JUnit (publisher decisions, equal-code, Q3, auto-match), rules emulator (every rule above), Dart model/normalization tests (owner runs `flutter test`). **Reads per payment:** ≈ 2–6, all bounded.

**Not in Part B:** owner review screen (Task 7), FCM (O53), stopping the old full upload (O3), CBE, O77.

**Plan revision after independent review (2026-10-26, OpenAI model; 4 BLOCKER + 3 SHOULD-FIX, all accepted) — supersedes the lines above where they differ**
- **R1 Counters carry operation identity.** `entryCounters/{uid}` gets `last = "<requestId>:<n>"`, `lastDay`; a request's `attemptN` write is allowed only if the same batch sets `last` to exactly that attempt and raises `dayWrong`/`streak` by 1 → one increment can never cover two attempts. `dailyCounters/offers` gets `lastOfferId`; an offer create needs `getAfter(counter).lastOfferId == offerId` and `count == before + 1` (or `1` on a new day). Delete denied; create only with first values; no standalone refund.
- **R2 Wrong-entry settlement:** a successful employee claim may refund exactly one: `dayWrong − 1` only if the attempt's day (`attemptNAt`) is today, `streak = 0` only if that attempt is the latest one (`last`). Owner auto-match of a late SMS does not refund (stays counted; rare, conservative). New day → `dayWrong = 1, streak = 1` with the first attempt. Locked = `dayWrong ≥ 5` or `streak ≥ 3` → denied until the next day.
- **R3 No queries inside transactions:** per amount+bank one owner-only index doc `offerIndex/{amountMinor}_{bank}` lists recent offer ids (≤ 10, last 20 min). The publish transaction reads it **by id**, then each listed offer + secret by id, decides, and rewrites the index → Firestore serializes competing publishers (also two owner devices). > 10 recent same offers → fail closed (owner review). Worst case ≈ 33 reads per payment (counter 1 + index 1 + 10 offers + 10 secrets + own offer 1 + ≤ 10 requests); typical 4–6.
- **R4 Idempotent publication:** the transaction first reads its own `offers/{offerId}`; if it exists → only record the outcome in SQLite (no counter, no overwrite, no review change). Offer + secret + counter (+ auto-claim) always in one transaction. Tests: lost acknowledgement, app killed before SQLite update.
- **R5 No candidate merging:** on Q3 the older offer keeps/recomputes its **own** candidates with the same window rule (`PaymentMatcher.candidatesFor`); claims need the request in that offer's `candidateRequestIds` and the employee still active (`isActiveEmployee`).
- **R6 Equal codes:** the check includes `owner_review` offers in the index window, not only `open` → A, B, C with one code all go to owner review; already claimed offers untouched.
- **R7 Listener completeness:** `offers where candidateEmployeeIds array-contains uid and createdAt ≥ now − 20 min, orderBy createdAt, limit 10` (no status filter: the card shows open → enter code, owner_review → "📞 call owner", claimed → done). 10 results = possible overflow → card says "call owner" (fail closed).
- **Rules budget:** employee claim batch ≈ 6–8 distinct `get`/`getAfter` docs (limit 20) — measured in the emulator tests.
- **Second review (same day): 1 BLOCKER + 2 SHOULD-FIX, accepted:**
  - **R8 Refund identity:** counter field `settled = "<requestId>:<n>:<offerId>"`. A refund is allowed only if the same batch moves that request `pending → confirmed` (`matchedOfferId == offerId`) and that offer `open → claimed` (`claimedRequestId == requestId`), the attempt equals the secret, `attemptNAt` is today; `last` stays unchanged; `streak = 0` only when `settled` names the attempt in `last`. A second refund for the same claim is impossible (the offer is no longer `open`).
  - **R9 Overflow quarantine:** if the index already holds 10 recent offers, the new payment → owner review and the index gets `overflowUntil = now + 20 min`; until then every new same amount+bank payment → owner review (nothing is published without a complete equal-code check).
  - **R10 Listener cutoff refresh:** the employee listener re-subscribes with a fresh `now − 20 min` cutoff every 5 min and whenever a request is created or ends; overflow is judged only on offers younger than 20 min.
  - Rules tests also check the **10 access calls per single-document operation** limit, not only 20 per batch.

## 7b. Part A v6 — what was built (2026-10-25, not phone-tested)

- v5 diff committed unchanged (`0be80a2`), then v6 on top (same branch).
- **Matcher** (`PaymentMatcher.kt`): name matching, 10-min freshness, MATCHED/SUGGESTED/CONFLICT removed → `ONE_TAP` / `LAST_FOUR` / `NO_CANDIDATE` / `INELIGIBLE`; window `[createdAt − 2 min, createdAt + 5 min × (1 + extensions)]`; `verificationCode()` / `normalizeEntry()` / `entryMatches()` per §3m b/c.
- **Runner**: reads accepted-employee count (`connections`, limit 2; unknown → LAST_FOUR), request `extensions`, earlier offers from SQLite; incomplete list → owner review. Still writes nothing to Firestore.
- **SQLite**: statuses `one_tap` / `last_four` (no schema change, still v9); `getRecentOfferKeys()`.
- **Rules**: request life `createdAt + 5 min × (1 + extensions)`; employee +5 only `extensions` 0→1→2, ≤ 2 min after expiry; slot frees 2 min after expiry or when not pending; create cannot carry `extensions`.
- **Employee app**: one clock (`PendingPayment`), dialog with owner's exact text and only [+5 ደቂቃ ጨምር]/[ጥያቄውን ሰርዝ]; at the cap only cancel; +5 counts only after the server accepts it; card shows time left; bank chips = allowed ∩ capturable (`telebirr`), auto-selected when only one; note hint "ማስታወሻ ለባለቤቱ (አማራጭ)".
- ✅ Verified: JUnit 28/28 (kotlinc + JVM, no Gradle); rules emulator 38/38; Dart files parse (`dart format --output=none`).
- **Round 14 (same day):** Q1 `late` outcome + `MATCH_LATE`; AWAIT_EXTENSION (bounded, ≤ 6 checks); Q3 `downgradeOneTapOffers` (before saving, fail closed); one matching run at a time (`Mutex`; WORK_NOW and WORK_LATER can overlap); expiry checked with fresh server time; +5 returns a typed result (extended / closed / failed); slot pick by real expiry; restore during the 2-min grace; rules: `extensions is int`.
- Reviews by another AI (OpenAI model): 4 rounds; all BLOCKER/SHOULD-FIX accepted and fixed (list in PROGRESS row 2026-10-25).
- ✅ Verified after round 14: JUnit 36/36; rules emulator 38/38; Dart files parse.
- **Round 15:** `PaymentMatcher.verificationCode` / `normalizeEntry`: PHONE_OR_ACCOUNT 4 digits, REFERENCE 2 characters (`CodeKind.length`). ✅ JUnit 37/37.
- 📋 Not run: flutter analyze/test (Rule 14), Gradle/Kotlin Android compile of runner/DB, device, rules/index deploy.

## 7c. Part B1 — what was built (2026-10-26, not phone-tested)

Owner approved §3r (incl. R1–R10) and all 3 questions on 2026-10-26 ("በሙሉ ተስማምቻለሁ"): day = UTC day (03:00 EAT, same as existing rules); late owner auto-match does not refund a wrong entry; delivery in two diffs B1 → B2.

- **Owner phone:** `OfferPlanner.kt` (pure decisions, JUnit) + `OfferPublisher.kt` (one Firestore transaction per ONE_TAP / LAST_FOUR row, reads by id only): offer + owner-only secret + daily counter + `offerIndex`; Q3 downgrade, equal-code → owner review (incl. earlier review offers), overflow quarantine, idempotent retry (existing offer = done), UTC-midnight guard, denied → Q3 safety pass + `denied` (owner review), bounded retries → `failed`.
- **SQLite v10:** `match_candidates`, `match_paid_at`, `offer_id`, `offer_state`, `offer_attempts`, `offer_next_at`; part-A rows from before v10 → `late` (never published).
- **Runner/worker:** part A saves candidates + payment time; > 10 candidates → owner review; publisher runs under the same match lock; publish retries share the worker schedule.
- **Rules:** `offers` (owner create/update only, strict fields, payer name only on open ONE_TAP, owner may only downgrade / send to review), `offerSecrets` (owner-only, 4 digits or 2 upper-case chars, immutable), `dailyCounters/offers` (+1 bound to exactly one new offer, new UTC day → 1, ≤ 20 / 50 from `subscriptionTier` + `premiumExpiresAt` like `Entitlements.fromBusinessMap`), `offerIndex` (owner-only, ≤ 10 entries). Employees: no access yet (B2).
- **Moved to B2 (needs employee attempts):** late-SMS auto-match (§3m d), employee read/claim, wrong-entry counter, UI, dialog first line.
- **Note:** the existing `isDailyLimitReached()` for `paymentEvents` ignores `premiumExpiresAt`; not changed (old upload path, O3).
- **Review round 2 (Claude, 2026-10-26, code reading only):** the 6 round-1 fixes checked and accepted — quarantine refresh (`overflowUntil = max(old, now + window)`), denied → safety downgrade, else bounded retry, save failure → `failed` → worker retry, R4 read before the age cut-off (`reconcileOld`), worker schedule from run start, near-midnight retry on the next day. One change: publish retries now cover the ~20-min claim window (10 attempts, backoff capped at 2 min, ≈ 14 min) instead of 4 attempts in ≈ 2 min, so a short network drop no longer sends a payment to owner review. **Open before B2 (owner decision):** `offerId = sha256(businessId|reference)` has no secret; once employees can read offers, a 10-character Telebirr reference can be guessed offline from the id → keyed id (HMAC, owner-only key) needed before B2 opens employee reads → **owner decision 2026-10-26: not in V1, registered as O78 (V2, revisit if reference-code offers appear).** Not run: JUnit/rules emulator after this change, flutter, Gradle, device.

## 7d. Part B2-1 — what was built (2026-10-26, not run, not phone-tested)

Owner approved the B2 plan (B2-1 server + owner phone, then B2-2 employee UI) on 2026-10-26, with two points: ❌ on ONE_TAP never touches the request (stays pending); entry +1 / claim refund −1 exactly as R8, within the rules access-call limits. Owner order: **no test run by the AI** (kotlinc, emulator, flutter, Gradle) — tests are written in the diff; the owner runs them elsewhere.

- **Rules — employee read:** `offers` get/list only when the caller is in `candidateEmployeeIds` (list `limit ≤ 10`); `offerSecrets`, `dailyCounters`, `offerIndex` stay owner-only. Index `offers (candidateEmployeeIds CONTAINS, createdAt DESC)` for the B2-2 listener.
- **Rules — step 1 entry:** `attempt1` then `attempt2` (4 digits or 2 upper-case chars, written once, own pending request, live = expiry + 2 min, still-active employee) only in the same commit as `entryCounters/{uid}` +1 (`dayWrong`, `streak`; new UTC day → 1/1; locked at `dayWrong ≥ 5` or `streak ≥ 3`). R1 identity = `lastRequestId` + `lastN` (two fields instead of one `"<requestId>:<n>"` string, so the rules never parse ids); the counter rule checks that exactly that entry is written in the same commit.
- **Rules — step 2 claim:** offer `open → claimed` (`claimedRequestId`, `claimedBy`, `claimedAt`) + request `pending → confirmed` (`matchedOfferId`, `matchedAt`) in one commit; request in the offer's candidates, same employee, same amount + bank, live, still-active employee. LAST_FOUR: an entry equals the secret and the same commit refunds exactly one (R8: `settledOfferId` = offer; `dayWrong − 1` only for an entry made today; `streak = 0` only if it is the latest entry). ONE_TAP: single candidate, no code, no counter change.
- **Rules — ONE_TAP ❌:** offer → `owner_review` (`reviewReason = not_mine`, payer name removed); the request is not touched.
- **Owner phone — late SMS (§3m d):** `OfferPlanner` claims the offer at publish time for the one still-claimable candidate whose earlier entry equals the code (no refund, R2); two such → `owner_review` (`ambiguous`); equal code with another offer wins (review, no auto-match). `OfferPublisher` reads `attempt1/2`, writes the claimed offer + confirms the request in the same transaction (aborts on an inconsistent plan → bounded retry). Rules re-check entry = secret and that the request's employee is still active; otherwise the publish is denied → owner review.
- **Access calls (by reading the rules, not measured):** employee claim offer rule ≤ 7 docs, batch ≤ 9; entry batch ≤ 5; owner auto-claim offer rule ≤ 9 (limit 10 per operation, 20 per batch).
- **Review round 1 (other AI, gpt-6.1-sol, 2026-10-26, money/fraud only):** BLOCKER accepted — a removed employee could still write an entry and be auto-matched → entries and owner auto-claim now require the request's employee to be active. SHOULD-FIX accepted — tests for one counter step covering two entries, two offers on one request, one offer on two requests. Not taken: reading connections inside the publish transaction (extra reads per payment); the rare case "removed after a correct entry, then the SMS" is denied by the rules → owner review (fail closed, nothing lost).
- **Review round 2 (gpt-6-astra, 2026-10-26, owner asked for the larger model on money work):** BLOCKER accepted — an open offer with the same code stayed claimable when the new payment was NOT offered (daily limit denied, late, overflow, near-midnight wait) → this customer's code could claim the other payment. Fix: `OfferPlanner` sends equal-code open offers to owner review in every outcome that has a code; the denied safety pass now reads secrets and does the same. SHOULD-FIX accepted — test with two ONE_TAP offers on one request (no counter in the batch). Not taken: rules forcing the request to stay pending in the ❌ batch — the employee may cancel his own request at any time anyway, so it adds no protection; the app never touches the request on ❌. Access calls counted by the reviewer (reading only): entry 3/4, LAST_FOUR claim 5/7, ONE_TAP 3/5, reject 3/3, auto-claim 5/6 (limits 10/20).
- **Tests written, not run (owner order):** `OfferPlannerTest.kt` +12 (auto-match, ambiguous, equal-code wins, cancelled request, reference code); `offers-rules.test.cjs` +12 B2 tests, and the B1 isolation test changed (a listed employee may now read the offer). `node --check` syntax only.
- **Not in B2-1:** employee UI/listener/normalization (B2-2), owner review screen (Task 7), FCM, O3, CBE, O77.

## 7e. Part B2-2 — employee phone (2026-10-26, not run, not phone-tested)

Owner (2026-10-26): continue with B2-2 under all rules; money/critical reviews by the larger model (gpt-6-astra), small ones by smaller models; the AI runs no tests.

- **`lib/models/offer.dart`:** employee-readable offer (no digits); malformed → null (never claimable). `Offer.normalizeEntry` = copy of `PaymentMatcher.normalizeEntry` (4 ASCII digits / 2 ASCII letters-digits upper-cased, trim).
- **`lib/services/offer_service.dart`:** one listener (`candidateEmployeeIds array-contains uid`, `createdAt ≥ now − 20 min`, newest first, limit 10) only while a request is open; refresh every 5 min and on request-set change (R10); stopped in background, on dispose and when nothing is open; on error: no cards, retry after 1 min, at most 3 times per request set. Entry = transaction (request `attemptN` + `entryCounters` mirror of the rules); claim = transaction per open LAST_FOUR offer, tries entry 2 then 1 (the rules decide the refund values); ONE_TAP ✅ (no counter) and ❌ (offer only — the request is never touched). `readEntries` = one server read so a reopened dialog retries a saved entry instead of spending a new one.
- **`offer_dialog.dart`:** ONE_TAP and LAST_FOUR dialogs follow the service live (a Q3 downgrade hides the name at once; review / vanished / possible overflow → "call the owner"); auto-match while open closes it as confirmed; both code kinds present → the employee picks; first line `#1 · 500 ብር · ቴሌብር (ጫማ)` also on the 5-min dialog.
- **Card:** `💰 ክፍያ ደርሷል · ያረጋግጡ` (open) or `📞 ለባለቤቱ ይደውሉ` (owner review / 10 results); 📞 opens `tel:` with the owner's number from the invitation.
- **Confirmed by the server** (claim, ✅ or auto-match seen by the listener) → card closes, history gets one entry (direct insert: the legacy local limit is not re-judged; reference shown as "—", never sent to employees).
- **Review (gpt-6-astra, 2026-10-26):** BLOCKER accepted — dialogs used a stale snapshot (name stayed after Q3) → dialogs follow live data. BLOCKER accepted — close/reopen after a failed claim spent a new entry → reconcile read on open and after an unclear entry failure; retry claims first. SHOULD-FIX accepted — mixed code kinds, history drop, listener error timing/retry bound. NIT not taken — Unicode-trim parity: the field accepts only `[0-9]` / `[A-Za-z0-9]`, so such input cannot reach it.
- **Tests written, not run:** `test/task6_offer_test.dart` (normalization vectors shared with Kotlin, offer parsing, counter mirror incl. R8, card hint, first line). Dialog/listener behaviour needs the owner's phone test.
- **Found, not fixed (registered):** O79 demo long-press confirm still on the employee card; O80 stale header status of this file.
- **O79 + O80 done in code (2026-10-26, owner: "do what must be done, then tell me"):** long-press demo confirm removed from the employee card (`onDemoConfirm`, `_confirmPayment`, `_confirming`); the only way to show "ተረጋግጧል" is now a server-confirmed claim. Header status line above corrected. Not run, not phone-tested.

## 7f. First owner phone test of Part B — findings + HANDOFF (2026-10-27)

- **Applied by owner:** all diffs up to O79/O80, pushed to `main` (`85573b7` = identical to the AI's code). Rules + indexes deployed (Console: `offers`, `paymentRequests` indexes Enabled).
- **Found 1 — two shops:** the employee had accepted an invitation of the owner's 2nd business doc; requests went to the other shop → never matched (Rule 18, by design). Owner re-invited in "Ab shop" → requests now land in the right shop.
- **Found 2 — phone date wrong:** Telebirr SMS said 26/10 12:13:59, the owner phone said 27/10 12:14:08 → bank time 24 h off arrival → `BankEventTime` SUSPECT → owner review, no offer (owner rule 2026-10-23 works as designed). Owner fixed date/time → **payment reached the employee** (first end-to-end success, 2026-10-27).
- **Open A — DELAY (owner: customer waits too long):** suspected cause (code read, NOT proven): `PaymentMatchWorker` is a plain OneTimeWork (no `setExpedited`, unlike `FirestoreSyncWorker`), so Android/WorkManager may defer it (Tecno/Infinix battery savers). Owner log showed no `PaybirrMatch`/`PaybirrOffer` line for 5 min after capture. Other time costs per run: forced ID-token refresh (`serverOffsetMs`), requests query, employee-count query, then one publish transaction. Next AI: measure with logcat timestamps first, then propose a fix to the owner (e.g. expedited match work).
- **Open B — no pop-up (owner):** the employee sees only the card button `💰 ክፍያ ደርሷል · ያረጋግጡ`; the owner wants the offer dialog to open by itself when an offer arrives. UX change → owner approval of the exact behaviour first.
- **Open C — other UI issues:** owner noticed several; not yet listed. Register them (QUICK/SIDE) before fixing.
- **Not yet tested on phone:** see PROGRESS row 2026-10-27.

## 7g. Open A (delay) + Open B (auto pop-up) — what was built (2026-10-27, not run, not phone-tested)

- **Owner decision 2026-10-27:** skip the logcat measurement (causes confirmed in code by this AI and the owner's lead reviewer); build F1 + F2 + F3/F4 + pop-up in one diff; sound may wait (→ O82); FCM is V2 (→ O81). Reviewed by gpt-6-astra; this AI is the final approver.
- **Causes found in code:** (A1) SMS before the request → one recheck only after 150 s (`RECHECK_DELAY_MS`); (A2) `PaymentMatchWorker` not expedited (sync worker is); (A3) `serverOffsetMs()` = forced `getIdToken(true)` twice per run (runner + `OfferPublisher`), server reads one after another.
- **F1** `PaymentMatchWorker.kt`: immediate run (`WORK_NOW`) expedited, `RUN_AS_NON_EXPEDITED_WORK_REQUEST` when out of quota; delayed rechecks stay normal (WorkManager forbids delayed expedited). `getForegroundInfo()` (needed below Android 12) copied from `FirestoreSyncWorker` (same silent channel, own id 4712), in try/catch; the channel must exist; on failure a normal run is queued and the attempt ends with a `CancellationException` (an ordinary exception there is uncaught inside WorkManager 2.9.1 → process crash). `FirestoreSyncWorker.SYNC_NOTIFICATION_CHANNEL_ID` private → internal (only change there).
- **F2** `PaymentMatcher.NO_CANDIDATE_RECHECKS_MS` = 15/30/60/90/135 s after `paidAt` (server frame); `nextNoCandidateRecheck` picks the next step more than 2 s after the query start (a fresh clock reading may be ~1 s early — never the same step twice); last query ≥ 13 s after the last legal request; `MAX_ATTEMPTS` 2 → 8 (5 steps + 2 spare; the time window is the real bound). Worst wait when the request comes after the SMS: ~150 s → ~15–45 s (phone awake). Extra Firestore reads: ≤ 10 per unmatched payment.
- **F3** `PaymentMatchRunner.serverOffsetMs`: one forced token refresh reused 5 min as a (server ms, `elapsedRealtime`) pair per uid (`ServerClockSample`) — a phone date/time change cannot skew it; reboot/new process measures again; user check stays on every call.
- **F4** request query + employee count run in parallel (`coroutineScope`/`async`); failure semantics unchanged (request read failure/timeout → run failed, rows undecided; count unknown → never ONE_TAP).
- **Pop-up** `employee_home_tab.dart` + `offer_dialog.dart` `autoOpenTarget`: a new open offer (ONE_TAP or LAST_FOUR) for an open request opens the same dialog by itself, once per offer id (kept for the whole app session, also across tab switches); only foreground, Home tab route on top, no other offer/wait dialog, clock not held; never for owner review / claimed / possible overflow; the pop-up path never calls the owner (`_openOffer(auto: true)`). Short `HapticFeedback.vibrate()`; no sound (O82). Missed while another dialog was open → opens on the next 1-s tick after it closes.
- **gpt-6-astra review (6 findings) — final decision by this AI:** ✅ accepted 1 (rethrow from `getForegroundInfo` crashes — verified in WorkManager 2.9.1 source `CoroutineWorker.getForegroundInfoAsync`: `scope.launch` on a bare `Job()`), ✅ 2 (extra attempt from a clock re-reading could end the window at ~90 s → tolerance + spare attempts), ✅ 3 (fallback notification on a missing channel → removed, channel checked), ✅ 4 (once-per-offer reset on tab switch → session-wide set), ✅ 5 (expiry between the two hint checks could auto-call the owner → `auto` mode). ❌ rejected 6 (vibration must follow the app switch): the switch is not saved and read nowhere (`shared_sound_settings_card.dart` widget state, default ON), so there is nothing to follow; vibration follows the phone's touch-vibration setting; wiring the switch = O82. Same crash path in `FirestoreSyncWorker.getForegroundInfo` (no try/catch) → O84, not touched.
- **Cleanup:** `owner-log.txt` (added in `bddbb2c`, a PaybirrNativeDB-only logcat) removed from the repo.
- **Tests written, NOT run (owner order):** `PaymentMatcherTest.kt` (+5 F2), new `ServerClockSampleTest.kt` (4), `test/task6_offer_test.dart` (+3 auto pop-up).
- **Limits:** delayed rechecks are still normal WorkManager jobs — with the owner phone in Doze they can be late; dependable 1–2 s in every case needs push (O81, V2). Pop-up only while the employee is on the Home tab (O83).
- **Owner phone tests:** see PROGRESS row 2026-10-27 (delay fix).

## 7h. Owner phone test of §7g + 6 fixes (2026-10-28, not run, not phone-tested)

- **Owner test 2026-10-28:** delay + pop-up diff applied; tests 1–6 basically work. Owner + lead reviewer listed 6 problems; this AI = final approver (accept / improve / reject).
- **1a card overflow:** `employee_home_tab.dart` AnimatedList height 178 → 216; `pending_payment_card.dart`: status row + offer button pushed to the card bottom (`Spacer`), bigger offer button padding.
- **1b keyboard overflow:** `offer_dialog.dart` both dialogs' `content` in `SingleChildScrollView`.
- **2 LAST_FOUR speed (improved):** `OfferService.claimOrder` — the entry just written is claimed first (1 transaction for a first entry instead of 2); the other entry is **kept as fallback**, not removed (the rules settle attempt2 when both entries equal the code; dropping it could refuse a correct code).
- **3 confirmation:** blue (`AppColors.blue`) SnackBar `✅ የ 600 ብር ክፍያ ተረጋግጧል!` in `_applyServerConfirm` → once per request for ONE_TAP, LAST_FOUR and late-SMS auto-match. Payer name before the code stays hidden (unchanged). Name/receipt/account after a LAST_FOUR claim: not small (rules + owner-side write + privacy) → **O85**, not built.
- **4 ❌ not mine:** `Offer.reviewReason` read; `offerHintFor` ignores own `not_mine` review (card keeps waiting); other review reasons or a missing reason → call owner (fail closed).
- **5 tries used up (improved after review):** after both entries are wrong (or locked today) the card shows `📞 ለባለቤቱ ይደውሉ` — tied to the **offer ids already tried**, so a NEW offer opens again (saved entries may fit it; gpt-6-astra race finding, accepted). Memory only: after an app restart the dialog re-checks the server and marks it again (review finding 2 rejected: no money risk, persisting = extra storage/reads).
- **6 speed:** `NO_CANDIDATE_RECHECKS_MS` = 5/15/30/60/90/135 s (`MAX_ATTEMPTS` follows: 9).
- **Tests written, NOT run (owner order):** `PaymentMatcherTest.kt` (5 s step), `test/task6_offer_test.dart` (+6: reviewReason, not_mine, tries used up, new offer reopens, claim order).
- **Review:** gpt-6-astra (chosen by this AI: found a real crash in §7g). 2 findings: 1 accepted (above), 1 rejected with reason (above). No blocker in the claim order / refund change.

## 7i. Owner phone test 2026-10-28 (13 points) + other AI's 9-point list → fixes (2026-10-29, not run, not phone-tested)

- **Root cause of "call owner" everywhere:** the owner tests with ONE phone → every payment has the same last 4 digits; the equal-code rule (§3q) looked at every offer of the last 20 min, even when its requests were cancelled/confirmed/expired.
- **Planner (other AI pt 1, accepted):** an earlier offer competes only while open/owner review AND one of its requests is still pending and live (`OfferPlanner.isActive`); `OfferPublisher` reads those requests in the transaction (≤ 10 extra reads; unread → live, fail closed; missing → not live). Used for equal-code review, Q3 downgrade, the ONE_TAP decision and the safety pass.
- **P1 (owner-approved):** equal PHONE/account digits → normal LAST_FOUR (no owner review); equal 2-char REFERENCE codes still → review. Live same-code offer → no auto-claim (offer stays open).
- **Verification failed (pt 2, improved):** both tries wrong / locked today / offer in owner review (not `not_mine`) → `PendingPayment.verificationFailedAt`: no timer, no +5, no wait dialog, card "⚠️ ማረጋገጥ አልተቻለም" + 📞; server request cancelled at once; card leaves after **5 min** (3 min rejected: may vanish during the call) or on ✕ (no Undo). `mayOverflow` stays a temporary call-owner hint (making it terminal would cancel every request in a busy shop → O89).
- **Lock (pt 9, accepted over AI's earlier P6):** requests and ONE_TAP stay allowed; LAST_FOUR while locked → no code box, request fails. Lock = counter read in parallel when the dialog opens (authoritative; clears a stale cache), entry result, or a wrong entry whose counter reached the lock; a successful claim clears the cache.
- **Offline cancel (pt 6, improved):** card leaves the queue (Undo kept); cancel intent saved on the phone BEFORE the server call (ids only, max 10, process-wide), retried every 15 s and after restart; restore skips it; dropped when cancelled/closed/other account/past expiry + grace. `PaymentRequestService.cancelRequest` = cancelled/closed/failed.
- **Speed (pt 7, improved):** rechecks 2,4,6,8,10,13,16,20,25,30,45,60,90,135 s (tolerance 1.5 s); the worker waits in-process for rechecks ≤ 4 s away (budget 40 s) instead of a detached coroutine. 4-digit dialog: typing allowed while the request is read; confirm animation 900 → 400 ms.
- **UX (pts 3, 4, 5):** card label `🔒 ያልተረጋገጠ · ለማረጋገጥ ይጫኑ` (orange.shade800); fake phone removed, empty phone/'—' reference rows hidden; owner-verification dialog once per shop+owner per session, "No" returns silently (amount kept).
- **Review (gpt-6-astra; gpt-6.1-sol stalled on a platform error):** accepted 2 — stale lock cache after a refund; cancel intent not durable / tab-rebuild race. Rejected 2 — (a) "equal last-4 ≠ same payer → keep review": any live same-amount request is already a candidate of every same-amount payment, so P1 adds no new fraud path; worst case swaps which of two real, equal payments confirms which request (money total unchanged); (b) "matcher still prefers LAST_FOUR for ~29 min after a same-amount payment": safe side (asks 4 digits), changing the matcher is riskier than the benefit.
- **Tests written, NOT run (owner order):** `OfferPlannerTest.kt` (+9, 7 updated for P1), `PaymentMatcherTest.kt` (steps), `test/task6_offer_test.dart` (+2, 2 updated).
- **Registered:** O86 Firestore never deletes (TTL), O87 employee confirmed list in memory only + fake More-page fallbacks, O88 hardcoded limits, O89 mayOverflow in busy shops. Bank Remote Config = existing Task 9.

## 7j. Owner phone test 2026-10-30 of §7i — 5 points (2026-10-30, not run, not phone-tested)

- **1 ONE_TAP after a confirmed payment (accepted):** `getRecentOfferKeys` / `downgradeOneTapOffers` (SQLite) only count offers still on the phone (`offer_state` null or retry — `PaymentMatcher.isLocalOnlyOffer`). Published offers are judged by `OfferPlanner` in the server transaction (active only while a request is pending), so a confirmed/cancelled/expired earlier payment no longer forces LAST_FOUR for 29 min.
- **2 Payment before request (accepted):** rechecks count from when the SMS reached the owner phone (`max(paidAt, arrival)`), every 3 s for 30 s, then 45/60/90 s; end unchanged (paidAt + 2 min + 15 s). Worker waits in-process ≤ 5 s, budget 35 s.
- **3 Wrong 4 digits faster (improved):** an offer already tried with the earlier entry is tried with the new entry only (1 transaction); a NEW offer that appeared since still gets both entries (the old entry may fit it — the other AI's "new entry only" would miss that). Code box hidden while the lock cache says locked.
- **4 Offline cancel (accepted):** card stays as "⏳ በመሰረዝ ላይ · ኢንተርኔት ያረጋግጡ" (spinner, no timer/+5/✕) until the queued cancel reaches the server (retry on connectivity change, every 5 s while shown, after restart) or the request is past expiry + grace; owner's SnackBar text.
- **5 Employee confirmed list:** owner: do it in **Task 10** → details added to **O87** (storage per uid+shop with 7/14-day entitlement, 0.5 s skeleton delay, 'ደንበኛ' name refresh).
- **Banks (owner question):** matching, offers, claims, rules, pop-up, lock and cancel are bank-independent (bank is a field; rules already accept telebirr/cbe/awash/dashen/boa). Per new bank only: sender id, SMS parser (amount, reference, payer number, received vs sent), optional bank-time format, `capturableBanks`. Needs real SMS samples per bank; Task 9 (Remote Config) makes parsers updatable without an app release.
- **Tests written, NOT run:** `PaymentMatcherTest.kt` (recheck anchor/end, local-only offers, ONE_TAP after confirm).

## 7k. Owner phone test of §7j → 6 points + owner decisions (2026-10-31, not run, not phone-tested)

**Owner decisions 2026-10-31 (change earlier decisions):**
- **§3j changed (names):** a payer name may now appear in LAST_FOUR — but **only the FIRST name, only when 2+ open payments of the same amount + bank exist for the employee's request** (list to tell them apart), and **after the claim** (his confirmed list). Never for a single payment. The name never sits in the offer: owner-written `offerHints/{offerId}` {firstName ≤ 20, letters only, first word of the SMS-parsed sender — never the contact name/notification title}; rules let a named employee read it only while the offer is open with `showNames: true` (set by the owner phone, only on, never off) or after HE claimed it.
- **§3m d / R2 changed (late SMS):** an entry typed before the SMS no longer claims on publish. 1 such request → normal OPEN + LAST_FOUR offer; the employee confirms with [✅ አረጋግጥ] and the number he already typed is reused (no new try). 2+ such requests → owner review (ambiguous, fail closed). Rules `isOwnerAutoClaim` kept (an older owner APK still uses it).
- **P1 kept:** equal phone digits stay LAST_FOUR (no switch to the reference): with the chosen payment tried first the right customer is confirmed; the same amount + bank means the money total is right either way.
- **Wrong-number limits unchanged and server-side:** 2 entries per request, 5 wrong a UTC day or 3 in a row → locked until 03:00 EAT. Re-checking an already-typed number on a NEW payment costs nothing (no new information for a guesser).
- **"Closed without verifying" record:** not now — with the owner review page (Task 7).
- **O90** (calculator) → V2.

**What was built (📋 written, not run):**
1. `OfferPlanner.kt`: no claimed plan any more; hit → LAST_FOUR (never ONE_TAP); `showNames` list; `firstNameHint()` (first word, letters/marks/'-./’ only — any digit of any script, `*` masks → nothing sent).
2. `OfferPublisher.kt`: after the money transaction, writes the hint and then `showNames` (each offer alone; bounded wait at the end of the run; failure = name not shown). Lost-ack retry (ALREADY_PUBLISHED) also writes the hint.
3. `firestore.rules`: owner update may add `showNames: true` (never off); new `offerHints` (create once by owner, open/claimed offer, ≤ 20, no ASCII digit; get only as above; no list/update/delete); LAST_FOUR claim may name `claimedEntry` (1/2) and then only that entry may equal the code (review finding 1); without it (older app) the old rule applies; ONE_TAP claims may not carry it. Offer create rule unchanged → old/new APKs publish with old or new rules.
4. Employee dialog (`offer_dialog.dart`): 1 open payment → code box; 2+ → list `#n · 👤 first name/ደንበኛ · time · [አረጋግጥ]` + [📞] [ዝጋ]; code box: "⚠️ not verified yet", (name if 2+), paid time, instruction, field, [ዝጋ] [✅ አረጋግጥ]. Typed number → chosen payment first, then the others (same request/kind) — one number = at most one try; a number already saved → reused; a number every open payment refused → message, nothing sent. Opening never claims. Network failure → [🔁 ድጋሚ] with the same number. Lock → lock text + [📞] [ዝጋ] only. [ዝጋ]/Back with an open payment → strong warning ("ካላረጋገጡት እንዳልተከፈለ ይቆጠራል … እቃ አይስጡ") [ሳላረጋግጥ ዝጋ] [ተመልሼ ላረጋግጥ] (also ONE_TAP Back).
5. `employee_home_tab.dart`: ✕ → card stays "⏳ በመሰረዝ ላይ…", 2 s [መልስ], intent saved at once, server after Undo; offline → "· ኢንተርኔት ያረጋግጡ"; server says CONFIRMED (claim won) → blue ✅ + listed, never "cancelled"; also after a restart without a card. [ጥያቄውን ሰርዝ] same path. No pop-up while cancelling; payments seen in an open dialog do not pop it again. Locked employee: ≥ `Offer.oneTapBelowAmountMinor` (= Kotlin 50,000) blocked (unknown lock = blocked), same amount + bank second request blocked, else warning. Confirmed list: first name via `offerHints` after the claim; cleared when another account signs in.

**External review (gpt-6-astra, once, covers 10-30 + this):** 8 findings. Accepted + fixed: 1 claim bound to the typed entry (`claimedEntry`), 2 confirmed request found by a cancel retry after restart (now shown + listed; expired intents checked once before dropping), 4 hint after a lost-ack/fast claim, 5 claim landing while the close warning is open (pop the warning first), 6 UTC day change → denial is retried, not remembered as wrong, 7 Undo vs. retry race (stale intent dropped when its card is live). Partly: 3 history only in memory → now cleared on account change; durable per uid + shop stays O87 / Task 10. Not now: 8 receipt + masked account after approval → O85 (needs a claimer-only doc; masked account contains the 4 digits). Idea "longer reference suffix" → owner decision (§3m), not changed.

**Tests written, NOT run:** `OfferPlannerTest.kt` (no auto-claim, showNames, firstNameHint), `offers-rules.test.cjs` (offerHints create/read, showNames on-only, claimedEntry, old publish), `task6_offer_test.dart` (saved entry reuse, target order, refusal memory, numbering, 500 limit, cancelling card, day edge).
**Deploy order:** `firebase deploy --only firestore:rules` first, then the APKs (owner + employee). Old rules + new APK: payments still work; names/`claimedEntry` are refused (names hidden; new claims then fail → rules must be deployed).

## 7l. Owner phone test of §7k — part 1: five issues (2026-11-01, not run, not phone-tested)

Base: `99d2d65` + `paybirr-phone-test-fixes-2026-10-30-v2.diff`. Diff `paybirr-part1-2026-11-01.diff` on top.

**Owner decisions 2026-11-01 (change earlier ones):**
- ONE_TAP only **below 300 birr** (was 500) — Kotlin, Dart **and** firestore.rules create rule.
- **3 numbers per request** (was 2). Wrong-entry lock widened for a new app: **10 a UTC day / 6 in a row** for 4-digit entries (was 5 / 3). 2-character reference entries keep **5 / 3** (review: 1/1296 per guess).
- Reminder: "not verified yet" (never "did not arrive"); last reminder **[📞] [ዝጋ]**; ዝጋ cancels nothing (server grace continues); "time over, not verified" card 5 min.
- P1 kept (equal phone digits stay LAST_FOUR) but flagged `sameCode` with a warning; receipt cross-check for conflicts → not built (names + warning; money total is right either way). Linking a left-over payment to a NEW request → **O91** (rules/design decision).

**Built (📋 written, not run):**
1. *Separate payments:* after a claim with other open payments for the request, the dialog shows each row — ✅ confirmed / ✅ taken by another request / ⚠️ not verified → [verify for request #N] if the offer already names another open request, else "call owner". No silent request creation.
2. *Speed/network (owner phone):* `MatchKick` = one coordinator (SMS saved, network becomes validated, notification [retry], app resume) running the same locked `PaymentMatchRunner` in-process; WorkManager stays the durable path. Publish retries 3/6/15/30/60 s, bounded by time; old rows asked of the server (reconcileOld) before any FAILED (cap 24 h). Worker: 2 quick in-run retries, then 60 s follow-ups while payments wait. `RequestWatch`: bounded listener on new pending requests while a payment waits for its request. `OwnerWaitNotice`: one local notification (no amounts/names) while payment data cannot be sent; cleared only when the server answered or nothing waits; swipe = not re-posted until the next SMS; [የኢንተርኔት ቅንብር] [ድጋሚ ሞክር]. Side writes (name, receipt, flags) no longer awaited (was up to 10 s under the run lock). Token clock cache 30 min. Timing log `OFFER_TIMING smsToOfferMs`.
3. *Employee:* IndexedStack (tabs never restart); hidden Home: no per-second redraw, no dialog, badge + one "🔒 unverified payment waits · [ክፈት]". Requests remembered on the phone (ids/amount/bank/number) → after restart / lost answer / offline expiry each one not pending any more is read once by id → ✅ + listed. Queue numbers survive restarts. `offerReceipts` (last 4 reference chars) readable only by the claimer after the claim while employed; history shows paid time vs confirmed time. History refreshes live; 0.5 s wait removed.
4. *Errors told apart:* no internet ("ኢንተርኔት የለም። እባክዎ ኢንተርኔት ያረጋግጡ።", same number retried, not counted again) / wrong number / expired / locked / request closed (an earlier tap may have confirmed it → read by id) / payment taken. After 4 s "verification is slow; still checking (not confirmed yet)".
5. *O89:* "may be cut off" per request (complete if the oldest listed offer is older than the request).

**Grace (policy + code):** a payment must be paid between `createdAt − 2 min` and `expiresAt`; the 2-minute grace after `expiresAt` only lets an already-eligible payment be verified (late SMS / typing) — it never accepts a payment made after expiry.

**External review (claude-fable-5-1, once):** 10 findings — accepted & fixed: 1 false "check internet" (lock wait ≠ failure; clear only when the server answered), 2 confirmed payment lost after offline expiry (record kept, re-read on network/resume), 3 FAILED on network outage (server asked first, 24 h cap), 5 reference-code guess budget (5/3 kept for 2 characters), 6 network-signal storm (debounce + one delayed kick), 8 reminder flicker (only a new offer closes it), 9 test time zone, 10 (missing entry ≠ closed; other accounts' records kept; review notice text; History live). Modified: 4 deploy order → install APKs first, then rules (see report). Documented only: 7 battery on connected-but-dead data (bounded by the 25-min window, CONNECTED constraint).

**Tests written, NOT run:** `PaymentMatcherTest` (300 boundary), `OfferPlannerTest` (sameCode, 3rd entry), `offers-rules.test.cjs` (3rd entry/claimedEntry 3, legacy attempt3, ONE_TAP < 300, sameCode, receipts, reference 5/3, widened lock), `task6_offer_test.dart` (limits, list completeness, live window, time-up card, fail reasons, auto pop-up per request).

## 7m. Owner phone test of §7l — 3 small fixes (2026-11-01, not run, not phone-tested)

Base `84a985e` (GitHub = 99d2d65 + v2 + part 1). Diff `paybirr-part1-fix-2026-11-01.diff`. Employee app only (no rules, no owner APK).
- **Code box flash after Recent Apps (confirmed cause):** going to the background called `OfferService.stop()`, which emptied the offer list → the dialog saw "no payment" for a moment (call/close) until the re-subscribed listener answered, and every return re-read up to 10 offers. Now the listener **keeps running in the background** (reads only on change; `_tick` is held there, so nothing re-subscribes), pauses after one offer window away (data kept), and is re-subscribed only when the list is full and older than 5 min. The query key is shop + user only (a new request no longer re-reads it). Sign-out / other shop or user → everything (offers, names) cleared.
- **Name → "ደንበኛ" (confirmed cause):** names were cleared with the list (background, or no open request after the claim). Now `pause()` keeps names; only `stop()` (sign-out / scope change / screen gone) clears them; the result screen also keeps the names read before the claim.
- **Result screen (owner layout):** confirmed row on top (#n · first name · amount ✅, bank · time), then "⚠️ ያልተረጋገጡ" with each other payment (#n = the choice-list number · first name · amount · time) and either [ለጥያቄ #… አረጋግጥ] or "ለዚህ ክፍያ ክፍት ጥያቄ የለም · ለባለቤቱ ይደውሉ". A payment arriving meanwhile is added below. Owner approved keeping the choice-list numbers.
- Self-review only (no money logic changed; owner rule: one external review per money change). Tests: none added (OfferService needs a Firebase instance; covered by the phone test).

## 7n. Owner phone test of §7m — 8 points + D1/D2/D3 (2026-11-01, not run, not phone-tested)

Base `e1bb761`. Diff `paybirr-verify-window-2026-11-01.diff`.

**Owner decisions 2026-11-01:**
- **D1 — 10-minute verify window from the payment's arrival:** an open offer can be verified until max(request time + 2 min grace, offer published + 10 min). A request never ACCEPTS new payments longer (5/10/15 unchanged); slots are still released by the rules at request time + 2 min. While a payment waits, no "+5 / cancel" reminder; the card keeps [+5] while the server still accepts it (for a customer still paying when the first payment was a stranger's). Each later payment gets its own 10 minutes. Rules: `isEntryWrite` takes a late entry only with `entryOfferId` = an open LAST_FOUR offer of this request, same amount + bank, inside its window; `isEmployeeClaim` = `requestLive || verifyWindowOpen(offer)`. Owner planner: such offers still compete (`isActive`), index window +10 min.
- **D2:** two equal open requests (same shop/amount/bank), payment names only one → both cards "tap to verify"; the other card opens the request the payment names (note shown). Same money (same employee, amount, bank).
- **D3:** final cards (✅ 10 min; failed / time over 15 min; max 6) sit behind the open ones, dimmed; ✕ = screen only, no server call; ✅ card has no button, no slot, history once.

**Causes found (code):** verify time counted from the request, not the payment (rules `requestLive`); card mixed "time over" + "tap to verify" (separate calculations); the reminder opened and was closed by an arriving payment (two windows); dialog read the server on every open (progress flash); `sameCode` boolean flags stayed on old offers (false warning); a payment published before the 2nd equal request names only the 1st (rules never change `candidateRequestIds`).

**Built (📋 written, not run):** one state for card / dialog / listener / reminder (`_mayStillVerify`, `liveOffersFor`, `verifyUntil`, `claimableUntil`); dialog 1 s ticker ("verification time over" once, countdown "⏱️ ለማረጋገጥ የቀረው ጊዜ"); auto pop-up waits 300 ms; session cache of own entries + lock (no read per open); `sameCodeKey` group (warning only for 2+ open of one group, naming the rows); restart restores requests still verifiable and waits for the first offer snapshot before "expired"; past section ordering + caps.

## 7o. Owner phone test of §7n — 6 points (2026-11-02, not run, not phone-tested)

Base `08c1013` (= GitHub main = owner VS Code). Diff `paybirr-phone-fixes-2026-11-02.diff`. No `firestore.rules` change.

**Owner decisions 2026-11-02 (replace earlier ones):**
- **Replaces D2 (§7n):** cards that say "🔒 tap to verify" are never more than the open payments. 3 equal requests + 1 payment → 1 card (oldest request); 2 payments → 2 cards. A request made after a payment is not lit by that old payment. The other cards keep "waiting for payment".
- **Widens the 2026-10-31 names rule (§7k):** a payer's first name is shown also when ONE payment fits 2+ equal open requests **of the same employee** (owner planner `nameThis`; employee shows it only when he has 2+ equal open requests). Another employee never gets it for that reason.
- **Sequential confirmation in one pop-up:** after a confirmation the left-over rows stay in the pop-up with [አረጋግጥ · ጥያቄ #N]; each is confirmed there in turn (`#1 · 👤 name · ✅ ተረጋግጧል`), the queue card turns ✅ at once.
- **Queue order:** open cards newest first (a new request always in front), final cards behind; numbers never change.
- **Orange message on History/More:** only for a payment that arrives while there; closes as soon as Home is back.
- **ONE_TAP:** [ዝጋ] added (asks "not verified = not paid" first); one full-width column: ✅ · ❌ · 📞 / ዝጋ.

**Causes found (code, `08c1013`):**
1. Back from background: `OfferService.sync()` never re-reads while `_sub != null`; the SDK reconnects on foreground (firebase-android-sdk PR #2763) but the app could not tell cached from server data, so a request whose time ended could expire from the pre-background list and stop the listener before a payment published meanwhile arrived. `_timersHeld` itself delays ≤ ~1 s (boot clock). ONE_TAP downgraded to LAST_FOUR while open said "close and tap again" and both payments were marked shown → no pop-up again (a real "skip").
2. A payment names every equal request it fits (`PaymentMatcher.candidatesFor`), and D2 `hostRequestFor` lit the other equal cards too → 1 payment lit 3 cards. Names: owner `showNames` only for 2+ offers; employee `_namesShown` only for 2+ rows.
3. `_insertActive` put a new card at the END of the open cards.
4. `_updateAttention` cleared "seen" ids on Home → on History/More every waiting offer looked new; nothing closed the SnackBar on return.
5. ONE_TAP had [ዝጋ] only when unusable.

**Built (📋 written, not run):**
- `offer_service.dart`: `snapshots(includeMetadataChanges: true)` → `hasFreshSnapshot` (server answered since (re)start, or 20 s passed); `refreshAfterResume` (≥ 5 s away, at most every 30 s): marks the list stale first, re-subscribes the SAME query (same `createdAt` cutoff → SDK resumes, unchanged offers cost no read), list on screen kept; paused listener only marked, next `sync()` restarts it; arrival-delay log (seconds only, no id/name/amount/code).
- `employee_home_tab.dart`: `_afterResume` right after the clock is trusted (refresh → sync → pop-up at once); `_mayStillVerify` uses `hasFreshSnapshot`; `_litOffers` = `assignOffersToRequests` for card hint, time left, auto pop-up (lit cards only, oldest first); D2 host routing removed; `reopen` result (never a confirmation) reopens the code box; `checkRequest` reads the request the dialog names; `onConfirmed` → `_confirmFromDialog` (idempotent `_applyServerConfirm`); `activeInsertIndex`; orange message: Home records seen ids, `onVisible` + `hideCurrentSnackBar` (no `controller.close()` assert).
- `offer_dialog.dart`: `assignOffersToRequests` (bipartite matching, free payment first, oldest request first); LAST_FOUR `_target` switches in place (`_continueOn` / `_backToRows`, entries + lock re-read, stale counter dropped); rows: confirmed / taken / [አረጋግጥ · #N] / "call owner"; no [አረጋግጥ] while locked; ONE_TAP layout + `_reopenAsCode`.
- `OfferPlanner.kt` `nameThis`, `OfferPublisher.kt` flags when `nameThis`.
- Tests (written, not run): `test/task6_offer_test.dart` (D2 test replaced: 1/2/3 payments → 1/2/3 cards, late request not lit, re-pairing, taken/review/expired/other amount, queue order); `OfferPlannerTest.kt` (`nameThis` one employee yes / two employees no / ONE_TAP + review no).

**Review:** gpt-6-astra once (code + the `08c1013` rules diff). 3 findings, all accepted and fixed: (H) resume could trust the pre-background list and stop the listener → refresh runs before the open-request decision; (M) stale `_lastCounter` after a claim could fake a lock on the next request → dropped; (M) refresh with a new cutoff = new billable query → cutoff reused. Reviewer: no unpaid-approval / double-count path; `08c1013` rules keep candidate, employee, shop, offer `createdAt` and atomic code checks — no rules change needed. Then self re-review: closing the result view never reports a confirmation without an offer id.

**Left / risks:** nothing run (owner order); the 0.5–1 s target holds only with data already on the phone or a good network; owner-phone delay (WorkManager/Doze) unchanged — see log `offer_arrival delay_s` to tell which phone is late; FCM stays V2 (O81). `firestore.rules` comment on `offerHints` still says "2+ similar payments" (behaviour unchanged, comment only — next rules change).

## 7p. Part 2 — 4 remaining issues (2026-11-03, not run, not phone-tested)

Base `67ffa57` (= GitHub main, §7o). Diff `paybirr-part2-2026-11-03.diff`. **firestore.rules changed → deploy rules FIRST.**

**Owner decisions 2026-11-03:** (1) O91: an owner-only "add ONE request" rules branch; also while #1 is still open (1 lit card per payment stays). (2) claimed offers leave `offerIndex`, no secret read. (3) no 10-min re-read: the invitation is read once per session, dropped only on a refused/failed request or a user/scope change; free slot tried first. (4) after the claim: full name + masked account + FULL reference in `offerReceipts` (one doc, one read).

**Built (📋 written, not run):**
1. **O91** — `OfferPlanner.planAppend` (pure): open offer, < 10 requests, request pending + live, same amount + bank, `createdAt − 2 min ≤ paidAt ≤ expiry` (= `stillClaimable`, the publish rule), no `attempt1`; ONE_TAP → LAST_FOUR (name removed); `showNames` when the same employee has another live candidate. `OfferPlanner.appendSafe` (review fix): refused when another open/review offer of the same amount + bank has the SAME code (§3q), another open ONE_TAP exists (Q3), quarantine, the offer is not indexed or an indexed one is unreadable. `OfferPublisher.appendCandidate` = one transaction (offer, index, secrets, requests read by id). `PaymentMatchRunner.appendLeftovers` after every publish pass: local OPEN rows paid ≤ 20 min ago (≤ 10), one pending-request query, ≤ 3 additions per run, skips requests a local ONE_TAP took, server "claimed" → row marked claimed locally; progress/failure/leftover work feed `RunResult` (retries scheduled like the rest). `RequestWatch` also runs 2.5 min after an open offer. Rules: `isOwnerCandidateAppend` + `appendedRequestFits` (owner only; exactly +1 at the end; prefix unchanged; employees = old or old + his; mode last_four; no payerName; showNames only on; request pending/live/window/no entry; his connection accepted in this shop). Employee app: "already popped up" per payment + request (`offerShownKey`), so the added request pops up once.
2. **Index** — `plan()` drops `claimed` entries from `live` (never compete, never count to 10, leave the index); `readExisting` skips the secret of a claimed offer (also in `safetyDowngrade`).
3. **Lite submit** — invitation cached per session (`uid|scopeGeneration`, seeded at restore; generation captured before the read); dropped on a failed/refused create, an outdated invitation or "not my owner"; pull-to-refresh still reads it. Daily lock not re-read when known today. `PaymentRequestService.create(busyRequestIds)` tries slots believed free first (requestId→slotId in memory from create/restore; transaction still reads slot + request; rules decide). Typical 2G round trips per request: was 1 (contact) + 2–6 (slots) + commit → now 2 + commit (estimate, not measured).
4. **O85** — owner writes `reference` (letters/digits 4–40), `payerName` (≤ 60), `payerAccount` (`maskAccount`: ≤ 4 first + `****` + 4 last) next to `refTail` in `offerReceipts`; rules: create shape only, read rule unchanged (claimer only, after the claim). Employee: `OfferReceipt` (shape-checked, cached ≤ 50), history row = full reference / full name / masked account ("የከፋይ ስልክ/አካውንት"), one retry after 15 s when the first read fails; pop-up confirmed rows show a short `📱 … · 🧾 …XXXX`; detail sheet scrolls and wraps long values.

**Reviews:** gpt-6-astra (high: rules + owner Kotlin) — 2 found, 2 fixed: (H) append revived a payment without the equal-code/Q3/quarantine checks → `appendSafe` in the same transaction; (M) append failures/leftovers did not schedule a retry → folded into `RunResult`. gpt-6.1-sol (medium: Dart) — 4 found: 3 fixed (receipt retry, contact-cache generation race, sheet scroll), 1 rejected (pull-to-refresh re-reading the invitation is the intended manual refresh). Then self re-review (claude-opus-5-5): `loadHints` notify guarded after dispose; showing the account's last 4 after the claim adds nothing (the employee typed them to verify).

**Left / risks:** nothing run (owner order); rules must be deployed before the owner APK (else the new receipt is refused and even `refTail` is lost); old employee APK: added request lights the card but may not pop up; `RequestWatch` start = ≤ 10 reads per open payment; a request made > 2 min after the payment is still "call owner" (by design); history stays in memory (O87).

## 7q. Part C scope + registry triage (2026-11-03, documents only)

Owner 2026-11-03: the app reaches the market only when every task is done, but time is short — **only what Task 6 needs is done now (part C / the next phone test); every other row is done in its own task.** Triage of all open `SIDE_TASKS` / `QUICK_TASKS` rows (code state checked on `67ffa57` + part 2 diff). No row was renumbered, merged or closed; nothing was fixed by this section.

**A. Test now — no new code, in the next phone test (with the §7p diff):**
| ID | What to check |
|---|---|
| §7p | O91 left-over payment → new request · 11th payment after 10 claimed · 2G request speed · O85 receipt after the claim |
| `O79` | demo long-press confirm is gone (code: no `onDemoConfirm` left) — an unpaid "confirmed" path must not exist |
| `R7` | invitation accept with a different OTP phone is refused (rules deployed `273b66b`) |
| `S2` | offline → online sync worker · 1-birr payment rejected/kept local |
| `O75` | owner app update from a very old install opens without a crash |
| `O76` · `O65` · `O67` · `O89` | bank on the card · loading row · request progress · "call owner" only for a cut-off list |

**B. Part C — code, Task 6 (the upload path that is still wrong):**
| ID | Why it belongs to C |
|---|---|
| `O3` + `O74` | D27: `FirestoreSyncWorker`/`FirestoreSyncManager.kt` still uploads **every** payment with `balanceMinor` (l.238) and `senderName` to `paymentEvents`. C: only what Task 6 publishes (offers already carry the employee view) — balance never leaves the phone; unmatched stay in SQLite. Read RDP §0.2 + §10 first |
| `O68` | under-10-birr payments: same upload path (kept local, never uploaded) |
| `O27` | `"userUid" to resolvedBusinessId` (l.239) — same function |
| `O39` | `set(…, SetOptions.merge())` (l.170) on `paymentEvents/{ref}` — create-only/idempotent (Rule 7) |
| `O84` | `FirestoreSyncWorker.getForegroundInfo()` has no try/catch (Rule 8, crash) — same worker |
| `R3` | daily-limit counter `todayEventCount` is only written by the legacy Dart path; stopping uploads changes it → decide and test in C (offers already counted by `dailyCounters/offers`) |
| `O77` | owner ledger `pendingWindowMinutes = 30` (`owner_local_ledger_service.dart:62`) vs 5/10/15-min requests — owner screen says "waiting" for a payment no request can take |
| `O92` (small, optional) | ONE_TAP [❌] one-tap send to owner review → short confirm |

**C. Own task — later, before launch (not needed to test Task 6):**
- 🔴 **next task right after part C (fraud, launch blocker):** `O41` + `O40` + `O17` + `O4` — sender trust (a contact named `127` made a copied text a payment). Money/fraud: must not wait for Step 5.
- 🔴 owner action now, no code: `O1` revoke GitHub tokens.
- Step 3 parser: `O5` (Amharic sample), `O6`, `O18`.
- Rules / privacy pass (Tasks 7–8): `R4`, `R5`, `R6`, `O37`, `O50`, `O51`.
- Premium enforcement (Step 5 "High"): `O49`, `O54`, `O88`, `O36`, `O38`, `O55`-related.
- Auth / session / Step 2: `O7`, `O13`, `O14`, `O20`, `O22`, `O23`, `O25`, `O26`, `O62`, `O70`, `O10` (waits for `S2`).
- Task 2 / Task 10 history + retention: `O86`, `O87`, `S3`, `O19`.
- Employee management / presence: `O64`, `O61`, `O57`, `O21`.
- Speed / crash small tasks: `O8`, `O45` (grep now finds no `catch (_)` in `lib/models` → verify and close in its own task), `O48`, `O82`, `O83`.
- Documents / housekeeping: `O15`, `O29`, `O30`, `O31`, `O32`, `O33`, `O34`, `O35`, `O46`, `O58`, `O80` (this header updated again 2026-11-03).
- V2 / waiting (owner): `O53`, `O73`, `O78`, `O81`, `O90`.

**Hoplite view (accepted with 2 cautions):** (1) the fraud rows (`O41` group) are the real money risk of the product — they go right after C, not to Step 5; (2) a crash or data-loss row inside a file part C opens anyway (`O84`, `O39`, `O27`) is fixed there, not left for later. Part C plan + approval still come first (owner rule).

## 7r. Owner phone test of §7p + §7q list, and new owner topics (2026-11-03, documents only)

**Status:** documents only — no code. Results are **owner-stated** (phone test of main `c8c0e50`, code `1372fb6`). The owner did not say in words that the §7p rules were deployed; O85 working suggests they are (inference).

| # | Test (§7q list) | Owner result | Registry |
|---|---|---|---|
| 1 | O91 — leftover open payment + new fitting request | ✅ passed | `O91` ☑ |
| 2 | 11th payment after 10 claimed | 📋 not tested (owner expects it works) | stays a §7p check |
| 3 | [ክፍያ ጠይቅ] on 2G | ✅ works, faster than before (not measured) | — |
| 4 | O85 — full receipt after the claim | ✅ passed | `O85` ☑ |
| 5 | O79 — demo confirm removed | ✅ passed | `O79` ☑ |
| 6 | R7 — another phone cannot accept the invitation | 📋 not tested (owner uses Firebase test numbers; two test numbers are enough) | `R7` open |
| 7 | S2 — offline → online sending + 1-birr rejection | ✅ passed | `S2` ☑ · MASTER_GUIDE §5.3 two boxes ☑ |
| 8 | O75 — update over the old install | ✅ passed | `O75` ☑ |
| 9 | O76 bank on card · O65 loading · O67 progress sign · O89 "call owner" over 10 payments | ✅ all four passed (owner, 2nd message) | `O76` `O65` `O67` ☑ · `O89` stays open (paging part not built) |

**Task 6 checkbox stays ☐:** its only box (MASTER_GUIDE §5.5.3 "Bounded publication") is part C and later work, not §7p.

**New owner topics → registered (next free ID was O93):**
- `O93` 🔴 — owner and employee judge date/time differently: a wrong-date or out-of-window SMS is refused for the employee but counted as normal income on the owner's phone (`getOwnerTotals()` has no `suspect` filter). Owner wish: follow the employee rules. Fraud group, right after part C.
- `O94` 🟠 — CBE (free) is switched off **on purpose** on the live native path (`PaybirrNotificationListenerService.kt:500`, sender table only `127`, parser `:114`): only one sample, sender name unknown, no time in the SMS. Placed in MASTER_GUIDE §5.4 (Step 3).
- `O95` 🟠 — Premium = 4 banks (Telebirr, CBE, Awash, BOA), owner confirmed 2026-11-03; Dashen dropped. Documents updated; code still lists Dashen (code task). Placed in MASTER_GUIDE §5.4 after CBE.
- `O96` ⏸️ — OTP through an African SMS-OTP provider instead of Firebase phone auth; placed in MASTER_GUIDE §5.6.2 (Step 5 High); needs server + rules design + cost decision.
- `O97` 🟠 — force / soft app update; none exists today; placed in MASTER_GUIDE §5.6.1 (Step 5 Critical).

**Bank order (owner question "when?"):** part C → fraud group (`O41`/`O40`/`O17`/`O4`/`O93`) → CBE (`O94`) → Awash + BOA (`O95`) → Task 9. CBE waits for `O41` because without an exact sender check a phone contact named "CBE" could fake a payment (the same hole `O41` found for Telebirr). Premium banks are built exactly like free ones; the plan only decides which banks a shop may use (`allowedBanks`).

**Owner question: "if we build the rules now and add other banks later, do we have to tear things down?"** Answer from code: mostly no. Shared and bank-neutral: matching (`PaymentMatcher.kt:240-247` maps bank names), offers, claims, queue, `firestore.rules` bank list (`:453`, `:645`). Bank-specific and added per bank: parser, trusted sender, time rule (`BankEventTime.kt` `BANKS_WITH_TIME`), reference format. The rules stay valid **if** each bank's SMS carries amount, payer name and a unique reference (time is a bonus). The risk is a bank whose SMS lacks a reference or name — then the same-code / name rules (§3q) need a change. Cheap protection now: collect 2–3 real credit SMS from CBE, Awash and BOA (no code) and check those four fields before part C is closed.

**Next:** part C (§7q scope). Its full plan is shown for approval before any code.

## 7s. Part C — stop uploading every payment + real owner states (2026-11-03, not run, not phone-tested)

**Status:** code written; base main `c8c0e50` (+ the §7r documents). Owner decisions 2026-11-03: D1 stop `paymentEvents` upload completely · D2 rules refuse every create · D3 owner deletes old `paymentEvents` in the Firebase console after the phone test · D4+D5(b)+O98 owner screen shows the real Task 6 state · D6 confirm before [❌ የእኔ አይደለም] · D7 30-min quota pause. Owner's 6 extra points: no wake-ups for the removed upload (1), `processing`/`failed` rows also become local-only (2), no `paymentEvents` listener on either owner page (3), RESOURCE_EXHAUSTED ≠ PERMISSION_DENIED (4), 2-minute "checking" window (5), `getForegroundInfo` guards (6).

Built, not run:
- **Upload removed (O3/O74/O27/O39/O68):** new rows `sync_status = local_only` (`NativePaymentDatabase.STATUS_LOCAL_ONLY`); DB v11 turns `pending`/`processing`/`syncing`/`failed` rows (every account on the phone) into `local_only` — nothing deleted. Listener no longer hands a row to `NotificationProcessor` (now idle); `FirestoreSyncManager` keeps only small helpers (the builder with balance/name/`userUid` is gone); `FirestoreSyncWorker.doWork` ends at once (class kept for work queued by an older APK; `cancel` still stops matching on sign-out); `MainActivity` `setBusinessId`/`triggerSync` schedule `PaymentMatchWorker` directly.
- **Rules (D2):** `paymentEvents` `allow create: if false`; read stays owner-only; update/delete stay false. `isDailyLimitReached` / `todayEventCount` are now unused (left, not deleted).
- **R3:** decided without code — the daily limit is `dailyCounters/offers` (`offerDailyLimit`, test `offers-rules.test.cjs:112`).
- **O84:** `FirestoreSyncWorker.getForegroundInfo` try/catch → CancellationException; `PaymentMatchWorker` already had it (:155-162). The Android 12+ "foreground service not allowed" error is raised inside WorkManager, not in our code — not verified.
- **C7 quota pause (`QuotaPause.kt`):** RESOURCE_EXHAUSTED anywhere (publish, reconcile, downgrade, append, matching, request listener) → 30 min without Firestore work (elapsedRealtime, memory only); the row waits 30 min in SQLite; the worker schedules one run at the pause end, no retries meanwhile; `RequestWatch` stops. PERMISSION_DENIED (daily limit) still goes to owner review after the Q3 downgrade; if the downgrade fails, retries keep 3/6/15/30/60 s then every 5 min (was every 60 s).
- **Owner screen (D5b + O98 + O77):** `getIncomingForOwner` returns `match_status`/`offer_state`; `getOwnerTotals` groups by them + `young` (< 2 min = `PaymentMatcher.GRACE_BEFORE_REQUEST_MS`). `OwnerLocalLedgerService.ownerStateOf`: claimed → confirmed; open/published → sent; owner_review/no_code/overflow/denied/failed, conflict, suspect → review; none/late/ineligible/legacy or offer late → "no request" after 2 min; undecided/retry → in progress (never called sent or "no request"). Tiles: sent/confirmed · ይጠበቃል · ጥያቄ አልነበረም. Labels (owner 2026-11-03: never look like "not received", never reveal inner checks): "ሰራተኛው አረጋግጧል", "ለሰራተኛ ተልኳል", "ገብቷል · በሂደት ላይ", "ገብቷል · እርስዎ ይዩት", "ገብቷል · ጥያቄ አልነበረም". The "recorded on server" line and both pages' `paymentEvents` listener are removed.
- **O92 (D6):** `confirmRejectOneTap` asks "ይህ ክፍያ የእርስዎ ደንበኛ አይደለም? ለባለቤቱ ይላካል"; after the answer the offer is re-checked (claimed/closed meanwhile → nothing sent).

**Owner "15 minutes" question — decided by this AI (owner: "አንተ ወስን"):** no change to the employee side. The owner meant the 30-minute "አልተላለፈም" on the owner screen; that is replaced above. The employee window stays §7n D1 (verify ≥ 10 min after the card arrives; a request still only accepts payments in its own 5/10/15 min + 2). Reason: when the owner's data is off, the payment is published later; a request that already ended does not get it (offer `late` → owner), so a late card can never land on a newer request or another payment. A shorter fixed window would only add "call owner" cases on slow networks.

**Not done:** `O93` (owner did not decide whether a suspect payment leaves the total; it now shows "ገብቷል · እርስዎ ይዩት", still counted). Old `paymentEvents` documents stay until the owner deletes them (D3). Dead legacy Dart path (`SyncQueueService`) not removed — it never runs (native `getQueuedNotifications` returns empty) and rules now refuse it.

**Review (gpt-6-astra, once, rules + Kotlin):** 0 high, 3 medium — all accepted and fixed: (1) quota in `reconcileOld`/`safetyDowngrade` now pauses too; (2) the pause is re-checked inside the run lock and before publish/append; (3) `RequestWatch` stops during the pause and a listener quota error starts it. Self re-review of the fixes done; Dart side self-reviewed.

**Tests written (not run):** `QuotaPauseTest.kt` (JUnit), `test/task6_partc_owner_state_test.dart` (states, labels, O92 dialog), rules test "even the owner can no longer create a PaymentEvent" (`entitlements-rules.test.cjs`). No JUnit for the run-lock/listener re-checks (Firestore needed) → phone tests.

**Owner phone tests:** (1) deploy rules, install owner APK over the old one; (2) with data OFF send 2 payments, turn data ON → Firebase console `paymentEvents` gets nothing new; matching still works (employee card); (3) dashboard tiles: matched one counts under sent, an unrequested one shows "ገብቷል · በሂደት ላይ" then after 2 min "ገብቷል · ጥያቄ አልነበረም"; (4) 1-birr SMS → stays on the owner phone, "ጥያቄ አልነበረም"; (5) employee ONE_TAP → [❌ የእኔ አይደለም] → question → [ተመለስ] keeps the card, [አዎ] sends to owner; (6) employee claims → owner row "ሰራተኛው አረጋግጧል"; (7) SIM1/SIM2 switch: no cross-account rows. Quota pause cannot be tested on purpose without using up the shared Spark quota — read `OFFER_PUBLISH_QUOTA` / `MATCH_RUN_SKIPPED reason=QUOTA_PAUSE` in logcat if it ever happens.

**Risks:** nothing compiled or run. Owner screen states update by the 1-minute timer (not instantly). During a quota pause the owner may see the "payments waiting" notice (true, but it does not say why). An old employee APK is unaffected (it never read `paymentEvents`).

## 7t. Owner phone test of part C — 5 issues (2026-11-03, not run, not phone-tested)

**Status:** code written on top of main `87db185` + the part C diff (§7s). Owner decisions E1–E6 + 4 corrections (10-min window not 30, one-shot 2-min timer, cached employee names, scroll/filter kept).

Built, not run:
- **1 — "sent" never changed (owner point 1):** `OfferStatusWatch.kt` (new). Only while the owner app is on screen: one listener on this phone's open offers (≤10, by id) → claimed (who: new column `offer_claimed_by`, DB v12) or sent back (`owner_review`) is saved at once. Expiry is judged like `firestore.rules isEmployeeClaim`: no claim after max(offer createdAt + 10 min, every pending candidate request's createdAt + 5×(1+extensions) + 2 min) + 1 min spare, on server time → local `expired` (owner review). Request docs are read only for offers past their 10 min. Unknown/unreadable → stays "sent". Runs under the matching run lock (never between O91 appends). Stops on pause / sign-out / quota pause. Every SQLite state change sends the ledger signal → the owner screen refreshes at once.
- **2 — employee names:** offered-to names from `match_candidates`, confirmer from `offer_claimed_by`; names from the owner's employee list, cached per shop on the phone (`SharedPreferences`, ≤20) so they show with data off; removed employees keep their name in history.
- **3 — messages page:** shown from a session cache when you come back (no 900 ms wait), lazy `CustomScrollView` + `SliverList`, 50 rows at a time ("ተጨማሪ አሳይ", up to 200), filter/date/search kept, scroll kept (`PageStorageKey`), today strip from the native day totals; one-shot timer for the 2-minute "looking" window instead of a reload every minute (also on the dashboard); a change signal during a read is not lost.
- **4 — wording (E1/E3/E5):** `✅ ተረጋግጧል · በ[ስም]` / `✅ በሰራተኛ ተረጋግጧል` · `⏳ ለ[ስም] ቀርቧል` / `⏳ ለ[ስም1] እና ለ[ስም2] ቀርቧል` · `🔍 ጥያቄ በመፈለግ ላይ…` · `⚠️ ያልተረጋገጠ · ይዩት` · `📥 ጥያቄ ያልቀረበበት` (no employee at all: `📥 ገቢ ተመዝግቧል`). "ሰርዝ" removed; "ከX ደቂቃ በፊት" only while looking/offered. No employee → "💡 ክፍያዎች ለሰራተኛዎ እንዲደርሱ ሰራተኛዎን ያገናኙ →" (opens the employees tab). Dashboard tiles (E2): ✅ ተረጋግጧል (claimed only) · ⏳ ይጠበቃል (looking + offered) · ⚠️ ይዩት · ሰራተኛ.
- **5 — speed:** cause not proven (publish reads unchanged since `67ffa57`). Suspect: O91 append work inside the run lock. Now (E6) a newer undecided payment goes first — appends and status reads wait for the next pass; log `MATCH_RUN_TIMING matchMs publishMs appendMs appendYield` (no ids). Owner sends `OFFER_TIMING` / `KICK_RUN_DONE` / `MATCH_RUN_TIMING` lines after the test.

**Review (gpt-6-astra, once, Kotlin only):** 1 high + 4 medium + 1 low — all accepted and fixed: (1) expiry never from a cached view: fresh server read of the offer and every candidate request under the run lock; (2) listener uses MetadataChanges.INCLUDE so a reopen with equal cached data still starts the checks; (3) a row that cannot be judged is looked at again in 60 s (foreground only); (4) every claim path (publish, already-published, old-row reconcile, O91 append) stores who confirmed it and signals the screen; (5) quota pause and new-payment checks repeated inside the lock; (6) a pending request without a time is "unknown", not "over". Self re-review of the fixes done; Dart self-reviewed. **Tests written (not run):** `OfferStatusWatchTest.kt` (deadline = rules), `task6_partc_owner_state_test.dart` (states incl. expired, wording with names, candidates, 2-min timer, "ከX ደቂቃ በፊት").

**Owner phone tests:** (1) employee confirms with the owner app open → row turns "✅ ተረጋግጧል · በ[ስም]" within seconds; (2) same with the owner app closed → correct on opening; (3) ONE_TAP "❌ የእኔ አይደለም" → "⚠️ ያልተረጋገጠ · ይዩት"; (4) nobody confirms → "⚠️" about 11 min after the card was sent (later if the employee pressed +5); (5) two employees → "⏳ ለአ እና ለለ ቀርቧል"; (6) data OFF, open app → names still shown; (7) messages tab ↔ home: list, filter and scroll stay, no skeleton; scroll 100+ rows smoothly, "ተጨማሪ አሳይ"; (8) unrequested payment: "🔍 …" then "📥 ጥያቄ ያልቀረበበት" after 2 min without touching the screen; (9) remove all employees → hint + "📥 ገቢ ተመዝግቧል"; (10) send logcat timing lines for 3 payments.

**Risks:** nothing compiled or run. Status updates only while the owner app is open (by design). Search finds only loaded rows (50–200). Old open rows from before this build are checked 10 at a time.

## 7u. Final Part C refinements — tabs kept, 15 rows, 3 card styles, [ዝለል] (2026-11-04, not run, not phone-tested)

Owner after phone-testing §7t. No outside AI review (owner decision 2026-11-04; self-review only — MASTER_GUIDE 9.4 exception stated by the owner).

- **Tabs:** `owner_main_screen.dart` `IndexedStack`, lazy (a tab is built when first opened, then kept → scroll, filter, loaded rows stay; no rebuild/re-read). Pages already reload on ledger signal / app resume themselves.
- **Messages page:** reads 15 rows, "ተጨማሪ አሳይ" +15 to 200. Filter / search / date reads up to 200 (they filter loaded rows only); clearing them goes back to 15.
- **Card:** one card for all states. Soft blue `✅ ተረጋግጧል · በ[ስም]` and soft orange `⚠️ ግምገማ የሚፈልግ` (no bold, light fill); the rest is quiet grey text: `ጥያቄ በመፈተሽ ላይ…` (checking and offered; names `(ስም፣ ስም)` only when the shop has 2 employees) or `ያልተጋራ`. No employee connected → no status line at all (the one top hint says it).
- **[ዝለል]:** shown only while `checking` and `offer_state` empty. Native `skipPaymentForOwner` (one UPDATE, owner scope, `offer_state IS NULL AND match_status IN (NULL, retry, none, late, ineligible)`) → `match_status = 'skipped'`. The matcher's `saveMatchDecision` only writes NULL/retry rows, `countWaiting` / `countEndedForReview` / re-queue lists do not include `skipped` → nothing overwrites it. Dart: `skipped` = `noRequest` at once (no 2-minute wait). Nothing deleted; the payment stays in today's total (`getOwnerTotals` groups by raw status, Dart counts every group).
- **V2:** manual early send to an employee → O99.
- **Files:** ✏️ `NativePaymentDatabase.kt`, `MainActivity.kt`, `owner_local_ledger_service.dart`, `message_card.dart`, `message_detail_sheet.dart`, `notifications_log_page.dart`, `recent_messages_section.dart`, `owner_main_screen.dart`, `test/task6_partc_owner_state_test.dart`.
- **Not run:** no Dart/Kotlin test, analyze, build or phone test. Known cost: opened tabs stay in memory; Today tab no longer refreshes by switching tabs (it refreshes on ledger signal and app resume; a day change while the app stays open is not covered).

## 7v. Owner phone test of §7u — wording, [ዝለል], employee timer report (2026-11-04, not run, not phone-tested)

Owner after phone-testing §7u: tabs OK (no blinking any more); card wording unclear; [ዝለል] hard to notice; the employee timer once showed 10:00 for a new request and +5 then went to 0.

- **Wording:** an offered payment (`sent`) said `ጥያቄ በመፈተሽ ላይ…`, the same as `checking`, although a request already matched. Now `⏳ ለሰራተኛ ቀርቧል · ማረጋገጫ በመጠበቅ ላይ` (two employees: `⏳ ለ[ስም] ቀርቧል …` / `⏳ ለ[ስም1] እና ለ[ስም2] ቀርቧል …`). `checking`, `ያልተጋራ`, `✅ ተረጋግጧል · በ[ስም]`, `⚠️ ግምገማ የሚፈልግ` unchanged. "Confirmed" still only when the offer is `claimed` on the server (`OfferStatusWatch` saves `claimedBy`; rules require `claimedBy == request.employeeId`).
- **[ዝለል]:** blue outlined button with ⏭ icon instead of grey underlined text; status text may wrap to 2 lines (was cut at 1). Still one tap (owner 7u), now with a double-tap guard and a message: skipped (stays in today's income) or refused (offered meanwhile). Same on Home and Messages (`skipPaymentWithFeedback`).
- **Employee timer:** read only, nothing changed. No timer file changed between `67ffa57` and `7423234`, and the §7t/§7u diff touches no employee file. Owner reports 5:00 again on a new request. Cause of the one-time 10:00 not proven; leading guess: `RequestClock.checkForClockChange` mis-reading a stall as a phone clock change (would also explain +5 → server refuses → 0). Owner to capture `RequestClock|EmployeeHomeTab|PaymentRequestService` logcat if it happens again.
- **Files:** ✏️ `owner_local_ledger_service.dart`, `message_card.dart`, `recent_messages_section.dart`, `notifications_log_page.dart`, `test/task6_partc_owner_state_test.dart`.
- **Not run:** no Dart test, analyze, build or phone test.

## 7w. Owner Home page: remove fakes, real banner, real daily comparison (2026-11-04, not run, not phone-tested)

Only the owner Home UI + two read-only phone checks. No matching, server, employee or rules code touched.

- **Removed (fake):** the 2-second "internet connected" timer and `InternetStatusPill` (widget file kept, no longer used); the fixed bell badge `2` → `0` (bell stays); the made-up sparkline points (the small graph stays, but is now real: two points, yesterday → today; down if today < yesterday, up if more, flat if equal; hidden when yesterday is unknown. No extra read or storage).
- **Insight card (real):** today's payment count vs yesterday's WHOLE day (`OwnerLocalLedgerService.yesterdayCount`, same local `getOwnerTotals`, no server read). `DailyChange`: percent (integer math, rounded) when yesterday > 0; yesterday 0 → `+N` (today's count, no divide by 0); unknown → `—`, never a fake 0. Not hourly.
- **Banner (real):** `MainActivity.kt` `isNotificationListenerEnabled` (exact ComponentName match in `enabled_notification_listeners`), `openNotificationListenerSettings`, `isBatteryUnrestricted` (`isIgnoringBatteryOptimizations`), `openBatterySettings` (falls back to the app details page). All try/catch, fail closed (`false` → banner shows). "Background" = the phone's battery saver may NOT stop PayBirr (the service itself can not be measured directly); wording changed from "Background Service ቆሟል". Checked on open and on resume (back from Settings); `null` before the first check = banner hidden.
- **Registered:** O100 (fake announcements page), O101 (vendor Autostart not measurable). Owner idea V2: O99 (§7u).
- **Files:** ✏️ `MainActivity.kt`, `today_payments_page.dart`, `system_health_card.dart`, `owner_local_ledger_service.dart`, `owner_main_screen.dart`, `test/task6_partc_owner_state_test.dart`.
- **Not run:** no Kotlin build, Dart test, analyze or phone test. Known gap: if the app stays open past midnight the comparison refreshes on the next ledger signal/resume.

## 7x. Owner Home header refinements (2026-11-05, not run, not phone-tested)

Owner decisions after the Home-page review. Display code only — no money, matching, server, rules or employee code touched.

- **Blue card:** the "Staff" (ሰራተኛ) box is removed (it showed a fake 0: `isOnline` is never set → O103). 3 boxes remain; existing text sizes unchanged. The date stays in the same place, smaller, with no white pill. Paddings tightened (header is a little shorter).
- **App bar:** business name on a soft pill (white 16%, sized to the text); under it a small greeting `ሰላም፣ [ባለቤት]` / `Hello, [owner]` with no background. Avatar letter is still the owner's initial (now matches the greeting). Bell unchanged (no badge) → O100 status. "Upgrade": smaller, same gold hue a little darker (`0xFFD48809` vs `0xFFF59E0B`), bell moved closer; premium = icon only, as before.
- **Connection badge** (`connection_badge.dart`, hangs on the bottom edge of the blue header, centered): `No internet` / `Connecting…` stay until fixed; `Connected` shows 3 s on every change into connected, then hides. "Connecting" = a network exists but a TCP handshake to `firestore.googleapis.com:443` fails (nothing is sent). Checks only while the app is in the foreground: now, on a network change, every 5 s when not connected, every 60 s when connected; all timers/subscriptions cancelled on dispose/pause. Amharic and English.
- **Registered:** O102 (shop symbol instead of a photo — owner to decide), O103 (fake employee "online"); O100 got the owner's bell decision.
- **Files:** 🆕 `widgets/home/status_indicators/connection_badge.dart`, 🆕 `test/owner_home_connection_badge_test.dart`; ✏️ `today_payments_page.dart`. `internet_status_pill.dart` is kept (unused).
- **Not run:** no Dart test, analyze, build or phone test. Unknown: how the badge looks on a small phone (half of it overlaps the blue edge by design); the real-world reliability of the reachability check on Ethiopian networks; the Home tab stays mounted, so its timers keep running (cheap) while another tab is open.

## 7y. Owner phone look at §7x — header alignment, badge, three boxes, eye (2026-11-05, not run, not phone-tested)

Display code only. Supersedes parts of §7x.

- **Header line:** avatar (38) · business-name pill · bell (smaller, 32) · Upgrade all sit on ONE centre line, raised (top padding 4), side margins 20 so the right edge matches the date and the boxes. The greeting `ሰላም፣ [ባለቤት]` moved down to the left of the date row (aligned under the pill); the date moved straight right, under "Upgrade" (same row as before).
- **Upgrade:** much darker gold, same hue (`0xFF8A5906` from `AppColors.premium` hue 38°), calmer shadow; premium = icon only (unchanged).
- **Blue card boxes:** `ተረጋግጧል · ግምገማ · ያልተጋሩ` (Confirmed · Review · Not shared) = `confirmedCount · reviewCount · noRequestCount` (skipped payments count as not shared). Payments still being checked / offered are in the big total but in no box. New outline icons; text sizes unchanged.
- **Eye on the money line:** hides/shows the amount (`•••• ብር`), memory only (kept while the Home tab stays mounted).
- **Connection badge:** grey only (no red/orange/green), smaller (10 pt, 8×3 padding), hangs 8 px under the blue edge. It is now painted ABOVE the scroll area (header is the last child of a `verticalDirection: up` Column) so scrolling no longer covers half of it. Probe changed: the §7x probe was a bare TCP connect, which succeeded on a phone with data on but no package (so "Connected" was shown wrongly). Now one HTTPS `HEAD https://firestore.googleapis.com/` with a verified TLS certificate (any HTTP answer = reachable; walled garden / captive portal fails the handshake → "Connecting…").
- **Files:** ✏️ `today_payments_page.dart`, `connection_badge.dart`. The registry is unchanged.
- **Not run:** no Dart test, analyze, build or phone test. Unknown: whether the HTTPS probe behaves correctly on the owner's operator with no package (the reason for the change); the look of the badge on a small phone; `dart format` was applied to the two changed files (a few unrelated lines of `today_payments_page.dart` were re-indented by it).

## 7z. Owner phone test of §7y — badge said "Connecting…" with data OFF; bell; date (2026-11-05, not run, not phone-tested)

Display code only.

- **Badge flow (owner):** data/Wi-Fi off → `No internet`; a network that does not deliver (no operator package, portal) → `Connecting…`; connected → `Connected` 3 s then hidden. Cause of the wrong "Connecting…": `connectivity_plus` still listed the mobile network for a moment after data was switched off, the HTTPS probe then failed and a failed probe was always "connecting". Fix: (1) change events are debounced 700 ms; (2) after a failed probe the network is read AGAIN (if it is gone → `No internet`); (3) a probe that fails AT ONCE (< 2 s) with a host-lookup / network-unreachable error = "no way out" → `No internet`; a timeout, TLS error, reset or slow failure = `Connecting…`. `decideNetStatus(hasNetwork, probe)` + `classifyProbeError` are pure and tested.
- **Known limit:** a phone with data on but no package whose operator answers DNS with an error at once would show `No internet` instead of `Connecting…` (cannot be told apart from code). Owner phone test decides if the 2-second rule needs changing.
- **Bell:** circle 32 → 26, icon 17 → 14 (badge number, when it exists later, also smaller). The tap area stays about 40 px high (extra padding to the left, top and bottom only, so it does not move).
- **Date + payment area:** the date moved 6 px lower (greeting stays on its line); the total, the three boxes and the money line moved 8 px lower; the bottom padding 18 → 16 (header ≈ 6 px taller, so the badge and the list below are ~6 px lower). Nothing else moved.
- **Files:** ✏️ `connection_badge.dart`, `today_payments_page.dart`, `test/owner_home_connection_badge_test.dart` (updated for the new API).
- **Not run:** no Dart test, analyze, build or phone test.

## 8a. O93 + review reasons on the detail sheet + [አቋርጥ] + O104 suspect at capture (2026-11-04/05, not run, not phone-tested)

> Written on main `bbf262d` as "§8a/§8a-2" in another session, renamed §8a when rebased onto main `5fff48c` (the Home-page §8a–§7z of another AI were merged meanwhile). Registry `O104` of that session = **O104** here (O104–O103 were already taken).

Base: main `bbf262d`. Owner phone-tested §7u + §7v (works) and O5 (an Amharic outgoing "ተልኳል" SMS is not read). Owner gave approval for this work without a separate plan round; the `127` sender filter (O41 group) and the bank work wait.

- **O93 — suspect date/time is not today's income:** `todayTotals()` (`owner_local_ledger_service.dart`) adds a group to `totalMinor` / `totalCount` only when `countsAsIncome(match_status)` (= not `suspect`). The row still counts in `reviewCount`, stays in the list and in SQLite (Rule 6). Native `getOwnerTotals()` is unchanged on purpose: it already groups by `match_status`, so the Dart exclusion is exact and no untested SQL is added. Card and detail sheet say only `⚠️ ግምገማ የሚፈልግ` for it (no date/time wording).
- **Detail sheet reasons (card unchanged):** `reviewDetailLabel()` → `denied` = `⚠️ የቀን ገደብ አልቋል`; `not_mine` or `expired` = `⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም`; every other review reason = `⚠️ ግምገማ የሚፈልግ`. No new Firestore read, no DB migration.
- **New local `offer_state` value `not_mine`:** `OfferStatusWatch` already reads the server offer; when it is `owner_review` with `reviewReason == not_mine` it now saves `OFFER_NOT_MINE` instead of `OFFER_REVIEW` (`reviewStateFor`). `saveOfferStatus` accepts it (still only from an OPEN row), `countEndedForReview` counts it like `OFFER_REVIEW`. Rows saved before this update stay `owner_review` → "needs review".
- **Not built — owner point 2.2 (3 wrong digits + `quarantined == true`):** no such field exists. Wrong entries are counted per employee in `entryCounters` (`firestore.rules` ~981–1010); the offer itself stays `open` and later becomes `expired` → the sheet already says `⚠️ ለሰራተኛ ደርሶ አልተረጋገጠም`. "Quarantine" in the code is the busy-shop overflow (`OfferPlanner.quarantine()`). Separating wrong-digit cases needs an owner decision.
- **UI:** the grey `ጥያቄ በመፈተሽ ላይ…` line is gone (it lasts only moments); the [ዝለል] button stays (`message_card.dart` no longer hides the status row when only the button is left). (Home date without the white pill was already done on main by §7x/§7y — not changed here.)
- **Known limits:** `denied` covers every rules refusal, not only the daily limit. A payment counts as income until the matcher has judged its time (needs the server clock = internet); then it drops out of the total.
- **Files:** ✏️ `NativePaymentDatabase.kt`, `OfferStatusWatch.kt`, `owner_local_ledger_service.dart`, `message_card.dart`, `message_detail_sheet.dart`, `test/task6_partc_owner_state_test.dart`, `OfferStatusWatchTest.kt` · 🆕 `test/task6_8a_review_reasons_test.dart`.
- **Not run:** no Dart/Kotlin test, analyze, build or phone test. Checked: `dart format -o none` (parse only), `git diff --check`, `git apply --check`. Kotlin not compiled.
- **Review:** Gemini 4 Argon once (strict, read-only); final decision by this AI. Guards checked by the reviewer: equal code, ONE_TAP (Q3), overflow, server-time expiry, one claim, `not_mine` final, shop/employee isolation, no new private data in logs, integer money, no premium numbers — all hold. "`quarantined` does not exist" confirmed. F1 (checking → sheet says "ገቢ ተመዝግቧል"; minute ticker) ❌ not taken: the text is true (the income is recorded) and the ticker is still needed for offered rows. F2 (offline + [ዝለል] before the time is judged) ⏳ registered as `O104`, not fixed here (changes owner-tested [ዝለል]). F3 (publish-timeout retry saves generic review instead of `not_mine`) ❌ not taken: very rare, and the result is the safe "needs review". F4 ("denied" is not always the daily limit) — known and kept as the owner asked: payments over 50,000 birr cannot be denied (requests have the same cap, `firestore.rules` 441-442, and amounts must match exactly); remaining causes are a removed employee between match and publish, or rules not deployed. Owner told.

### 8a-2. Owner additions before the APK (2026-11-05, not run, not phone-tested)

Owner reviewed §8a and asked for 3 additions on the same diff (base `bbf262d`); final technical call left to this AI. Reviewer: gpt-6.1-sol once (owner's new choice), final decision by this AI.

- **[ዝለል] → [አቋርጥ] (`Stop`):** button and both messages renamed (`ተቋርጧል፤ ለሰራተኛ አይላክም…` / `ማቋረጥ አልተቻለም…`). Checked offline path in code: one MethodChannel call `skipOwnerPayment` → `resolveOwnerScope()` (FirebaseAuth current user + EncryptedPrefs, no network) → one SQLite UPDATE (`skipPaymentForOwner`). A `skipped` row is never matched (`saveMatchDecision` writes only NULL/retry rows) and never published (`getRowsToPublish` takes only one_tap/last_four). Test checks that only that one call is made.
- **Wrong digits (owner point a):** `OfferStatusWatch.readRequests()` already reads every candidate request at the end of the window — the same document now also gives `wrongDigits = attempt3 present && status == cancelled` (the employee app cancels only when the tries are used up) and `entryOfferId` (no new read). An open offer nobody can confirm any more is saved as `wrong_digits` when a candidate used all entries and its entries did not name another offer, else `expired`. Detail sheet: `⚠️ በተሳሳተ ዲጂት ክፍያውን ለማረጋገጥ ተደጋግሞ ተሞክሯል`; card unchanged. Limit: entries belong to the request, not to one offer — if one request was a candidate for two similar offers, both can show this text. Appears only after the offer ended (≈ 11 min) and only while the owner app is open (as `expired`).
- **O104 — suspect at capture, offline too:** `insertPaymentEventWithAuth` sets `match_status = suspect` at once when `BankEventTime.suspectAtCapture()` says so (same rule: bank time in [arrival − 2 h, arrival + 5 min]; Telebirr without a time = suspect). No network. Then it is never in today's income, never gets [አቋርጥ], never goes to an employee, also below 10 birr. The matcher's server-clock check stays as the second check. **Changed from the owner's proposal:** the arrival is put on the server clock with the matcher's cached sample; without one, the phone clock is used only when the phone has automatic (network) time on. A hand-set wrong phone clock would otherwise mark every real payment suspect for good. A phone clock before 2026-01-01 (reset after a dead battery) is not trusted either. Without a trusted clock the old behaviour stays (judged when online) — O104 stays open for that case.
- **Files (added in 7w-2):** ✏️ `BankEventTime.kt`, `PaymentMatchRunner.kt` (cached offset read only) · 🆕 `BankEventTimeCaptureTest.kt`; plus more changes in `NativePaymentDatabase.kt`, `OfferStatusWatch.kt`, `owner_local_ledger_service.dart`, `message_card.dart` and the tests.
- **Not run:** no Dart/Kotlin test, analyze, build or phone test. Checked: `dart format -o none` (parse only), `git diff --check`, `git apply --check` on clean `bbf262d`. Kotlin not compiled.
- **Review gpt-6.1-sol (once):** all guards hold (equal code, Q3, overflow, server-time window, one claim, isolation, logs, integer money, no premium numbers, no new Firestore reads). R2 (a correct 3rd entry with an offline claim failure, or entries for another offer, would read as wrong digits) ✅ fixed: needs `cancelled` + `entryOfferId` check. R3 (automatic time on but clock not set yet) 🔧 partly: a clock before 2026-01-01 is not trusted; a few-minutes-wrong automatic clock stays a small risk. R1 (unknown clock → old behaviour; below-10-birr rows decided `ineligible` before any time check) ⏳ kept open in O104: needs an owner decision on a "not yet judged" income state. Note: `writableDatabase` / `beginTransaction` in the insert were already outside the try before this change (not touched).
- **Rebase note (2026-11-05):** `yesterdayCount()` (Home "today vs yesterday", added by §7w on main) now skips `suspect` too, so both days use the same rule (small related fix).

### 8b. Owner phone test of §8a — 4 points (2026-11-05, not run, not phone-tested)

Base: main `5fff48c` + §8a (one diff). Owner tested §8a on the phone and asked for 4 fixes without a plan round; final technical call by this AI. Reviewer: gpt-6.1-sol once.

- **1 — 3 wrong digits ends the offer at once (was ~11 min):** `firestore.rules` isEmployeeClaim requires `req.status == 'pending'`, so when **every** candidate request is no longer pending (cancelled after 3 wrong entries, cancelled by the employee, deleted, or confirmed for another payment) nobody can confirm the offer — even inside its 10-minute window. `OfferStatusWatch` now also listens to the candidate requests of the watched open offers (owner app on screen only, ≤ 10 ids, `limit(10)` as the rules require, re-attached only when the id set changes). When the listener shows all candidates closed, the existing fresh server check runs (offer + requests read again) as soon as no new request can still be added — `paidAt + 3 min grace + 1 min` (review R1) — and saves `wrong_digits` (a candidate used all 3 entries on this offer and was cancelled) or `expired`. A request confirmed for this offer means a claim is landing → never "ended". Two employees: if one request is still pending, nothing changes — that employee can still confirm. Cost (estimate): one read per watched request when attached + one per request change. `not_mine`, `equal_code` (offer → owner_review) arrive through the existing offer listener; `denied`, `suspect`, `conflict` are decided on the phone at once.
- **Why not literally at once (review R1, accepted):** the owner phone adds new requests to an open offer only while the row is open (O91). Ending earlier would strand a real payment — e.g. two equal payments named one request, the first got confirmed, and the employee makes a second request a moment later. So the end waits until payment time + 4 min at the latest (typically 0–2 min after the 3rd wrong entry); before it was ≈ 11 min after the offer. **Limit (review R2):** the listener covers 10 request ids (newest offers first); offers beyond that still end by the ~11 min path.
- **2 — "ጥያቄ በመፈተሽ ላይ…" is back** beside [አቋርጥ] (only when an employee is connected; empty with no employee, as before).
- **3 — grace 2 → 3 min:** `PaymentMatcher.GRACE_BEFORE_REQUEST_MS` (Kotlin), `checkingWindow` (Dart) and `firestore.rules` appendedRequestFits (`req.createdAt - 3 min`). Recheck steps get one more at 135 s (gap stays ≤ 60 s; one more small query per unmatched payment). Derived windows (offer index, lookbacks, `young`) follow the constant. **Rules must be deployed:** without it, only the O91 append of a request made 2–3 min after the payment is refused (that one request is skipped, no retry loop); a first publish does not depend on this rule.
- **4 — "ያልተጋራ · ጥያቄ ያልተገኘለት"** when no request took the payment (employee connected). Stopped by the owner ([አቋርጥ], `skipped`) stays plain `ያልተጋራ` (owner 2026-11-05).
- **Files:** ✏️ `OfferStatusWatch.kt`, `PaymentMatcher.kt`, `OfferPlanner.kt` (comment), `firestore.rules`, `owner_local_ledger_service.dart`, tests `OfferStatusWatchTest.kt`, `PaymentMatcherTest.kt`, `OfferPlannerTest.kt`, `task6_partc_owner_state_test.dart`, `task6_8a_review_reasons_test.dart`.
- **Not run:** no Dart/Kotlin test, analyze, build, rules emulator or phone test. Checked: `dart format -o none` (parse only), `git diff --check`, `git apply --check` on clean `5fff48c`. Kotlin not compiled.

### 8c. Task 6 closed — owner phone test of §8b + handoff (2026-11-05, documents only)

- **Owner phone test 2026-11-05 (owner-stated):** the §8b changes work on the phone (wrong digits → review, "checking" text, 3-minute window, "no request found"). With §7u/§7v/§8a already tested, Step 4 / Task 6 (part A, B, C, §8a, §8b) is **closed** in MASTER_GUIDE §5.5.3.
- ⚠️ **The 2-employee phone test has not been done yet — to test later (`O105`).** All Task 6 phone tests used one employee. Not yet seen: two employees with the same amount (code, names), one employee with 3 wrong digits while the other still confirms, "offered to A and B", the Premium employee limit.
- **Registry:** O3, O74, O27, O39, O68, O77, O84, O92, O93, O98 → ✅ Completed (O84: crash path not reproducible in a normal phone test — closed by owner instruction). New `O105` (2-employee test). Still open from this work: `O104` (suspect at capture when the clock is not trusted; rows below 10 birr decided before the time check), `O5` (Amharic **incoming** SMS), `O41` (sender `127` spoofing), `R7` (invitation accept test).
- **Task 7:** ⏸️ V2 (owner 2026-11-05) — in V1 the owner only sees the review reason on the detail sheet (§8a/§8b). Approve/reject and conflict resolution move to V2; Task 7 not ticked.
- **Commit hash:** §8a/§8b are not on GitHub yet (main is `5fff48c`). The owner pushes `paybirr-8a…` + `paybirr-8b…` + this documents diff; add the hash to the completed rows then.
- **Rules:** §8b changed `firestore.rules` (grace 3 min) — must be deployed (owner).
- **Handoff — where we are:** Task 6 closed; next is a new task chosen by the owner. Touched in §8a–§8c: `NativePaymentDatabase.kt`, `OfferStatusWatch.kt`, `PaymentMatchRunner.kt`, `PaymentMatcher.kt`, `BankEventTime.kt`, `OfferPlanner.kt` (comment), `firestore.rules`, `owner_local_ledger_service.dart`, `message_card.dart`, `message_detail_sheet.dart`, tests (`BankEventTimeCaptureTest.kt`, `OfferStatusWatchTest.kt`, `PaymentMatcherTest.kt`, `OfferPlannerTest.kt`, `task6_8a_review_reasons_test.dart`, `task6_partc_owner_state_test.dart`), docs (`STEP4-TASK6.md`, `SIDE_TASKS.md`, `QUICK_TASKS.md`, `MASTER_GUIDE.md`, `PROGRESS.md`, `GLOSSARY.md`).
- **Next AI starts from:** "Read AGENTS.md, the last PROGRESS row and both registries, then show the owner a full plan (no code) for ONE next task the owner picks — server secrets/rules hardening (`R4`, `R5`, `O37`, `O50`, `O51`) or the premium limit (`O49`/`O54`) — and wait for approval."

### 8d. O103 — owner screens stop claiming employee online/offline (2026-11-10, base `2c4681b`, not run, not phone-tested)

- **Owner approval 2026-11-10:** O103 only; label "ከ{shop} ሱቁ ጋር ተገናኝቷል"; accepted / pending / unknown kept apart. Parser, O41, payment storage, matching, sync, auth, rules untouched; no new listener, heartbeat, server write or dependency. Parallel AI works on the CBE parser — no shared files.
- **Before:** `owner_main_screen.dart` always sets `isOnline: false`, so the employee card (Home "የሰራተኞች ሁኔታ" + Employees page) said "ኦፍላይን" and the settings-page header said "ኦፍላይን" for everyone.
- **Now:** `employeeConnectionStatus()` in `employee_list_card.dart` reads only the connection `status` from the server: `accepted` → "ከ{AppSession.businessName} ሱቁ ጋር ተገናኝቷል" (green; no name → "ከሱቁ ጋር ተገናኝቷል"), `pending` → "ግንኙነት በመጠባበቅ ላይ" (same as before), anything else → "ሁኔታው አልታወቀም" (grey). The card and `employee_settings_page.dart` both use it; `isOnline` is no longer read (the field stays in the map). Paused branch unchanged. Long shop names are cut with "…".
- **Not done / left alone:** the employee app's own "መስመር ላይ" badge (`employee_main_screen.dart:42`, `employee_more_page.dart:42`) is still hard-coded `true` — a real value needs a connectivity listener (excluded); real presence stays under `O57`. `employee_status_tile.dart` (Online/Offline enum) is not used anywhere — not deleted (needs owner OK).
- **Checks:** `git diff --check` clean; `git apply --check` on a clean `2c4681b`. `dart format` could not apply the project style here (flutter_lints not resolved; the untouched base files fail the same way). No test, analyze or build run.
- **Owner tests:** (1) Home: an accepted employee shows "ከ<shop name> ሱቁ ጋር ተገናኝቷል", green dot. (2) Send a new invite: the card shows "ግንኙነት በመጠባበቅ ላይ" and cannot be opened. (3) Employees page → open the employee: the header shows the same connected text, no "ኦፍላይን". (4) Very long shop name: no overflow stripe.

### 8e. Owner phone test 2026-11-12 — [+5] offline + birr shown rounded (2026-11-12, not run, not phone-tested)

- **Owner findings:** (1) a 10.50 request showed "11" on the employee card; (2) [+5] tapped while the internet dropped: no busy sign, the dialog closed, nothing obvious to tap again.
- **Owner's design (2026-11-12):** no auto-send when the internet returns; on tap → check the network → spinner until an answer → on failure "ደቂቃ መጨመር አልተሳካም። እባክዎ ኢንተርኔትዎን ያረጋግጡ።" and everything stays as it was (card [+5] and the dialog stay, try again); no "time left" text; 2-minute grace and every other rule unchanged.
- **Now:** one `_tryExtend` (card + dialog): network check (`Connectivity`) → server `extend` (unchanged transaction + rules) → result. Dialog keeps open on failure (red line + same buttons), spinner on [+5 ደቂቃ], [ሰርዝ] disabled while sending; closes on success / confirmed / time over. Card [+5] shows a spinner while sending. The server still decides (life + 2 min, at most 2 extensions); +5 is applied only from the server's answer.
- **Birr display:** `toStringAsFixed(0)` → `formatBirr` (10.50 stays "10.50", 10 stays "10") on the employee request card, completed card and history (list, detail, totals, search). Owner screens = second AI (O123 prompt).
- **Checks:** `dart format -o none` parse OK on the 7 files; `git diff --check` clean. Not analyzed, not tested, not phone-tested (rule 14).
- **Owner tests:** (1) request 10.50 → card shows 10.50. (2) let it reach the reminder, turn data off, tap [+5 ደቂቃ] → spinner, then the red line, dialog stays. (3) data on, tap again → closes, timer +5. (4) same on the card's [+5]. (5) wait past life + 2 min, tap → "ጊዜው አልፏል".

### 8f. O124 — a [+5] is never added twice (2026-11-12, owner-approved, not run, not phone-tested)

- **Before:** server accepted +5, answer lost → phone "failed" → second tap → +10 min.
- **Now:** `extend(expectedExtensions:)` sends the phone's count; the transaction adds one only when the server count equals it (`PaymentRequestService.nextExtensions`); server ahead → returns its count, adds nothing. Cap (2) and firestore.rules unchanged.
- **Checks:** `dart format -o none` parse; `git diff --check`. Test `test/o124_extend_once_test.dart` written, not run (rule 14).

## 4. Facts checked in code (2026-10-21, read only)

- `PaymentRequest` has `amountMinor`, `senderName` (optional customer name), `note`, `status`, `createdAt`, `expiresAt`, `matchedEventId`, `matchedAt`; TTL 30 min; **no bank field**.
- `Claim` model with `pendingVerification` and `deterministicIdForEvent` exists (`lib/models/claim.dart`); `PaymentEvent.isClaimed` exists.
- Telebirr parser extracts `senderName` and masked `senderAccount` (optional). Payment time from the SMS text was **not** confirmed.
- `FirestoreSyncWorker` uploads every pending row with merge writes (O3/O39) — unchanged.

## 5. Files

🆕 `.kiro/work/STEP4-TASK6.md` — this document. No code changed.

§7p (2026-11-03): ✏️ `firestore.rules`, `OfferPlanner.kt`, `OfferPublisher.kt`, `PaymentMatchRunner.kt`, `MatchKick.kt`, `NativePaymentDatabase.kt`, `offer_service.dart`, `payment_request_service.dart`, `employee_home_tab.dart`, `offer_dialog.dart`, `completed_transaction.dart`, `shared_transaction_service.dart`, `transaction_detail_sheet.dart`, tests `OfferPlannerTest.kt`, `offers-rules.test.cjs`, `task6_offer_test.dart`.

§7o (2026-11-02): ✏️ `lib/services/offer_service.dart`, `lib/employee_screens/employee_main_screen/{employee_home_tab,offer_dialog,pending_payment}.dart`, `OfferPlanner.kt`, `OfferPublisher.kt`, `OfferPlannerTest.kt`, `test/task6_offer_test.dart`.

v6 (2026-10-25): ✏️ `PaymentMatcher.kt`, `PaymentMatchRunner.kt`, `NativePaymentDatabase.kt`, `PaymentMatcherTest.kt`, `firestore.rules`, `test/firestore_payment_requests/payment-requests-rules.test.cjs`, `lib/models/payment_request.dart`, `lib/services/payment_request_service.dart`, `lib/employee_screens/employee_main_screen/{pending_payment,pending_payment_card,employee_home_tab,payment_input_section}.dart`, `test/task2_models_and_entitlements_test.dart`, `test/task4_employee_request_form_test.dart`.
