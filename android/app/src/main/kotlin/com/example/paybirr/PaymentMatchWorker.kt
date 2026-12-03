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
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import java.util.concurrent.TimeUnit

/**
 * Task 6 part A — background matching on the owner's phone (matching only, no upload).
 *
 * - [scheduleNow]: after every captured payment, and whenever sync is scheduled. Expedited
 *   (delay fix F1, owner 2026-10-27): the customer is waiting at the counter.
 * - re-checks: for payments whose request may still arrive (2 s … 135 s after the customer
 *   paid, F2/P4; steps ≤ 5 s away are awaited inside the run) and for a backlog larger than
 *   one run. Bounded — see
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

        // Shown only while expedited work runs as a foreground service (Android 11 and lower):
        // the sync worker's silent channel, its own id so the two never replace each other.
        private const val MATCH_NOTIFICATION_ID = 4712

        // P4 (owner 2026-10-29): WorkManager does not keep delays of a few seconds on many
        // phones (observed ~10 s), so a recheck due within SHORT_WAIT_MS is awaited inside this
        // run. Bounded by LOOP_BUDGET_MS (covers the 3…30 s steps); longer waits use WorkManager.
        private const val SHORT_WAIT_MS = 5_000L
        private const val LOOP_BUDGET_MS = 35_000L
        private const val MIN_LOOP_DELAY_MS = 300L

        // Owner 2026-11-01 (§7l): a network failure is retried at once twice (2 s, 4 s) inside
        // this run before WorkManager's backoff; afterwards every 60 s while payments wait.
        private val QUICK_RETRY_MS = longArrayOf(2_000L, 4_000L)
        private const val WAITING_RECHECK_MS = 60_000L

        fun scheduleNow(context: Context) {
            // APPEND_OR_REPLACE: a run that is busy finishes first; nothing is dropped.
            enqueue(context, WORK_NOW, ExistingWorkPolicy.APPEND_OR_REPLACE, 0L, expedited = true)
        }

        private fun scheduleAt(context: Context, atMs: Long) {
            val delay = (atMs - System.currentTimeMillis()).coerceAtLeast(0L)
            // REPLACE: always the earliest needed time (nextRunAt picks it); never piles up.
            enqueue(context, WORK_LATER, ExistingWorkPolicy.REPLACE, delay)
        }

        private fun enqueue(
            context: Context,
            name: String,
            policy: ExistingWorkPolicy,
            delayMs: Long,
            expedited: Boolean = false,
        ) {
            try {
                val builder = OneTimeWorkRequestBuilder<PaymentMatchWorker>()
                    .setConstraints(
                        Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                    )
                    .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                // WorkManager rejects a delayed expedited request, so only an immediate run is
                // expedited. Out of quota → it runs as normal work, never dropped.
                if (expedited && delayMs <= 0L) {
                    builder.setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                } else {
                    builder.setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
                }
                WorkManager.getInstance(context).enqueueUniqueWork(name, policy, builder.build())
            } catch (e: Exception) {
                Log.e(TAG, "MATCH_SCHEDULE_FAILED error=${e.javaClass.simpleName}")
            }
        }

        fun cancel(context: Context) {
            val wm = WorkManager.getInstance(context)
            wm.cancelUniqueWork(WORK_NOW)
            wm.cancelUniqueWork(WORK_LATER)
            MatchKick.stopAll(context)
        }

        /**
         * After an in-process run (MatchKick): the same follow-up schedule a worker run would
         * set (request rechecks, publish retries; earliest wins). While payments still wait
         * after a network failure, check again in [WAITING_RECHECK_MS] (the worker only starts
         * when Android sees a network, so no wake-ups without one; bounded by the window).
         */
        fun scheduleFollowUp(
            context: Context,
            sqliteDb: NativePaymentDatabase,
            businessId: String,
            authUid: String,
            result: PaymentMatchRunner.RunResult,
            startedAt: Long,
        ) {
            try {
                // C7: during a quota pause the only follow-up is one run at its end.
                val pausedMs = QuotaPause.remainingMs(SystemClock.elapsedRealtime())
                if (pausedMs > 0L) {
                    scheduleAt(context, System.currentTimeMillis() + pausedMs)
                    return
                }
                val retryAt = listOfNotNull(
                    sqliteDb.nextRetryAt(businessId, authUid),
                    sqliteDb.nextOfferRetryAt(businessId, authUid),
                ).minOrNull()
                var nextAt = PaymentMatchRunner.nextRunAt(result, retryAt, startedAt)
                if (result.failed && sqliteDb.countWaiting(
                        businessId, authUid, System.currentTimeMillis() - MatchKick.WAIT_LOOKBACK_MS,
                    ) > 0
                ) {
                    val waitingAt = System.currentTimeMillis() + WAITING_RECHECK_MS
                    nextAt = if (nextAt == null) waitingAt else minOf(nextAt, waitingAt)
                }
                if (nextAt != null) scheduleAt(context, nextAt)
            } catch (e: Exception) {
                Log.e(TAG, "MATCH_FOLLOW_UP_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /**
     * F1: required for expedited work below Android 12 (CoroutineWorker's default throws
     * "Not implemented", which once crashed the sync worker). WorkManager 2.9.1 calls this
     * inside `scope.launch` on a bare Job with no handler, so an ordinary exception here kills
     * the process. On failure: queue a normal (non-expedited) run so matching still happens,
     * then end with a CancellationException, which only fails this attempt. Rows stay in SQLite.
     */
    override suspend fun getForegroundInfo(): ForegroundInfo {
        try {
            return foregroundInfo()
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_FOREGROUND_INFO_FAILED error=${e.javaClass.simpleName} action=RUN_NOT_EXPEDITED")
            enqueue(applicationContext, WORK_LATER, ExistingWorkPolicy.REPLACE, 0L)
            throw CancellationException("MATCH_FOREGROUND_INFO_FAILED").apply { initCause(e) }
        }
    }

    private fun foregroundInfo(): ForegroundInfo {
        val channelId = FirestoreSyncWorker.SYNC_NOTIFICATION_CHANNEL_ID
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Same values as FirestoreSyncWorker: re-creating an existing channel changes nothing.
            val channel = NotificationChannel(channelId, "Background Sync", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Silently syncs payment data in the background"
                setShowBadge(false)
            }
            val manager = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
            // Android rejects a foreground notification on a missing channel later, outside
            // this try/catch (crash): refuse here instead.
            checkNotNull(manager.getNotificationChannel(channelId)) { "channel missing" }
        }
        val notification: Notification =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(applicationContext, channelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(applicationContext)
            }
                .setContentTitle("PayBirr")
                .setSmallIcon(R.mipmap.launcher_icon)
                .setOngoing(true)
                .build()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ForegroundInfo(MATCH_NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            ForegroundInfo(MATCH_NOTIFICATION_ID, notification)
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

            val loopStart = SystemClock.elapsedRealtime()
            val startedAt = System.currentTimeMillis()
            var (result, nextAt) = runOnce(businessId, authUid)
            if (FirebaseAuth.getInstance().currentUser?.uid != authUid ||
                EncryptedPrefsManager.getScopedBusinessId(applicationContext, authUid) != businessId
            ) {
                return ListenableWorker.Result.success()
            }
            // Fast first retries while Android says the network works (slow / flaky link).
            for (wait in QUICK_RETRY_MS) {
                if (!result.failed || !MatchKick.networkValidated(applicationContext)) break
                if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) break
                delay(wait)
                val next = runOnce(businessId, authUid)
                result = next.first
                nextAt = next.second
                if (FirebaseAuth.getInstance().currentUser?.uid != authUid ||
                    EncryptedPrefsManager.getScopedBusinessId(applicationContext, authUid) != businessId
                ) {
                    return ListenableWorker.Result.success()
                }
            }
            // A new payment captured meanwhile is picked up by the next pass of this loop.
            while (!result.failed && nextAt != null) {
                val wait = nextAt - System.currentTimeMillis()
                val elapsed = SystemClock.elapsedRealtime() - loopStart
                if (wait > SHORT_WAIT_MS || elapsed + wait > LOOP_BUDGET_MS) break
                // Due now but nothing was decided: let WorkManager take it (no busy loop).
                if (wait <= 0L && result.decided == 0) break
                delay(wait.coerceAtLeast(MIN_LOOP_DELAY_MS))
                val next = runOnce(businessId, authUid)
                result = next.first
                nextAt = next.second
                if (FirebaseAuth.getInstance().currentUser?.uid != authUid ||
                    EncryptedPrefsManager.getScopedBusinessId(applicationContext, authUid) != businessId
                ) {
                    return ListenableWorker.Result.success()
                }
            }
            val db = NativePaymentDatabase(applicationContext)
            try {
                val s = MatchKick.Scope(businessId, authUid)
                OwnerWaitNotice.afterRun(applicationContext, db, s, result.failed, result.reached)
                RequestWatch.update(applicationContext, db, s)
                OfferStatusWatch.afterRun(applicationContext)
                // C7: quota used up → one run at the pause end, no WorkManager retries meanwhile.
                val pausedMs = QuotaPause.remainingMs(SystemClock.elapsedRealtime())
                if (pausedMs > 0L) {
                    scheduleAt(applicationContext, System.currentTimeMillis() + pausedMs)
                    return ListenableWorker.Result.success()
                }
                if (result.failed && runAttemptCount < MAX_RETRY_ATTEMPTS) {
                    return ListenableWorker.Result.retry()
                }
                // Past the retry budget: never stop while payments still wait (was: nothing
                // scheduled until the next SMS). Same schedule as an in-process run.
                scheduleFollowUp(applicationContext, db, businessId, authUid, result, startedAt)
            } finally {
                db.close()
            }
            ListenableWorker.Result.success()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_WORK_FAILED error=${e.javaClass.simpleName}")
            ListenableWorker.Result.success()
        }
    }

    /** One matching + publishing pass and when the next one is due (phone ms, or null). */
    private suspend fun runOnce(businessId: String, authUid: String): Pair<PaymentMatchRunner.RunResult, Long?> {
        val sqliteDb = NativePaymentDatabase(applicationContext)
        // Rows due before this moment were picked by this run; anything due later is
        // still in the future relative to it, so it is always scheduled (review 2026-10-26).
        val startedAt = System.currentTimeMillis()
        try {
            val result = PaymentMatchRunner.run(
                applicationContext, FirebaseFirestore.getInstance(), sqliteDb, businessId, authUid,
            )
            // Match rechecks and part B1 publish retries share one schedule (earliest wins).
            val retryAt = listOfNotNull(
                sqliteDb.nextRetryAt(businessId, authUid),
                sqliteDb.nextOfferRetryAt(businessId, authUid),
            ).minOrNull()
            return result to PaymentMatchRunner.nextRunAt(result, retryAt, startedAt)
        } finally {
            sqliteDb.close()
        }
    }
}
