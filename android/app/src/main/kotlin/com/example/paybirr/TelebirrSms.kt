package com.example.paybirr

/**
 * O132: pure JVM parser for one or more Telebirr credit SMS (English and Amharic) carried in a
 * single notification text. No Android or Remote Config dependency so it is unit-testable;
 * [NativePaymentParser] passes its Remote Config regexes in.
 *
 * Each incoming sentence is sliced strictly from its own match start (so Amharic inline date/time
 * "በ dd/MM/yyyy HH:mm:ss ተቀብለዋል" and English "from Name(2519****1234)" stay inside the slice)
 * up to the earliest next incoming match, outgoing match, or new SMS greeting ("Dear " / "ውድ ").
 * That guarantees:
 * - Multiple Telebirr SMS in one BigText are all extracted (Rule 6).
 * - Outgoing + incoming mixed in one text never drops the incoming payment.
 * - One payment never steals another payment's sender name, masked account, reference, balance
 *   or bank timestamp (Rule 5 / Rule 7).
 */
object TelebirrSms {
    const val RECEIVED =
        """(?i)you\s+have\s+received\s+ETB\s+([\d,]+\.?\d*)\s+from\s+([^()\n]+?)(?=\s*\(|\s+on\s+\d|[.\n]|$)"""
    const val RECEIVED_ALT = """(?i)received\s+ETB\s+([\d,]+\.?\d*)"""
    const val TXN_ID = """(?i)transaction\s+number\s+is\s+([A-Z0-9]{6,20})"""
    const val BALANCE = """(?i)balance\s+is\s+ETB\s+([\d,]+\.?\d*)"""
    const val OUTGOING = """(?i)(you\s+have\s+transferred|transferred\s+ETB|you\s+transferred)"""

    // Amharic puts sender before amount: group 1 = sender, group 2 = amount.
    // "ተቀብለዋል" is mandatory in the same sentence (`[^፡\n]*` cannot cross "፡").
    const val AM_RECEIVED =
        """ከ\s*([^()\n፡]+?)\s*(?:\([^)\n]*\))?\s*([\d,]+(?:\.\d+)?)\s*ብር[^፡\n]*ተቀብለዋል"""
    const val AM_TXN_ID =
        """(?:የሂሳብ\s+)?እንቅስቃሴ\s+ቁጥር\S*\s+([A-Z0-9]{6,20})"""
    const val AM_BALANCE =
        """ቀሪ\s+ሂሳብ\s+([\d,]+(?:\.\d+)?)\s*ብር"""

    private val GENERIC_FROM =
        Regex("""(?i)from\s+([A-Za-z\u00C0-\u024F\u1200-\u137F\s*'\u2019-]+?)(?:\s*\(|\.|\n|$)""")

    // Verified in both English ("Dear <owner>") and Amharic ("ውድ <owner>") real Telebirr samples.
    // Stops a slice whose own reference is missing before a following SMS (including an unsampled
    // Amharic outgoing message) without inventing any unverified outgoing phrase (Rule 2).
    private val NEXT_GREETING = Regex("""(?im)(?:^|\n)\s*(?:Dear\s+|ውድ\s+)""")

    private enum class AnchorKind { EN_PRIMARY, AM, EN_ALT }

    private class Anchor(val kind: AnchorKind, val match: MatchResult)

    class Fields(
        val amountMinor: Long?,
        val senderName: String?,
        val senderAccount: String?,
        val transactionId: String?,
        val balanceMinor: Long?,
        val bankTimeMs: Long?,
        /** This payment's own substring slice (in memory only, never persisted or logged). */
        val slice: String,
    )

    fun isOutgoing(text: String, outgoing: Regex = Regex(OUTGOING, RegexOption.IGNORE_CASE)): Boolean =
        outgoing.containsMatchIn(text)

