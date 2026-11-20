package com.example.paybirr

/**
 * Step 4 / Task 6 part A (v6) — decides how a parsed payment is offered to employee requests.
 *
 * Pure logic: no Android, no network, no clock, so it runs as a plain JVM unit test.
 * A decision is never a confirmation: ONE_TAP still needs the employee's [✅]/[❌], LAST_FOUR
 * still needs the customer's last 4 digits (claimed atomically in part B).
 * Owner rules: `.kiro/work/STEP4-TASK6.md` §3j, §3k, §3m, §3p (final, 2026-10-25).
 */
object PaymentMatcher {
    // Owner decision 2026-10-25: a request lives 5 min; the employee may add +5 at most twice.
    // Must equal PaymentRequest (Dart) and firestore.rules (paymentRequests + requestSlots).
    const val INITIAL_LIFE_MS = 5L * 60L * 1000L
    const val EXTENSION_STEP_MS = 5L * 60L * 1000L
    const val MAX_EXTENSIONS = 2
    const val MAX_LIFE_MS = INITIAL_LIFE_MS + EXTENSION_STEP_MS * MAX_EXTENSIONS

    // Owner decision 2026-10-21: a payment up to 2 minutes BEFORE the request still counts.
    // §8b (owner 2026-11-05): 3 minutes. = Dart checkingWindow and firestore.rules appendedRequestFits.
    const val GRACE_BEFORE_REQUEST_MS = 3L * 60L * 1000L

    // firestore.rules: +5 (and, in part B, the claim) is still accepted this long after
    // expiry; the slot frees after it. Same as PaymentRequest.expiryGrace (Dart).
    const val GRACE_AFTER_EXPIRY_MS = 2L * 60L * 1000L

    // Owner decisions 2026-10-27…30 (delay fix F2/P4): a payment that no request fits yet is
    // looked at again at these times after the SMS reached the owner phone (see
    // [nextNoCandidateRecheck]). Every 3 s for 30 s (the worker waits in-process for steps ≤ 5 s
    // away, see PaymentMatchWorker), then slower. The last one is the grace + 15 s, so a request
    // created at the very end of the grace is already visible.
    val NO_CANDIDATE_RECHECKS_MS = longArrayOf(
        3_000L, 6_000L, 9_000L, 12_000L, 15_000L, 18_000L, 21_000L, 24_000L, 27_000L, 30_000L,
        45_000L, 60_000L, 90_000L, 135_000L, GRACE_BEFORE_REQUEST_MS + 15_000L, // §8b: +135 s step
    )

    // A fresh server-clock reading can land up to ~1 s earlier (token time is whole seconds):
    // a run due at a step must count as that step, not schedule it a second time (review F2).
    // Must stay below the smallest gap between steps (3 s).
    const val RECHECK_STEP_TOLERANCE_MS = 1_500L

    // O68 / D7: payments under 10 birr stay on the owner's phone and are never matched.
    const val MIN_MATCH_AMOUNT_MINOR = 1000L

    // Owner 2026-11-10 (D5): a received payment above the request cap (50,000 ETB —
    // PaymentRequest.maxAmountMinor, firestore.rules requests/offers) is kept on the owner's
    // phone but never enters matching: no request can equal it, so no offer, no network.
    const val MAX_MATCH_AMOUNT_MINOR = 5_000_000L

    /** Only 10 – 50,000 ETB payments are ever matched (O68 / D5). */
    fun matchableAmount(amountMinor: Long): Boolean =
        amountMinor in MIN_MATCH_AMOUNT_MINOR..MAX_MATCH_AMOUNT_MINOR

    // Owner rule (§3j; lowered 500 → 300 birr on 2026-11-01, §7l): 1-tap only BELOW 300 birr,
    // 300 itself needs the code. A security threshold, not an entitlement. Same value in Dart
    // (Offer.oneTapBelowAmountMinor) and firestore.rules (isValidNewOffer).
    const val ONE_TAP_BELOW_AMOUNT_MINOR = 30_000L

    // Owner round 15 (2026-10-25): phone/account → 4 digits; reference fallback → 2 characters
    // (mixed letters are hard to type). Guessing is bounded by the part B wrong-entry limit.
    const val PHONE_CODE_LENGTH = 4
    const val REFERENCE_CODE_LENGTH = 2

    data class Payment(
        val amountMinor: Long,
        val bank: String,
        val paidAtMs: Long,
        // When the SMS reached the owner's phone (server frame); null = not trustworthy.
        val arrivalMs: Long?,
    )

