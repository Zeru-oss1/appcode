package com.example.paybirr

import com.example.paybirr.OfferPlanner.AppendTarget
import com.example.paybirr.OfferPlanner.Candidate
import com.example.paybirr.OfferPlanner.Counter
import com.example.paybirr.OfferPlanner.ExistingOffer
import com.example.paybirr.OfferPlanner.IndexEntry
import com.example.paybirr.OfferPlanner.NewOffer
import com.example.paybirr.OfferPlanner.Outcome
import com.example.paybirr.OfferPlanner.RemoteRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Task 6 part B1: plain JVM tests for what the owner phone writes per matched payment. */
class OfferPlannerTest {
    private val min = 60_000L
    // 10:00 UTC on some day: far from the UTC day change.
    private val day = 20_400L
    private val t0 = day * OfferPlanner.DAY_MS + 10L * 60L * min

    private val phone = PaymentMatcher.verificationCode("2519****1641", "DJD3R1UW8P")
    // Same payment without a payer number → reference code "8P" (P1: these still go to review).
    private val refCode = PaymentMatcher.verificationCode(null, "DJD3R1UW8P")
    private val c1 = Candidate("r1", "e1")
    private val c2 = Candidate("r2", "e2")

    private fun req(c: Candidate, at: Long = t0, status: String = "pending", amount: Long = 10_000, ext: Int = 0) =
        RemoteRequest(c.requestId, c.employeeId, status, amount, "telebirr", at, ext)

    private fun offer(
        id: String = "new",
        paidAt: Long = t0 + 2 * min,
        oneTap: Boolean = true,
        code: PaymentMatcher.VerificationCode? = phone,
        candidates: List<Candidate> = listOf(c1),
    ) = NewOffer(id, 10_000, "telebirr", paidAt, oneTap, code, candidates)

    private fun plan(
        new: NewOffer = offer(),
        now: Long = t0 + 3 * min,
        requests: Map<String, RemoteRequest> = mapOf("r1" to req(c1), "r2" to req(c2)),
        index: List<IndexEntry> = emptyList(),
        overflowUntil: Long? = null,
        existing: Map<String, ExistingOffer> = emptyMap(),
        counter: Counter? = null,
        ownExists: Boolean = false,
    ) = OfferPlanner.plan(new, ownExists, now, requests, index, overflowUntil, existing, counter)

    @Test fun offerIdIsSha256HexOfBusinessAndReference() {
        val id = OfferPlanner.offerId("shop", "DJD3R1UW8P")
        assertEquals(64, id.length)
        assertTrue(id.all { it in '0'..'9' || it in 'a'..'f' })
        assertEquals(id, OfferPlanner.offerId("shop", "DJD3R1UW8P"))
        assertTrue(id != OfferPlanner.offerId("shop2", "DJD3R1UW8P"))
        // Known SHA-256 of "a|b".
        assertEquals("0eab8a0a3380abf4c7d1fb0b43b66aafbb64a4b953e4eb2dccca579461912d0c", OfferPlanner.offerId("a", "b"))
    }

    @Test fun candidatesRoundTrip() {
        val list = listOf(c1, c2)
        assertEquals(list, OfferPlanner.decodeCandidates(OfferPlanner.encodeCandidates(list)))
        assertTrue(OfferPlanner.decodeCandidates(null).isEmpty())
        assertTrue(OfferPlanner.decodeCandidates("bad,also:bad:x").isEmpty())
    }