    /** Returns every incoming Telebirr credit found in [text], in order of appearance. */
    fun readAll(
        text: String,
        maxWholeEtb: Long,
        received: Regex = Regex(RECEIVED, RegexOption.IGNORE_CASE),
        receivedAlt: Regex = Regex(RECEIVED_ALT, RegexOption.IGNORE_CASE),
        amReceived: Regex = Regex(AM_RECEIVED, RegexOption.IGNORE_CASE),
        txnId: Regex = Regex(TXN_ID, RegexOption.IGNORE_CASE),
        amTxnId: Regex = Regex(AM_TXN_ID, RegexOption.IGNORE_CASE),
        balance: Regex = Regex(BALANCE, RegexOption.IGNORE_CASE),
        amBalance: Regex = Regex(AM_BALANCE, RegexOption.IGNORE_CASE),
        outgoing: Regex = Regex(OUTGOING, RegexOption.IGNORE_CASE),
    ): List<Fields> {
        val primary = received.findAll(text).map { Anchor(AnchorKind.EN_PRIMARY, it) }.toList()
        val amharic = amReceived.findAll(text).map { Anchor(AnchorKind.AM, it) }.toList()
        val strong = primary + amharic
        val alt = receivedAlt.findAll(text)
            .filter { m -> strong.none { rangesOverlap(it.match.range, m.range) } }
            .map { Anchor(AnchorKind.EN_ALT, it) }
            .toList()

        val anchors = (strong + alt).sortedBy { it.match.range.first }
        if (anchors.isEmpty()) return emptyList()

        val outgoingStarts = outgoing.findAll(text).map { it.range.first }.toList()
        val greetingStarts = NEXT_GREETING.findAll(text).map { it.range.first }.toList()

        val out = ArrayList<Fields>(anchors.size)
        for ((index, anchor) in anchors.withIndex()) {
            val start = anchor.match.range.first
            val afterAnchor = anchor.match.range.last + 1
            val nextIncoming = anchors.getOrNull(index + 1)?.match?.range?.first ?: text.length
            val nextOutgoing = outgoingStarts.firstOrNull { it >= afterAnchor } ?: text.length
            val nextGreeting = greetingStarts.firstOrNull { it >= afterAnchor } ?: text.length
            val end = minOf(nextIncoming, nextOutgoing, nextGreeting).coerceAtLeast(afterAnchor)
            val slice = text.substring(start, end).trim()

            val amountGroupIndex = if (anchor.kind == AnchorKind.AM) 2 else 1
            val amountGroup = if (amountGroupIndex < anchor.match.groups.size) {
                anchor.match.groups[amountGroupIndex]
            } else {
                null
            }
            val amountMinor = if (amountGroup != null && !MoneyText.isCutAfter(text, amountGroup.range.last + 1)) {
                MoneyText.toMinor(amountGroup.value, maxWholeEtb)
            } else {
                null
            }

            val senderName = when (anchor.kind) {
                AnchorKind.EN_PRIMARY -> cleanSenderCandidate(anchor.match.groupValues.getOrNull(2))
                AnchorKind.AM -> {
                    val raw = anchor.match.groupValues.getOrNull(1)?.trimEnd()
                    // Without a masked account, the permissive Amharic pattern can absorb an
                    // amount's sign into the name. Reject, never erase it.
                    if (raw == null || raw.endsWith('-') || raw.endsWith('+')) null
                    else cleanSenderCandidate(raw)
                }
                AnchorKind.EN_ALT -> GENERIC_FROM.findAll(slice)
                    .mapNotNull { cleanSenderCandidate(it.groupValues.getOrNull(1)) }
                    .maxByOrNull { it.length }
            }

            val senderAccount = senderName?.let { extractAccount(slice, it) }

            val ref = txnId.find(slice)?.groupValues?.getOrNull(1)?.takeIf { it.isNotBlank() }
                ?: if (anchor.kind == AnchorKind.AM) {
                    amTxnId.find(slice)?.groupValues?.getOrNull(1)?.takeIf { it.isNotBlank() }
                } else {
                    null
                }

            val bal = balance.find(slice)?.groupValues?.getOrNull(1)
                ?.let { MoneyText.toMinor(it, maxWholeEtb) }
                ?: if (anchor.kind == AnchorKind.AM) {
                    amBalance.find(slice)?.groupValues?.getOrNull(1)
                        ?.let { MoneyText.toMinor(it, maxWholeEtb) }
                } else {
                    null
                }

            out.add(
                Fields(
                    amountMinor = amountMinor,
                    senderName = senderName,
                    senderAccount = senderAccount,
                    transactionId = ref,
                    balanceMinor = bal,
                    bankTimeMs = BankEventTime.telebirrMs(slice),
                    slice = slice,
                )
            )
        }
        return out
    }

    /** Convenience for single-SMS callers: first incoming match or null. */
    fun read(
        text: String,
        maxWholeEtb: Long,
        received: Regex = Regex(RECEIVED, RegexOption.IGNORE_CASE),
        receivedAlt: Regex = Regex(RECEIVED_ALT, RegexOption.IGNORE_CASE),
        amReceived: Regex = Regex(AM_RECEIVED, RegexOption.IGNORE_CASE),
        txnId: Regex = Regex(TXN_ID, RegexOption.IGNORE_CASE),
        amTxnId: Regex = Regex(AM_TXN_ID, RegexOption.IGNORE_CASE),
        balance: Regex = Regex(BALANCE, RegexOption.IGNORE_CASE),
        amBalance: Regex = Regex(AM_BALANCE, RegexOption.IGNORE_CASE),
        outgoing: Regex = Regex(OUTGOING, RegexOption.IGNORE_CASE),
    ): Fields? = readAll(
        text, maxWholeEtb, received, receivedAlt, amReceived, txnId, amTxnId, balance, amBalance, outgoing
    ).firstOrNull()

    private fun rangesOverlap(a: IntRange, b: IntRange): Boolean =
        a.first <= b.last && b.first <= a.last

    /**
     * Rejects truncation leftovers and lazy-regex mismatches. A real sender name has
     * at least two letters; "A", "A\u2026" and "A." do not qualify.
     */
    internal fun cleanSenderCandidate(raw: String?): String? {
        val cleaned = raw?.trim()?.trimEnd('\u2026', '.', ',', '-', '\u00B7')?.trim() ?: return null
        if (cleaned.length < 2) return null
        if (cleaned.count { it.isLetter() } < 2) return null
        return cleaned
    }

    /**
     * Extracts the already-masked account/phone right after [senderName] inside [slice].
     * Example: "from Ayilala Dejen(2519****8943)" → "2519****8943". Optional; returns null
     * if absent or malformed.
     */
    internal fun extractAccount(slice: String, senderName: String): String? {
        val escapedName = Regex.escape(senderName.trim())
        val accountPattern = Regex("""$escapedName\s*\(([\d*\s-]+)\)""")
        val match = accountPattern.find(slice) ?: return null
        val raw = match.groupValues.getOrNull(1)?.trim() ?: return null
        if (!raw.contains('*')) return null
        if (!raw.any { it.isDigit() }) return null
        val cleaned = raw.replace(" ", "").replace("-", "")
        if (cleaned.length < 8 || cleaned.length > 20) return null
        return cleaned
    }
}
