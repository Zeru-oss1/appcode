package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** F3 (delay fix, 2026-10-27): the cached server-clock reading. Plain JVM, no Android. */
class ServerClockSampleTest {
    private val server = 1_793_000_000_000L
    private val elapsed = 50_000_000L
    private val fiveMin = 5L * 60L * 1000L
    private val sample = ServerClockSample("owner1", server, elapsed)

    @Test fun serverTimeMovesWithTheBootClock() {
        assertEquals(server, sample.serverNowMs("owner1", elapsed, fiveMin))
        assertEquals(server + 42_000L, sample.serverNowMs("owner1", elapsed + 42_000L, fiveMin))
        assertEquals(server + fiveMin, sample.serverNowMs("owner1", elapsed + fiveMin, fiveMin))
    }

    @Test fun tooOldMeasuresAgain() {
        assertNull(sample.serverNowMs("owner1", elapsed + fiveMin + 1, fiveMin))
    }

    @Test fun otherUserNeverReusesIt() {
        assertNull(sample.serverNowMs("owner2", elapsed + 1_000L, fiveMin))
        assertNull(sample.serverNowMs("", elapsed, fiveMin))
    }

    @Test fun bootClockBehindTheReadingIsRefused() {
        // elapsedRealtime only goes back after a reboot: never trust the old reading.
        assertNull(sample.serverNowMs("owner1", elapsed - 1, fiveMin))
    }
}
