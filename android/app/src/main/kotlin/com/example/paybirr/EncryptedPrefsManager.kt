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
    private const val SIM_LOCK_NOTICE_PREFS = "paybirr_sim_lock_notice"
    private const val KEY_SIM_CHANGED_PENDING = "sim_changed_pending"
    private val DEVICE_ID_REGEX = Regex("^[A-Za-z0-9_-]{16,64}$")
    private val memoryDeviceIds = HashMap<String, String>()
    private val captureWriteLock = Any()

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

    /**
     * PR 2: the SIM subscription ids registered for [uid] at OTP + PIN. null = none
     * registered (or unreadable/corrupt → treated as none, which pauses capture and
     * never signs out). Never logged, never synced.
     */
    fun getSimLockIds(context: Context, uid: String): Set<Int>? {
        if (uid.isBlank()) return null
        val raw = getPrefs(context).getString("$KEY_SIM_LOCK_IDS_PREFIX$uid", null) ?: return null
        if (raw.isEmpty()) return emptySet()
        val ids = HashSet<Int>()
        for (part in raw.split(',')) {
            ids.add(part.trim().toIntOrNull() ?: return null)
        }
        return ids
    }

    fun setSimLockIds(context: Context, uid: String, ids: Set<Int>): Boolean {
        if (uid.isBlank()) return false
        return getPrefs(context).edit()
            .putString("$KEY_SIM_LOCK_IDS_PREFIX$uid", ids.sorted().joinToString(","))
            .commit()
    }

    fun clearSimLockIds(context: Context, uid: String): Boolean {
        if (uid.isBlank()) return false
        return getPrefs(context).edit().remove("$KEY_SIM_LOCK_IDS_PREFIX$uid").commit()
    }

    /** Non-sensitive flag so Flutter shows "new SIM" guidance on LoginPage. */
    fun recordSimLockNotice(context: Context): Boolean = synchronized(captureWriteLock) {
        try {
            context.applicationContext.getSharedPreferences(SIM_LOCK_NOTICE_PREFS, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_SIM_CHANGED_PENDING, true).commit()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_NOTICE_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** Atomically reads and clears the pending "new SIM" notice. */
    fun consumeSimLockNotice(context: Context): Boolean = synchronized(captureWriteLock) {
        try {
            val prefs = context.applicationContext
                .getSharedPreferences(SIM_LOCK_NOTICE_PREFS, Context.MODE_PRIVATE)
            val pending = prefs.getBoolean(KEY_SIM_CHANGED_PENDING, false)
            if (pending) prefs.edit().remove(KEY_SIM_CHANGED_PENDING).commit()
            pending
        } catch (e: Exception) {
            Log.w(TAG, "SIM_NOTICE_CONSUME_FAILED error=${e.javaClass.simpleName}")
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
            val masterKey = MasterKey.Builder(context.applicationContext)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()

            EncryptedSharedPreferences.create(
                context.applicationContext,
                PREFS_FILE,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
            )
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
