package com.example.paybirr

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.Timestamp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.DocumentChange
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.ListenerRegistration
import com.google.firebase.firestore.MetadataChanges
import com.google.firebase.firestore.Query
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import java.util.Date

/**
 * Owner 2026-11-01 (§7l) — the ONE recovery coordinator on the owner's phone.
 *
 * Triggers (new SMS, network back, a request arriving, the notification's [ድጋሚ ሞክር], app
 * resume) all call [kick]. At most one in-process run at a time; triggers arriving meanwhile
 * are folded into ONE more pass. The run is the same [PaymentMatchRunner.run] the worker uses
 * (same lock), so nothing is decided twice. WorkManager stays the durable path: a killed
 * process, a reboot or no network still end in a worker run — this only removes the
 * WorkManager start delay (~10 s seen on Tecno/Infinix) and stale backoffs.
 *
 * Never logs payment data; every path is try/catch and fails closed (rows stay in SQLite).
 */
object MatchKick {
    private const val TAG = "PaybirrKick"
    private const val RUN_TIMEOUT_MS = 45_000L
    private const val MAX_PASSES = 3
    private const val NETWORK_DEBOUNCE_MS = 5_000L

    // Rows older than this cannot meet a live request any more (window + spare).
    internal const val WAIT_LOOKBACK_MS = 25L * 60_000L

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Any()
    private var running = false
    private var again = false
    private var expediteNext = false
    private var alsoMatchNext = false

    @Volatile private var networkCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile private var lastValidated = false
    @Volatile private var lastNetworkKickAt = 0L

    internal data class Scope(val businessId: String, val authUid: String)

    /** Signed-in owner + his own bound shop (G1 / O12), else null: nothing runs, nothing shows. */
    internal fun resolveScope(context: Context): Scope? = try {
        if (FirebaseApp.getApps(context).isEmpty()) FirebaseApp.initializeApp(context)
        val uid = FirebaseAuth.getInstance().currentUser?.uid
        val business = if (uid.isNullOrBlank()) null else EncryptedPrefsManager.getScopedBusinessId(context, uid)
        if (uid.isNullOrBlank() || business.isNullOrBlank()) null else Scope(business, uid)
    } catch (e: Exception) {
        Log.w(TAG, "KICK_SCOPE_FAILED error=${e.javaClass.simpleName}")
        null
    }

    /**
     * [expedite]: RETRY publishes are due now (network back); [alsoMatch]: request rechecks
     * are due now too (a request arrived / manual retry).
     */
    fun kick(context: Context, reason: String, expedite: Boolean = false, alsoMatch: Boolean = false) {
        val app = context.applicationContext
        synchronized(lock) {
            expediteNext = expediteNext || expedite
            alsoMatchNext = alsoMatchNext || alsoMatch
            if (running) {
                again = true
                return
            }
            running = true
        }
        scope.launch {
            try {
                var passes = 0
                do {
                    val (exp, match) = synchronized(lock) {
                        again = false
                        val pair = expediteNext to alsoMatchNext
                        expediteNext = false
                        alsoMatchNext = false
                        pair
                    }
                    runPass(app, reason, exp, match)
                    passes++
                } while (synchronized(lock) { again } && passes < MAX_PASSES)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                Log.w(TAG, "KICK_FAILED error=${e.javaClass.simpleName}")
            } finally {
                val rerun = synchronized(lock) {
                    running = false
                    again
                }
                // Folded triggers beyond MAX_PASSES: the durable worker picks them up.
                if (rerun) PaymentMatchWorker.scheduleNow(app)
            }
        }
    }

