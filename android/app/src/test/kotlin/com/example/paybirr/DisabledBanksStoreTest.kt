package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * O163: Pure-JVM JUnit4 tests for [DisabledBanksEngine] (no Android/Robolectric dependencies).
 */
class DisabledBanksStoreTest {

    private class FakePersistence(
        var businessId: String? = null,
        var disabledBanks: String? = null,
        var reEnabledAt: String? = null,
        var throwOnRead: Boolean = false,
        var throwOnWrite: Boolean = false,
        var throwOnClear: Boolean = false,
        var writeCount: Int = 0,
    ) : DisabledBanksEngine.Persistence {
        override fun readBusinessId(): String? {
            if (throwOnRead) throw IllegalStateException("keystore unavailable")
            return businessId
        }

        override fun readDisabledBanks(): String? {
            if (throwOnRead) throw IllegalStateException("keystore unavailable")
            return disabledBanks
        }

        override fun readReEnabledAt(): String? {
            if (throwOnRead) throw IllegalStateException("keystore unavailable")
            return reEnabledAt
        }

        override fun write(businessId: String, disabledBanks: String, reEnabledAt: String): Boolean {
            if (throwOnWrite) throw RuntimeException("disk full")
            writeCount++
            this.businessId = businessId
            this.disabledBanks = disabledBanks
            this.reEnabledAt = reEnabledAt
            return true
        }

        override fun clear(): Boolean {
            if (throwOnClear) throw RuntimeException("clear failed")
            this.businessId = null
            this.disabledBanks = null
            this.reEnabledAt = null
            return true
        }
    }

    @Test
    fun disableAndEnableBanksWithNormalization() {
        val prefs = FakePersistence()
        var now = 1_700_000_000_000L
        val engine = DisabledBanksEngine(prefs, clockMs = { now })

        // Initially nothing is disabled.
        assertFalse(engine.isDisabled("shopA", "cbe"))
        assertFalse(engine.isDisabled("shopA", "telebirr"))

        // Disable CBE and BOA (mixed case + whitespace).
        assertTrue(engine.update("shopA", listOf("  CBE ", "Boa")))
        assertTrue(engine.isDisabled("shopA", "cbe"))
        assertTrue(engine.isDisabled("shopA", "CBE"))
        assertTrue(engine.isDisabled("shopA", "boa"))
        assertFalse(engine.isDisabled("shopA", "telebirr"))
        assertFalse(engine.isDisabled("shopA", "awash"))

        // Re-enable BOA, keep CBE disabled.
        now = 1_700_000_010_000L
        assertTrue(engine.update("shopA", listOf("cbe")))
        assertTrue(engine.isDisabled("shopA", "cbe"))
        assertFalse(engine.isDisabled("shopA", "boa"))

        // Empty list re-enables all banks.
        now = 1_700_000_020_000L
        assertTrue(engine.update("shopA", emptyList()))
        assertFalse(engine.isDisabled("shopA", "cbe"))
        assertFalse(engine.isDisabled("shopA", "boa"))
    }

    @Test
    fun persistsDisabledBanksAndReEnabledTimestampsAcrossRestart() {
        val prefs = FakePersistence()
        var now = 1_700_000_100_000L
        val firstProcess = DisabledBanksEngine(prefs, clockMs = { now })

        assertTrue(firstProcess.update("shopA", listOf("cbe", "awash")))
        now = 1_700_000_200_000L
        assertTrue(firstProcess.update("shopA", listOf("cbe")))

        // Simulate app restart with a fresh engine backed by the same persistence.
        val restarted = DisabledBanksEngine(prefs, clockMs = { 1_700_000_999_000L })
        assertTrue(restarted.isDisabled("shopA", "cbe"))
        assertFalse(restarted.isDisabled("shopA", "awash"))
        assertEquals(1_700_000_200_000L, restarted.reEnabledAtMs("shopA", "awash"))
        assertEquals(0L, restarted.reEnabledAtMs("shopA", "cbe"))
    }

