package com.example.paybirr

import com.example.paybirr.PaymentMatcher.CodeKind
import com.example.paybirr.PaymentMatcher.Outcome
import com.example.paybirr.PaymentMatcher.Payment
import com.example.paybirr.PaymentMatcher.Request
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Task 6 part A (v6): plain JVM tests (no Robolectric) for the matcher and the bank SMS time. */
class PaymentMatcherTest {
    private val min = 60_000L
    private val t0 = 1_760_000_000_000L

    private fun pay(amount: Long = 10_000, bank: String = "telebirr", at: Long = t0 + 2 * min, arrival: Long? = at) =
        Payment(amount, bank, at, arrival)

    private fun req(id: String, emp: String = "e1", amount: Long = 10_000, bank: String? = "telebirr", at: Long = t0, ext: Int = 0) =
        Request(id, emp, amount, bank, at, ext)

    private fun decide(
        payments: List<Payment>,
        requests: List<Request>,
        employees: Int? = 1,
        taken: Set<String> = emptySet(),
        offers: Set<String> = emptySet(),
        now: Long = payments.maxOf { it.arrivalMs ?: it.paidAtMs },
    ) = PaymentMatcher.decideBatch(payments, requests, taken, offers, employees, now)

    private fun one(p: Payment, requests: List<Request>, employees: Int? = 1, now: Long = p.arrivalMs ?: p.paidAtMs) =
        decide(listOf(p), requests, employees, now = now).single()

    // ── window: createdAt − 2 min … expiresAt (5 min, +5 per extension, max 15) ──

    @Test fun lifeIsFiveMinutesPlusFivePerExtensionCappedAtFifteen() {
        assertEquals(t0 + 5 * min, req("r", ext = 0).expiresAtMs)
        assertEquals(t0 + 10 * min, req("r", ext = 1).expiresAtMs)
        assertEquals(t0 + 15 * min, req("r", ext = 2).expiresAtMs)
        assertEquals(t0 + 15 * min, req("r", ext = 9).expiresAtMs)
        assertEquals(t0 + 5 * min, req("r", ext = -3).expiresAtMs)
        assertEquals(15 * min, PaymentMatcher.MAX_LIFE_MS)
    }

    @Test fun windowEdgesWithoutExtension() {
        val r = listOf(req("r1"))
        // §8b: the grace before a request is 3 min.
        assertEquals(3 * min, PaymentMatcher.GRACE_BEFORE_REQUEST_MS)
        assertEquals(Outcome.ONE_TAP, one(pay(at = t0 - 3 * min), r).outcome)
        assertEquals(Outcome.NO_CANDIDATE, one(pay(at = t0 - 3 * min - 1), r).outcome)
        assertEquals(Outcome.ONE_TAP, one(pay(at = t0 + 5 * min), r).outcome)
        // Just after expiry: waits while the [+5] decision is open; afterwards not a fit.
        assertEquals(Outcome.AWAIT_EXTENSION, one(pay(at = t0 + 5 * min + 1), r).outcome)
        assertEquals(Outcome.NO_CANDIDATE, one(pay(at = t0 + 5 * min + 1), r, now = t0 + 7 * min + 1).outcome)
    }

    @Test fun extensionWidensWindow() {
        assertEquals(Outcome.ONE_TAP, one(pay(at = t0 + 9 * min), listOf(req("r1", ext = 1))).outcome)
        assertEquals(Outcome.AWAIT_EXTENSION, one(pay(at = t0 + 10 * min + 1), listOf(req("r1", ext = 1))).outcome)
        assertEquals(
            Outcome.NO_CANDIDATE,
            one(pay(at = t0 + 10 * min + 1), listOf(req("r1", ext = 1)), now = t0 + 12 * min + 1).outcome,
        )
        assertEquals(Outcome.ONE_TAP, one(pay(at = t0 + 15 * min), listOf(req("r1", ext = 2))).outcome)
    }

