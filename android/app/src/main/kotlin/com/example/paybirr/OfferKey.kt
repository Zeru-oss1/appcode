package com.example.paybirr

import android.content.Context
import android.util.Base64
import android.util.Log
import java.security.SecureRandom

/**
 * O95 review finding 1 (owner 2026-11-20, option ሀ): a random secret that only the owner phone
 * holds. For a bank whose check code is part of its own reference (Awash: last 4 digits of the
 * Txn ID) the offer id is made WITH this secret (OfferPlanner.keyedOfferId), so an employee who
 * sees the offer id, the shop id and the paid time cannot recompute the reference — and so the
 * code — on his phone. Other banks keep their offer ids unchanged.
 *
 * Kept in the app's own private storage, like the payment database it belongs with (both are
 * removed together by uninstall / clear data). A damaged value is never silently replaced.
 * Never logged, never sent anywhere.
 */
object OfferKey {
    private const val TAG = "PaybirrOfferKey"
    private const val FILE = "paybirr_offer_key"
    private const val KEY = "offer_key_v1"
    private const val SIZE = 32

    /** [createdNow] = there was no key before this call (first use, or it was lost). */
    class Loaded(val bytes: ByteArray, val createdNow: Boolean)

    /** The key, created on first use; null when it cannot be read or saved (fail closed). */
    @Synchronized
    fun load(context: Context): Loaded? {
        return try {
            val prefs = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            val stored = prefs.getString(KEY, null)
            if (stored != null) {
                val bytes = Base64.decode(stored, Base64.NO_WRAP)
                if (bytes.size == SIZE) return Loaded(bytes, createdNow = false)
                Log.e(TAG, "OFFER_KEY_INVALID action=NOT_REPLACED")
                return null
            }
            val bytes = ByteArray(SIZE).also { SecureRandom().nextBytes(it) }
            val saved = prefs.edit().putString(KEY, Base64.encodeToString(bytes, Base64.NO_WRAP)).commit()
            if (!saved) {
                Log.e(TAG, "OFFER_KEY_SAVE_FAILED")
                return null
            }
            Log.i(TAG, "OFFER_KEY_CREATED")
            Loaded(bytes, createdNow = true)
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_KEY_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }
}
