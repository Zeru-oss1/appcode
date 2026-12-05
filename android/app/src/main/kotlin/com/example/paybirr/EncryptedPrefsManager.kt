package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.security.SecureRandom

/**
 * EncryptedSharedPreferences helper for the UID-bound business capture scope.
 *
 * G1 / O12 (RDP-30, owner decision STEP2-OPEN_ISSUES#g1-owner-decision):
 * - A capture scope is THREE values written together in ONE commit:
 *   business_id + business_owner_uid + scope_established_at.
 * - The scope is valid only when all three are present AND business_owner_uid
 *   equals the currently signed-in FirebaseAuth uid. Anything else fails closed.
 * - setBusinessScope() is called only after login established a valid uid + businessId.
 * - clearBusinessScope() removes all three values in ONE commit (full sign-out,
 *   account switch, account deletion).
 * - Logs contain fixed result codes only — never IDs, names or payment data.
 */
object EncryptedPrefsManager {
    private const val TAG = "EncryptedPrefsManager"
    private const val PREFS_FILE = "paybirr_encrypted_prefs"
    private const val KEY_BUSINESS_ID = "business_id"
    private const val KEY_BUSINESS_OWNER_UID = "business_owner_uid"
    private const val KEY_SCOPE_ESTABLISHED_AT = "scope_established_at"
    private const val NO_TIMESTAMP = 0L
    private const val CAPTURE_CONTROL_PREFS = "paybirr_capture_controls"
    private const val CAPTURE_PAUSED = -1L
    private const val OWNER_DEVICE_ID_PREFS = "paybirr_owner_device_identity"
    private const val KEY_OWNER_DEVICE_ID_PREFIX = "owner_device_id_"
    private const val DISPLACEMENT_PREFS = "paybirr_owner_displacement"
    private const val KEY_DISPLACED_BY_LABEL = "displaced_by_label"
    private const val KEY_DISPLACED_AT_MS = "displaced_at_ms"
    // PR 2 SIM lock: per-uid subscription ids (encrypted prefs only) + a plain "SIM changed" flag.
    private const val KEY_SIM_LOCK_IDS_PREFIX = "sim_lock_ids_"
    private const val KEY_SIM_LOCK_PENDING_PREFIX = "sim_lock_pending_"
    // Own files, excluded from Android backup/device transfer (res/xml backup rules).
    private const val SIM_LOCK_PREFS_FILE = "paybirr_sim_lock"
    private const val SIM_LOCK_NOTICE_PREFS = "paybirr_sim_lock_notice"
    private val DEVICE_ID_REGEX = Regex("^[A-Za-z0-9_-]{16,64}$")
    private val memoryDeviceIds = HashMap<String, String>()
    private val captureWriteLock = Any()
    // PR 2 review A4: ONE leaf lock for every SIM-list write and the one-time migration
    // (never takes another lock inside, so it cannot deadlock with enforceLock/captureWriteLock).
    private val simLockStoreLock = Any()
    // O158: an EncryptedSharedPreferences instance per file, created once per process.
    // Creating it opens the Android Keystore (slow on 2 GB phones); after that the keys
    // are in memory. Only real encrypted instances are cached, never the plain fallback.
    private val encryptedPrefsCache = HashMap<String, SharedPreferences>()
    private val encryptedPrefsCacheLock = Any()
    // Leaf-to-leaf order only: createLock → cacheLock; nothing takes them the other way round.
    private val encryptedPrefsCreateLock = Any()

