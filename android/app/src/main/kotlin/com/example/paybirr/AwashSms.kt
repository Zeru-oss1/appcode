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
 * (BankEventTime, "awash" in BANKS_WITH_TIME); the reference is the Txn ID (dedup key and
 * offer id, the same number the payer's "You have sent" SMS shows as "Transaction ID").
 * Awash prints no payer account/phone: the Txn ID is NEVER stored as an account; the
 * employee's check code is the last 4 digits of the Txn ID (PaymentMatcher.verificationCode).
 * The payer's own "You have sent" SMS is never income.
 */
object AwashSms {
    // Group 1 = amount, 2 = payer name, 3–8 = year, month, day, hour, minute, second
    // (24-hour, East Africa Time like Telebirr), 9 = Txn ID. The whole sentence is required
    // in this order, so the greeting, the balance, a debit and the payer's "You have sent"
    // SMS never match. The Txn ID counts only when COMPLETE: its digits must be followed by
    // " ." and then a space or the end — a preview cut inside the number never matches (a
    // shorter, different reference would defeat dedup → the same payment counted twice).
    const val CREDITED =
        """(?i)ETB\s*([\d,]+(?:\.\d{1,2})?)\s+has\s+been\s+credited\s+to\s+your\s+account\s+from\s+([^\n]+?)\s+on\s*:\s*(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+with\s+Txn\s+ID\s*:\s*(\d{10,20})(?=\s*\.(?:\s|$))"""

    // The payer's own SMS ("You have sent ETB … To (…) … by Transaction ID: …").
    const val OUTGOING = """(?i)you\s+have\s+sent\s+ETB"""

    const val BALANCE =
        """(?i)available\s+balance\s+is\s+now\s+ETB\s*([\d,]+(?:\.\d{1,2})?)"""

    // The bank's own receipt link from the receiver SMS ("Receipt  Link: https://…"),
    // complete only when followed by the sentence's "." and a space / the end (a cut link is
    // never kept). Host and port are fixed to the real samples.
    const val RECEIPT_LINK =
        """(?i)Receipt\s+Link\s*:\s*(https://awashpay\.awashbank\.com:8225/[A-Za-z0-9-]{6,60})(?=\.(?:\s|$))"""

    class Fields(
        val amountMinor: Long?,
        val payerName: String?,
        val txnId: String?,
        /** Bank date/time in ms (UTC), or null when the printed date/time is impossible. */
        val bankTimeMs: Long?,
        val balanceMinor: Long?,
        val receiptLink: String?,
    )

    /** True for the payer's own "You have sent" SMS (never income). */
    fun isOutgoing(text: String, outgoing: Regex = Regex(OUTGOING)): Boolean = outgoing.containsMatchIn(text)

    /** Null when the text has no Awash "credited" sentence (never income). */
    fun read(
        text: String,
        maxWholeEtb: Long,
        credited: Regex = Regex(CREDITED),
        balance: Regex = Regex(BALANCE),
        receiptLink: Regex = Regex(RECEIPT_LINK),
    ): Fields? {
        val match = credited.find(text) ?: return null
        val g = match.groupValues
        // One text can join several SMS: balance and receipt link are looked for only between
        // this credit sentence and the next one, so they always belong to THIS payment.
        val from = match.range.last + 1
        val until = credited.find(text, from)?.range?.first ?: text.length
        val own = text.substring(from, until)
        return Fields(
            amountMinor = MoneyText.toMinor(g.getOrNull(1), maxWholeEtb),
            payerName = cleanName(g.getOrNull(2)),
            txnId = g.getOrNull(9)?.takeIf { it.isNotEmpty() },
            bankTimeMs = BankEventTime.eastAfricaMs(
                year = g[3].toInt(), month = g[4].toInt(), day = g[5].toInt(),
                hour = g[6].toInt(), minute = g[7].toInt(), second = g[8].toInt(),
            ),
            // Optional; a balance above the cap is simply not kept.
            balanceMinor = MoneyText.toMinor(balance.find(own)?.groupValues?.getOrNull(1), maxWholeEtb),
            receiptLink = receiptLink.find(own)?.groupValues?.getOrNull(1)?.takeIf { it.isNotEmpty() },
        )
    }

    /** A real payer name has at least two letters; a name cut by a preview is no name. */
    private fun cleanName(raw: String?): String? {
        val cleaned = raw?.trim() ?: return null
        if (cleaned.endsWith(".") || cleaned.contains('…')) return null
        return cleaned.takeIf { name -> name.count { it.isLetter() } >= 2 }
    }
}
