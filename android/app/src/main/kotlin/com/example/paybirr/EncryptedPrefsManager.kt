package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * EncryptedSharedPreferences helper for secure storage of business_id.
 *
 * SIMPLIFIED V1 Architecture (Rule 26: Don't Overengineer):
 * - savePersistentBusinessId() called ONLY after server confirmation
 * - clearPersistentBusinessId() called ONLY on explicit user logout
 * - NO businessIdConfirmed flag (removed with rollback logic)
 */
object EncryptedPrefsManager {
    private const val TAG = "EncryptedPrefsManager"
    private const val PREFS_FILE = "paybirr_encrypted_prefs"
    private const val KEY_BUSINESS_ID = "business_id"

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

    fun savePersistentBusinessId(context: Context, businessId: String) {
        getPrefs(context).edit().putString(KEY_BUSINESS_ID, businessId).apply()
        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_REQUESTED")
    }

    fun getPersistentBusinessId(context: Context): String? {
        val businessId = getPrefs(context).getString(KEY_BUSINESS_ID, null)
        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_READ present=${!businessId.isNullOrBlank()}")
        return businessId
    }

    fun clearPersistentBusinessId(context: Context) {
        getPrefs(context).edit().remove(KEY_BUSINESS_ID).apply()
        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_CLEAR_REQUESTED")
    }
}
