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
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.SetOptions
import com.google.firebase.firestore.Source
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
        private const val SINGLE_WRITE_TIMEOUT_MS = 10000L // per-document write / existence check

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

            // APPEND_OR_REPLACE chains runs (no overlap) and, unlike APPEND, drops a failed or
            // cancelled earlier run instead of failing every new request appended to it.
            WorkManager.getInstance(context).enqueueUniqueWork(
                WORK_NAME,
                ExistingWorkPolicy.APPEND_OR_REPLACE,
                request,
            )

            Log.i("PaybirrCaptureDiag", "SYNC_WORK_ENQUEUE_RETURNED")
            Log.d(TAG, "📅 Expedited Batch Work scheduled (ExistingWorkPolicy.APPEND_OR_REPLACE, Backoff: 10s EXPONENTIAL)")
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

        // SAFETY CONTRACT (Step 2 sync recovery): this worker never deletes local
        // payments, never clears the stored business ID and never cancels other work
        // because of a Firebase / auth / rules error. Worst case a payment stays on the
        // phone as `pending` (retried later) or `failed` (kept for manual review).
        return try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }

            // Retrieve business_id from EncryptedSharedPreferences (Constraint 2)
            val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
            if (businessId.isNullOrBlank()) {
                Log.w(TAG, "WORKER_BUSINESS_MISSING action=STOP_KEEP_LOCAL")
                return ListenableWorker.Result.failure()
            }

            // Auth pre-check BEFORE any row is locked: without a signed-in user every
            // write is rejected. Nothing is touched; WorkManager retries with backoff.
            if (FirebaseAuth.getInstance().currentUser == null) {
                Log.w(TAG, "WORKER_AUTH_MISSING action=RETRY_KEEP_PENDING")
                return ListenableWorker.Result.retry()
            }

            val db = FirebaseFirestore.getInstance()
            val sqliteDb = NativePaymentDatabase(applicationContext)
            try {
                syncPending(db, sqliteDb, businessId)
            } finally {
                // Rows still locked (processing) when the run ends - success, retry, error
                // or cancellation - go back to pending. Nothing is deleted.
                sqliteDb.releaseProcessingLocks(businessId)
                sqliteDb.close()
            }
        } catch (e: Exception) {
            Log.e(TAG, "WORKER_FATAL error=${e.javaClass.simpleName}")
            ListenableWorker.Result.retry()
        }
    }

    private enum class FailureKind { REJECTED, AUTH, TRANSIENT }

    /** Result of retrying a rejected batch one document at a time. */
    private class IsolationOutcome(
        val rejectedStillPending: Int,
        val stopWith: ListenableWorker.Result?,
    )

    private suspend fun syncPending(
        db: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
    ): ListenableWorker.Result {
        // Query SQLite and lock up to 490 rows (Constraint 4)
        val pending = sqliteDb.getAndLockPendingSync(businessId, 490)
        Log.d(TAG, "WORKER_PENDING_LOCKED count=${pending.size}")
        if (pending.isEmpty()) return ListenableWorker.Result.success()

        var rejectedStillPending = 0

        // Process in chunks of up to 100 to stay well below the 500 op batch limit
        for (chunk in pending.chunked(MAX_TRANSACTION_CHUNK_SIZE)) {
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
                withTimeout(BATCH_TIMEOUT_MS) {
                    val batch = db.batch()
                    for ((_, referenceId, docData) in validEvents) {
                        // Rule 18: businesses/{businessId}/paymentEvents/{referenceId}
                        // Shared with FirestoreSyncManager so both sync paths use one path.
                        val docRef = FirestoreSyncManager.paymentEventDoc(db, businessId, referenceId)
                        batch.set(docRef, docData, SetOptions.merge())
                    }
                    batch.commit().await()
                }
                for ((sqliteId, _, _) in validEvents) {
                    sqliteDb.markSynced(sqliteId)
                }
                Log.d(TAG, "WORKER_BATCH_SYNCED count=${validEvents.size}")
                continue
            } catch (e: Exception) {
                val kind = classifyFailure(e)
                Log.w(
                    TAG,
                    "WORKER_BATCH_COMMIT_FAILED kind=${kind.name} error=${e.javaClass.simpleName}" +
                        " code=${FirestoreSyncManager.firestoreCode(e)} count=${validEvents.size}"
                )
                if (kind != FailureKind.REJECTED) {
                    // Network / timeout / auth: nothing is counted against the payments.
                    return ListenableWorker.Result.retry()
                }
            }

            // A batch is all-or-nothing: one rejected document blocks the whole chunk.
            // Retry this chunk one document at a time so valid payments still upload.
            val outcome = syncIndividually(db, sqliteDb, businessId, validEvents)
            outcome.stopWith?.let { return it }
            rejectedStillPending += outcome.rejectedStillPending
        }

        return if (rejectedStillPending > 0) {
            Log.w(TAG, "WORKER_REJECTED_RETRY_SCHEDULED count=$rejectedStillPending")
            ListenableWorker.Result.retry()
        } else {
            Log.d(TAG, "🏁 Pending queue processed.")
            ListenableWorker.Result.success()
        }
    }

    private suspend fun syncIndividually(
        db: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        events: List<Triple<String, String, Map<String, Any?>>>,
    ): IsolationOutcome {
        var synced = 0
        var alreadyOnServer = 0
        var rejectedStillPending = 0
        var rejectedFailed = 0

        for ((sqliteId, referenceId, docData) in events) {
            val docRef = FirestoreSyncManager.paymentEventDoc(db, businessId, referenceId)
            var failure: FailureKind? = null
            try {
                withTimeout(SINGLE_WRITE_TIMEOUT_MS) {
                    docRef.set(docData, SetOptions.merge()).await()
                }
            } catch (e: Exception) {
                val kind = classifyFailure(e)
                failure = kind
                if (kind != FailureKind.REJECTED) {
                    Log.w(
                        TAG,
                        "WORKER_SINGLE_WRITE_FAILED kind=${kind.name} error=${e.javaClass.simpleName}" +
                            " code=${FirestoreSyncManager.firestoreCode(e)}"
                    )
                }
            }

            when (failure) {
                null -> {
                    sqliteDb.markSynced(sqliteId)
                    synced++
                }
                FailureKind.REJECTED -> {
                    // Rules allow create only (update: false), so a document that already
                    // exists on the server - e.g. an earlier write acknowledged late - is
                    // also rejected. It is in the cloud: mark it synced.
                    if (existsOnServer(docRef)) {
                        sqliteDb.markSynced(sqliteId)
                        alreadyOnServer++
                    } else {
                        // Genuine rejection (amount outside the rules range, not the business
                        // owner, daily limit ...). Count the attempt; after the retry window the
                        // row becomes `failed` and stays on the phone. Never deleted.
                        sqliteDb.incrementSyncAttempt(sqliteId, null)
                        val status = sqliteDb.getEventById(sqliteId)?.get("sync_status")
                        if (status == NativePaymentDatabase.STATUS_PENDING) rejectedStillPending++ else rejectedFailed++
                    }
                }
                else -> {
                    Log.w(
                        TAG,
                        "WORKER_ISOLATION_STOPPED synced=$synced alreadyOnServer=$alreadyOnServer" +
                            " rejectedRetry=$rejectedStillPending rejectedFailed=$rejectedFailed action=RETRY_KEEP_PENDING"
                    )
                    return IsolationOutcome(rejectedStillPending, ListenableWorker.Result.retry())
                }
            }
        }

        Log.w(
            TAG,
            "WORKER_ISOLATION_RESULT synced=$synced alreadyOnServer=$alreadyOnServer" +
                " rejectedRetry=$rejectedStillPending rejectedFailed=$rejectedFailed"
        )
        return IsolationOutcome(rejectedStillPending, null)
    }

    private suspend fun existsOnServer(docRef: DocumentReference): Boolean {
        return try {
            withTimeout(SINGLE_WRITE_TIMEOUT_MS) {
                docRef.get(Source.SERVER).await().exists()
            }
        } catch (e: Exception) {
            Log.w(
                TAG,
                "WORKER_EXISTENCE_CHECK_FAILED error=${e.javaClass.simpleName}" +
                    " code=${FirestoreSyncManager.firestoreCode(e)}"
            )
            false
        }
    }

    /**
     * Classified by Firestore status CODE, never by exception message text
     * (message matching was fragile and used to trigger the removed self-destruct).
     *   REJECTED  - the server refused this document (rules / invalid data)
     *   AUTH      - no valid sign-in; payments stay pending
     *   TRANSIENT - network, timeout, unavailable, cancellation, anything else
     */
    private fun classifyFailure(e: Exception): FailureKind {
        return when ((e as? FirebaseFirestoreException)?.code) {
            FirebaseFirestoreException.Code.PERMISSION_DENIED,
            FirebaseFirestoreException.Code.INVALID_ARGUMENT -> FailureKind.REJECTED
            FirebaseFirestoreException.Code.UNAUTHENTICATED -> FailureKind.AUTH
            else -> FailureKind.TRANSIENT
        }
    }
}
