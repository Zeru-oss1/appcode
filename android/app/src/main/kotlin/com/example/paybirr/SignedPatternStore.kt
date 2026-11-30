package com.example.paybirr

/**
 * Task 9 (PREMIUM_SPEC §4.6 / O6 / G20): Pure-JVM signed Remote Config pattern engine.
 *
 * Guarantees:
 * 1. Default OFF: [masterEnabled] and every per-bank switch default to `false` -> built-in
 *    hardcoded bank regexes run unchanged until the owner explicitly flips ON in Firebase.
 * 2. Fail-closed verification: unsigned, tampered, wrong-key, or ReDoS payloads are rejected
 *    even when switches are ON; active verified patterns (or hardcoded defaults) stay intact.
 * 3. Anti-downgrade + persistent automatic rollback: older `patternVersion` payloads (including
 *    below [PatternPublicKey.MIN_EMBEDDED_PATTERN_VERSION]) are rejected; if an active remote
 *    regex fails at runtime (e.g. [RegexExecutionLimitException]), that exact version is added
 *    to a persisted per-bank unhealthy set so it immediately rolls back to the previous verified
 *    version (if healthy) or hardcoded fallback and stays rolled back across service restarts.
 * 4. Plan gating (`allowedBanks`): remote patterns for banks outside the shop's confirmed
 *    `allowedBanks` are never compiled or activated (Free users default to `telebirr`, `cbe`).
 * 5. Future-bank extensibility: switches (`remote_bank_<slug>_enabled`), bundles, and
 *    `allowedBanks` are keyed dynamically by normalized bank slug — adding a 5th/6th bank
 *    later requires no change here.
 */
interface PatternPersistence {
    fun getString(key: String): String?
    fun getBoolean(key: String, defaultValue: Boolean): Boolean
    fun putBatch(strings: Map<String, String?>, booleans: Map<String, Boolean>): Boolean
}

class InMemoryPatternPersistence : PatternPersistence {
    private val strings = HashMap<String, String>()
    private val booleans = HashMap<String, Boolean>()

    override fun getString(key: String): String? = strings[key]

    override fun getBoolean(key: String, defaultValue: Boolean): Boolean =
        booleans[key] ?: defaultValue

    override fun putBatch(strings: Map<String, String?>, booleans: Map<String, Boolean>): Boolean {
        for ((k, v) in strings) {
            if (v == null) this.strings.remove(k) else this.strings[k] = v
        }
        for ((k, v) in booleans) {
            this.booleans[k] = v
        }
        return true
    }
}

data class MaintenanceState(
    val enabled: Boolean = false,
    val message: String = "",
)

/** O97: raw Force/Soft update values from Remote Config; the decision itself is made in Dart. */
data class AppUpdateState(
    val minSupportedBuild: Long = 0L,
    val latestBuild: Long = 0L,
    val url: String = "",
    val messageAm: String = "",
    val messageEn: String = "",
)

object RemoteConfigKeys {
    const val PARSER_PATTERNS = "parser_patterns"
    const val PARSER_PATTERNS_SIG = "parser_patterns_sig"
    const val MASTER_ENABLED = "remote_patterns_enabled"
    const val BANK_SWITCH_PREFIX = "remote_bank_"
    const val BANK_SWITCH_SUFFIX = "_enabled"
    const val MAINTENANCE_ENABLED = "maintenance_enabled"
    const val MAINTENANCE_MESSAGE = "maintenance_message"
    const val APP_MIN_SUPPORTED_BUILD = "app_min_supported_build"
    const val APP_LATEST_BUILD = "app_latest_build"
    const val APP_UPDATE_URL = "app_update_url"
    const val APP_UPDATE_MESSAGE_AM = "app_update_message_am"
    const val APP_UPDATE_MESSAGE_EN = "app_update_message_en"

    const val MAX_MAINTENANCE_MESSAGE_CHARS = 300
    const val MAX_APP_UPDATE_URL_CHARS = 500

    val BANK_SWITCH_KEY_REGEX = Regex("^remote_bank_([a-z][a-z0-9_]{1,23})_enabled$")

