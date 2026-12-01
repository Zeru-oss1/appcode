package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.core.content.pm.PackageInfoCompat
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import com.google.firebase.FirebaseApp
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.remoteconfig.ConfigUpdate
import com.google.firebase.remoteconfig.ConfigUpdateListener
import com.google.firebase.remoteconfig.ConfigUpdateListenerRegistration
import com.google.firebase.remoteconfig.FirebaseRemoteConfig
import com.google.firebase.remoteconfig.FirebaseRemoteConfigException
import com.google.firebase.remoteconfig.FirebaseRemoteConfigSettings
import java.util.concurrent.Executors

/**
 * Task 9 (PREMIUM_SPEC §4.6 / O6 / G20) + Maintenance Mode:
 * Process-wide coordinator for Firebase Remote Config on Android.
 *
 * - Runs off the UI thread (single dedicated background executor — Rule 9).
 * - Uses Firebase Remote Config's built-in Real-time Listener (`addOnConfigUpdateListener`)
 *   so published pattern updates, ON/OFF switches, and Maintenance changes reach active phones
 *   within seconds with ZERO Firestore read cost.
 * - Supplements the listener with a 30-minute throttled startup/resume `fetchAndActivate` backup,
 *   plus a 15-minute throttled background check while Maintenance is ON so headless listener
 *   processes recover automatically even if the UI stays closed.
 * - Exposes a 15-second rate-limited [forceRefreshForRetry] for the Maintenance and Force-update
 *   screens' "Try again" button so unlocked apps recover immediately without waiting for cache expiry.
 * - O97: also the only owner of the Force/Soft app-update keys (one Remote Config instance, one
 *   settings object, one listener).
 * - After a Real-time Listener stream error (`CONFIG_UPDATE_STREAM_ERROR` only), re-attaches ONLY
 *   the listener with exponential backoff (5 s, 10 s, ... in-process only, at most 6 consecutive
 *   attempts; after that the throttled resume check re-attaches). No extra fetch: on reconnect the
 *   listener sends the cached template version and Firebase delivers any newer one, so updates
 *   published while it was down still arrive while the app stays open.
 * - Once those retries are exhausted, ONE default-network callback (registered once) recovers when
 *   a network becomes available: resets the retry budget, re-attaches the listener and runs the
 *   normal 30-minute-throttled `fetchAndActivate` (at most once per 60 s; no polling/timers).
 * - Disables/re-enables Firestore network access during Maintenance so neither native matching
 *   nor Dart listeners generate cloud traffic while Maintenance is active, while keeping local
 *   SQLite SMS capture intact on the owner's phone (Rule 6).
 */
object RemotePatternSync {

    private const val TAG = "PaybirrRemoteConfig"
    private const val PREFS_FILE = "paybirr_remote_patterns_prefs"
    private const val PREFS_FILE_PLAIN = "paybirr_remote_patterns_plain"
    private const val KEY_MAINT_ENABLED = "t9_maint_enabled"
    private const val KEY_MAINT_MESSAGE = "t9_maint_message"
    // O97: last activated Force/Soft values, read synchronously on cold start (zero race),
    // exactly like the Maintenance state above.
    private const val KEY_UPD_MIN = "o97_min_supported_build"
    private const val KEY_UPD_LATEST = "o97_latest_build"
    private const val KEY_UPD_URL = "o97_update_url"
    private const val KEY_UPD_MSG_AM = "o97_message_am"
    private const val KEY_UPD_MSG_EN = "o97_message_en"

