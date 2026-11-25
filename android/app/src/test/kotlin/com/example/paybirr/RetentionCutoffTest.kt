package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

/**
 * Retention R1: the pure rules behind the age cleanup. Plain JVM, no Android.
 * The day counts used here are test inputs only — the app reads them from Entitlements.
 */
class RetentionCutoffTest {
    private val addis = TimeZone.getTimeZone("Africa/Addis_Ababa")
    private val berlin = TimeZone.getTimeZone("Europe/Berlin")
    private val hour = 60L * 60L * 1000L
    private val day = 24L * hour

    private fun at(zone: TimeZone, y: Int, month: Int, d: Int, h: Int = 0, min: Int = 0): Long {
        val cal = GregorianCalendar(zone)
        cal.clear()
        cal.set(y, month, d, h, min, 0)
        return cal.timeInMillis
    }

    @Test fun keepsTodayAndTheDaysBeforeIt() {
        val now = at(addis, 2026, Calendar.NOVEMBER, 24, 15, 30)
        // 7 days shown = 24, 23, 22, 21, 20, 19, 18 → everything before the 18th goes.
        assertEquals(at(addis, 2026, Calendar.NOVEMBER, 18), RetentionPolicy.cutoffMs(now, 7, addis))
        assertEquals(at(addis, 2026, Calendar.NOVEMBER, 11), RetentionPolicy.cutoffMs(now, 14, addis))
        // 1 day = today only.
        assertEquals(at(addis, 2026, Calendar.NOVEMBER, 24), RetentionPolicy.cutoffMs(now, 1, addis))
    }

    @Test fun sameCutoffAllDayAndOneDayLaterAfterMidnight() {
        val justAfterMidnight = at(addis, 2026, Calendar.NOVEMBER, 24, 0, 0)
        val justBeforeMidnight = at(addis, 2026, Calendar.NOVEMBER, 24, 23, 59)
        val nextDay = at(addis, 2026, Calendar.NOVEMBER, 25, 0, 0)
        val expected = at(addis, 2026, Calendar.NOVEMBER, 18)
        assertEquals(expected, RetentionPolicy.cutoffMs(justAfterMidnight, 7, addis))
        assertEquals(expected, RetentionPolicy.cutoffMs(justBeforeMidnight, 7, addis))
        assertEquals(expected + day, RetentionPolicy.cutoffMs(nextDay, 7, addis))
    }

    @Test fun crossesMonthYearAndPagumeBoundaries() {
        // Ethiopian new year (Meskerem 1) falls on 11 September 2026; the days before are Pagume.
        assertEquals(
            at(addis, 2026, Calendar.SEPTEMBER, 5),
            RetentionPolicy.cutoffMs(at(addis, 2026, Calendar.SEPTEMBER, 11, 9, 0), 7, addis),
        )
        assertEquals(
            at(addis, 2026, Calendar.AUGUST, 29),
            RetentionPolicy.cutoffMs(at(addis, 2026, Calendar.SEPTEMBER, 11, 9, 0), 14, addis),
        )
        assertEquals(
            at(addis, 2026, Calendar.DECEMBER, 27),
            RetentionPolicy.cutoffMs(at(addis, 2027, Calendar.JANUARY, 2, 12, 0), 7, addis),
        )
        // Leap day.
        assertEquals(
            at(addis, 2028, Calendar.FEBRUARY, 26),
            RetentionPolicy.cutoffMs(at(addis, 2028, Calendar.MARCH, 3, 12, 0), 7, addis),
        )
    }

    @Test fun cutoffIsLocalMidnightOfThePhonesTimezone() {
        // One instant, two timezones: 24 Nov 01:00 in Addis is still 23 Nov 23:00 in Berlin.
        val now = at(addis, 2026, Calendar.NOVEMBER, 24, 1, 0)
        assertEquals(at(addis, 2026, Calendar.NOVEMBER, 18), RetentionPolicy.cutoffMs(now, 7, addis))
        assertEquals(at(berlin, 2026, Calendar.NOVEMBER, 17), RetentionPolicy.cutoffMs(now, 7, berlin))
    }

