# Step 4 / Task 6 — Matching + atomic claims

- **Status:** in progress — design / owner decisions only. **No code written yet.**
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

## 4. Facts checked in code (2026-10-21, read only)

- `PaymentRequest` has `amountMinor`, `senderName` (optional customer name), `note`, `status`, `createdAt`, `expiresAt`, `matchedEventId`, `matchedAt`; TTL 30 min; **no bank field**.
- `Claim` model with `pendingVerification` and `deterministicIdForEvent` exists (`lib/models/claim.dart`); `PaymentEvent.isClaimed` exists.
- Telebirr parser extracts `senderName` and masked `senderAccount` (optional). Payment time from the SMS text was **not** confirmed.
- `FirestoreSyncWorker` uploads every pending row with merge writes (O3/O39) — unchanged.

## 5. Files

🆕 `.kiro/work/STEP4-TASK6.md` — this document. No code changed.
