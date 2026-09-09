package com.example.paybirr

import android.content.Context
import android.util.Log
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

object FirestoreSyncManager {
    private const val TAG = "FirestoreSyncManager"
    private const val FIRESTORE_COLLECTION = "payment_events"

    /**
     * Attempts an immediate sync to Firestore.
     * Called directly from NotificationListenerService right after parsing.
     * Ensures real-time delivery if network is available.
     * If network fails or user isn't authenticated, delegates to WorkManager for offline retry.
     */
    fun attemptImmediateSync(context: Context, eventId: String) {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val auth = FirebaseAuth.getInstance()
                if (auth.currentUser == null) {
                    Log.w(TAG, "⚠️ User not signed in. Queuing event $eventId for later sync.")
                    FirestoreSyncWorker.schedule(context)
                    return@launch
                }

                val db = NativePaymentDatabase(context)
                val event = db.getEventById(eventId)
                
                if (event == null) {
                    Log.e(TAG, "❌ Event $eventId not found in SQLite.")
                    return@launch
                }
                
                // Don't sync dead_letter items
                if (event["sync_status"] == "dead_letter") {
                    Log.w(TAG, "⚠️ Event $eventId is in dead_letter. Skipping sync.")
                    return@launch
                }

                val firestoreDb = FirebaseFirestore.getInstance()
                val docData = buildFirestoreDocument(event)

                try {
                    firestoreDb.collection(FIRESTORE_COLLECTION)
                        .document(eventId)
                        .set(docData, SetOptions.merge())
                        .await() // Suspends until complete or throws on network failure

                    db.markSynced(eventId)
                    Log.d(TAG, "🚀 IMMEDIATE SYNC SUCCESS: $eventId")
                } catch (e: Exception) {
                    Log.w(TAG, "🌐 Immediate sync failed for $eventId (Network error?). Scheduling WorkManager.", e)
                    // Leave it as pending, WorkManager will pick it up
                    FirestoreSyncWorker.schedule(context)
                } finally {
                    db.close()
                }

            } catch (e: Exception) {
                Log.e(TAG, "❌ Fatal error in attemptImmediateSync", e)
                FirestoreSyncWorker.schedule(context)
            }
        }
    }

    /**
     * Build a Firestore document map from an SQLite row.
     */
    fun buildFirestoreDocument(row: Map<String, Any?>): Map<String, Any?> {
        return mapOf(
            "id" to row["id"],
            "providerId" to row["provider_id"],
            "parseStatus" to row["parse_status"],
            "amountMinor" to row["amount_minor"],
            "senderName" to row["sender_name"],
            "transactionId" to row["transaction_id"],
            "balanceMinor" to row["balance_minor"],
            "sourceEventTime" to row["source_event_time"],
            "notificationReceivedAt" to row["notification_received_at"],
            "createdAt" to row["created_at"],
            "syncedAt" to System.currentTimeMillis()
            // Raw payload intentionally EXCLUDED for privacy
        )
    }
}
