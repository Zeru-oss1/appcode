package com.example.paybirr

import android.util.Log
import com.google.firebase.remoteconfig.FirebaseRemoteConfig

/**
 * Native Kotlin Payment Parser (Remote Config Enabled)
 *
 * Runs ENTIRELY inside the capture background worker (O8).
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

    // ─── Telebirr Hardcoded Fallbacks (defined in pure JVM TelebirrSms) ─────

    private const val FALLBACK_RECEIVED = TelebirrSms.RECEIVED
    private const val FALLBACK_RECEIVED_ALT = TelebirrSms.RECEIVED_ALT
    private const val FALLBACK_TXN_ID = TelebirrSms.TXN_ID
    private const val FALLBACK_BALANCE = TelebirrSms.BALANCE
    private const val FALLBACK_OUTGOING = TelebirrSms.OUTGOING
    private const val FALLBACK_AM_RECEIVED = TelebirrSms.AM_RECEIVED
    private const val FALLBACK_AM_TXN_ID = TelebirrSms.AM_TXN_ID
    private const val FALLBACK_AM_BALANCE = TelebirrSms.AM_BALANCE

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

    /**
     * Single-result convenience entry point (kept for backward compatibility).
     * When [text] holds multiple SMS, prefer [parseAll] so no payment is dropped (O132).
     */
    fun parse(providerHint: String, text: String): ParseResult {
        val all = parseAll(providerHint, text)
        return all.firstOrNull { it.status == ParseStatus.PARSED } ?: all.first()
    }

    /**
     * O132: parses EVERY incoming bank SMS carried inside [text] for [providerHint]
     * (Telebirr EN+AM, CBE, BOA, Awash). Always returns at least one [ParseResult]
     * (never empty, never throws — Rule 8). Each result carries its own slice in
     * [ParseResult.rawText] (memory only) so non-PARSED rows get distinct fallback IDs.
     */
    fun parseAll(providerHint: String, text: String): List<ParseResult> {
        return try {
            when {
                providerHint.startsWith("telebirr") -> parseTelebirrAll(text)
                providerHint.startsWith("cbe") -> parseCbeAll(text)
                providerHint.startsWith("boa") -> parseBoaAll(text)
                providerHint.startsWith("awash") -> parseAwashAll(text)
                else -> listOf(
                    ParseResult(
                        status = ParseStatus.PROVIDER_UNSUPPORTED,
                        providerId = providerHint,
                        amountMinor = null,
                        senderName = null,
                        senderAccount = null,
                        transactionId = null,
                        balanceMinor = null,
                        rawText = text,
                    )
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "PARSE_EXCEPTION error=${e.javaClass.simpleName}")
            listOf(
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
            )
        }
    }

    // ─── Telebirr ─────────────────────────────────────────────────────────────

    private fun parseTelebirrAll(text: String): List<ParseResult> {
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val regexReceived = getRegex("regex_telebirr_received", FALLBACK_RECEIVED)
        val regexReceivedAlt = getRegex("regex_telebirr_received_alt", FALLBACK_RECEIVED_ALT)
        val regexAmReceived = getRegex("regex_telebirr_am_received", FALLBACK_AM_RECEIVED)
        val regexTxnId = getRegex("regex_telebirr_txnid", FALLBACK_TXN_ID)
        val regexAmTxnId = getRegex("regex_telebirr_am_txnid", FALLBACK_AM_TXN_ID)
        val regexBalance = getRegex("regex_telebirr_balance", FALLBACK_BALANCE)
        val regexAmBalance = getRegex("regex_telebirr_am_balance", FALLBACK_AM_BALANCE)
        val regexOutgoing = getRegex("regex_telebirr_outgoing", FALLBACK_OUTGOING)

        // A grouped/summary notification may carry a truncated preview line ("...ETB 10.00 from A…")
        // alongside complete SMS. Drop ellipsis-only preview lines when a complete match survives,
        // while keeping lines that already hold a complete reference.
        val normalized = preferUntruncated(
            sanitized,
            fullMatches = listOf(regexReceived, regexReceivedAlt, regexAmReceived),
            completeRefMatches = listOf(regexTxnId, regexAmTxnId),
        )

        val entries = TelebirrSms.readAll(
            text = normalized,
            maxWholeEtb = MAX_AMOUNT_ETB,
            received = regexReceived,
            receivedAlt = regexReceivedAlt,
            amReceived = regexAmReceived,
            txnId = regexTxnId,
            amTxnId = regexAmTxnId,
            balance = regexBalance,
            amBalance = regexAmBalance,
            outgoing = regexOutgoing,
        )

        if (entries.isEmpty()) {
            if (TelebirrSms.isOutgoing(normalized, regexOutgoing)) {
                Log.d(TAG, "⚠️ Telebirr outgoing transfer — rejected")
                return listOf(
                    ParseResult(
                        status = ParseStatus.OUTGOING_REJECTED,
                        providerId = "telebirr",
                        amountMinor = null,
                        senderName = null,
                        senderAccount = null,
                        transactionId = null,
                        balanceMinor = null,
                        rawText = text,
                    )
                )
            }
            Log.w(TAG, "⚠️ Telebirr amount not found")
            return listOf(
                ParseResult(
                    status = ParseStatus.AMOUNT_MISSING,
                    providerId = "telebirr",
                    amountMinor = null,
                    senderName = null,
                    senderAccount = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            )
        }

        return entries.map { f ->
            val status = when {
                f.amountMinor == null -> ParseStatus.AMOUNT_MISSING
                f.senderName.isNullOrBlank() -> ParseStatus.SENDER_MISSING
                f.transactionId.isNullOrBlank() -> ParseStatus.MISSING_REFERENCE
                else -> ParseStatus.PARSED
            }
            if (status != ParseStatus.PARSED) {
                Log.w(TAG, "⚠️ Telebirr not parsed status=${status.name}")
            } else {
                Log.d(TAG, "PARSE_TELEBIRR_PARSED balancePresent=${f.balanceMinor != null} accountPresent=${f.senderAccount != null}")
            }
            val parsed = status == ParseStatus.PARSED
            ParseResult(
                status = status,
                providerId = "telebirr",
                amountMinor = f.amountMinor,
                senderName = f.senderName?.trim().takeIf { status != ParseStatus.AMOUNT_MISSING },
                senderAccount = f.senderAccount.takeIf { status != ParseStatus.AMOUNT_MISSING && status != ParseStatus.SENDER_MISSING },
                transactionId = f.transactionId.takeIf { parsed },
                balanceMinor = f.balanceMinor.takeIf { parsed },
                rawText = f.slice.ifBlank { text },
                bankTimeMs = f.bankTimeMs.takeIf { parsed },
            )
        }
    }

    // ─── CBE (O94) ────────────────────────────────────────────────────────────

    /**
     * O120/D4: incoming SMS of [providerHint] in one text, for the "one SMS" check on `when`.
     * Only banks that print no time need it (CBE, BOA); Telebirr/Awash print their own time → 0.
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
    private fun parseCbeAll(text: String): List<ParseResult> {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val entries = CbeSms.readAll(
            normalized,
            MAX_AMOUNT_ETB,
            received = getRegex("regex_cbe_received", CbeSms.RECEIVED),
            receipt = getRegex("regex_cbe_receipt", CbeSms.RECEIPT),
            balance = getRegex("regex_cbe_balance", CbeSms.BALANCE),
        )
        if (entries.isEmpty()) {
            Log.w(TAG, "⚠️ CBE not parsed status=AMOUNT_MISSING")
            return listOf(
                ParseResult(
                    status = ParseStatus.AMOUNT_MISSING,
                    providerId = "cbe",
                    amountMinor = null,
                    senderName = null,
                    senderAccount = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            )
        }

        return entries.map { fields ->
            val status = when {
                fields.amountMinor == null -> ParseStatus.AMOUNT_MISSING
                fields.payerName == null -> ParseStatus.SENDER_MISSING
                fields.receiptId == null -> ParseStatus.MISSING_REFERENCE
                else -> ParseStatus.PARSED
            }
            if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ CBE not parsed status=${status.name}")
            else Log.d(TAG, "PARSE_CBE_PARSED balancePresent=${fields.balanceMinor != null} accountPresent=${fields.payerAccount != null}")

            val parsed = status == ParseStatus.PARSED
            ParseResult(
                status = status,
                providerId = "cbe",
                amountMinor = fields.amountMinor,
                senderName = fields.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
                senderAccount = fields.payerAccount.takeIf { status != ParseStatus.AMOUNT_MISSING },
                transactionId = fields.receiptId.takeIf { parsed },
                balanceMinor = fields.balanceMinor.takeIf { parsed },
                rawText = fields.slice.ifBlank { text },
            )
        }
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
    private fun parseBoaAll(text: String): List<ParseResult> {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val entries = BoaSms.readAll(
            normalized,
            MAX_AMOUNT_ETB,
            credited = getRegex("regex_boa_credited", BoaSms.CREDITED),
            receipt = getRegex("regex_boa_receipt", BoaSms.RECEIPT),
            balance = getRegex("regex_boa_balance", BoaSms.BALANCE),
        )
        if (entries.isEmpty()) {
            Log.w(TAG, "⚠️ BOA not parsed status=AMOUNT_MISSING")
            return listOf(
                ParseResult(
                    status = ParseStatus.AMOUNT_MISSING,
                    providerId = "boa",
                    amountMinor = null,
                    senderName = null,
                    senderAccount = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            )
        }

        return entries.map { fields ->
            val status = when {
                fields.amountMinor == null -> ParseStatus.AMOUNT_MISSING
                fields.payerName == null -> ParseStatus.SENDER_MISSING
                fields.receiptId == null -> ParseStatus.MISSING_REFERENCE
                else -> ParseStatus.PARSED
            }
            if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ BOA not parsed status=${status.name}")
            else Log.d(TAG, "PARSE_BOA_PARSED balancePresent=${fields.balanceMinor != null}")

            val parsed = status == ParseStatus.PARSED
            ParseResult(
                status = status,
                providerId = "boa",
                amountMinor = fields.amountMinor,
                senderName = fields.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
                senderAccount = null,
                transactionId = fields.receiptId.takeIf { parsed },
                balanceMinor = fields.balanceMinor.takeIf { parsed },
                rawText = fields.slice.ifBlank { text },
            )
        }
    }

    // ─── Awash (O95, Premium bank) ────────────────────────────────────────────

    /**
     * Telebirr's contract (owner 2026-11-20): pure payer "You have sent" SMS are rejected
     * (never income); when outgoing + incoming appear in one notification text, every incoming
     * credit is still parsed (O132, Rule 6). Amount, payer name, Txn ID and the complete receipt
     * link are mandatory; the bank's printed date/time is the payment time (checked against the
     * arrival like Telebirr, BankEventTime). Owner 2026-11-20 ("like a masked account"):
     * senderAccount = "****" + last 4 Txn ID digits; reference = receipt-link code. Balance optional.
     */
    private fun parseAwashAll(text: String): List<ParseResult> {
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()
        val credited = getRegex("regex_awash_credited", AwashSms.CREDITED)
        val outgoing = getRegex("regex_awash_outgoing", AwashSms.OUTGOING)
        val balance = getRegex("regex_awash_balance", AwashSms.BALANCE)
        val receiptLink = getRegex("regex_awash_receipt_link", AwashSms.RECEIPT_LINK)

        // Same as Telebirr: drop ellipsis preview lines without a complete receipt link
        // whenever a complete credit SMS survives, while keeping a complete SMS whose footer
        // line ended in an ellipsis.
        val normalized = preferUntruncated(
            sanitized,
            fullMatches = listOf(credited),
            completeRefMatches = listOf(receiptLink),
        )

        val entries = AwashSms.readAll(
            normalized,
            MAX_AMOUNT_ETB,
            credited = credited,
            balance = balance,
            receiptLink = receiptLink,
            outgoing = outgoing,
        )
        if (entries.isEmpty()) {
            if (AwashSms.isOutgoing(normalized, outgoing)) {
                Log.d(TAG, "⚠️ Awash outgoing transfer — rejected")
                return listOf(
                    ParseResult(
                        status = ParseStatus.OUTGOING_REJECTED,
                        providerId = "awash",
                        amountMinor = null,
                        senderName = null,
                        senderAccount = null,
                        transactionId = null,
                        balanceMinor = null,
                        rawText = text,
                    )
                )
            }
            Log.w(TAG, "⚠️ Awash not parsed status=AMOUNT_MISSING")
            return listOf(
                ParseResult(
                    status = ParseStatus.AMOUNT_MISSING,
                    providerId = "awash",
                    amountMinor = null,
                    senderName = null,
                    senderAccount = null,
                    transactionId = null,
                    balanceMinor = null,
                    rawText = text,
                )
            )
        }

        return entries.map { fields ->
            val status = when {
                fields.amountMinor == null -> ParseStatus.AMOUNT_MISSING
                fields.payerName == null -> ParseStatus.SENDER_MISSING
                AwashSms.maskedTxn(fields.txnId) == null || fields.receiptCode == null -> ParseStatus.MISSING_REFERENCE
                else -> ParseStatus.PARSED
            }
            if (status != ParseStatus.PARSED) Log.w(TAG, "⚠️ Awash not parsed status=${status.name}")
            else Log.d(TAG, "PARSE_AWASH_PARSED balancePresent=${fields.balanceMinor != null} timePresent=${fields.bankTimeMs != null}")

            val parsed = status == ParseStatus.PARSED
            ParseResult(
                status = status,
                providerId = "awash",
                amountMinor = fields.amountMinor,
                senderName = fields.payerName.takeIf { status != ParseStatus.AMOUNT_MISSING },
                senderAccount = AwashSms.maskedTxn(fields.txnId).takeIf { status != ParseStatus.AMOUNT_MISSING },
                transactionId = fields.receiptCode.takeIf { parsed },
                balanceMinor = fields.balanceMinor.takeIf { parsed },
                rawText = fields.slice.ifBlank { text },
                bankTimeMs = fields.bankTimeMs.takeIf { parsed },
            )
        }
    }

    /**
     * Drops notification preview lines (those carrying an ellipsis and lacking a complete
     * reference) and keeps the result only if a complete incoming match survives. Fail-safe:
     * when nothing survives, the untouched text is returned and normal checks apply.
     */
    private fun preferUntruncated(
        text: String,
        fullMatches: List<Regex>,
        completeRefMatches: List<Regex>,
    ): String {
        if (!text.contains('\u2026') && !text.contains("...")) return text

        val kept = text.split("\n")
            .filterNot { line ->
                val t = line.trimEnd()
                val looksTruncated = t.contains('\u2026') || t.endsWith("...")
                looksTruncated && completeRefMatches.none { it.containsMatchIn(t) }
            }
            .joinToString("\n")
            .trim()
        if (kept.isBlank()) return text

        return if (fullMatches.any { it.containsMatchIn(kept) }) kept else text
    }
}
