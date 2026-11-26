package com.example.paybirr

/**
 * O95: fields of an Awash Bank credit SMS (Premium bank). Pure JVM (no Android, no Remote
 * Config) so it is unit-testable; [NativePaymentParser] passes its Remote Config regexes in.
 *
 * Verified against the owner's 2 real receiver SMS + 2 payer SMS of the same payments
 * (.kiro/bank_message_sample.md, Awash, 2026-11-20):
 *
 *   Dear Customer, ETB 3,500 has been credited to your account from <payer> on :
 *   2026-11-20 11:47:43  with Txn ID: 261120114731937 . Your available balance is now ETB
 *   3,551.23. Receipt  Link: https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M. Contact
 *   center  8980. Help us do better – …
 *
 * Follows the Telebirr contract (owner 2026-11-20): the bank prints its own date/time, so
 * the payment time is that printed time, checked against the arrival like Telebirr
 * (BankEventTime, "awash" in BANKS_WITH_TIME). The payer's own "You have sent" SMS is never
 * income.
 *
 * Owner 2026-11-20 (review finding 1, "like a masked account"): the Txn ID is kept ONLY as a
 * masked account "****1937" (last 4 digits = the employee's check code, exactly like Telebirr's
 * masked phone). The reference (dedup key + offer id) is the receipt-link code, like CBE / BOA:
 * random, so nobody can rebuild it from the offer id, the shop id and the paid time (the full
 * Txn ID could be: its first 10 digits are the printed date/time). No complete receipt link →
 * not a payment (same as CBE, owner D2).
 */
object AwashSms {
    // Group 1 = amount, 2 = payer name, 3–8 = year, month, day, hour, minute, second
    // (24-hour, East Africa Time like Telebirr), 9 = Txn ID. The whole sentence is required
    // in this order, so the greeting, the balance, a debit and the payer's "You have sent"
    // SMS never match.
    // - Payer name (review 2026-11-20): letters (any script) and name marks only — space . '
    //   ’ - / — at most 80 characters. It can never run over a comma or a digit, so a cut
    //   preview ("… from ALPHA...") followed by another full SMS on the same line can never
    //   lend its amount to the next payment's Txn ID; the bound also keeps the search short.
    // - Date/time: read when it has the real shape; if Awash ever prints it differently or
    //   leaves it out, the payment is still read with NO bank time → like Telebirr it goes to
    //   owner review (BankEventTime: a bank that prints a time but none was read = Suspect),
    //   never dropped and never dated from the Txn ID.
    // - The Txn ID counts only when COMPLETE: its digits must be followed by " ." and then a
    //   space or the end — a preview cut inside the number never matches (a shorter, different
    //   reference would defeat dedup → the same payment counted twice).
    const val CREDITED =
        """(?i)ETB\s*([\d,]+(?:\.\d{1,2})?)\s+has\s+been\s+credited\s+to\s+your\s+account\s+from\s+([\p{L}\p{M}][\p{L}\p{M}.'’/\- ]{1,79}?)\s+(?:on\s*:\s*(?:(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})|[0-9:/\- ]{1,30}?)?\s*)?with\s+Txn\s+ID\s*:\s*(\d{10,20})(?=\s*\.(?:\s|$))"""

    // The payer's own SMS ("You have sent ETB … To (…) … by Transaction ID: …").
    const val OUTGOING = """(?i)you\s+have\s+sent\s+ETB"""

    const val BALANCE =
        """(?i)available\s+balance\s+is\s+now\s+ETB\s*([\d,]+(?:\.\d{1,2})?)"""

    // The bank's own receipt link from the receiver SMS ("Receipt  Link: https://…"),
    // complete only when followed by the sentence's "." and a space / the end (a cut link is
    // never kept). Host and port are fixed to the real samples.
    const val RECEIPT_LINK =
        """(?i)Receipt\s+Link\s*:\s*(https://awashpay\.awashbank\.com:8225/[A-Za-z0-9-]{6,60})(?=\.(?:\s|$))"""

    // Grounded in all 4 real Awash samples ("Dear Customer,").
    private val NEXT_GREETING = Regex("""(?im)(?:^|\n)\s*Dear\s+""")