    @Test fun amountMustBeExact() {
        assertEquals(Outcome.NO_CANDIDATE, one(pay(amount = 10_001), listOf(req("r1"))).outcome)
    }

    @Test fun bankMustBeEqualAndPresent() {
        assertEquals(Outcome.NO_CANDIDATE, one(pay(), listOf(req("r1", bank = "cbe"))).outcome)
        assertEquals(Outcome.NO_CANDIDATE, one(pay(), listOf(req("r1", bank = null))).outcome)
    }

    @Test fun underTenBirrIsIneligible() {
        assertEquals(Outcome.INELIGIBLE, one(pay(amount = 999), listOf(req("r1", amount = 999))).outcome)
        assertEquals(Outcome.ONE_TAP, one(pay(amount = 1000), listOf(req("r1", amount = 1000))).outcome)
    }

    @Test fun aboveFiftyThousandIsKeptButNeverMatched() {
        // Even an equal request (impossible in rules) must not take it (owner D5, 2026-11-10).
        assertEquals(Outcome.INELIGIBLE, one(pay(amount = 5_000_001), listOf(req("r1", amount = 5_000_001))).outcome)
        assertEquals(false, PaymentMatcher.matchableAmount(30_000_000L))
        assertEquals(true, PaymentMatcher.matchableAmount(5_000_000L))
        assertEquals(true, PaymentMatcher.matchableAmount(1_000L))
        assertEquals(false, PaymentMatcher.matchableAmount(999L))
    }

    // ── ONE_TAP only when every condition holds; otherwise LAST_FOUR ──

    @Test fun oneTapNeedsExactlyOneAcceptedEmployee() {
        val d = one(pay(), listOf(req("r1")), employees = 1)
        assertEquals(Outcome.ONE_TAP, d.outcome)
        assertEquals("r1", d.request?.requestId)
        assertEquals(Outcome.LAST_FOUR, one(pay(), listOf(req("r1")), employees = 2).outcome)
        assertEquals(Outcome.LAST_FOUR, one(pay(), listOf(req("r1")), employees = 0).outcome)
    }

    @Test fun unknownEmployeeCountFailsClosedToLastFour() {
        val d = one(pay(), listOf(req("r1")), employees = null)
        assertEquals(Outcome.LAST_FOUR, d.outcome)
        assertNull(d.request)
        assertEquals(listOf("r1"), d.candidates.map { it.requestId })
    }

    // Owner 2026-11-01 (§7l): ONE_TAP only below 300 birr (was 500).
    @Test fun threeHundredBirrOrMoreIsLastFour() {
        assertEquals(Outcome.ONE_TAP, one(pay(amount = 29_999), listOf(req("r1", amount = 29_999))).outcome)
        assertEquals(Outcome.LAST_FOUR, one(pay(amount = 30_000), listOf(req("r1", amount = 30_000))).outcome)
        assertEquals(Outcome.LAST_FOUR, one(pay(amount = 30_001), listOf(req("r1", amount = 30_001))).outcome)
        assertEquals(Outcome.LAST_FOUR, one(pay(amount = 49_999), listOf(req("r1", amount = 49_999))).outcome)
    }

    @Test fun twoSameRequestsForOnePaymentIsLastFourWithBothCandidates() {
        val d = one(pay(), listOf(req("r1"), req("r2", at = t0 + min)))
        assertEquals(Outcome.LAST_FOUR, d.outcome)
        assertEquals(setOf("r1", "r2"), d.candidates.map { it.requestId }.toSet())
    }

    @Test fun twoSamePaymentsForOneRequestAreBothLastFour() {
        val ds = decide(listOf(pay(at = t0 + min), pay(at = t0 + 2 * min)), listOf(req("r1")))
        assertEquals(listOf(Outcome.LAST_FOUR, Outcome.LAST_FOUR), ds.map { it.outcome })
    }

