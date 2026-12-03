package com.example.paybirr

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.Log
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestoreException

/**
 * FirestoreSyncManager — small shared helpers only.
 *
 * Task 6 part C (owner D1/D2, 2026-11-03): the immediate upload of every payment to
 * `businesses/{id}/paymentEvents` (with balance, payer name and a wrong `userUid`) was
 * removed (O3/O74/O27/O39/O68). Payments stay in native SQLite; employees receive a
 * matched payment only as an offer (OfferPublisher). firestore.rules now refuse every
 * paymentEvents create, so an old APK cannot upload either.
 */
object FirestoreSyncManager {
    private const val TAG = "FirestoreSyncManager"

    /** Fixed Firestore status code for logs — never the exception message. */
    fun firestoreCode(e: Throwable): String =
        (e as? FirebaseFirestoreException)?.code?.name ?: "NONE"

    /**
     * Explicit Pre-Flight Network Check using ConnectivityManager.
     */
    fun isOnline(context: Context): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        val activeNetwork = cm.activeNetwork ?: return false
        val capabilities = cm.getNetworkCapabilities(activeNetwork) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    /**
     * G1 / O12: true only when the signed-in FirebaseAuth uid equals [authUid] AND the
     * stored uid-bound scope for that uid still points at [businessId].
     * Any error -> false (fail closed). Logs fixed codes only.
     */
    fun isScopeCurrent(context: Context, businessId: String, authUid: String): Boolean {
        if (businessId.isBlank() || authUid.isBlank()) return false
        return try {
            val currentUid = FirebaseAuth.getInstance().currentUser?.uid
            if (currentUid.isNullOrBlank() || currentUid != authUid) {
                false
            } else {
                EncryptedPrefsManager.getScopedBusinessId(context, currentUid) == businessId &&
                    OwnerSimLock.isCaptureAllowed(context, currentUid)
            }
        } catch (e: Exception) {
            Log.w(TAG, "SYNC_SCOPE_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }
}
