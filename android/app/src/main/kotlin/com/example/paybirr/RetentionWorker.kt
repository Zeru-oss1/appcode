package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ListenableWorker
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import kotlinx.coroutines.CancellationException
import java.security.MessageDigest
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone
import java.util.concurrent.TimeUnit

/**
 * Step 4 / retention R1 (RDP-41 / RDP-44, owner 2026-11-24): payment messages older than the
 * plan's history length are really deleted from THIS phone — every state, shared or not.
 * Nothing on the server is touched and no schema changes.
 *
 * Owner decisions:
 * - D-R1: the history length is only what the server confirmed (handed over by Dart). Not
 *   known → nothing of this shop is deleted.
 * - D-R2: rows of another account on this phone are deleted at the LONGEST plan length.
 * - Deleting is irreversible, so every doubt (no sign-in, no shop, phone clock not trusted,
 *   guard not saved, any error) ends the run without deleting.
 *
 * The plan numbers (7 / 14) are never written here (Rule 13): they arrive from
 * `Entitlements.retentionDays` through MainActivity "setRetentionDays".
 * Logs carry counts and fixed reasons only — no id, name, amount or reference.
 */

/** Pure rules (plain JVM, no Android) — see RetentionCutoffTest. */
internal object RetentionPolicy {
    // Sanity bounds for a value handed over by Dart. NOT plan numbers.
    const val MIN_DAYS = 1
    const val MAX_DAYS = 366

    fun validDays(days: Int?): Int? = if (days != null && days in MIN_DAYS..MAX_DAYS) days else null

    /**
     * Rows captured before the returned moment are expired. It is the local midnight that
     * starts the oldest day the history list still shows: today and the [days] - 1 days
     * before it are kept in full. Null when [days] or [nowMs] is not usable.
     */
    fun cutoffMs(nowMs: Long, days: Int, zone: TimeZone): Long? {
        if (validDays(days) == null || nowMs <= 0L) return null
        val cal = GregorianCalendar(zone)
        cal.timeInMillis = nowMs
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        cal.add(Calendar.DAY_OF_YEAR, -(days - 1))
        return cal.timeInMillis
    }

    /** A full run at most once per [intervalMs]; a clock that went back never blocks it. */
    fun isDue(nowMs: Long, lastRunMs: Long, intervalMs: Long): Boolean =
        lastRunMs <= 0L || nowMs < lastRunMs || nowMs - lastRunMs >= intervalMs

    /**
     * Deletion requires a server-clock sample that agrees with the phone. The automatic-time
     * setting alone cannot prove the clock is correct; no sample means no deletion.
     */
    fun phoneClockTrusted(serverOffsetMs: Long?, maxSkewMs: Long): Boolean =
        serverOffsetMs != null && maxSkewMs >= 0L &&
            serverOffsetMs >= -maxSkewMs && serverOffsetMs <= maxSkewMs

    /**
     * created_at is the primary age rule. A newer bank-printed payment time is contradictory
     * evidence of a bad capture clock, so keep that row rather than risk deleting it early.
     */
    fun shouldDelete(createdAtMs: Long?, bankEventTimeMs: Long?, cutoffMs: Long): Boolean =
        cutoffMs > 0L && createdAtMs != null && createdAtMs < cutoffMs &&
            (bankEventTimeMs == null || bankEventTimeMs < cutoffMs)

    /**
     * Resurrection guard (RDP-44): a reference whose dedup marker exists but whose payment row
     * is gone. True = the row was removed by the age cleanup, so the same SMS seen again must
     * NOT be stored as a new payment. [highWaterCutoffMs] is the latest cut-off any cleanup on
     * this phone used (0 = none ran yet → false, the old repair path stays as it was).
     * [sourceEventTimeMs] covers a row recovered late: its marker is younger than its row.
     */
    fun expiredAtCapture(markerTsMs: Long?, sourceEventTimeMs: Long, highWaterCutoffMs: Long): Boolean {
        if (highWaterCutoffMs <= 0L) return false
        if (markerTsMs != null && markerTsMs < highWaterCutoffMs) return true
        return sourceEventTimeMs > 0L && sourceEventTimeMs < highWaterCutoffMs
    }
}

/**
 * What the cleanup must remember across restarts. Numbers only; the shop id is stored as a
 * hash, never in clear. Every read fails safe: unknown days → no deleting, unknown guard → 0.
 */
internal object RetentionStore {
    private const val TAG = "PaybirrRetention"
    private const val PREFS = "paybirr_retention"
    private const val KEY_DAYS_PREFIX = "days_"
    private const val KEY_LONGEST_DAYS = "longest_days"
    private const val KEY_HIGH_WATER = "high_water_cutoff_ms"
    private const val KEY_LAST_RUN = "last_run_ms"
    private const val KEY_DELETED_SINCE_VACUUM = "deleted_since_vacuum"

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun daysKey(businessId: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(businessId.toByteArray(Charsets.UTF_8))
        return KEY_DAYS_PREFIX + digest.joinToString("") { "%02x".format(it) }.take(32)
    }

