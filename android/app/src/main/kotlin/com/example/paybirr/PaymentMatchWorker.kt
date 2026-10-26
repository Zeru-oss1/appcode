package com.example.paybirr

import android.content.Context
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.CancellationException
import java.util.concurrent.TimeUnit

/**
 * Task 6 part A — background matching on the owner's phone (matching only, no upload).
 *
 * - [scheduleNow]: after every captured payment, and whenever sync is scheduled.
 * - one delayed re-check: for payments whose request may still arrive (up to 2 min after
 *   the customer paid) and for a backlog larger than one run. Bounded — see
 *   PaymentMatchRunner.nextRunAt. Two overlapping runs are safe: SQLite refuses to give
 *   one request to two payments or to decide one row twice.
 * Cancelled together with sync on sign-out (FirestoreSyncWorker.cancel).
 */
class PaymentMatchWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    companion object {
        private const val TAG = "PaybirrMatchWorker"
        private const val WORK_NOW = "paybirr_payment_match_now"
        private const val WORK_LATER = "paybirr_payment_match_recheck"
        // Network/clock errors: WorkManager retries with backoff, then gives up until the
        // next payment or sync schedules matching again.
        private const val MAX_RETRY_ATTEMPTS = 4

        fun scheduleNow(context: Context) {
            // APPEND_OR_REPLACE: a run that is busy finishes first; nothing is dropped.
            enqueue(context, WORK_NOW, ExistingWorkPolicy.APPEND_OR_REPLACE, 0L)
        }

        private fun scheduleAt(context: Context, atMs: Long) {
            val delay = (atMs - System.currentTimeMillis()).coerceAtLeast(0L)
            // REPLACE: always the earliest needed time (nextRunAt picks it); never piles up.
            enqueue(context, WORK_LATER, ExistingWorkPolicy.REPLACE, delay)
        }

        private fun enqueue(context: Context, name: String, policy: ExistingWorkPolicy, delayMs: Long) {
            try {
                val request = OneTimeWorkRequestBuilder<PaymentMatchWorker>()
                    .setConstraints(
                        Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                    )
                    .setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
                    .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                    .build()
                WorkManager.getInstance(context).enqueueUniqueWork(name, policy, request)
            } catch (e: Exception) {
                Log.e(TAG, "MATCH_SCHEDULE_FAILED error=${e.javaClass.simpleName}")
            }
        }

        fun cancel(context: Context) {
            val wm = WorkManager.getInstance(context)
            wm.cancelUniqueWork(WORK_NOW)
            wm.cancelUniqueWork(WORK_LATER)
        }
    }

    override suspend fun doWork(): ListenableWorker.Result {
        return try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }
            // Same scope rule as sync (G1 / O12): only the signed-in owner's own shop.
            val authUid = FirebaseAuth.getInstance().currentUser?.uid
            if (authUid.isNullOrBlank()) return ListenableWorker.Result.success()
            val businessId = EncryptedPrefsManager.getScopedBusinessId(applicationContext, authUid)
            if (businessId.isNullOrBlank()) return ListenableWorker.Result.success()

            val sqliteDb = NativePaymentDatabase(applicationContext)
            // Rows due before this moment were picked by this run; anything due later is
            // still in the future relative to it, so it is always scheduled (review 2026-10-26).
            val startedAt = System.currentTimeMillis()
            val result: PaymentMatchRunner.RunResult
            val nextAt = try {
                result = PaymentMatchRunner.run(
                    applicationContext, FirebaseFirestore.getInstance(), sqliteDb, businessId, authUid,
                )
                // Match rechecks and part B1 publish retries share one schedule (earliest wins).
                val retryAt = listOfNotNull(
                    sqliteDb.nextRetryAt(businessId, authUid),
                    sqliteDb.nextOfferRetryAt(businessId, authUid),
                ).minOrNull()
                PaymentMatchRunner.nextRunAt(result, retryAt, startedAt)
            } finally {
                sqliteDb.close()
            }
            if (result.failed && runAttemptCount < MAX_RETRY_ATTEMPTS) {
                return ListenableWorker.Result.retry()
            }
            if (nextAt != null) scheduleAt(applicationContext, nextAt)
            ListenableWorker.Result.success()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_WORK_FAILED error=${e.javaClass.simpleName}")
            ListenableWorker.Result.success()
        }
    }
}
