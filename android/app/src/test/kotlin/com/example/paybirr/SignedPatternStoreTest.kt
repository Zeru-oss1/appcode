package com.example.paybirr

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.spec.ECGenParameterSpec

/**
 * Task 9 (PREMIUM_SPEC §4.6 / O6 / G20): Pure-JVM unit tests for ECDSA P-256 signature
 * verification, strict JSON/Base64 decoding, static & runtime ReDoS protection (including
 * RegexExecutionGuard wall-clock timeout + circuit breaker), capture-group contracts,
 * Master + per-bank ON/OFF switches, anti-downgrade & persisted auto-rollback, `allowedBanks`
 * gating, and future new-bank extensibility.
 */
class SignedPatternStoreTest {

    companion object {
        private const val TEST_APP_VERSION = 100L
    }

    @Before fun resetGuardBefore() {
        RegexExecutionGuard.resetForTesting()
    }

    @After fun resetGuardAfter() {
        RegexExecutionGuard.resetForTesting()
    }

    private fun generateKeyPair(curve: String = "secp256r1"): KeyPair {
        val gen = KeyPairGenerator.getInstance("EC")
        gen.initialize(ECGenParameterSpec(curve))
        return gen.generateKeyPair()
    }

    private fun spkiBase64(kp: KeyPair): String =
        StrictJson.encodeBase64(kp.public.encoded)

    private fun sign(payload: String, kp: KeyPair): String {
        val sig = Signature.getInstance("SHA256withECDSA")
        sig.initSign(kp.private)
        sig.update(payload.trim().toByteArray(Charsets.UTF_8))
        return StrictJson.encodeBase64(sig.sign())
    }

    private fun jsonEscape(s: String): String = buildString {
        append('"')
        for (c in s) {
            when (c) {
                '\\' -> append("\\\\")
                '"' -> append("\\\"")
                '\n' -> append("\\n")
                '\r' -> append("\\r")
                '\t' -> append("\\t")
                else -> append(c)
            }
        }
        append('"')
    }

    private fun sampleBundleJson(
        version: Long = 1L,
        minAppVersionCode: Long = 1L,
        telebirrReceived: String = TelebirrSms.RECEIVED,
        extraBankBlock: String = "",
    ): String {
        val extra = if (extraBankBlock.isNotBlank()) ",$extraBankBlock" else ""
        return """
            {
              "schemaVersion": 1,
              "patternVersion": $version,
              "minAppVersionCode": $minAppVersionCode,
              "banks": {
                "telebirr": {
                  "patterns": {
                    "received": ${jsonEscape(telebirrReceived)},
                    "received_alt": ${jsonEscape(TelebirrSms.RECEIVED_ALT)},
                    "txnid": ${jsonEscape(TelebirrSms.TXN_ID)},
                    "balance": ${jsonEscape(TelebirrSms.BALANCE)},
                    "outgoing": ${jsonEscape(TelebirrSms.OUTGOING)},
                    "am_received": ${jsonEscape(TelebirrSms.AM_RECEIVED)},
                    "am_txnid": ${jsonEscape(TelebirrSms.AM_TXN_ID)},
                    "am_balance": ${jsonEscape(TelebirrSms.AM_BALANCE)}
                  }
                },
                "cbe": {
                  "patterns": {
                    "received": ${jsonEscape(CbeSms.RECEIVED)},
                    "receipt": ${jsonEscape(CbeSms.RECEIPT)},
                    "balance": ${jsonEscape(CbeSms.BALANCE)}
                  }
                },
                "boa": {
                  "patterns": {
                    "credited": ${jsonEscape(BoaSms.CREDITED)},
                    "receipt": ${jsonEscape(BoaSms.RECEIPT)},
                    "balance": ${jsonEscape(BoaSms.BALANCE)}
                  }
                },
                "awash": {
                  "patterns": {
                    "credited": ${jsonEscape(AwashSms.CREDITED)},
                    "outgoing": ${jsonEscape(AwashSms.OUTGOING)},
                    "balance": ${jsonEscape(AwashSms.BALANCE)},
                    "receipt_link": ${jsonEscape(AwashSms.RECEIPT_LINK)}
                  }
                }$extra
              }
            }
        """.trimIndent()
    }

