package com.example.paybirr

/**
 * Task 9: Pure-JVM strict RFC-8259 JSON parser and RFC-4648 Base64 codec.
 *
 * Why pure Kotlin instead of `org.json` / `android.util.Base64`:
 * 1. Android plain-JVM unit tests (`./gradlew :app:testDebugUnitTest`) stub `org.json` and
 *    `android.util.Base64`, while `java.util.Base64` requires API 26+.
 * 2. Strict duplicate-key rejection + size/depth caps prevent JSON parser-differential attacks
 *    between the offline Node signer and the Android verifier (Rule 12).
 */
object StrictJson {

    const val DEFAULT_MAX_BYTES = 65_536
    const val DEFAULT_MAX_DEPTH = 8

    /** Parses a JSON object strictly; returns null on syntax error, duplicate key, or cap breach. */
    fun parseObject(
        raw: String,
        maxBytes: Int = DEFAULT_MAX_BYTES,
        maxDepth: Int = DEFAULT_MAX_DEPTH,
    ): Map<String, Any?>? {
        if (raw.isBlank()) return null
        if (raw.toByteArray(Charsets.UTF_8).size > maxBytes) return null
        return try {
            val parser = Parser(raw, maxDepth)
            parser.skipWs()
            val obj = parser.readObject(0) ?: return null
            parser.skipWs()
            if (!parser.eof()) null else obj
        } catch (e: Exception) {
            // Pure-JVM strict parser: callers handle null and log rejection codes on Android.
            null
        }
    }

    private class Parser(private val s: String, private val maxDepth: Int) {
        private var pos = 0

        fun eof(): Boolean = pos >= s.length

        fun skipWs() {
            while (pos < s.length) {
                when (s[pos]) {
                    ' ', '\t', '\r', '\n' -> pos++
                    else -> return
                }
            }
        }

        private fun readValue(depth: Int): Any? {
            if (depth > maxDepth) throw IllegalArgumentException("depth")
            skipWs()
            if (eof()) throw IllegalArgumentException("eof")
            return when (s[pos]) {
                '{' -> readObject(depth)
                '[' -> readArray(depth)
                '"' -> readString()
                't' -> readLiteral("true", true)
                'f' -> readLiteral("false", false)
                'n' -> readLiteral("null", null)
                '-', in '0'..'9' -> readNumber()
                else -> throw IllegalArgumentException("token")
            }
        }

        fun readObject(depth: Int): Map<String, Any?>? {
            if (depth > maxDepth) return null
            if (eof() || s[pos] != '{') return null
            pos++
            val map = LinkedHashMap<String, Any?>()
            skipWs()
            if (!eof() && s[pos] == '}') {
                pos++
                return map
            }
            while (true) {
                skipWs()
                if (eof() || s[pos] != '"') throw IllegalArgumentException("key")
                val key = readString()
                // Duplicate keys are rejected (prevents Node vs Android parser differentials).
                if (map.containsKey(key)) throw IllegalArgumentException("duplicate_key")
                skipWs()
                if (eof() || s[pos] != ':') throw IllegalArgumentException("colon")
                pos++
                val value = readValue(depth + 1)
                map[key] = value
                skipWs()
                if (eof()) throw IllegalArgumentException("eof")
                when (s[pos]) {
                    ',' -> pos++
                    '}' -> {
                        pos++
                        return map
                    }
                    else -> throw IllegalArgumentException("sep")
                }
            }
        }

        private fun readArray(depth: Int): List<Any?> {
            if (depth > maxDepth) throw IllegalArgumentException("depth")
            pos++ // '['
            val list = ArrayList<Any?>()
            skipWs()
            if (!eof() && s[pos] == ']') {
                pos++
                return list
            }
            while (true) {
                list.add(readValue(depth + 1))
                skipWs()
                if (eof()) throw IllegalArgumentException("eof")
                when (s[pos]) {
                    ',' -> pos++
                    ']' -> {
                        pos++
                        return list
                    }
                    else -> throw IllegalArgumentException("sep")
                }
            }
        }

        private fun readString(): String {
            if (eof() || s[pos] != '"') throw IllegalArgumentException("quote")
            pos++
            val sb = StringBuilder()
            while (pos < s.length) {
                val c = s[pos++]
                when {
                    c == '"' -> return sb.toString()
                    c == '\\' -> {
                        if (eof()) throw IllegalArgumentException("escape")
                        when (val esc = s[pos++]) {
                            '"' -> sb.append('"')
                            '\\' -> sb.append('\\')
                            '/' -> sb.append('/')
                            'b' -> sb.append('\b')
                            'f' -> sb.append('\u000C')
                            'n' -> sb.append('\n')
                            'r' -> sb.append('\r')
                            't' -> sb.append('\t')
                            'u' -> {
                                if (pos + 4 > s.length) throw IllegalArgumentException("unicode")
                                val hex = s.substring(pos, pos + 4)
                                val code = hex.toIntOrNull(16) ?: throw IllegalArgumentException("hex")
                                sb.append(code.toChar())
                                pos += 4
                            }
                            else -> throw IllegalArgumentException("esc:$esc")
                        }
                    }
                    c.code < 0x20 -> throw IllegalArgumentException("ctrl")
                    else -> sb.append(c)
                }
            }
            throw IllegalArgumentException("unterminated")
        }