    data class Request(
        val requestId: String,
        val employeeId: String,
        val amountMinor: Long,
        val bank: String?,
        val createdAtMs: Long,
        // Server-counted +5 taps (0..MAX_EXTENSIONS); anything else is clamped.
        val extensions: Int = 0,
    ) {
        val expiresAtMs: Long
            get() = createdAtMs + INITIAL_LIFE_MS +
                EXTENSION_STEP_MS * extensions.coerceIn(0, MAX_EXTENSIONS)
    }

    enum class Outcome {
        /** 1 employee, < 300 birr, exactly 1 request ↔ 1 payment: employee checks the payer name. */
        ONE_TAP,
        /** Anything else with a fitting request: the customer's last 4 digits decide (part B). */
        LAST_FOUR,
        /**
         * Fits a request only if the employee taps [+5] (its +5 decision is still open):
         * check again at [Decision.retryAtServerMs]. Bounded: ≤ 2 extensions per request.
         */
        AWAIT_EXTENSION,
        /** Q1: paid inside a request's window but the SMS came too late / the request is dead → owner. */
        LATE,
        NO_CANDIDATE,
        /** Under 10 birr: kept local, never matched. */
        INELIGIBLE,
    }

    /**
     * [request] is set for ONE_TAP only; [candidates] = every live request the payment fits;
     * [retryAtServerMs] only for AWAIT_EXTENSION.
     */
    data class Decision(
        val outcome: Outcome,
        val request: Request? = null,
        val candidates: List<Request> = emptyList(),
        val retryAtServerMs: Long? = null,
    )

    private fun sameAmountAndBank(payment: Payment, r: Request): Boolean =
        r.amountMinor == payment.amountMinor &&
            // Bank is required on new requests; a different or missing bank never matches.
            r.bank != null && r.bank == payment.bank

    private fun paidInWindow(payment: Payment, r: Request, expiresAtMs: Long): Boolean =
        payment.paidAtMs >= r.createdAtMs - GRACE_BEFORE_REQUEST_MS && payment.paidAtMs <= expiresAtMs

    /**
     * Q1 (owner 2026-10-25): same amount + bank, `createdAt − 2 min ≤ paidAt ≤ expiresAt`,
     * the SMS reached the owner's phone by `expiresAt` (unknown arrival never fits), and the
     * request is still claimable now (`serverNow ≤ expiresAt + 2 min`).
     */
    fun candidatesFor(payment: Payment, pendingRequests: List<Request>, serverNowMs: Long): List<Request> =
        pendingRequests.filter { r ->
            val arrival = payment.arrivalMs
            sameAmountAndBank(payment, r) &&
                paidInWindow(payment, r, r.expiresAtMs) &&
                arrival != null && arrival <= r.expiresAtMs &&
                serverNowMs <= r.expiresAtMs + GRACE_AFTER_EXPIRY_MS
        }

    /**
     * Bug #1 (owner review 2026-10-25): the request ran out, its [+5] decision is still open
     * and one more extension would make the payment fit → wait, never decide NONE early.
     * Returns the server time when that decision closes, or null.
     */
    private fun extensionDecisionOpenUntil(payment: Payment, pendingRequests: List<Request>, serverNowMs: Long): Long? =
        pendingRequests.filter { r ->
            val arrival = payment.arrivalMs
            val extendedEnd = r.expiresAtMs + EXTENSION_STEP_MS
            r.extensions < MAX_EXTENSIONS &&
                serverNowMs > r.expiresAtMs &&
                serverNowMs <= r.expiresAtMs + GRACE_AFTER_EXPIRY_MS &&
                sameAmountAndBank(payment, r) &&
                paidInWindow(payment, r, extendedEnd) &&
                arrival != null && arrival <= extendedEnd
        }.minOfOrNull { it.expiresAtMs + GRACE_AFTER_EXPIRY_MS }

    /** Paid inside some request's window, but no live request may take it (Q1) → owner review. */
    private fun isLate(payment: Payment, pendingRequests: List<Request>): Boolean =
        pendingRequests.any { r -> sameAmountAndBank(payment, r) && paidInWindow(payment, r, r.expiresAtMs) }