    // ─── 1. ECDSA P-256 Signature Verification ──────────────────────────────

    @Test fun unconfiguredPublicKeyFailsClosed() {
        val kp = generateKeyPair()
        val payload = sampleBundleJson()
        val sig = sign(payload, kp)
        assertFalse(PatternSignatureVerifier.verify(payload, sig, ""))
        assertFalse(PatternSignatureVerifier.verify(payload, sig, "   "))
    }

    @Test fun validP256SignatureVerifiesAndTamperingFails() {
        val kp = generateKeyPair()
        val pub = spkiBase64(kp)
        val payload = sampleBundleJson(version = 2)
        val sig = sign(payload, kp)

        assertTrue(PatternSignatureVerifier.verify(payload, sig, pub))
        // Leading/trailing whitespace from Firebase Console paste is tolerated.
        assertTrue(PatternSignatureVerifier.verify("\n $payload \n", " $sig\n", pub))
        // Single-character tamper fails closed.
        assertFalse(PatternSignatureVerifier.verify(payload.replace("\"patternVersion\": 2", "\"patternVersion\": 3"), sig, pub))
        // Wrong key fails closed.
        val otherKp = generateKeyPair()
        assertFalse(PatternSignatureVerifier.verify(payload, sig, spkiBase64(otherKp)))
        // Malformed Base64 fails closed.
        assertFalse(PatternSignatureVerifier.verify(payload, "not-valid-base64!!!", pub))
    }

    @Test fun nonP256CurveIsRejected() {
        val p384 = generateKeyPair("secp384r1")
        val payload = sampleBundleJson()
        val sig = sign(payload, p384)
        assertFalse(PatternSignatureVerifier.verify(payload, sig, spkiBase64(p384)))
    }

    // ─── 2. Strict JSON & Base64 Security ───────────────────────────────────

    @Test fun strictJsonRejectsDuplicateKeysAndTrailingGarbage() {
        assertNull(StrictJson.parseObject("""{"a":1,"a":2}"""))
        assertNull(StrictJson.parseObject("""{"a":1} trailing"""))
        assertNull(StrictJson.parseObject("""{"a":{"b":{"c":{"d":{"e":{"f":{"g":{"h":{"i":1}}}}}}}}}"""))
        assertNotNull(StrictJson.parseObject("""{"schemaVersion":1,"ok":true,"arr":[1,2]}"""))
    }

    @Test fun base64RoundTripAndRejectsInvalidPadding() {
        val raw = byteArrayOf(1, 2, 3, 4, 5, -1, 0, 127)
        val encoded = StrictJson.encodeBase64(raw)
        val decoded = StrictJson.decodeBase64(encoded)
        assertNotNull(decoded)
        assertTrue(raw.contentEquals(decoded!!))
        assertNull(StrictJson.decodeBase64("abc"))
        assertNull(StrictJson.decodeBase64("===="))
        assertNull(StrictJson.decodeBase64("ab=c"))
    }

    // ─── 3. Built-in 18 Patterns & ReDoS / Group-Count Validation ───────────

    @Test fun allEighteenBuiltinBankPatternsPassValidator() {
        val result = SignedPatternValidator.parseAndValidate(sampleBundleJson(), appVersionCode = TEST_APP_VERSION)
        assertTrue("Expected Valid, got $result", result is SignedPatternValidator.ValidationResult.Valid)
        val bundle = (result as SignedPatternValidator.ValidationResult.Valid).bundle
        assertEquals(4, bundle.banks.size)
        assertEquals(8, bundle.banks["telebirr"]?.size)
        assertEquals(3, bundle.banks["cbe"]?.size)
        assertEquals(3, bundle.banks["boa"]?.size)
        assertEquals(4, bundle.banks["awash"]?.size)
    }