    class Fields(
        val amountMinor: Long?,
        val payerName: String?,
        val txnId: String?,
        /** Bank date/time in ms (UTC), or null when it is missing or impossible (→ review). */
        val bankTimeMs: Long?,
        val balanceMinor: Long?,
        val receiptLink: String?,
        /** Letters/digits of the receipt link's code ("-2KK4XAE17L-6KYL1M" → "2KK4XAE17L6KYL1M"). */
        val receiptCode: String?,
        val slice: String = "",
    )

    /** True for the payer's own "You have sent" SMS (never income). */
    fun isOutgoing(text: String, outgoing: Regex = Regex(OUTGOING)): Boolean = outgoing.containsMatchIn(text)

    /**
     * O132: returns every Awash credit in [text], each bounded to its own window before the
     * next credit, next outgoing sentence, or next SMS greeting so balance and receipt link
     * always belong strictly to THIS payment.
     */
    fun readAll(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        balance: Regex = Regex(BALANCE),
        receiptLink: Regex = Regex(RECEIPT_LINK),
        outgoing: Regex = Regex(OUTGOING),
    ): List<Fields> {
        val matches = credited.findAll(text).toList()
        if (matches.isEmpty()) return emptyList()
        val outgoingStarts = outgoing.findAll(text).map { it.range.first }.toList()
        val greetingStarts = NEXT_GREETING.findAll(text).map { it.range.first }.toList()
        return matches.mapIndexed { index, match ->
            val g = match.groupValues
            val from = match.range.last + 1
            val nextCredit = matches.getOrNull(index + 1)?.range?.first ?: text.length
            val nextOutgoing = outgoingStarts.firstOrNull { it >= from } ?: text.length
            val nextGreeting = greetingStarts.firstOrNull { it >= from } ?: text.length
            val until = minOf(nextCredit, nextOutgoing, nextGreeting).coerceAtLeast(from)
            val own = text.substring(from, until)
            val slice = text.substring(match.range.first, until).trim()
            val link = receiptLink.find(own)?.groupValues?.getOrNull(1)?.takeIf { it.isNotEmpty() }
            Fields(
                amountMinor = MoneyText.toMinor(g.getOrNull(1), maxWholeEtb),
                payerName = cleanName(g.getOrNull(2)),
                txnId = g.getOrNull(9)?.takeIf { it.isNotEmpty() },
                bankTimeMs = bankTime(g),
                // Optional; a balance above the cap is simply not kept.
                balanceMinor = MoneyText.toMinor(balance.find(own)?.groupValues?.getOrNull(1), maxWholeEtb),
                receiptLink = link,
                receiptCode = link?.let { receiptCode(it) },
                slice = slice,
            )
        }
    }

    /** Null when the text has no Awash "credited" sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        balance: Regex = Regex(BALANCE),
        receiptLink: Regex = Regex(RECEIPT_LINK),
    ): Fields? = readAll(text, maxWholeEtb, credited, balance, receiptLink).firstOrNull()

    /** The masked account kept for an Awash payment: "****" + last 4 Txn ID digits, or null. */
    fun maskedTxn(txnId: String?): String? {
        val digits = txnId.orEmpty().filter { it in '0'..'9' }
        return if (digits.length >= 4) "****" + digits.takeLast(4) else null
    }

    /** "https://…:8225/-2KK4XAE17L-6KYL1M" → "2KK4XAE17L6KYL1M" (8–40 letters/digits), else null. */
    fun receiptCode(link: String): String? {
        val code = link.substringAfterLast('/').filter { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' }
        return code.takeIf { it.length in 8..40 }
    }

    /** The printed date/time (groups 3–8), or null when it is missing or impossible. */
    private fun bankTime(g: List<String>): Long? {
        val parts = (3..8).map { g.getOrNull(it)?.toIntOrNull() ?: return null }
        return BankEventTime.eastAfricaMs(parts[0], parts[1], parts[2], parts[3], parts[4], parts[5])
    }

    /** A real payer name has at least two letters; a name cut by a preview is no name. */
    private fun cleanName(raw: String?): String? {
        val cleaned = raw?.trim() ?: return null
        if (cleaned.endsWith(".") || cleaned.contains('…') || cleaned.contains("..")) return null
        return cleaned.takeIf { name -> name.count { it.isLetter() } >= 2 }
    }
}