    @Test fun firstOfferIsOpenOneTapAndCountsOne() {
        val p = plan()
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode)
        assertEquals(listOf(c1), p.candidates)
        assertEquals(Counter(day, 1), p.counter)
        assertEquals(listOf(IndexEntry("new", t0 + 2 * min)), p.indexEntries)
    }

    @Test fun counterAddsOneSameDayAndRestartsOnNewDay() {
        assertEquals(Counter(day, 8), plan(counter = Counter(day, 7)).counter)
        assertEquals(Counter(day, 1), plan(counter = Counter(day - 1, 19)).counter)
    }

    @Test fun existingOfferMeansAlreadyPublishedNoWrites() {
        val p = plan(ownExists = true)
        assertEquals(Outcome.ALREADY_PUBLISHED, p.outcome)
        assertNull(p.counter)
        assertNull(p.indexEntries)
    }

    @Test fun noCodeGoesToOwner() {
        assertEquals(Outcome.NO_CODE, plan(new = offer(code = null)).outcome)
    }

    @Test fun deadOrChangedRequestsAreDroppedAllDeadIsLate() {
        // r1 cancelled, r2 fine → only r2.
        val p = plan(
            new = offer(oneTap = false, candidates = listOf(c1, c2)),
            requests = mapOf("r1" to req(c1, status = "cancelled"), "r2" to req(c2)),
        )
        assertEquals(listOf(c2), p.candidates)
        assertEquals(Outcome.LATE, plan(requests = mapOf("r1" to req(c1, status = "confirmed"))).outcome)
        assertEquals(Outcome.LATE, plan(requests = emptyMap()).outcome)
        assertEquals(Outcome.LATE, plan(requests = mapOf("r1" to req(c1, amount = 20_000))).outcome)
        assertEquals(Outcome.LATE, plan(requests = mapOf("r1" to RemoteRequest("r1", "other", "pending", 10_000, "telebirr", t0, 0))).outcome)
    }

    @Test fun requestPastExpiryPlusGraceIsLateExtensionKeepsItAlive() {
        assertEquals(Outcome.PUBLISH, plan(now = t0 + 7 * min).outcome)
        assertEquals(Outcome.LATE, plan(now = t0 + 7 * min + 1).outcome)
        assertEquals(Outcome.PUBLISH, plan(now = t0 + 12 * min, requests = mapOf("r1" to req(c1, ext = 1))).outcome)
    }

    @Test fun paymentOutsideRequestWindowIsLate() {
        assertEquals(Outcome.LATE, plan(new = offer(paidAt = t0 - 3 * min - 1)).outcome) // §8b: 3 min grace
        assertEquals(Outcome.LATE, plan(new = offer(paidAt = t0 + 5 * min + 1), now = t0 + 6 * min).outcome)
    }

    @Test fun tooManyCandidatesFailsClosedAndQuarantines() {
        val many = (1..11).map { Candidate("r$it", "e$it") }
        val p = plan(new = offer(oneTap = false, candidates = many))
        assertEquals(Outcome.OVERFLOW, p.outcome)
        assertEquals(t0 + 3 * min + OfferPlanner.WINDOW_MS, p.overflowUntilMs)
    }

    // ── Q3 + equal codes (§3q, R6) ──

    private val oldIdx = listOf(IndexEntry("old", t0 + min))

    @Test fun earlierOpenOneTapIsDowngradedNewIsLastFour() {
        val p = plan(index = oldIdx, existing = mapOf("old" to ExistingOffer("old", "open", "one_tap", "phone", "9999")))
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(listOf("old"), p.downgrade)
        assertTrue(p.review.isEmpty())
        assertEquals(2, p.indexEntries?.size)
    }

    @Test fun claimedEarlierOfferNoLongerCompetes() {
        // Owner 2026-10-29: a claimed offer can never be claimed again → it does not block ONE_TAP.
        val p = plan(index = oldIdx, existing = mapOf("old" to ExistingOffer("old", "claimed", "one_tap", "phone", "1641")))
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertTrue(p.downgrade.isEmpty())
        assertTrue(p.review.isEmpty())
    }

    @Test fun equalPhoneCodeStaysLastFourWithoutOwnerReview() {
        // P1 (owner 2026-10-29): same payer number → either payment fits → ask the 4 digits.
        val p = plan(index = oldIdx, existing = mapOf("old" to ExistingOffer("old", "open", "one_tap", "phone", "1641")))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertNull(p.reviewReason)
        assertTrue(p.review.isEmpty())
        assertEquals(listOf("old"), p.downgrade) // Q3 still removes the earlier name
    }

    @Test fun equalReferenceCodeSendsBothToOwnerReview() {
        val p = plan(
            new = offer(code = refCode),
            index = oldIdx,
            existing = mapOf("old" to ExistingOffer("old", "open", "one_tap", "reference", "8P")),
        )
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertEquals(OfferPlanner.REASON_EQUAL_CODE, p.reviewReason)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertEquals(listOf("old"), p.review)
        assertTrue(p.downgrade.isEmpty()) // review already removes the name
    }

    @Test fun thirdEqualReferenceCodeAlsoReviewWhenEarlierTwoAreAlreadyInReview() {
        val idx = listOf(IndexEntry("a", t0 + min), IndexEntry("b", t0 + min))
        val ex = mapOf(
            "a" to ExistingOffer("a", "owner_review", "last_four", "reference", "8P"),
            "b" to ExistingOffer("b", "owner_review", "last_four", "reference", "8P"),
        )
        val p = plan(new = offer(code = refCode), index = idx, existing = ex)
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertTrue(p.review.isEmpty())
    }

    // ── owner 2026-10-29: only still-claimable earlier offers compete ──

    private fun oldOffer(status: String = "open", mode: String = "last_four", kind: String = "reference", code: String = "8P") =
        mapOf("old" to ExistingOffer("old", status, mode, kind, code, candidateRequestIds = listOf("rOld")))

    private fun withOld(old: RemoteRequest?) =
        mapOf("r1" to req(c1), "r2" to req(c2)) + (if (old == null) emptyMap() else mapOf("rOld" to old))

    private val cOld = Candidate("rOld", "e1")

    @Test fun earlierOfferWhoseRequestWasCancelledNoLongerConflicts() {
        val p = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(req(cOld, status = "cancelled")))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertTrue(p.review.isEmpty())
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode) // nothing live competes any more
    }

    @Test fun earlierOfferWhoseRequestIsConfirmedOrMissingNoLongerConflicts() {
        val confirmed = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(req(cOld, status = "confirmed")))
        assertEquals(OfferPlanner.STATUS_OPEN, confirmed.status)
        val missing = RemoteRequest("rOld", null, null, null, null, null, 0)
        val gone = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(missing))
        assertEquals(OfferPlanner.STATUS_OPEN, gone.status)
    }

    @Test fun earlierOfferWhoseRequestExpiredPastGraceNoLongerConflicts() {
        // Request created at t0 - 6 min: expires t0 - 1 min, grace until t0 + 1 min; now = t0 + 3 min.
        val p = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(req(cOld, at = t0 - 6 * min)))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertTrue(p.review.isEmpty())
    }

    @Test fun earlierOfferWithALivePendingRequestStillConflicts() {
        val p = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(req(cOld)))
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertEquals(listOf("old"), p.review)
    }

    @Test fun earlierOfferWhoseRequestWasNotReadCountsAsLive() {
        // Read budget exceeded → unknown → fail closed (old behaviour).
        val p = plan(new = offer(code = refCode), index = oldIdx, existing = oldOffer(), requests = withOld(null))
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
    }

    @Test fun closedEarlierOneTapIsNotDowngradedAndDoesNotBlockOneTap() {
        val p = plan(index = oldIdx, existing = oldOffer(mode = "one_tap", kind = "phone", code = "9999"),
            requests = withOld(req(cOld, status = "cancelled")))
        assertTrue(p.downgrade.isEmpty())
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode)
    }

    @Test fun ownerTestPhoneSameDigitsAfterCancelledRequestIsAnOpenOffer() {
        // Owner phone test 2026-10-28: one test phone, same amount, earlier request cancelled.
        val p = plan(index = oldIdx, existing = oldOffer(kind = "phone", code = "1641"), requests = withOld(req(cOld, status = "cancelled")))
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertNull(p.reviewReason)
    }

    @Test fun sameDigitsOfDifferentKindAreNotEqual() {
        val ref = PaymentMatcher.verificationCode(null, "XX16")!! // "16"
        val p = plan(new = offer(code = ref), index = oldIdx, existing = mapOf("old" to ExistingOffer("old", "open", "last_four", "phone", "16")))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
    }

    @Test fun oldIndexEntriesArePrunedAndDoNotBlockOneTap() {
        val idx = listOf(IndexEntry("stale", t0 + 3 * min - OfferPlanner.WINDOW_MS - 1))
        val p = plan(index = idx, existing = mapOf("stale" to ExistingOffer("stale", "open", "one_tap", "phone", "1641")))
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode)
        assertEquals(listOf(IndexEntry("new", t0 + 2 * min)), p.indexEntries)
        assertTrue(p.downgrade.isEmpty())
    }

    @Test fun unreadableIndexedOfferStillForcesLastFour() {
        assertEquals(OfferPlanner.MODE_LAST_FOUR, plan(index = oldIdx, existing = emptyMap()).mode)
    }

    // ── overflow (R9) ──

    @Test fun tenRecentOffersStartsOverflowQuarantine() {
        val idx = (1..10).map { IndexEntry("o$it", t0 + min) }
        val p = plan(index = idx)
        assertEquals(Outcome.OVERFLOW, p.outcome)
        assertEquals(t0 + 3 * min + OfferPlanner.WINDOW_MS, p.overflowUntilMs)
        assertEquals(10, p.indexEntries?.size)
        assertNull(p.counter)
    }

    @Test fun quarantineHoldsUntilItEnds() {
        assertEquals(Outcome.OVERFLOW, plan(overflowUntil = t0 + 3 * min + 1).outcome)
        assertEquals(Outcome.PUBLISH, plan(overflowUntil = t0 + 3 * min).outcome)
    }

    @Test fun paymentQuarantinedJustBeforeTheEndExtendsTheQuarantine() {
        // Quarantine ends at minute 3:00:01; a payment kept out at minute 3 pushes it a full window on.
        val p = plan(overflowUntil = t0 + 3 * min + 1)
        assertEquals(t0 + 3 * min + OfferPlanner.WINDOW_MS, p.overflowUntilMs)
        assertTrue(p.indexEntries != null)
        assertNull(p.counter)
        // A later quarantine end is never shortened.
        assertEquals(t0 + 60 * min, plan(overflowUntil = t0 + 60 * min).overflowUntilMs)
    }

    // ── never-offered payments still downgrade an earlier ONE_TAP (Q3) ──

    @Test fun latePaymentStillDowngradesEarlierOneTap() {
        val ex = mapOf("old" to ExistingOffer("old", "open", "one_tap", "phone", "9999"))
        val p = plan(requests = emptyMap(), index = oldIdx, existing = ex)
        assertEquals(Outcome.LATE, p.outcome)
        assertEquals(listOf("old"), p.downgrade)
        assertEquals(listOf("old"), OfferPlanner.safetyDowngrade(oldIdx, ex, phone, t0 + 3 * min).downgrade)
    }

    @Test fun nearUtcMidnightWaits() {
        val nearMidnight = (day + 1) * OfferPlanner.DAY_MS - 30_000L
        val p = OfferPlanner.plan(offer(paidAt = nearMidnight - min), false, nearMidnight,
            mapOf("r1" to req(c1, at = nearMidnight - 2 * min)), emptyList(), null, emptyMap(), null)
        assertEquals(Outcome.TRY_LATER, p.outcome)
        assertEquals((day + 1) * OfferPlanner.DAY_MS + OfferPlanner.DAY_EDGE_GUARD_MS + 1_000L, p.retryAtServerMs)
        assertNull(p.counter)
    }

    // ── Late SMS (owner 2026-10-31, §7k — replaces §3m d / R2): never claimed on publish ──

    @Test fun earlierRightEntryLeavesAnOpenLastFourOfferNotAClaim() {
        val p = plan(
            new = offer(oneTap = false, candidates = listOf(c1, c2)),
            requests = mapOf("r1" to req(c1).copy(attempts = listOf("0000")), "r2" to req(c2).copy(attempts = listOf("9999", "1641"))),
        )
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertNull(p.claimedRequestId)
        assertNull(p.claimedBy)
        assertNull(p.reviewReason)
        assertEquals(listOf(c1, c2), p.candidates)
        assertEquals(1L, p.counter?.count)
    }

    @Test fun earlierRightEntryIsNeverNameOnlyEvenWhenOneTapWanted() {
        val p = plan(requests = mapOf("r1" to req(c1).copy(attempts = listOf("1641"))))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertNull(p.claimedRequestId)
    }

    @Test fun wrongEarlierEntriesLeaveTheOfferOpen() {
        val p = plan(requests = mapOf("r1" to req(c1).copy(attempts = listOf("1640", "6411"))))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertNull(p.claimedRequestId)
    }

    @Test fun twoRequestsWithTheRightEntryGoToOwnerReview() {
        val p = plan(
            new = offer(oneTap = false, candidates = listOf(c1, c2)),
            requests = mapOf("r1" to req(c1).copy(attempts = listOf("1641")), "r2" to req(c2).copy(attempts = listOf("1641"))),
        )
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertEquals(OfferPlanner.REASON_AMBIGUOUS, p.reviewReason)
        assertNull(p.claimedRequestId)
    }

    @Test fun equalReferenceCodeReviewWinsOverAutoMatch() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val ex = mapOf("old" to ExistingOffer("old", OfferPlanner.STATUS_OPEN, OfferPlanner.MODE_LAST_FOUR, OfferPlanner.KIND_REFERENCE, "8P"))
        val p = plan(new = offer(code = refCode), requests = mapOf("r1" to req(c1).copy(attempts = listOf("8P"))), index = idx, existing = ex)
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertEquals(OfferPlanner.REASON_EQUAL_CODE, p.reviewReason)
        assertNull(p.claimedRequestId)
        assertEquals(listOf("old"), p.review)
    }

    @Test fun liveEqualPhoneCodeStaysOpenWithoutReview() {
        // P1: no review; the employee confirms with the saved entry ([✅ አረጋግጥ], no new try).
        val idx = listOf(IndexEntry("old", t0 + min))
        val ex = mapOf("old" to ExistingOffer("old", OfferPlanner.STATUS_OPEN, OfferPlanner.MODE_LAST_FOUR, OfferPlanner.KIND_PHONE, "1641"))
        val p = plan(requests = mapOf("r1" to req(c1).copy(attempts = listOf("1641"))), index = idx, existing = ex)
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertNull(p.claimedRequestId)
        assertTrue(p.review.isEmpty())
    }

    @Test fun entryOnARequestNoLongerClaimableNeverAutoMatches() {
        // r1 was cancelled: dropped from the candidates, so its right entry is ignored.
        val p = plan(
            new = offer(oneTap = false, candidates = listOf(c1, c2)),
            requests = mapOf("r1" to req(c1, status = "cancelled").copy(attempts = listOf("1641")), "r2" to req(c2)),
        )
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertNull(p.claimedRequestId)
        assertEquals(listOf(c2), p.candidates)
    }

    @Test fun referenceCodeAutoMatchUsesTheNormalizedTwoCharacters() {
        val ref = PaymentMatcher.verificationCode(null, "DJD3R1UW8P")
        val p = plan(new = offer(code = ref), requests = mapOf("r1" to req(c1).copy(attempts = listOf("8P"))))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode) // a hit → LAST_FOUR, never claimed
        // Same characters but a phone-length entry never equals a 2-character code.
        val q = plan(new = offer(code = ref), requests = mapOf("r1" to req(c1).copy(attempts = listOf("UW8P"))))
        assertEquals(OfferPlanner.STATUS_OPEN, q.status)
        assertEquals(OfferPlanner.MODE_ONE_TAP, q.mode)
    }

    // ── review B2-1 round 2: equal code also when this payment is NOT offered (§3q) ──

    private val equalOld = mapOf("old" to ExistingOffer("old", "open", "one_tap", "reference", "8P"))

    @Test fun latePaymentWithEqualCodeSendsOpenOfferToReview() {
        val p = plan(new = offer(code = refCode), requests = emptyMap(), index = oldIdx, existing = equalOld)
        assertEquals(Outcome.LATE, p.outcome)
        assertEquals(listOf("old"), p.review)
        assertTrue(p.downgrade.isEmpty()) // review already removes the name
    }

    @Test fun latePaymentWithEqualPhoneCodeOnlyDowngrades() {
        // P1: same payer number → no review; Q3 still removes the earlier name.
        val ex = mapOf("old" to ExistingOffer("old", "open", "one_tap", "phone", "1641"))
        val p = plan(requests = emptyMap(), index = oldIdx, existing = ex)
        assertEquals(Outcome.LATE, p.outcome)
        assertTrue(p.review.isEmpty())
        assertEquals(listOf("old"), p.downgrade)
    }

    @Test fun overflowPaymentWithEqualCodeSendsOpenOfferToReview() {
        val p = plan(new = offer(code = refCode), index = oldIdx, existing = equalOld, overflowUntil = t0 + 60 * min)
        assertEquals(Outcome.OVERFLOW, p.outcome)
        assertEquals(listOf("old"), p.review)
    }

    @Test fun nearMidnightWaitStillReviewsEqualCode() {
        val nearMidnight = (day + 1) * OfferPlanner.DAY_MS - 30_000L
        val p = OfferPlanner.plan(offer(paidAt = nearMidnight - min, code = refCode), false, nearMidnight,
            mapOf("r1" to req(c1, at = nearMidnight - 2 * min)), listOf(IndexEntry("old", nearMidnight - 2 * min)), null, equalOld, null)
        assertEquals(Outcome.TRY_LATER, p.outcome)
        assertEquals(listOf("old"), p.review)
    }

    @Test fun deniedSafetyPassReviewsEqualCodeAndDowngradesOthers() {
        val idx = listOf(IndexEntry("eq", t0 + min), IndexEntry("tap", t0 + min), IndexEntry("done", t0 + min))
        val ex = mapOf(
            "eq" to ExistingOffer("eq", "open", "last_four", "reference", "8P"),
            "tap" to ExistingOffer("tap", "open", "one_tap", "phone", "9999"),
            "done" to ExistingOffer("done", "claimed", "last_four", "reference", "8P"),
        )
        val s = OfferPlanner.safetyDowngrade(idx, ex, refCode, t0 + 3 * min)
        assertEquals(listOf("eq"), s.review)
        assertEquals(listOf("tap"), s.downgrade)
        assertTrue(OfferPlanner.safetyDowngrade(idx, ex, null, t0 + 3 * min).review.isEmpty())
        // P1: an equal phone code is never sent to review by the safety pass either.
        assertTrue(OfferPlanner.safetyDowngrade(idx, ex, phone, t0 + 3 * min).review.isEmpty())
    }

    @Test fun deniedSafetyPassIgnoresOffersWhoseRequestsAreClosed() {
        val idx = listOf(IndexEntry("tap", t0 + min))
        val ex = mapOf("tap" to ExistingOffer("tap", "open", "one_tap", "phone", "9999", candidateRequestIds = listOf("rOld")))
        val closed = mapOf("rOld" to req(Candidate("rOld", "e1"), status = "cancelled"))
        assertTrue(OfferPlanner.safetyDowngrade(idx, ex, phone, t0 + 3 * min, closed).downgrade.isEmpty())
        // Not read → still downgraded (fail closed).
        assertEquals(listOf("tap"), OfferPlanner.safetyDowngrade(idx, ex, phone, t0 + 3 * min).downgrade)
    }

    @Test fun differentCodeOnLatePaymentReviewsNothing() {
        val ex = mapOf("old" to ExistingOffer("old", "open", "last_four", "phone", "9999"))
        assertTrue(plan(requests = emptyMap(), index = oldIdx, existing = ex).review.isEmpty())
    }

    // ── First names only for 2+ similar open payments (owner 2026-10-31, §7k) ────────

    private fun earlier(
        id: String = "old",
        mode: String = OfferPlanner.MODE_LAST_FOUR,
        status: String = OfferPlanner.STATUS_OPEN,
        kind: String = OfferPlanner.KIND_PHONE,
        code: String = "1111",
        requestIds: List<String> = listOf("r1"),
    ) = ExistingOffer(id, status, mode, kind, code, requestIds)

    @Test fun singlePaymentShowsNoNames() {
        assertTrue(plan().showNames.isEmpty())
        assertFalse(plan().nameThis)
    }

    // ── Owner 2026-11-02 (phone test): one payment, 2+ equal requests of one employee ──────

    @Test fun onePaymentForTwoRequestsOfOneEmployeeShowsItsName() {
        val c3 = Candidate("r3", "e1")
        val p = plan(
            new = offer(candidates = listOf(c1, c3)),
            requests = mapOf("r1" to req(c1), "r3" to req(c3)),
        )
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode) // never name-only for 2 requests
        assertTrue(p.showNames.isEmpty()) // no earlier offer to flag
        assertTrue(p.nameThis)
    }

    @Test fun onePaymentForRequestsOfTwoEmployeesShowsNoName() {
        val p = plan(new = offer(candidates = listOf(c1, c2)))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertFalse(p.nameThis)
    }

    @Test fun oneTapOrReviewNeverShowsTheNameFlag() {
        assertEquals(OfferPlanner.MODE_ONE_TAP, plan().mode)
        assertFalse(plan().nameThis)
        val idx = listOf(IndexEntry("old", t0 + min))
        val ref = plan(
            new = offer(code = refCode, candidates = listOf(c1, Candidate("r3", "e1"))),
            index = idx,
            existing = mapOf("old" to earlier(kind = OfferPlanner.KIND_REFERENCE, code = "8P")),
            requests = mapOf("r1" to req(c1), "r3" to req(Candidate("r3", "e1"))),
        )
        assertEquals(OfferPlanner.STATUS_REVIEW, ref.status)
        assertFalse(ref.nameThis)
    }

    @Test fun secondOpenPaymentForTheSameRequestShowsNamesOnBoth() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val p = plan(index = idx, existing = mapOf("old" to earlier()))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
        assertEquals(listOf("old"), p.showNames)
        assertTrue(p.nameThis)
    }

    @Test fun earlierOneTapIsDowngradedAndShowsNamesToo() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val p = plan(index = idx, existing = mapOf("old" to earlier(mode = OfferPlanner.MODE_ONE_TAP)))
        assertEquals(listOf("old"), p.downgrade)
        assertEquals(listOf("old"), p.showNames)
    }

    @Test fun earlierPaymentForAnotherRequestOnlyShowsNoNames() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val p = plan(index = idx, existing = mapOf("old" to earlier(requestIds = listOf("r2"))))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertTrue(p.showNames.isEmpty())
    }

    @Test fun reviewedClosedOrEqualReferencePaymentsShowNoNames() {
        val idx = listOf(IndexEntry("old", t0 + min))
        // Earlier offer in owner review: not open → no names.
        assertTrue(plan(index = idx, existing = mapOf("old" to earlier(status = OfferPlanner.STATUS_REVIEW))).showNames.isEmpty())
        // Earlier offer whose only request is cancelled: not active → no names.
        val closed = plan(
            new = offer(candidates = listOf(c2)),
            index = idx,
            existing = mapOf("old" to earlier(requestIds = listOf("r9"))),
            requests = mapOf("r2" to req(c2), "r9" to req(Candidate("r9", "e1"), status = "cancelled")),
        )
        assertTrue(closed.showNames.isEmpty())
        // Equal reference code: both go to owner review, nobody sees names.
        val ref = plan(
            new = offer(code = refCode),
            index = idx,
            existing = mapOf("old" to earlier(kind = OfferPlanner.KIND_REFERENCE, code = "8P")),
        )
        assertEquals(OfferPlanner.STATUS_REVIEW, ref.status)
        assertTrue(ref.showNames.isEmpty())
    }

    @Test fun firstNameHintIsTheFirstWordOfLettersOnly() {
        assertEquals("ZERIHUN", OfferPlanner.firstNameHint("ZERIHUN WALELGN"))
        assertEquals("ተስፋዬ", OfferPlanner.firstNameHint("  ተስፋዬ   ገብሩ "))
        assertEquals("O'Neil", OfferPlanner.firstNameHint("O'Neil Smith"))
        assertEquals("A".repeat(OfferPlanner.MAX_FIRST_NAME), OfferPlanner.firstNameHint("A".repeat(25) + " B"))
        assertNull(OfferPlanner.firstNameHint(null))
        assertNull(OfferPlanner.firstNameHint("   "))
    }

    @Test fun firstNameHintNeverCarriesADigitOfAnyScript() {
        assertNull(OfferPlanner.firstNameHint("0911223344"))
        assertNull(OfferPlanner.firstNameHint("Abebe2 Kebede"))
        assertNull(OfferPlanner.firstNameHint("\uFF21\uFF42\uFF11")) // full-width "Ab1"
        assertNull(OfferPlanner.firstNameHint("\u1369\u136A")) // Ethiopic numerals ፩፪
        assertNull(OfferPlanner.firstNameHint("\u0661\u0662")) // Arabic-Indic digits
        assertNull(OfferPlanner.firstNameHint("A****e")) // masked name: nothing useful, nothing sent
        assertNull(OfferPlanner.firstNameHint("+251911"))
    }

    // ── Owner 2026-11-01 (§7l): equal phone digits stay open (P1) but are flagged ──

    @Test fun equalPhoneDigitsForTheSameRequestAreFlaggedSameCode() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val p = plan(index = idx, existing = mapOf("old" to earlier(code = "1641")))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(listOf("old"), p.showNames)
        assertEquals(listOf("old"), p.sameCode)
    }

    @Test fun differentDigitsOrAnotherRequestAreNotSameCode() {
        val idx = listOf(IndexEntry("old", t0 + min))
        assertTrue(plan(index = idx, existing = mapOf("old" to earlier(code = "1111"))).sameCode.isEmpty())
        assertTrue(plan(index = idx, existing = mapOf("old" to earlier(code = "1641", requestIds = listOf("r2")))).sameCode.isEmpty())
    }

    @Test fun equalReferenceCodeIsReviewNotSameCode() {
        val idx = listOf(IndexEntry("old", t0 + min))
        val p = plan(
            new = offer(code = refCode),
            index = idx,
            existing = mapOf("old" to earlier(kind = OfferPlanner.KIND_REFERENCE, code = "8P")),
        )
        assertEquals(OfferPlanner.STATUS_REVIEW, p.status)
        assertTrue(p.sameCode.isEmpty())
    }

    @Test fun aThirdEntryIsReadLikeTheOthers() {
        // Owner 2026-11-01: up to 3 entries; one earlier hit still only opens the offer.
        val p = plan(requests = mapOf("r1" to req(c1).copy(attempts = listOf("0000", "1111", "1641"))))
        assertEquals(OfferPlanner.STATUS_OPEN, p.status)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
    }

    // ── §7n (owner 2026-11-01): 10-minute verify window; equal-digit group key ──

    @Test fun anOfferInsideItsVerifyWindowStillCompetesAfterItsRequestTime() {
        // r9 was created 25 min ago (its time + grace is over) but its offer was published 4 min ago.
        val r9 = req(Candidate("r9", "e1"), at = t0 + 3 * min - 25 * min)
        val idx = listOf(IndexEntry("old", t0 + min))
        val ex = mapOf("old" to earlier(requestIds = listOf("r9"), mode = OfferPlanner.MODE_ONE_TAP).copy(createdAtMs = t0 - min))
        val p = plan(index = idx, existing = ex, requests = mapOf("r1" to req(c1), "r9" to r9))
        // Still claimable → it competes: the earlier ONE_TAP is downgraded, the new one is LAST_FOUR.
        assertEquals(listOf("old"), p.downgrade)
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
    }

    @Test fun anOfferPastItsVerifyWindowAndRequestTimeNoLongerCompetes() {
        val r9 = req(Candidate("r9", "e1"), at = t0 + 3 * min - 25 * min)
        val idx = listOf(IndexEntry("old", t0 + min))
        val ex = mapOf("old" to earlier(requestIds = listOf("r9"), mode = OfferPlanner.MODE_ONE_TAP).copy(createdAtMs = t0 + 3 * min - 11 * min))
        val p = plan(index = idx, existing = ex, requests = mapOf("r1" to req(c1), "r9" to r9))
        assertTrue(p.downgrade.isEmpty())
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode)
    }

    @Test fun indexWindowCoversTheVerifyWindow() {
        // paidAt + 2 + 15 + 2 (request) + 10 (verify) ≤ WINDOW_MS.
        assertTrue(OfferPlanner.WINDOW_MS >= 29 * min)
        assertEquals(10 * min, OfferPlanner.VERIFY_WINDOW_MS)
    }

    @Test fun equalDigitsGetOneGroupKeyTheSmallestOfferId() {
        val idx = listOf(IndexEntry("bbb", t0 + min))
        val p = plan(index = idx, existing = mapOf("bbb" to earlier(id = "bbb", code = "1641")))
        assertEquals(listOf("bbb"), p.sameCode)
        assertEquals("bbb", p.sameCodeKey) // "bbb" < "new"
        val q = plan(index = idx, existing = mapOf("bbb" to earlier(id = "bbb", code = "1111")))
        assertNull(q.sameCodeKey)
    }

    // ── Owner 2026-11-03 (part 2, issue 2): claimed offers leave the index ──────────────────

    private fun claimedOffer(id: String) =
        ExistingOffer(id, OfferPlanner.STATUS_CLAIMED, OfferPlanner.MODE_LAST_FOUR, null, null, listOf("r9"))

    @Test fun tenClaimedOffersNeverOverflowAndLeaveTheIndex() {
        val idx = (1..10).map { IndexEntry("c$it", t0 + min) }
        val p = plan(index = idx, existing = idx.associate { it.offerId to claimedOffer(it.offerId) })
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(listOf("new"), p.indexEntries?.map { it.offerId })
        assertEquals(OfferPlanner.MODE_ONE_TAP, p.mode) // a claimed payment never competes
    }

    @Test fun nineClaimedAndOneOpenStillPublishesAndKeepsTheOpenOne() {
        val idx = (1..9).map { IndexEntry("c$it", t0 + min) } + IndexEntry("old", t0 + min)
        val ex = idx.filter { it.offerId != "old" }.associate { it.offerId to claimedOffer(it.offerId) } +
            ("old" to earlier())
        val p = plan(index = idx, existing = ex)
        assertEquals(Outcome.PUBLISH, p.outcome)
        assertEquals(listOf("old", "new"), p.indexEntries?.map { it.offerId })
        assertEquals(OfferPlanner.MODE_LAST_FOUR, p.mode)
    }

    @Test fun tenOpenOrUnreadableOffersStillOverflow() {
        val idx = (1..10).map { IndexEntry("o$it", t0 + min) }
        val open = idx.associate { it.offerId to earlier(id = it.offerId, requestIds = listOf("r1")) }
        assertEquals(Outcome.OVERFLOW, plan(index = idx, existing = open).outcome)
        // 9 claimed + 1 unreadable (no document) = 1 live → publishes; 10 unreadable → overflow.
        val mixed = idx.drop(1).associate { it.offerId to claimedOffer(it.offerId) }
        assertEquals(Outcome.PUBLISH, plan(index = idx, existing = mixed).outcome)
        assertEquals(Outcome.OVERFLOW, plan(index = idx, existing = emptyMap()).outcome)
    }

    // ── Owner 2026-11-03 (part 2, issue 1 / O91): add one request to an open offer ───────────

    private fun target(
        status: String = OfferPlanner.STATUS_OPEN,
        mode: String = OfferPlanner.MODE_LAST_FOUR,
        requests: List<String> = listOf("r1"),
        employees: List<String> = listOf("e1"),
        showNames: Boolean = false,
        paidAt: Long = t0 + 2 * min,
        amount: Long = 10_000,
    ) = AppendTarget("b", status, mode, amount, "telebirr", paidAt, requests, employees, showNames)

    private val c3 = Candidate("r3", "e1")
    private val r1Confirmed = mapOf("r1" to req(c1, status = "confirmed"))

    @Test fun leftOverPaymentIsAddedToARequestMadeOneMinuteLater() {
        val p = OfferPlanner.planAppend(target(), c3, req(c3, at = t0 + 3 * min), r1Confirmed, t0 + 4 * min)
        assertNotNull(p)
        assertEquals(listOf("r1", "r3"), p!!.requestIds)
        assertEquals(listOf("e1"), p.employeeIds)
        assertFalse(p.downgrade)
        assertFalse(p.showNames) // #1 is closed: one open request of his → no names
    }

    @Test fun withHisFirstRequestStillOpenNamesAreShown() {
        val p = OfferPlanner.planAppend(target(), c3, req(c3, at = t0 + 3 * min), mapOf("r1" to req(c1)), t0 + 4 * min)
        assertTrue(p!!.showNames)
    }

    @Test fun anotherEmployeesRequestIsAddedWithoutNames() {
        val c4 = Candidate("r4", "e2")
        val p = OfferPlanner.planAppend(target(), c4, req(c4, at = t0 + 3 * min), mapOf("r1" to req(c1)), t0 + 4 * min)
        assertEquals(listOf("e1", "e2"), p!!.employeeIds)
        assertFalse(p.showNames)
    }

    @Test fun oneTapBecomesLastFourWhenARequestIsAdded() {
        val p = OfferPlanner.planAppend(
            target(mode = OfferPlanner.MODE_ONE_TAP), c3, req(c3, at = t0 + 3 * min), r1Confirmed, t0 + 4 * min,
        )
        assertTrue(p!!.downgrade)
    }

    @Test fun neverAddedOutsideTheWindowOrToAClosedOffer() {
        val now = t0 + 6 * min
        // Made 3 min after the payment (> 2 min): another customer's request.
        assertNull(OfferPlanner.planAppend(target(), c3, req(c3, at = t0 + 5 * min), r1Confirmed, now))
        // Request already over (+2 grace passed).
        assertNull(OfferPlanner.planAppend(target(), c3, req(c3, at = t0 + 3 * min), r1Confirmed, t0 + 11 * min))
        val ok = req(c3, at = t0 + 3 * min)
        assertNull(OfferPlanner.planAppend(target(status = OfferPlanner.STATUS_CLAIMED), c3, ok, r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(status = OfferPlanner.STATUS_REVIEW), c3, ok, r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(requests = listOf("r1", "r3")), c3, ok, r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(amount = 20_000), c3, ok, r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(), c3, ok.copy(status = "cancelled"), r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(), c3, ok.copy(attempts = listOf("1641")), r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(), c3, null, r1Confirmed, now))
        assertNull(OfferPlanner.planAppend(target(), Candidate("r3", "e9"), ok, r1Confirmed, now)) // other employee's id
        val ten = (1..10).map { "q$it" }
        assertNull(OfferPlanner.planAppend(target(requests = ten), c3, ok, r1Confirmed, now))
    }

    // Review 2026-11-03: a revived payment must keep the publish-time protections.
    @Test fun appendIsRefusedWhenAnotherOfferHasTheSameCodeOrIsOneTap() {
        val idx = listOf(IndexEntry("b", t0 + 2 * min), IndexEntry("c", t0 + 3 * min))
        val now = t0 + 4 * min
        fun safe(c: ExistingOffer?, overflow: Long? = null, index: List<IndexEntry> = idx) = OfferPlanner.appendSafe(
            "b", OfferPlanner.KIND_REFERENCE, "8P", index, if (c == null) emptyMap() else mapOf("c" to c), overflow, now,
        )
        val sameRef = earlier(id = "c", kind = OfferPlanner.KIND_REFERENCE, code = "8P")
        assertFalse(safe(sameRef))                                                    // §3q
        assertFalse(safe(sameRef.copy(status = OfferPlanner.STATUS_REVIEW)))
        assertTrue(safe(sameRef.copy(status = OfferPlanner.STATUS_CLAIMED)))           // final: ignored
        assertTrue(safe(earlier(id = "c", kind = OfferPlanner.KIND_REFERENCE, code = "9Q")))
        assertFalse(safe(earlier(id = "c", mode = OfferPlanner.MODE_ONE_TAP, code = "9999"))) // Q3
        assertFalse(safe(null))                                                        // unreadable
        assertFalse(safe(earlier(id = "c", code = "9999"), overflow = now + 1))        // quarantine
        assertFalse(safe(earlier(id = "c", code = "9999"), index = listOf(IndexEntry("c", t0 + 3 * min)))) // b not indexed
        assertFalse(OfferPlanner.appendSafe("b", null, null, idx, emptyMap(), null, now))  // own code unknown
    }

    // ── Owner 2026-11-03 (part 2, issue 4 / O85): receipt fields ────────────────────────────

    @Test fun maskedAccountNeverShowsMoreThanFirstFourAndLastFour() {
        assertEquals("2519****7951", OfferPlanner.maskAccount("2519****7951"))
        assertEquals("2519****7951", OfferPlanner.maskAccount("251911****7951"))
        assertEquals("****7951", OfferPlanner.maskAccount("****7951"))
        assertEquals("****7951", OfferPlanner.maskAccount("0911227951")) // unmasked: last 4 only
        assertNull(OfferPlanner.maskAccount("2519****79"))
        assertNull(OfferPlanner.maskAccount(null))
    }

    @Test fun receiptReferenceIsLettersAndDigitsOnly() {
        assertEquals("DJD3R1UW8P", OfferPlanner.receiptReference(" DJD3R1UW8P "))
        assertNull(OfferPlanner.receiptReference("DJD-3R1"))
        assertNull(OfferPlanner.receiptReference("AB1"))
        assertNull(OfferPlanner.receiptReference(null))
    }
}
