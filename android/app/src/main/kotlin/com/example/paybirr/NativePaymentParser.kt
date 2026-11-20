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
    // Owner 2026-11-10 (D5, test phase): a RECEIVED payment up to 300,000 ETB is kept, so a big
    // transfer is never lost. Requests stay ≤ 50,000 (PaymentRequest.maxAmountMinor, rules); a
    // payment above that never enters matching (PaymentMatcher.MAX_MATCH_AMOUNT_MINOR).
    private const val MAX_AMOUNT_ETB = 300_000L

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

    // ─── Telebirr Amharic Hardcoded Fallbacks ────────────────────────────────
    //
    // Telebirr sends in the language the customer picked, so the same payment can
    // arrive in Amharic. Verified against the owner's device (2026-10-04):
    //
    //   ውድ Abebaw
    //   ከ Ayilala Dejen(2519****8943) 50.00 ብር በ 17/09/2026 20:15:14 ተቀብለዋል፡፡
    //   የሂሳብ እንቅስቃሴ ቁጥርዎ DIH9TDUZHP ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  51.31 ብር ነዉ፡፡
    //
    // GROUP ORDER IS REVERSED from the English pattern: Amharic puts the sender
    // before the amount, so group 1 = sender and group 2 = amount.
    //
    // "ተቀብለዋል" (= you received) is REQUIRED and must sit in the same sentence as the
    // amount — `[^፡\n]*` cannot cross the Ethiopic full stop "፡". That is what keeps
    // the balance figure ("ቀሪ ሂሳብ 51.31 ብር") and an outgoing Amharic message from
    // being read as income (Rule 5/6).
    private const val FALLBACK_AM_RECEIVED =
        """ከ\s*([^()\n፡]+?)\s*(?:\([^)\n]*\))?\s*([\d,]+(?:\.\d+)?)\s*ብር[^፡\n]*ተቀብለዋል"""
    private const val FALLBACK_AM_TXN_ID =
        """(?:የሂሳብ\s+)?እንቅስቃሴ\s+ቁጥር\S*\s+([A-Z0-9]{6,20})"""
    private const val FALLBACK_AM_BALANCE =
        """ቀሪ\s+ሂሳብ\s+([\d,]+(?:\.\d+)?)\s*ብር"""

    // 🚨 NO Amharic outgoing pattern yet — the owner has not produced a sent-money
    // sample in Amharic, and Rule 2 forbids inventing one. Safe for now because
    // income REQUIRES "ተቀብለዋል": an Amharic outgoing message simply fails to parse
    // (it is never counted as income). It is stored as an unread row instead, which
    // is why the "unknown message" alert (§5.3.1) is the next job.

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
        val senderAccount: String?, // Masked account from incoming SMS (e.g., "2519****7951")
        val transactionId: String?,
        val balanceMinor: Long?,
        val rawText: String,
        // Task 6 part A: payment time printed by the bank (ms), null when the SMS has none.
        val bankTimeMs: Long? = null,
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
                providerHint.startsWith("cbe") -> parseCbe(text)
                providerHint.startsWith("boa") -> parseBoa(text)
                providerHint.startsWith("awash") -> parseAwash(text)
                else -> ParseResult(
                    status = ParseStatus.PROVIDER_UNSUPPORTED,
                    providerId = providerHint,
                    amountMinor = null,
                    senderName = null,
                    senderAccount = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "PARSE_EXCEPTION error=${e.javaClass.simpleName}")
            ParseResult(
                status = ParseStatus.PARSE_FAILED,
                providerId = providerHint,
                amountMinor = null,
                senderName = null,
                senderAccount = null,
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
                senderAccount = null,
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
                senderAccount = null,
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
                senderAccount = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Extract masked account (optional — does not fail the payment if absent)
        val senderAccount = extractTelebirrAccount(normalized, senderName)

        // Amharic fields are eligible only with an explicit incoming sentence.
        // A balance/reference alone must never turn an unknown message into income.
        val hasAmharicIncoming = getRegex(
            "regex_telebirr_am_received", FALLBACK_AM_RECEIVED
        ).containsMatchIn(normalized)

        // Keep English extraction first; use the existing Amharic pattern only
        // after the received-amount and mandatory-sender checks above passed.
        val txnId = regexTxnId.find(normalized)?.groupValues?.get(1)
            ?: if (hasAmharicIncoming) getRegex(
                "regex_telebirr_am_txnid", FALLBACK_AM_TXN_ID
            ).find(normalized)?.groupValues?.getOrNull(1) else null
        if (txnId.isNullOrBlank()) {
            Log.w(TAG, "⚠️ Telebirr transaction ID (Reference ID) missing. Rejecting per Rule 2.")
            return ParseResult(
                status = ParseStatus.MISSING_REFERENCE,
                providerId = "telebirr",
                amountMinor = amountMinor,
                senderName = senderName.trim(),
                senderAccount = senderAccount,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        // Keep the English balance path unchanged. Amharic balance is optional
        // and uses its own exact conversion; never use it as payment amount.
        val balanceMinor = regexBalance.find(normalized)?.groupValues?.get(1)
            ?.let { parseAmountToMinor(it) }
            ?: if (hasAmharicIncoming) getRegex(
                "regex_telebirr_am_balance", FALLBACK_AM_BALANCE
            ).find(normalized)?.groupValues?.getOrNull(1)
                ?.let { parseAmharicAmountToMinor(it) } else null

        Log.d(TAG, "PARSE_TELEBIRR_PARSED balancePresent=${balanceMinor != null} accountPresent=${senderAccount != null}")

        return ParseResult(
            status = ParseStatus.PARSED,
            providerId = "telebirr",
            amountMinor = amountMinor,
            senderName = senderName.trim(),
            senderAccount = senderAccount,
            transactionId = txnId,
            balanceMinor = balanceMinor,
            rawText = text,
            bankTimeMs = BankEventTime.telebirrMs(normalized),
        )
    }

    // ─── CBE (O94) ────────────────────────────────────────────────────────────

    /**
     * O120/D4: incoming SMS of [providerHint] in one text, for the "one SMS" check on `when`.
     * Only banks that print no time need it (CBE, BOA); Telebirr prints its own time → 0.
     * Failure → Int.MAX_VALUE (fail closed).
     */
    fun incomingCount(providerHint: String, text: String): Int {
        val cbe = providerHint.startsWith("cbe")
        val boa = providerHint.startsWith("boa")
        if (!cbe && !boa) return 0
        return try {
            val normalized = INVISIBLE_MARKS.replace(text.replace("\r\n", "\n").replace("\r", "\n"), "")
            if (cbe) {
                CbeSms.incomingCount(normalized, getRegex("regex_cbe_received", CbeSms.RECEIVED))
            } else {
                BoaSms.incomingCount(normalized, getRegex("regex_boa_credited", BoaSms.CREDITED))
            }
        } catch (e: Exception) {
            Log.w(TAG, "NO_TIME_BANK_COUNT_FAILED error=${e.javaClass.simpleName}")
            Int.MAX_VALUE
        }
    }

    /**
     * Same contract as Telebirr: amount, payer name and reference are mandatory (a CBE text
     * without its receipt link is never a payment — owner D2, 2026-11-10); payer account and
     * balance are optional. No bank time: CBE prints none.
     */
    private fun parseCbe(text: String): ParseResult {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val fields = CbeSms.read(
            normalized,
            MAX_AMOUNT_ETB,
            received = getRegex("regex_cbe_received", CbeSms.RECEIVED),
            receipt = getRegex("regex_cbe_receipt", CbeSms.RECEIPT),
            balance = getRegex("regex_cbe_balance", CbeSms.BALANCE),
        )
        val status = when {
            fields?.amountMinor == null -> ParseStatus.AMOUNT_MISSING
            fields?.payerName == null -> ParseStatus.SENDER_MISSING
            fields?.receiptId == null -> ParseStatus.MISSING_REFERENCE
            else -> ParseStatus.PARSED
        }
        if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ CBE not parsed status=${status.name}")
        else Log.d(TAG, "PARSE_CBE_PARSED balancePresent=${fields?.balanceMinor != null} accountPresent=${fields?.payerAccount != null}")

        val parsed = status == ParseStatus.PARSED
        return ParseResult(
            status = status,
            providerId = "cbe",
            amountMinor = fields?.amountMinor,
            senderName = fields?.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
            senderAccount = fields?.payerAccount.takeIf { status != ParseStatus.AMOUNT_MISSING },
            transactionId = fields?.receiptId.takeIf { parsed },
            balanceMinor = fields?.balanceMinor.takeIf { parsed },
            rawText = text,
        )
    }

    // ─── BOA (O95, Premium bank) ──────────────────────────────────────────────

    /**
     * Same contract as CBE: amount, payer name and reference are mandatory (a BOA text
     * without its complete Receipt link is never a payment). BOA prints no payer
     * account/phone → senderAccount stays null, so the employee's check code is the last 2
     * characters of the receipt number (PaymentMatcher.verificationCode). Balance is
     * optional. No bank time: BOA prints none (BankEventTime, same path as CBE). The
     * Feedback / "Link your Fayda" / help lines are never read.
     */
    private fun parseBoa(text: String): ParseResult {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val fields = BoaSms.read(
            normalized,
            MAX_AMOUNT_ETB,
            credited = getRegex("regex_boa_credited", BoaSms.CREDITED),
            receipt = getRegex("regex_boa_receipt", BoaSms.RECEIPT),
            balance = getRegex("regex_boa_balance", BoaSms.BALANCE),
        )
        val status = when {
            fields?.amountMinor == null -> ParseStatus.AMOUNT_MISSING
            fields?.payerName == null -> ParseStatus.SENDER_MISSING
            fields?.receiptId == null -> ParseStatus.MISSING_REFERENCE
            else -> ParseStatus.PARSED
        }
        if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ BOA not parsed status=${status.name}")
        else Log.d(TAG, "PARSE_BOA_PARSED balancePresent=${fields?.balanceMinor != null}")

        val parsed = status == ParseStatus.PARSED
        return ParseResult(
            status = status,
            providerId = "boa",
            amountMinor = fields?.amountMinor,
            senderName = fields?.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
            senderAccount = null,
            transactionId = fields?.receiptId.takeIf { parsed },
            balanceMinor = fields?.balanceMinor.takeIf { parsed },
            rawText = text,
        )
    }

    // ─── Awash (O95, Premium bank) ────────────────────────────────────────────

    /**
     * Telebirr's contract (owner 2026-11-20): the payer's own "You have sent" SMS is rejected
     * first (never income); amount, payer name, Txn ID and the complete receipt link are
     * mandatory; the bank's printed date/time is the payment time (checked against the arrival
     * like Telebirr, BankEventTime). Owner 2026-11-20 ("like a masked account"): senderAccount =
     * "****" + last 4 Txn ID digits (the employee's code, like Telebirr's masked phone); the
     * reference = the receipt-link code (like CBE / BOA), never the full Txn ID. Balance optional.
     */
    private fun parseAwash(text: String): ParseResult {
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()
        val credited = getRegex("regex_awash_credited", AwashSms.CREDITED)
        // Same as Telebirr: a cut preview line ("…" / "...") is dropped whenever the rest still
        // holds a complete credit SMS, so a preview can never supply the amount or the name.
        val normalized = preferUntruncated(sanitized, listOf(credited))

        if (AwashSms.isOutgoing(normalized, getRegex("regex_awash_outgoing", AwashSms.OUTGOING))) {
            Log.d(TAG, "⚠️ Awash outgoing transfer — rejected")
            return ParseResult(
                status = ParseStatus.OUTGOING_REJECTED,
                providerId = "awash",
                amountMinor = null,
                senderName = null,
                senderAccount = null,
                transactionId = null,
                balanceMinor = null,
                rawText = text,
            )
        }

        val fields = AwashSms.read(
            normalized,
            MAX_AMOUNT_ETB,
            credited = credited,
            balance = getRegex("regex_awash_balance", AwashSms.BALANCE),
            receiptLink = getRegex("regex_awash_receipt_link", AwashSms.RECEIPT_LINK),
        )
        val status = when {
            fields?.amountMinor == null -> ParseStatus.AMOUNT_MISSING
            fields?.payerName == null -> ParseStatus.SENDER_MISSING
            AwashSms.maskedTxn(fields?.txnId) == null || fields?.receiptCode == null -> ParseStatus.MISSING_REFERENCE
            else -> ParseStatus.PARSED
        }
        if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ Awash not parsed status=${status.name}")
        else Log.d(TAG, "PARSE_AWASH_PARSED balancePresent=${fields?.balanceMinor != null} timePresent=${fields?.bankTimeMs != null}")

        val parsed = status == ParseStatus.PARSED
        return ParseResult(
            status = status,
            providerId = "awash",
            amountMinor = fields?.amountMinor,
            senderName = fields?.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
            senderAccount = AwashSms.maskedTxn(fields?.txnId).takeIf { status != ParseStatus.AMOUNT_MISSING },
            transactionId = fields?.receiptCode.takeIf { parsed },
            balanceMinor = fields?.balanceMinor.takeIf { parsed },
            rawText = text,
            bankTimeMs = fields?.bankTimeMs.takeIf { parsed },
        )
    }

    private fun extractTelebirrAmount(text: String): Long? {
        val regexReceived = getRegex("regex_telebirr_received", FALLBACK_RECEIVED)
        val regexReceivedAlt = getRegex("regex_telebirr_received_alt", FALLBACK_RECEIVED_ALT)
        val regexAmReceived = getRegex("regex_telebirr_am_received", FALLBACK_AM_RECEIVED)

        // Rule 5: a truncated amount is wrong money ("1,250.00" cut to "1,2" = 12 ETB),
        // so any match whose digits run into an ellipsis is skipped, not rounded.
        firstUntruncatedAmount(regexReceived, text)?.let { return parseAmountToMinor(it) }
        // Amharic keeps the amount in group 2, because the sender comes first.
        firstUntruncatedAmount(regexAmReceived, text, group = 2)?.let { return parseAmharicAmountToMinor(it) }
        firstUntruncatedAmount(regexReceivedAlt, text)?.let { return parseAmountToMinor(it) }

        return null
    }

    private fun firstUntruncatedAmount(regex: Regex, text: String, group: Int = 1): String? {
        for (match in regex.findAll(text)) {
            val matched = match.groups[group] ?: continue
            if (MoneyText.isCutAfter(text, matched.range.last + 1)) continue
            return match.groupValues[group]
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

        // Reuse the same incoming sentence as amount extraction: group 1 is
        // the payer, not the greeting/owner name or a standalone "from" phrase.
        val amharic = getRegex("regex_telebirr_am_received", FALLBACK_AM_RECEIVED)
            .findAll(text)
            .mapNotNull {
                val raw = it.groupValues.getOrNull(1)?.trimEnd()
                // Without a masked account, the permissive existing pattern can
                // absorb an amount's sign into the name. Reject, never erase it.
                if (raw == null || raw.endsWith('-') || raw.endsWith('+')) null
                else cleanSenderCandidate(raw)
            }
            .maxByOrNull { it.length }
        if (amharic != null) return amharic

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
     * Extracts the masked account/phone number from Telebirr incoming SMS.
     * Example: "from Ayilala Dejen(2519****8943)" → "2519****8943"
     *
     * Returns only the already-masked value present in the SMS immediately after
     * the sender name. Never reconstructs or guesses hidden digits. If absent or
     * malformed, returns null without failing the payment parse (account is optional).
     */
    private fun extractTelebirrAccount(text: String, senderName: String): String? {
        // Pattern: escaped sender name followed by optional whitespace and parentheses
        // containing digits, asterisks, and optional spaces/dashes
        val escapedName = Regex.escape(senderName.trim())
        val accountPattern = Regex("""$escapedName\s*\(([\d*\s-]+)\)""")
        val match = accountPattern.find(text) ?: return null
        val raw = match.groupValues.getOrNull(1)?.trim() ?: return null
        
        // Validate: must contain at least one digit and at least one asterisk (masked)
        if (!raw.contains('*')) return null
        if (!raw.any { it.isDigit() }) return null
        
        // Clean: remove spaces and dashes, keep only digits and asterisks
        val cleaned = raw.replace(" ", "").replace("-", "")
        
        // Sanity check: reasonable length (Ethiopian phone: 10-13 chars with mask)
        if (cleaned.length < 8 || cleaned.length > 20) return null
        
        return cleaned
    }

    /**
     * Drops notification preview lines (those carrying an ellipsis) and keeps the
     * result only if a complete English/Amharic incoming match survives. Fail-safe:
     * when nothing survives, the untouched text is returned and the normal
     * AMOUNT_MISSING / SENDER_MISSING checks apply.
     */
    private fun preferUntruncated(text: String, fullMatches: List<Regex>? = null): String {
        if (!text.contains('\u2026') && !text.contains("...")) return text

        val kept = text.split("\n")
            .filterNot { line ->
                val t = line.trimEnd()
                t.contains('\u2026') || t.endsWith("...")
            }
            .joinToString("\n")
            .trim()
        if (kept.isBlank()) return text

        // O95: Awash passes its own complete-SMS pattern; Telebirr keeps its three (unchanged).
        if (fullMatches != null) return if (fullMatches.any { it.containsMatchIn(kept) }) kept else text

        val hasFullMatch =
            getRegex("regex_telebirr_received", FALLBACK_RECEIVED).containsMatchIn(kept) ||
                getRegex("regex_telebirr_received_alt", FALLBACK_RECEIVED_ALT).containsMatchIn(kept) ||
                getRegex("regex_telebirr_am_received", FALLBACK_AM_RECEIVED).containsMatchIn(kept)

        return if (hasFullMatch) kept else text
    }

    // O121: both languages use the one exact conversion shared by every bank (MoneyText).
    private fun parseAmharicAmountToMinor(raw: String): Long? = MoneyText.toMinor(raw, MAX_AMOUNT_ETB)

    private fun parseAmountToMinor(raw: String): Long? = MoneyText.toMinor(raw, MAX_AMOUNT_ETB)
}
