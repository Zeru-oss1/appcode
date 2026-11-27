package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * O104 (owner 2026-11-27): the bank-time verdict used by [Stop] and before `ineligible`
 * (part B + C), and the clock rules behind it. Plain JVM — the SQLite transaction itself
 * (NativePaymentDatabase.skipPaymentForOwnerChecked) is not covered here (no Robolectric).
 */
class O104SkipTimeGuardTest {
    private val t0 = 1_793_000_000_000L // phone clock "now" (automatic, after 2026-01-01)
    private val min = 60_000L
    private val elapsedNow = 50 * 60 * min // 50 h since boot
    private val boot = 7L

    private fun verdict(
        offset: Long?,
        arrival: Long? = t0 - 5 * min,
        captureElapsed: Long? = elapsedNow - 5 * min,
        captureBoot: Long? = boot,
        bootNow: Long? = boot,
        bankTime: Long?,
        bank: String = "telebirr",
    ) = BankEventTime.localTimeVerdict(
        offsetMs = offset,
        arrivalPhoneMs = arrival,
        captureElapsedMs = captureElapsed,
        captureBoot = captureBoot,
        phoneNowMs = t0,
        elapsedNowMs = elapsedNow,
        bootNow = bootNow,
        bankTimeMs = bankTime,
        bank = bank,
    )

    // ── part B: [Stop] verdict ──────────────────────────────────────────

    @Test fun fittingBankTimeIsKnownSoTheRowIsStopped() {
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = 0L, bankTime = t0 - 6 * min))
    }

    @Test fun oldCopyIsSuspectSoTheRowGoesToReview() {
        assertEquals(BankEventTime.LocalTimeVerdict.SUSPECT, verdict(offset = 0L, bankTime = t0 - 3 * 60 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.SUSPECT, verdict(offset = 0L, bankTime = t0 + 20 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.SUSPECT, verdict(offset = 0L, bankTime = null)) // Telebirr, no time
    }

    @Test fun noTrustedClockIsUnknownSoNothingChanges() {
        assertEquals(BankEventTime.LocalTimeVerdict.UNKNOWN, verdict(offset = null, bankTime = t0 - 3 * 60 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.UNKNOWN, verdict(offset = null, bankTime = t0 - 6 * min))
    }

    @Test fun captureWhileTheClockWasHandSetIsJudgedOnTheBootClock() {
        // Stored phone time was 3 days off (hand-set clock); same boot → the boot clock gives
        // the real arrival (5 min ago), so a fresh bank time is KNOWN and an old one SUSPECT.
        val wrongStored = t0 - 3 * 24 * 60 * min
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = 0L, arrival = wrongStored, bankTime = t0 - 6 * min))
        assertEquals(
            BankEventTime.LocalTimeVerdict.SUSPECT,
            verdict(offset = 0L, arrival = wrongStored, bankTime = wrongStored),
        )
    }

    @Test fun phoneRestartedSinceCaptureFollowsTheMatcherRule() {
        // Arrival unknown: a printed bank time is taken as-is (matcher rule), no time → UNKNOWN.
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = 0L, bootNow = boot + 1, bankTime = t0 - 3 * 60 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.UNKNOWN, verdict(offset = 0L, bootNow = boot + 1, bankTime = null, bank = "cbe"))
    }

    @Test fun cachedServerOffsetIsUsedBeforeTheAutomaticClock() {
        // Phone 20 min behind the server; only the cached offset makes a fresh bank time fit.
        val bank = t0 + 15 * min
        assertEquals(BankEventTime.LocalTimeVerdict.SUSPECT, verdict(offset = BankEventTime.offlineOffsetMs(null, true), bankTime = bank))
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = BankEventTime.offlineOffsetMs(20 * min, true), bankTime = bank))
    }

    // ── clock trust ─────────────────────────────────────────────────────

    @Test fun offlineOffsetRules() {
        assertEquals(1234L, BankEventTime.offlineOffsetMs(1234L, false))
        assertEquals(1234L, BankEventTime.offlineOffsetMs(1234L, true))
        assertEquals(0L, BankEventTime.offlineOffsetMs(null, true))
        assertNull(BankEventTime.offlineOffsetMs(null, false))
    }

    @Test fun phoneClockTrustIsTheExistingRule() {
        assertEquals(true, BankEventTime.phoneClockUsable(true, t0))
        assertEquals(false, BankEventTime.phoneClockUsable(false, t0)) // hand-set
        assertEquals(false, BankEventTime.phoneClockUsable(true, 1_262_304_000_000L)) // reset to 2010
    }

    // ── arrival (moved unchanged from PaymentMatchRunner) ───────────────

    @Test fun arrivalOnTheServerClock() {
        val server = t0 + 10 * min
        // same boot → from the boot clock
        assertEquals(server - 5 * min, BankEventTime.arrivalServerMs(0L, elapsedNow - 5 * min, boot, server, elapsedNow, boot, 10 * min))
        // boot count unknown (Android < 7) or no capture clock → stored time + offset
        assertEquals(t0 + 10 * min, BankEventTime.arrivalServerMs(t0, elapsedNow, boot, server, elapsedNow, null, 10 * min))
        assertEquals(t0 + 10 * min, BankEventTime.arrivalServerMs(t0, null, null, server, elapsedNow, boot, 10 * min))
        // restarted, or capture clock "in the future" → unknown
        assertNull(BankEventTime.arrivalServerMs(t0, elapsedNow - min, boot, server, elapsedNow, boot + 1, 0L))
        assertNull(BankEventTime.arrivalServerMs(t0, elapsedNow + min, boot, server, elapsedNow, boot, 0L))
    }

    // ── part C: before `ineligible` ─────────────────────────────────────

    @Test fun smallPaymentWithAWrongTimeBecomesSuspectNotIneligible() {
        // PaymentMatchRunner: SUSPECT → MATCH_SUSPECT; anything else → MATCH_INELIGIBLE.
        assertEquals(BankEventTime.LocalTimeVerdict.SUSPECT, verdict(offset = 0L, bankTime = t0 - 2 * 24 * 60 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = 0L, bankTime = t0 - 6 * min))
    }

    @Test fun smallPaymentWithoutATrustedClockStaysIneligible() {
        assertEquals(BankEventTime.LocalTimeVerdict.UNKNOWN, verdict(offset = null, bankTime = t0 - 2 * 24 * 60 * min))
        assertEquals(BankEventTime.LocalTimeVerdict.UNKNOWN, verdict(offset = 0L, arrival = null, bankTime = t0))
    }

    @Test fun unmappedBankIsJudgedLikeCapture() {
        // Same as NativePaymentDatabase.isSuspectAtCapture: unknown bank → "" (no time required).
        assertEquals(BankEventTime.LocalTimeVerdict.KNOWN, verdict(offset = 0L, bankTime = null, bank = ""))
    }
}