    @Test fun earlierOfferOfSameAmountAndBankBlocksOneTap() {
        val offers = setOf(PaymentMatcher.offerKey(10_000, "telebirr"))
        assertEquals(Outcome.LAST_FOUR, decide(listOf(pay()), listOf(req("r1")), offers = offers).single().outcome)
        val other = setOf(PaymentMatcher.offerKey(20_000, "telebirr"))
        assertEquals(Outcome.ONE_TAP, decide(listOf(pay()), listOf(req("r1")), offers = other).single().outcome)
    }

    @Test fun requestAlreadyGivenToOneTapMakesNewPaymentLastFour() {
        val d = decide(listOf(pay()), listOf(req("r1")), taken = setOf("r1")).single()
        assertEquals(Outcome.LAST_FOUR, d.outcome)
    }

    @Test fun differentAmountsInOneBatchAreIndependent() {
        val ds = decide(
            listOf(pay(amount = 10_000), pay(amount = 20_000)),
            listOf(req("a", amount = 10_000), req("b", amount = 20_000)),
        )
        assertEquals(listOf("a", "b"), ds.map { it.request?.requestId })
        assertTrue(ds.all { it.outcome == Outcome.ONE_TAP })
    }

    @Test fun threeCustomersSameAmountAllLastFour() {
        val reqs = listOf(req("a", emp = "e1"), req("b", emp = "e2"), req("c", emp = "e1", at = t0 + min))
        val ds = decide(listOf(pay(at = t0 + 2 * min)), reqs, employees = 2)
        assertEquals(Outcome.LAST_FOUR, ds.single().outcome)
        assertEquals(3, ds.single().candidates.size)
    }

    @Test fun resultOrderFollowsInput() {
        val ds = decide(listOf(pay(amount = 999), pay(), pay(amount = 30_000)), listOf(req("r1")))
        assertEquals(listOf(Outcome.INELIGIBLE, Outcome.ONE_TAP, Outcome.NO_CANDIDATE), ds.map { it.outcome })
    }

    // ── Q1: late SMS / dead request → owner review; Bug #1: open [+5] decision waits ──

    @Test fun paidMinute4ArrivedMinute9IsLateNotOffered() {
        val d = one(pay(at = t0 + 4 * min, arrival = t0 + 9 * min), listOf(req("r1")))
        assertEquals(Outcome.LATE, d.outcome)
        assertNull(d.request)
    }

    @Test fun arrivalExactlyAtExpiryStillFits() {
        assertEquals(Outcome.ONE_TAP, one(pay(at = t0 + 4 * min, arrival = t0 + 5 * min), listOf(req("r1"))).outcome)
    }

    @Test fun unknownArrivalNeverMatchesGoesToOwner() {
        assertEquals(Outcome.LATE, one(pay(at = t0 + 2 * min, arrival = null), listOf(req("r1")), now = t0 + 3 * min).outcome)
    }

    @Test fun ownerPhoneOfflineUntilRequestDeadIsLate() {
        val p = pay(at = t0 + 2 * min, arrival = t0 + 3 * min)
        assertEquals(Outcome.ONE_TAP, one(p, listOf(req("r1")), now = t0 + 7 * min).outcome) // expiry + 2 min
        assertEquals(Outcome.LATE, one(p, listOf(req("r1")), now = t0 + 7 * min + 1).outcome)
    }

    @Test fun smsJustAfterExpiryWaitsForTheExtensionDecision() {
        // Paid 10:02, SMS 10:05:10, employee has not answered the dialog yet.
        val p = pay(at = t0 + 2 * min, arrival = t0 + 5 * min + 10_000)
        val d = one(p, listOf(req("r1")), now = t0 + 5 * min + 10_000)
        assertEquals(Outcome.AWAIT_EXTENSION, d.outcome)
        assertEquals(t0 + 7 * min, d.retryAtServerMs)
        // Employee tapped +5 → next check fits.
        assertEquals(Outcome.ONE_TAP, one(p, listOf(req("r1", ext = 1)), now = t0 + 7 * min + 15_000).outcome)
        // No tap → decision closed → owner review.
        assertEquals(Outcome.LATE, one(p, listOf(req("r1")), now = t0 + 7 * min + 15_000).outcome)
    }