    private suspend fun runPass(app: Context, reason: String, expedite: Boolean, alsoMatch: Boolean) {
        // Task 9 Maintenance Mode: pause all matching, request listeners, and wait notices.
        if (RemotePatternSync.isMaintenanceEnabledBackground(app)) {
            RequestWatch.stop()
            OfferStatusWatch.onPause()
            Log.i(TAG, "KICK_SKIPPED reason=MAINTENANCE trigger=$reason")
            return
        }
        val s = resolveScope(app) ?: return
        val db = NativePaymentDatabase(app)
        try {
            if (expedite || alsoMatch) db.expediteRetries(s.businessId, s.authUid, System.currentTimeMillis(), alsoMatch)
            val startedAt = System.currentTimeMillis()
            val t0 = SystemClock.elapsedRealtime()
            val result = try {
                withTimeout(RUN_TIMEOUT_MS) {
                    PaymentMatchRunner.run(app, FirebaseFirestore.getInstance(), db, s.businessId, s.authUid)
                }
            } catch (e: CancellationException) {
                if (e !is kotlinx.coroutines.TimeoutCancellationException) throw e
                // Usually waiting for the run lock while another run works: busy, NOT a
                // network failure (review 2026-11-01) — the other run decides the notice.
                PaymentMatchRunner.RunResult(0, true)
            }
            Log.i(TAG, "KICK_RUN_DONE reason=$reason ms=${SystemClock.elapsedRealtime() - t0} decided=${result.decided} failed=${result.failed}")
            if (resolveScope(app) != s) return
            PaymentMatchWorker.scheduleFollowUp(app, db, s.businessId, s.authUid, result, startedAt)
            OwnerWaitNotice.afterRun(app, db, s, result.failed, result.reached)
            RequestWatch.update(app, db, s)
            OfferStatusWatch.afterRun(app)
        } finally {
            db.close()
        }
    }

