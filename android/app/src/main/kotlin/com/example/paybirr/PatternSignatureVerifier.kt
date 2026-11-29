package com.example.paybirr

import java.security.KeyFactory
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.X509EncodedKeySpec

/**
 * Task 9 (Rule 12 / PREMIUM_SPEC §4.6.1): Pure-JVM ECDSA P-256 (`SHA256withECDSA`) verifier
 * for Firebase Remote Config `parser_patterns` payloads.
 *
 * Fail-closed guarantees:
 * - Blank or unconfigured public key -> false (hardcoded defaults remain active).
 * - Non-P-256 EC key or malformed X.509 SPKI -> false.
 * - Blank payload or malformed Base64/DER signature -> false.
 * - Any JCA exception -> false (never throws).
 *
 * Signs/verifies the exact UTF-8 bytes of `payload.trim()` to match `scripts/sign_parser_patterns.mjs`
 * and tolerate Firebase Console trailing newline trimming without loosening payload integrity.
 */
object PatternSignatureVerifier {

    private const val EXPECTED_CURVE_BITS = 256
    private const val MIN_DER_SIG_BYTES = 8
    private const val MAX_DER_SIG_BYTES = 128

    fun verify(
        payload: String,
        signatureBase64: String,
        publicKeySpkiBase64: String = PatternPublicKey.SPKI_BASE64,
    ): Boolean {
        val trimmedPayload = payload.trim()
        if (trimmedPayload.isEmpty()) return false
        if (signatureBase64.isBlank()) return false
        if (publicKeySpkiBase64.isBlank()) return false

        return try {
            val keyBytes = StrictJson.decodeBase64(publicKeySpkiBase64) ?: return false
            val sigBytes = StrictJson.decodeBase64(signatureBase64) ?: return false
            if (sigBytes.size !in MIN_DER_SIG_BYTES..MAX_DER_SIG_BYTES) return false

            val keyFactory = KeyFactory.getInstance("EC")
            val publicKey = keyFactory.generatePublic(X509EncodedKeySpec(keyBytes)) as? ECPublicKey
                ?: return false

            // Reject any elliptic curve other than P-256 (secp256r1).
            val fieldBits = publicKey.params?.curve?.field?.fieldSize ?: return false
            if (fieldBits != EXPECTED_CURVE_BITS) return false

            val verifier = Signature.getInstance("SHA256withECDSA")
            verifier.initVerify(publicKey)
            verifier.update(trimmedPayload.toByteArray(Charsets.UTF_8))
            verifier.verify(sigBytes)
        } catch (e: Exception) {
            // Pure-JVM fail-closed verifier: callers on Android log the rejection reason.
            false
        }
    }
}