    @Test
    fun shopScopingIsolatesBusinessesAndReplacesScopeCleanly() {
        val prefs = FakePersistence()
        var now = 1_700_000_300_000L
        val engine = DisabledBanksEngine(prefs, clockMs = { now })

        assertTrue(engine.update("shopA", listOf("cbe", "boa")))
        now = 1_700_000_350_000L
        assertTrue(engine.update("shopA", listOf("cbe")))

        // Different shop does not inherit shopA's disabled banks or re-enable timestamps.
        assertFalse(engine.isDisabled("shopB", "cbe"))
        assertEquals(0L, engine.reEnabledAtMs("shopB", "boa"))
        assertFalse(engine.isDisabled(null, "cbe"))
        assertFalse(engine.isDisabled("", "cbe"))

        // Switching scope to shopB replaces shopA cleanly.
        now = 1_700_000_400_000L
        assertTrue(engine.update("shopB", listOf("telebirr")))
        assertFalse(engine.isDisabled("shopA", "cbe"))
        assertEquals(0L, engine.reEnabledAtMs("shopA", "boa"))
        assertTrue(engine.isDisabled("shopB", "telebirr"))
        assertFalse(engine.isDisabled("shopB", "cbe"))
        assertEquals(0L, engine.reEnabledAtMs("shopB", "cbe"))
    }

    @Test
    fun resetClearsMemoryAndPersistenceOnSignOut() {
        val prefs = FakePersistence()
        var now = 1_700_000_500_000L
        val engine = DisabledBanksEngine(prefs, clockMs = { now })

        assertTrue(engine.update("shopA", listOf("cbe", "boa")))
        now = 1_700_000_550_000L
        assertTrue(engine.update("shopA", listOf("cbe")))
        assertTrue(engine.isDisabled("shopA", "cbe"))
        assertEquals(1_700_000_550_000L, engine.reEnabledAtMs("shopA", "boa"))

        // Sign-out reset.
        assertTrue(engine.reset())
        assertFalse(engine.isDisabled("shopA", "cbe"))
        assertEquals(0L, engine.reEnabledAtMs("shopA", "boa"))

        // Fresh engine after restart also sees empty state.
        val afterRestart = DisabledBanksEngine(prefs, clockMs = { now })
        assertFalse(afterRestart.isDisabled("shopA", "cbe"))
        assertEquals(0L, afterRestart.reEnabledAtMs("shopA", "boa"))
    }

    @Test
    fun reEnableTimestampReplayGuardTracksTransitionsAccurately() {
        val prefs = FakePersistence()
        var now = 1_700_001_000_000L
        val engine = DisabledBanksEngine(prefs, clockMs = { now })

        // Disable CBE at t=1000.
        assertTrue(engine.update("shopA", listOf("cbe")))
        assertEquals(0L, engine.reEnabledAtMs("shopA", "cbe"))

        // Re-enable CBE at t=2000 -> watermark recorded.
        now = 1_700_002_000_000L
        assertTrue(engine.update("shopA", emptyList()))
        assertEquals(1_700_002_000_000L, engine.reEnabledAtMs("shopA", "cbe"))

        // Replay boundary check: scope established earlier at t=500 -> effectiveNotBeforeMs is t=2000.
        val scopeEstablishedAtMs = 1_700_000_500_000L
        val bankReEnabledAtMs = engine.reEnabledAtMs("shopA", "cbe")
        val effectiveNotBeforeMs = maxOf(scopeEstablishedAtMs, bankReEnabledAtMs)
        assertEquals(1_700_002_000_000L, effectiveNotBeforeMs)
        // Notification posted while bank was disabled (t=1500) is dropped as replay.
        assertTrue(1_700_001_500_000L < bankReEnabledAtMs)
        // Notification posted after re-enable (t=2000+) is allowed.
        assertFalse(1_700_002_000_000L < bankReEnabledAtMs)

        // Disabling another bank preserves CBE's re-enable timestamp.
        now = 1_700_002_500_000L
        assertTrue(engine.update("shopA", listOf("boa")))
        assertEquals(1_700_002_000_000L, engine.reEnabledAtMs("shopA", "cbe"))
        assertEquals(0L, engine.reEnabledAtMs("shopA", "boa"))

        // Disabling CBE again removes its re-enable timestamp.
        now = 1_700_003_000_000L
        assertTrue(engine.update("shopA", listOf("boa", "cbe")))
        assertEquals(0L, engine.reEnabledAtMs("shopA", "cbe"))

        // Re-enabling CBE again records the new timestamp.
        now = 1_700_004_000_000L
        assertTrue(engine.update("shopA", listOf("boa")))
        assertEquals(1_700_004_000_000L, engine.reEnabledAtMs("shopA", "cbe"))
    }

