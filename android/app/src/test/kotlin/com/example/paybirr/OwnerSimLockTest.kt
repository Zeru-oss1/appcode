package com.example.paybirr

import com.example.paybirr.OwnerSimLock.Decision
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OwnerSimLockTest {
    private fun decide(registered: Set<Int>?, active: Set<Int>?, permission: Boolean = true, required: Boolean = true) =
        OwnerSimLock.decide(registered, required, permission, active)

    @Test
    fun sameRegisteredSimsAllowCapture() {
        assertEquals(Decision.ALLOW, decide(setOf(3), setOf(3)))
        assertEquals(Decision.ALLOW, decide(setOf(3, 4), setOf(3, 4)))
    }

    @Test
    fun swappedSimSignsOut() {
        assertEquals(Decision.SIGN_OUT, decide(setOf(3), setOf(7)))
    }

    @Test
    fun newSimInEmptySecondSlotSignsOut() {
        assertEquals(Decision.SIGN_OUT, decide(setOf(3), setOf(3, 7)))
    }

    @Test
    fun ownSimRemovedAndAnotherRegisteredSimBackIsAllowed() {
        // Dual-SIM owner: either registered SIM alone keeps the session.
        assertEquals(Decision.ALLOW, decide(setOf(3, 4), setOf(4)))
    }

    @Test
    fun zeroSimOrAirplanePausesWithoutSignOut() {
        assertEquals(Decision.PAUSE_NO_SIM, decide(setOf(3), emptySet()))
    }

    @Test
    fun dualSimRebootWithSlowSecondSimNeverSignsOut() {
        assertEquals(Decision.ALLOW, decide(setOf(3, 4), setOf(3)))
        assertEquals(Decision.ALLOW, decide(setOf(3, 4), setOf(3, 4)))
    }

    @Test
    fun permissionRevokedPausesWithoutSignOut() {
        assertEquals(Decision.PAUSE_NO_PERMISSION, decide(setOf(3), setOf(7), permission = false))
    }

    @Test
    fun unreadableSimStatePausesWithoutSignOut() {
        assertEquals(Decision.PAUSE_READ_FAILED, decide(setOf(3), null))
    }

    @Test
    fun ownersFromBeforeThisVersionKeepCaptureUntilEnrolment() {
        assertEquals(Decision.GRACE_ALLOW, decide(null, setOf(7), required = false))
    }

    @Test
    fun declinedEnrolmentPausesCapture() {
        assertEquals(Decision.PAUSE_NOT_REGISTERED, decide(null, setOf(3), required = true))
    }

    @Test
    fun onlyAllowAndGraceOpenTheCaptureGate() {
        assertTrue(OwnerSimLock.isCaptureDecision(Decision.ALLOW))
        assertTrue(OwnerSimLock.isCaptureDecision(Decision.GRACE_ALLOW))
        Decision.values()
            .filter { it != Decision.ALLOW && it != Decision.GRACE_ALLOW }
            .forEach { assertFalse(it.name, OwnerSimLock.isCaptureDecision(it)) }
    }
}
