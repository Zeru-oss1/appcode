package com.example.paybirr

/**
 * O132: pure JVM helpers for separating SMS notification fields without letting a joined
 * BIG_TEXT swallow individual MessagingStyle / InboxStyle entries, deduplicating mirror
 * copies safely (surfacing conflicts rather than picking silently), and computing a
 * fail-closed SMS count for O120/D4.
 */
internal object NotificationSegments {
    enum class Source { MESSAGING, INBOX, MIRROR }

    data class Segment(
        val text: String,
        val messageTimeMs: Long?,
        val source: Source = Source.MIRROR,
    )

    private val WHITESPACE = Regex("\\s+")

    /**
     * Selects segments to parse:
     * 1. Structured segments ([Source.MESSAGING], [Source.INBOX]) are NEVER dropped because a
     *    longer mirror ([Source.MIRROR], e.g. joined BIG_TEXT) contains them — preserving per-
     *    message separation and MessagingStyle timestamps.
     * 2. Exact duplicate texts keep the first entry (MessagingStyle wins over Inbox/Mirror).
     * 3. A mirror that is a shortened copy (preview) of any kept segment, OR an exact
     *    whitespace-normalized join of already-kept structured segments (in forward or reverse
     *    order), is dropped as redundant. Any mirror with additional text is kept AFTER
     *    structured segments so no SMS present only in BIG_TEXT can be lost.
     */
    fun select(raw: List<Segment>): List<Segment> {
        val cleaned = raw
            .map { it.copy(text = it.text.trim()) }
            .filter { it.text.isNotBlank() }
        if (cleaned.isEmpty()) return emptyList()

        val structured = ArrayList<Segment>()
        val structuredForms = ArrayList<String>()
        val seenExact = HashSet<String>()

        for (seg in cleaned) {
            if (seg.source == Source.MIRROR) continue
            if (!seenExact.add(seg.text)) continue
            val form = compareForm(seg.text)
            if (form.isBlank()) continue
            structured.add(seg)
            structuredForms.add(form)
        }

        val joinedForward = if (structuredForms.isNotEmpty()) structuredForms.joinToString(" ") else null
        val joinedReverse = if (structuredForms.size > 1) structuredForms.asReversed().joinToString(" ") else null

        val mirrors = cleaned
            .filter { it.source == Source.MIRROR }
            .distinctBy { it.text }
            .sortedByDescending { it.text.length }

        val keptMirrors = ArrayList<Segment>()
        val keptMirrorForms = ArrayList<String>()
        for (candidate in mirrors) {
            if (seenExact.contains(candidate.text)) continue
            val needle = compareForm(candidate.text)
            if (needle.isBlank()) continue
            if (needle == joinedForward || needle == joinedReverse) continue
            if (structuredForms.any { it.contains(needle) }) continue
            if (keptMirrorForms.any { it.contains(needle) }) continue
            keptMirrors.add(candidate)
            keptMirrorForms.add(needle)
        }

        return structured + keptMirrors
    }

    /**
     * Comparison form for preview detection: removes trailing ellipsis and collapses
     * whitespace, because collapsed previews replace newlines with spaces.
     */
    fun compareForm(text: String): String {
        var t = text.trim()
        if (t.endsWith("…")) t = t.dropLast(1)
        if (t.endsWith("...")) t = t.dropLast(3)
        return t.replace(WHITESPACE, " ").trim()
    }

    /**
     * One parsed payment entry ready to be deduplicated across segments of the SAME
     * notification. Pure projection so this logic is JUnit-testable without Android.
     */
    data class ParsedEntry<T>(
        val payload: T,
        val providerId: String,
        val reference: String?,
        val amountMinor: Long?,
        val senderName: String?,
        val messageTimeMs: Long?,
        val mirrorConflict: Boolean = false,
    )

    /**
     * Deduplicates PARSED entries within ONE notification by (providerId, reference).
     * - Entries without a non-blank reference are kept untouched (never merged).
     * - When the same (providerId, reference) appears from two sources (e.g. MessagingStyle
     *   and a mirror BIG_TEXT):
     *   - If amountMinor and normalized senderName agree → keep ONE entry, preferring the
     *     one with a MessagingStyle timestamp ([messageTimeMs] != null).
     *   - If amountMinor or normalized senderName DISAGREE → do NOT silently pick one:
     *     mark [ParsedEntry.mirrorConflict] = true so the caller stores it as `suspect`
     *     (owner review) and emits a sanitized diagnostic code.
     */
    fun <T> deduplicateParsed(entries: List<ParsedEntry<T>>): List<ParsedEntry<T>> {
        val out = ArrayList<ParsedEntry<T>>(entries.size)
        val indexByKey = HashMap<String, Int>()
        for (entry in entries) {
            val ref = entry.reference?.trim()?.takeIf { it.isNotEmpty() }
            if (ref == null) {
                out.add(entry)
                continue
            }
            val key = "${entry.providerId.lowercase()}|$ref"
            val existingIdx = indexByKey[key]
            if (existingIdx == null) {
                indexByKey[key] = out.size
                out.add(entry)
                continue
            }
            val existing = out[existingIdx]
            val sameAmount = existing.amountMinor == entry.amountMinor
            val sameSender = normalizeName(existing.senderName) == normalizeName(entry.senderName)
            val conflict = existing.mirrorConflict || entry.mirrorConflict || !sameAmount || !sameSender
            val chosen = if (existing.messageTimeMs == null && entry.messageTimeMs != null) {
                entry.copy(mirrorConflict = conflict)
            } else {
                existing.copy(mirrorConflict = conflict)
            }
            out[existingIdx] = chosen
        }
        return out
    }

    private fun normalizeName(name: String?): String =
        name?.trim()?.replace(WHITESPACE, " ")?.lowercase() ?: ""

    /**
     * Fail-closed SMS count for O120/D4 (`notification.when` is trusted ONLY when count == 1).
     *
     * Never undercounts:
     * - Counts structured notification entries ([messagingStyleCount], [inboxStyleCount]).
     * - Across all incoming candidates parsed from every segment: counts DISTINCT non-blank
     *   (provider, reference) keys PLUS every incoming candidate that has NO reference (fail
     *   closed — an unreferenced incoming sentence never merges into another payment).
     * - Also respects [maxSegmentIncomingCount] (e.g. a single segment containing 2 incoming
     *   sentences).
     */
    fun computeSmsCount(
        messagingStyleCount: Int,
        inboxStyleCount: Int,
        incomingCandidateKeys: List<String?>,
        maxSegmentIncomingCount: Int,
    ): Int {
        val uniqueRefs = HashSet<String>()
        var unreferenced = 0
        for (key in incomingCandidateKeys) {
            if (key.isNullOrBlank()) unreferenced++ else uniqueRefs.add(key)
        }
        val byIncoming = uniqueRefs.size + unreferenced
        return maxOf(1, messagingStyleCount, inboxStyleCount, byIncoming, maxSegmentIncomingCount)
    }
}
