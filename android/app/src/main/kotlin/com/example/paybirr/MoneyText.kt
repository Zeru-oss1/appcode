package com.example.paybirr

/**
 * O121 (owner 2026-11-10): the ONE bank-text → minor-units conversion for every bank
 * (Telebirr English/Amharic, CBE, and banks added later). Exact — never a Double, so no
 * cent is lost ("4.35" → 435, not 434). Pure JVM.
 */
object MoneyText {
    private val MONEY = Regex("""(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?""")

    /** "3,000.12" → 300012 · "1250." → 125000 · invalid, zero or above [maxWholeEtb] → null. */
    fun toMinor(raw: String?, maxWholeEtb: Long): Long? {
        var cleaned = raw?.trim() ?: return null
        // Sentence punctuation right after the number ("ETB 1250." / "ETB 1250,") is not part
        // of the amount (the old English path accepted both). A cut "..." never reaches here as
        // a valid amount: two dots stay and fail the strict pattern.
        if (cleaned.endsWith(',')) cleaned = cleaned.dropLast(1)
        else if (cleaned.endsWith('.') && !cleaned.endsWith("..")) cleaned = cleaned.dropLast(1)
        if (!MONEY.matches(cleaned)) return null
        val parts = cleaned.replace(",", "").split('.')
        val whole = parts[0].toLongOrNull() ?: return null
        // Bound before multiplication: oversized input cannot overflow.
        if (whole > maxWholeEtb) return null
        val fraction = parts.getOrNull(1)?.padEnd(2, '0')?.toLongOrNull() ?: 0L
        val minor = whole * 100L + fraction
        return minor.takeIf { it > 0L && it <= maxWholeEtb * 100L }
    }

    /**
     * O122: the amount that ends at [end] in [text] was cut by a short notification preview.
     * "…"/"..." right after it, or its own last "." is the first dot of "..." ("ETB 1250..."
     * must not become 1250 when the real amount may be 1250.50).
     */
    fun isCutAfter(text: String, end: Int): Boolean {
        if (end < 0 || end > text.length) return false
        val after = text.substring(end)
        if (after.startsWith("…") || after.startsWith("...")) return true
        return end > 0 && text[end - 1] == '.' && after.startsWith("..")
    }
}
