package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.util.Locale

/**
 * O163: Pure-JVM testable engine for per-shop owner bank ON/OFF switches.
 *
 * - Dynamic normalized lowercase bank slugs (v2-extensible; no hardcoded 4-bank enum).
 * - Scoped to one active owner [businessId] at a time; switching shops replaces scope cleanly.
 * - Tracks [reEnabledAtMs] whenever a bank transitions from disabled -> enabled within the same
 *   shop, so notifications posted while the bank was OFF cannot replay once re-enabled.
 * - Fails open (`false` / `0L`) on corrupt or unreadable persistence; logs fixed codes and
 *   exception class names only (never raw SMS, business IDs or PII).
 */
class DisabledBanksEngine(
    private val persistence: Persistence,
    private val clockMs: () -> Long = { System.currentTimeMillis() },
    private val onError: (code: String, error: Exception?) -> Unit = { _, _ -> },
) {
    interface Persistence {
        fun readBusinessId(): String?
        fun readDisabledBanks(): String?
        fun readReEnabledAt(): String?
        fun write(businessId: String, disabledBanks: String, reEnabledAt: String): Boolean
        fun clear(): Boolean
    }

    private val lock = Any()
    private var loaded: Boolean = false
    private var scopeBusinessId: String? = null
    private var disabledBanks: Set<String> = emptySet()
    private var reEnabledAt: Map<String, Long> = emptyMap()

    /**
     * Replaces the disabled-bank set for [businessId].
     * - Same [businessId]: any bank transitioning disabled -> enabled gets `reEnabledAt[bank] = clockMs()`;
     *   any bank disabled again is removed from `reEnabledAt`.
     * - Different [businessId]: scope is replaced cleanly (previous shop's disabled set and
     *   re-enable watermarks are discarded).
     */
    fun update(businessId: String, disabled: Collection<String>): Boolean {
        val cleanBiz = businessId.trim()
        if (cleanBiz.isEmpty()) return false
        val nextDisabled = disabled.mapNotNull { normalizeBank(it) }.toSet()

        return synchronized(lock) {
            ensureLoadedLocked()
            if (scopeBusinessId == cleanBiz && disabledBanks == nextDisabled) {
                return@synchronized true
            }
            val nextReEnabled: Map<String, Long> = if (scopeBusinessId == cleanBiz) {
                val updated = LinkedHashMap(reEnabledAt)
                val now = clockMs()
                for (bank in disabledBanks) {
                    if (bank !in nextDisabled && now > 0L) {
                        updated[bank] = now
                    }
                }
                for (bank in nextDisabled) {
                    updated.remove(bank)
                }
                updated
            } else {
                emptyMap()
            }

            scopeBusinessId = cleanBiz
            disabledBanks = nextDisabled
            reEnabledAt = nextReEnabled
            loaded = true

            try {
                persistence.write(
                    businessId = cleanBiz,
                    disabledBanks = encodeDisabled(nextDisabled),
                    reEnabledAt = encodeReEnabled(nextReEnabled),
                )
            } catch (e: Exception) {
                onError("DISABLED_BANKS_WRITE_FAILED", e)
                false
            }
        }
    }

    /**
     * True iff [businessId] matches the stored scope and normalized [provider] is disabled.
     * Fails open (`false`) on blank input, scope mismatch, or corrupt/unreadable persistence.
     */
    fun isDisabled(businessId: String?, provider: String?): Boolean {
        val cleanBiz = businessId?.trim()?.takeIf { it.isNotEmpty() } ?: return false
        val cleanProvider = normalizeBank(provider) ?: return false
        return synchronized(lock) {
            ensureLoadedLocked()
            scopeBusinessId == cleanBiz && cleanProvider in disabledBanks
        }
    }

    /**
     * Timestamp (epoch ms) when normalized [provider] last transitioned disabled -> enabled
     * within [businessId], or `0L` if never re-enabled, currently disabled, or scope mismatch.
     */
    fun reEnabledAtMs(businessId: String?, provider: String?): Long {
        val cleanBiz = businessId?.trim()?.takeIf { it.isNotEmpty() } ?: return 0L
        val cleanProvider = normalizeBank(provider) ?: return 0L
        return synchronized(lock) {
            ensureLoadedLocked()
            if (scopeBusinessId != cleanBiz) return@synchronized 0L
            reEnabledAt[cleanProvider] ?: 0L
        }
    }

    /** Clears in-memory state and persisted storage (full sign-out / displacement / SIM lock). */
    fun reset(): Boolean = synchronized(lock) {
        scopeBusinessId = null
        disabledBanks = emptySet()
        reEnabledAt = emptyMap()
        loaded = true
        try {
            persistence.clear()
        } catch (e: Exception) {
            onError("DISABLED_BANKS_CLEAR_FAILED", e)
            false
        }
    }

    private fun ensureLoadedLocked() {
        if (loaded) return
        try {
            val storedBiz = persistence.readBusinessId()?.trim()?.takeIf { it.isNotEmpty() }
            val rawDisabled = persistence.readDisabledBanks()
            val rawReEnabled = persistence.readReEnabledAt()

            if (storedBiz == null && rawDisabled == null && rawReEnabled == null) {
                scopeBusinessId = null
                disabledBanks = emptySet()
                reEnabledAt = emptyMap()
                loaded = true
                return
            }

            if (storedBiz == null) {
                onError("DISABLED_BANKS_CORRUPT_NO_SCOPE", null)
                failOpenLocked(markLoaded = true)
                return
            }

            val parsedDisabled = decodeDisabled(rawDisabled)
            val parsedReEnabled = decodeReEnabled(rawReEnabled)
            if (parsedDisabled == null || parsedReEnabled == null) {
                onError("DISABLED_BANKS_CORRUPT_FORMAT", null)
                failOpenLocked(markLoaded = true)
                return
            }

            scopeBusinessId = storedBiz
            disabledBanks = parsedDisabled
            reEnabledAt = parsedReEnabled
            loaded = true
        } catch (e: Exception) {
            onError("DISABLED_BANKS_LOAD_FAILED", e)
            failOpenLocked(markLoaded = false)
        }
    }

    private fun failOpenLocked(markLoaded: Boolean) {
        scopeBusinessId = null
        disabledBanks = emptySet()
        reEnabledAt = emptyMap()
        loaded = markLoaded
    }

    companion object {
        private const val FORMAT_PREFIX = "v1:"

        internal fun normalizeBank(raw: String?): String? {
            val clean = raw?.trim()?.lowercase(Locale.ROOT) ?: return null
            if (clean.isEmpty()) return null
            if (clean.any { it == ',' || it == ';' || it == '=' || it == '\n' || it == '\r' }) {
                return null
            }
            return clean
        }

        internal fun encodeDisabled(banks: Set<String>): String =
            FORMAT_PREFIX + banks.sorted().joinToString(",")

        internal fun decodeDisabled(raw: String?): Set<String>? {
            if (raw == null) return emptySet()
            if (!raw.startsWith(FORMAT_PREFIX)) return null
            val body = raw.substring(FORMAT_PREFIX.length)
            if (body.isEmpty()) return emptySet()
            val result = LinkedHashSet<String>()
            for (part in body.split(',')) {
                val bank = normalizeBank(part) ?: return null
                result.add(bank)
            }
            return result
        }

        internal fun encodeReEnabled(map: Map<String, Long>): String =
            FORMAT_PREFIX + map.entries
                .sortedBy { it.key }
                .joinToString(";") { "${it.key}=${it.value}" }

        internal fun decodeReEnabled(raw: String?): Map<String, Long>? {
            if (raw == null) return emptyMap()
            if (!raw.startsWith(FORMAT_PREFIX)) return null
            val body = raw.substring(FORMAT_PREFIX.length)
            if (body.isEmpty()) return emptyMap()
            val result = LinkedHashMap<String, Long>()
            for (entry in body.split(';')) {
                val eq = entry.indexOf('=')
                if (eq <= 0 || eq == entry.lastIndex) return null
                val bank = normalizeBank(entry.substring(0, eq)) ?: return null
                val ts = entry.substring(eq + 1).toLongOrNull()?.takeIf { it > 0L } ?: return null
                result[bank] = ts
            }
            return result
        }
    }
}

