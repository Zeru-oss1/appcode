package com.example.paybirr

/**
 * O95: fields of a Bank of Abyssinia (BOA) credit SMS. Pure JVM (no Android, no Remote
 * Config) so it is unit-testable; [NativePaymentParser] passes its Remote Config regexes in.
 *
 * Verified against the owner's 2 real credit SMS (.kiro/bank_message_sample.md, BOA; SMS
 * sender shown on the phone: "BOA"):
 *
 *   Dear <owner>, your account 1*****57 was credited with ETB 10.00 by <payer>. Available
 *   Balance: ETB 36.72.
 *   Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318HJONN05171
 *   Feedback: https://cs.bankofabyssinia.com/cs/?trx=CFT26318LJVNN
 *   Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect
 *   For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia.
 *
 * Only the "credited" sentence and the Receipt link are read. The Feedback, "Link your
 * Fayda" (temporary — owner 2026-11-19) and help lines are never looked at, so the bank
 * can drop or reorder them and nothing changes here.
 *
 * BOA prints no date/time (the arrival time is the payment time — BankEventTime, same as
 * CBE) and no payer account/phone, so the employee's check code is the last 2 characters
 * of the receipt number (PaymentMatcher.verificationCode REFERENCE fallback). Owner
 * 2026-11-20: the payer sees the same receipt number.
 */
object BoaSms {
    // Group 1 = amount, 2 = payer name. "your account … was credited with" is required: the
    // greeting (owner's name), a debit ("was debited with") and any other BOA text never
    // match → not income. The name ends at the FIRST full stop that is followed by a space,
    // a line end or the end of the text — whatever sentence comes next ("Available
    // Balance", "Receipt:", "For help…"), so no later sentence can ever be taken into the
    // name (review 2026-11-20). A dot followed by a letter ("W.Mariam") stays in the name; a
    // preview cut inside the name never matches. Known limit: a name written with a leading
    // initial and a space ("A. Kebede") is not read (no name → not matched, kept on the
    // phone) rather than guessed.
    const val CREDITED =
        """(?i)your\s+account\s+[\d*]+\s+was\s+credited\s+with\s+ETB\s*([\d,]+(?:\.\d{1,2})?)\s+by\s+([^\n]+?)\.(?=\s|$)"""

    // Receipt number from the Receipt link only ("/slip/?trx="). The Feedback link
    // ("/cs/?trx=CFT…") is another number and is never taken. Only the COMPLETE shape of
    // the real samples is a receipt number: "FT" + 5 digits + 5 letters/digits + 5 digits
    // (FT26318HJONN05171), not followed by another letter/digit. A link that was cut or
    // wrapped ("…FT26318HJONN05" + line break) is shorter → never taken as a different,
    // shorter reference (that would defeat dedup → the same payment counted twice; review
    // 2026-11-20). If BOA ever changes this shape, BOA texts stop being read as payments
    // (kept on the phone, never guessed) until this pattern is updated.
    const val RECEIPT =
        """(?i)https?://cs\.bankofabyssinia\.com/slip/\?trx=(FT\d{5}[A-Z0-9]{5}\d{5})(?![A-Za-z0-9])"""

    const val BALANCE =
        """(?i)Available\s+Balance\s*:?\s*ETB\s*([\d,]+(?:\.\d{1,2})?)"""

    // Grounded in both real BOA samples ("Dear <owner>,"): bounds each credit before a
    // following SMS greeting without guessing an unsampled BOA debit phrase (Rule 2).
    private val NEXT_GREETING = Regex("""(?im)(?:^|\n)\s*Dear\s+""")

    class Fields(
        val amountMinor: Long?,
        val payerName: String?,
        val receiptId: String?,
        val balanceMinor: Long?,
        val slice: String = "",
    )

    /**
     * O132: returns every BOA credit in [text], each bounded to its own window before the
     * next credit or next SMS greeting so a credit whose own receipt is missing never takes
     * a later payment's receipt or balance.
     */
    fun readAll(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): List<Fields> {
        val matches = credited.findAll(text).toList()
        if (matches.isEmpty()) return emptyList()
        val greetingStarts = NEXT_GREETING.findAll(text).map { it.range.first }.toList()
        return matches.mapIndexed { index, match ->
            val from = match.range.last + 1
            val nextCredit = matches.getOrNull(index + 1)?.range?.first ?: text.length
            val nextGreeting = greetingStarts.firstOrNull { it >= from } ?: text.length
            val until = minOf(nextCredit, nextGreeting).coerceAtLeast(from)
            val own = text.substring(from, until)
            val slice = text.substring(match.range.first, until).trim()
            Fields(
                amountMinor = MoneyText.toMinor(match.groupValues.getOrNull(1), maxWholeEtb),
                payerName = cleanName(match.groupValues.getOrNull(2)),
                receiptId = receiptId(own, receipt),
                // Optional; a balance above the cap is simply not kept.
                balanceMinor = MoneyText.toMinor(balance.find(own)?.groupValues?.getOrNull(1), maxWholeEtb),
                slice = slice,
            )
        }
    }

    /** Null when the text has no BOA "credited" sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): Fields? = readAll(text, maxWholeEtb, credited, receipt, balance).firstOrNull()

    /** The complete receipt number in [text], or null (missing, cut or wrapped link). */
    fun receiptId(text: String, receipt: Regex = Regex(RECEIPT)): String? =
        receipt.find(text)?.groupValues?.getOrNull(1)?.takeIf { it.isNotEmpty() }

    /** How many BOA credit SMS one text holds (a BigText notification can join several). */
    fun incomingCount(text: String, credited: Regex = Regex(CREDITED)): Int = credited.findAll(text).count()

    /**
     * A real payer name has at least two letters. A name that still ends with a dot or holds
     * an ellipsis was cut by a preview ("Shewan Bog...") → no name (never a shorter name).
     */
    private fun cleanName(raw: String?): String? {
        val cleaned = raw?.trim() ?: return null
        if (cleaned.endsWith(".") || cleaned.contains('…')) return null
        return cleaned.takeIf { name -> name.count { it.isLetter() } >= 2 }
    }
}
