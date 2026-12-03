package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OwnerDeviceDisplacementTest {
    @Test
    fun displacedOnlyWhenServerAuthTimeStrictlyGreater() {
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(null, 1700000200L))
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(1700000100L, null))
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(0L, 1700000200L))
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(1700000100L, 0L))
        // Same session (e.g. daily 20/50 limit PERMISSION_DENIED) is NOT displaced.
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(1700000200L, 1700000200L))
        // Newer local token before server backfill is NOT displaced.
        assertFalse(OwnerDeviceDisplacement.isDisplacedByAuthTime(1700000300L, 1700000200L))
        // Older local token vs newer server activeOwnerAuthTime IS displaced.
        assertTrue(OwnerDeviceDisplacement.isDisplacedByAuthTime(1700000100L, 1700000200L))
        assertEquals(
            OwnerDeviceDisplacement.DenialStatus.NOT_DISPLACED,
            OwnerDeviceDisplacement.classifyAuthTimeVsServer(1700000200L, 1700000200L),
        )
        assertEquals(
            OwnerDeviceDisplacement.DenialStatus.PENDING_ACTIVATION,
            OwnerDeviceDisplacement.classifyAuthTimeVsServer(1700000300L, 1700000200L),
        )
        assertEquals(
            OwnerDeviceDisplacement.DenialStatus.DISPLACED,
            OwnerDeviceDisplacement.classifyAuthTimeVsServer(1700000100L, 1700000200L),
        )
    }

    @Test
    fun formatsAndSanitizesDeviceLabelsSafely() {
        assertEquals(
            "Samsung SM-A145F",
            OwnerDeviceDisplacement.formatDeviceLabel("samsung", "SM-A145F"),
        )
        assertEquals(
            "Samsung SM-A145F",
            OwnerDeviceDisplacement.formatDeviceLabel("Samsung", "Samsung SM-A145F"),
        )
        assertEquals(
            OwnerDeviceDisplacement.DEFAULT_ENGLISH_MODEL,
            OwnerDeviceDisplacement.formatDeviceLabel("  ", null),
        )
        assertEquals(
            OwnerDeviceDisplacement.DEFAULT_AMHARIC_DEVICE,
            OwnerDeviceDisplacement.sanitizeDeviceLabel("\n\t "),
        )
        assertEquals(
            60,
            OwnerDeviceDisplacement.sanitizeDeviceLabel("X".repeat(95)).length,
        )
    }
}
