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

    private val MONEY_TEXT = Regex("""(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?""")

    class Fields(
        val amountMinor: Long?,
        val payerAccount: String?,
        val payerName: String?,
        val receiptId: String?,
        val balanceMinor: Long?,
    )

    /** Null when the text has no CBE incoming sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        received: Regex = Regex(RECEIVED),
        receipt: Regex = Regex(RECEIPT),
        balance: Regex = Regex(BALANCE),
    ): Fields? {
        val match = received.find(text) ?: return null
        return Fields(
            amountMinor = toMinor(match.groupValues.getOrNull(1), maxWholeEtb),
            payerAccount = match.groupValues.getOrNull(2)?.trim()?.takeIf { it.isNotEmpty() },
            payerName = cleanName(match.groupValues.getOrNull(3)),
            receiptId = receipt.find(text)?.groupValues?.getOrNull(1)?.takeIf { it.isNotEmpty() },
            // Optional; a balance above the cap is simply not kept.
            balanceMinor = toMinor(balance.find(text)?.groupValues?.getOrNull(1), maxWholeEtb),
        )
    }

    /** Exact text → minor units (no Double). "3,000.12" → 300012; invalid or > cap → null. */
    fun toMinor(raw: String?, maxWholeEtb: Long): Long? {
        val cleaned = raw?.trim() ?: return null
        if (!MONEY_TEXT.matches(cleaned)) return null
        val parts = cleaned.replace(",", "").split('.')
        val whole = parts[0].toLongOrNull() ?: return null
        // Bound before multiplication: oversized input cannot overflow.
        if (whole > maxWholeEtb) return null
        val fraction = parts.getOrNull(1)?.padEnd(2, '0')?.toLongOrNull() ?: 0L
        val minor = whole * 100L + fraction
        return minor.takeIf { it > 0L && it <= maxWholeEtb * 100L }
    }

    /** A real payer name has at least two letters. */
    private fun cleanName(raw: String?): String? {
        val cleaned = raw?.trim() ?: return null
        return cleaned.takeIf { name -> name.count { it.isLetter() } >= 2 }
    }
}
