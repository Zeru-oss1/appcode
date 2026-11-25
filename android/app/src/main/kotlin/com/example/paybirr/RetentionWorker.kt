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
 * - O143: 0-hour grace period — once the SERVER-VERIFIED clock passes `premiumExpiresAtMs`,
 *   retention automatically steps down from Premium to Free without waiting for a manual
 *   `subscriptionTier: "free"` edit in Firestore. The phone clock alone never triggers pruning.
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
     * O143: Effective retention length evaluated strictly against a SERVER-VERIFIED timestamp.
     * - Free plan (`isPremium == false`): keeps [days].
     * - Premium without expiry (`premiumExpiresAtMs == null`): keeps [days].
     * - Premium with expiry (`premiumExpiresAtMs > 0`):
     *   - While `serverNowMs < premiumExpiresAtMs`: keeps [days].
     *   - Once `serverNowMs >= premiumExpiresAtMs`: steps down to [freeDays] ONLY when a
     *     fresh server snapshot was received AT/AFTER `premiumExpiresAtMs` (`confirmedAtMs >= premiumExpiresAtMs`).
     *     If the stored plan is stale from BEFORE expiry (e.g. renewed in Console while the
     *     phone was offline / on slow 2G), returns null (fail-closed: zero rows deleted).
     * Fail-closed: invalid inputs return null so nothing is deleted on doubt.
     */
    fun effectiveDays(
        days: Int?,
        freeDays: Int?,
        isPremium: Boolean,
        premiumExpiresAtMs: Long?,
        serverNowMs: Long,
        confirmedAtMs: Long? = null,
    ): Int? {
        val valid = validDays(days) ?: return null
        if (!isPremium) return valid
        if (premiumExpiresAtMs == null) return valid
        if (premiumExpiresAtMs <= 0L || serverNowMs <= 0L) return null
        if (serverNowMs < premiumExpiresAtMs) return valid
        if (confirmedAtMs == null || confirmedAtMs < premiumExpiresAtMs) return null
        val validFree = validDays(freeDays) ?: return null
        return if (validFree <= valid) validFree else valid
    }

    /**
     * O143: True when a post-expiry server snapshot confirmed that the stored Premium plan's
     * expiry has passed on [nowMs] and the last completed cleanup still ran with a longer
     * retention length than [freeDays], or when an explicit plan downgrade shrank [storedDays]
     * below [lastAppliedDays].
     * This only allows the runner to proceed to the server-clock check; it NEVER deletes
     * without server-clock verification.
     */
    fun isStepDownPending(
        nowMs: Long,
        storedDays: Int?,
        freeDays: Int?,
        isPremium: Boolean,
        premiumExpiresAtMs: Long?,
        lastAppliedDays: Int?,
        confirmedAtMs: Long? = null,
    ): Boolean {
        val applied = validDays(lastAppliedDays) ?: return false
        val validStored = validDays(storedDays) ?: return false
        if (!isPremium) {
            return validStored < applied
        }
        if (premiumExpiresAtMs == null || premiumExpiresAtMs <= 0L || nowMs <= 0L) return false
        if (confirmedAtMs == null || confirmedAtMs < premiumExpiresAtMs) return false
        val validFree = validDays(freeDays) ?: return false
        return nowMs >= premiumExpiresAtMs && validFree < applied
    }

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
    private const val KEY_IS_PREMIUM_PREFIX = "is_premium_"
    private const val KEY_EXPIRES_AT_PREFIX = "expires_at_"
    private const val KEY_CONFIRMED_AT_PREFIX = "confirmed_at_"
    private const val KEY_APPLIED_DAYS_PREFIX = "applied_days_"
    private const val KEY_FREE_DAYS = "free_days"
    private const val KEY_LONGEST_DAYS = "longest_days"
    private const val KEY_HIGH_WATER = "high_water_cutoff_ms"
    private const val KEY_LAST_RUN = "last_run_ms"
    private const val KEY_DELETED_SINCE_VACUUM = "deleted_since_vacuum"

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun shopHash(businessId: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(businessId.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }.take(32)
    }

    private fun daysKey(businessId: String): String = KEY_DAYS_PREFIX + shopHash(businessId)
    private fun isPremiumKey(businessId: String): String = KEY_IS_PREMIUM_PREFIX + shopHash(businessId)
    private fun expiresAtKey(businessId: String): String = KEY_EXPIRES_AT_PREFIX + shopHash(businessId)
    private fun confirmedAtKey(businessId: String): String = KEY_CONFIRMED_AT_PREFIX + shopHash(businessId)
    private fun appliedDaysKey(businessId: String): String = KEY_APPLIED_DAYS_PREFIX + shopHash(businessId)

    /** Backward-compatible entry point (saves days without expiry metadata). */
    fun saveConfirmedDays(context: Context, businessId: String, days: Int?, longestDays: Int?): Boolean =
        saveConfirmedPlan(
            context = context,
            businessId = businessId,
            days = days,
            freeDays = null,
            longestDays = longestDays,
            isPremium = null,
            premiumExpiresAtMs = null,
        )

    /**
     * O143: Saves the server-confirmed retention plan for [businessId].
     * All plan day counts arrive from Dart (`Entitlements`); Kotlin never hardcodes them.
     * Updating [premiumExpiresAtMs] (e.g. manual extension in Console) overwrites the stored
     * timestamp immediately.
     */
    fun saveConfirmedPlan(
        context: Context,
        businessId: String,
        days: Int?,
        freeDays: Int?,
        longestDays: Int?,
        isPremium: Boolean?,
        premiumExpiresAtMs: Long?,
    ): Boolean {
        return try {
            val valid = RetentionPolicy.validDays(days)
            if (businessId.isBlank() || valid == null) {
                Log.w(TAG, "RETENTION_DAYS_REJECTED reason=INVALID")
                return false
            }
            val validFree = RetentionPolicy.validDays(freeDays)
            if (isPremium == true && premiumExpiresAtMs != null) {
                if (premiumExpiresAtMs <= 0L || validFree == null || validFree > valid) {
                    Log.w(TAG, "RETENTION_DAYS_REJECTED reason=INVALID_PLAN")
                    return false
                }
            }
            val editor = prefs(context).edit().putInt(daysKey(businessId), valid)
            if (validFree != null) {
                editor.putInt(KEY_FREE_DAYS, validFree)
            }
            if (isPremium != null) {
                editor.putBoolean(isPremiumKey(businessId), isPremium)
                if (isPremium && premiumExpiresAtMs != null) {
                    editor.putLong(expiresAtKey(businessId), premiumExpiresAtMs)
                } else {
                    editor.remove(expiresAtKey(businessId))
                }
                val uid = FirebaseAuth.getInstance().currentUser?.uid
                val offset = if (!uid.isNullOrBlank()) PaymentMatchRunner.cachedServerOffsetMs(uid) else null
                val confirmedAtMs = if (offset != null) {
                    System.currentTimeMillis() + offset
                } else {
                    System.currentTimeMillis()
                }
                if (confirmedAtMs > 0L) {
                    editor.putLong(confirmedAtKey(businessId), confirmedAtMs)
                }
            }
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

    /**
     * O143: Effective retention days for [businessId] at a SERVER-VERIFIED timestamp [serverNowMs].
     * Falls back cleanly to legacy `days_<hash>` when an older install has not yet received
     * plan expiry metadata from Dart.
     */
    fun effectiveConfirmedDays(context: Context, businessId: String, serverNowMs: Long): Int? = try {
        if (businessId.isBlank()) {
            null
        } else {
            val p = prefs(context)
            val storedDays = RetentionPolicy.validDays(p.getInt(daysKey(businessId), 0))
            if (storedDays == null) {
                null
            } else if (!p.contains(isPremiumKey(businessId))) {
                storedDays
            } else {
                val isPremium = p.getBoolean(isPremiumKey(businessId), false)
                val expKey = expiresAtKey(businessId)
                val expiresAtMs = if (p.contains(expKey)) p.getLong(expKey, 0L) else null
                val confKey = confirmedAtKey(businessId)
                val confirmedAtMs = if (p.contains(confKey)) p.getLong(confKey, 0L) else null
                val freeDays = RetentionPolicy.validDays(p.getInt(KEY_FREE_DAYS, 0))
                RetentionPolicy.effectiveDays(
                    days = storedDays,
                    freeDays = freeDays,
                    isPremium = isPremium,
                    premiumExpiresAtMs = expiresAtMs,
                    serverNowMs = serverNowMs,
                    confirmedAtMs = confirmedAtMs,
                )
            }
        }
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_DAYS_READ_FAILED error=${e.javaClass.simpleName}")
        null
    }

    fun isStepDownPending(context: Context, businessId: String, nowMs: Long): Boolean = try {
        if (businessId.isBlank()) {
            false
        } else {
            val p = prefs(context)
            val storedDays = RetentionPolicy.validDays(p.getInt(daysKey(businessId), 0))
            val appliedDays = RetentionPolicy.validDays(p.getInt(appliedDaysKey(businessId), 0))
            if (storedDays == null || appliedDays == null) {
                false
            } else {
                val isPremium = p.contains(isPremiumKey(businessId)) &&
                    p.getBoolean(isPremiumKey(businessId), false)
                val expKey = expiresAtKey(businessId)
                val expiresAtMs = if (p.contains(expKey)) p.getLong(expKey, 0L) else null
                val confKey = confirmedAtKey(businessId)
                val confirmedAtMs = if (p.contains(confKey)) p.getLong(confKey, 0L) else null
                val freeDays = RetentionPolicy.validDays(p.getInt(KEY_FREE_DAYS, 0))
                RetentionPolicy.isStepDownPending(
                    nowMs = nowMs,
                    storedDays = storedDays,
                    freeDays = freeDays,
                    isPremium = isPremium,
                    premiumExpiresAtMs = expiresAtMs,
                    lastAppliedDays = appliedDays,
                    confirmedAtMs = confirmedAtMs,
                )
            }
        }
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_STEPDOWN_CHECK_FAILED error=${e.javaClass.simpleName}")
        false
    }

    fun setLastAppliedDays(context: Context, businessId: String, days: Int) {
        try {
            val valid = RetentionPolicy.validDays(days) ?: return
            if (businessId.isBlank()) return
            prefs(context).edit().putInt(appliedDaysKey(businessId), valid).apply()
        } catch (e: Exception) {
            Log.w(TAG, "RETENTION_STATE_SAVE_FAILED error=${e.javaClass.simpleName}")
        }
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
        // Same scope rule as matching (G1 / O12): only the signed-in owner's own phone.
        val uid = FirebaseAuth.getInstance().currentUser?.uid
        if (uid.isNullOrBlank()) return skipped("NO_AUTH")
        val businessId = EncryptedPrefsManager.getScopedBusinessId(context, uid)
        if (businessId.isNullOrBlank()) return skipped("NO_SCOPE")

        val dueCheckNow = System.currentTimeMillis()
        val due = RetentionPolicy.isDue(dueCheckNow, RetentionStore.lastRunMs(context), RUN_INTERVAL_MS)
        val stepDownPending = !due && RetentionStore.isStepDownPending(context, businessId, dueCheckNow)
        if (!due && !stepDownPending) {
            return skipped("NOT_DUE")
        }

        // O143: Only a server-verified clock may compute expiry step-down or delete rows.
        val serverNow = verifiedServerNowMs(uid) ?: return skipped("CLOCK_UNTRUSTED")
        // Take phone wall clock after server verification for interval bookkeeping.
        val phoneNow = System.currentTimeMillis()

        val zone = TimeZone.getDefault()
        // D-R1 + O143: this shop's rows go by its server-confirmed plan evaluated at serverNow.
        val ownDays = RetentionStore.effectiveConfirmedDays(context, businessId, serverNow)
        val ownCutoff = ownDays?.let { RetentionPolicy.cutoffMs(serverNow, it, zone) }
        // D-R2: rows of any other account on this phone go by the longest plan length.
        val otherCutoff = RetentionStore.longestDays(context)
            ?.let { RetentionPolicy.cutoffMs(serverNow, it, zone) }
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
            if (!more && !failed) {
                RetentionStore.setLastRunMs(context, phoneNow)
                if (ownDays != null) RetentionStore.setLastAppliedDays(context, businessId, ownDays)
            }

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

    /**
     * Returns server-verified epoch ms when a fresh/cached server sample agrees with the phone
     * clock within [MAX_CLOCK_SKEW_MS]. Missing or disagreeing sample returns null (no delete).
     */
    private suspend fun verifiedServerNowMs(uid: String): Long? {
        // Ensure a server sample exists, then compare it with the wall clock at this instant.
        // This catches a clock jump during the token refresh as well as an old cached sample.
        PaymentMatchRunner.serverOffsetMs(uid) ?: return null
        val currentOffset = PaymentMatchRunner.cachedServerOffsetMs(uid) ?: return null
        if (!RetentionPolicy.phoneClockTrusted(currentOffset, MAX_CLOCK_SKEW_MS)) return null
        val serverNow = System.currentTimeMillis() + currentOffset
        return if (serverNow > 0L) serverNow else null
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
