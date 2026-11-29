package com.example.paybirr

import java.util.regex.Pattern

/**
 * Task 9 (PREMIUM_SPEC §4.6.1): Extensible bank pattern registry + static ReDoS and
 * capture-group validator for signed Firebase Remote Config `parser_patterns` JSON.
 *
 * Security layers:
 * - On-device validation enforces strict JSON/size/depth caps, static ReDoS complexity rules
 *   (including rejecting `(?x)` comment mode, `\Q...\E`, backreferences, lookbehinds, nested
 *   quantifiers, and adjacent overlapping unbounded quantifiers), minimum capture-group counts,
 *   and bounded smoke probes executed via [RegexExecutionGuard] so a bad bundle can never freeze
 *   the Remote Config thread even on Android's native ICU regex engine.
 * - Semantic field extraction (ensuring amount/sender/reference groups are not swapped) is verified
 *   by the offline signer (`scripts/sign_parser_patterns.mjs`) against redacted sample SMS fixtures
 *   before a bundle can be signed.
 *
 * Future-bank extensibility:
 * - Known banks (`telebirr`, `cbe`, `boa`, `awash`) enforce strict minimum capture-group counts.
 * - Any NEW bank slug matching [BANK_SLUG_REGEX] (e.g. `dashen`, `hibret`, `coop`) is accepted
 *   and validated with the exact same length, ReDoS, compilation, and smoke-probe rules so older
 *   app versions stay forward-compatible when future banks are added.
 */
object SignedPatternValidator {

    const val SCHEMA_VERSION = 1
    const val MAX_PAYLOAD_BYTES = 65_536
    const val MAX_BANKS = 20
    const val MAX_PATTERNS_PER_BANK = 16
    const val MAX_PATTERN_LENGTH = 512
    const val MAX_ALTERNATIONS = 20
    const val MAX_GROUP_DEPTH = 6
    const val MAX_QUANTIFIER_BOUND = 100
    const val MAX_UNBOUNDED_QUANTIFIERS = 30

    private const val PROBE_MAX_OPS = 15_000
    private const val PROBE_MAX_MS = 40L

    val BANK_SLUG_REGEX = Regex("^[a-z][a-z0-9_]{1,23}$")
    val PATTERN_KEY_REGEX = Regex("^[a-z][a-z0-9_]{1,31}$")

    /**
     * Minimum required capturing groups for every known bank pattern key.
     * Keep in sync with `KNOWN_BANK_REQUIRED_GROUPS` in `scripts/sign_parser_patterns.mjs`
     * and the parsers in `TelebirrSms`, `CbeSms`, `BoaSms`, `AwashSms`.
     */
    val KNOWN_BANK_REQUIRED_GROUPS: Map<String, Map<String, Int>> = mapOf(
        "telebirr" to mapOf(
            "received" to 2,
            "received_alt" to 1,
            "txnid" to 1,
            "balance" to 1,
            "outgoing" to 0,
            "am_received" to 2,
            "am_txnid" to 1,
            "am_balance" to 1,
        ),
        "cbe" to mapOf(
            "received" to 3,
            "receipt" to 1,
            "balance" to 1,
        ),
        "boa" to mapOf(
            "credited" to 2,
            "receipt" to 1,
            "balance" to 1,
        ),
        "awash" to mapOf(
            "credited" to 9,
            "outgoing" to 0,
            "balance" to 1,
            "receipt_link" to 1,
        ),
    )

    private val REDOS_PROBES = listOf(
        "a".repeat(36) + "!",
        "1".repeat(36) + "!",
        " ".repeat(36) + "!",
        "ETB " + "1,2".repeat(16) + "!",
        "You have received ETB 100.00 from " + "Ab ".repeat(14) + "!",
    )

    data class SignedPatternBundle(
        val schemaVersion: Int,
        val patternVersion: Long,
        val minAppVersionCode: Long,
        /** bankId (normalized lowercase slug) -> (patternKey -> regex string) */
        val banks: Map<String, Map<String, String>>,
    )

    sealed class ValidationResult {
        data class Valid(val bundle: SignedPatternBundle) : ValidationResult()
        data class Invalid(val reason: String) : ValidationResult()
    }