    // 30-minute backup fetch throttle (the Real-time Listener delivers immediate updates).
    // O97: shared by Task 9 patterns, Maintenance and Force/Soft update.
    private const val BACKUP_FETCH_INTERVAL_SECONDS = 30L * 60L
    private const val FETCH_TIMEOUT_SECONDS = 15L
    // Minimum interval between manual "Try again" force fetches to protect quota.
    private const val RETRY_COOLDOWN_MS = 15_000L
    // Background self-heal fetch interval while Maintenance is active on a headless listener phone.
    private const val MAINTENANCE_BG_CHECK_MS = 15L * 60L * 1000L
    // Real-time listener re-attach after onError: 5 s, 10 s, 20 s, ... capped at 5 minutes.
    private const val REATTACH_BASE_DELAY_MS = 5_000L
    private const val REATTACH_MAX_DELAY_MS = 5L * 60L * 1000L
    // 5 s shl 6 = 320 s > cap, so the backoff shift never needs to grow beyond this.
    private const val REATTACH_MAX_SHIFT = 6
    // Finite retries: after this many consecutive automatic re-attaches without a successful
    // onUpdate (5+10+20+40+80+160 s), stop and rely on the throttled checkBackupOnResume path
    // or the network-available recovery below.
    private const val REATTACH_MAX_ATTEMPTS = 6
    // Network-available recovery after the retry cap: at most one recovery per 60 s.
    private const val NETWORK_RECOVERY_DEBOUNCE_MS = 60_000L

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "paybirr-remote-config").apply { isDaemon = true }
    }

    // Only used to delay a re-attach; the runnable immediately hops back onto [executor].
    // Handler messages die with the process, so re-attach never outlives the app process.
    private val mainHandler by lazy { Handler(Looper.getMainLooper()) }

    private val initLock = Any()
    @Volatile private var appContext: Context? = null
    @Volatile private var started = false
    @Volatile private var loaded = false
    @Volatile private var engine: PatternStoreEngine? = null
    @Volatile private var persistence: AndroidPatternPersistence? = null
    @Volatile private var maintenanceState: MaintenanceState = MaintenanceState()
    @Volatile private var listenerRegistration: ConfigUpdateListenerRegistration? = null
    @Volatile private var uiMaintenanceListener: ((MaintenanceState) -> Unit)? = null
    @Volatile private var appUpdateState: AppUpdateState = AppUpdateState()
    @Volatile private var uiAppUpdateListener: ((AppUpdateState) -> Unit)? = null
    @Volatile private var lastForceRetryElapsedMs: Long = -RETRY_COOLDOWN_MS
    @Volatile private var lastMaintBgCheckElapsedMs: Long = -MAINTENANCE_BG_CHECK_MS
    @Volatile private var appVersionCode: Long = 0L
    @Volatile private var firestoreNetworkPausedByMaintenance: Boolean = false
    // Real-time listener re-attach state (written on [executor]; onUpdate only resets the attempt
    // and the exhausted flag).
    @Volatile private var listenerGeneration: Int = 0
    @Volatile private var reattachAttempt: Int = 0
    // Each scheduled re-attach carries this token; cancel/replace/any attach bumps it so an
    // already-queued old retry is skipped on [executor] instead of bypassing the next backoff.
    @Volatile private var reattachToken: Int = 0
    @Volatile private var pendingReattachRunnable: Runnable? = null
    // True once [REATTACH_MAX_ATTEMPTS] is reached; only then may a network-available event recover.
    @Volatile private var reattachExhausted: Boolean = false
    private val networkRecoveryLock = Any()
    @Volatile private var networkRecoveryCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile private var lastNetworkRecoveryElapsedMs: Long = -NETWORK_RECOVERY_DEBOUNCE_MS

    /** Idempotent startup entry point; safe from MainActivity and NotificationListenerService. */
    fun start(context: Context) {
        val app = context.applicationContext
        appContext = app
        if (started) return
        synchronized(initLock) {
            if (started) return
            started = true
        }
        executor.execute {
            try {
                ensureLoadedSync(app)
                if (FirebaseApp.getApps(app).isEmpty()) {
                    FirebaseApp.initializeApp(app)
                }
                if (maintenanceState.enabled) {
                    setFirestoreNetworkPaused(app, paused = true)
                }
                // ONE network callback; it acts only after the re-attach retry cap is reached.
                registerNetworkRecoveryCallback(app)
                val rc = FirebaseRemoteConfig.getInstance()
                val settings = FirebaseRemoteConfigSettings.Builder()
                    .setMinimumFetchIntervalInSeconds(BACKUP_FETCH_INTERVAL_SECONDS)
                    .setFetchTimeoutInSeconds(FETCH_TIMEOUT_SECONDS)
                    .build()

                val defaults = HashMap<String, Any>()
                defaults[RemoteConfigKeys.PARSER_PATTERNS] = ""
                defaults[RemoteConfigKeys.PARSER_PATTERNS_SIG] = ""
                defaults[RemoteConfigKeys.MASTER_ENABLED] = false
                defaults[RemoteConfigKeys.MAINTENANCE_ENABLED] = false
                defaults[RemoteConfigKeys.MAINTENANCE_MESSAGE] = ""
                // O97: 0 / "" = no Force and no Soft update (fail open).
                defaults[RemoteConfigKeys.APP_MIN_SUPPORTED_BUILD] = 0L
                defaults[RemoteConfigKeys.APP_LATEST_BUILD] = 0L
                defaults[RemoteConfigKeys.APP_UPDATE_URL] = ""
                defaults[RemoteConfigKeys.APP_UPDATE_MESSAGE_AM] = ""
                defaults[RemoteConfigKeys.APP_UPDATE_MESSAGE_EN] = ""
                for (bank in SignedPatternValidator.KNOWN_BANK_REQUIRED_GROUPS.keys) {
                    defaults[RemoteConfigKeys.bankSwitchKey(bank)] = false
                }

                // Chain settings -> defaults BEFORE first read/fetch so 30min throttle, 15s timeout,
                // and fail-closed false defaults are active before applyActivatedConfig runs.
                rc.setConfigSettingsAsync(settings)
                    .continueWithTask(executor) { rc.setDefaultsAsync(defaults) }
                    .addOnCompleteListener(executor) {
                        try {
                            // Apply any already-activated values on disk right away.
                            applyActivatedConfig(app, rc)

                            // Attach ONE real-time listener for instant push updates.
                            attachRealtimeListener(app, rc)

                            // Non-blocking backup fetch (honors 30 minutes interval via Firebase SDK).
                            rc.fetchAndActivate()
                                .addOnCompleteListener(executor) { task ->
                                    if (task.isSuccessful) {
                                        applyActivatedConfig(app, rc)
                                    } else {
                                        Log.w(TAG, "REMOTE_CONFIG_STARTUP_FETCH_FAILED")
                                    }
                                }
                        } catch (e: Exception) {
                            Log.w(TAG, "REMOTE_CONFIG_POST_DEFAULTS_FAILED error=${e.javaClass.simpleName}")
                        }
                    }
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_INIT_FAILED error=${e.javaClass.simpleName}")
                synchronized(initLock) { started = false }
            }
        }
    }

    /**
     * Synchronous local-storage load for background workers (capture worker, PaymentMatchRunner)
     * so the very first SMS after a cold start sees persisted remote patterns and Maintenance state
     * with zero race window. Cheap no-op after the first load. Never call on the UI thread.
     */
    fun ensureLoadedForBackground(context: Context? = null) {
        if (loaded) return
        val app = context?.applicationContext ?: appContext ?: return
        appContext = app
        ensureLoadedSync(app)
    }

    /** Light throttled check on activity resume; honors the 30-minute Firebase SDK cache. */
    fun checkBackupOnResume(context: Context) {
        val app = context.applicationContext
        appContext = app
        if (!started) {
            start(app)
            return
        }
        executor.execute {
            try {
                ensureLoadedSync(app)
                val rc = FirebaseRemoteConfig.getInstance()
                if (listenerRegistration == null) {
                    attachRealtimeListener(app, rc)
                    if (listenerRegistration != null) {
                        // Resume re-attached: a later stream error gets a fresh retry budget.
                        reattachAttempt = 0
                        reattachExhausted = false
                    }
                }
                rc.fetchAndActivate()
                    .addOnCompleteListener(executor) { task ->
                        if (task.isSuccessful) {
                            applyActivatedConfig(app, rc)
                        }
                    }
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_RESUME_CHECK_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /**
     * While Maintenance is ON on a headless listener-only owner phone (no UI open), triggers a
     * background Remote Config fetch (at most once per 15 min on SMS, or once per 5 s cooldown when
     * [force] is true on network reconnect) so turning Maintenance OFF reaches the device promptly
     * even if the OS paused the real-time stream while offline.
     */
    fun maybeRefreshDuringMaintenance(context: Context, force: Boolean = false) {
        if (!maintenanceState.enabled) return
        val now = SystemClock.elapsedRealtime()
        val minIntervalMs = if (force) RETRY_COOLDOWN_MS else MAINTENANCE_BG_CHECK_MS
        if (now - lastMaintBgCheckElapsedMs < minIntervalMs) return
        lastMaintBgCheckElapsedMs = now
        val app = context.applicationContext
        appContext = app
        executor.execute {
            try {
                ensureLoadedSync(app)
                if (!maintenanceState.enabled) return@execute
                if (FirebaseApp.getApps(app).isEmpty()) {
                    FirebaseApp.initializeApp(app)
                }
                val rc = FirebaseRemoteConfig.getInstance()
                if (listenerRegistration == null) {
                    attachRealtimeListener(app, rc)
                }
                rc.fetch(0L)
                    .continueWithTask(executor) { fetchTask ->
                        if (!fetchTask.isSuccessful) {
                            throw (fetchTask.exception ?: IllegalStateException("FETCH_FAILED"))
                        }
                        rc.activate()
                    }
                    .addOnCompleteListener(executor) { task ->
                        if (task.isSuccessful) {
                            applyActivatedConfig(app, rc)
                        } else {
                            Log.w(TAG, "REMOTE_CONFIG_MAINT_BG_FETCH_FAILED")
                        }
                    }
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_MAINT_BG_EXCEPTION error=${e.javaClass.simpleName}")
            }
        }
    }

    /**
     * Immediate fetch for the Maintenance / Force-update "Try again" button (bypasses 30min throttle,
     * rate-limited to once per [RETRY_COOLDOWN_MS]).
     */
    fun forceRefreshForRetry(context: Context, onComplete: (MaintenanceState) -> Unit) {
        val app = context.applicationContext
        appContext = app
        executor.execute {
            ensureLoadedSync(app)
            val now = SystemClock.elapsedRealtime()
            if (now - lastForceRetryElapsedMs < RETRY_COOLDOWN_MS) {
                onComplete(maintenanceState)
                return@execute
            }
            lastForceRetryElapsedMs = now
            try {
                if (FirebaseApp.getApps(app).isEmpty()) {
                    FirebaseApp.initializeApp(app)
                }
                val rc = FirebaseRemoteConfig.getInstance()
                rc.fetch(0L)
                    .continueWithTask(executor) { fetchTask ->
                        if (!fetchTask.isSuccessful) {
                            throw (fetchTask.exception ?: IllegalStateException("FETCH_FAILED"))
                        }
                        rc.activate()
                    }
                    .addOnCompleteListener(executor) { task ->
                        if (task.isSuccessful) {
                            applyActivatedConfig(app, rc)
                        } else {
                            Log.w(TAG, "REMOTE_CONFIG_RETRY_FETCH_FAILED")
                        }
                        onComplete(maintenanceState)
                    }
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_RETRY_EXCEPTION error=${e.javaClass.simpleName}")
                onComplete(maintenanceState)
            }
        }
    }

    /** Fast non-blocking read (safe on UI thread). */
    fun isMaintenanceEnabled(): Boolean = maintenanceState.enabled

    /** Background-safe read that guarantees persisted Maintenance state is loaded on cold start. */
    fun isMaintenanceEnabledBackground(context: Context): Boolean {
        ensureLoadedForBackground(context)
        return maintenanceState.enabled
    }

    fun currentMaintenanceState(): MaintenanceState = maintenanceState

    /** Loads persisted maintenance state off the UI thread (Rule 9) before returning to Flutter. */
    fun getMaintenanceStateAsync(context: Context, onComplete: (MaintenanceState) -> Unit) {
        val app = context.applicationContext
        appContext = app
        if (loaded) {
            onComplete(maintenanceState)
            return
        }
        executor.execute {
            ensureLoadedSync(app)
            onComplete(maintenanceState)
        }
    }

    fun isRemoteActiveForBank(bankId: String): Boolean {
        ensureLoadedForBackground()
        return engine?.isRemoteActiveForBank(bankId) == true
    }

    fun setUiMaintenanceListener(listener: ((MaintenanceState) -> Unit)?) {
        uiMaintenanceListener = listener
    }

    /** O97: the installed APK build number (`versionCode`), read once with the local store. */
    fun installedVersionCode(): Long = appVersionCode

    fun currentAppUpdateState(): AppUpdateState = appUpdateState

    /** O97: loads the installed build number off the UI thread (Rule 9) before replying. */
    fun getAppUpdateStateAsync(context: Context, onComplete: (AppUpdateState) -> Unit) {
        val app = context.applicationContext
        appContext = app
        if (loaded) {
            onComplete(appUpdateState)
            return
        }
        executor.execute {
            ensureLoadedSync(app)
            onComplete(appUpdateState)
        }
    }

    fun setUiAppUpdateListener(listener: ((AppUpdateState) -> Unit)?) {
        uiAppUpdateListener = listener
    }

    fun resolveRegex(bankId: String, patternKey: String, fallback: String): PatternStoreEngine.ResolvedRegex {
        ensureLoadedForBackground()
        val store = engine
        return if (store != null) {
            store.resolveRegex(bankId, patternKey, fallback)
        } else {
            PatternStoreEngine.ResolvedRegex(Regex(fallback, RegexOption.IGNORE_CASE), isRemote = false)
        }
    }

    fun reportRuntimeFailure(bankId: String, failedVersion: Long? = null) {
        try {
            val saved = engine?.reportRuntimeFailure(bankId, failedVersion) ?: false
            Log.w(
                TAG,
                "REMOTE_PATTERN_ROLLBACK bank=${RemoteConfigKeys.normalizeBankSlug(bankId)} " +
                    "version=${failedVersion ?: -1L} persisted=$saved",
            )
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_PATTERN_ROLLBACK_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** Updates server-confirmed allowedBanks for the bound owner shop (PREMIUM_SPEC §4.6). */
    fun setAllowedBanks(context: Context, banks: List<String>) {
        val app = context.applicationContext
        appContext = app
        executor.execute {
            try {
                ensureLoadedSync(app)
                val saved = engine?.updateAllowedBanks(banks) ?: false
                Log.i(TAG, "REMOTE_ALLOWED_BANKS_UPDATED count=${banks.size} persisted=$saved")
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_ALLOWED_BANKS_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** Resets allowedBanks to Free defaults on full sign-out. */
    fun resetAllowedBanksOnSignOut(context: Context) {
        val app = context.applicationContext
        appContext = app
        executor.execute {
            try {
                ensureLoadedSync(app)
                val saved = engine?.resetAllowedBanksToFree() ?: false
                if (!saved) Log.w(TAG, "REMOTE_ALLOWED_BANKS_RESET_NOT_PERSISTED")
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_ALLOWED_BANKS_RESET_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    private fun ensureLoadedSync(app: Context) {
        if (loaded) return
        synchronized(initLock) {
            if (loaded) return
            appVersionCode = readVersionCode(app)
            val storePersistence = AndroidPatternPersistence(app)
            persistence = storePersistence
            val loadedEngine = PatternStoreEngine(storePersistence)
            try {
                loadedEngine.loadFromPersistence(appVersionCode)
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_STORE_LOAD_FAILED error=${e.javaClass.simpleName}")
            }
            maintenanceState = MaintenanceState(
                enabled = storePersistence.getBoolean(KEY_MAINT_ENABLED, false),
                message = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    storePersistence.getString(KEY_MAINT_MESSAGE),
                ),
            )
            appUpdateState = AppUpdateState(
                minSupportedBuild = storePersistence.getString(KEY_UPD_MIN)
                    ?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L,
                latestBuild = storePersistence.getString(KEY_UPD_LATEST)
                    ?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L,
                url = storePersistence.getString(KEY_UPD_URL).orEmpty().trim()
                    .take(RemoteConfigKeys.MAX_APP_UPDATE_URL_CHARS),
                messageAm = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    storePersistence.getString(KEY_UPD_MSG_AM),
                ),
                messageEn = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    storePersistence.getString(KEY_UPD_MSG_EN),
                ),
            )
            engine = loadedEngine
            loaded = true
        }
    }

    private fun attachRealtimeListener(app: Context, rc: FirebaseRemoteConfig) {
        if (listenerRegistration != null) return
        // Always called on [executor]; lets onError ignore callbacks from a replaced listener.
        val generation = ++listenerGeneration
        try {
            listenerRegistration = rc.addOnConfigUpdateListener(object : ConfigUpdateListener {
                override fun onUpdate(configUpdate: ConfigUpdate) {
                    // Stream delivered an update, so it is healthy: next error backs off from 5 s again.
                    reattachAttempt = 0
                    reattachExhausted = false
                    Log.i(TAG, "REMOTE_CONFIG_REALTIME_UPDATE keys=${configUpdate.updatedKeys.size}")
                    rc.activate().addOnCompleteListener(executor) { task ->
                        if (task.isSuccessful) {
                            applyActivatedConfig(app, rc)
                        } else {
                            Log.w(TAG, "REMOTE_CONFIG_ACTIVATE_FAILED")
                        }
                    }
                }

                override fun onError(error: FirebaseRemoteConfigException) {
                    Log.w(TAG, "REMOTE_CONFIG_LISTENER_ERROR code=${error.code.name}")
                    // Only a stream (connection) error needs a tear-down and re-attach; other codes
                    // keep the current registration and schedule nothing.
                    if (error.code != FirebaseRemoteConfigException.Code.CONFIG_UPDATE_STREAM_ERROR) {
                        return
                    }
                    // Clear dead registration off-callback, then schedule a backoff re-attach so the
                    // listener comes back while the app stays open (resume/network/SMS checks still
                    // re-attach too; whichever runs first wins, the other early-returns).
                    executor.execute {
                        try {
                            // Ignore errors from a listener that was already replaced or cleared.
                            if (generation != listenerGeneration || listenerRegistration == null) {
                                return@execute
                            }
                            try {
                                listenerRegistration?.remove()
                            } catch (e: Exception) {
                                Log.w(TAG, "REMOTE_CONFIG_LISTENER_REMOVE_FAILED error=${e.javaClass.simpleName}")
                            }
                            listenerRegistration = null
                            // Counter resets only on onUpdate or a resume re-attach, so retries stay finite.
                            scheduleRealtimeReattach()
                        } catch (e: Exception) {
                            Log.w(TAG, "REMOTE_CONFIG_LISTENER_ERROR_HANDLING_FAILED error=${e.javaClass.simpleName}")
                        }
                    }
                }
            })
            cancelPendingReattach()
            Log.i(TAG, "REMOTE_CONFIG_REALTIME_LISTENER_ATTACHED")
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_LISTENER_ATTACH_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * Runs on [executor]. Posts ONE delayed re-attach (replacing and invalidating any pending one),
     * or stops after [REATTACH_MAX_ATTEMPTS] consecutive attempts without a successful update.
     */
    private fun scheduleRealtimeReattach() {
        if (reattachAttempt >= REATTACH_MAX_ATTEMPTS) {
            // Leave no retry queued; checkBackupOnResume re-attaches (throttled) on the next resume,
            // or the network callback recovers when a network becomes available.
            cancelPendingReattach()
            reattachExhausted = true
            Log.w(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_GAVE_UP attempts=$reattachAttempt")
            return
        }
        val shift = reattachAttempt.coerceIn(0, REATTACH_MAX_SHIFT)
        val delayMs = (REATTACH_BASE_DELAY_MS shl shift).coerceAtMost(REATTACH_MAX_DELAY_MS)
        reattachAttempt += 1
        // Replace any pending retry and invalidate its token before posting the new one.
        cancelPendingReattach()
        val token = reattachToken
        val runnable = Runnable {
            try {
                executor.execute { reattachRealtimeListener(token) }
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_REATTACH_DISPATCH_FAILED error=${e.javaClass.simpleName}")
            }
        }
        try {
            pendingReattachRunnable = runnable
            val posted = mainHandler.postDelayed(runnable, delayMs)
            Log.i(
                TAG,
                "REMOTE_CONFIG_LISTENER_REATTACH_SCHEDULED delayMs=$delayMs " +
                    "attempt=$reattachAttempt posted=$posted",
            )
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_SCHEDULE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** Runs on [executor]. Invalidates the current retry token and removes any pending retry. */
    private fun cancelPendingReattach() {
        reattachToken += 1
        val pending = pendingReattachRunnable ?: return
        pendingReattachRunnable = null
        try {
            mainHandler.removeCallbacks(pending)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_CANCEL_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** Runs on [executor] when a scheduled backoff re-attach fires. */
    private fun reattachRealtimeListener(token: Int) {
        try {
            // A retry that was cancelled/replaced (or an attach happened) after it was queued must
            // not run, otherwise it would bypass the next backoff step.
            if (token != reattachToken) {
                Log.d(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_SKIPPED reason=stale_token")
                return
            }
            pendingReattachRunnable = null
            val app = appContext
            if (app == null) {
                Log.w(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_SKIPPED reason=no_context")
                return
            }
            // Keep the existing guard: another path (resume/network/SMS) may have re-attached already.
            if (listenerRegistration != null) {
                Log.d(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_SKIPPED reason=already_attached")
                return
            }
            ensureLoadedSync(app)
            if (FirebaseApp.getApps(app).isEmpty()) {
                FirebaseApp.initializeApp(app)
            }
            val rc = FirebaseRemoteConfig.getInstance()
            attachRealtimeListener(app, rc)
            if (listenerRegistration == null) {
                // Attach threw (already logged): try again at the next backoff step.
                scheduleRealtimeReattach()
                return
            }
            // No extra fetch here: the reconnected listener reports the cached template version and
            // Firebase pushes any newer one through onUpdate (30-minute fetch interval unchanged).
            Log.i(TAG, "REMOTE_CONFIG_LISTENER_REATTACHED")
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_LISTENER_REATTACH_FAILED error=${e.javaClass.simpleName}")
            if (listenerRegistration == null) {
                scheduleRealtimeReattach()
            }
        }
    }

    /**
     * Registers ONE default-network callback for the process (guarded, API 24+ only). Its
     * onAvailable does nothing unless the re-attach retry cap was reached, and then triggers at
     * most one recovery per [NETWORK_RECOVERY_DEBOUNCE_MS]. No polling, no timers.
     */
    private fun registerNetworkRecoveryCallback(app: Context) {
        if (networkRecoveryCallback != null) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            // registerDefaultNetworkCallback needs API 24; the resume check still recovers.
            Log.i(TAG, "REMOTE_CONFIG_NETWORK_CALLBACK_SKIPPED reason=api_level")
            return
        }
        synchronized(networkRecoveryLock) {
            if (networkRecoveryCallback != null) return
            try {
                val appCtx = app.applicationContext
                val cm = appCtx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                if (cm == null) {
                    Log.w(TAG, "REMOTE_CONFIG_NETWORK_CALLBACK_SKIPPED reason=no_connectivity_service")
                    return
                }
                val cb = object : ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: Network) {
                        onNetworkAvailableForRecovery()
                    }
                }
                cm.registerDefaultNetworkCallback(cb)
                networkRecoveryCallback = cb
                Log.i(TAG, "REMOTE_CONFIG_NETWORK_CALLBACK_REGISTERED")
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_CONFIG_NETWORK_CALLBACK_REGISTER_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** ConnectivityManager thread: gate on the exhausted flag + 60 s debounce, then hop to [executor]. */
    private fun onNetworkAvailableForRecovery() {
        try {
            if (!reattachExhausted) return
            synchronized(networkRecoveryLock) {
                val now = SystemClock.elapsedRealtime()
                if (now - lastNetworkRecoveryElapsedMs < NETWORK_RECOVERY_DEBOUNCE_MS) {
                    Log.d(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY_SKIPPED reason=debounce")
                    return
                }
                lastNetworkRecoveryElapsedMs = now
            }
            executor.execute { recoverAfterNetworkAvailable() }
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY_DISPATCH_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * Runs on [executor]. Resets the retry budget, re-attaches the listener if it is missing and
     * runs the normal throttled `fetchAndActivate` (30-minute minimum interval; never fetch(0)).
     */
    private fun recoverAfterNetworkAvailable() {
        try {
            // Resume/onUpdate may have recovered while this was queued.
            if (!reattachExhausted) return
            val app = appContext
            if (app == null) {
                Log.w(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY_SKIPPED reason=no_context")
                return
            }
            reattachAttempt = 0
            reattachExhausted = false
            ensureLoadedSync(app)
            if (FirebaseApp.getApps(app).isEmpty()) {
                FirebaseApp.initializeApp(app)
            }
            val rc = FirebaseRemoteConfig.getInstance()
            if (listenerRegistration == null) {
                attachRealtimeListener(app, rc)
                if (listenerRegistration == null) {
                    // Attach threw (already logged): use the normal finite backoff from 5 s.
                    scheduleRealtimeReattach()
                }
            }
            Log.i(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY attached=${listenerRegistration != null}")
            rc.fetchAndActivate()
                .addOnCompleteListener(executor) { task ->
                    if (task.isSuccessful) {
                        applyActivatedConfig(app, rc)
                    } else {
                        Log.w(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY_FETCH_FAILED")
                    }
                }
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_NETWORK_RECOVERY_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun applyActivatedConfig(app: Context, rc: FirebaseRemoteConfig) {
        try {
            val store = engine ?: return
            val all = rc.all

            // 1. Master + dynamic per-bank ON/OFF switches (extensible to any future bank slug).
            val master = rc.getBoolean(RemoteConfigKeys.MASTER_ENABLED)
            val perBank = LinkedHashMap<String, Boolean>()
            for (bank in SignedPatternValidator.KNOWN_BANK_REQUIRED_GROUPS.keys) {
                perBank[bank] = rc.getBoolean(RemoteConfigKeys.bankSwitchKey(bank))
            }
            for ((key, value) in all) {
                val slug = RemoteConfigKeys.extractBankSlugFromSwitchKey(key) ?: continue
                perBank[slug] = try {
                    value.asBoolean()
                } catch (e: Exception) {
                    Log.w(TAG, "REMOTE_BANK_SWITCH_PARSE_FAILED bank=$slug error=${e.javaClass.simpleName}")
                    false
                }
            }
            val switchesSaved = store.updateSwitches(master, perBank)
            if (!switchesSaved) {
                Log.w(TAG, "REMOTE_SWITCHES_PERSIST_FAILED")
            }

            // 2. Signed `parser_patterns` bundle (verified even before switches flip ON).
            val rawPatterns = rc.getString(RemoteConfigKeys.PARSER_PATTERNS)
            val rawSig = rc.getString(RemoteConfigKeys.PARSER_PATTERNS_SIG)
            if (rawPatterns.isNotBlank() || rawSig.isNotBlank()) {
                when (val result = store.applySignedPayload(rawPatterns, rawSig, appVersionCode)) {
                    is PatternStoreEngine.ApplyResult.Applied ->
                        Log.i(TAG, "REMOTE_PATTERNS_APPLIED version=${result.version} banks=${result.bankCount}")
                    is PatternStoreEngine.ApplyResult.NoChange ->
                        Log.d(TAG, "REMOTE_PATTERNS_UNCHANGED version=${result.version}")
                    is PatternStoreEngine.ApplyResult.Rejected ->
                        Log.w(TAG, "REMOTE_PATTERNS_REJECTED reason=${result.reason}")
                }
            }

            // 3. Maintenance mode (1-click Firebase toggle).
            val nextMaint = MaintenanceState(
                enabled = rc.getBoolean(RemoteConfigKeys.MAINTENANCE_ENABLED),
                message = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    rc.getString(RemoteConfigKeys.MAINTENANCE_MESSAGE),
                ),
            )
            val prevMaint = maintenanceState
            if (nextMaint != prevMaint) {
                maintenanceState = nextMaint
                val maintSaved = persistence?.putBatch(
                    strings = mapOf(KEY_MAINT_MESSAGE to nextMaint.message),
                    booleans = mapOf(KEY_MAINT_ENABLED to nextMaint.enabled),
                ) ?: false
                Log.i(TAG, "MAINTENANCE_STATE_CHANGED enabled=${nextMaint.enabled} persisted=$maintSaved")

                // Pause/resume Firestore network so Maintenance keeps zero cloud sharing.
                if (nextMaint.enabled) {
                    setFirestoreNetworkPaused(app, paused = true)
                    try {
                        RequestWatch.stop()
                        OfferStatusWatch.onPause()
                    } catch (e: Exception) {
                        Log.w(TAG, "MAINTENANCE_WATCH_PAUSE_FAILED error=${e.javaClass.simpleName}")
                    }
                } else if (prevMaint.enabled) {
                    setFirestoreNetworkPaused(app, paused = false)
                    try {
                        // Durable WorkManager + fast MatchKick so offline/headless phones catch up.
                        PaymentMatchWorker.scheduleNow(app)
                        MatchKick.kick(app, "maintenance_end", expedite = true)
                    } catch (e: Exception) {
                        Log.w(TAG, "MAINTENANCE_RESUME_KICK_FAILED error=${e.javaClass.simpleName}")
                    }
                }

                try {
                    uiMaintenanceListener?.invoke(nextMaint)
                } catch (e: Exception) {
                    Log.w(TAG, "MAINTENANCE_UI_NOTIFY_FAILED error=${e.javaClass.simpleName}")
                }
            }

            // 4. O97 Force/Soft update numbers. UI-only: capture, SQLite and matching never read them.
            // Firebase keeps the activated values on disk, so Airplane Mode does not clear them.
            val nextUpdate = AppUpdateState(
                minSupportedBuild = rc.getLong(RemoteConfigKeys.APP_MIN_SUPPORTED_BUILD).coerceAtLeast(0L),
                latestBuild = rc.getLong(RemoteConfigKeys.APP_LATEST_BUILD).coerceAtLeast(0L),
                url = rc.getString(RemoteConfigKeys.APP_UPDATE_URL).trim()
                    .take(RemoteConfigKeys.MAX_APP_UPDATE_URL_CHARS),
                messageAm = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    rc.getString(RemoteConfigKeys.APP_UPDATE_MESSAGE_AM),
                ),
                messageEn = RemoteConfigKeys.sanitizeMaintenanceMessage(
                    rc.getString(RemoteConfigKeys.APP_UPDATE_MESSAGE_EN),
                ),
            )
            if (nextUpdate != appUpdateState) {
                appUpdateState = nextUpdate
                // Written only when a value changed, so the next cold start blocks from frame one.
                val updSaved = persistence?.putBatch(
                    strings = mapOf(
                        KEY_UPD_MIN to nextUpdate.minSupportedBuild.toString(),
                        KEY_UPD_LATEST to nextUpdate.latestBuild.toString(),
                        KEY_UPD_URL to nextUpdate.url,
                        KEY_UPD_MSG_AM to nextUpdate.messageAm,
                        KEY_UPD_MSG_EN to nextUpdate.messageEn,
                    ),
                    booleans = emptyMap(),
                ) ?: false
                Log.i(
                    TAG,
                    "APP_UPDATE_STATE_CHANGED min=${nextUpdate.minSupportedBuild} " +
                        "latest=${nextUpdate.latestBuild} installed=$appVersionCode persisted=$updSaved",
                )
                try {
                    uiAppUpdateListener?.invoke(nextUpdate)
                } catch (e: Exception) {
                    Log.w(TAG, "APP_UPDATE_UI_NOTIFY_FAILED error=${e.javaClass.simpleName}")
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_APPLY_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun setFirestoreNetworkPaused(app: Context, paused: Boolean) {
        if (paused == firestoreNetworkPausedByMaintenance) return
        try {
            if (FirebaseApp.getApps(app).isEmpty()) return
            val db = FirebaseFirestore.getInstance()
            if (paused) {
                db.disableNetwork()
                firestoreNetworkPausedByMaintenance = true
                Log.i(TAG, "MAINTENANCE_FIRESTORE_NETWORK_DISABLED")
            } else {
                db.enableNetwork()
                firestoreNetworkPausedByMaintenance = false
                Log.i(TAG, "MAINTENANCE_FIRESTORE_NETWORK_ENABLED")
            }
        } catch (e: Exception) {
            Log.w(TAG, "MAINTENANCE_FIRESTORE_NETWORK_TOGGLE_FAILED paused=$paused error=${e.javaClass.simpleName}")
        }
    }

    private fun readVersionCode(app: Context): Long {
        return try {
            @Suppress("DEPRECATION")
            val info = app.packageManager.getPackageInfo(app.packageName, 0)
            PackageInfoCompat.getLongVersionCode(info)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_VERSION_CODE_READ_FAILED error=${e.javaClass.simpleName}")
            // Fail closed: unknown app version fails any minAppVersionCode >= 1 check.
            0L
        }
    }

    private class AndroidPatternPersistence(context: Context) : PatternPersistence {
        private val app = context.applicationContext
        @Volatile private var cachedPrefs: SharedPreferences? = null

        private fun prefs(): SharedPreferences {
            cachedPrefs?.let { return it }
            return synchronized(this) {
                cachedPrefs?.let { return@synchronized it }
                val created = try {
                    val masterKey = MasterKey.Builder(app)
                        .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                        .build()
                    EncryptedSharedPreferences.create(
                        app,
                        PREFS_FILE,
                        masterKey,
                        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
                    )
                } catch (e: Exception) {
                    Log.w(TAG, "REMOTE_PREFS_FALLBACK error=${e.javaClass.simpleName}")
                    // Use a dedicated plain file name so Keystore recovery never collides with it.
                    app.getSharedPreferences(PREFS_FILE_PLAIN, Context.MODE_PRIVATE)
                }
                cachedPrefs = created
                created
            }
        }

        override fun getString(key: String): String? = try {
            prefs().getString(key, null)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_PREFS_READ_STR_FAILED key=$key error=${e.javaClass.simpleName}")
            null
        }

        override fun getBoolean(key: String, defaultValue: Boolean): Boolean = try {
            prefs().getBoolean(key, defaultValue)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_PREFS_READ_BOOL_FAILED key=$key error=${e.javaClass.simpleName}")
            defaultValue
        }

        override fun putBatch(strings: Map<String, String?>, booleans: Map<String, Boolean>): Boolean {
            return try {
                val editor = prefs().edit()
                for ((k, v) in strings) {
                    if (v == null) editor.remove(k) else editor.putString(k, v)
                }
                for ((k, v) in booleans) {
                    editor.putBoolean(k, v)
                }
                editor.commit()
            } catch (e: Exception) {
                Log.w(TAG, "REMOTE_PREFS_WRITE_FAILED error=${e.javaClass.simpleName}")
                false
            }
        }
    }
}
