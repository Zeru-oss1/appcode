package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Test

/** §7t (owner point 1): when an open offer can no longer be confirmed. Plain JVM. */
class OfferStatusWatchTest {
    private val t0 = 1_793_000_000_000L
    private val min = 60_000L

    @Test fun requestLifeFollowsTheRules() {
        // firestore.rules requestLive: createdAt + 5 × (1 + extensions) + 2 min.
        assertEquals(t0 + 7 * min, OfferStatusWatch.requestLiveEnd(t0, 0))
        assertEquals(t0 + 12 * min, OfferStatusWatch.requestLiveEnd(t0, 1))
        assertEquals(t0 + 17 * min, OfferStatusWatch.requestLiveEnd(t0, 2))
        assertEquals(t0 + 7 * min, OfferStatusWatch.requestLiveEnd(t0, -3))
    }

    @Test fun tenMinuteWindowWhenRequestsAreOver() {
        // Owner: not 30 min — 10 min after the card was sent (+1 min spare).
        val offer = t0
        val ended = OfferStatusWatch.requestLiveEnd(t0 - 6 * min, 0) // over before the window
        assertEquals(offer + 11 * min, OfferStatusWatch.noLongerClaimableAt(offer, listOf(ended)))
        assertEquals(offer + 11 * min, OfferStatusWatch.noLongerClaimableAt(offer, emptyList()))
        assertEquals(offer + 11 * min, OfferStatusWatch.noLongerClaimableAt(offer, listOf(null)))
    }

    @Test fun aLiveExtendedRequestKeepsItConfirmableLonger() {
        val offer = t0
        val extended = OfferStatusWatch.requestLiveEnd(t0, 2) // +17 min
        assertEquals(offer + 18 * min, OfferStatusWatch.noLongerClaimableAt(offer, listOf(null, extended)))
    }
}