    @Test fun paymentAfterExpiryWaitsThenIsPrivateIfNotExtended() {
        val p = pay(at = t0 + 6 * min, arrival = t0 + 6 * min)
        assertEquals(Outcome.AWAIT_EXTENSION, one(p, listOf(req("r1"))).outcome)
        assertEquals(Outcome.NO_CANDIDATE, one(p, listOf(req("r1")), now = t0 + 7 * min + 1).outcome)
    }

    @Test fun noWaitWhenNoExtensionLeft() {
        val p = pay(at = t0 + 14 * min, arrival = t0 + 15 * min + 30_000)
        assertEquals(Outcome.LATE, one(p, listOf(req("r1", ext = 2))).outcome)
    }

    // ── Q3: an earlier unconfirmed ONE_TAP becomes LAST_FOUR ──

    @Test fun earlierOneTapWithSameKeyIsDowngradedOthersKept() {
        val k = PaymentMatcher.offerKey(10_000, "telebirr")
        val earlier = listOf(
            PaymentMatcher.EarlierOffer("old1", k),
            PaymentMatcher.EarlierOffer("old2", PaymentMatcher.offerKey(20_000, "telebirr")),
            PaymentMatcher.EarlierOffer("new1", k),
        )
        assertEquals(listOf("old1"), PaymentMatcher.oneTapToDowngrade(earlier, setOf(k), setOf("new1")))
        assertTrue(PaymentMatcher.oneTapToDowngrade(earlier, emptySet(), emptySet()).isEmpty())
    }

    // ── LAST_FOUR code: phone/account digits, reference only as fallback ──

    @Test fun codeIsLastFourOfTelebirrPhone() {
        val c = PaymentMatcher.verificationCode("2519****1641", "CJD4K2L9XQ")
        assertEquals(CodeKind.PHONE_OR_ACCOUNT, c?.kind)
        assertEquals("1641", c?.value)
        assertEquals("1641", PaymentMatcher.verificationCode("2519 **** 1641", null)?.value)
    }

    @Test fun codeIsLastFourOfCbeAccount() {
        assertEquals("5372", PaymentMatcher.verificationCode("1**5372", null)?.value)
    }

    @Test fun codeFallsBackToLastTwoOfReferenceOnlyWhenNumberMissingOrTooMasked() {
        val missing = PaymentMatcher.verificationCode(null, "cjd4k2l9xq")
        assertEquals(CodeKind.REFERENCE, missing?.kind)
        assertEquals("XQ", missing?.value)
        assertEquals("8P", PaymentMatcher.verificationCode(null, "DJD3R1UW8P")?.value)
        val masked = PaymentMatcher.verificationCode("2519*****641", "AB12CD34")
        assertEquals(CodeKind.REFERENCE, masked?.kind)
        assertEquals("34", masked?.value)
        assertEquals("AB", PaymentMatcher.verificationCode(null, "AB")?.value)
        assertNull(PaymentMatcher.verificationCode(null, "A"))
        assertNull(PaymentMatcher.verificationCode("", ""))
    }

    @Test fun digitEntryIsExactDigitsOnlyNoLetterLookalikes() {
        val code = PaymentMatcher.verificationCode("2519****1001", null)!!
        assertTrue(PaymentMatcher.entryMatches("1001", code))
        assertTrue(PaymentMatcher.entryMatches(" 1001 ", code))
        assertFalse(PaymentMatcher.entryMatches("I00I", code)) // owner: no I≡1
        assertFalse(PaymentMatcher.entryMatches("1OO1", code)) // owner: no O≡0
        assertFalse(PaymentMatcher.entryMatches("101", code))
        assertFalse(PaymentMatcher.entryMatches("10011", code))
        assertFalse(PaymentMatcher.entryMatches("1002", code))
        assertFalse(PaymentMatcher.entryMatches(null, code))
    }