    @Test
    fun corruptAndUnreadablePersistenceFailsOpen() {
        val errors = ArrayList<String>()
        val throwingPrefs = FakePersistence(throwOnRead = true)
        val throwingEngine = DisabledBanksEngine(
            persistence = throwingPrefs,
            onError = { code, e -> errors.add("$code:${e?.javaClass?.simpleName ?: "NONE"}") },
        )

        assertFalse(throwingEngine.isDisabled("shopA", "cbe"))
        assertEquals(0L, throwingEngine.reEnabledAtMs("shopA", "cbe"))
        assertTrue(errors.any { it.startsWith("DISABLED_BANKS_LOAD_FAILED:IllegalStateException") })

        // Corrupt disabledBanks format (missing v1: prefix).
        val corruptErrors = ArrayList<String>()
        val corruptPrefs = FakePersistence(
            businessId = "shopA",
            disabledBanks = "corrupt_no_prefix",
            reEnabledAt = "v1:",
        )
        val corruptEngine = DisabledBanksEngine(
            persistence = corruptPrefs,
            onError = { code, _ -> corruptErrors.add(code) },
        )
        assertFalse(corruptEngine.isDisabled("shopA", "cbe"))
        assertEquals(0L, corruptEngine.reEnabledAtMs("shopA", "cbe"))
        assertTrue(corruptErrors.contains("DISABLED_BANKS_CORRUPT_FORMAT"))

        // Corrupt reEnabledAt timestamp (non-numeric).
        val badTsErrors = ArrayList<String>()
        val badTsPrefs = FakePersistence(
            businessId = "shopA",
            disabledBanks = "v1:cbe",
            reEnabledAt = "v1:boa=not_a_number",
        )
        val badTsEngine = DisabledBanksEngine(
            persistence = badTsPrefs,
            onError = { code, _ -> badTsErrors.add(code) },
        )
        assertFalse(badTsEngine.isDisabled("shopA", "cbe"))
        assertEquals(0L, badTsEngine.reEnabledAtMs("shopA", "boa"))
        assertTrue(badTsErrors.contains("DISABLED_BANKS_CORRUPT_FORMAT"))

        // Subsequent valid update overwrites corrupt store cleanly.
        assertTrue(badTsEngine.update("shopA", listOf("cbe")))
        assertTrue(badTsEngine.isDisabled("shopA", "cbe"))
    }

    @Test
    fun supportsDynamicV2BankSlugsWithoutHardcodedEnum() {
        val prefs = FakePersistence()
        var now = 1_700_005_000_000L
        val engine = DisabledBanksEngine(prefs, clockMs = { now })

        assertTrue(engine.update("shopA", listOf("Dashen", "coop_bank", "hibret-bank", "amhara2")))
        assertTrue(engine.isDisabled("shopA", "dashen"))
        assertTrue(engine.isDisabled("shopA", "COOP_BANK"))
        assertTrue(engine.isDisabled("shopA", "hibret-bank"))
        assertTrue(engine.isDisabled("shopA", "amhara2"))
        assertFalse(engine.isDisabled("shopA", "zemen"))

        // Re-enable one v2 bank and verify across restart.
        now = 1_700_006_000_000L
        assertTrue(engine.update("shopA", listOf("dashen", "hibret-bank")))

        val reloaded = DisabledBanksEngine(prefs, clockMs = { now })
        assertTrue(reloaded.isDisabled("shopA", "dashen"))
        assertTrue(reloaded.isDisabled("shopA", "hibret-bank"))
        assertFalse(reloaded.isDisabled("shopA", "coop_bank"))
        assertFalse(reloaded.isDisabled("shopA", "amhara2"))
        assertEquals(1_700_006_000_000L, reloaded.reEnabledAtMs("shopA", "coop_bank"))
        assertEquals(1_700_006_000_000L, reloaded.reEnabledAtMs("shopA", "amhara2"))
    }

    @Test
    fun identicalUpdatesSkipRedundantDiskWrites() {
        val prefs = FakePersistence()
        val engine = DisabledBanksEngine(prefs, clockMs = { 1_700_007_000_000L })

        assertTrue(engine.update("shopA", listOf("cbe", "telebirr")))
        assertEquals(1, prefs.writeCount)

        // Same set in different order / casing -> zero extra disk writes.
        assertTrue(engine.update("shopA", listOf("TELEBIRR", "CBE")))
        assertEquals(1, prefs.writeCount)

        // Actual change -> writes once.
        assertTrue(engine.update("shopA", listOf("cbe")))
        assertEquals(2, prefs.writeCount)
    }
}
