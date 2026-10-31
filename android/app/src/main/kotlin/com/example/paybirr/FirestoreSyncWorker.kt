package com.example.paybirr

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.SystemClock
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

        private const val SINGLE_WRITE_TIMEOUT_MS = 10000L // per-document write / existence check

        // Bounded retries (Fail Closed): when a budget is used up the run ends with
        // failure() and every unsent payment stays on the phone as `pending`. The next
        // enqueue (new payment, setBusinessId on login, manual trigger) starts a fresh
        // chain, because APPEND_OR_REPLACE drops a failed predecessor.
        private const val MAX_AUTH_RUN_ATTEMPTS = 3      // signed out / UNAUTHENTICATED
        private const val MAX_TRANSIENT_RUN_ATTEMPTS = 8 // network, timeout, unexpected error
        // WorkManager stops a worker after about 10 minutes; stop earlier and retry cleanly.
        private const val RUN_BUDGET_MS = 6L * 60L * 1000L

        // Fixed, non-identifying reasons stored with a `failed` row (dead_reason column).
        private const val REASON_INVALID_DATA = "SYNC_INVALID_DATA"
        private const val REASON_INVALID_PATH = "SYNC_INVALID_DOCUMENT_PATH"

        // Foreground notification shown while expedited work runs as a foreground
        // service (required on API < 31, and as WorkManager's general fallback).
        internal const val SYNC_NOTIFICATION_CHANNEL_ID = "paybirr_sync_channel"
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

            // APPEND_OR_REPLACE never stops a RUNNING worker: while earlier work is unfinished
            // (enqueued or running) the new request is appended behind it, so runs never
            // overlap. Only an earlier run that already FAILED or was CANCELLED is dropped and
            // the new request starts a fresh chain. (APPEND would fail every request appended
            // to a failed run; KEEP would discard a request made while a run is active.)
            WorkManager.getInstance(context).enqueueUniqueWork(
                WORK_NAME,
                ExistingWorkPolicy.APPEND_OR_REPLACE,
                request,
            )

            Log.i("PaybirrCaptureDiag", "SYNC_WORK_ENQUEUE_RETURNED")
            // Task 6 part A: whenever sync is scheduled (login, retries), let matching run too.
            PaymentMatchWorker.scheduleNow(context)
            Log.d(TAG, "📅 Expedited Batch Work scheduled (ExistingWorkPolicy.APPEND_OR_REPLACE, Backoff: 10s EXPONENTIAL)")
        }

        /**
         * G1 / O12: cancels queued/running sync work on full sign-out, account switch
         * or account deletion. A cancelled run releases its own `processing` locks in
         * doWork()'s finally, so every unsent row stays local as `pending`.
         * Nothing is deleted. The next valid binding schedules a new run explicitly.
         */
        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
            PaymentMatchWorker.cancel(context)
            Log.i("PaybirrCaptureDiag", "SYNC_WORK_CANCEL_REQUESTED")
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
        // Every retry path is bounded (Fail Closed): when its budget is used up the run
        // ends with failure(), the data stays, and the next enqueue starts a new chain.
        return try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }

            // Auth pre-check BEFORE any row is locked: without a signed-in user every
            // write is rejected. A short bounded retry covers a session that is still being
            // restored; a real sign-out ends the chain (failure) instead of polling.
            // setBusinessId (login flow) enqueues a new run afterwards.
            val authUid = FirebaseAuth.getInstance().currentUser?.uid
            if (authUid.isNullOrBlank()) {
                return retryBounded("AUTH_MISSING", MAX_AUTH_RUN_ATTEMPTS)
            }

            // G1 / O12: business_id only from the uid-bound scope of THIS uid.
            // Missing, incomplete or another owner's scope -> stop, keep rows local.
            val businessId = EncryptedPrefsManager.getScopedBusinessId(applicationContext, authUid)
            if (businessId.isNullOrBlank()) {
                Log.w(TAG, "WORKER_SCOPE_MISSING action=STOP_KEEP_LOCAL")
                return ListenableWorker.Result.failure()
            }

            val db = FirebaseFirestore.getInstance()
            val sqliteDb = NativePaymentDatabase(applicationContext)
            val lockedIds = mutableListOf<String>()
            try {
                syncPending(db, sqliteDb, businessId, authUid, lockedIds)
            } finally {
                // Only rows locked by THIS run that are still `processing` go back to
                // `pending` (success, retry, error or cancellation). Nothing is deleted.
                sqliteDb.releaseProcessingLocks(lockedIds)
                sqliteDb.close()
            }
        } catch (e: Exception) {
            Log.e(TAG, "WORKER_FATAL error=${e.javaClass.simpleName}")
            retryBounded("FATAL", MAX_TRANSIENT_RUN_ATTEMPTS)
        }
    }

    private enum class FailureKind { REJECTED, INVALID_DATA, AUTH, TRANSIENT }

    private enum class ServerPresence { EXISTS, ABSENT, UNKNOWN }

    /** One locked SQLite row ready to upload. */
    private class PendingDoc(
        val sqliteId: String,
        val docRef: DocumentReference,
        val docData: Map<String, Any?>,
    )

    /** Result of retrying a rejected batch one document at a time. */
    private class IsolationOutcome(
        val rejectedStillPending: Int,
        val stopWith: ListenableWorker.Result?,
    )

    /**
     * retry() while the run budget for [reason] lasts, then failure(). Never touches
     * data: unsent rows stay `pending` and the next enqueue starts a new chain.
     */
    private fun retryBounded(reason: String, maxRunAttempts: Int): ListenableWorker.Result {
        return if (runAttemptCount + 1 >= maxRunAttempts) {
            Log.w(TAG, "WORKER_RETRY_EXHAUSTED reason=$reason attempt=$runAttemptCount action=STOP_KEEP_PENDING")
            ListenableWorker.Result.failure()
        } else {
            Log.w(TAG, "WORKER_RETRY reason=$reason attempt=$runAttemptCount action=RETRY_KEEP_PENDING")
            ListenableWorker.Result.retry()
        }
    }

    private fun budgetExceeded(startedAt: Long): Boolean =
        SystemClock.elapsedRealtime() - startedAt > RUN_BUDGET_MS

    private suspend fun syncPending(
        db: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
        lockedIds: MutableList<String>,
    ): ListenableWorker.Result {
        val startedAt = SystemClock.elapsedRealtime()

        // Query SQLite and lock up to 490 rows (Constraint 4) of THIS business + uid only
        val pending = sqliteDb.getAndLockPendingSync(businessId, authUid, 490)
        pending.mapNotNullTo(lockedIds) { it["id"] as? String }
        Log.d(TAG, "WORKER_PENDING_LOCKED count=${pending.size}")
        if (pending.isEmpty()) return ListenableWorker.Result.success()

        var rejectedStillPending = 0

        // Process in chunks of up to 100 to stay well below the 500 op batch limit
        for (chunk in pending.chunked(MAX_TRANSACTION_CHUNK_SIZE)) {
            if (budgetExceeded(startedAt)) {
                Log.w(TAG, "WORKER_RUN_BUDGET_REACHED action=RETRY_KEEP_PENDING")
                return ListenableWorker.Result.retry()
            }

            // G1: stop at once if the owner signed out / switched during this run.
            // The finally in doWork() unlocks this run's rows back to `pending`.
            if (!FirestoreSyncManager.isScopeCurrent(applicationContext, businessId, authUid)) {
                Log.w(TAG, "WORKER_SCOPE_CHANGED action=STOP_KEEP_LOCAL")
                return ListenableWorker.Result.failure()
            }

            val docs = mutableListOf<PendingDoc>()
            for (event in chunk) {
                val sqliteId = event["id"] as? String ?: continue
                val referenceId = (event["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
                    ?: sqliteId
                // Rule 18: businesses/{businessId}/paymentEvents/{referenceId}, shared with
                // FirestoreSyncManager. An ID that is not a valid document path would make
                // every batch throw forever; that one row is set aside as `failed` (kept).
                val docRef = try {
                    FirestoreSyncManager.paymentEventDoc(db, businessId, referenceId)
                } catch (e: IllegalArgumentException) {
                    Log.w(TAG, "WORKER_INVALID_DOCUMENT_PATH action=MARK_FAILED_KEEP_LOCAL")
                    sqliteDb.markSyncFailed(sqliteId, REASON_INVALID_PATH)
                    continue
                }
                val docData = FirestoreSyncManager.buildFirestoreDocument(event, businessId)
                docs.add(PendingDoc(sqliteId, docRef, docData))
            }
            if (docs.isEmpty()) continue

            try {
                withTimeout(BATCH_TIMEOUT_MS) {
                    val batch = db.batch()
                    for (doc in docs) {
                        batch.set(doc.docRef, doc.docData, SetOptions.merge())
                    }
                    batch.commit().await()
                }
                for (doc in docs) {
                    sqliteDb.markSynced(doc.sqliteId)
                }
                Log.d(TAG, "WORKER_BATCH_SYNCED count=${docs.size}")
                continue
            } catch (e: Exception) {
                val kind = classifyFailure(e)
                Log.w(
                    TAG,
                    "WORKER_BATCH_COMMIT_FAILED kind=${kind.name} error=${e.javaClass.simpleName}" +
                        " code=${FirestoreSyncManager.firestoreCode(e)} count=${docs.size}"
                )
                when (kind) {
                    // Network / timeout / auth: nothing is counted against the payments.
                    FailureKind.AUTH -> return retryBounded("AUTH", MAX_AUTH_RUN_ATTEMPTS)
                    FailureKind.TRANSIENT -> return retryBounded("TRANSIENT", MAX_TRANSIENT_RUN_ATTEMPTS)
                    FailureKind.REJECTED, FailureKind.INVALID_DATA -> Unit // isolate below
                }
            }

            // A batch is all-or-nothing: one bad document blocks the whole chunk.
            // Retry this chunk one document at a time so valid payments still upload.
            if (!FirestoreSyncManager.isScopeCurrent(applicationContext, businessId, authUid)) {
                Log.w(TAG, "WORKER_SCOPE_CHANGED action=STOP_KEEP_LOCAL")
                return ListenableWorker.Result.failure()
            }
            val outcome = syncIndividually(sqliteDb, docs, startedAt)
            outcome.stopWith?.let { return it }
            rejectedStillPending += outcome.rejectedStillPending
        }

        return if (rejectedStillPending > 0) {
            Log.w(TAG, "WORKER_REJECTED_RETRY_SCHEDULED count=$rejectedStillPending")
            retryBounded("REJECTED_PENDING", MAX_TRANSIENT_RUN_ATTEMPTS)
        } else {
            Log.d(TAG, "🏁 Pending queue processed.")
            ListenableWorker.Result.success()
        }
    }

    private suspend fun syncIndividually(
        sqliteDb: NativePaymentDatabase,
        docs: List<PendingDoc>,
        startedAt: Long,
    ): IsolationOutcome {
        var synced = 0
        var alreadyOnServer = 0
        var rejectedStillPending = 0
        var rejectedFailed = 0
        var invalidData = 0

        fun summary(): String =
            "synced=$synced alreadyOnServer=$alreadyOnServer rejectedRetry=$rejectedStillPending" +
                " rejectedFailed=$rejectedFailed invalidData=$invalidData"

        for (doc in docs) {
            if (budgetExceeded(startedAt)) {
                Log.w(TAG, "WORKER_RUN_BUDGET_REACHED ${summary()} action=RETRY_KEEP_PENDING")
                return IsolationOutcome(rejectedStillPending, ListenableWorker.Result.retry())
            }

            var failure: FailureKind? = null
            var failureCode = "NONE"
            try {
                withTimeout(SINGLE_WRITE_TIMEOUT_MS) {
                    doc.docRef.set(doc.docData, SetOptions.merge()).await()
                }
            } catch (e: Exception) {
                val kind = classifyFailure(e)
                failure = kind
                failureCode = FirestoreSyncManager.firestoreCode(e)
                if (kind != FailureKind.REJECTED) {
                    Log.w(
                        TAG,
                        "WORKER_SINGLE_WRITE_FAILED kind=${kind.name} error=${e.javaClass.simpleName}" +
                            " code=$failureCode"
                    )
                }
            }

            when (failure) {
                null -> {
                    sqliteDb.markSynced(doc.sqliteId)
                    synced++
                }
                FailureKind.REJECTED -> when (checkServerPresence(doc.docRef)) {
                    // Rules allow create only (update: false), so a document that already
                    // exists on the server (e.g. an earlier write acknowledged late) is
                    // rejected too. It is in the cloud: mark it synced.
                    ServerPresence.EXISTS -> {
                        sqliteDb.markSynced(doc.sqliteId)
                        alreadyOnServer++
                    }
                    // Genuine rejection (amount outside the rules range, not the business
                    // owner, daily limit ...). Count the attempt; after the retry limit the
                    // row becomes `failed` and stays on the phone. Never deleted.
                    ServerPresence.ABSENT -> {
                        sqliteDb.incrementSyncAttempt(doc.sqliteId, null)
                        val status = sqliteDb.getEventById(doc.sqliteId)?.get("sync_status")
                        if (status == NativePaymentDatabase.STATUS_PENDING) rejectedStillPending++ else rejectedFailed++
                    }
                    // Offline / timeout during the check proves nothing: do not count it.
                    ServerPresence.UNKNOWN -> {
                        Log.w(TAG, "WORKER_ISOLATION_STOPPED ${summary()} reason=EXISTENCE_UNKNOWN action=RETRY_KEEP_PENDING")
                        return IsolationOutcome(
                            rejectedStillPending,
                            retryBounded("EXISTENCE_UNKNOWN", MAX_TRANSIENT_RUN_ATTEMPTS),
                        )
                    }
                }
                FailureKind.INVALID_DATA -> {
                    // The document itself is malformed (a code/data defect, not network or
                    // rules): retrying cannot fix it. Kept on the phone as `failed` with a
                    // fixed reason, reported separately from PERMISSION_DENIED.
                    Log.e(TAG, "WORKER_INVALID_DATA code=$failureCode action=MARK_FAILED_KEEP_LOCAL")
                    sqliteDb.markSyncFailed(doc.sqliteId, REASON_INVALID_DATA)
                    invalidData++
                }
                FailureKind.AUTH -> {
                    Log.w(TAG, "WORKER_ISOLATION_STOPPED ${summary()} reason=AUTH action=RETRY_KEEP_PENDING")
                    return IsolationOutcome(rejectedStillPending, retryBounded("AUTH", MAX_AUTH_RUN_ATTEMPTS))
                }
                FailureKind.TRANSIENT -> {
                    Log.w(TAG, "WORKER_ISOLATION_STOPPED ${summary()} reason=TRANSIENT action=RETRY_KEEP_PENDING")
                    return IsolationOutcome(
                        rejectedStillPending,
                        retryBounded("TRANSIENT", MAX_TRANSIENT_RUN_ATTEMPTS),
                    )
                }
            }
        }

        Log.w(TAG, "WORKER_ISOLATION_RESULT ${summary()}")
        return IsolationOutcome(rejectedStillPending, null)
    }

    /**
     * Server-side existence of a rejected document.
     * firestore.rules gives the owner `read` on paymentEvents with the SAME
     * isBusinessOwner() check that `create` uses, so a denied read means the create was
     * denied for ownership as well -> ABSENT (a genuine rejection, counted).
     * Any other error (offline, timeout, unavailable) proves nothing -> UNKNOWN (not
     * counted; the run stops and retries later). Errors are never read as "absent".
     */
    private suspend fun checkServerPresence(docRef: DocumentReference): ServerPresence {
        return try {
            val exists = withTimeout(SINGLE_WRITE_TIMEOUT_MS) {
                docRef.get(Source.SERVER).await().exists()
            }
            if (exists) ServerPresence.EXISTS else ServerPresence.ABSENT
        } catch (e: Exception) {
            Log.w(
                TAG,
                "WORKER_EXISTENCE_CHECK_FAILED error=${e.javaClass.simpleName}" +
                    " code=${FirestoreSyncManager.firestoreCode(e)}"
            )
            if ((e as? FirebaseFirestoreException)?.code == FirebaseFirestoreException.Code.PERMISSION_DENIED) {
                ServerPresence.ABSENT
            } else {
                ServerPresence.UNKNOWN
            }
        }
    }

    /**
     * Classified by exception type / Firestore status CODE, never by message text
     * (message matching was fragile and used to trigger the removed self-destruct).
     *   REJECTED     - PERMISSION_DENIED: rules refused this document
     *   INVALID_DATA - INVALID_ARGUMENT from the server, or IllegalArgumentException from
     *                  the SDK's client-side validation: the document itself is malformed
     *   AUTH         - UNAUTHENTICATED: no valid sign-in; payments stay pending
     *   TRANSIENT    - network, timeout, unavailable, cancellation, anything else
     */
    private fun classifyFailure(e: Exception): FailureKind {
        if (e is IllegalArgumentException) return FailureKind.INVALID_DATA
        return when ((e as? FirebaseFirestoreException)?.code) {
            FirebaseFirestoreException.Code.PERMISSION_DENIED -> FailureKind.REJECTED
            FirebaseFirestoreException.Code.INVALID_ARGUMENT -> FailureKind.INVALID_DATA
            FirebaseFirestoreException.Code.UNAUTHENTICATED -> FailureKind.AUTH
            else -> FailureKind.TRANSIENT
        }
    }
}