    @Test fun referenceEntryIsTwoCharsIgnoresCaseOnly() {
        val code = PaymentMatcher.verificationCode(null, "XYZL9XQ")!!
        assertTrue(PaymentMatcher.entryMatches("xq", code))
        assertTrue(PaymentMatcher.entryMatches(" XQ ", code))
        assertFalse(PaymentMatcher.entryMatches("X0", code)) // Q ≠ 0
        assertFalse(PaymentMatcher.entryMatches("9XQ", code)) // exactly 2
        assertFalse(PaymentMatcher.entryMatches("L9XQ", code))
        assertFalse(PaymentMatcher.entryMatches("X", code))
        val io = PaymentMatcher.verificationCode(null, "DJ78I6MCSI")!!
        assertTrue(PaymentMatcher.entryMatches("si", io))
        assertFalse(PaymentMatcher.entryMatches("S1", io)) // I ≠ 1 (owner: no lookalikes)
    }

    @Test fun phoneEntryStaysFourDigits() {
        val code = PaymentMatcher.verificationCode("2519****1641", "DJD3R1UW8P")!!
        assertFalse(PaymentMatcher.entryMatches("41", code))
        assertFalse(PaymentMatcher.entryMatches("8P", code))
        assertTrue(PaymentMatcher.entryMatches("1641", code))
    }

    @Test fun bankTimeMustAgreeWithArrival() {
        val arrival = 1_791_894_336_000L // 13/10/2026 15:25:36 EAT
        fun pt(bankTime: Long?) = BankEventTime.paymentTime(arrival, bankTime, "telebirr")
        val known = pt(arrival - 2 * min)
        assertTrue(known is BankEventTime.PaymentTime.Known)
        assertEquals(arrival - 2 * min, (known as BankEventTime.PaymentTime.Known).ms)
        // delayed SMS (no signal ~1 h 50 min) is still genuine
        assertTrue(pt(arrival - 110 * min) is BankEventTime.PaymentTime.Known)
        // older than 2 h (e.g. another day), or in the future beyond 5 min skew → suspect
        assertEquals(BankEventTime.PaymentTime.Suspect, pt(arrival - 121 * min))
        assertEquals(BankEventTime.PaymentTime.Suspect, pt(arrival - 5 * 24 * 60 * min))
        assertEquals(BankEventTime.PaymentTime.Suspect, pt(arrival + 6 * min))
        assertTrue(pt(arrival + 4 * min) is BankEventTime.PaymentTime.Known)
    }

    @Test fun telebirrWithoutTimeIsSuspectCbeIsUnchecked() {
        val arrival = 1_791_894_336_000L
        assertEquals(BankEventTime.PaymentTime.Suspect, BankEventTime.paymentTime(arrival, null, "telebirr"))
        assertEquals(arrival, (BankEventTime.paymentTime(arrival, null, "cbe") as BankEventTime.PaymentTime.Known).ms)
    }

    @Test fun unknownArrivalUsesBankTimeOrOwnerReview() {
        assertEquals(5L, (BankEventTime.paymentTime(null, 5L, "telebirr") as BankEventTime.PaymentTime.Known).ms)
        assertEquals(BankEventTime.PaymentTime.Unknown, BankEventTime.paymentTime(null, null, "telebirr"))
        assertEquals(BankEventTime.PaymentTime.Unknown, BankEventTime.paymentTime(null, null, "cbe"))
    }

    @Test fun bankAliases() {
        assertEquals("telebirr", PaymentMatcher.bankForProvider("telebirr"))
        assertEquals("cbe", PaymentMatcher.bankForProvider("cbe_birr"))
        assertEquals("boa", PaymentMatcher.bankForProvider("abyssinia"))
        assertNull(PaymentMatcher.bankForProvider("unknown"))
        assertNull(PaymentMatcher.bankForProvider(null))
    }

