package com.example.paybirr

import com.google.firebase.firestore.FirebaseFirestoreException

/**
 * C7 (owner D7, 2026-11-03): when Firestore answers RESOURCE_EXHAUSTED (the free Spark quota
 * shared by all shops is used up) this phone stops matching/publishing for [PAUSE_MS] instead
 * of retrying every few seconds. Not the 20/50 daily limit: rules answer that with
 * PERMISSION_DENIED (OfferPublisher → owner review).
 *
 * Clock: elapsedRealtime (monotonic) so a phone-clock change cannot shorten or extend it.
 * Memory only: after a process kill the next run tries once more and pauses again. Rows that
 * hit the quota keep their own next attempt in SQLite (offer_next_at), so they wait anyway.
 */
object QuotaPause {
    const val PAUSE_MS = 30L * 60L * 1000L

    @Volatile private var untilElapsedMs = 0L

    /** True for RESOURCE_EXHAUSTED anywhere in the cause chain (bounded walk). */
    fun isQuotaExhausted(e: Throwable?): Boolean {
        var cur = e
        var depth = 0
        while (cur != null && depth < 8) {
            if (cur is FirebaseFirestoreException &&
                cur.code == FirebaseFirestoreException.Code.RESOURCE_EXHAUSTED
            ) return true
            cur = cur.cause
            depth++
        }
        return false
    }

    /** Starts (or extends) the pause when [e] is a quota error. Returns true if it was. */
    fun noteIfQuota(e: Throwable?, nowElapsedMs: Long): Boolean {
        if (!isQuotaExhausted(e)) return false
        untilElapsedMs = maxOf(untilElapsedMs, nowElapsedMs + PAUSE_MS)
        return true
    }

    /** Milliseconds left of the pause, 0 when not paused. */
    fun remainingMs(nowElapsedMs: Long): Long {
        val left = untilElapsedMs - nowElapsedMs
        // Elapsed time never goes back within one boot; a value beyond PAUSE_MS is impossible.
        return if (left <= 0L) 0L else minOf(left, PAUSE_MS)
    }

    internal fun resetForTest() {
        untilElapsedMs = 0L
    }
}