    private fun captureControls(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(CAPTURE_CONTROL_PREFS, Context.MODE_PRIVATE)

    private fun deviceIdPrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(OWNER_DEVICE_ID_PREFS, Context.MODE_PRIVATE)

    private fun displacementPrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(DISPLACEMENT_PREFS, Context.MODE_PRIVATE)

    /**
     * PR 1 (Single Active Owner Device): returns a stable, UID-scoped random
     * device ID for this installation. Stored in dedicated plain SharedPreferences
     * (non-sensitive random ID) so transient Android Keystore errors on weak
     * devices can never rotate the ID or cause false self-displacement.
     */
    fun getOrCreateOwnerDeviceId(context: Context, uid: String): String = synchronized(captureWriteLock) {
        if (uid.isBlank()) return@synchronized ""
        val key = "$KEY_OWNER_DEVICE_ID_PREFIX$uid"
        try {
            val prefs = deviceIdPrefs(context)
            val existing = prefs.getString(key, null)
            if (!existing.isNullOrBlank() && DEVICE_ID_REGEX.matches(existing)) {
                memoryDeviceIds[uid] = existing
                return@synchronized existing
            }
            val generated = generateRandomDeviceId()
            if (prefs.edit().putString(key, generated).commit()) {
                memoryDeviceIds[uid] = generated
                return@synchronized generated
            }
        } catch (e: Exception) {
            Log.w(TAG, "OWNER_DEVICE_ID_PREFS_FAILED error=${e.javaClass.simpleName}")
        }
        memoryDeviceIds.getOrPut(uid) { generateRandomDeviceId() }
    }

    private fun generateRandomDeviceId(): String {
        val bytes = ByteArray(14)
        SecureRandom().nextBytes(bytes)
        val sb = StringBuilder("dev_")
        for (b in bytes) {
            sb.append(String.format("%02x", b.toInt() and 0xFF))
        }
        return sb.toString() // 32 chars: "dev_" + 28 hex
    }

    /** Human-readable phone model label (e.g. "Samsung SM-A145F"), bounded to <= 60 chars. */
    fun buildDeviceLabel(): String = OwnerDeviceDisplacement.formatDeviceLabel(
        Build.MANUFACTURER,
        Build.MODEL,
    )

    /** Persists non-sensitive displacement label so Flutter can show guidance on open. */
    fun recordDisplacementNotice(context: Context, rawDeviceLabel: String): Boolean = synchronized(captureWriteLock) {
        try {
            val safeLabel = OwnerDeviceDisplacement.sanitizeDeviceLabel(rawDeviceLabel)
            displacementPrefs(context).edit()
                .putString(KEY_DISPLACED_BY_LABEL, safeLabel)
                .putLong(KEY_DISPLACED_AT_MS, System.currentTimeMillis())
                .commit()
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_NOTICE_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** Atomically reads and clears any pending background displacement notice. */
    fun consumeDisplacementNotice(context: Context): String? = synchronized(captureWriteLock) {
        try {
            val prefs = displacementPrefs(context)
            val label = prefs.getString(KEY_DISPLACED_BY_LABEL, null)?.trim()
            if (label.isNullOrEmpty()) return@synchronized null
            prefs.edit()
                .remove(KEY_DISPLACED_BY_LABEL)
                .remove(KEY_DISPLACED_AT_MS)
                .commit()
            OwnerDeviceDisplacement.sanitizeDeviceLabel(label)
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_NOTICE_CONSUME_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    fun clearDisplacementNotice(context: Context) = synchronized(captureWriteLock) {
        try {
            displacementPrefs(context).edit()
                .remove(KEY_DISPLACED_BY_LABEL)
                .remove(KEY_DISPLACED_AT_MS)
                .commit()
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_NOTICE_CLEAR_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** O158: cached encrypted instance; throws when it cannot be created (not cached). */
    private fun cachedEncryptedPrefs(context: Context, fileName: String): SharedPreferences {
        synchronized(encryptedPrefsCacheLock) { encryptedPrefsCache[fileName]?.let { return it } }
        // O158: one builder per file. Two threads opening the same encrypted file
        // at once race in the Keystore (read error on 2 GB phones); the others
        // simply take the instance that the first one stored.
        synchronized(encryptedPrefsCreateLock) {
            synchronized(encryptedPrefsCacheLock) { encryptedPrefsCache[fileName]?.let { return it } }
            val masterKey = MasterKey.Builder(context.applicationContext)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()
            val created = EncryptedSharedPreferences.create(
                context.applicationContext,
                fileName,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
            )
            synchronized(encryptedPrefsCacheLock) { encryptedPrefsCache[fileName] = created }
            return created
        }
    }

    /** Encrypted preferences only; unlike [getPrefs], there is never a plain fallback. */
    private fun encryptedPrefsOrNull(context: Context, fileName: String): SharedPreferences? = try {
        cachedEncryptedPrefs(context, fileName)
    } catch (e: Exception) {
        Log.w(TAG, "SIM_LOCK_PREFS_UNAVAILABLE error=${e.javaClass.simpleName}")
        null
    }

    private fun simLockPrefsOrNull(context: Context): SharedPreferences? =
        encryptedPrefsOrNull(context, SIM_LOCK_PREFS_FILE)

    private fun legacySimLockPrefsOrNull(context: Context): SharedPreferences? =
        encryptedPrefsOrNull(context, PREFS_FILE)

    private fun parseSimLockIds(raw: String?): Set<Int>? {
        if (raw.isNullOrEmpty()) return null
        val ids = HashSet<Int>()
        for (part in raw.split(',')) {
            ids.add(part.trim().toIntOrNull() ?: return null)
        }
        return ids.takeIf { it.isNotEmpty() }
    }

    /** Removes the pre-review location, including an old plain-fallback copy. Never logs it. */
    private fun removeLegacySimLockIds(context: Context, uid: String): Boolean {
        val key = "$KEY_SIM_LOCK_IDS_PREFIX$uid"
        var removed = try {
            context.applicationContext.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
                .edit().remove(key).commit()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_LEGACY_PLAIN_CLEAR_FAILED error=${e.javaClass.simpleName}")
            false
        }
        removed = try {
            legacySimLockPrefsOrNull(context)?.edit()?.remove(key)?.commit() == true
        } catch (e: Exception) {
            Log.w(TAG, "SIM_LEGACY_CLEAR_FAILED error=${e.javaClass.simpleName}")
            false
        } && removed
        return removed
    }

    /**
     * PR 2: what is stored for one uid. NONE = never registered · IDS = a real list ·
     * UNREADABLE = storage failed or the value is damaged (never treated as "first time").
     * [pending] = an OTP happened and the replacement list is not written yet.
     */
    enum class SimLockStored { NONE, IDS, UNREADABLE }
    data class SimLockRecord(val stored: SimLockStored, val ids: Set<Int>, val pending: Boolean)

    /**
     * Never logged or synced. A list written by the earlier PR 2 test APK is moved here;
     * its values are never replaced from the CURRENT SIM during migration.
     */
    fun readSimLock(context: Context, uid: String): SimLockRecord {
        if (uid.isBlank()) return SimLockRecord(SimLockStored.UNREADABLE, emptySet(), false)
        var pending = false
        return try {
            val prefs = simLockPrefsOrNull(context)
                ?: return SimLockRecord(SimLockStored.UNREADABLE, emptySet(), false)
            val key = "$KEY_SIM_LOCK_IDS_PREFIX$uid"
            pending = prefs.getBoolean("$KEY_SIM_LOCK_PENDING_PREFIX$uid", false)
            if (prefs.contains(key)) {
                val ids = parseSimLockIds(prefs.getString(key, null))
                return if (ids == null) {
                    SimLockRecord(SimLockStored.UNREADABLE, emptySet(), pending)
                } else {
                    SimLockRecord(SimLockStored.IDS, ids, pending)
                }
            }

            // One-time move from the earlier PR 2 location (which is not backup-excluded).
            // The plain lookup covers only the old Keystore-fallback APK; new writes NEVER
            // use that backend. Absent and damaged legacy values remain distinguishable.
            val legacyPrefs = legacySimLockPrefsOrNull(context)
                ?: return SimLockRecord(SimLockStored.UNREADABLE, emptySet(), pending)
            val encryptedRaw = legacyPrefs.getString(key, null)
            val plainRaw = context.applicationContext
                .getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
                .getString(key, null)
            val legacyRaw = encryptedRaw ?: plainRaw
                ?: return SimLockRecord(SimLockStored.NONE, emptySet(), pending)
            val ids = parseSimLockIds(legacyRaw)
                ?: return SimLockRecord(SimLockStored.UNREADABLE, emptySet(), pending)
            synchronized(simLockStoreLock) {
                // A4: a registration may have written the NEW list since the check above.
                // It always wins; the old value is never copied over it.
                if (prefs.contains(key)) {
                    val now = parseSimLockIds(prefs.getString(key, null))
                    val nowPending = prefs.getBoolean("$KEY_SIM_LOCK_PENDING_PREFIX$uid", false)
                    return if (now == null) SimLockRecord(SimLockStored.UNREADABLE, emptySet(), nowPending)
                    else SimLockRecord(SimLockStored.IDS, now, nowPending)
                }
                if (!prefs.edit().putString(key, ids.sorted().joinToString(",")).commit()) {
                    // A failed disk commit still changes SharedPreferences in memory. Remove
                    // that unconfirmed copy too, or the NEXT read would trust it as migrated.
                    if (!prefs.edit().remove(key).commit()) {
                        Log.w(TAG, "SIM_MIGRATION_ROLLBACK_NOT_PERSISTED")
                    }
                    return SimLockRecord(SimLockStored.UNREADABLE, emptySet(), pending)
                }
                if (!removeLegacySimLockIds(context, uid)) {
                    Log.w(TAG, "SIM_LEGACY_CLEANUP_INCOMPLETE")
                }
            }
            SimLockRecord(SimLockStored.IDS, ids, pending)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_LOCK_READ_FAILED error=${e.javaClass.simpleName}")
            SimLockRecord(SimLockStored.UNREADABLE, emptySet(), pending)
        }
    }

    /** Writes a real (non-empty) list and ends any pending replacement in one commit. */
    fun writeSimLockIds(context: Context, uid: String, ids: Set<Int>): Boolean {
        synchronized(simLockStoreLock) {
            if (uid.isBlank() || ids.isEmpty()) return false
            val prefs = simLockPrefsOrNull(context) ?: return false
            val key = "$KEY_SIM_LOCK_IDS_PREFIX$uid"
            val pendingKey = "$KEY_SIM_LOCK_PENDING_PREFIX$uid"
            val hadIds = prefs.contains(key)
            val oldIds = prefs.getString(key, null)
            val hadPending = prefs.contains(pendingKey)
            val oldPending = prefs.getBoolean(pendingKey, false)
            val committed = prefs.edit()
                .putString(key, ids.sorted().joinToString(","))
                .remove(pendingKey)
                .commit()
            if (!committed) {
                // SharedPreferences changes its in-memory values even when the disk commit
                // fails. Restore BOTH old values so this failed replacement cannot look OK
                // until the process is restarted. The already-persisted pending mark stays.
                val rollback = prefs.edit()
                if (hadIds && oldIds != null) rollback.putString(key, oldIds) else rollback.remove(key)
                if (hadPending) rollback.putBoolean(pendingKey, oldPending) else rollback.remove(pendingKey)
                if (!rollback.commit()) Log.w(TAG, "SIM_LOCK_WRITE_ROLLBACK_NOT_PERSISTED")
                return false
            }
            if (!removeLegacySimLockIds(context, uid)) {
                Log.w(TAG, "SIM_LEGACY_CLEANUP_INCOMPLETE")
            }
            return true
        }
    }

    /** OTP verified: the old list may no longer be trusted until a new one is written. */
    fun markSimLockPending(context: Context, uid: String): Boolean {
        synchronized(simLockStoreLock) {
            if (uid.isBlank()) return false
            val prefs = simLockPrefsOrNull(context) ?: return false
            return prefs.edit().putBoolean("$KEY_SIM_LOCK_PENDING_PREFIX$uid", true).commit()
        }
    }

    /** Removes the list; a pending replacement (if any) stays pending. */
    fun clearSimLockIds(context: Context, uid: String): Boolean {
        synchronized(simLockStoreLock) {
            if (uid.isBlank()) return false
            val prefs = simLockPrefsOrNull(context) ?: return false
            return prefs.edit().remove("$KEY_SIM_LOCK_IDS_PREFIX$uid").commit() &&
                removeLegacySimLockIds(context, uid)
        }
    }

    /** Delete Account: this uid's list and pending mark are removed (others untouched). */
    fun deleteSimLockForAccount(context: Context, uid: String): Boolean {
        synchronized(simLockStoreLock) {
            if (uid.isBlank()) return false
            val prefs = simLockPrefsOrNull(context) ?: return false
            val committed = prefs.edit()
                .remove("$KEY_SIM_LOCK_IDS_PREFIX$uid")
                .remove("$KEY_SIM_LOCK_PENDING_PREFIX$uid")
                .commit()
            return committed &&
                !prefs.contains("$KEY_SIM_LOCK_IDS_PREFIX$uid") &&
                !prefs.contains("$KEY_SIM_LOCK_PENDING_PREFIX$uid") &&
                removeLegacySimLockIds(context, uid)
        }
    }

    private const val KEY_SIM_CHANGED_UID = "sim_changed_uid"

    private fun simNoticePrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(SIM_LOCK_NOTICE_PREFS, Context.MODE_PRIVATE)

    /** PR 2 review A1: `uid|auth_time` (seconds) or just `uid` when the time is unknown. */
    internal fun simLockNoticeValue(uid: String, authTimeSec: Long?): String =
        if (authTimeSec == null || authTimeSec <= 0L) uid else "$uid|$authTimeSec"

    /**
     * "New SIM" sign-out notice for [uid] (which account was forced out) and, when known,
     * the auth_time of the session that was forced out — so Flutter shows guidance on
     * LoginPage and never acts on a different account or a NEWER OTP session (A1).
     */
    fun recordSimLockNotice(context: Context, uid: String, authTimeSec: Long?): Boolean = synchronized(captureWriteLock) {
        try {
            simNoticePrefs(context).edit()
                .putString(KEY_SIM_CHANGED_UID, simLockNoticeValue(uid, authTimeSec))
                .commit()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_NOTICE_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /**
     * The stored notice (`uid` or `uid|auth_time`), or null when definitely absent. Does
     * not clear. Read failures propagate to the MethodChannel: null must never hide an error.
     */
    fun peekSimLockNotice(context: Context): String? = synchronized(captureWriteLock) {
        simNoticePrefs(context).getString(KEY_SIM_CHANGED_UID, null)?.takeIf { it.isNotBlank() }
    }

    /**
     * Compare-and-clear of the exact stored value [expected]. A delayed acknowledgement for
     * one account/session can never erase a newer notice. True requires an absent notice,
     * or a successful commit plus a confirmed absence.
     */
    fun clearSimLockNotice(context: Context, expected: String): Boolean = synchronized(captureWriteLock) {
        if (expected.isBlank()) return@synchronized false
        try {
            val prefs = simNoticePrefs(context)
            if (!prefs.contains(KEY_SIM_CHANGED_UID)) return@synchronized true
            if (prefs.getString(KEY_SIM_CHANGED_UID, null) != expected) {
                Log.w(TAG, "SIM_NOTICE_CLEAR_SKIPPED reason=UID_CHANGED")
                return@synchronized false
            }
            prefs.edit().remove(KEY_SIM_CHANGED_UID).commit() &&
                !prefs.contains(KEY_SIM_CHANGED_UID)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_NOTICE_CLEAR_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    // Independent of the encrypted scope: a Keystore error cannot reopen capture.
    fun pauseCapture(context: Context, uid: String): Boolean = synchronized(captureWriteLock) {
        val prefs = captureControls(context)
        val previous = prefs.getLong(uid, NO_TIMESTAMP)
        if (prefs.edit().putLong(uid, CAPTURE_PAUSED).commit()) return@synchronized true
        // SharedPreferences can change in-memory values even on failed writes.
        // If the request did not complete, restore the previous in-process state.
        val rollback = prefs.edit()
        if (previous != NO_TIMESTAMP) rollback.putLong(uid, previous) else rollback.remove(uid)
        if (!rollback.commit()) Log.w(TAG, "CAPTURE_PAUSE_ROLLBACK_NOT_PERSISTED")
        false
    }

    fun resumeCaptureAfterPin(context: Context, uid: String): Boolean = synchronized(captureWriteLock) {
        val prefs = captureControls(context)
        if (prefs.getLong(uid, NO_TIMESTAMP) != CAPTURE_PAUSED) return@synchronized true
        // Never expose the previous capture window: the next binding starts a
        // new window and cannot replay SMS received while signed out.
        if (!clearBusinessScope(context)) return@synchronized false
        // Reject any older scope even if a different preferences backend
        // becomes available later (e.g. the Android Keystore recovers).
        if (prefs.edit().putLong(uid, System.currentTimeMillis()).commit()) return@synchronized true
        if (!prefs.edit().putLong(uid, CAPTURE_PAUSED).commit()) {
            Log.w(TAG, "CAPTURE_PAUSE_RESTORE_NOT_PERSISTED")
        }
        false
    }

    // Full sign-out / account switch: after clearBusinessScope() succeeds,
    // replace any CAPTURE_PAUSED sentinel with a current timestamp watermark.
    // Older scopes remain rejected even if Keystore later recovers one, while
    // a future OTP sign-in for a previously paused owner can bind a fresh scope.
    fun clearCaptureControlsOnFullSignOut(context: Context): Boolean = synchronized(captureWriteLock) {
        val prefs = captureControls(context)
        val pausedUids = prefs.all.entries
            .filter { it.value == CAPTURE_PAUSED }
            .map { it.key }
        if (pausedUids.isEmpty()) return@synchronized true
        val now = System.currentTimeMillis()
        val editor = prefs.edit()
        for (uid in pausedUids) {
            editor.putLong(uid, now)
        }
        val committed = editor.commit()
        if (!committed) Log.w(TAG, "CAPTURE_CONTROLS_FULL_CLEAR_NOT_PERSISTED")
        committed
    }

    // Finish any insert already in progress before acknowledging the pause.
    // The full notification parse and retry sleeps stay outside this lock.
    fun <T> storeWhileCaptureIsCurrent(isCurrent: () -> Boolean, store: () -> T): T? =
        synchronized(captureWriteLock) { if (isCurrent()) store() else null }

    /** A complete, UID-bound capture scope. Never logged. */
    data class BusinessScope(
        val businessId: String,
        val ownerUid: String,
        val establishedAtMs: Long,
    )

    private fun getPrefs(context: Context): SharedPreferences {
        return try {
            // O158: created once per process (each new instance opened the Keystore again,
            // also on every bank notification via getValidScope).
            cachedEncryptedPrefs(context, PREFS_FILE)
        } catch (e: Exception) {
            Log.i("PaybirrCaptureDiag", "IDENTITY_PREFS_FALLBACK error=${e.javaClass.simpleName}")
            context.applicationContext.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
        }
    }

    /**
     * Atomically stores business_id + business_owner_uid + scope_established_at.
     * Returns true only when the single commit() succeeded.
     */
    fun setBusinessScope(
        context: Context,
        businessId: String,
        ownerUid: String,
        establishedAtMs: Long,
    ): Boolean {
        if (businessId.isBlank() || ownerUid.isBlank() || establishedAtMs <= NO_TIMESTAMP) {
            Log.w("PaybirrCaptureDiag", "IDENTITY_SCOPE_SAVE_REJECTED reason=INVALID_ARGS")
            return false
        }
        val control = captureControls(context).getLong(ownerUid, NO_TIMESTAMP)
        if (control == CAPTURE_PAUSED || establishedAtMs < control) return false
        val committed = getPrefs(context).edit()
            .putString(KEY_BUSINESS_ID, businessId)
            .putString(KEY_BUSINESS_OWNER_UID, ownerUid)
            .putLong(KEY_SCOPE_ESTABLISHED_AT, establishedAtMs)
            .commit()
        Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_SAVE_RETURNED committed=$committed")
        return committed
    }

    /**
     * Returns the stored scope only when it is complete AND bound to [authUid].
     * Missing auth, missing business, incomplete scope or owner mismatch -> null.
     */
    fun getValidScope(context: Context, authUid: String?): BusinessScope? {
        if (authUid.isNullOrBlank()) {
            Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=AUTH_MISSING")
            return null
        }
        val control = captureControls(context).getLong(authUid, NO_TIMESTAMP)
        if (control == CAPTURE_PAUSED) return null
        val prefs = getPrefs(context)
        val businessId = prefs.getString(KEY_BUSINESS_ID, null)
        if (businessId.isNullOrBlank()) {
            Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=BUSINESS_MISSING")
            return null
        }
        val ownerUid = prefs.getString(KEY_BUSINESS_OWNER_UID, null)
        val establishedAtMs = prefs.getLong(KEY_SCOPE_ESTABLISHED_AT, NO_TIMESTAMP)
        if (ownerUid.isNullOrBlank() || establishedAtMs <= NO_TIMESTAMP || establishedAtMs < control) {
            Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=SCOPE_INCOMPLETE")
            return null
        }
        if (ownerUid != authUid) {
            Log.w("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=OWNER_MISMATCH")
            return null
        }
        Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=VALID")
        return BusinessScope(businessId, ownerUid, establishedAtMs)
    }

    /** businessId of the valid scope for [authUid], else null (fail closed). */
    fun getScopedBusinessId(context: Context, authUid: String?): String? =
        getValidScope(context, authUid)?.businessId

    /** Removes all three scope values in ONE commit. Returns the commit result. */
    fun clearBusinessScope(context: Context): Boolean {
        val committed = getPrefs(context).edit()
            .remove(KEY_BUSINESS_ID)
            .remove(KEY_BUSINESS_OWNER_UID)
            .remove(KEY_SCOPE_ESTABLISHED_AT)
            .commit()
        Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_CLEAR_RETURNED committed=$committed")
        return committed
    }

    /**
     * Legacy writer. Writes business_id WITHOUT an owner binding and removes any
     * previous owner/time, so the result is an incomplete scope that fails closed.
     */
    @Deprecated("G1: use setBusinessScope (uid-bound, atomic)")
    fun savePersistentBusinessId(context: Context, businessId: String) {
        val committed = getPrefs(context).edit()
            .putString(KEY_BUSINESS_ID, businessId)
            .remove(KEY_BUSINESS_OWNER_UID)
            .remove(KEY_SCOPE_ESTABLISHED_AT)
            .commit()
        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_REQUESTED legacy=true committed=$committed")
    }

    /** Legacy raw read with no owner check. Not used for capture, sync or UI scope. */
    @Deprecated("G1: use getValidScope / getScopedBusinessId")
    fun getPersistentBusinessId(context: Context): String? {
        val businessId = getPrefs(context).getString(KEY_BUSINESS_ID, null)
        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_READ present=${!businessId.isNullOrBlank()} legacy=true")
        return businessId
    }

    /** Legacy name kept for existing callers; clears the whole scope atomically. */
    fun clearPersistentBusinessId(context: Context): Boolean = clearBusinessScope(context)
}
