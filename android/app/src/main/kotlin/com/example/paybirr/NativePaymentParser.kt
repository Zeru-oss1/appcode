package com.example.paybirr

import android.util.Log

/**
 * Native Kotlin Payment Parser
 *
 * Runs ENTIRELY inside the NotificationListenerService — no Flutter engine needed.
 *
 * VERIFIED patterns based on REAL Telebirr SMS samples:
 *   "Dear Abebaw
 *    You have received ETB 1.00 from Abebaw Abebe(2519****7951)
 *    on 07/09/2026 22:48:15. Your transaction number is DI75JCDKKB.
 *    Your current E-Money Account balance is ETB 7.40.
 *    Thank you for using telebirr
 *    Ethio telecom"
 *
 * CBE parser: DISABLED (experimental, not verified with real samples)
 */
object NativePaymentParser {

    private const val TAG = "PaybirrParser"
    private const val MAX_AMOUNT_ETB = 50_000.0 // 50,000 ETB max for retail

    // ─── Telebirr INCOMING patterns (verified from real samples) ─────────────

    /** "You have received ETB 1.00 from Abebaw Abebe(...)" */
    private val TELEBIRR_RECEIVED = Regex(
        """(?i)you\s+have\s+received\s+ETB\s+([\d,]+\.?\d*)\s+from\s+([^()]+?)(?:\s*\([^)]*\))?""",
        RegexOption.IGNORE_CASE
    )

    /** Fallback: any "received ETB <amount>" in any order */
    private val TELEBIRR_RECEIVED_FALLBACK = Regex(
        """(?i)received\s+ETB\s+([\d,]+\.?\d*)""",
        RegexOption.IGNORE_CASE
    )

    /** Transaction number: "Your transaction number is DI75JCDKKB" */
    private val TELEBIRR_TXN_ID = Regex(
        """(?i)transaction\s+number\s+is\s+([A-Z0-9]{6,20})""",
        RegexOption.IGNORE_CASE
    )

    /** Current balance: "Your current E-Money Account balance is ETB 7.40" */
    private val TELEBIRR_BALANCE = Regex(
        """(?i)balance\s+is\s+ETB\s+([\d,]+\.?\d*)""",
        RegexOption.IGNORE_CASE
    )

    /** Outgoing transfer detection — must REJECT these */
    private val TELEBIRR_OUTGOING = Regex(
        """(?i)(you\s+have\s+transferred|transferred\s+ETB|you\s+transferred)""",
        RegexOption.IGNORE_CASE
    )

    /** Telebirr date: "on 07/09/2026 22:48:15" */
    private val TELEBIRR_DATE = Regex(
        """on\s+(\d{2}/\d{2}/\d{4}\s+\d{2}:\d{2}:\d{2})""",
        RegexOption.IGNORE_CASE
    )

    // ─────────────────────────────────────────────────────────────────────────

    data class ParseResult(
        val status: ParseStatus,
        val providerId: String,
        val amountMinor: Long?,           // in cents (ETB * 100)
        val senderName: String?,
        val transactionId: String?,       // for deduplication
        val balanceMinor: Long?,
        val rawText: String,
    )

    enum class ParseStatus {
        PARSED,
        OUTGOING_REJECTED,
        AMOUNT_MISSING,
        SENDER_MISSING,
        PARSE_FAILED,
        PROVIDER_UNSUPPORTED,
    }

    /**
     * Parse a notification text.
     *
     * @param providerHint Routing hint from notification filter (e.g. "telebirr_127")
     * @param text         Raw SMS / notification body
     * @return             ParseResult — always returns, never throws
     */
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

        // Reject outgoing transfers
        if (TELEBIRR_OUTGOING.containsMatchIn(normalized)) {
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
            Log.w(TAG, "⚠️ Telebirr amount not found in: ${text.take(80)}")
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
            Log.w(TAG, "⚠️ Telebirr sender not found in: ${text.take(80)}")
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

        // Extract transaction ID (for deduplication)
        val txnId = TELEBIRR_TXN_ID.find(normalized)?.groupValues?.get(1)

        // Extract balance (optional)
        val balanceMinor = TELEBIRR_BALANCE.find(normalized)?.groupValues?.get(1)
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
        // Primary: "You have received ETB 1.00 from ..."
        val primary = TELEBIRR_RECEIVED.find(text)?.groupValues?.get(1)
        if (primary != null) return parseAmountToMinor(primary)

        // Fallback: "received ETB X.XX"
        val fallback = TELEBIRR_RECEIVED_FALLBACK.find(text)?.groupValues?.get(1)
        if (fallback != null) return parseAmountToMinor(fallback)

        return null
    }

    private fun extractTelebirrSender(text: String): String? {
        // Primary: "from Abebaw Abebe(2519****7951)"
        val match = TELEBIRR_RECEIVED.find(text)
        if (match != null) {
            val captured = match.groupValues.getOrNull(2)?.trim()
            if (!captured.isNullOrBlank()) return captured
        }

        // Fallback: "from <Name>" with or without phone
        val fallback = Regex("""(?i)from\s+([A-Za-z\u00C0-\u024F\u1200-\u137F\s]+?)(?:\s*\(|\.|\n|$)""")
            .find(text)?.groupValues?.get(1)?.trim()
        return fallback?.takeIf { it.isNotBlank() }
    }

    // ─── Shared utilities ─────────────────────────────────────────────────────

    /**
     * Parse "1.00", "1,234.56", "500" → Long cents.
     * Returns null if invalid or exceeds MAX_AMOUNT_ETB.
     */
    private fun parseAmountToMinor(raw: String): Long? {
        val cleaned = raw.replace(",", "").trim()
        val value = cleaned.toDoubleOrNull() ?: return null
        if (value <= 0 || value > MAX_AMOUNT_ETB) return null
        return (value * 100).toLong()
    }
}