    fun bankSwitchKey(bankSlug: String): String = "$BANK_SWITCH_PREFIX$bankSlug$BANK_SWITCH_SUFFIX"

    fun extractBankSlugFromSwitchKey(key: String): String? =
        BANK_SWITCH_KEY_REGEX.matchEntire(key)?.groupValues?.getOrNull(1)

    fun normalizeBankSlug(raw: String): String {
        val cleaned = raw.trim().lowercase()
        return when (cleaned) {
            "cbe_birr" -> "cbe"
            "abyssinia" -> "boa"
            else -> cleaned
        }
    }

    /** Trims and caps the Maintenance message without splitting a UTF-16 surrogate pair. */
    fun sanitizeMaintenanceMessage(raw: String?): String {
        val cleaned = raw?.trim()?.replace("\r\n", "\n")?.replace("\r", "\n").orEmpty()
        if (cleaned.length <= MAX_MAINTENANCE_MESSAGE_CHARS) return cleaned
        var cut = MAX_MAINTENANCE_MESSAGE_CHARS
        if (cut > 0 && Character.isHighSurrogate(cleaned[cut - 1])) {
            cut--
        }
        return cleaned.substring(0, cut).trimEnd()
    }
}

class PatternStoreEngine(
    private val persistence: PatternPersistence,
    private val minEmbeddedPatternVersion: Long = PatternPublicKey.MIN_EMBEDDED_PATTERN_VERSION,
    private val publicKeyProvider: () -> String = { PatternPublicKey.SPKI_BASE64 },
) {
    companion object {
        private const val KEY_ACTIVE_JSON = "t9_active_json"
        private const val KEY_ACTIVE_SIG = "t9_active_sig"
        private const val KEY_PREV_JSON = "t9_prev_json"
        private const val KEY_PREV_SIG = "t9_prev_sig"
        private const val KEY_MASTER_ENABLED = "t9_master_enabled"
        private const val KEY_BANK_SWITCHES = "t9_bank_switches_csv"
        private const val KEY_ALLOWED_BANKS = "t9_allowed_banks_csv"
        private const val KEY_UNHEALTHY_VERSIONS = "t9_unhealthy_versions"
        private const val MAX_UNHEALTHY_PER_BANK = 20

        /**
         * Fail-closed default until server-confirmed entitlements arrive (PREMIUM_SPEC §4.6).
         * Keep in sync with `Entitlements.freeBanks` in `lib/models/entitlements.dart`.
         */
        val DEFAULT_FREE_BANKS: Set<String> = setOf("telebirr", "cbe")
    }

    data class VerifiedSnapshot(
        val rawJson: String,
        val sigBase64: String,
        val bundle: SignedPatternValidator.SignedPatternBundle,
    )

    data class ResolvedRegex(
        val regex: Regex,
        val isRemote: Boolean,
        val patternVersion: Long? = null,
    )

    sealed class ApplyResult {
        data class Applied(val version: Long, val bankCount: Int) : ApplyResult()
        data class NoChange(val version: Long) : ApplyResult()
        data class Rejected(val reason: String) : ApplyResult()
    }

    private val lock = Any()
    private val fallbackLock = Any()

    @Volatile private var masterEnabled: Boolean = false
    @Volatile private var bankEnabled: Map<String, Boolean> = emptyMap()
    @Volatile private var allowedBanks: Set<String> = DEFAULT_FREE_BANKS
    @Volatile private var active: VerifiedSnapshot? = null
    @Volatile private var previous: VerifiedSnapshot? = null
    private val unhealthyVersions = HashMap<String, MutableSet<Long>>()

    // Guarded by [lock] with [cacheGeneration] to prevent stale regexes surviving an update/rollback.
    private var cacheGeneration: Long = 0L
    private val remoteCompiledCache = HashMap<String, ResolvedRegex>()
    // Guarded by [fallbackLock] — avoids Java 8 / API 24 ConcurrentHashMap.computeIfAbsent.
    private val fallbackCompiledCache = HashMap<String, Regex>()

    /**
     * Loads previously persisted verified bundles, switches, unhealthy versions, and allowedBanks
     * on cold start. Re-verifies ECDSA signatures and schema on load so tampered prefs fail closed.
     */
    fun loadFromPersistence(appVersionCode: Long = 0L) {
        synchronized(lock) {
            masterEnabled = persistence.getBoolean(KEY_MASTER_ENABLED, false)
            bankEnabled = decodeBankSwitches(persistence.getString(KEY_BANK_SWITCHES))
            allowedBanks = decodeAllowedBanks(persistence.getString(KEY_ALLOWED_BANKS))

            unhealthyVersions.clear()
            unhealthyVersions.putAll(decodeUnhealthyVersions(persistence.getString(KEY_UNHEALTHY_VERSIONS)))

            val prevLoaded = verifySnapshot(
                persistence.getString(KEY_PREV_JSON),
                persistence.getString(KEY_PREV_SIG),
                appVersionCode,
            )
            val activeLoaded = verifySnapshot(
                persistence.getString(KEY_ACTIVE_JSON),
                persistence.getString(KEY_ACTIVE_SIG),
                appVersionCode,
            )

            active = activeLoaded ?: prevLoaded
            previous = if (activeLoaded != null && prevLoaded != null &&
                prevLoaded.bundle.patternVersion != activeLoaded.bundle.patternVersion
            ) {
                prevLoaded
            } else {
                null
            }
            clearRemoteCacheLocked()
        }
    }

    /**
     * Verifies signature, validates schema/ReDoS/groups, enforces anti-downgrade, and persists.
     * Any failure leaves the existing active verified bundle (or hardcoded defaults) untouched.
     */
    fun applySignedPayload(
        rawJson: String,
        sigBase64: String,
        appVersionCode: Long = 0L,
    ): ApplyResult {
        val pubKey = publicKeyProvider()
        if (!PatternSignatureVerifier.verify(rawJson, sigBase64, pubKey)) {
            return ApplyResult.Rejected("INVALID_SIGNATURE")
        }

        val validation = SignedPatternValidator.parseAndValidate(
            rawJson = rawJson,
            appVersionCode = appVersionCode,
            minEmbeddedPatternVersion = minEmbeddedPatternVersion,
        )
        if (validation is SignedPatternValidator.ValidationResult.Invalid) {
            return ApplyResult.Rejected("INVALID_PAYLOAD:${validation.reason}")
        }
        val bundle = (validation as SignedPatternValidator.ValidationResult.Valid).bundle
        val trimmedJson = rawJson.trim()
        val trimmedSig = sigBase64.trim()

        synchronized(lock) {
            val current = active
            if (current != null) {
                if (bundle.patternVersion < current.bundle.patternVersion) {
                    return ApplyResult.Rejected("VERSION_DOWNGRADE")
                }
                if (bundle.patternVersion == current.bundle.patternVersion) {
                    return if (trimmedJson == current.rawJson) {
                        ApplyResult.NoChange(bundle.patternVersion)
                    } else {
                        ApplyResult.Rejected("VERSION_NOT_INCREMENTED")
                    }
                }
            }

            val nextActive = VerifiedSnapshot(trimmedJson, trimmedSig, bundle)
            val nextPrevious = if (current != null &&
                current.bundle.patternVersion < bundle.patternVersion
            ) {
                current
            } else {
                previous
            }

            // Retain unhealthy markers for active/previous versions (prune older obsolete ones).
            val minKeptVersion = nextPrevious?.bundle?.patternVersion ?: bundle.patternVersion
            val nextUnhealthy = HashMap<String, MutableSet<Long>>()
            for ((bank, badSet) in unhealthyVersions) {
                val kept = badSet.filter { it >= minKeptVersion }.toMutableSet()
                if (kept.isNotEmpty()) nextUnhealthy[bank] = kept
            }

            val persisted = persistence.putBatch(
                strings = mapOf(
                    KEY_ACTIVE_JSON to nextActive.rawJson,
                    KEY_ACTIVE_SIG to nextActive.sigBase64,
                    KEY_PREV_JSON to nextPrevious?.rawJson,
                    KEY_PREV_SIG to nextPrevious?.sigBase64,
                    KEY_UNHEALTHY_VERSIONS to encodeUnhealthyVersions(nextUnhealthy),
                ),
                booleans = emptyMap(),
            )
            if (!persisted) {
                return ApplyResult.Rejected("PERSISTENCE_FAILED")
            }

            previous = nextPrevious
            active = nextActive
            unhealthyVersions.clear()
            unhealthyVersions.putAll(nextUnhealthy)
            clearRemoteCacheLocked()
            return ApplyResult.Applied(bundle.patternVersion, bundle.banks.size)
        }
    }

    /** Updates the Master ON/OFF and per-bank ON/OFF switches (all default false). */
    fun updateSwitches(master: Boolean, perBank: Map<String, Boolean>): Boolean {
        val normalized = LinkedHashMap<String, Boolean>()
        for ((rawSlug, enabled) in perBank) {
            val slug = RemoteConfigKeys.normalizeBankSlug(rawSlug)
            if (SignedPatternValidator.BANK_SLUG_REGEX.matches(slug)) {
                normalized[slug] = enabled
            }
        }
        synchronized(lock) {
            if (masterEnabled == master && bankEnabled == normalized) return true
            masterEnabled = master
            bankEnabled = normalized
            clearRemoteCacheLocked()
            return persistence.putBatch(
                strings = mapOf(KEY_BANK_SWITCHES to encodeBankSwitches(normalized)),
                booleans = mapOf(KEY_MASTER_ENABLED to master),
            )
        }
    }

    /** Updates the shop's server-confirmed allowedBanks (PREMIUM_SPEC §4.6). */
    fun updateAllowedBanks(banks: Collection<String>): Boolean {
        val normalized = banks.map { RemoteConfigKeys.normalizeBankSlug(it) }
            .filter { SignedPatternValidator.BANK_SLUG_REGEX.matches(it) }
            .toSet()
        if (normalized.isEmpty()) return false
        synchronized(lock) {
            if (allowedBanks == normalized) return true
            allowedBanks = normalized
            clearRemoteCacheLocked()
            return persistence.putBatch(
                strings = mapOf(KEY_ALLOWED_BANKS to normalized.sorted().joinToString(",")),
                booleans = emptyMap(),
            )
        }
    }

    /** Resets allowedBanks back to fail-closed Free banks (e.g. on sign-out). */
    fun resetAllowedBanksToFree(): Boolean {
        synchronized(lock) {
            if (allowedBanks == DEFAULT_FREE_BANKS) return true
            allowedBanks = DEFAULT_FREE_BANKS
            clearRemoteCacheLocked()
            return persistence.putBatch(
                strings = mapOf(KEY_ALLOWED_BANKS to null),
                booleans = emptyMap(),
            )
        }
    }

    /**
     * Resolves the active regex for ([bankId], [patternKey]):
     * - Returns compiled remote regex ONLY when:
     *   1) Process-wide remote regex circuit breaker is NOT open
     *   2) Master switch is ON
     *   3) This bank's switch is ON
     *   4) This bank is in the shop's confirmed `allowedBanks`
     *   5) A verified, healthy signed bundle contains this (bankId, patternKey)
     * - Otherwise returns the cached compiled hardcoded [fallback].
     */
    fun resolveRegex(bankId: String, patternKey: String, fallback: String): ResolvedRegex {
        val slug = RemoteConfigKeys.normalizeBankSlug(bankId)
        val key = patternKey.trim().lowercase()
        val cacheKey = "$slug:$key"

        if (RegexExecutionGuard.isRemoteDisabledForProcess() ||
            !masterEnabled ||
            bankEnabled[slug] != true ||
            slug !in allowedBanks
        ) {
            return ResolvedRegex(getFallbackCompiled(fallback), isRemote = false)
        }

        val lookup = synchronized(lock) {
            if (!masterEnabled || bankEnabled[slug] != true || slug !in allowedBanks) {
                return@synchronized null
            }
            val cached = remoteCompiledCache[cacheKey]
            if (cached != null) {
                return@synchronized CacheLookup(cached = cached, pattern = null, version = 0L, gen = cacheGeneration)
            }
            val badSet = unhealthyVersions[slug] ?: emptySet()
            val activeSnap = active
            val prevSnap = previous
            val chosen = when {
                activeSnap != null && activeSnap.bundle.patternVersion !in badSet -> activeSnap
                prevSnap != null && prevSnap.bundle.patternVersion !in badSet -> prevSnap
                else -> null
            }
            val chosenBundle = chosen?.bundle
            val pat = chosenBundle?.banks?.get(slug)?.get(key)
            if (pat != null && chosenBundle != null) {
                CacheLookup(cached = null, pattern = pat, version = chosenBundle.patternVersion, gen = cacheGeneration)
            } else {
                null
            }
        }

        if (lookup == null) {
            return ResolvedRegex(getFallbackCompiled(fallback), isRemote = false)
        }
        if (lookup.cached != null) {
            return lookup.cached
        }

        val patternStr = lookup.pattern
            ?: return ResolvedRegex(getFallbackCompiled(fallback), isRemote = false)

        return try {
            val compiled = Regex(patternStr, RegexOption.IGNORE_CASE)
            val resolved = ResolvedRegex(compiled, isRemote = true, patternVersion = lookup.version)
            synchronized(lock) {
                if (cacheGeneration == lookup.gen) {
                    remoteCompiledCache[cacheKey] = resolved
                }
            }
            resolved
        } catch (e: Exception) {
            reportRuntimeFailure(slug, lookup.version)
            ResolvedRegex(getFallbackCompiled(fallback), isRemote = false)
        }
    }

    private data class CacheLookup(
        val cached: ResolvedRegex?,
        val pattern: String?,
        val version: Long,
        val gen: Long,
    )

    /**
     * Marks [failedVersion] (or the currently active/previous healthy bundle version for [bankId]
     * if [failedVersion] is null) unhealthy, persists the unhealthy set, and invalidates the
     * compiled cache so future calls immediately roll back to the previous healthy version or
     * hardcoded defaults (surviving service restarts).
     */
    fun reportRuntimeFailure(bankId: String, failedVersion: Long? = null): Boolean {
        val slug = RemoteConfigKeys.normalizeBankSlug(bankId)
        synchronized(lock) {
            val badSet = unhealthyVersions.getOrPut(slug) { LinkedHashSet() }
            val activeSnap = active
            val prevSnap = previous
            val targetVer = when {
                failedVersion != null && failedVersion > 0L -> failedVersion
                activeSnap != null && activeSnap.bundle.patternVersion !in badSet ->
                    activeSnap.bundle.patternVersion
                prevSnap != null && prevSnap.bundle.patternVersion !in badSet ->
                    prevSnap.bundle.patternVersion
                else -> null
            }
            if (targetVer != null) {
                badSet.add(targetVer)
                while (badSet.size > MAX_UNHEALTHY_PER_BANK) {
                    val oldest = badSet.minOrNull() ?: break
                    badSet.remove(oldest)
                }
            }
            clearRemoteCacheLocked()
            return persistence.putBatch(
                strings = mapOf(KEY_UNHEALTHY_VERSIONS to encodeUnhealthyVersions(unhealthyVersions)),
                booleans = emptyMap(),
            )
        }
    }

    /** True if ANY remote pattern is currently eligible for [bankId]. */
    fun isRemoteActiveForBank(bankId: String): Boolean {
        val slug = RemoteConfigKeys.normalizeBankSlug(bankId)
        if (RegexExecutionGuard.isRemoteDisabledForProcess() ||
            !masterEnabled ||
            bankEnabled[slug] != true ||
            slug !in allowedBanks
        ) {
            return false
        }
        synchronized(lock) {
            val badSet = unhealthyVersions[slug] ?: emptySet()
            val a = active
            if (a != null && a.bundle.patternVersion !in badSet && a.bundle.banks.containsKey(slug)) {
                return true
            }
            val p = previous
            if (p != null && p.bundle.patternVersion !in badSet && p.bundle.banks.containsKey(slug)) {
                return true
            }
            return false
        }
    }

    fun activeVersion(): Long? = active?.bundle?.patternVersion
    fun previousVersion(): Long? = previous?.bundle?.patternVersion
    fun isMasterEnabled(): Boolean = masterEnabled
    fun isBankSwitchEnabled(bankId: String): Boolean =
        bankEnabled[RemoteConfigKeys.normalizeBankSlug(bankId)] == true
    fun currentAllowedBanks(): Set<String> = allowedBanks
    fun unhealthyVersionsForBank(bankId: String): Set<Long> = synchronized(lock) {
        unhealthyVersions[RemoteConfigKeys.normalizeBankSlug(bankId)]?.toSet() ?: emptySet()
    }

    private fun clearRemoteCacheLocked() {
        remoteCompiledCache.clear()
        cacheGeneration++
    }

    private fun getFallbackCompiled(fallback: String): Regex {
        synchronized(fallbackLock) {
            fallbackCompiledCache[fallback]?.let { return it }
        }
        val compiled = Regex(fallback, RegexOption.IGNORE_CASE)
        synchronized(fallbackLock) {
            val existing = fallbackCompiledCache[fallback]
            if (existing != null) return existing
            fallbackCompiledCache[fallback] = compiled
            return compiled
        }
    }

    private fun verifySnapshot(
        rawJson: String?,
        sigBase64: String?,
        appVersionCode: Long,
    ): VerifiedSnapshot? {
        if (rawJson.isNullOrBlank() || sigBase64.isNullOrBlank()) return null
        if (!PatternSignatureVerifier.verify(rawJson, sigBase64, publicKeyProvider())) return null
        val res = SignedPatternValidator.parseAndValidate(
            rawJson = rawJson,
            appVersionCode = appVersionCode,
            minEmbeddedPatternVersion = minEmbeddedPatternVersion,
        )
        return if (res is SignedPatternValidator.ValidationResult.Valid) {
            VerifiedSnapshot(rawJson.trim(), sigBase64.trim(), res.bundle)
        } else {
            null
        }
    }

    private fun encodeBankSwitches(map: Map<String, Boolean>): String =
        map.entries.sortedBy { it.key }.joinToString(",") { "${it.key}=${if (it.value) "1" else "0"}" }

    private fun decodeBankSwitches(raw: String?): Map<String, Boolean> {
        if (raw.isNullOrBlank()) return emptyMap()
        val out = LinkedHashMap<String, Boolean>()
        for (entry in raw.split(",")) {
            val eq = entry.indexOf('=')
            if (eq <= 0 || eq >= entry.length - 1) continue
            val slug = RemoteConfigKeys.normalizeBankSlug(entry.substring(0, eq))
            val value = entry.substring(eq + 1).trim()
            if (SignedPatternValidator.BANK_SLUG_REGEX.matches(slug)) {
                out[slug] = value == "1"
            }
        }
        return out
    }

    private fun decodeAllowedBanks(raw: String?): Set<String> {
        if (raw.isNullOrBlank()) return DEFAULT_FREE_BANKS
        val parsed = raw.split(",")
            .map { RemoteConfigKeys.normalizeBankSlug(it) }
            .filter { SignedPatternValidator.BANK_SLUG_REGEX.matches(it) }
            .toSet()
        return if (parsed.isEmpty()) DEFAULT_FREE_BANKS else parsed
    }

    private fun encodeUnhealthyVersions(map: Map<String, MutableSet<Long>>): String? {
        val parts = map.entries
            .filter { it.value.isNotEmpty() }
            .sortedBy { it.key }
            .map { (slug, vers) -> "$slug:${vers.sorted().joinToString(",")}" }
        return if (parts.isEmpty()) null else parts.joinToString(";")
    }

    private fun decodeUnhealthyVersions(raw: String?): Map<String, MutableSet<Long>> {
        if (raw.isNullOrBlank()) return emptyMap()
        val out = HashMap<String, MutableSet<Long>>()
        for (entry in raw.split(";")) {
            val colon = entry.indexOf(':')
            if (colon <= 0 || colon >= entry.length - 1) continue
            val slug = RemoteConfigKeys.normalizeBankSlug(entry.substring(0, colon))
            if (!SignedPatternValidator.BANK_SLUG_REGEX.matches(slug)) continue
            val vers = entry.substring(colon + 1)
                .split(",")
                .mapNotNull { it.trim().toLongOrNull() }
                .filter { it > 0L }
                .toMutableSet()
            if (vers.isNotEmpty()) out[slug] = vers
        }
        return out
    }
}