    @Test fun daylightSavingStillLandsOnMidnight() {
        // Berlin moved its clocks forward on 29 March 2026: that day has 23 hours.
        val now = at(berlin, 2026, Calendar.MARCH, 31, 10, 0)
        assertEquals(at(berlin, 2026, Calendar.MARCH, 25), RetentionPolicy.cutoffMs(now, 7, berlin))
    }

    @Test fun unusableInputsGiveNoCutoff() {
        val now = at(addis, 2026, Calendar.NOVEMBER, 24, 12, 0)
        assertNull(RetentionPolicy.cutoffMs(now, 0, addis))
        assertNull(RetentionPolicy.cutoffMs(now, -3, addis))
        assertNull(RetentionPolicy.cutoffMs(now, RetentionPolicy.MAX_DAYS + 1, addis))
        assertNull(RetentionPolicy.cutoffMs(0L, 7, addis))
        assertNull(RetentionPolicy.validDays(null))
        assertNull(RetentionPolicy.validDays(0))
        assertEquals(7, RetentionPolicy.validDays(7))
        assertEquals(RetentionPolicy.MAX_DAYS, RetentionPolicy.validDays(RetentionPolicy.MAX_DAYS))
    }

    @Test fun fullRunAtMostOncePerInterval() {
        val now = at(addis, 2026, Calendar.NOVEMBER, 24, 12, 0)
        val six = 6L * hour
        assertTrue(RetentionPolicy.isDue(now, 0L, six)) // never ran
        assertFalse(RetentionPolicy.isDue(now, now - hour, six))
        assertTrue(RetentionPolicy.isDue(now, now - six, six))
        // Phone clock moved back since the last run: never blocked for good.
        assertTrue(RetentionPolicy.isDue(now, now + day, six))
    }

    @Test fun onlyServerVerifiedClockMayDelete() {
        val tenMin = 10L * 60L * 1000L
        assertTrue(RetentionPolicy.phoneClockTrusted(0L, tenMin))
        assertTrue(RetentionPolicy.phoneClockTrusted(-tenMin, tenMin))
        assertFalse(RetentionPolicy.phoneClockTrusted(tenMin + 1, tenMin))
        assertFalse(RetentionPolicy.phoneClockTrusted(8L * 365L * day, tenMin))
        assertFalse(RetentionPolicy.phoneClockTrusted(-3L * day, tenMin))
        // No server reading is always fail-closed, even when automatic time is enabled.
        assertFalse(RetentionPolicy.phoneClockTrusted(null, tenMin))
        // Avoid abs(Long.MIN_VALUE) overflow accidentally accepting a broken clock offset.
        assertFalse(RetentionPolicy.phoneClockTrusted(Long.MIN_VALUE, tenMin))
    }

    @Test fun newerBankTimeProtectsAnOldCreatedAtRow() {
        val cutoff = at(addis, 2026, Calendar.NOVEMBER, 18)
        assertFalse(RetentionPolicy.shouldDelete(cutoff - day, cutoff + hour, cutoff))
        assertTrue(RetentionPolicy.shouldDelete(cutoff - day, cutoff - day, cutoff))
        assertTrue(RetentionPolicy.shouldDelete(cutoff - day, null, cutoff))
        assertFalse(RetentionPolicy.shouldDelete(cutoff, null, cutoff))
    }

    @Test fun deletedPaymentIsNotStoredAgain() {
        val cutoff = at(addis, 2026, Calendar.NOVEMBER, 18)
        // No cleanup ever ran: the old repair path stays exactly as it was.
        assertFalse(RetentionPolicy.expiredAtCapture(cutoff - day, cutoff - day, 0L))
        // Marker older than the cut-off, row gone → it was deleted by age: never stored again.
        assertTrue(RetentionPolicy.expiredAtCapture(cutoff - 1, cutoff + hour, cutoff))
        // Recovered late: the marker is younger than the cut-off but the SMS itself is older.
        assertTrue(RetentionPolicy.expiredAtCapture(cutoff + hour, cutoff - hour, cutoff))
        // Both inside the kept days: a stale marker is still repaired (payment stored).
        assertFalse(RetentionPolicy.expiredAtCapture(cutoff, cutoff, cutoff))
        assertFalse(RetentionPolicy.expiredAtCapture(cutoff + hour, cutoff + hour, cutoff))
        assertFalse(RetentionPolicy.expiredAtCapture(null, cutoff + hour, cutoff))
        assertFalse(RetentionPolicy.expiredAtCapture(null, 0L, cutoff))
    }

