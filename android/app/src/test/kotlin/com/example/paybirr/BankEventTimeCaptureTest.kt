package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Test

/** O104 (§8a): bank date/time judged at capture, offline. Plain JVM. */
class BankEventTimeCaptureTest {
    private val t0 = 1_793_000_000_000L
    private val min = 60_000L

    @Test fun fittingBankTimeIsNotSuspect() {
        assertEquals(false, BankEventTime.suspectAtCapture(t0, 0L, t0 - 3 * min, "telebirr"))
        assertEquals(false, BankEventTime.suspectAtCapture(t0, 0L, t0 + 4 * min, "telebirr"))
    }

    @Test fun oldOrFutureBankTimeIsSuspect() {
        assertEquals(true, BankEventTime.suspectAtCapture(t0, 0L, t0 - 3 * 60 * min, "telebirr")) // 3 h old
        assertEquals(true, BankEventTime.suspectAtCapture(t0, 0L, t0 + 10 * min, "telebirr")) // ahead
        assertEquals(true, BankEventTime.suspectAtCapture(t0, 0L, t0 - 2 * 24 * 60 * min, "telebirr")) // old date
    }

    @Test fun telebirrWithoutATimeIsSuspectOtherBanksAreNot() {
        assertEquals(true, BankEventTime.suspectAtCapture(t0, 0L, null, "telebirr"))
        assertEquals(false, BankEventTime.suspectAtCapture(t0, 0L, null, "cbe"))
        assertEquals(false, BankEventTime.suspectAtCapture(t0, 0L, null, ""))
    }

    @Test fun theServerOffsetIsApplied() {
        // Phone 20 min behind the server: the bank time fits once the offset is added.
        assertEquals(false, BankEventTime.suspectAtCapture(t0 - 20 * min, 20 * min, t0, "telebirr"))
        assertEquals(true, BankEventTime.suspectAtCapture(t0 - 20 * min, 0L, t0, "telebirr"))
    }

    @Test fun phoneClockOnlyWhenAutomaticAndNotReset() {
        assertEquals(true, BankEventTime.phoneClockUsable(true, t0))
        assertEquals(false, BankEventTime.phoneClockUsable(false, t0)) // hand-set clock
        assertEquals(false, BankEventTime.phoneClockUsable(true, 1_262_304_000_000L)) // reset to 2010
    }

    @Test fun unknownClockNeverMarksSuspect() {
        // A hand-set phone clock must not lock a real payment out; the matcher checks it online.
        assertEquals(false, BankEventTime.suspectAtCapture(t0, null, t0 - 3 * 60 * min, "telebirr"))
        assertEquals(false, BankEventTime.suspectAtCapture(t0, null, null, "telebirr"))
    }

    // ── O120: an older SMS in an updated notification keeps its own time ──

    @Test fun theNewestMessageUsesTheNormalArrival() {
        assertEquals(null, BankEventTime.ownMessageArrivalMs(t0, t0, t0))
        assertEquals(null, BankEventTime.ownMessageArrivalMs(t0, null, t0))
    }

    @Test fun anOlderMessageKeepsItsOwnTime() {
        // 8:04 payment re-shown by a 9:00 SMS: arrival stays 8:04, not 9:00.
        assertEquals(t0 - 56 * min, BankEventTime.ownMessageArrivalMs(t0 - 56 * min, t0, t0))
    }

    @Test fun noMessageTimeUsesTheNormalArrival() {
        assertEquals(null, BankEventTime.ownMessageArrivalMs(null, t0, t0))
        assertEquals(null, BankEventTime.ownMessageArrivalMs(0L, t0, t0))
    }

    @Test fun ownTimeIsNeverLaterThanThePost() {
        assertEquals(t0, BankEventTime.ownMessageArrivalMs(t0 + 1 * min, t0 + 2 * min, t0))
    }

    @Test fun cbeArrivalIsThePaymentTimeAndIsNotSuspect() {
        val own = BankEventTime.ownMessageArrivalMs(t0 - 56 * min, t0, t0)!!
        assertEquals(false, BankEventTime.suspectAtCapture(own, 0L, null, "cbe"))
        val time = BankEventTime.paymentTime(own, null, "cbe") as BankEventTime.PaymentTime.Known
        assertEquals(own, time.ms)
    }

    // ── O120 per stored payment (review finding 3) ──

    private val older = listOf((t0 - 56 * min) to "REFOLD", (t0 - 30 * min) to "REFMID")

    @Test fun aPaymentFromAnOlderMessageKeepsItsTime() {
        assertEquals(t0 - 56 * min, BankEventTime.ownArrivalForPayment(t0 - 56 * min, "REFOLD", older, t0, t0))
    }

    @Test fun aPaymentReadFromATimelessMirrorFindsItsMessageByReference() {
        assertEquals(t0 - 30 * min, BankEventTime.ownArrivalForPayment(null, "REFMID", older, t0, t0))
    }

    @Test fun theNewestOrAnUnknownPaymentUsesTheNormalArrival() {
        assertEquals(null, BankEventTime.ownArrivalForPayment(t0, "REFNEW", older, t0, t0))
        assertEquals(null, BankEventTime.ownArrivalForPayment(null, "REFNEW", older, t0, t0))
        assertEquals(null, BankEventTime.ownArrivalForPayment(null, null, older, t0, t0))
        assertEquals(null, BankEventTime.ownArrivalForPayment(null, "", older, t0, t0))
    }

