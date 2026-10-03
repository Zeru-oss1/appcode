package com.example.paybirr

import android.util.Log
import com.google.firebase.remoteconfig.FirebaseRemoteConfig

/**
 * Native Kotlin Payment Parser (Remote Config Enabled)
 *
 * Runs ENTIRELY inside the NotificationProcessor coroutine.
 *
 * Fetches dynamic Regex patterns from Firebase Remote Config, falling back to
 * verified hardcoded patterns.
 * 
 * 🚨 SECURITY TODO (TASK 9 - RULE 12):
 * All RemoteConfig Regex strings MUST be cryptographically verified using a Digital Signature
 * (HMAC or RSA) before being passed to the Kotlin Regex engine. If the signature is invalid
 * or missing, the parser MUST fallback to the hardcoded secure defaults to prevent catastrophic
 * backtracking (ReDoS) or arbitrary execution payloads.
 */
object NativePaymentParser {

    private const val TAG = "PaybirrParser"
    private const val MAX_AMOUNT_ETB = 50_000.0 // 50,000 ETB max for retail

    // ─── Telebirr Hardcoded Fallbacks ────────────────────────────────────────

    private const val FALLBACK_RECEIVED = """(?i)you\s+have\s+received\s+ETB\s+([\d,]+\.?\d*)\s+from\s+([^()]+?)(?=\s*\(|\s+on\s+\d|[.\n]|$)"""
    private const val FALLBACK_RECEIVED_ALT = """(?i)received\s+ETB\s+([\d,]+\.?\d*)"""
    private const val FALLBACK_TXN_ID = """(?i)transaction\s+number\s+is\s+([A-Z0-9]{6,20})"""
    private const val FALLBACK_BALANCE = """(?i)balance\s+is\s+ETB\s+([\d,]+\.?\d*)"""
    private const val FALLBACK_OUTGOING = """(?i)(you\s+have\s+transferred|transferred\s+ETB|you\s+transferred)"""