    @Test fun telebirrEnglishTimeIsEastAfricaTime() {
        val sms = "You have received ETB 1.00 from Zerihun Walelgn(2519****1641)  on 13/10/2026 15:25:36. " +
            "Your transaction number is DJD3R1UW8P."
        // 15:25:36 at UTC+3 = 12:25:36 UTC.
        assertEquals(1_791_894_336_000L, BankEventTime.telebirrMs(sms))
    }

    @Test fun telebirrAmharicTimeSameClockAsEnglish() {
        val sms = "ከ Abebaw Abebe(2519****1641) 1.00 ብር በ 07/10/2026 03:49:37 ተቀብለዋል፡፡ የሂሳብ እንቅስቃሴ ቁጥርዎ DJ78I6MCSM ነዉ፡፡"
        // 03:49:37 at UTC+3 = 00:49:37 UTC.
        assertEquals(1_791_334_177_000L, BankEventTime.telebirrMs(sms))
    }

    @Test fun telebirrTimeAbsentOrInvalidIsNull() {
        assertNull(BankEventTime.telebirrMs("received ETB 1.00 on 31/02/2026 10:00:00."))
        assertNull(BankEventTime.telebirrMs("ከ A 1.00 ብር በ 07/10/2026 25:49:37 ተቀብለዋል"))
        assertNull(BankEventTime.telebirrMs("Thanks for Banking with CBE."))
    }

    // ── F2/P4 (owner 2026-10-27…30): NO_CANDIDATE rechecks every 3 s for 30 s from SMS arrival ──

    private val sec = 1_000L
    private fun next(paid: Long, arrival: Long?, queryStart: Long) =
        PaymentMatcher.nextNoCandidateRecheck(paid, arrival, queryStart)

    @Test fun noCandidateRecheckIsTheNextStepAfterTheQueryStart() {
        val paid = t0
        assertEquals(paid + 3 * sec, next(paid, paid, paid))
        assertEquals(paid + 6 * sec, next(paid, paid, paid + 3 * sec))
        assertEquals(paid + 12 * sec, next(paid, paid, paid + 9 * sec))
        assertEquals(paid + 30 * sec, next(paid, paid, paid + 27 * sec))
        assertEquals(paid + 45 * sec, next(paid, paid, paid + 30 * sec))
        // A late worker skips missed steps instead of running them all.
        assertEquals(paid + 135 * sec, next(paid, paid, paid + 100 * sec))
    }

    @Test fun stepsCountFromSmsArrivalNotFromTheBankTime() {
        // Owner phone test 2026-10-30: the SMS reached the phone 20 s after the bank time.
        val paid = t0
        val arrival = t0 + 20 * sec
        assertEquals(arrival + 3 * sec, next(paid, arrival, arrival))
        assertEquals(arrival + 6 * sec, next(paid, arrival, arrival + 3 * sec))
        // Unknown arrival → bank time, as before.
        assertEquals(paid + 3 * sec, next(paid, null, paid))
        // A bank time AFTER arrival (phone clock skew) never moves the steps earlier.
        assertEquals(paid + 3 * sec, next(paid, paid - 10 * sec, paid))
    }

    @Test fun lateArrivalKeepsTheOldEndPaidAtPlusGracePlusFifteen() {
        val last = t0 + PaymentMatcher.GRACE_BEFORE_REQUEST_MS + 15_000L
        // Arrival 100 s late: anchor+45 = 145 s and later steps are past the end → the end itself.
        val arrival = t0 + 100 * sec
        assertEquals(arrival + 30 * sec, next(t0, arrival, arrival + 27 * sec))
        assertEquals(last, next(t0, arrival, arrival + 31 * sec))
        assertNull(next(t0, arrival, last))
        // Arrival after the end: nothing to wait for.
        assertNull(next(t0, last + 5 * sec, last + 5 * sec))
    }

