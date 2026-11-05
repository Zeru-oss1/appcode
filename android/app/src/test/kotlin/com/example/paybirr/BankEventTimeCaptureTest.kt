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
}
