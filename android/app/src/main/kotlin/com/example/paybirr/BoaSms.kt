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
    // match → not income. The name ends at the full stop that closes the sentence (before
    // "Available Balance", "Receipt:", a line end or the end of the text), so a dot inside
    // a name ("A. Kebede") stays in the name and a preview cut inside the name never matches.
    const val CREDITED =
        """(?i)your\s+account\s+[\d*]+\s+was\s+credited\s+with\s+ETB\s*([\d,]+(?:\.\d{1,2})?)\s+by\s+([^\n]+?)\.(?=\s*(?:Available\s+Balance|Receipt\s*:|\n|$))"""

    // Receipt number from the Receipt link only ("/slip/?trx="). The Feedback link
    // ("/cs/?trx=CFT…") is another number and is never taken. The whole run of letters and
    // digits is captured; [receiptId] then decides whether the link is complete.
    const val RECEIPT =
        """(?i)https?://cs\.bankofabyssinia\.com/slip/\?trx=([A-Za-z0-9]{10,40})(?![A-Za-z0-9])"""

    const val BALANCE =
        """(?i)Available\s+Balance\s*:?\s*ETB\s*([\d,]+(?:\.\d{1,2})?)"""

    // The receipt number in both real samples: "FT" + 5 digits + 5 letters/digits + 5 digits
    // (FT26318HJONN05171). Used only for a link that is the very last thing in the text.
    private val COMPLETE_RECEIPT = Regex("""FT\d{5}[A-Z0-9]{5}\d{5}""")

    class Fields(
        val amountMinor: Long?,
        val payerName: String?,
        val receiptId: String?,
        val balanceMinor: Long?,
    )

    /** Null when the text has no BOA "credited" sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): Fields? {
        val match = credited.find(text) ?: return null
        return Fields(
            amountMinor = MoneyText.toMinor(match.groupValues.getOrNull(1), maxWholeEtb),
            payerName = cleanName(match.groupValues.getOrNull(2)),
            receiptId = receiptId(text, receipt),
            // Optional; a balance above the cap is simply not kept.
            balanceMinor = MoneyText.toMinor(balance.find(text)?.groupValues?.getOrNull(1), maxWholeEtb),
        )
    }

    /**
     * The receipt number, or null when the link is missing or may be cut short. A cut link
     * must never be taken as a shorter, different number (that would defeat dedup → the same
     * payment counted twice):
     * - followed by a space / line end (both real samples continue with "Feedback:") → taken;
     * - the very last thing in the text (the bank dropped the lines after it, or a preview
     *   ended there) → taken only in the complete shape of the real samples;
     * - followed by anything else ("…", ".") → not taken.
     */
    fun receiptId(text: String, receipt: Regex = Regex(RECEIPT)): String? {
        val match = receipt.find(text) ?: return null
        if (match.groups.size < 2) return null
        val group = match.groups[1] ?: return null
        val id = group.value
        if (id.isEmpty()) return null
        val end = group.range.last + 1
        return when {
            end < text.length && text[end].isWhitespace() -> id
            end >= text.length && COMPLETE_RECEIPT.matches(id) -> id
            else -> null
        }
    }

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
