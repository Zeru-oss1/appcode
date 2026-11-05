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

    @Test fun sentBackByTheEmployeeIsKeptApartOtherReviewsStayReview() {
        // §8a: only not_mine gets its own local state (owner detail sheet); same strings as Dart.
        assertEquals("not_mine", OfferStatusWatch.reviewStateFor("not_mine"))
        assertEquals("owner_review", OfferStatusWatch.reviewStateFor("equal_code"))
        assertEquals("owner_review", OfferStatusWatch.reviewStateFor("ambiguous"))
        assertEquals("owner_review", OfferStatusWatch.reviewStateFor(null))
        assertEquals("owner_review", OfferStatusWatch.reviewStateFor("something_new"))
    }

    @Test fun lastEntryUsedWithoutConfirmIsWrongDigits() {
        // §8a: 3rd entry written and the employee app closed the request (tries used up).
        assertEquals(true, OfferStatusWatch.usedAllEntries("1234", "cancelled"))
        assertEquals(true, OfferStatusWatch.usedAllEntries("A7", "cancelled"))
        // Review R2: a correct 3rd entry whose claim failed offline stays pending → not wrong digits.
        assertEquals(false, OfferStatusWatch.usedAllEntries("1234", "pending"))
        assertEquals(false, OfferStatusWatch.usedAllEntries("1234", null))
        // 3rd entry was the right one → confirmed → not "wrong digits".
        assertEquals(false, OfferStatusWatch.usedAllEntries("1234", "confirmed"))
        // Fewer than 3 entries → not "wrong digits".
        assertEquals(false, OfferStatusWatch.usedAllEntries(null, "cancelled"))
        assertEquals(false, OfferStatusWatch.usedAllEntries("", "pending"))
    }

    @Test fun entriesAimedAtAnotherOfferDoNotCount() {
        val a = "a".repeat(64)
        val b = "b".repeat(64)
        assertEquals(true, OfferStatusWatch.wrongDigitsOn(a, true, null))
        assertEquals(true, OfferStatusWatch.wrongDigitsOn(a, true, a))
        assertEquals(false, OfferStatusWatch.wrongDigitsOn(a, true, b))
        assertEquals(false, OfferStatusWatch.wrongDigitsOn(a, false, a))
    }

    @Test fun everyCandidateClosedMeansNobodyCanClaimEvenInsideTheWindow() {
        val me = "a".repeat(64)
        val other = "b".repeat(64)
        // §8b: one request cancelled after 3 wrong entries → over at once.
        assertEquals(true, OfferStatusWatch.nobodyCanClaim(me, listOf("cancelled" to null)))
        // Two employees: both closed (cancelled / deleted / confirmed for another payment).
        assertEquals(true, OfferStatusWatch.nobodyCanClaim(me, listOf("cancelled" to null, null to null)))
        assertEquals(true, OfferStatusWatch.nobodyCanClaim(me, listOf("cancelled" to null, "confirmed" to other)))
        // One employee still pending → the other one may still confirm it.
        assertEquals(false, OfferStatusWatch.nobodyCanClaim(me, listOf("cancelled" to null, "pending" to null)))
        // Confirmed for THIS offer (or unknown offer) = a claim, never "ended".
        assertEquals(false, OfferStatusWatch.nobodyCanClaim(me, listOf("confirmed" to me)))
        assertEquals(false, OfferStatusWatch.nobodyCanClaim(me, listOf("confirmed" to null)))
        assertEquals(false, OfferStatusWatch.nobodyCanClaim(me, emptyList()))
        assertEquals(true, OfferStatusWatch.claimLanding(me, listOf("cancelled" to null, "confirmed" to me)))
        assertEquals(false, OfferStatusWatch.claimLanding(me, listOf("confirmed" to other)))
    }

    @Test fun allClosedEndsOnlyAfterNoRequestCanBeAdded() {
        // §8b review R1: paidAt + 3 min grace (O91 append) + 1 min spare.
        assertEquals(t0 + 4 * min, OfferStatusWatch.earliestInstantEnd(t0))
        // Still earlier than the old path (offer + 10 min + 1 min) for a fresh offer.
        assertEquals(true, OfferStatusWatch.earliestInstantEnd(t0) < OfferStatusWatch.noLongerClaimableAt(t0, listOf(null)))
    }

    @Test fun endedOfferIsWrongDigitsOnlyWhenACandidateUsedAllEntries() {
        assertEquals("wrong_digits", OfferStatusWatch.endedState(true))
        assertEquals("expired", OfferStatusWatch.endedState(false))
    }
}