    fun parseAndValidate(
        rawJson: String,
        appVersionCode: Long = 0L,
        minEmbeddedPatternVersion: Long = PatternPublicKey.MIN_EMBEDDED_PATTERN_VERSION,
    ): ValidationResult {
        val trimmed = rawJson.trim()
        if (trimmed.isEmpty()) return ValidationResult.Invalid("EMPTY_PAYLOAD")
        if (trimmed.toByteArray(Charsets.UTF_8).size > MAX_PAYLOAD_BYTES) {
            return ValidationResult.Invalid("PAYLOAD_TOO_LARGE")
        }

        val root = StrictJson.parseObject(trimmed, MAX_PAYLOAD_BYTES, StrictJson.DEFAULT_MAX_DEPTH)
            ?: return ValidationResult.Invalid("MALFORMED_JSON")

        val schemaVersion = (root["schemaVersion"] as? Long)?.toInt()
            ?: return ValidationResult.Invalid("BAD_SCHEMA_VERSION")
        if (schemaVersion != SCHEMA_VERSION) {
            return ValidationResult.Invalid("UNSUPPORTED_SCHEMA_VERSION")
        }

        val patternVersion = root["patternVersion"] as? Long
            ?: return ValidationResult.Invalid("BAD_PATTERN_VERSION")
        if (patternVersion < 1L) {
            return ValidationResult.Invalid("NON_POSITIVE_VERSION")
        }
        if (patternVersion < minEmbeddedPatternVersion) {
            return ValidationResult.Invalid("BELOW_MIN_EMBEDDED_VERSION")
        }

        val minAppVersionCode = when (val rawMin = root["minAppVersionCode"]) {
            null -> 1L
            is Long -> if (rawMin >= 1L) rawMin else return ValidationResult.Invalid("BAD_MIN_APP_VERSION")
            else -> return ValidationResult.Invalid("BAD_MIN_APP_VERSION")
        }
        if (appVersionCode < minAppVersionCode) {
            return ValidationResult.Invalid("APP_VERSION_TOO_OLD")
        }

        @Suppress("UNCHECKED_CAST")
        val banksObj = root["banks"] as? Map<String, Any?>
            ?: return ValidationResult.Invalid("MISSING_BANKS")
        if (banksObj.isEmpty() || banksObj.size > MAX_BANKS) {
            return ValidationResult.Invalid("BAD_BANKS_COUNT")
        }

        val validatedBanks = LinkedHashMap<String, Map<String, String>>(banksObj.size)
        for ((rawSlug, bankValue) in banksObj) {
            val slug = rawSlug.trim().lowercase()
            if (!BANK_SLUG_REGEX.matches(slug) || slug != rawSlug) {
                return ValidationResult.Invalid("BAD_BANK_SLUG")
            }
            @Suppress("UNCHECKED_CAST")
            val bankMap = bankValue as? Map<String, Any?>
                ?: return ValidationResult.Invalid("BAD_BANK_ENTRY")
            @Suppress("UNCHECKED_CAST")
            val patternsObj = bankMap["patterns"] as? Map<String, Any?>
                ?: return ValidationResult.Invalid("MISSING_BANK_PATTERNS")
            if (patternsObj.isEmpty() || patternsObj.size > MAX_PATTERNS_PER_BANK) {
                return ValidationResult.Invalid("BAD_PATTERN_COUNT")
            }

            val requiredGroupsForBank = KNOWN_BANK_REQUIRED_GROUPS[slug]
            val validatedPatterns = LinkedHashMap<String, String>(patternsObj.size)
            for ((rawKey, patternValue) in patternsObj) {
                val key = rawKey.trim().lowercase()
                if (!PATTERN_KEY_REGEX.matches(key) || key != rawKey) {
                    return ValidationResult.Invalid("BAD_PATTERN_KEY")
                }
                val patternStr = patternValue as? String
                    ?: return ValidationResult.Invalid("NON_STRING_PATTERN")
                val minGroups = requiredGroupsForBank?.get(key) ?: 0
                val err = validateSinglePattern(patternStr, minGroups)
                if (err != null) {
                    return ValidationResult.Invalid("PATTERN_REJECTED:$slug.$key:$err")
                }
                validatedPatterns[key] = patternStr
            }
            validatedBanks[slug] = validatedPatterns
        }

        return ValidationResult.Valid(
            SignedPatternBundle(
                schemaVersion = schemaVersion,
                patternVersion = patternVersion,
                minAppVersionCode = minAppVersionCode,
                banks = validatedBanks,
            )
        )
    }