/**
 * Production Android singleton for O163 per-shop disabled banks.
 *
 * Uses a dedicated cached EncryptedSharedPreferences file (falling back to a separate plain file
 * if the Android Keystore is unavailable, matching RemotePatternSync's persistence pattern).
 */
object DisabledBanksStore {
    private const val TAG = "PaybirrDisabledBanks"
    private const val PREFS_NAME = "paybirr_disabled_banks_prefs"
    private const val PREFS_NAME_PLAIN = "paybirr_disabled_banks_plain"
    private const val KEY_BUSINESS_ID = "disabled_banks_business_id"
    private const val KEY_DISABLED_BANKS = "disabled_banks_set"
    private const val KEY_REENABLED_AT = "disabled_banks_reenabled_at"

    private val initLock = Any()
    @Volatile private var engine: DisabledBanksEngine? = null

    private fun getEngine(context: Context): DisabledBanksEngine {
        engine?.let { return it }
        return synchronized(initLock) {
            engine?.let { return@synchronized it }
            val created = DisabledBanksEngine(
                persistence = AndroidPersistence(context.applicationContext),
                onError = { code, err ->
                    if (err != null) {
                        Log.w(TAG, "$code error=${err.javaClass.simpleName}")
                    } else {
                        Log.w(TAG, code)
                    }
                },
            )
            engine = created
            created
        }
    }

