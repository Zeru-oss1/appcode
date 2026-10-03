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

    // Invisible Unicode format marks (bidi/zero-width) that Samsung and other OEMs
    // wrap notification strings in. They are not part of the bank text.
    private val INVISIBLE_MARKS =
        Regex("[­​-‏‪-‮⁦-⁩﻿]")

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
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        // A grouped/summary notification carries BOTH a truncated preview line
        // ("...ETB 10.00 from A…") and the full message. Parsing the preview yields a
        // partial sender name and — worse — a partial amount (Rule 5), so preview
        // lines are dropped whenever the remaining text still holds a full match.
        val normalized = preferUntruncated(sanitized)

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

        // Rule 5: a truncated amount is wrong money ("1,250.00" cut to "1,2" = 12 ETB),
        // so any match whose digits run into an ellipsis is skipped, not rounded.
        firstUntruncatedAmount(regexReceived, text)?.let { return parseAmountToMinor(it) }
        firstUntruncatedAmount(regexReceivedAlt, text)?.let { return parseAmountToMinor(it) }

        return null
    }

    private fun firstUntruncatedAmount(regex: Regex, text: String): String? {
        for (match in regex.findAll(text)) {
            val group = match.groups[1] ?: continue
            val after = text.substring(group.range.last + 1)
            if (after.startsWith("…") || after.startsWith("...")) continue
            return match.groupValues[1]
        }
        return null
    }

    private fun extractTelebirrSender(text: String): String? {
        val regexReceived = getRegex("regex_telebirr_received", FALLBACK_RECEIVED)

        // Every occurrence is scored, not just the first: a truncated preview that
        // survived [preferUntruncated] would otherwise win and store "A\u2026" as the name.
        val primary = regexReceived.findAll(text)
            .mapNotNull { cleanSenderCandidate(it.groupValues.getOrNull(2)) }
            .maxByOrNull { it.length }
        if (primary != null) return primary

        // Hardcoded generic fallback: "from <Name>" (allows masked names like "A****e")
        return Regex("""(?i)from\s+([A-Za-z\u00C0-\u024F\u1200-\u137F\s*'\u2019-]+?)(?:\s*\(|\.|\n|$)""")
            .findAll(text)
            .mapNotNull { cleanSenderCandidate(it.groupValues.getOrNull(1)) }
            .maxByOrNull { it.length }
    }

    /**
     * Rejects truncation leftovers and lazy-regex mismatches. A real sender name has
     * at least two letters; "A", "A\u2026" and "A." do not qualify.
     */
    private fun cleanSenderCandidate(raw: String?): String? {
        val cleaned = raw?.trim()?.trimEnd('\u2026', '.', ',', '-', '\u00B7')?.trim() ?: return null
        if (cleaned.length < 2) return null
        if (cleaned.count { it.isLetter() } < 2) return null
        return cleaned
    }

    /**
     * Drops notification preview lines (those carrying an ellipsis) and keeps the
     * result only if a complete "received ETB <amount>" match survives. Fail-safe:
     * when nothing survives, the untouched text is returned and the normal
     * AMOUNT_MISSING / SENDER_MISSING checks apply.
     */
    private fun preferUntruncated(text: String): String {
        if (!text.contains('\u2026') && !text.contains("...")) return text

        val kept = text.split("\n")
            .filterNot { line ->
                val t = line.trimEnd()
                t.contains('\u2026') || t.endsWith("...")
            }
            .joinToString("\n")
            .trim()
        if (kept.isBlank()) return text

        val hasFullMatch =
            getRegex("regex_telebirr_received", FALLBACK_RECEIVED).containsMatchIn(kept) ||
                getRegex("regex_telebirr_received_alt", FALLBACK_RECEIVED_ALT).containsMatchIn(kept)

        return if (hasFullMatch) kept else text
    }

    private fun parseAmountToMinor(raw: String): Long? {
        val cleaned = raw.replace(",", "").trim()
        val value = cleaned.toDoubleOrNull() ?: return null
        if (value <= 0 || value > MAX_AMOUNT_ETB) return null
        return (value * 100).toLong()
    }
}
