package com.example.paybirr

import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Step 4 / Task 6 part B1 — decides, inside one Firestore transaction on the OWNER's phone,
 * what to write for one matched payment (offer + secret + counter + index), from documents
 * read by id in that transaction. Pure logic (no Android, no network, no clock): JUnit-tested.
 * Owner rules: `.kiro/work/STEP4-TASK6.md` §3r (R1–R10), §3q, §3p.
 */
object OfferPlanner {
    /**
     * Owner 2026-11-01 (§7n): an open offer can be verified (entry + claim) for this long after
     * it was published, even when its request's own time (5/10/15 + 2 min) is over. Same value
     * in Dart (Offer.verifyWindow) and firestore.rules (verifyWindowOpen / isEmployeeClaim).
     * A request never ACCEPTS a new payment for longer because of it.
     */
    const val VERIFY_WINDOW_MS = 10L * 60_000L

    // An offer can be claimed at most until paidAt + 3 (§8b) + 15 + 2 min (request) and then for
    // VERIFY_WINDOW_MS after it was published (published at the latest at request end + grace);
    // 1 min margin. Index entries live this long, so a still-verifiable offer always competes.
    const val WINDOW_MS = PaymentMatcher.MAX_LIFE_MS + PaymentMatcher.GRACE_BEFORE_REQUEST_MS +
        PaymentMatcher.GRACE_AFTER_EXPIRY_MS + VERIFY_WINDOW_MS + 60_000L

    // §3r R3/R9: at most 10 recent offers per amount + bank are tracked; more → owner review.
    const val INDEX_MAX = 10
    const val MAX_CANDIDATES = 10

    // firestore.rules counts days as UTC days of request.time; near midnight the phone's
    // estimate of server time could fall on the other day → wait instead of being denied.
    const val DAY_MS = 86_400_000L
    const val DAY_EDGE_GUARD_MS = 60_000L

    const val STATUS_OPEN = "open"
    const val STATUS_REVIEW = "owner_review"
    const val STATUS_CLAIMED = "claimed"
    const val MODE_ONE_TAP = "one_tap"
    const val MODE_LAST_FOUR = "last_four"
    const val KIND_PHONE = "phone"
    const val KIND_REFERENCE = "reference"
    const val REASON_EQUAL_CODE = "equal_code"
    /** B2: more than one candidate's earlier entry equals the code → owner decides. */
    const val REASON_AMBIGUOUS = "ambiguous"

    data class Candidate(val requestId: String, val employeeId: String)

    /** `paymentRequests/{id}` as read in the transaction; fields null when missing/invalid. */
    data class RemoteRequest(
        val requestId: String,
        val employeeId: String?,
        val status: String?,
        val amountMinor: Long?,
        val bank: String?,
        val createdAtMs: Long?,
        val extensions: Int,
        /** B2: the employee's entries (`attempt1`, `attempt2`), already normalized by the rules. */
        val attempts: List<String> = emptyList(),
    )

    data class IndexEntry(val offerId: String, val paidAtMs: Long)

    /** An offer listed in the index, with its owner-only secret (code null if unreadable). */
    data class ExistingOffer(
        val offerId: String,
        val status: String?,
        val mode: String?,
        val codeKind: String?,
        val code: String?,
        /** Requests it names; empty = unknown → treated as still active (fail closed). */
        val candidateRequestIds: List<String> = emptyList(),
        /** Server time it was published (start of its verify window); null = unknown. */
        val createdAtMs: Long? = null,
    )

    data class Counter(val day: Long, val count: Long)

    /**
     * Owner 2026-11-03 (part 2, issue 1 / O91): an already published offer as read in the
     * "add one request" transaction. Null fields = missing / unreadable (never appended).
     */
    data class AppendTarget(
        val offerId: String,
        val status: String?,
        val mode: String?,
        val amountMinor: Long?,
        val bank: String?,
        val paidAtMs: Long?,
        val candidateRequestIds: List<String>,
        val candidateEmployeeIds: List<String>,
        val showNames: Boolean,
    )

    /** What the owner phone writes to add [requestIds]' last id to an open offer. */
    data class AppendPlan(
        val requestIds: List<String>,
        val employeeIds: List<String>,
        /** ONE_TAP → LAST_FOUR, full name removed (Q3: 2 requests are never a name-only check). */
        val downgrade: Boolean,
        val showNames: Boolean,
    )