        private fun readLiteral(expected: String, value: Any?): Any? {
            if (!s.startsWith(expected, pos)) throw IllegalArgumentException("lit")
            pos += expected.length
            return value
        }

        private fun readNumber(): Number {
            val start = pos
            if (s[pos] == '-') pos++
            if (eof()) throw IllegalArgumentException("num")
            if (s[pos] == '0') {
                pos++
            } else if (s[pos] in '1'..'9') {
                while (pos < s.length && s[pos] in '0'..'9') pos++
            } else {
                throw IllegalArgumentException("num")
            }
            var isFloat = false
            if (pos < s.length && s[pos] == '.') {
                isFloat = true
                pos++
                if (eof() || s[pos] !in '0'..'9') throw IllegalArgumentException("frac")
                while (pos < s.length && s[pos] in '0'..'9') pos++
            }
            if (pos < s.length && (s[pos] == 'e' || s[pos] == 'E')) {
                isFloat = true
                pos++
                if (pos < s.length && (s[pos] == '+' || s[pos] == '-')) pos++
                if (eof() || s[pos] !in '0'..'9') throw IllegalArgumentException("exp")
                while (pos < s.length && s[pos] in '0'..'9') pos++
            }
            val token = s.substring(start, pos)
            return if (isFloat) {
                token.toDoubleOrNull() ?: throw IllegalArgumentException("double")
            } else {
                token.toLongOrNull() ?: throw IllegalArgumentException("long")
            }
        }
    }

    // ─── Pure-JVM RFC-4648 Base64 ────────────────────────────────────────────

    private const val B64_ALPHABET =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    private val B64_DECODE = IntArray(128) { -1 }.apply {
        for (i in B64_ALPHABET.indices) {
            this[B64_ALPHABET[i].code] = i
        }
    }

    /** Strict RFC-4648 Base64 decode (strips ASCII whitespace only); null on malformed input. */
    fun decodeBase64(raw: String): ByteArray? {
        val clean = StringBuilder(raw.length)
        for (c in raw) {
            if (c == ' ' || c == '\t' || c == '\r' || c == '\n') continue
            clean.append(c)
        }
        val len = clean.length
        if (len == 0 || len % 4 != 0) return null

        var pad = 0
        if (clean[len - 1] == '=') pad++
        if (len >= 2 && clean[len - 2] == '=') pad++
        val outLen = (len / 4) * 3 - pad
        if (outLen <= 0) return null

        val out = ByteArray(outLen)
        var outIdx = 0
        var i = 0
        while (i < len) {
            val c0 = clean[i]
            val c1 = clean[i + 1]
            val c2 = clean[i + 2]
            val c3 = clean[i + 3]
            val isLast = i + 4 == len
            if (c0.code >= 128 || c1.code >= 128 || c2.code >= 128 || c3.code >= 128) return null
            val v0 = B64_DECODE[c0.code]
            val v1 = B64_DECODE[c1.code]
            if (v0 < 0 || v1 < 0) return null

            val pad2 = c2 == '='
            val pad3 = c3 == '='
            if ((pad2 || pad3) && !isLast) return null
            if (pad2 && !pad3) return null

            val v2 = if (pad2) 0 else B64_DECODE[c2.code]
            val v3 = if (pad3) 0 else B64_DECODE[c3.code]
            if (v2 < 0 || v3 < 0) return null

            val triple = (v0 shl 18) or (v1 shl 12) or (v2 shl 6) or v3
            out[outIdx++] = ((triple ushr 16) and 0xFF).toByte()
            if (!pad2) out[outIdx++] = ((triple ushr 8) and 0xFF).toByte()
            if (!pad3) out[outIdx++] = (triple and 0xFF).toByte()
            i += 4
        }
        return out
    }

    /** RFC-4648 Base64 encode without line breaks. */
    fun encodeBase64(bytes: ByteArray): String {
        if (bytes.isEmpty()) return ""
        val sb = StringBuilder(((bytes.size + 2) / 3) * 4)
        var i = 0
        while (i < bytes.size) {
            val b0 = bytes[i].toInt() and 0xFF
            val has1 = i + 1 < bytes.size
            val has2 = i + 2 < bytes.size
            val b1 = if (has1) bytes[i + 1].toInt() and 0xFF else 0
            val b2 = if (has2) bytes[i + 2].toInt() and 0xFF else 0
            val triple = (b0 shl 16) or (b1 shl 8) or b2
            sb.append(B64_ALPHABET[(triple ushr 18) and 0x3F])
            sb.append(B64_ALPHABET[(triple ushr 12) and 0x3F])
            sb.append(if (has1) B64_ALPHABET[(triple ushr 6) and 0x3F] else '=')
            sb.append(if (has2) B64_ALPHABET[triple and 0x3F] else '=')
            i += 3
        }
        return sb.toString()
    }
}