    @Test fun o143EffectiveDaysStepsDownAtZeroHourGraceOnServerClock() {
        val expiry = at(addis, 2026, Calendar.NOVEMBER, 25, 12, 0)
        // Before expiry: keeps Premium days.
        assertEquals(
            14,
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry - 1L,
            ),
        )
        // Stale pre-expiry snapshot (phone renewed on server while offline / slow 2G):
        // fails closed (null) so days 8-14 are NEVER deleted before a post-expiry snapshot arrives.
        assertNull(
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry + hour,
                confirmedAtMs = expiry - day,
            ),
        )
        assertNull(
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry,
                confirmedAtMs = null,
            ),
        )
        // Exact expiry instant (0-hour grace) WITH post-expiry server confirmation: steps down to Free.
        assertEquals(
            7,
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry,
                confirmedAtMs = expiry,
            ),
        )
        // After expiry WITH post-expiry server confirmation: stays at Free days.
        assertEquals(
            7,
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry + hour,
                confirmedAtMs = expiry + hour,
            ),
        )
        // Explicit no-expiry Premium never steps down.
        assertEquals(
            14,
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = null,
                serverNowMs = expiry + 365L * day,
            ),
        )
        // Explicit Free plan always returns Free days.
        assertEquals(
            7,
            RetentionPolicy.effectiveDays(
                days = 7,
                freeDays = 7,
                isPremium = false,
                premiumExpiresAtMs = null,
                serverNowMs = expiry,
            ),
        )
        // Invalid or missing server clock / freeDays after expiry fails closed (null).
        assertNull(
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = null,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = expiry,
            ),
        )
        assertNull(
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                serverNowMs = 0L,
            ),
        )
        assertNull(
            RetentionPolicy.effectiveDays(
                days = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = 0L,
                serverNowMs = expiry,
            ),
        )
    }

    @Test fun o143StepDownPendingTriggersOnlyWhenShrinkNotYetApplied() {
        val expiry = at(addis, 2026, Calendar.NOVEMBER, 25, 12, 0)
        // Still before expiry -> not pending.
        assertFalse(
            RetentionPolicy.isStepDownPending(
                nowMs = expiry - 1L,
                storedDays = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                lastAppliedDays = 14,
            ),
        )
        // Past expiry but stored snapshot is stale (confirmed before expiry) -> NOT pending.
        assertFalse(
            RetentionPolicy.isStepDownPending(
                nowMs = expiry + hour,
                storedDays = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                lastAppliedDays = 14,
                confirmedAtMs = expiry - day,
            ),
        )
        // Past expiry with post-expiry confirmation while last applied run was still 14 -> pending.
        assertTrue(
            RetentionPolicy.isStepDownPending(
                nowMs = expiry,
                storedDays = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                lastAppliedDays = 14,
                confirmedAtMs = expiry,
            ),
        )
        // Already pruned at 7 -> no longer pending.
        assertFalse(
            RetentionPolicy.isStepDownPending(
                nowMs = expiry + hour,
                storedDays = 14,
                freeDays = 7,
                isPremium = true,
                premiumExpiresAtMs = expiry,
                lastAppliedDays = 7,
                confirmedAtMs = expiry + hour,
            ),
        )
        // Explicit downgrade to Free while last applied was 14 -> pending.
        assertTrue(
            RetentionPolicy.isStepDownPending(
                nowMs = expiry,
                storedDays = 7,
                freeDays = 7,
                isPremium = false,
                premiumExpiresAtMs = null,
                lastAppliedDays = 14,
            ),
        )
    }
}
