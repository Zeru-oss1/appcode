package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Test

/** PR 2: the SIM-lock rule. Plain JVM; only a NEW unregistered SIM signs out. */
class SimLockDecisionTest {
    private fun decide(granted: Boolean, registered: Set<Int>?, active: Set<Int>?) =
        SimLock.decide(granted, registered, active)

    @Test
    fun sameSimsKeepCapture() {
        assertEquals(SimLock.Decision.OK, decide(true, setOf(3), setOf(3)))
        assertEquals(SimLock.Decision.OK, decide(true, setOf(3, 5), setOf(3, 5)))
    }

    @Test
    fun swappedSimSignsOut() {
        assertEquals(SimLock.Decision.SIGN_OUT_NEW_SIM, decide(true, setOf(3), setOf(9)))
    }

    @Test
    fun simAddedToEmptySecondSlotSignsOut() {
        assertEquals(SimLock.Decision.SIGN_OUT_NEW_SIM, decide(true, setOf(3), setOf(3, 9)))
    }

    @Test
    fun dualSimRebootWithLateSecondSimIsNotASignOut() {
        assertEquals(SimLock.Decision.OK, decide(true, setOf(3, 5), setOf(3)))
        assertEquals(SimLock.Decision.OK, decide(true, setOf(3, 5), setOf(5)))
    }

    @Test
    fun noSimOrAirplaneEmptyListOnlyPauses() {
        assertEquals(SimLock.Decision.PAUSE_NO_SIM, decide(true, setOf(3), emptySet()))
    }

    @Test
    fun unreadableListOnlyPauses() {
        assertEquals(SimLock.Decision.PAUSE_UNREADABLE, decide(true, setOf(3), null))
    }

    @Test
    fun missingPermissionPausesEvenWithNewSim() {
        assertEquals(SimLock.Decision.PAUSE_NO_PERMISSION, decide(false, setOf(3), setOf(9)))
        assertEquals(SimLock.Decision.PAUSE_NO_PERMISSION, decide(false, null, null))
    }

    @Test
    fun existingOwnerWithoutRegistrationPausesNeverSignsOut() {
        assertEquals(SimLock.Decision.PAUSE_NOT_REGISTERED, decide(true, null, setOf(9)))
    }

    @Test
    fun registeredWithNoSimThenAnySimSignsOut() {
        assertEquals(SimLock.Decision.SIGN_OUT_NEW_SIM, decide(true, emptySet(), setOf(3)))
    }

    @Test
    fun oldSimBackAfterReRegistrationSignsOut() {
        // Owner re-logged with OTP + PIN on SIM 9 → list replaced by {9}; old SIM 3 is new again.
        assertEquals(SimLock.Decision.SIGN_OUT_NEW_SIM, decide(true, setOf(9), setOf(3)))
    }

    @Test
    fun replacedRegistrationMakesTheOldDecisionStale() {
        // Review 2026-12-04: {3} vs {9} said SIGN_OUT; after OTP + PIN replaced the list with
        // {9}, the recheck under the same lock is OK → the new session is not signed out.
        assertEquals(SimLock.Decision.SIGN_OUT_NEW_SIM, decide(true, setOf(3), setOf(9)))
        assertEquals(SimLock.Decision.OK, decide(true, setOf(9), setOf(9)))
    }

    @Test
    fun damagedRegistrationOnlyPausesEvenWithNewSim() {
        assertEquals(
            SimLock.Decision.PAUSE_REGISTRATION_UNREADABLE,
            SimLock.decide(true, null, setOf(9), registrationUnreadable = true),
        )
    }

    @Test
    fun unfinishedOtpReplacementPausesAndNeverTrustsTheOldList() {
        // OTP happened, replacement not written yet: old SIM 3 must not be trusted.
        assertEquals(
            SimLock.Decision.PAUSE_REGISTRATION_PENDING,
            SimLock.decide(true, setOf(3), setOf(3), pending = true),
        )
    }

    @Test
    fun permissionCheckComesFirst() {
        assertEquals(
            SimLock.Decision.PAUSE_NO_PERMISSION,
            SimLock.decide(false, setOf(3), setOf(9), registrationUnreadable = true, pending = true),
        )
    }

    /** PR 2 review A1: the notice names the forced-out session (`uid|auth_time`). */
    @Test
    fun noticeCarriesTheSessionAuthTimeWhenKnown() {
        assertEquals("uidA|1700000000", EncryptedPrefsManager.simLockNoticeValue("uidA", 1700000000L))
        assertEquals("uidA", EncryptedPrefsManager.simLockNoticeValue("uidA", null))
        assertEquals("uidA", EncryptedPrefsManager.simLockNoticeValue("uidA", 0L))
    }

    /** B5: a PIN-only return after the owner's own sign-out needs every SIM check OK. */
    @Test
    fun pinOnlyReturnNeedsAFullyOkSimCheck() {
        assertEquals(SimLock.Decision.OK, decide(true, setOf(3, 5), setOf(3)))
        assertEquals(SimLock.Decision.PAUSE_NO_SIM, decide(true, setOf(3), emptySet()))
        assertEquals(SimLock.Decision.PAUSE_UNREADABLE, decide(true, setOf(3), null))
        assertEquals(SimLock.Decision.PAUSE_NO_PERMISSION, decide(false, setOf(3), setOf(3)))
    }
}