    @Test fun runDueAtAStepWithAnEarlierClockReadingCountsAsThatStep() {
        // Review F2: a fresh token reading may put "now" up to ~1 s early. Never the same step twice.
        assertEquals(t0 + 9 * sec, next(t0, t0, t0 + 5_200L))
        assertEquals(t0 + 18 * sec, next(t0, t0, t0 + 14 * sec))
        assertEquals(t0 + 60 * sec, next(t0, t0, t0 + 44 * sec))
    }

    @Test fun noCandidateRechecksEndAtGracePlusFifteenSecondsMinusTolerance() {
        val last = t0 + PaymentMatcher.GRACE_BEFORE_REQUEST_MS + 15_000L
        val tol = PaymentMatcher.RECHECK_STEP_TOLERANCE_MS
        assertEquals(last, next(t0, t0, last - tol - 1))
        assertNull(next(t0, t0, last - tol))
        assertNull(next(t0, t0, t0 + 10 * min))
        // The final query still starts well after the last legal request (paidAt + grace).
        assertTrue(last - tol > t0 + PaymentMatcher.GRACE_BEFORE_REQUEST_MS + 10 * sec)
    }

    @Test fun noCandidateRecheckBeforeThePaymentTimeStartsAtTheFirstStep() {
        // Clock offset can put the query start slightly before paidAt.
        assertEquals(t0 + 3 * sec, next(t0, t0, t0 - 5 * sec))
    }

    @Test fun noCandidateRecheckStepsAreIncreasingAndInsideTheBoundOfTheOldSingleRecheck() {
        val steps = PaymentMatcher.NO_CANDIDATE_RECHECKS_MS
        assertEquals(15, steps.size) // §8b: +135 s
        assertEquals(3_000L, steps.first())
        for (i in 1 until 10) assertEquals(3_000L, steps[i] - steps[i - 1])
        for (i in 1 until steps.size) assertTrue(steps[i] - steps[i - 1] > PaymentMatcher.RECHECK_STEP_TOLERANCE_MS)
        // Old single recheck was grace + 30 s: the window never gets longer.
        assertTrue(steps.last() < PaymentMatcher.GRACE_BEFORE_REQUEST_MS + 30_000L)
        assertTrue(steps.last() > PaymentMatcher.GRACE_BEFORE_REQUEST_MS)
    }

    // ── owner 2026-10-30: only offers not yet published block ONE_TAP locally ──

    @Test fun onlyUnpublishedOrRetryingOffersCountLocally() {
        assertTrue(PaymentMatcher.isLocalOnlyOffer(null))
        assertTrue(PaymentMatcher.isLocalOnlyOffer(NativePaymentDatabase.OFFER_RETRY))
        for (published in listOf(
            NativePaymentDatabase.OFFER_OPEN, NativePaymentDatabase.OFFER_CLAIMED, NativePaymentDatabase.OFFER_REVIEW,
            NativePaymentDatabase.OFFER_PUBLISHED, NativePaymentDatabase.OFFER_LATE, NativePaymentDatabase.OFFER_NO_CODE,
            NativePaymentDatabase.OFFER_OVERFLOW, NativePaymentDatabase.OFFER_DENIED, NativePaymentDatabase.OFFER_FAILED,
        )) {
            assertFalse(published, PaymentMatcher.isLocalOnlyOffer(published))
        }
    }

    @Test fun afterAConfirmedOneTapTheNextSamePaymentIsOneTapAgain() {
        // Owner phone test 2026-10-30: 10 birr confirmed by ONE_TAP; queue empty; 10 birr again.
        // The first row is published (state "open"/"claimed") → not a local key → ONE_TAP;
        // OfferPlanner then sees the earlier offer claimed → not active (OfferPlannerTest).
        val p = pay(amount = 1_000)
        val r = req("r2", amount = 1_000)
        assertEquals(Outcome.ONE_TAP, one(p, listOf(r)).outcome)
        val stillLocal = decide(listOf(p), listOf(r), offers = setOf(PaymentMatcher.offerKey(1_000, "telebirr"))).single()
        assertEquals(Outcome.LAST_FOUR, stillLocal.outcome)
    }
}