    /** Returns null if [pattern] passes all static, compilation, group-count and probe checks. */
    fun validateSinglePattern(pattern: String, minGroups: Int = 0): String? {
        val staticErr = checkStaticComplexity(pattern)
        if (staticErr != null) return staticErr

        val compiled = try {
            Pattern.compile(pattern, Pattern.CASE_INSENSITIVE)
        } catch (e: Exception) {
            return "SYNTAX_ERROR"
        }

        val groupCount = compiled.matcher("").groupCount()
        if (groupCount < minGroups) {
            return "GROUP_COUNT_LOW"
        }

        // Run all adversarial smoke probes inside the bounded daemon-thread timeout guard
        // (protects Android's native ICU engine) + BoundedCharSequence (protects OpenJDK/JUnit).
        try {
            RegexExecutionGuard.runWithTimeout(timeoutMs = PROBE_MAX_MS * REDOS_PROBES.size) {
                for (probe in REDOS_PROBES) {
                    val bounded = BoundedCharSequence(probe, PROBE_MAX_OPS, PROBE_MAX_MS)
                    compiled.matcher(bounded).find()
                }
            }
        } catch (e: RegexExecutionLimitException) {
            return "REDOS_PROBE_TRIPPED"
        } catch (e: Exception) {
            return "PROBE_ERROR"
        }
        return null
    }

