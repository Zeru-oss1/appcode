package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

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
        val prefs = getPrefs(context)
        val businessId = prefs.getString(KEY_BUSINESS_ID, null)
        if (businessId.isNullOrBlank()) {
            Log.i("PaybirrCaptureDiag", "IDENTITY_SCOPE_READ result=BUSINESS_MISSING")
            return null
        }
        val ownerUid = prefs.getString(KEY_BUSINESS_OWNER_UID, null)
        val establishedAtMs = prefs.getLong(KEY_SCOPE_ESTABLISHED_AT, NO_TIMESTAMP)
        if (ownerUid.isNullOrBlank() || establishedAtMs <= NO_TIMESTAMP) {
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