    @Test fun validatorRejectsReDoSCommentsFlagQuotesPolynomialBackrefAndBounds() {
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("(a+)+"))
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("(\\d*)*"))
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("(a|aa)+"))
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("([0-9]+){2,5}"))
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("(a?){30}a{30}"))
        assertEquals("NESTED_QUANTIFIER", SignedPatternValidator.validateSinglePattern("(a?)+"))
        assertEquals("COMMENTS_FLAG", SignedPatternValidator.validateSinglePattern("(?x)(?:\\w+#(\n)+:#)"))
        assertEquals("QUOTE_ESCAPE", SignedPatternValidator.validateSinglePattern("\\QETB\\E(\\d+)"))
        assertEquals("ADJACENT_OVERLAPPING_QUANTIFIERS", SignedPatternValidator.validateSinglePattern("\\s*\\s*\\s*\\s*x"))
        assertEquals("ADJACENT_OVERLAPPING_QUANTIFIERS", SignedPatternValidator.validateSinglePattern("(.*)(.*)(.*)ETB"))
        assertEquals("BACKREFERENCE", SignedPatternValidator.validateSinglePattern("(ETB)\\1+"))
        assertEquals("LOOKBEHIND", SignedPatternValidator.validateSinglePattern("(?<=ETB )(\\d+)"))
        assertEquals("QUANTIFIER_BOUND", SignedPatternValidator.validateSinglePattern("\\d{1,500}"))
        assertEquals("LENGTH_CAP", SignedPatternValidator.validateSinglePattern("a".repeat(600)))
    }

    @Test fun validatorEnforcesCaptureGroupContractsForKnownBanks() {
        // Telebirr received requires >= 2 groups (amount + sender); 1 group must fail.
        val badJson = sampleBundleJson(telebirrReceived = """(?i)received\s+ETB\s+([\d,]+)""")
        val res = SignedPatternValidator.parseAndValidate(badJson, appVersionCode = TEST_APP_VERSION)
        assertTrue(res is SignedPatternValidator.ValidationResult.Invalid)
        assertTrue((res as SignedPatternValidator.ValidationResult.Invalid).reason.contains("GROUP_COUNT_LOW"))
    }

    @Test fun validatorEnforcesMinAppVersionCodeAndFailsClosedOnUnknownVersion() {
        val json = sampleBundleJson(version = 2, minAppVersionCode = 10)
        // Default 0L (unknown versionCode) must fail closed.
        assertTrue(SignedPatternValidator.parseAndValidate(json) is SignedPatternValidator.ValidationResult.Invalid)
        val oldApp = SignedPatternValidator.parseAndValidate(json, appVersionCode = 9)
        assertTrue(oldApp is SignedPatternValidator.ValidationResult.Invalid)
        val newApp = SignedPatternValidator.parseAndValidate(json, appVersionCode = 10)
        assertTrue(newApp is SignedPatternValidator.ValidationResult.Valid)
    }

    @Test fun validatorEnforcesMinEmbeddedPatternVersionAgainstFreshInstallReplay() {
        val kp = generateKeyPair()
        val jsonV1 = sampleBundleJson(version = 1)
        val res = SignedPatternValidator.parseAndValidate(
            rawJson = jsonV1,
            appVersionCode = TEST_APP_VERSION,
            minEmbeddedPatternVersion = 3L,
        )
        assertEquals(SignedPatternValidator.ValidationResult.Invalid("BELOW_MIN_EMBEDDED_VERSION"), res)

        val store = PatternStoreEngine(
            persistence = InMemoryPatternPersistence(),
            minEmbeddedPatternVersion = 3L,
            publicKeyProvider = { spkiBase64(kp) },
        )
        assertEquals(
            PatternStoreEngine.ApplyResult.Rejected("INVALID_PAYLOAD:BELOW_MIN_EMBEDDED_VERSION"),
            store.applySignedPayload(jsonV1, sign(jsonV1, kp), TEST_APP_VERSION),
        )
    }

    // ─── 4. BoundedCharSequence & RegexExecutionGuard Runtime ReDoS Guard ───

    @Test fun boundedCharSequenceStopsExcessiveSteps() {
        val evil = Regex("(a+)+$")
        val bounded = BoundedCharSequence("a".repeat(30) + "!", maxOps = 500, maxDurationMs = 5_000L)
        try {
            evil.containsMatchIn(bounded)
            fail("Expected RegexExecutionLimitException")
        } catch (e: RegexExecutionLimitException) {
            assertEquals("REGEX_STEP_LIMIT", e.message)
        }
    }

    @Test fun boundedCharSequenceStopsExceededDuration() {
        var fakeNanos = 0L
        val bounded = BoundedCharSequence(
            "a".repeat(5_000),
            maxOps = 500_000,
            maxDurationMs = 10L,
            nanoTime = {
                fakeNanos += 20_000_000L
                fakeNanos
            },
        )
        try {
            var count = 0
            for (i in 0 until 2_048) {
                if (bounded[i] == 'a') count++
            }
            fail("Expected RegexExecutionLimitException, read=$count")
        } catch (e: RegexExecutionLimitException) {
            assertEquals("REGEX_TIME_LIMIT", e.message)
        }
    }

    @Test fun regexExecutionGuardTimesOutAndTripsProcessCircuitBreaker() {
        assertFalse(RegexExecutionGuard.isRemoteDisabledForProcess())
        try {
            RegexExecutionGuard.runWithTimeout(timeoutMs = 30L) {
                Thread.sleep(500L)
                "never"
            }
            fail("Expected wall-clock timeout")
        } catch (e: RegexExecutionLimitException) {
            assertEquals("REGEX_WALL_TIMEOUT", e.message)
        }
        assertTrue(RegexExecutionGuard.isRemoteDisabledForProcess())
        // Subsequent call immediately trips circuit breaker without waiting.
        try {
            RegexExecutionGuard.runWithTimeout(timeoutMs = 150L) { "ok" }
            fail("Expected circuit breaker open")
        } catch (e: RegexExecutionLimitException) {
            assertEquals("REMOTE_REGEX_CIRCUIT_OPEN", e.message)
        }
    }

    // ─── 5. Master + Per-Bank ON/OFF Switches (Default OFF) ─────────────────

    @Test fun defaultsAreOffEvenWhenValidSignedBundleIsLoaded() {
        val kp = generateKeyPair()
        val store = PatternStoreEngine(InMemoryPatternPersistence(), publicKeyProvider = { spkiBase64(kp) })
        val customReceived = """(?i)credited\s+ETB\s+([\d,]+\.?\d*)\s+sender\s+([^()\n]+)"""
        val json = sampleBundleJson(version = 1, telebirrReceived = customReceived)
        val applied = store.applySignedPayload(json, sign(json, kp), TEST_APP_VERSION)
        assertTrue(applied is PatternStoreEngine.ApplyResult.Applied)

        // Default: Master=OFF, Bank=OFF -> hardcoded fallback stays active.
        val r0 = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertFalse(r0.isRemote)
        assertEquals(TelebirrSms.RECEIVED, r0.regex.pattern)

        // Master=ON, Telebirr=OFF -> still hardcoded.
        store.updateSwitches(master = true, perBank = mapOf("telebirr" to false))
        val r1 = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertFalse(r1.isRemote)

        // Master=ON, Telebirr=ON, CBE=OFF -> ONLY Telebirr uses remote; CBE stays hardcoded.
        store.updateSwitches(master = true, perBank = mapOf("telebirr" to true, "cbe" to false))
        val rTelebirr = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        val rCbe = store.resolveRegex("cbe", "received", CbeSms.RECEIVED)
        assertTrue(rTelebirr.isRemote)
        assertEquals(customReceived, rTelebirr.regex.pattern)
        assertFalse(rCbe.isRemote)

        // Master flipped back to OFF -> immediately falls back to hardcoded.
        store.updateSwitches(master = false, perBank = mapOf("telebirr" to true))
        assertFalse(store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED).isRemote)
    }

    @Test fun switchesOnWithoutValidSignatureStillUseHardcoded() {
        val kp = generateKeyPair()
        val store = PatternStoreEngine(InMemoryPatternPersistence(), publicKeyProvider = { spkiBase64(kp) })
        store.updateSwitches(master = true, perBank = mapOf("telebirr" to true))

        val customReceived = """(?i)hacked\s+([\d,]+)\s+from\s+(.+)"""
        val json = sampleBundleJson(version = 1, telebirrReceived = customReceived)
        val rejected = store.applySignedPayload(json, "invalidSig==", TEST_APP_VERSION)
        assertTrue(rejected is PatternStoreEngine.ApplyResult.Rejected)

        val resolved = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertFalse(resolved.isRemote)
        assertEquals(TelebirrSms.RECEIVED, resolved.regex.pattern)
    }

    // ─── 6. Anti-Downgrade + Persisted Automatic Rollback ───────────────────

    @Test fun antiDowngradeRejectsOlderVersionAndDoubleFailurePersistsRollback() {
        val kp = generateKeyPair()
        val persistence = InMemoryPatternPersistence()
        val store = PatternStoreEngine(persistence, publicKeyProvider = { spkiBase64(kp) })
        store.updateSwitches(master = true, perBank = mapOf("telebirr" to true))

        val v1Pat = """(?i)v1\s+ETB\s+([\d,]+)\s+from\s+([^()\n]+)"""
        val v2Pat = """(?i)v2\s+ETB\s+([\d,]+)\s+from\s+([^()\n]+)"""
        val jsonV1 = sampleBundleJson(version = 1, telebirrReceived = v1Pat)
        val jsonV2 = sampleBundleJson(version = 2, telebirrReceived = v2Pat)

        assertTrue(store.applySignedPayload(jsonV1, sign(jsonV1, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        assertTrue(store.applySignedPayload(jsonV2, sign(jsonV2, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        assertEquals(2L, store.activeVersion())
        assertEquals(1L, store.previousVersion())

        // Replay of older v1 is rejected (anti-downgrade).
        val replay = store.applySignedPayload(jsonV1, sign(jsonV1, kp), TEST_APP_VERSION)
        assertEquals(PatternStoreEngine.ApplyResult.Rejected("VERSION_DOWNGRADE"), replay)
        // Same version with different content is rejected (prevents equivocation).
        val equivocation = sampleBundleJson(version = 2, telebirrReceived = """(?i)v2b\s+ETB\s+([\d,]+)\s+from\s+([^()\n]+)""")
        assertEquals(
            PatternStoreEngine.ApplyResult.Rejected("VERSION_NOT_INCREMENTED"),
            store.applySignedPayload(equivocation, sign(equivocation, kp), TEST_APP_VERSION),
        )
        assertEquals(v2Pat, store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED).regex.pattern)

        // First runtime failure on v2 -> automatically rolls back to verified v1.
        store.reportRuntimeFailure("telebirr", failedVersion = 2L)
        val afterFirstFail = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertTrue(afterFirstFail.isRemote)
        assertEquals(v1Pat, afterFirstFail.regex.pattern)
        assertEquals(1L, afterFirstFail.patternVersion)

        // Second runtime failure on v1 -> falls back to hardcoded (NEVER loops back to v2!).
        store.reportRuntimeFailure("telebirr", failedVersion = 1L)
        val afterSecondFail = store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertFalse(afterSecondFail.isRemote)
        assertEquals(TelebirrSms.RECEIVED, afterSecondFail.regex.pattern)
        assertEquals(setOf(1L, 2L), store.unhealthyVersionsForBank("telebirr"))

        // Cold restart MUST preserve unhealthy set so broken v2/v1 do not re-activate.
        val restarted = PatternStoreEngine(persistence, publicKeyProvider = { spkiBase64(kp) })
        restarted.loadFromPersistence(TEST_APP_VERSION)
        assertEquals(setOf(1L, 2L), restarted.unhealthyVersionsForBank("telebirr"))
        assertFalse(restarted.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED).isRemote)

        // Newer signed v3 heals automatically while older bad versions remain rejected.
        val v3Pat = """(?i)v3\s+ETB\s+([\d,]+)\s+from\s+([^()\n]+)"""
        val jsonV3 = sampleBundleJson(version = 3, telebirrReceived = v3Pat)
        assertTrue(restarted.applySignedPayload(jsonV3, sign(jsonV3, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        val healed = restarted.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertTrue(healed.isRemote)
        assertEquals(3L, healed.patternVersion)
        assertEquals(v3Pat, healed.regex.pattern)
    }

    // ─── 7. Free vs Premium `allowedBanks` Gating (PREMIUM_SPEC §4.6) ───────

    @Test fun allowedBanksPreventsFreeShopFromLoadingPremiumBankRemotePatterns() {
        val kp = generateKeyPair()
        val store = PatternStoreEngine(InMemoryPatternPersistence(), publicKeyProvider = { spkiBase64(kp) })
        val json = sampleBundleJson(version = 1)
        assertTrue(store.applySignedPayload(json, sign(json, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        store.updateSwitches(
            master = true,
            perBank = mapOf("telebirr" to true, "cbe" to true, "boa" to true, "awash" to true),
        )

        // Default fail-closed = Free banks (telebirr, cbe).
        assertTrue(store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED).isRemote)
        assertTrue(store.resolveRegex("cbe", "received", CbeSms.RECEIVED).isRemote)
        assertFalse(store.resolveRegex("boa", "credited", BoaSms.CREDITED).isRemote)
        assertFalse(store.resolveRegex("awash", "credited", AwashSms.CREDITED).isRemote)

        // Upgrade to Premium -> boa & awash unlock immediately.
        store.updateAllowedBanks(listOf("telebirr", "cbe", "boa", "awash"))
        assertTrue(store.resolveRegex("boa", "credited", BoaSms.CREDITED).isRemote)
        assertTrue(store.resolveRegex("awash", "credited", AwashSms.CREDITED).isRemote)

        // Sign-out / downgrade -> premium remote patterns evicted immediately.
        store.resetAllowedBanksToFree()
        assertFalse(store.resolveRegex("boa", "credited", BoaSms.CREDITED).isRemote)
        assertFalse(store.resolveRegex("awash", "credited", AwashSms.CREDITED).isRemote)
    }

    // ─── 8. Future New-Bank Extensibility & Forward Compatibility ───────────

    @Test fun futureNewBankIsSupportedWithoutBreakingExistingBanks() {
        val kp = generateKeyPair()
        val store = PatternStoreEngine(InMemoryPatternPersistence(), publicKeyProvider = { spkiBase64(kp) })
        val dashenPat = """(?i)dashen\s+credited\s+ETB\s+([\d,]+)\s+from\s+([^\n.]+)"""
        val extraBank = """
            "dashen": {
              "patterns": {
                "credited": ${jsonEscape(dashenPat)}
              }
            }
        """.trimIndent()
        val json = sampleBundleJson(version = 1, extraBankBlock = extraBank)

        // Dynamic switch key discovery works for any future bank slug.
        assertEquals("dashen", RemoteConfigKeys.extractBankSlugFromSwitchKey("remote_bank_dashen_enabled"))
        assertNull(RemoteConfigKeys.extractBankSlugFromSwitchKey("remote_bank_BAD-SLUG_enabled"))

        // Older shop without "dashen" in allowedBanks still accepts the bundle cleanly (forward compatible).
        assertTrue(store.applySignedPayload(json, sign(json, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        store.updateSwitches(master = true, perBank = mapOf("telebirr" to true, "dashen" to true))
        assertTrue(store.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED).isRemote)
        assertFalse(store.resolveRegex("dashen", "credited", "fallback").isRemote)

        // Once "dashen" is added to allowedBanks, its signed remote regex resolves immediately.
        store.updateAllowedBanks(listOf("telebirr", "cbe", "dashen"))
        val dashenResolved = store.resolveRegex("dashen", "credited", "fallback")
        assertTrue(dashenResolved.isRemote)
        assertEquals(dashenPat, dashenResolved.regex.pattern)
    }

    // ─── 9. Cold-Start Persistence Re-Verification ──────────────────────────

    @Test fun coldStartReVerifiesPersistedBundleAndRejectsTamperedStorage() {
        val kp = generateKeyPair()
        val persistence = InMemoryPatternPersistence()
        val store1 = PatternStoreEngine(persistence, publicKeyProvider = { spkiBase64(kp) })
        val customReceived = """(?i)persisted\s+ETB\s+([\d,]+)\s+from\s+([^()\n]+)"""
        val json = sampleBundleJson(version = 3, telebirrReceived = customReceived)

        assertTrue(store1.applySignedPayload(json, sign(json, kp), TEST_APP_VERSION) is PatternStoreEngine.ApplyResult.Applied)
        store1.updateSwitches(master = true, perBank = mapOf("telebirr" to true))

        // Clean restart preserves verified bundle & switches.
        val store2 = PatternStoreEngine(persistence, publicKeyProvider = { spkiBase64(kp) })
        store2.loadFromPersistence(TEST_APP_VERSION)
        val restored = store2.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertTrue(restored.isRemote)
        assertEquals(customReceived, restored.regex.pattern)

        // Simulated rooted-device tamper of persisted JSON -> cold start rejects & falls back to hardcoded.
        persistence.putBatch(
            strings = mapOf("t9_active_json" to json.replace("persisted", "tampered")),
            booleans = emptyMap(),
        )
        val store3 = PatternStoreEngine(persistence, publicKeyProvider = { spkiBase64(kp) })
        store3.loadFromPersistence(TEST_APP_VERSION)
        val afterTamper = store3.resolveRegex("telebirr", "received", TelebirrSms.RECEIVED)
        assertFalse(afterTamper.isRemote)
        assertEquals(TelebirrSms.RECEIVED, afterTamper.regex.pattern)
    }

    // ─── 10. Maintenance Message Sanitization ───────────────────────────────

    @Test fun maintenanceMessageIsSanitizedBoundedAndSurrogateSafe() {
        assertEquals("", RemoteConfigKeys.sanitizeMaintenanceMessage(null))
        assertEquals("ለጥገና ተዘግቷል", RemoteConfigKeys.sanitizeMaintenanceMessage("  ለጥገና ተዘግቷል  \r\n"))
        val tooLong = "ሀ".repeat(500)
        assertEquals(
            RemoteConfigKeys.MAX_MAINTENANCE_MESSAGE_CHARS,
            RemoteConfigKeys.sanitizeMaintenanceMessage(tooLong).length,
        )
        // Emoji (UTF-16 surrogate pair) placed right across index 299..300 must not be split in half.
        val withEmojiAtBoundary = "a".repeat(RemoteConfigKeys.MAX_MAINTENANCE_MESSAGE_CHARS - 1) + "\uD83D\uDEE0"
        val sanitized = RemoteConfigKeys.sanitizeMaintenanceMessage(withEmojiAtBoundary)
        assertEquals(RemoteConfigKeys.MAX_MAINTENANCE_MESSAGE_CHARS - 1, sanitized.length)
        assertFalse(Character.isHighSurrogate(sanitized.last()))
    }
}