    /**
     * Structural ReDoS and complexity scan (mirrored identically in `scripts/sign_parser_patterns.mjs`):
     * - Length cap (1..512), no NUL
     * - Rejects backreferences (`\1`..`\9`, `\k<...>`), literal quotes (`\Q`, `\E`),
     *   lookbehinds (`(?<=`, `(?<!`), and inline COMMENTS mode (`(?x)`, `(?ix:...)`)
     * - Rejects nested repeating quantifiers (`(.+)+`, `(\d*)*`, `([a-z]+){2,}`, `(a+b?)+`)
     * - Rejects adjacent overlapping unbounded quantifiers (`\s*\s*`, `(.*)(.*)`, `.*\w+`)
     * - Caps quantifier bounds (`<= 100`), unbounded quantifiers (`<= 30`), group depth (`<= 6`),
     *   and alternations (`<= 20`)
     */
    internal fun checkStaticComplexity(pattern: String): String? {
        if (pattern.isEmpty() || pattern.length > MAX_PATTERN_LENGTH) return "LENGTH_CAP"
        if (pattern.indexOf(0.toChar()) >= 0) return "NUL_CHAR"

        var alternations = 0
        var unboundedCount = 0
        val groupHasRepeating = BooleanArray(MAX_GROUP_DEPTH + 2)
        val groupHasAlternation = BooleanArray(MAX_GROUP_DEPTH + 2)
        val groupHasOptional = BooleanArray(MAX_GROUP_DEPTH + 2)
        var depth = 0
        var lastClosedHadRepeating = false
        var lastClosedHadAlternation = false
        var lastClosedHadOptional = false
        var justClosedGroup = false
        var lastAtomKey: String? = null
        var lastUnboundedAtom: String? = null
        var overlappingRunCount = 0

        var i = 0
        while (i < pattern.length) {
            val c = pattern[i]

            if (c == '\\') {
                if (i + 1 >= pattern.length) return "DANGLING_ESCAPE"
                val next = pattern[i + 1]
                if (next in '1'..'9' || next == 'k') return "BACKREFERENCE"
                if (next == 'Q' || next == 'E') return "QUOTE_ESCAPE"

                var endIdx = i + 2
                val atomKey: String?
                if ((next == 'p' || next == 'P') && i + 2 < pattern.length && pattern[i + 2] == '{') {
                    val close = pattern.indexOf('}', i + 3)
                    if (close < 0) return "UNBALANCED"
                    endIdx = close + 1
                    atomKey = "PROP:${pattern.substring(i, endIdx)}"
                } else if (next == 's' || next == 'S' || next == 'w' || next == 'W' || next == 'd' || next == 'D') {
                    atomKey = "ESC:$next"
                } else if (next == 'b' || next == 'B' || next == 'A' || next == 'Z' || next == 'z' || next == 'G') {
                    atomKey = null
                } else {
                    atomKey = "LIT:\\$next"
                }

                if (atomKey != null && atomKey.startsWith("LIT:") && !isOptionalQuantifierAt(pattern, endIdx)) {
                    lastUnboundedAtom = null
                    overlappingRunCount = 0
                }
                lastAtomKey = atomKey
                justClosedGroup = false
                i = endIdx
                continue
            }

            if (c == '[') {
                val close = findCharClassEnd(pattern, i)
                if (close < 0) return "UNBALANCED"
                val body = pattern.substring(i + 1, close)
                val atomKey = if (isUniversalCharClass(body)) "DOT" else "CLASS:$body"
                if (!hasQuantifierAt(pattern, close + 1)) {
                    lastUnboundedAtom = null
                    overlappingRunCount = 0
                }
                lastAtomKey = atomKey
                justClosedGroup = false
                i = close + 1
                continue
            }

            if (c == '(') {
                depth++
                if (depth > MAX_GROUP_DEPTH) return "GROUP_DEPTH"
                groupHasRepeating[depth] = false
                groupHasAlternation[depth] = false
                groupHasOptional[depth] = false
                justClosedGroup = false
                lastAtomKey = null

                if (i + 1 < pattern.length && pattern[i + 1] == '?') {
                    val headerResult = parseGroupHeader(pattern, i)
                    if (headerResult.error != null) return headerResult.error
                    if (headerResult.closesImmediately) {
                        // Standalone inline flag group like (?i): pop depth immediately.
                        depth--
                    }
                    i = headerResult.nextIndex
                    continue
                }
                i++
                continue
            }

            if (c == ')') {
                if (depth <= 0) return "UNBALANCED_PAREN"
                lastClosedHadRepeating = groupHasRepeating[depth]
                lastClosedHadAlternation = groupHasAlternation[depth]
                lastClosedHadOptional = groupHasOptional[depth]
                if (depth > 1) {
                    if (lastClosedHadRepeating) groupHasRepeating[depth - 1] = true
                    if (lastClosedHadOptional) groupHasOptional[depth - 1] = true
                }
                depth--
                justClosedGroup = true
                lastAtomKey = "GROUP"
                i++
                continue
            }

            if (c == '|') {
                alternations++
                if (alternations > MAX_ALTERNATIONS) return "ALTERNATION_CAP"
                if (depth > 0) groupHasAlternation[depth] = true
                justClosedGroup = false
                lastAtomKey = null
                lastUnboundedAtom = null
                overlappingRunCount = 0
                i++
                continue
            }

            if (c == '*' || c == '+' || c == '?') {
                val repeating = c == '*' || c == '+'
                if (c == '?' && depth > 0) {
                    groupHasOptional[depth] = true
                }
                if (repeating) {
                    if (justClosedGroup &&
                        (lastClosedHadRepeating || lastClosedHadAlternation || lastClosedHadOptional)
                    ) {
                        return "NESTED_QUANTIFIER"
                    }
                    if (depth > 0) groupHasRepeating[depth] = true
                    unboundedCount++
                    if (unboundedCount > MAX_UNBOUNDED_QUANTIFIERS) {
                        return "UNBOUNDED_CAP"
                    }
                    val currKey = lastAtomKey ?: "GROUP"
                    if (lastUnboundedAtom != null && atomsCanOverlap(lastUnboundedAtom, currKey)) {
                        overlappingRunCount++
                        val maxRun = if (lastUnboundedAtom == "DOT" || currKey == "DOT") 2 else 3
                        if (overlappingRunCount >= maxRun) {
                            return "ADJACENT_OVERLAPPING_QUANTIFIERS"
                        }
                    } else {
                        overlappingRunCount = 1
                    }
                    lastUnboundedAtom = currKey
                }
                if (i + 1 < pattern.length && (pattern[i + 1] == '?' || pattern[i + 1] == '+')) {
                    i++
                }
                justClosedGroup = false
                lastAtomKey = null
                i++
                continue
            }

            if (c == '{') {
                val close = pattern.indexOf('}', i + 1)
                if (close > i + 1) {
                    val body = pattern.substring(i + 1, close)
                    val parsed = parseQuantifierBounds(body)
                    if (parsed != null) {
                        val (minVal, maxVal) = parsed
                        if (minVal > MAX_QUANTIFIER_BOUND || (maxVal != null && maxVal > MAX_QUANTIFIER_BOUND)) {
                            return "QUANTIFIER_BOUND"
                        }
                        if (maxVal != null && maxVal < minVal) {
                            return "QUANTIFIER_RANGE"
                        }
                        if (minVal == 0 && (maxVal == null || maxVal >= 1) && depth > 0) {
                            groupHasOptional[depth] = true
                        }
                        val repeating = maxVal == null || maxVal > 1
                        if (repeating) {
                            if (justClosedGroup &&
                                (lastClosedHadRepeating || lastClosedHadAlternation || lastClosedHadOptional)
                            ) {
                                return "NESTED_QUANTIFIER"
                            }
                            if (depth > 0) groupHasRepeating[depth] = true
                        }
                        if (maxVal == null) {
                            unboundedCount++
                            if (unboundedCount > MAX_UNBOUNDED_QUANTIFIERS) {
                                return "UNBOUNDED_CAP"
                            }
                            val currKey = lastAtomKey ?: "GROUP"
                            if (lastUnboundedAtom != null && atomsCanOverlap(lastUnboundedAtom, currKey)) {
                                overlappingRunCount++
                                val maxRun = if (lastUnboundedAtom == "DOT" || currKey == "DOT") 2 else 3
                                if (overlappingRunCount >= maxRun) {
                                    return "ADJACENT_OVERLAPPING_QUANTIFIERS"
                                }
                            } else {
                                overlappingRunCount = 1
                            }
                            lastUnboundedAtom = currKey
                        } else if (minVal > 0 && lastAtomKey != null && lastAtomKey.startsWith("LIT:")) {
                            lastUnboundedAtom = null
                            overlappingRunCount = 0
                        }
                        i = close + 1
                        if (i < pattern.length && (pattern[i] == '?' || pattern[i] == '+')) {
                            i++
                        }
                        justClosedGroup = false
                        lastAtomKey = null
                        continue
                    }
                }
            }

            if (c == '.') {
                if (!hasQuantifierAt(pattern, i + 1)) {
                    lastUnboundedAtom = null
                    overlappingRunCount = 0
                }
                lastAtomKey = "DOT"
                justClosedGroup = false
                i++
                continue
            }

            if (c == '^' || c == '$') {
                lastAtomKey = null
                justClosedGroup = false
                i++
                continue
            }

            // Ordinary literal character.
            if (!isOptionalQuantifierAt(pattern, i + 1)) {
                lastUnboundedAtom = null
                overlappingRunCount = 0
            }
            lastAtomKey = "LIT:$c"
            justClosedGroup = false
            i++
        }

        if (depth != 0) return "UNBALANCED"
        return null
    }

