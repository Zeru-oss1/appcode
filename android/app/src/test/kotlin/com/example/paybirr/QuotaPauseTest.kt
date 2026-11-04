package com.example.paybirr

import com.google.firebase.firestore.FirebaseFirestoreException
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** C7 (part C, owner D7 2026-11-03): 30-minute pause after RESOURCE_EXHAUSTED. Plain JVM. */
class QuotaPauseTest {
    private val now = 90_000_000L
    private fun fs(code: FirebaseFirestoreException.Code) = FirebaseFirestoreException("x", code)

    @After fun reset() = QuotaPause.resetForTest()

    @Test fun onlyQuotaErrorsPause() {
        assertFalse(QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.PERMISSION_DENIED), now))
        assertFalse(QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.UNAVAILABLE), now))
        assertFalse(QuotaPause.noteIfQuota(IllegalStateException("x"), now))
        assertFalse(QuotaPause.noteIfQuota(null, now))
        assertEquals(0L, QuotaPause.remainingMs(now))
    }

    @Test fun quotaPausesThirtyMinutesThenEnds() {
        assertTrue(QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED), now))
        assertEquals(QuotaPause.PAUSE_MS, QuotaPause.remainingMs(now))
        assertEquals(60_000L, QuotaPause.remainingMs(now + QuotaPause.PAUSE_MS - 60_000L))
        assertEquals(0L, QuotaPause.remainingMs(now + QuotaPause.PAUSE_MS))
    }

    @Test fun wrappedQuotaErrorIsFound() {
        val wrapped = RuntimeException("tx", fs(FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED))
        assertTrue(QuotaPause.isQuotaExhausted(wrapped))
    }

    @Test fun aLaterQuotaErrorExtendsNeverShortens() {
        QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED), now + 10_000L)
        QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED), now)
        assertEquals(QuotaPause.PAUSE_MS, QuotaPause.remainingMs(now + 10_000L))
    }

    @Test fun bootClockBehindNeverGivesMoreThanOnePause() {
        QuotaPause.noteIfQuota(fs(FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED), now)
        assertEquals(QuotaPause.PAUSE_MS, QuotaPause.remainingMs(now - 5 * QuotaPause.PAUSE_MS))
    }
}
