package com.example.paybirr

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.ForegroundInfo
import androidx.work.ListenableWorker
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.CancellationException

/**
 * Former paymentEvents upload worker.
 *
 * Task 6 part C (owner D1, 2026-11-03): payments are no longer uploaded to paymentEvents
 * (O3/O74). Nothing schedules this worker any more; matching is scheduled directly
 * ([PaymentMatchWorker.scheduleNow]). The class stays only so that a run queued by an
 * older APK (WorkManager keeps it across updates) ends at once without touching data,
 * and so that [cancel] still stops matching on sign-out (G1 / O12).
 */
class FirestoreSyncWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "PaybirrFirestoreWorker"
        private const val WORK_NAME = "paybirr_firestore_sync"

        // Silent channel, shared with PaymentMatchWorker's expedited runs.
        internal const val SYNC_NOTIFICATION_CHANNEL_ID = "paybirr_sync_channel"
        private const val SYNC_NOTIFICATION_ID = 4711

        /**
         * G1 / O12: on full sign-out, account switch or account deletion stop queued work.
         * Nothing is deleted; the next valid binding schedules matching again.
         */
        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
            PaymentMatchWorker.cancel(context)
            Log.i("PaybirrCaptureDiag", "SYNC_WORK_CANCEL_REQUESTED")
        }
    }

    /**
     * O84: only an expedited run queued by an older APK can reach this (Android 11 and lower).
     * WorkManager calls it inside `scope.launch` with no handler, so an ordinary exception here
     * would kill the process: end this attempt with a CancellationException instead.
     */
    override suspend fun getForegroundInfo(): ForegroundInfo {
        try {
            return foregroundInfo()
        } catch (e: Exception) {
            Log.e(TAG, "SYNC_FOREGROUND_INFO_FAILED error=${e.javaClass.simpleName}")
            throw CancellationException("SYNC_FOREGROUND_INFO_FAILED").apply { initCause(e) }
        }
    }

    private fun foregroundInfo(): ForegroundInfo {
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
            checkNotNull(manager.getNotificationChannel(SYNC_NOTIFICATION_CHANNEL_ID)) { "channel missing" }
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

    /** Part C: no upload. Ends at once; every payment stays in SQLite (local_only). */
    override suspend fun doWork(): ListenableWorker.Result {
        Log.i("PaybirrCaptureDiag", "SYNC_WORK_SKIPPED reason=UPLOAD_REMOVED_PART_C")
        return ListenableWorker.Result.success()
    }
}