    private data class GroupHeaderResult(
        val nextIndex: Int,
        val closesImmediately: Boolean = false,
        val error: String? = null,
    )

    /** Parses `(?...)` starting at index [openIdx] of `(`. Rejects lookbehinds and `x` flag. */
    private fun parseGroupHeader(pattern: String, openIdx: Int): GroupHeaderResult {
        val len = pattern.length
        if (openIdx + 2 >= len) return GroupHeaderResult(openIdx + 2, error = "UNBALANCED")
        val c2 = pattern[openIdx + 2]
        // Non-capturing (?:), lookahead (?=), negative lookahead (?!), atomic (?>)
        if (c2 == ':' || c2 == '=' || c2 == '!' || c2 == '>') {
            return GroupHeaderResult(openIdx + 3)
        }
        // Lookbehind (?<=, (?<!) or named capturing group (?<name>...)
        if (c2 == '<') {
            if (openIdx + 3 >= len) return GroupHeaderResult(openIdx + 3, error = "UNBALANCED")
            val c3 = pattern[openIdx + 3]
            if (c3 == '=' || c3 == '!') {
                return GroupHeaderResult(openIdx + 4, error = "LOOKBEHIND")
            }
            val closeAngle = pattern.indexOf('>', openIdx + 3)
            if (closeAngle < 0) return GroupHeaderResult(openIdx + 3, error = "UNBALANCED")
            return GroupHeaderResult(closeAngle + 1)
        }
        // Inline flags: (?idmsuxU-idmsuxU) or (?idmsuxU-idmsuxU:...)
        var j = openIdx + 2
        while (j < len) {
            val ch = pattern[j]
            if (ch == 'x') {
                return GroupHeaderResult(j + 1, error = "COMMENTS_FLAG")
            }
            if (ch == ')') {
                return GroupHeaderResult(j + 1, closesImmediately = true)
            }
            if (ch == ':') {
                return GroupHeaderResult(j + 1)
            }
            if (ch == 'i' || ch == 'd' || ch == 'm' || ch == 's' || ch == 'u' || ch == 'U' || ch == '-') {
                j++
                continue
            }
            return GroupHeaderResult(j + 1, error = "UNSUPPORTED_GROUP_FLAG")
        }
        return GroupHeaderResult(len, error = "UNBALANCED")
    }