    /**
     * Decides several payments together (e.g. after the owner's phone was offline).
     * [pendingRequests] must hold only `pending` requests. [takenRequestIds] = requests already
     * given to an earlier ONE_TAP payment. [recentOfferKeys] = [offerKey]s of payments offered
     * in earlier runs. [acceptedEmployeeCount] null = unknown → never ONE_TAP (fail closed).
     * [serverNowMs] = now on the server clock. Result order = [payments] order.
     */
    fun decideBatch(
        payments: List<Payment>,
        pendingRequests: List<Request>,
        takenRequestIds: Set<String>,
        recentOfferKeys: Set<String>,
        acceptedEmployeeCount: Int?,
        serverNowMs: Long,
    ): List<Decision> {
        val candidates = payments.map { p ->
            if (!matchableAmount(p.amountMinor)) emptyList() else candidatesFor(p, pendingRequests, serverNowMs)
        }
        // How many payments of this batch fit each request (1 request ↔ 1 payment check).
        val fits = HashMap<String, Int>()
        for (list in candidates) for (r in list) fits[r.requestId] = (fits[r.requestId] ?: 0) + 1

        return payments.mapIndexed { i, p ->
            val cands = candidates[i]
            when {
                !matchableAmount(p.amountMinor) -> Decision(Outcome.INELIGIBLE)
                cands.isEmpty() -> {
                    val openUntil = extensionDecisionOpenUntil(p, pendingRequests, serverNowMs)
                    when {
                        openUntil != null -> Decision(Outcome.AWAIT_EXTENSION, retryAtServerMs = openUntil)
                        isLate(p, pendingRequests) -> Decision(Outcome.LATE)
                        else -> Decision(Outcome.NO_CANDIDATE)
                    }
                }
                else -> {
                    val only = cands.singleOrNull()
                    val oneTap = only != null &&
                        acceptedEmployeeCount == 1 &&
                        p.amountMinor < ONE_TAP_BELOW_AMOUNT_MINOR &&
                        only.requestId !in takenRequestIds &&
                        fits[only.requestId] == 1 &&
                        offerKey(p.amountMinor, p.bank) !in recentOfferKeys
                    if (oneTap) {
                        Decision(Outcome.ONE_TAP, only, cands)
                    } else {
                        Decision(Outcome.LAST_FOUR, null, cands)
                    }
                }
            }
        }
    }

    /** Key for "a same-amount, same-bank payment was already offered". */
    fun offerKey(amountMinor: Long, bank: String): String = "$amountMinor|$bank"

    /**
     * F2: the next NO_CANDIDATE recheck (server ms) more than [RECHECK_STEP_TOLERANCE_MS] after
     * [queryStartServerMs], or null when no request can still legally arrive. Judged at query
     * start: a request created during a slow read was not in that result.
     * Owner 2026-10-30: steps count from when the SMS reached the owner phone ([arrivalMs]), not
     * from the bank's time — a late SMS no longer finds its fast steps already over. The end is
     * still paidAt + grace + 15 s (the last legal request + 15 s).
     */
    fun nextNoCandidateRecheck(paidAtMs: Long, arrivalMs: Long?, queryStartServerMs: Long): Long? {
        val anchor = maxOf(paidAtMs, arrivalMs ?: paidAtMs)
        val last = paidAtMs + GRACE_BEFORE_REQUEST_MS + 15_000L
        return (NO_CANDIDATE_RECHECKS_MS.map { anchor + it }.filter { it < last } + last)
            .firstOrNull { it > queryStartServerMs + RECHECK_STEP_TOLERANCE_MS }
    }

    /**
     * Owner 2026-10-30: only offers still on THIS phone (not yet published, or waiting to be
     * retried) block ONE_TAP / are downgraded locally. A published offer is judged by
     * [OfferPlanner] inside the server transaction, which knows whether its request is still
     * pending — a confirmed, cancelled or expired one no longer turns the next payment into
     * LAST_FOUR for 29 minutes.
     */
    fun isLocalOnlyOffer(offerState: String?): Boolean =
        offerState == null || offerState == NativePaymentDatabase.OFFER_RETRY

    data class EarlierOffer(val id: String, val key: String)

    /**
     * Q3 (owner 2026-10-25): earlier ONE_TAP rows that must become LAST_FOUR because a new
     * same-amount + same-bank payment was offered in this run. Rows of this run are excluded.
     */
    fun oneTapToDowngrade(
        earlierOneTap: List<EarlierOffer>,
        offeredKeysThisRun: Set<String>,
        idsThisRun: Set<String>,
    ): List<String> =
        earlierOneTap.filter { it.key in offeredKeysThisRun && it.id !in idsThisRun }.map { it.id }

