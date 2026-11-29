package com.example.paybirr

/**
 * Task 9 (Rule 12 / PREMIUM_SPEC §4.6.1): Owner's ECDSA P-256 (secp256r1) X.509 SPKI public key
 * in Base64, used to verify signed Firebase Remote Config `parser_patterns` payloads.
 *
 * FAIL-CLOSED BY DESIGN:
 * While [SPKI_BASE64] is blank, [PatternSignatureVerifier] rejects every remote payload and
 * PayBirr runs 100% on its built-in hardcoded bank regexes.
 *
 * How the owner configures this (on their own computer, NEVER committing the private key):
 *   1. Run: `node scripts/sign_parser_patterns.mjs keygen --out-dir ../paybirr-keys`
 *   2. Copy the printed `SPKI_BASE64` string into the constant below.
 *   3. Keep `parser_patterns_private.pem` strictly outside the git repository in an offline backup.
 */
object PatternPublicKey {
    const val SPKI_BASE64: String = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEeetQA9FJS2uj4/GetqSEUcAg3N1cHqTOmCAMJZtxzlUYhEt4Bv2N8G8XbNTQxueo5vv7W1vgvl/BZzjSgtdUKQ=="

    /**
     * Minimum `patternVersion` accepted by this APK build, even after Clear Data or reinstall.
     * Bump this in a future Play Store release whenever older signed bundles are retired so a
     * compromised console cannot replay an obsolete signed bundle onto fresh installs.
     */
    const val MIN_EMBEDDED_PATTERN_VERSION: Long = 1L
}