    /** Is there a network Android has checked to reach the internet? (Not proof Firestore answers.) */
    fun networkValidated(context: Context): Boolean = try {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val caps = cm.getNetworkCapabilities(cm.activeNetwork)
            caps != null && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        } else {
            @Suppress("DEPRECATION")
            cm.activeNetworkInfo?.isConnected == true
        }
    } catch (e: Exception) {
        Log.w(TAG, "NETWORK_CHECK_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** After an SMS was saved: the owner is told at once when this phone cannot reach the server. */
    fun noticeIfOffline(context: Context) {
        val app = context.applicationContext
        scope.launch {
            try {
                if (RemotePatternSync.isMaintenanceEnabledBackground(app)) return@launch
                if (networkValidated(app)) return@launch
                val s = resolveScope(app) ?: return@launch
                val db = NativePaymentDatabase(app)
                try {
                    if (db.countWaiting(s.businessId, s.authUid, System.currentTimeMillis() - WAIT_LOOKBACK_MS) > 0) {
                        OwnerWaitNotice.showWaiting(app)
                    }
                } finally {
                    db.close()
                }
            } catch (e: Exception) {
                Log.w(TAG, "NOTICE_CHECK_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** Started with the notification listener (lives as long as capture does). */
    fun startNetworkWatch(context: Context) {
        if (networkCallback != null) return
        val app = context.applicationContext
        try {
            val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) = onNetworkSignal(app, force = false)
                override fun onLost(network: Network) {
                    lastValidated = false
                }
                override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                    val validated = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
                    // Fires often (signal strength): act only when it BECOMES validated —
                    // e.g. a data package bought while data stayed on.
                    if (validated && !lastValidated) onNetworkSignal(app, force = true)
                    lastValidated = validated
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                cm.registerDefaultNetworkCallback(cb)
            } else {
                cm.registerNetworkCallback(
                    NetworkRequest.Builder().addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(),
                    cb,
                )
            }
            networkCallback = cb
        } catch (e: Exception) {
            Log.w(TAG, "NETWORK_WATCH_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun stopNetworkWatch(context: Context) {
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            val cm = context.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            cm.unregisterNetworkCallback(cb)
        } catch (e: Exception) {
            Log.w(TAG, "NETWORK_UNWATCH_FAILED error=${e.javaClass.simpleName}")
        }
    }

    @Volatile private var delayedNetworkKick: Job? = null

    /**
     * Debounced for every signal (validation may flap): at most one kick per
     * [NETWORK_DEBOUNCE_MS]; a signal inside the window becomes ONE delayed kick at its end,
     * so the last "network is back" is never lost. [force] (became validated) is never dropped.
     */
    private fun onNetworkSignal(app: Context, force: Boolean) {
        val now = SystemClock.elapsedRealtime()
        val wait = NETWORK_DEBOUNCE_MS - (now - lastNetworkKickAt)
        if (wait > 0) {
            if (force && delayedNetworkKick?.isActive != true) {
                delayedNetworkKick = scope.launch {
                    delay(wait)
                    onNetworkSignal(app, force = true)
                }
            }
            return
        }
        lastNetworkKickAt = now
        scope.launch {
            try {
                // Task 9 Maintenance Mode: when internet returns on a headless phone, check
                // Remote Config right away so Maintenance OFF unlocks without waiting for an SMS.
                if (RemotePatternSync.isMaintenanceEnabledBackground(app)) {
                    RemotePatternSync.maybeRefreshDuringMaintenance(app, force = force)
                    return@launch
                }
                val s = resolveScope(app) ?: return@launch
                val db = NativePaymentDatabase(app)
                val waiting = try {
                    db.countWaiting(s.businessId, s.authUid, System.currentTimeMillis() - WAIT_LOOKBACK_MS)
                } finally {
                    db.close()
                }
                if (waiting > 0) kick(app, "network", expedite = true)
            } catch (e: Exception) {
                Log.w(TAG, "NETWORK_KICK_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** Full sign-out / account switch: no listener, no notification for the old account. */
    fun stopAll(context: Context) {
        RequestWatch.stop()
        OfferStatusWatch.stop()
        OwnerWaitNotice.clear(context.applicationContext)
    }

    internal fun launchTask(block: suspend () -> Unit): Job = scope.launch {
        try {
            block()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "KICK_TASK_FAILED error=${e.javaClass.simpleName}")
        }
    }
}

/**
 * Payment before request (owner 2026-11-01): while a captured payment still waits for its
 * request, ONE bounded listener on new pending requests of this shop (limit 10, same index
 * as matching) wakes matching the moment a request is created — instead of the next
 * 3/45/60/90 s recheck. Stops when no row waits (≤ grace + 30 s after the newest one), on
 * error, or on sign-out. The rechecks stay as the fallback.
 */
internal object RequestWatch {
    private const val TAG = "PaybirrReqWatch"
    private const val LIMIT = 10L
    private const val SPARE_MS = 30_000L

    private var registration: ListenerRegistration? = null
    private var key: String? = null
    private var stopJob: Job? = null
    private val seen = HashSet<String>()

    @Synchronized
    fun update(context: Context, db: NativePaymentDatabase, s: MatchKick.Scope) {
        // Task 9 Maintenance Mode: no request listener reads while Maintenance is active.
        if (RemotePatternSync.isMaintenanceEnabled()) {
            stop()
            return
        }
        // C7 (review): no new listener reads while the Spark quota pause runs.
        if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
            stop()
            return
        }
        val latest = db.latestRecheckArrival(s.businessId, s.authUid)
        // O91 (owner 2026-11-03): also right after an OPEN offer — a request made within 2 min
        // of that payment can still be added to it (PaymentMatchRunner.appendLeftovers).
        val open = db.latestOpenOfferArrival(s.businessId, s.authUid)
        val until = listOfNotNull(latest, open).maxOrNull()?.plus(PaymentMatcher.GRACE_BEFORE_REQUEST_MS + SPARE_MS)
        val now = System.currentTimeMillis()
        if (until == null || until <= now) {
            stop()
            return
        }
        ensure(context.applicationContext, s, until - now)
    }

    @Synchronized
    private fun ensure(app: Context, s: MatchKick.Scope, forMs: Long) {
        val k = "${s.businessId}|${s.authUid}"
        stopJob?.cancel()
        stopJob = MatchKick.launchTask {
            delay(forMs)
            stop()
        }
        if (registration != null && key == k) return
        stop(keepTimer = true)
        try {
            // Phone clock (may be off): wide on purpose; requests already there are only
            // remembered (first snapshot), never a trigger.
            val sinceMs = System.currentTimeMillis() - 10L * 60_000L
            val query = FirebaseFirestore.getInstance()
                .collection("businesses").document(s.businessId)
                .collection("paymentRequests")
                .whereEqualTo("status", "pending")
                .whereGreaterThanOrEqualTo("createdAt", Timestamp(Date(sinceMs)))
                .orderBy("createdAt", Query.Direction.ASCENDING)
                .limit(LIMIT)
            key = k
            var first = true
            registration = query.addSnapshotListener(MetadataChanges.EXCLUDE) { snap, err ->
                try {
                    if (err != null || snap == null) {
                        QuotaPause.noteIfQuota(err, SystemClock.elapsedRealtime())
                        Log.w(TAG, "REQ_WATCH_ERROR code=${(err as? com.google.firebase.firestore.FirebaseFirestoreException)?.code}")
                        stop()
                        return@addSnapshotListener
                    }
                    if (snap.metadata.isFromCache) return@addSnapshotListener
                    var fresh = false
                    for (c in snap.documentChanges) {
                        if (c.type == DocumentChange.Type.ADDED && seen.add(c.document.id) && !first) fresh = true
                    }
                    first = false
                    if (fresh) MatchKick.kick(app, "request", expedite = true, alsoMatch = true)
                } catch (e: Exception) {
                    Log.w(TAG, "REQ_WATCH_EVENT_FAILED error=${e.javaClass.simpleName}")
                }
            }
            Log.i(TAG, "REQ_WATCH_STARTED forMs=$forMs")
        } catch (e: Exception) {
            Log.w(TAG, "REQ_WATCH_START_FAILED error=${e.javaClass.simpleName}")
            stop()
        }
    }

    @Synchronized
    fun stop(keepTimer: Boolean = false) {
        try {
            registration?.remove()
        } catch (e: Exception) {
            Log.w(TAG, "REQ_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
        }
        if (registration != null) Log.i(TAG, "REQ_WATCH_STOPPED")
        registration = null
        key = null
        seen.clear()
        if (!keepTimer) {
            stopJob?.cancel()
            stopJob = null
        }
    }
}

/**
 * Owner 2026-11-01 (§7l): ONE local notification while this phone holds payment data it
 * cannot match/publish (no data, no package, server unreachable). No name, amount, SMS,
 * phone/account or code — not even on the lock screen. Silent after the first alert, never
 * re-posted after the owner swipes it away (until the next SMS). Cleared when the work is
 * done on the server — never just because data was switched on. Needs the notification
 * permission (Android 13+); without it nothing can be shown (logged).
 */
internal object OwnerWaitNotice {
    private const val TAG = "PaybirrNotice"
    private const val CHANNEL_ID = "paybirr_owner_wait"
    private const val NOTICE_ID = 4720
    private const val PREFS = "paybirr_owner_notice"
    private const val KEY_SHOWN_AT = "shown_at"
    private const val KEY_DISMISSED = "dismissed"
    const val ACTION_RETRY = "com.example.paybirr.OWNER_NOTICE_RETRY"
    const val ACTION_DISMISSED = "com.example.paybirr.OWNER_NOTICE_DISMISSED"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun onSmsSaved(context: Context) {
        try {
            prefs(context).edit().putBoolean(KEY_DISMISSED, false).apply()
        } catch (e: Exception) {
            Log.w(TAG, "NOTICE_PREFS_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun onDismissed(context: Context) {
        try {
            prefs(context).edit().putBoolean(KEY_DISMISSED, true).apply()
        } catch (e: Exception) {
            Log.w(TAG, "NOTICE_PREFS_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun afterRun(context: Context, db: NativePaymentDatabase, s: MatchKick.Scope, failed: Boolean, reached: Boolean) {
        try {
            val now = System.currentTimeMillis()
            val waiting = db.countWaiting(s.businessId, s.authUid, now - MatchKick.WAIT_LOOKBACK_MS)
            if (failed) {
                if (waiting > 0) showWaiting(context)
                return
            }
            // Clear only on proof: the server answered, or nothing waits any more (a run
            // that did nothing — e.g. a retry not due yet — proves nothing).
            if (!reached && waiting > 0) return
            // The server answered: "check your internet" is no longer true (rows may still
            // wait for their request — that is not the owner's problem).
            val shownAt = prefs(context).getLong(KEY_SHOWN_AT, 0L)
            if (shownAt == 0L) return
            cancel(context)
            prefs(context).edit().putLong(KEY_SHOWN_AT, 0L).apply()
            // The wait outlived the request: say what happened instead of going silent.
            if (db.countEndedForReview(s.businessId, s.authUid, shownAt - MatchKick.WAIT_LOOKBACK_MS) > 0) {
                post(
                    context,
                    "PayBirr፦ የክፍያ መረጃ ተልኳል",
                    "ኢንተርኔት ሲመለስ አንዳንድ ክፍያዎች በሰራተኛ ሊረጋገጡ አልቻሉም (ጊዜ አልፏል ወይም ግምገማ ያስፈልጋል)። በስልክዎ የክፍያ ዝርዝር ውስጥ ተቀምጠዋል።",
                    withActions = false,
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "NOTICE_UPDATE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun showWaiting(context: Context) {
        try {
            val p = prefs(context)
            if (p.getBoolean(KEY_DISMISSED, false)) return
            if (post(
                    context,
                    "PayBirr፦ የክፍያ መረጃ ማጣራት ይጠብቃል",
                    "ለመቀጠል ኢንተርኔትዎን ያረጋግጡ።",
                    withActions = true,
                ) && p.getLong(KEY_SHOWN_AT, 0L) == 0L
            ) {
                p.edit().putLong(KEY_SHOWN_AT, System.currentTimeMillis()).apply()
            }
        } catch (e: Exception) {
            Log.w(TAG, "NOTICE_SHOW_FAILED error=${e.javaClass.simpleName}")
        }
    }

    fun clear(context: Context) {
        try {
            cancel(context)
            prefs(context).edit().clear().apply()
        } catch (e: Exception) {
            Log.w(TAG, "NOTICE_CLEAR_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun cancel(context: Context) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTICE_ID)
    }

    private fun canPost(context: Context, nm: NotificationManager): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && !nm.areNotificationsEnabled()) return false
        return true
    }

    private fun pendingFlags(): Int =
        PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)

    private fun post(context: Context, title: String, text: String, withActions: Boolean): Boolean {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!canPost(context, nm)) {
            Log.w(TAG, "NOTICE_NOT_ALLOWED")
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "PayBirr · የክፍያ ማጣራት", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "ስልኩ የክፍያ መረጃ ወደ ሰርቨር መላክ ሲያቅተው ብቻ"
                setShowBadge(true)
            }
            nm.createNotificationChannel(channel)
            if (nm.getNotificationChannel(CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE) {
                Log.w(TAG, "NOTICE_CHANNEL_BLOCKED")
                return false
            }
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_DEFAULT)
        }
        builder.setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setSmallIcon(R.mipmap.launcher_icon)
            .setOnlyAlertOnce(true)
            .setAutoCancel(!withActions)
            .setVisibility(Notification.VISIBILITY_PUBLIC) // carries no payment data
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let { launch ->
            builder.setContentIntent(PendingIntent.getActivity(context, 0, launch, pendingFlags()))
        }
        if (withActions) {
            val settings = Intent(
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    Settings.Panel.ACTION_INTERNET_CONNECTIVITY
                } else {
                    Settings.ACTION_WIRELESS_SETTINGS
                },
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val retry = Intent(context, OwnerNoticeReceiver::class.java).setAction(ACTION_RETRY)
            val dismissed = Intent(context, OwnerNoticeReceiver::class.java).setAction(ACTION_DISMISSED)
            @Suppress("DEPRECATION")
            builder.addAction(0, "የኢንተርኔት ቅንብር", PendingIntent.getActivity(context, 1, settings, pendingFlags()))
            @Suppress("DEPRECATION")
            builder.addAction(0, "ድጋሚ ሞክር", PendingIntent.getBroadcast(context, 2, retry, pendingFlags()))
            builder.setDeleteIntent(PendingIntent.getBroadcast(context, 3, dismissed, pendingFlags()))
        }
        nm.notify(NOTICE_ID, builder.build())
        return true
    }
}

/** [ድጋሚ ሞክር] and swipe-away of the owner notice. Not exported: only our own PendingIntents. */
class OwnerNoticeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            when (intent?.action) {
                OwnerWaitNotice.ACTION_RETRY -> {
                    PaymentMatchWorker.scheduleNow(context.applicationContext)
                    MatchKick.kick(context, "manual", expedite = true, alsoMatch = true)
                }
                OwnerWaitNotice.ACTION_DISMISSED -> OwnerWaitNotice.onDismissed(context)
            }
        } catch (e: Exception) {
            Log.w("PaybirrNotice", "NOTICE_ACTION_FAILED error=${e.javaClass.simpleName}")
        }
    }
}