    private fun findCharClassEnd(pattern: String, openIdx: Int): Int {
        var j = openIdx + 1
        if (j < pattern.length && pattern[j] == '^') j++
        val contentStart = j
        while (j < pattern.length) {
            val ch = pattern[j]
            if (ch == '\\') {
                j += 2
                continue
            }
            if (ch == ']' && j > contentStart) {
                return j
            }
            j++
        }
        return -1
    }

    private fun isUniversalCharClass(body: String): Boolean =
        body == "\\s\\S" || body == "\\S\\s" ||
            body == "\\d\\D" || body == "\\D\\d" ||
            body == "\\w\\W" || body == "\\W\\w"

    private fun hasQuantifierAt(pattern: String, idx: Int): Boolean {
        if (idx >= pattern.length) return false
        val ch = pattern[idx]
        return ch == '*' || ch == '+' || ch == '?' || ch == '{'
    }

    private fun isOptionalQuantifierAt(pattern: String, idx: Int): Boolean {
        if (idx >= pattern.length) return false
        val ch = pattern[idx]
        if (ch == '*' || ch == '?') return true
        if (ch == '{') {
            val close = pattern.indexOf('}', idx + 1)
            if (close > idx + 1) {
                val parsed = parseQuantifierBounds(pattern.substring(idx + 1, close))
                if (parsed != null && parsed.first == 0) return true
            }
        }
        return false
    }

    private fun atomsCanOverlap(prev: String, curr: String?): Boolean {
        if (curr == null) return false
        if (prev == "DOT" || curr == "DOT") return true
        if (prev == curr && prev != "GROUP") return true
        if ((prev == "ESC:w" && curr == "ESC:d") || (prev == "ESC:d" && curr == "ESC:w")) return true
        if ((prev == "ESC:S" && (curr == "ESC:w" || curr == "ESC:d")) ||
            (curr == "ESC:S" && (prev == "ESC:w" || prev == "ESC:d"))
        ) {
            return true
        }
        return false
    }

    /** Parses `m`, `m,`, or `m,n` inside `{...}`; returns null if not a quantifier. */
    private fun parseQuantifierBounds(body: String): Pair<Int, Int?>? {
        val comma = body.indexOf(',')
        return if (comma < 0) {
            val m = body.toIntOrNull() ?: return null
            if (m < 0) null else Pair(m, m)
        } else {
            val left = body.substring(0, comma)
            val right = body.substring(comma + 1)
            val m = left.toIntOrNull() ?: return null
            if (m < 0) return null
            if (right.isEmpty()) {
                Pair(m, null)
            } else {
                val n = right.toIntOrNull() ?: return null
                if (n < 0) null else Pair(m, n)
            }
        }
    }
}
