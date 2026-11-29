package com.example.paybirr

import android.util.Log

/**
 * Native Kotlin Payment Parser (Task 9: Signed Remote Config + Hardcoded Fallback)
 *
 * Runs ENTIRELY inside the capture background worker (O8).
 *
 * Resolves regexes through [RemotePatternSync] (ECDSA P-256 verified, statically ReDoS-checked,
 * Master + per-bank ON/OFF default OFF, `allowedBanks`-gated, compiled-cached). Whenever any
 * remote regex is active for a bank, a [BoundedCharSequence] runtime guard protects against
 * catastrophic backtracking; any runtime failure automatically rolls back that bank to its
 * previously verified bundle or built-in hardcoded patterns and immediately re-parses the SMS
 * so no payment is ever lost (Rule 6).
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
        Regex("[\u00AD\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]")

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

    /** Resolves a verified remote regex (if Master + bank switch + allowedBanks allow) or fallback. */
    private fun resolvePattern(
        bankId: String,
        patternKey: String,
        fallback: String,
        forceFallback: Boolean,
    ): PatternStoreEngine.ResolvedRegex {
        if (forceFallback) {
            return PatternStoreEngine.ResolvedRegex(
                Regex(fallback, RegexOption.IGNORE_CASE),
                isRemote = false,
            )
        }
        return try {
            RemotePatternSync.resolveRegex(bankId, patternKey, fallback)
        } catch (e: Exception) {
            Log.w(TAG, "PATTERN_RESOLVE_FALLBACK bank=$bankId error=${e.javaClass.simpleName}")
            PatternStoreEngine.ResolvedRegex(
                Regex(fallback, RegexOption.IGNORE_CASE),
                isRemote = false,
            )
        }
    }

    /**
     * Guards any active remote regexes with [RegexExecutionGuard] (150 ms daemon-thread wall-clock
     * timeout protecting Android's native ICU engine) + [BoundedCharSequence] (step cap on JVM).
     * Zero overhead when running on hardcoded defaults (all switches OFF).
     * Throws [RegexExecutionLimitException] if a remote regex exceeds time or step caps.
     */
    private fun preflightRemoteRegexes(
        text: String,
        resolved: List<PatternStoreEngine.ResolvedRegex>,
    ): Long? {
        val remoteOnly = resolved.filter { it.isRemote }
        if (remoteOnly.isEmpty()) return null
        val version = remoteOnly.firstNotNullOfOrNull { it.patternVersion }
        val nonMatchProbe = text.take(400) + "\u0007"
        RegexExecutionGuard.runWithTimeout {
            for (item in remoteOnly) {
                item.regex.findAll(BoundedCharSequence(text)).forEach { _ -> }
                item.regex.find(BoundedCharSequence(nonMatchProbe))
            }
        }
        return version
    }

    /**
     * Executes [parseAttempt] with verified remote patterns when active; if a remote regex trips
     * [RegexExecutionLimitException] or throws unexpectedly, rolls back that exact bank version
     * (persisted across restarts) and retries immediately with built-in hardcoded patterns (Rule 6).
     */
    private fun <T> withRemoteGuard(
        bankId: String,
        parseAttempt: (forceFallback: Boolean, onRemoteVersion: (Long?) -> Unit) -> Pair<Boolean, T>,
    ): T {
        var attemptedRemoteVersion: Long? = null
        return try {
            parseAttempt(false) { ver -> if (ver != null) attemptedRemoteVersion = ver }.second
        } catch (e: RegexExecutionLimitException) {
            Log.w(
                TAG,
                "REMOTE_REGEX_LIMIT_HIT bank=$bankId version=${attemptedRemoteVersion ?: -1L} " +
                    "reason=${e.message} action=ROLLBACK_FALLBACK",
            )
            RemotePatternSync.reportRuntimeFailure(bankId, attemptedRemoteVersion)
            parseAttempt(true) {}.second
        } catch (e: Exception) {
            if (attemptedRemoteVersion != null || RemotePatternSync.isRemoteActiveForBank(bankId)) {
                Log.w(
                    TAG,
                    "REMOTE_PARSE_RETRY_FALLBACK bank=$bankId version=${attemptedRemoteVersion ?: -1L} " +
                        "error=${e.javaClass.simpleName}",
                )
                RemotePatternSync.reportRuntimeFailure(bankId, attemptedRemoteVersion)
                parseAttempt(true) {}.second
            } else {
                throw e
            }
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
                providerHint.startsWith("telebirr") ->
                    withRemoteGuard("telebirr") { force, onVer -> parseTelebirrAll(text, force, onVer) }
                providerHint.startsWith("cbe") ->
                    withRemoteGuard("cbe") { force, onVer -> parseCbeAll(text, force, onVer) }
                providerHint.startsWith("boa") ->
                    withRemoteGuard("boa") { force, onVer -> parseBoaAll(text, force, onVer) }
                providerHint.startsWith("awash") ->
                    withRemoteGuard("awash") { force, onVer -> parseAwashAll(text, force, onVer) }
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

    private fun parseTelebirrAll(
        text: String,
        forceFallback: Boolean,
        onRemoteVersion: (Long?) -> Unit,
    ): Pair<Boolean, List<ParseResult>> {
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val rReceived = resolvePattern("telebirr", "received", FALLBACK_RECEIVED, forceFallback)
        val rReceivedAlt = resolvePattern("telebirr", "received_alt", FALLBACK_RECEIVED_ALT, forceFallback)
        val rAmReceived = resolvePattern("telebirr", "am_received", FALLBACK_AM_RECEIVED, forceFallback)
        val rTxnId = resolvePattern("telebirr", "txnid", FALLBACK_TXN_ID, forceFallback)
        val rAmTxnId = resolvePattern("telebirr", "am_txnid", FALLBACK_AM_TXN_ID, forceFallback)
        val rBalance = resolvePattern("telebirr", "balance", FALLBACK_BALANCE, forceFallback)
        val rAmBalance = resolvePattern("telebirr", "am_balance", FALLBACK_AM_BALANCE, forceFallback)
        val rOutgoing = resolvePattern("telebirr", "outgoing", FALLBACK_OUTGOING, forceFallback)

        val allResolved = listOf(rReceived, rReceivedAlt, rAmReceived, rTxnId, rAmTxnId, rBalance, rAmBalance, rOutgoing)
        val usedRemote = allResolved.any { it.isRemote }
        onRemoteVersion(allResolved.firstNotNullOfOrNull { if (it.isRemote) it.patternVersion else null })
        preflightRemoteRegexes(sanitized, allResolved)

        val regexReceived = rReceived.regex
        val regexReceivedAlt = rReceivedAlt.regex
        val regexAmReceived = rAmReceived.regex
        val regexTxnId = rTxnId.regex
        val regexAmTxnId = rAmTxnId.regex
        val regexBalance = rBalance.regex
        val regexAmBalance = rAmBalance.regex
        val regexOutgoing = rOutgoing.regex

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
                return usedRemote to listOf(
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
            return usedRemote to listOf(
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

        return usedRemote to entries.map { f ->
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
        val bankId = if (cbe) "cbe" else "boa"
        return try {
            val normalized = INVISIBLE_MARKS.replace(text.replace("\r\n", "\n").replace("\r", "\n"), "")
            withRemoteGuard(bankId) { force, onVer ->
                val resolved = if (cbe) {
                    resolvePattern("cbe", "received", CbeSms.RECEIVED, force)
                } else {
                    resolvePattern("boa", "credited", BoaSms.CREDITED, force)
                }
                if (resolved.isRemote) onVer(resolved.patternVersion)
                preflightRemoteRegexes(normalized, listOf(resolved))
                val count = if (cbe) {
                    CbeSms.incomingCount(normalized, resolved.regex)
                } else {
                    BoaSms.incomingCount(normalized, resolved.regex)
                }
                resolved.isRemote to count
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
    private fun parseCbeAll(
        text: String,
        forceFallback: Boolean,
        onRemoteVersion: (Long?) -> Unit,
    ): Pair<Boolean, List<ParseResult>> {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val rReceived = resolvePattern("cbe", "received", CbeSms.RECEIVED, forceFallback)
        val rReceipt = resolvePattern("cbe", "receipt", CbeSms.RECEIPT, forceFallback)
        val rBalance = resolvePattern("cbe", "balance", CbeSms.BALANCE, forceFallback)
        val allResolved = listOf(rReceived, rReceipt, rBalance)
        val usedRemote = allResolved.any { it.isRemote }
        onRemoteVersion(allResolved.firstNotNullOfOrNull { if (it.isRemote) it.patternVersion else null })
        preflightRemoteRegexes(normalized, allResolved)

        val entries = CbeSms.readAll(
            normalized,
            MAX_AMOUNT_ETB,
            received = rReceived.regex,
            receipt = rReceipt.regex,
            balance = rBalance.regex,
        )
        if (entries.isEmpty()) {
            Log.w(TAG, "⚠️ CBE not parsed status=AMOUNT_MISSING")
            return usedRemote to listOf(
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

        return usedRemote to entries.map { fields ->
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
    private fun parseBoaAll(
        text: String,
        forceFallback: Boolean,
        onRemoteVersion: (Long?) -> Unit,
    ): Pair<Boolean, List<ParseResult>> {
        val normalized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val rCredited = resolvePattern("boa", "credited", BoaSms.CREDITED, forceFallback)
        val rReceipt = resolvePattern("boa", "receipt", BoaSms.RECEIPT, forceFallback)
        val rBalance = resolvePattern("boa", "balance", BoaSms.BALANCE, forceFallback)
        val allResolved = listOf(rCredited, rReceipt, rBalance)
        val usedRemote = allResolved.any { it.isRemote }
        onRemoteVersion(allResolved.firstNotNullOfOrNull { if (it.isRemote) it.patternVersion else null })
        preflightRemoteRegexes(normalized, allResolved)

        val entries = BoaSms.readAll(
            normalized,
            MAX_AMOUNT_ETB,
            credited = rCredited.regex,
            receipt = rReceipt.regex,
            balance = rBalance.regex,
        )
        if (entries.isEmpty()) {
            Log.w(TAG, "⚠️ BOA not parsed status=AMOUNT_MISSING")
            return usedRemote to listOf(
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

        return usedRemote to entries.map { fields ->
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
    private fun parseAwashAll(
        text: String,
        forceFallback: Boolean,
        onRemoteVersion: (Long?) -> Unit,
    ): Pair<Boolean, List<ParseResult>> {
        val sanitized = INVISIBLE_MARKS.replace(
            text.replace("\r\n", "\n").replace("\r", "\n"),
            ""
        ).trim()

        val rCredited = resolvePattern("awash", "credited", AwashSms.CREDITED, forceFallback)
        val rOutgoing = resolvePattern("awash", "outgoing", AwashSms.OUTGOING, forceFallback)
        val rBalance = resolvePattern("awash", "balance", AwashSms.BALANCE, forceFallback)
        val rReceiptLink = resolvePattern("awash", "receipt_link", AwashSms.RECEIPT_LINK, forceFallback)
        val allResolved = listOf(rCredited, rOutgoing, rBalance, rReceiptLink)
        val usedRemote = allResolved.any { it.isRemote }
        onRemoteVersion(allResolved.firstNotNullOfOrNull { if (it.isRemote) it.patternVersion else null })
        preflightRemoteRegexes(sanitized, allResolved)

        val credited = rCredited.regex
        val outgoing = rOutgoing.regex
        val balance = rBalance.regex
        val receiptLink = rReceiptLink.regex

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
                return usedRemote to listOf(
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
            return usedRemote to listOf(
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

        return usedRemote to entries.map { fields ->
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