    data class NewOffer(
        val offerId: String,
        val amountMinor: Long,
        val bank: String,
        val paidAtMs: Long,
        val wantOneTap: Boolean,
        val code: PaymentMatcher.VerificationCode?,
        val candidates: List<Candidate>,
    )

    enum class Outcome {
        PUBLISH,
        /** R4: this payment's offer already exists (lost acknowledgement / app killed) → no write. */
        ALREADY_PUBLISHED,
        /** No candidate request is still claimable (Q1) → owner review. */
        LATE,
        /** Neither payer number nor reference → no code → owner review. */
        NO_CODE,
        /** R9: too many recent same offers → owner review. */
        OVERFLOW,
        /** Too close to the UTC day change → check again shortly. */
        TRY_LATER,
    }

    data class Plan(
        val outcome: Outcome,
        val status: String? = null,
        val mode: String? = null,
        val candidates: List<Candidate> = emptyList(),
        /** Q3: open ONE_TAP offers that become LAST_FOUR (payer name removed). */
        val downgrade: List<String> = emptyList(),
        /** §3q / R6: open offers with the same code that go to owner review. */
        val review: List<String> = emptyList(),
        /** New index content; null = do not write the index. */
        val indexEntries: List<IndexEntry>? = null,
        val overflowUntilMs: Long? = null,
        val counter: Counter? = null,
        val retryAtServerMs: Long? = null,
        val reviewReason: String? = null,
        /**
         * B2 late SMS (§3m d) — no longer planned (owner 2026-10-31, §7k): kept so an offer
         * written claimed by an older app version is still understood.
         */
        val claimedRequestId: String? = null,
        val claimedBy: String? = null,
        /**
         * Owner 2026-10-31: earlier open offers (same amount + bank, sharing a request with this
         * one) that must show first names from now on; this offer shows them too when non-empty.
         */
        val showNames: List<String> = emptyList(),
        /**
         * Owner 2026-11-02 (phone test): this offer shows first names — 2+ similar open payments
         * ([showNames] non-empty) or ONE payment that fits 2+ open requests of one employee (he
         * must know which customer paid without asking each one). Only on an open LAST_FOUR offer.
         */
        val nameThis: Boolean = false,
        /**
         * Owner 2026-11-01 (§7l): earlier open offers sharing a request with this one AND the
         * same phone digits (P1 keeps them open). Both get `sameCode` so the employee is warned
         * that the digits alone cannot tell the two payments apart.
         */
        val sameCode: List<String> = emptyList(),
        /**
         * 2026-11-01 (§7n): one id per group of equal phone digits (the smallest offer id of
         * the group) — written on every member, so the employee app warns only when 2+ OPEN
         * offers in its list share it (a stale `sameCode` flag alone no longer warns).
         */
        val sameCodeKey: String? = null,
    )