    /** Parser provider id → bank id used on requests (same aliases as Entitlements.isBankAllowed). */
    fun bankForProvider(providerId: String?): String? = when (providerId?.trim()?.lowercase()) {
        "telebirr" -> "telebirr"
        "cbe", "cbe_birr" -> "cbe"
        "awash" -> "awash"
        // O95: Dashen was dropped from the plan (owner 2026-11-03) → no longer a bank id.
        "boa", "abyssinia" -> "boa"
        else -> null
    }

    // ── LAST_FOUR code (owner decision 2026-10-25, §3m b/c) ──────────────────────────────

    enum class CodeKind(val length: Int) {
        /** Last 4 digits of the payer's phone (Telebirr) or account (CBE). */
        PHONE_OR_ACCOUNT(PHONE_CODE_LENGTH),
        /** Fallback when the SMS shows no payer number: last 2 of the transaction reference. */
        REFERENCE(REFERENCE_CODE_LENGTH),
    }

    /**
     * [fromReference] (O95 review 2026-11-20): the digits come from the transaction number, not
     * from the payer's phone/account (Awash). Two such equal codes prove nothing about one
     * payer, so they go to owner review like a REFERENCE code (OfferPlanner.equalCodeNeedsReview);
     * the stored kind stays `phone` (4 digits, rules unchanged).
     */
    data class VerificationCode(val kind: CodeKind, val value: String, val fromReference: Boolean = false)

    /**
     * The secret the customer's 4 digits are compared with. Never shown to an employee.
     * "2519****1641" → PHONE_OR_ACCOUNT "1641"; "1**5372" → "5372". Fewer than 4 visible
     * trailing digits → REFERENCE fallback (last 2 letters/digits, upper-case: "DJD3R1UW8P"
     * → "8P"). Else null (no code → owner review).
     */
    fun verificationCode(senderAccount: String?, reference: String?, bank: String? = null): VerificationCode? {
        val phone = CodeKind.PHONE_OR_ACCOUNT
        // O95 (owner 2026-11-20): Awash prints no payer account. Its masked account is
        // "****" + the last 4 Txn ID digits (AwashSms.maskedTxn) — the number the customer's own
        // SMS shows as "Transaction ID" → the code is those 4 digits (rules kind `phone`, same
        // entry limits). Equal ones prove nothing about one payer → fromReference (owner
        // review). Never the reference (the receipt-link code). Fewer than 4 digits → null.
        if (bank == "awash") {
            val digits = senderAccount.orEmpty().filter { it in '0'..'9' || it == '*' }
                .takeLastWhile { it in '0'..'9' }
            return if (digits.length >= phone.length) {
                VerificationCode(phone, digits.takeLast(phone.length), fromReference = true)
            } else {
                null
            }
        }
        val visible = senderAccount.orEmpty().filter { it in '0'..'9' || it == '*' }
            .takeLastWhile { it in '0'..'9' }
        if (visible.length >= phone.length) {
            return VerificationCode(phone, visible.takeLast(phone.length))
        }
        val ref = reference.orEmpty().filter { isAsciiLetterOrDigit(it) }.uppercase()
        if (ref.length >= CodeKind.REFERENCE.length) {
            return VerificationCode(CodeKind.REFERENCE, ref.takeLast(CodeKind.REFERENCE.length))
        }
        return null
    }

    /**
     * What the employee typed, in the form [verificationCode] produces, or null if invalid.
     * Owner (§3m c): digits are never mixed with letters — no O≡0, no I≡1. Only a reference
     * fallback treats a = A. Spaces around the entry are ignored.
     */
    fun normalizeEntry(entry: String?, kind: CodeKind): String? {
        val value = entry?.trim() ?: return null
        if (value.length != kind.length) return null
        return when (kind) {
            CodeKind.PHONE_OR_ACCOUNT -> value.takeIf { v -> v.all { it in '0'..'9' } }
            CodeKind.REFERENCE -> value.takeIf { v -> v.all { isAsciiLetterOrDigit(it) } }?.uppercase()
        }
    }

    fun entryMatches(entry: String?, code: VerificationCode): Boolean =
        normalizeEntry(entry, code.kind) == code.value

    private fun isAsciiLetterOrDigit(c: Char): Boolean =
        c in '0'..'9' || c in 'A'..'Z' || c in 'a'..'z'
}