    // Helper to get Regex from Remote Config or Fallback
    private fun getRegex(key: String, fallback: String): Regex {
        return try {
            val config = FirebaseRemoteConfig.getInstance()
            val remoteStr = config.getString(key)
            if (remoteStr.isNotBlank()) {
                Regex(remoteStr, RegexOption.IGNORE_CASE)
            } else {
                Regex(fallback, RegexOption.IGNORE_CASE)
            }
        } catch (e: Exception) {
            Log.w(TAG, "⚠️ Failed to read RemoteConfig for $key, using fallback", e)
            Regex(fallback, RegexOption.IGNORE_CASE)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────

    data class ParseResult(
        val status: ParseStatus,
        val providerId: String,
        val amountMinor: Long?,
        val senderName: String?,
        val transactionId: String?,
        val balanceMinor: Long?,
        val rawText: String,
    )

    enum class ParseStatus {
        PARSED,
        OUTGOING_REJECTED,
        AMOUNT_MISSING,
        SENDER_MISSING,
        MISSING_REFERENCE,
        PARSE_FAILED,
        PROVIDER_UNSUPPORTED,
    }

    fun parse(providerHint: String, text: String): ParseResult {
        return try {
            when {
                providerHint.startsWith("telebirr") -> parseTelebirr(text)
                // CBE: disabled/experimental
                providerHint.startsWith("cbe") -> ParseResult(
                    status = ParseStatus.PROVIDER_UNSUPPORTED,
                    providerId = "cbe",
                    amountMinor = null,
                    senderName = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
                else -> ParseResult(
                    status = ParseStatus.PROVIDER_UNSUPPORTED,
                    providerId = providerHint,
                    amountMinor = null,
                    senderName = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "❌ Parse exception for hint=$providerHint", e)
            ParseResult(
                status = ParseStatus.PARSE_FAILED,
                providerId = providerHint,
                amountMinor = null,
                senderName = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }
    }

    // ─── Telebirr ─────────────────────────────────────────────────────────────

    private fun parseTelebirr(text: String): ParseResult {
        val normalized = text.replace("\r\n", "\n").replace("\r", "\n").trim()

        val regexOutgoing = getRegex("regex_telebirr_outgoing", FALLBACK_OUTGOING)
        val regexTxnId = getRegex("regex_telebirr_txnid", FALLBACK_TXN_ID)
        val regexBalance = getRegex("regex_telebirr_balance", FALLBACK_BALANCE)

        // Reject outgoing transfers
        if (regexOutgoing.containsMatchIn(normalized)) {
            Log.d(TAG, "⚠️ Telebirr outgoing transfer — rejected")
            return ParseResult(
                status = ParseStatus.OUTGOING_REJECTED,
                providerId = "telebirr",
                amountMinor = null,
                senderName = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Extract amount
        val amountMinor = extractTelebirrAmount(normalized)
        if (amountMinor == null) {
            Log.w(TAG, "⚠️ Telebirr amount not found")
            return ParseResult(
                status = ParseStatus.AMOUNT_MISSING,
                providerId = "telebirr",
                amountMinor = null,
                senderName = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Extract sender (mandatory)
        val senderName = extractTelebirrSender(normalized)
        if (senderName.isNullOrBlank()) {
            Log.w(TAG, "⚠️ Telebirr sender not found")
            return ParseResult(
                status = ParseStatus.SENDER_MISSING,
                providerId = "telebirr",
                amountMinor = amountMinor,
                senderName = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Extract transaction ID
        val txnId = regexTxnId.find(normalized)?.groupValues?.get(1)
        if (txnId.isNullOrBlank()) {
            Log.w(TAG, "⚠️ Telebirr transaction ID (Reference ID) missing. Rejecting per Rule 2.")
            return ParseResult(
                status = ParseStatus.MISSING_REFERENCE,
                providerId = "telebirr",
                amountMinor = amountMinor,
                senderName = senderName.trim(),
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Extract balance
        val balanceMinor = regexBalance.find(normalized)?.groupValues?.get(1)
            ?.let { parseAmountToMinor(it) }

        Log.d(TAG, "✅ Telebirr parsed: ETB ${amountMinor / 100.0} from=$senderName txn=$txnId")

        return ParseResult(
            status = ParseStatus.PARSED,
            providerId = "telebirr",
            amountMinor = amountMinor,
            senderName = senderName.trim(),
            transactionId = txnId,
            balanceMinor = balanceMinor,
            rawText = text,
        )
    }

    private fun extractTelebirrAmount(text: String): Long? {
        val regexReceived = getRegex("regex_telebirr_received", FALLBACK_RECEIVED)
        val regexReceivedAlt = getRegex("regex_telebirr_received_alt", FALLBACK_RECEIVED_ALT)
        
        val primary = regexReceived.find(text)?.groupValues?.get(1)
        if (primary != null) return parseAmountToMinor(primary)

        val fallback = regexReceivedAlt.find(text)?.groupValues?.get(1)
        if (fallback != null) return parseAmountToMinor(fallback)

        return null
    }

    private fun extractTelebirrSender(text: String): String? {
        val regexReceived = getRegex("regex_telebirr_received", FALLBACK_RECEIVED)
        
        val match = regexReceived.find(text)
        if (match != null) {
            val captured = match.groupValues.getOrNull(2)?.trim()
            // A 1-char name means a lazy-regex mismatch (e.g. old Remote Config pattern) -> use fallback below.
            if (!captured.isNullOrBlank() && captured.length >= 2) return captured
        }

        // Hardcoded generic fallback: "from <Name>"
        val fallback = Regex("""(?i)from\s+([A-Za-z\u00C0-\u024F\u1200-\u137F\s]+?)(?:\s*\(|\.|\n|$)""")
            .find(text)?.groupValues?.get(1)?.trim()
        return fallback?.takeIf { it.isNotBlank() }
    }

    private fun parseAmountToMinor(raw: String): Long? {
        val cleaned = raw.replace(",", "").trim()
        val value = cleaned.toDoubleOrNull() ?: return null
        if (value <= 0 || value > MAX_AMOUNT_ETB) return null
        return (value * 100).toLong()
    }
}
