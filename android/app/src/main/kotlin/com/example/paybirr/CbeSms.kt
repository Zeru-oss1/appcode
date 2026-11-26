package com.example.paybirr

/**
 * O94: fields of a CBE credit SMS. Pure JVM (no Android, no Remote Config) so it is
 * unit-testable; [NativePaymentParser] passes its Remote Config regexes in.
 *
 * Verified against the owner's 3 real credit SMS (.kiro/bank_message_sample.md, CBE):
 *
 *   Dear <owner> You have received ETB 3,000.00 from account 1**6547 (<payer>) to your
 *   account 1**5758. Your current balance is ETB3,000.12. Thanks for Banking with CBE.
 *   https://mbreciept.cbe.com.et/v2-hfHCxNI2vwCZFzjYNnaM  for feedback: https://forms.gle/…
 *
 * CBE prints no date/time: the arrival time is the payment time (BankEventTime).
 */
object CbeSms {
    // Group 1 = amount, 2 = payer's masked account, 3 = payer name. "to your account" is
    // required: the greeting (owner's name), the owner's own account and a truncated
    // preview never match. Outgoing/other CBE texts have no such sentence → not income.
    const val RECEIVED =
        """(?i)you\s+have\s+received\s+ETB\s*([\d,]+(?:\.\d{1,2})?)\s+from\s+account\s+(\d+\*+\d{4})\s*\(([^()\n]+)\)\s*to\s+your\s+account"""

    // Receipt id from the receipt link (CBE spells the host "mbreciept"). Kept without the
    // "v2-" prefix: rules and receipts accept letters/digits only (firestore.rules refTail /
    // reference, OfferPlanner.receiptReference). Must be followed by a space (all real samples
    // continue with "  for feedback"): a link cut short — with or without "…" — is never taken
    // as a shorter, different reference (that would defeat dedup → double count).
    const val RECEIPT =
        """(?i)https?://mbrec(?:ie|ei)pt\.cbe\.com\.et/v\d+-([A-Za-z0-9]{10,40})(?=\s)"""

    const val BALANCE =
        """(?i)current\s+balance\s+is\s+ETB\s*([\d,]+(?:\.\d{1,2})?)"""

    // Grounded in all 3 real CBE samples ("Dear <owner> You have received…"): stops a
    // credit whose own receipt is missing before any following SMS greeting without guessing
    // an unsampled CBE debit phrase (Rule 2).
    private val NEXT_GREETING = Regex("""(?im)(?:^|\n)\s*Dear\s+""")

    class Fields(
        val amountMinor: Long?,
        val payerAccount: String?,
        val payerName: String?,
        val receiptId: String?,
        val balanceMinor: Long?,
        val slice: String = "",
    )

    /**
     * O132: returns every CBE incoming credit in [text], each bounded strictly to its own
     * window before the next credit or next SMS greeting so one payment can never steal the
     * next payment's receipt link or balance (Rule 6 / Rule 7).
     */
    fun readAll(
        text: String,
        maxWholeEtb: Long,
        received: Regex = Regex(RECEIVED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): List<Fields> {
        val matches = received.findAll(text).toList()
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
                payerAccount = match.groupValues.getOrNull(2)?.trim()?.takeIf { it.isNotEmpty() },
                payerName = cleanName(match.groupValues.getOrNull(3)),
                receiptId = receipt.find(own)?.groupValues?.getOrNull(1)?.takeIf { it.isNotEmpty() },
                // Optional; a balance above the cap is simply not kept.
                balanceMinor = MoneyText.toMinor(balance.find(own)?.groupValues?.getOrNull(1), maxWholeEtb),
                slice = slice,
            )
        }
    }

    /** Null when the text has no CBE incoming sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        received: Regex = Regex(RECEIVED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): Fields? = readAll(text, maxWholeEtb, received, receipt, balance).firstOrNull()

    /** How many CBE incoming SMS one text holds (a BigText notification can join several). */
    fun incomingCount(text: String, received: Regex = Regex(RECEIVED)): Int = received.findAll(text).count()

    /** A real payer name has at least two letters. */
    private fun cleanName(raw: String?): String? {
        val cleaned = raw?.trim() ?: return null
        return cleaned.takeIf { name -> name.count { it.isLetter() } >= 2 }
    }
}