    fun update(context: Context, businessId: String, disabled: Collection<String>): Boolean =
        try {
            getEngine(context).update(businessId, disabled)
        } catch (e: Exception) {
            Log.w(TAG, "DISABLED_BANKS_UPDATE_FAILED error=${e.javaClass.simpleName}")
            false
        }

    fun isDisabled(context: Context, businessId: String?, provider: String?): Boolean =
        try {
            getEngine(context).isDisabled(businessId, provider)
        } catch (e: Exception) {
            Log.w(TAG, "DISABLED_BANKS_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }

    fun reEnabledAtMs(context: Context, businessId: String?, provider: String?): Long =
        try {
            getEngine(context).reEnabledAtMs(businessId, provider)
        } catch (e: Exception) {
            Log.w(TAG, "DISABLED_BANKS_REENABLED_READ_FAILED error=${e.javaClass.simpleName}")
            0L
        }

    fun reset(context: Context): Boolean =
        try {
            getEngine(context).reset()
        } catch (e: Exception) {
            Log.w(TAG, "DISABLED_BANKS_RESET_FAILED error=${e.javaClass.simpleName}")
            false
        }

    private class AndroidPersistence(private val app: Context) : DisabledBanksEngine.Persistence {
        @Volatile private var cachedPrefs: SharedPreferences? = null

        private fun prefs(): SharedPreferences {
            cachedPrefs?.let { return it }
            return synchronized(this) {
                cachedPrefs?.let { return@synchronized it }
                val created = try {
                    val masterKey = MasterKey.Builder(app)
                        .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                        .build()
                    EncryptedSharedPreferences.create(
                        app,
                        PREFS_NAME,
                        masterKey,
                        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
                    )
                } catch (e: Exception) {
                    Log.w(TAG, "DISABLED_BANKS_PREFS_FALLBACK error=${e.javaClass.simpleName}")
                    app.getSharedPreferences(PREFS_NAME_PLAIN, Context.MODE_PRIVATE)
                }
                cachedPrefs = created
                created
            }
        }

        override fun readBusinessId(): String? = prefs().getString(KEY_BUSINESS_ID, null)

        override fun readDisabledBanks(): String? = prefs().getString(KEY_DISABLED_BANKS, null)

        override fun readReEnabledAt(): String? = prefs().getString(KEY_REENABLED_AT, null)

        override fun write(businessId: String, disabledBanks: String, reEnabledAt: String): Boolean =
            prefs().edit()
                .putString(KEY_BUSINESS_ID, businessId)
                .putString(KEY_DISABLED_BANKS, disabledBanks)
                .putString(KEY_REENABLED_AT, reEnabledAt)
                .commit()

        override fun clear(): Boolean =
            prefs().edit()
                .remove(KEY_BUSINESS_ID)
                .remove(KEY_DISABLED_BANKS)
                .remove(KEY_REENABLED_AT)
                .commit()
    }
}