    /** R1: offer id = sha256(businessId|reference) — the reference itself is never exposed. */
    fun offerId(businessId: String, reference: String): String {
        val bytes = MessageDigest.getInstance("SHA-256")
            .digest("$businessId|$reference".toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }

    /**
     * O95 review finding 1 (owner option ሀ): banks whose check code is part of the reference
     * (Awash: last 4 digits of the Txn ID, whose first 10 digits are the printed date/time).
     * A plain SHA-256 of shop + reference could be recomputed by an employee from the offer
     * id, the shop id and the paid time (≈100,000 tries) → the code would be known before any
     * counted entry. Their offer id is keyed with the owner phone's secret ([OfferKey]).
     */
    fun needsKeyedOfferId(bank: String?): Boolean = bank == "awash"

    /** HMAC-SHA256(key, "shop|reference") as 64 hex characters — same shape as [offerId]. */
    fun keyedOfferId(key: ByteArray, businessId: String, reference: String): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        val bytes = mac.doFinal("$businessId|$reference".toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }

    fun kindName(kind: PaymentMatcher.CodeKind): String = when (kind) {
        PaymentMatcher.CodeKind.PHONE_OR_ACCOUNT -> KIND_PHONE
        PaymentMatcher.CodeKind.REFERENCE -> KIND_REFERENCE
    }

    /** Index entries that can still be claimed (older ones are dropped from the index). */
    fun liveEntries(entries: List<IndexEntry>, serverNowMs: Long): List<IndexEntry> =
        entries.filter { it.paidAtMs >= serverNowMs - WINDOW_MS }

    /** "reqId:empId,reqId:empId" (SQLite column) ↔ candidates. Ids never contain ':' or ','. */
    fun encodeCandidates(candidates: List<Candidate>): String =
        candidates.joinToString(",") { "${it.requestId}:${it.employeeId}" }

    fun decodeCandidates(value: String?): List<Candidate> =
        value.orEmpty().split(',').mapNotNull { part ->
            val bits = part.split(':')
            if (bits.size == 2 && bits[0].isNotBlank() && bits[1].isNotBlank()) Candidate(bits[0], bits[1]) else null
        }

    /**
     * Owner 2026-10-29: an earlier offer competes with a new payment only while an employee
     * could still claim it — open / owner review AND one of its requests still pending and
     * live. Cancelled, confirmed or expired requests no longer block a new payment.
     * A request that was not read (read budget) counts as live (fail closed).
     */
    fun isActive(o: ExistingOffer, requests: Map<String, RemoteRequest>, serverNowMs: Long): Boolean {
        if (o.status != STATUS_OPEN && o.status != STATUS_REVIEW) return false
        if (o.candidateRequestIds.isEmpty()) return true
        // §7n: still claimable while its own verify window is open and a request is pending.
        val verifyOpen = o.createdAtMs == null || serverNowMs <= o.createdAtMs + VERIFY_WINDOW_MS
        return o.candidateRequestIds.any { id ->
            val r = requests[id] ?: return@any true
            requestStillOpen(r, serverNowMs) || (r.status == "pending" && verifyOpen)
        }
    }

    /** Pending and not past expiry + grace (the rules' requestLive). Missing doc = status null. */
    fun requestStillOpen(r: RemoteRequest, serverNowMs: Long): Boolean {
        if (r.status != "pending") return false
        val createdAt = r.createdAtMs ?: return true
        val expiresAt = PaymentMatcher.Request(r.requestId, "", 0L, null, createdAt, r.extensions).expiresAtMs
        return serverNowMs <= expiresAt + PaymentMatcher.GRACE_AFTER_EXPIRY_MS
    }

    /**
     * Owner 2026-10-29 (P1): equal phone/account digits come from the same payer number, so any
     * of those payments fits the request (same amount + bank) → normal LAST_FOUR, no owner
     * review. A 2-character reference code collides between different customers → review stays.
     */
    fun equalCodeNeedsReview(code: PaymentMatcher.VerificationCode?): Boolean =
        code?.kind == PaymentMatcher.CodeKind.REFERENCE || code?.fromReference == true

    /** Still pending, same amount + bank, payment inside its window, still claimable now. */
    fun stillClaimable(new: NewOffer, c: Candidate, r: RemoteRequest?, serverNowMs: Long): Boolean {
        if (r == null || r.status != "pending" || r.employeeId != c.employeeId) return false
        if (r.amountMinor != new.amountMinor || r.bank != new.bank) return false
        val createdAt = r.createdAtMs ?: return false
        val expiresAt = PaymentMatcher.Request(r.requestId, c.employeeId, new.amountMinor, new.bank, createdAt, r.extensions).expiresAtMs
        return new.paidAtMs >= createdAt - PaymentMatcher.GRACE_BEFORE_REQUEST_MS &&
            new.paidAtMs <= expiresAt &&
            serverNowMs <= expiresAt + PaymentMatcher.GRACE_AFTER_EXPIRY_MS
    }

    fun plan(
        new: NewOffer,
        ownOfferExists: Boolean,
        serverNowMs: Long,
        requests: Map<String, RemoteRequest>,
        index: List<IndexEntry>,
        overflowUntilMs: Long?,
        existing: Map<String, ExistingOffer>,
        counter: Counter?,
    ): Plan {
        if (ownOfferExists) return Plan(Outcome.ALREADY_PUBLISHED)

        // Owner 2026-11-03 (part 2, issue 2): a claimed offer is final (firestore.rules: every
        // change needs status open) — it never competes, never blocks, and leaves the index.
        val live = liveEntries(index, serverNowMs).filter {
            it.offerId != new.offerId && existing[it.offerId]?.status != STATUS_CLAIMED
        }
        val others = live.mapNotNull { existing[it.offerId] }
        // An indexed offer that could not be read may still be live (fail closed).
        val unreadable = live.any { existing[it.offerId] == null }
        // Owner 2026-10-29: only offers an employee can still claim compete with this payment.
        val active = others.filter { isActive(it, requests, serverNowMs) }
        // Q3 applies whatever happens to this payment: a same amount + bank payment exists now,
        // so an earlier offer must not stay a name-only ONE_TAP (also when this one is not offered).
        val oneTapOthers = active.filter { it.status == STATUS_OPEN && it.mode == MODE_ONE_TAP }.map { it.offerId }
        // §3q: an open offer with this payment's code must leave employee hands even when this
        // payment is NOT offered (late, overflow, wait, denied) — else this customer's code could
        // claim the other payment (review B2-1 round 2, 2026-10-26). Reference codes only (P1).
        val equalOpen = equalOpenOffers(active, new.code)
        val safeDowngrade = oneTapOthers.filter { it !in equalOpen }

        val rem = Math.floorMod(serverNowMs, DAY_MS)
        if (rem < DAY_EDGE_GUARD_MS || rem > DAY_MS - DAY_EDGE_GUARD_MS) {
            val retryAt = if (rem < DAY_EDGE_GUARD_MS) {
                serverNowMs - rem + DAY_EDGE_GUARD_MS + 1_000L
            } else {
                serverNowMs + (DAY_MS - rem) + DAY_EDGE_GUARD_MS + 1_000L
            }
            return Plan(Outcome.TRY_LATER, downgrade = safeDowngrade, review = equalOpen, retryAtServerMs = retryAt)
        }

        // R9: a payment kept out of the index must stay "seen" for a full window, so no later
        // same-code offer can open while it is still recent (review 2026-10-26).
        fun quarantine() = Plan(
            Outcome.OVERFLOW,
            downgrade = safeDowngrade,
            review = equalOpen,
            indexEntries = live,
            overflowUntilMs = maxOf(overflowUntilMs ?: 0L, serverNowMs + WINDOW_MS),
        )

        val code = new.code ?: return Plan(Outcome.NO_CODE, downgrade = oneTapOthers)
        if (new.candidates.isEmpty()) return Plan(Outcome.LATE, downgrade = safeDowngrade, review = equalOpen)
        if (new.candidates.size > MAX_CANDIDATES) return quarantine()
        val valid = new.candidates.distinctBy { it.requestId }
            .filter { stillClaimable(new, it, requests[it.requestId], serverNowMs) }
        if (valid.isEmpty()) return Plan(Outcome.LATE, downgrade = safeDowngrade, review = equalOpen)

        if (overflowUntilMs != null && serverNowMs < overflowUntilMs) return quarantine()
        if (live.size >= INDEX_MAX) return quarantine()

        // §3q / R6: equal code among open AND owner-review offers (3 equal → all review).
        // P1: equal phone/account digits stay a normal LAST_FOUR (no review).
        val kind = kindName(code.kind)
        val sameCode = active.filter {
            (it.status == STATUS_OPEN || it.status == STATUS_REVIEW) && it.codeKind == kind && it.code == code.value
        }
        val equal = if (equalCodeNeedsReview(code)) sameCode else emptyList()
        val review = equal.filter { it.status == STATUS_OPEN }.map { it.offerId }
        val downgrade = oneTapOthers.filter { it !in review }
        // Owner 2026-10-31 (§7k, replaces §3m d / R2): an entry typed before the SMS came no
        // longer claims on publish. One such request → a normal open LAST_FOUR offer that the
        // employee confirms with [✅ አረጋግጥ] (his saved entry is reused, no new try). Two or more
        // such requests → owner review: whose customer it is cannot be told (fail closed).
        val hits = if (sameCode.isEmpty()) {
            valid.filter { requests[it.requestId]?.attempts?.contains(code.value) == true }
        } else {
            emptyList()
        }
        val status = when {
            equal.isNotEmpty() || hits.size > 1 -> STATUS_REVIEW
            else -> STATUS_OPEN
        }
        val reason = when {
            status != STATUS_REVIEW -> null
            equal.isNotEmpty() -> REASON_EQUAL_CODE
            else -> REASON_AMBIGUOUS
        }
        // Any other still-claimable same offer (or an unreadable one) → never name-only.
        val oneTap = new.wantOneTap && active.isEmpty() && !unreadable && valid.size == 1 &&
            status == STATUS_OPEN && hits.isEmpty()
        // Owner 2026-10-31: first names only when the employee must tell 2+ open payments of this
        // amount + bank apart for the same request; never for a single payment.
        val validIds = valid.map { it.requestId }.toSet()
        val showNames = if (status != STATUS_OPEN) {
            emptyList()
        } else {
            active.filter {
                it.status == STATUS_OPEN && it.offerId !in review && it.candidateRequestIds.any { id -> id in validIds }
            }.map { it.offerId }
        }
        // Owner 2026-11-02: one payment for 2+ equal open requests OF ONE EMPLOYEE shows the
        // first name too (he must tell his own customers apart; nobody else needs it).
        val oneEmployeeHasTwo = valid.groupingBy { it.employeeId }.eachCount().values.any { it >= 2 }
        val nameThis = status == STATUS_OPEN && !oneTap && (showNames.isNotEmpty() || oneEmployeeHasTwo)
        // P1 kept (equal phone digits stay open), but never silently: flag the pair.
        val sameCodeIds = if (status != STATUS_OPEN || equalCodeNeedsReview(code)) {
            emptyList()
        } else {
            active.filter { it.offerId in showNames && it.codeKind == kind && it.code == code.value }.map { it.offerId }
        }

        val today = Math.floorDiv(serverNowMs, DAY_MS)
        val nextCount = if (counter != null && counter.day == today) counter.count + 1 else 1L

        return Plan(
            outcome = Outcome.PUBLISH,
            status = status,
            mode = if (oneTap) MODE_ONE_TAP else MODE_LAST_FOUR,
            candidates = valid,
            downgrade = downgrade,
            review = review,
            indexEntries = live + IndexEntry(new.offerId, new.paidAtMs),
            counter = Counter(today, nextCount),
            reviewReason = reason,
            showNames = showNames,
            nameThis = nameThis,
            sameCode = sameCodeIds,
            sameCodeKey = if (sameCodeIds.isEmpty()) null else (sameCodeIds + new.offerId).minOrNull(),
        )
    }

    /**
     * Owner 2026-11-03 (part 2, issue 1 / O91): a payment published while only request #1 was
     * open may also be verified on request #2 made a moment later — exactly when it would have
     * named #2 had #2 existed at publish time ([stillClaimable]: same amount + bank, paid at the
     * latest 2 min after #2 was made, #2 still live). One request per write; never a request
     * with an entry already typed (whose customer it is could not be told → fail closed); never
     * a closed / reviewed / taken offer. [others] = requests the offer already names (read in
     * the same transaction) — they decide first names. Null = do not write. Mirrors
     * firestore.rules isOwnerCandidateAppend (the rules decide).
     */
    fun planAppend(
        o: AppendTarget,
        c: Candidate,
        r: RemoteRequest?,
        others: Map<String, RemoteRequest>,
        serverNowMs: Long,
    ): AppendPlan? {
        if (o.status != STATUS_OPEN || (o.mode != MODE_LAST_FOUR && o.mode != MODE_ONE_TAP)) return null
        val amount = o.amountMinor ?: return null
        val bank = o.bank ?: return null
        val paidAt = o.paidAtMs ?: return null
        if (o.candidateRequestIds.isEmpty() || o.candidateRequestIds.size >= MAX_CANDIDATES) return null
        if (c.requestId in o.candidateRequestIds || c.requestId.isBlank()) return null
        if (r == null || r.attempts.isNotEmpty()) return null
        val asNew = NewOffer(o.offerId, amount, bank, paidAt, false, null, listOf(c))
        if (!stillClaimable(asNew, c, r, serverNowMs)) return null
        // Same rule as at publish (nameThis): his own 2+ equal live requests → first names.
        val hisOther = o.candidateRequestIds.any { id ->
            val q = others[id]
            q != null && q.employeeId == c.employeeId && requestStillOpen(q, serverNowMs)
        }
        val employees = if (c.employeeId in o.candidateEmployeeIds) {
            o.candidateEmployeeIds
        } else {
            o.candidateEmployeeIds + c.employeeId
        }
        if (employees.size > MAX_CANDIDATES) return null
        return AppendPlan(
            requestIds = o.candidateRequestIds + c.requestId,
            employeeIds = employees,
            downgrade = o.mode == MODE_ONE_TAP,
            showNames = o.showNames || hisOther,
        )
    }

    /**
     * O91 review (gpt-6-astra, 2026-11-03): adding a request makes a payment claimable again, so
     * the publish-time protections must still hold. Refused (fail closed) when this payment's own
     * code is unknown, the index is in overflow quarantine, the payment is no longer indexed, an
     * indexed offer cannot be read, another open / review offer of this amount + bank has the SAME
     * code (§3q: a customer's code must never fit two payments), or another open ONE_TAP exists
     * (Q3: a name-only check must stay the only payment). Status-only (not [isActive]): stricter.
     */
    fun appendSafe(
        offerId: String,
        ownKind: String?,
        ownCode: String?,
        index: List<IndexEntry>,
        existing: Map<String, ExistingOffer>,
        overflowUntilMs: Long?,
        serverNowMs: Long,
    ): Boolean {
        if (ownKind == null || ownCode == null) return false
        if (overflowUntilMs != null && serverNowMs < overflowUntilMs) return false
        if (index.none { it.offerId == offerId }) return false
        for (e in liveEntries(index, serverNowMs)) {
            if (e.offerId == offerId) continue
            val o = existing[e.offerId] ?: return false
            if (o.status == STATUS_CLAIMED) continue
            if (o.status != STATUS_OPEN && o.status != STATUS_REVIEW) continue
            if (o.code == null || o.codeKind == null) return false
            if (o.codeKind == ownKind && o.code == ownCode) return false
            if (o.status == STATUS_OPEN && o.mode == MODE_ONE_TAP) return false
        }
        return true
    }

    /**
     * Owner 2026-11-03 (part 2, issue 4 / O85): the payer's phone / account as the employee may
     * see it AFTER his claim — at most the first 4 and the last 4 digits, "****" between (the
     * bank SMS is already masked; this never shows more than it). Null when there are fewer
     * than 4 trailing digits. Never logged.
     */
    fun maskAccount(account: String?): String? {
        val clean = account.orEmpty().filter { it in '0'..'9' || it == '*' }
        val tail = clean.takeLastWhile { it in '0'..'9' }
        if (tail.length < 4) return null
        val head = if (clean.contains('*')) clean.takeWhile { it in '0'..'9' }.take(4) else ""
        // An unmasked number (no '*'): last 4 only.
        return head + "****" + tail.takeLast(4)
    }

    /** Owner 2026-11-03 (O85): the full reference for the claimer's receipt, as the bank wrote it. */
    fun receiptReference(reference: String?): String? {
        val clean = reference?.trim() ?: return null
        return if (clean.length in 4..40 && clean.all { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' }) clean else null
    }

    const val MAX_FIRST_NAME = 20

    /**
     * Owner 2026-10-31: the payer's first name for `offerHints` — first word of the name the
     * parser took from the bank SMS body (never the contact name / notification title), at
     * most [MAX_FIRST_NAME] characters. Only letters (any script) and name marks: a word with
     * a digit of any script (or anything else) is not sent, so no phone number can leak.
     */
    fun firstNameHint(senderName: String?): String? {
        val word = senderName?.trim()?.split(Regex("\\s+"))?.firstOrNull()?.trim() ?: return null
        if (word.isEmpty()) return null
        var letters = 0
        for (c in word) {
            when {
                Character.isLetter(c) -> letters++
                Character.getType(c) == Character.NON_SPACING_MARK.toInt() ||
                    Character.getType(c) == Character.COMBINING_SPACING_MARK.toInt() -> Unit
                c == '-' || c == '\'' || c == '\u2019' || c == '.' -> Unit
                else -> return null
            }
        }
        if (letters == 0) return null
        return word.take(MAX_FIRST_NAME)
    }

    /** Open offers whose secret equals [code] (same kind) — they go to owner review. */
    fun equalOpenOffers(others: List<ExistingOffer>, code: PaymentMatcher.VerificationCode?): List<String> {
        if (code == null || !equalCodeNeedsReview(code)) return emptyList()
        val kind = kindName(code.kind)
        return others.filter { it.status == STATUS_OPEN && it.codeKind == kind && it.code == code.value }.map { it.offerId }
    }

    data class SafetyPlan(val downgrade: List<String>, val review: List<String>)

    /**
     * Safety pass after a denied publish (e.g. daily limit): earlier ONE_TAP → LAST_FOUR (Q3),
     * and open offers with this payment's code → owner review (§3q).
     */
    fun safetyDowngrade(
        index: List<IndexEntry>,
        existing: Map<String, ExistingOffer>,
        code: PaymentMatcher.VerificationCode?,
        serverNowMs: Long,
        requests: Map<String, RemoteRequest> = emptyMap(),
    ): SafetyPlan {
        val others = liveEntries(index, serverNowMs).mapNotNull { existing[it.offerId] }
            .filter { isActive(it, requests, serverNowMs) }
        val review = equalOpenOffers(others, code)
        val downgrade = others.filter { it.status == STATUS_OPEN && it.mode == MODE_ONE_TAP && it.offerId !in review }
            .map { it.offerId }
        return SafetyPlan(downgrade, review)
    }
}
