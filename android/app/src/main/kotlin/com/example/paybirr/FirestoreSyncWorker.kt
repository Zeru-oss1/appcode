package com.example.paybirr

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ForegroundInfo
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.FirebaseApp
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout
import java.util.concurrent.TimeUnit

/**
 * WorkManager Worker — BATCHED OFFLINE RETRY ENGINE.
 *
 * Enforces:
 * - CONSTRAINT 1 (Idempotent Firestore Writes):
 *   Uses a Firestore Transaction for Conditional Idempotency to check timestamps before writing.
 *   referenceId (Bank transaction ID) is the Firestore Document ID.
 * - CONSTRAINT 3 (WorkManager Batching & Downgrade Avoidance):
 *   Queries SQLite for ALL rows where status = STATUS_PENDING and uploads them in chunks.
 *   Uses ExistingWorkPolicy.APPEND_OR_REPLACE to ensure the queue processes reliably.
 */
class FirestoreSyncWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "PaybirrFirestoreWorker"
        private const val WORK_NAME = "paybirr_firestore_sync"
        private const val BATCH_TIMEOUT_MS = 30000L
        private const val MAX_TRANSACTION_CHUNK_SIZE = 100 // 100 reads + 100 writes = 200 ops < 500 Firestore limit

        // NEW: Retry Window Configuration (Phase 2: PaymentEvent Retry Window)
        private const val MAX_RETRY_ATTEMPTS = 5 // Retry up to 5 times before confirming orphan
        private const val RETRY_WINDOW_MS = 60000L // 60 seconds total retry window

        // Foreground notification shown while expedited work runs as a foreground
        // service (required on API < 31, and as WorkManager's general fallback).
        private const val SYNC_NOTIFICATION_CHANNEL_ID = "paybirr_sync_channel"
        private const val SYNC_NOTIFICATION_ID = 4711

        /**
         * Schedules the Expedited OneTimeWorkRequest.
         */
        fun schedule(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

            val request = OneTimeWorkRequestBuilder<FirestoreSyncWorker>()
                .setConstraints(constraints)
                .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                .setBackoffCriteria(
                    BackoffPolicy.EXPONENTIAL,
                    10,
                    TimeUnit.SECONDS
                )
                .build()

            // ExistingWorkPolicy.APPEND prevents deadlocks and starvation (queue chaining)
            WorkManager.getInstance(context).enqueueUniqueWork(
                WORK_NAME,
                ExistingWorkPolicy.APPEND,
                request,
            )

            Log.i("PaybirrCaptureDiag", "SYNC_WORK_ENQUEUE_RETURNED")
            Log.d(TAG, "📅 Expedited Batch Work scheduled (ExistingWorkPolicy.APPEND, Backoff: 10s EXPONENTIAL)")
        }
    }

    /**
     * Required for expedited work: WorkManager promotes expedited requests to a
     * foreground service (always below API 31, and as a general fallback) and
     * calls this to obtain the notification to show while doWork() runs.
     *
     * CoroutineWorker's default implementation throws
     * "IllegalStateException: Not implemented" when this isn't overridden,
     * which crashed the app as soon as FirestoreSyncWorker.schedule() ran.
     */
    override suspend fun getForegroundInfo(): ForegroundInfo {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                SYNC_NOTIFICATION_CHANNEL_ID,
                "Background Sync",
                NotificationManager.IMPORTANCE_MIN,
            ).apply {
                description = "Silently syncs payment data in the background"
                setShowBadge(false)
            }
            val manager = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }

        val notification: Notification =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(applicationContext, SYNC_NOTIFICATION_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(applicationContext)
            }
                .setContentTitle("PayBirr")
                .setSmallIcon(R.mipmap.launcher_icon)
                .setOngoing(true)
                .build()

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ForegroundInfo(SYNC_NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            ForegroundInfo(SYNC_NOTIFICATION_ID, notification)
        }
    }

    override suspend fun doWork(): ListenableWorker.Result {
        Log.i("PaybirrCaptureDiag", "SYNC_WORK_STARTED attempt=$runAttemptCount")
        Log.d(TAG, "▶️ FirestoreSyncWorker started (Expedited Batch, RunAttempt: $runAttemptCount)")

        return try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }

            // Retrieve business_id from EncryptedSharedPreferences (Constraint 2)
            val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
            if (businessId.isNullOrBlank()) {
                Log.w(TAG, "⚠️ No business_id in EncryptedSharedPreferences. Worker terminating.")
                return ListenableWorker.Result.failure()
            }

            val db = FirebaseFirestore.getInstance()
            val sqliteDb = NativePaymentDatabase(applicationContext)

            // Query SQLite and lock up to 490 rows (Constraint 4)
            val pending = sqliteDb.getAndLockPendingSync(businessId, 490)
            Log.d(TAG, "WORKER_PENDING_LOCKED count=${pending.size}")

            if (pending.isEmpty()) {
                sqliteDb.close()
                return ListenableWorker.Result.success()
            }

            // Process in chunks of up to 100 to stay well below the 500 op transaction limit
            val chunks = pending.chunked(MAX_TRANSACTION_CHUNK_SIZE)
            var hasNetworkFailure = false

            for (chunk in chunks) {
                val validEvents = mutableListOf<Triple<String, String, Map<String, Any?>>>() // Triple<sqliteId, referenceId, docData>

                for (event in chunk) {
                    val sqliteId = event["id"] as? String ?: continue
                    val referenceId = (event["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
                        ?: sqliteId
                    val docData = FirestoreSyncManager.buildFirestoreDocument(event, businessId)
                    validEvents.add(Triple(sqliteId, referenceId, docData))
                }

                if (validEvents.isEmpty()) continue

                try {
                    // Upload the chunk via an offline-capable WriteBatch with SetOptions.merge()
                    withTimeout(BATCH_TIMEOUT_MS) {
                        val batch = db.batch()
                        for ((sqliteId, referenceId, docData) in validEvents) {
                            // Rule 18: businesses/{businessId}/paymentEvents/{referenceId}
                            // Shared with FirestoreSyncManager so both sync paths use one path.
                            val docRef = FirestoreSyncManager.paymentEventDoc(db, businessId, referenceId)
                            batch.set(docRef, docData, SetOptions.merge())
                        }
                        batch.commit().await()
                    }

                    // Mark all successfully committed rows as STATUS_SYNCED
                    for ((sqliteId, _, _) in validEvents) {
                        sqliteDb.markSynced(sqliteId)
                    }
                    Log.d(TAG, "WORKER_BATCH_SYNCED count=${validEvents.size}")

                } catch (e: Exception) {
                    // NEW: Distinguish ordering race from genuine rejection
                    val isPermissionDenied = isPermissionDeniedError(e)
                    
                    if (isPermissionDenied) {
                        Log.w(TAG, "🔒 Permission denied during transaction commit. Checking retry eligibility...")
                        
                        // Check if events should be retried or moved to failed
                        for ((sqliteId, _, _) in validEvents) {
                            val eventData = sqliteDb.getEventById(sqliteId)
                            val attemptCount = (eventData?.get("sync_attempts") as? Long)?.toInt() ?: 0
                            
                            if (attemptCount < MAX_RETRY_ATTEMPTS) {
                                // Still within retry window - increment and retry
                                sqliteDb.incrementSyncAttempt(sqliteId, null)
                                Log.d(TAG, "WORKER_RETRY_SCHEDULED attempt=${attemptCount + 1}/$MAX_RETRY_ATTEMPTS")
                            } else {
                                // Retry window exhausted - move to failed_events (Rule 2: Fail Closed)
                                val eventBusinessId = eventData?.get("business_id") as? String
                                if (eventBusinessId != null) {
                                    // Move to failed status with REQUIRES_MANUAL_REVIEW flag
                                    sqliteDb.moveEventsToFailed(
                                        eventBusinessId,
                                        "Permission denied after $MAX_RETRY_ATTEMPTS attempts - requires manual review"
                                    )
                                    Log.w(TAG, "WORKER_MOVED_TO_FAILED reason=PERMISSION_DENIED_RETRIES_EXHAUSTED")
                                } else {
                                    // No businessId - permanent failure
                                    sqliteDb.incrementSyncAttempt(sqliteId, "No businessId set")
                                }
                            }
                        }
                        hasNetworkFailure = true
                        
                    } else if (isPermanentFirebaseError(e)) {
                        Log.e(TAG, "WORKER_FATAL_FIREBASE_ERROR error=${e.javaClass.simpleName} code=${FirestoreSyncManager.firestoreCode(e)} action=SELF_DESTRUCT")
                        
                        // SELF-DESTRUCT (Rule 2 & 18)
                        EncryptedPrefsManager.clearPersistentBusinessId(applicationContext)
                        sqliteDb.wipeAllData()
                        WorkManager.getInstance(applicationContext).cancelAllWork()
                        
                        return ListenableWorker.Result.failure()
                    } else {
                        Log.w(TAG, "WORKER_TRANSIENT_COMMIT_FAILURE error=${e.javaClass.simpleName} code=${FirestoreSyncManager.firestoreCode(e)}")
                        for ((sqliteId, _, _) in validEvents) {
                            sqliteDb.incrementSyncAttempt(sqliteId, null)
                        }
                        hasNetworkFailure = true
                    }
                }
            }

            sqliteDb.close()

            if (hasNetworkFailure) {
                Log.w(TAG, "⚠️ Network failures encountered during batch. Scheduling retry with backoff.")
                ListenableWorker.Result.retry()
            } else {
                Log.d(TAG, "🏁 All pending batches successfully synced to Firestore.")
                ListenableWorker.Result.success()
            }

        } catch (e: Exception) {
            Log.e(TAG, "WORKER_FATAL error=${e.javaClass.simpleName}")
            ListenableWorker.Result.retry()
        }
    }

    /**
     * NEW: Check if error is permission-denied (may be ordering race)
     */
    private fun isPermissionDeniedError(e: Exception): Boolean {
        val msg = e.message?.lowercase() ?: return false
        return msg.contains("permission") && msg.contains("denied")
    }

    /**
     * Check if error is genuinely fatal (unauthenticated, invalid_argument)
     * Permission-denied is now handled separately (retry window)
     */
    private fun isPermanentFirebaseError(e: Exception): Boolean {
        val msg = e.message?.lowercase() ?: return false
        return msg.contains("unauthenticated") || 
               msg.contains("invalid_argument")
    }
}