    @Test fun noMessagingStyleTimesMeansNormalArrival() {
        assertEquals(null, BankEventTime.ownArrivalForPayment(null, "REFOLD", older, null, t0))
    }

    @Test fun theSameReferenceTwiceTakesTheEarliestTime() {
        val twice = older + ((t0 - 10 * min) to "REFOLD")
        assertEquals(t0 - 56 * min, BankEventTime.ownArrivalForPayment(null, "REFOLD", twice, t0, t0))
    }

    // ── D4 step A0: time evidence (diagnostic only) ──

    @Test fun messageTimeIsTheStrongestEvidence() {
        val e = BankEventTime.timeEvidence(t0 - 5 * min, 3, t0 - 1 * min, t0)
        assertEquals(BankEventTime.TimeSource.MESSAGE, e.source)
        assertEquals(t0 - 5 * min, e.ms)
    }

    @Test fun whenCountsOnlyForOneSmsAndNotAfterThePost() {
        assertEquals(BankEventTime.TimeSource.WHEN, BankEventTime.timeEvidence(null, 1, t0 - 30 * min, t0).source)
        assertEquals(BankEventTime.TimeSource.NONE, BankEventTime.timeEvidence(null, 2, t0 - 30 * min, t0).source)
        assertEquals(BankEventTime.TimeSource.NONE, BankEventTime.timeEvidence(null, 1, t0 + 1, t0).source)
        assertEquals(BankEventTime.TimeSource.NONE, BankEventTime.timeEvidence(null, 1, 0L, t0).source)
        assertEquals(BankEventTime.TimeSource.NONE, BankEventTime.timeEvidence(0L, 1, 0L, t0).source)
    }

    @Test fun ageBuckets() {
        assertEquals("NEGATIVE", BankEventTime.ageBucket(-1L))
        assertEquals("LT10S", BankEventTime.ageBucket(9_999L))
        assertEquals("LT2M", BankEventTime.ageBucket(min))
        assertEquals("LT10M", BankEventTime.ageBucket(5 * min))
        assertEquals("LT1H", BankEventTime.ageBucket(30 * min))
        assertEquals("GE1H", BankEventTime.ageBucket(60 * min))
    }

    // ── O120/D4 final (owner 2026-11-10): a no-time bank (CBE) is timed only by trusted SMS-app time ──

    private val scopeAt = t0 - 24 * 60 * min // shop bound to this phone yesterday

    private fun noTime(
        segment: Long? = null, reference: Long? = null, whenMs: Long = 0L, sms: Int = 1,
        post: Long = t0, clockOk: Boolean = true,
    ) = BankEventTime.noBankTimeArrival(segment, reference, whenMs, sms, post, scopeAt, clockOk)

    @Test fun onlyTelebirrPrintsItsOwnTime() {
        assertEquals(true, BankEventTime.bankPrintsTime("telebirr"))
        assertEquals(false, BankEventTime.bankPrintsTime("cbe"))
    }

    @Test fun theMessageTimeIsTheArrivalEvenWhenReadLate() {
        // Re-shown after a restart at t0: the SMS really came 2 h earlier → 2 h earlier it stays.
        val a = noTime(segment = t0 - 120 * min)
        assertEquals(t0 - 120 * min, a.arrivalMs)
        assertEquals(BankEventTime.ArrivalTrust.MESSAGE_TIME, a.trust)
    }

    @Test fun aMirrorCopyUsesItsMessageTimeFoundByReference() {
        assertEquals(t0 - 7 * min, noTime(reference = t0 - 7 * min, whenMs = t0, sms = 3).arrivalMs)
    }

    @Test fun whenCountsForOneSmsOnly() {
        assertEquals(BankEventTime.ArrivalTrust.NOTIFICATION_WHEN, noTime(whenMs = t0 - 3 * min).trust)
        assertEquals(BankEventTime.ArrivalTrust.NO_EVIDENCE, noTime(whenMs = t0 - 3 * min, sms = 2).trust)
    }

    @Test fun noTrustedTimeMeansKeptButNeverMatched() {
        assertEquals(null, noTime().arrivalMs) // no message time, no `when`
        assertEquals(BankEventTime.ArrivalTrust.NO_EVIDENCE, noTime().trust)
        assertEquals(BankEventTime.ArrivalTrust.CLOCK_NOT_AUTO, noTime(segment = t0 - min, clockOk = false).trust)
        assertEquals(BankEventTime.ArrivalTrust.AFTER_POST, noTime(segment = t0 + min).trust)
        assertEquals(BankEventTime.ArrivalTrust.BEFORE_SCOPE, noTime(whenMs = scopeAt - min).trust)
        assertEquals(null, noTime(segment = t0 + min).arrivalMs)
    }

    @Test fun aFreshSmsIsTrusted() {
        val a = noTime(segment = t0 - 2_000L)
        assertEquals(t0 - 2_000L, a.arrivalMs)
        // CBE's arrival is its payment time and is never suspect by itself.
        assertEquals(false, BankEventTime.suspectAtCapture(a.arrivalMs!!, 0L, null, "cbe"))
    }
}