    /** Server-confirmed history length of [businessId] (+ the longest plan length). */
    fun saveConfirmedDays(context: Context, businessId: String, days: Int?, longestDays: Int?): Boolean {
        return try {
            val valid = RetentionPolicy.validDays(days)
            if (businessId.isBlank() || valid == null) {
                Log.w(TAG, "RETENTION_DAYS_REJECTED reason=INVALID")
                return false
            }
            val editor = prefs(context).edit().putInt(daysKey(businessId), valid)
            val longest = RetentionPolicy.validDays(longestDays)
            if (longest != null && longest >= valid) editor.putInt(KEY_LONGEST_DAYS, longest)
            val committed = editor.commit()
            Log.i(TAG, "RETENTION_DAYS_SAVED committed=$committed")
            committed
        } catch (e: Exception) {
            Log.w(TAG, "RETENTION_DAYS_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    fun confirmedDays(context: Context, businessId: String): Int? = try {
        if (businessId.isBlank()) null else RetentionPolicy.validDays(prefs(context).getInt(daysKey(businessId), 0))
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_DAYS_READ_FAILED error=${e.javaClass.simpleName}")
        null
    }

    fun longestDays(context: Context): Int? = try {
        RetentionPolicy.validDays(prefs(context).getInt(KEY_LONGEST_DAYS, 0))
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_DAYS_READ_FAILED error=${e.javaClass.simpleName}")
        null
    }

    /** Latest cut-off any cleanup on this phone used; 0 = none. */
    fun highWaterCutoffMs(context: Context): Long = try {
        prefs(context).getLong(KEY_HIGH_WATER, 0L)
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_GUARD_READ_FAILED error=${e.javaClass.simpleName}")
        0L
    }

    /** Only ever moves forward. True = the guard on disk covers [cutoffMs]. */
    fun raiseHighWater(context: Context, cutoffMs: Long): Boolean = try {
        val p = prefs(context)
        if (cutoffMs <= p.getLong(KEY_HIGH_WATER, 0L)) true else p.edit().putLong(KEY_HIGH_WATER, cutoffMs).commit()
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_GUARD_SAVE_FAILED error=${e.javaClass.simpleName}")
        false
    }

    fun lastRunMs(context: Context): Long = try {
        prefs(context).getLong(KEY_LAST_RUN, 0L)
    } catch (e: Exception) {
        0L
    }

    fun setLastRunMs(context: Context, ms: Long) {
        try {
            prefs(context).edit().putLong(KEY_LAST_RUN, ms).apply()
        } catch (e: Exception) {
            Log.w(TAG, "RETENTION_STATE_SAVE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun deletedSinceVacuum(context: Context): Int = try {
        prefs(context).getInt(KEY_DELETED_SINCE_VACUUM, 0)
    } catch (e: Exception) {
        0
    }

    fun setDeletedSinceVacuum(context: Context, count: Int) {
        try {
            prefs(context).edit().putInt(KEY_DELETED_SINCE_VACUUM, count).apply()
        } catch (e: Exception) {
            Log.w(TAG, "RETENTION_STATE_SAVE_FAILED error=${e.javaClass.simpleName}")
        }
    }
}

/** One bounded cleanup pass. Called only from [RetentionWorker] (background, under the match lock). */
internal object RetentionRunner {
    private const val TAG = "PaybirrRetention"
    private const val BATCH_ROWS = 200
    private const val MAX_BATCHES = 10 // at most 2,000 rows per run; the rest next time
    private const val RUN_INTERVAL_MS = 6L * 60L * 60L * 1000L
    private const val MAX_CLOCK_SKEW_MS = 10L * 60L * 1000L
    private const val VACUUM_AFTER_ROWS = 1_000 // PREMIUM_SPEC §10.3
    private const val ROW_WARN_LIMIT = 10_000L // RDP-45: warning only, never an early delete

    suspend fun runOnce(context: Context, isStopped: () -> Boolean) {
        val dueCheckNow = System.currentTimeMillis()
        if (!RetentionPolicy.isDue(dueCheckNow, RetentionStore.lastRunMs(context), RUN_INTERVAL_MS)) {
            return skipped("NOT_DUE")
        }
        // Same scope rule as matching (G1 / O12): only the signed-in owner's own phone.
        val uid = FirebaseAuth.getInstance().currentUser?.uid
        if (uid.isNullOrBlank()) return skipped("NO_AUTH")
        val businessId = EncryptedPrefsManager.getScopedBusinessId(context, uid)
        if (businessId.isNullOrBlank()) return skipped("NO_SCOPE")
        if (!phoneClockTrusted(uid)) return skipped("CLOCK_UNTRUSTED")
        // Take the cutoff time after the server-clock check, not before a possible token refresh.
        val phoneNow = System.currentTimeMillis()

        val zone = TimeZone.getDefault()
        // D-R1: this shop's rows go only by its server-confirmed history length.
        val ownCutoff = RetentionStore.confirmedDays(context, businessId)
            ?.let { RetentionPolicy.cutoffMs(phoneNow, it, zone) }
        // D-R2: rows of any other account on this phone go by the longest plan length.
        val otherCutoff = RetentionStore.longestDays(context)
            ?.let { RetentionPolicy.cutoffMs(phoneNow, it, zone) }
        if (ownCutoff == null && otherCutoff == null) return skipped("DAYS_UNKNOWN")

        // The guard that stops a deleted payment from coming back (storeCapturedPayment) must
        // be on disk BEFORE the first row goes. Not saved → nothing is deleted.
        if (!RetentionStore.raiseHighWater(context, maxOf(ownCutoff ?: 0L, otherCutoff ?: 0L))) {
            return skipped("GUARD_NOT_SAVED")
        }

        val db = NativePaymentDatabase(context.applicationContext)
        try {
            var deleted = 0
            var batchesLeft = MAX_BATCHES
            var more = false
            var failed = false
            val passes = listOf(ownCutoff to false, otherCutoff to true)
            for ((cutoff, otherAccounts) in passes) {
                if (cutoff == null || failed) continue
                while (true) {
                    if (batchesLeft <= 0 || isStopped()) {
                        more = true
                        break
                    }
                    val n = db.deleteExpiredBatch(businessId, cutoff, otherAccounts, phoneNow, BATCH_ROWS)
                    batchesLeft--
                    if (n < 0) {
                        failed = true
                        break
                    }
                    deleted += n
                    if (n < BATCH_ROWS) break
                }
            }

            val remaining = db.countPaymentRows()
            if (remaining > ROW_WARN_LIMIT) Log.w(TAG, "RETENTION_ROW_LIMIT_WARNING rows=$remaining")

            var sinceVacuum = RetentionStore.deletedSinceVacuum(context) + deleted
            var vacuumed = false
            if (!more && !failed && sinceVacuum >= VACUUM_AFTER_ROWS && !isStopped()) {
                vacuumed = db.vacuum()
                if (vacuumed) sinceVacuum = 0
            }
            RetentionStore.setDeletedSinceVacuum(context, sinceVacuum)
            // An unfinished or failed run is not "done": the next app open continues it.
            if (!more && !failed) RetentionStore.setLastRunMs(context, phoneNow)

            Log.i(
                TAG,
                "RETENTION_DONE deleted=$deleted remaining=$remaining more=$more failed=$failed " +
                    "vacuum=$vacuumed own=${ownCutoff != null} other=${otherCutoff != null} skipped=none",
            )
            // The owner screen re-reads so it never shows a row that is gone.
            if (deleted > 0) LedgerSignal.send(context)
        } finally {
            try {
                db.close()
            } catch (e: Exception) {
                Log.w(TAG, "RETENTION_DB_CLOSE_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    private fun skipped(reason: String) {
        Log.i(TAG, "RETENTION_DONE deleted=0 skipped=$reason")
    }

    /** A missing or disagreeing server reading is a strict no-delete outcome. */
    private suspend fun phoneClockTrusted(uid: String): Boolean {
        // Ensure a server sample exists, then compare it with the wall clock at this instant.
        // This catches a clock jump during the token refresh as well as an old cached sample.
        PaymentMatchRunner.serverOffsetMs(uid) ?: return false
        val currentOffset = PaymentMatchRunner.cachedServerOffsetMs(uid) ?: return false
        return RetentionPolicy.phoneClockTrusted(currentOffset, MAX_CLOCK_SKEW_MS)
    }
}

/**
 * One-time unique background work (never periodic, never on the UI thread or at startup):
 * enqueued when the app comes to the screen and when Dart hands over the confirmed history
 * length; starts 30 s later; KEEP = a waiting run is never doubled. Runs under the matcher's
 * lock, so a payment being matched or published is never deleted mid-step. Every outcome is
 * success(): a failed cleanup is simply tried again at the next app open — it never crashes
 * or loops (Rule 8).
 */
class RetentionWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    companion object {
        private const val TAG = "PaybirrRetention"
        private const val WORK_NAME = "paybirr_retention"
        private const val START_DELAY_MS = 30_000L

        fun schedule(context: Context) {
            try {
                val request = OneTimeWorkRequestBuilder<RetentionWorker>()
                    .setInitialDelay(START_DELAY_MS, TimeUnit.MILLISECONDS)
                    .build()
                WorkManager.getInstance(context)
                    .enqueueUniqueWork(WORK_NAME, ExistingWorkPolicy.KEEP, request)
            } catch (e: Exception) {
                Log.w(TAG, "RETENTION_SCHEDULE_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    override suspend fun doWork(): ListenableWorker.Result {
        try {
            if (FirebaseApp.getApps(applicationContext).isEmpty()) {
                FirebaseApp.initializeApp(applicationContext)
            }
            PaymentMatchRunner.withRunLock {
                RetentionRunner.runOnce(applicationContext) { isStopped }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e(TAG, "RETENTION_FAILED error=${e.javaClass.simpleName}")
        }
        return ListenableWorker.Result.success()
    }
}
