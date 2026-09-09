package com.example.paybirr

import android.content.Context
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import com.google.firebase.FirebaseException
import kotlinx.coroutines.tasks.await
import java.util.concurrent.TimeUnit

/**
 * WorkManager Worker — OFFLINE RETRY ENGINE.
 *
 * This worker is ONLY for retrying events that failed to sync immediately
 * via FirestoreSyncManager (e.g. due to no network or user signed out).
 *
 * Rules:
 * - Network errors: Retry with exponential backoff. Do NOT dead-letter.
 * - Permanent errors (e.g. Permission Denied): Move to dead-letter after 1 attempt.
 */
class FirestoreSyncWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "PaybirrFirestoreWorker"
        private const val WORK_NAME = "paybirr_firestore_sync"
        private const val FIRESTORE_COLLECTION = "payment_events"

        fun schedule(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

            val request = OneTimeWorkRequestBuilder<FirestoreSyncWorker>()
                .setConstraints(constraints)
                .setBackoffCriteria(
                    BackoffPolicy.EXPONENTIAL,
                    OneTimeWorkRequestBuilder.MIN_BACKOFF_MILLIS,
                    TimeUnit.MILLISECONDS
                )
                .build()

            WorkManager.getInstance(context).enqueueUniqueWork(
                WORK_NAME,
                ExistingWorkPolicy.REPLACE, // Restart backoff if a new event arrives
                request,
            )

            Log.d(TAG, "📅 Offline retry engine scheduled via WorkManager")
        }
    }

    override suspend fun doWork(): Result {
        Log.d(TAG, "▶️ FirestoreSyncWorker started")

        return try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }

            val auth = FirebaseAuth.getInstance()
            if (auth.currentUser == null) {
                Log.w(TAG, "⚠️ User not signed in. WorkManager sleeping.")
                return Result.retry()
            }

            val db = FirebaseFirestore.getInstance()
            val sqliteDb = NativePaymentDatabase(applicationContext)

            val pending = sqliteDb.getPendingSync()
            Log.d(TAG, "📦 ${pending.size} events pending offline sync")

            var synced = 0
            var failedNetwork = 0
            var failedPermanent = 0

            for (event in pending) {
                val id = event["id"] as? String ?: continue

                try {
                    val docData = FirestoreSyncManager.buildFirestoreDocument(event)

                    db.collection(FIRESTORE_COLLECTION)
                        .document(id)
                        .set(docData, SetOptions.merge())
                        .await()

                    sqliteDb.markSynced(id)
                    synced++
                    Log.d(TAG, "✅ Offline Sync Success: $id")

                } catch (e: Exception) {
                    // Check if permanent error
                    val isPermanent = isPermanentFirebaseError(e)
                    
                    if (isPermanent) {
                        Log.e(TAG, "💀 Permanent sync error for $id: ${e.message}")
                        sqliteDb.incrementSyncAttempt(id, "Permanent Firebase Error: ${e.message}")
                        failedPermanent++
                    } else {
                        Log.w(TAG, "🌐 Network/Transient sync error for $id: ${e.message}")
                        sqliteDb.incrementSyncAttempt(id, null) // Keeps status 'pending' or 'syncing'
                        failedNetwork++
                    }
                }
            }

            sqliteDb.close()
            Log.d(TAG, "🏁 Offline Sync Run Complete: $synced synced, $failedNetwork network fails, $failedPermanent permanent fails")

            if (failedNetwork > 0) {
                // If there are network failures, retry with WorkManager backoff
                Result.retry()
            } else {
                Result.success()
            }

        } catch (e: Exception) {
            Log.e(TAG, "❌ FirestoreSyncWorker fatal error", e)
            Result.retry()
        }
    }

    private fun isPermanentFirebaseError(e: Exception): Boolean {
        // Simple heuristic: If it's permission denied or unauthenticated, it's permanent.
        val msg = e.message?.lowercase() ?: return false
        return msg.contains("permission_denied") || 
               msg.contains("unauthenticated") || 
               msg.contains("invalid_argument")
    }
}
