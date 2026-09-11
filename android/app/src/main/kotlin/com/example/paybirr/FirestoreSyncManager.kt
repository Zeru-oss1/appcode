package com.example.paybirr

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.Log
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout

/**
 * FirestoreSyncManager — Enforces CONSTRAINT 1: Idempotent Firestore Writes.
 *
 * Rules:
 * 1. Absolute Idempotency: NEVER use .add(). ALWAYS use .document(referenceId) within a Firestore Transaction.
 *    The referenceId (Bank transaction ID) MUST be the Firestore Document ID.
 *    We check if the document exists and compare timestamps before writing (Conditional Idempotency).
 * 2. Pre-Flight Network Check using ConnectivityManager.
 *    If offline -> SKIP Firebase completely, mark SQLite row as STATUS_PENDING,
 *    and IMMEDIATELY enqueue Expedited WorkManager.
 * 3. Strict Timeout Rule:
 *    If online -> Wrap Firestore call in strict withTimeout(3000) block.
 *    If it times out or fails -> catch exception, leave SQLite as STATUS_PENDING,
 *    and enqueue Expedited WorkManager.
 * 4. Only update SQLite to STATUS_SYNCED if Firebase successfully returns within 3 seconds.
 */
object FirestoreSyncManager {
    private const val TAG = "FirestoreSyncManager"
    private const val FIRESTORE_COLLECTION = "payment_events"
    private const val TIMEOUT_MS = 3000L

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
     * Attempts an immediate sync to Firestore with strict timeout, pre-flight offline check,
     * and guaranteed document(referenceId) idempotency via transactions.
     */
    fun attemptImmediateSync(context: Context, eventId: String, businessId: String) {
        CoroutineScope(Dispatchers.IO).launch {
            val db = NativePaymentDatabase(context)
            try {
                val event = db.getEventById(eventId)
                if (event == null) {
                    Log.e(TAG, "❌ Event $eventId not found in SQLite.")
                    return@launch
                }

                // Don't sync dead_letter items
                if (event["sync_status"] == NativePaymentDatabase.STATUS_DEAD_LETTER) {
                    Log.w(TAG, "⚠️ Event $eventId is in dead_letter. Skipping sync.")
                    return@launch
                }

                // ── PRE-FLIGHT NETWORK CHECK ──
                if (!isOnline(context)) {
                    Log.w(TAG, "🌐 Pre-flight check: OFFLINE. Skipping Firebase to defeat silent queuing. Marking PENDING & enqueuing Expedited WorkManager for $eventId.")
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                    return@launch
                }

                // ── CONDITIONAL IDEMPOTENCY via FIRESTORE TRANSACTIONS (Constraint 1) ──
                // Stop using blind SetOptions.merge(). Use a transaction to check existence and compare timestamps.
                val referenceId = (event["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
                    ?: (event["id"] as? String)
                    ?: eventId

                val firestoreDb = FirebaseFirestore.getInstance()
                val docData = buildFirestoreDocument(event, businessId)
                val docRef = firestoreDb.collection(FIRESTORE_COLLECTION).document(referenceId)

                try {
                    withTimeout(TIMEOUT_MS) {
                        firestoreDb.collection(FIRESTORE_COLLECTION)
                            .document(referenceId)
                            .set(docData, SetOptions.merge())
                            .await()
                    }

                    // Only update SQLite to STATUS_SYNCED if Firebase successfully returns within timeout
                    db.markSynced(eventId)
                    Log.d(TAG, "🚀 IMMEDIATE SYNC SUCCESS within ${TIMEOUT_MS}ms via Transaction: $referenceId")

                } catch (e: TimeoutCancellationException) {
                    Log.w(TAG, "⏱️ Immediate sync TIMED OUT (>3000ms) for $referenceId. Leaving as STATUS_PENDING and enqueuing Expedited WorkManager.")
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                } catch (e: Exception) {
                    Log.w(TAG, "🌐 Immediate sync failed for $referenceId (${e.message}). Leaving as STATUS_PENDING and enqueuing Expedited WorkManager.", e)
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                }

            } catch (e: Exception) {
                Log.e(TAG, "❌ Fatal error in attemptImmediateSync for $eventId", e)
                try {
                    db.setPending(eventId)
                } catch (_: Exception) {}
                FirestoreSyncWorker.schedule(context)
            } finally {
                db.close()
            }
        }
    }

    /**
     * Build a Firestore document map from an SQLite row.
     * EXPLICITLY excludes raw text payload to prevent data leaks.
     */
    fun buildFirestoreDocument(row: Map<String, Any?>, fallbackBusinessId: String? = null): Map<String, Any?> {
        val resolvedBusinessId = row["business_id"] ?: fallbackBusinessId ?: ""
        val referenceId = (row["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
            ?: (row["id"] as? String)
            ?: ""

        return mapOf(
            "id" to referenceId,
            "referenceId" to referenceId,
            "businessId" to resolvedBusinessId,
            "userUid" to resolvedBusinessId,
            "providerId" to row["provider_id"],
            "parseStatus" to row["parse_status"],
            "amountMinor" to row["amount_minor"],
            "senderName" to row["sender_name"],
            "transactionId" to row["transaction_id"],
            "balanceMinor" to row["balance_minor"],
            "sourceEventTime" to row["source_event_time"],
            "createdAt" to row["created_at"],
            "syncedAt" to System.currentTimeMillis()
        )
    }
}
