package com.example.paybirr

import android.Manifest
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SubscriptionManager
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * PR 2 — offline owner SIM lock (Android `subscriptionId`, owner phones only).
 *
 * - After OTP + PIN the owner's active subscription IDs are stored on this phone only
 *   (EncryptedPrefsManager, per uid). They never go to Firestore or logs.
 * - An unregistered subscription ID (swapped SIM or a new SIM in the empty slot) →
 *   capture/sharing stop at once and the owner is fully signed out, with no network.
 * - Fewer registered SIMs (0 SIM, airplane mode, slow 2nd SIM after reboot, same SIM
 *   re-inserted) never signs out. 0 SIM / missing permission / unreadable state only
 *   pause capture until the registered state returns.
 * - The SIM phone number is never read.
 *
 * Per-uid state (plain prefs, no secrets): absent = owner from before this version
 * (capture continues until the next PIN unlock enrols), "required" = must enrol
 * (capture paused), "enrolled" = registered IDs are in EncryptedPrefsManager.
 */
object OwnerSimLock {
    private const val TAG = "PaybirrSimLock"
    private const val STATE_PREFS = "paybirr_owner_sim_lock"
    private const val KEY_STATE_PREFIX = "state_"
    private const val STATE_REQUIRED = "required"
    private const val STATE_ENROLLED = "enrolled"
    private const val KEY_SIGNOUT_NOTICE_AT = "signout_notice_at_ms"

    enum class Decision(val wire: String) {
        ALLOW("allow"),
        GRACE_ALLOW("grace"),
        PAUSE_NOT_REGISTERED("not_registered"),
        PAUSE_NO_PERMISSION("no_permission"),
        PAUSE_NO_SIM("no_sim"),
        PAUSE_READ_FAILED("read_failed"),
        SIGN_OUT("sign_out"),
    }

    /** Pure rule (unit-tested). [registered] null = never enrolled. [active] null = unreadable. */
    internal fun decide(
        registered: Set<Int>?,
        required: Boolean,
        hasPermission: Boolean,
        active: Set<Int>?,
    ): Decision {
        if (registered == null) {
            return if (required) Decision.PAUSE_NOT_REGISTERED else Decision.GRACE_ALLOW
        }
        if (!hasPermission) return Decision.PAUSE_NO_PERMISSION
        if (active == null) return Decision.PAUSE_READ_FAILED
        if (active.isEmpty()) return Decision.PAUSE_NO_SIM
        if (active.any { it !in registered }) return Decision.SIGN_OUT
        return Decision.ALLOW
    }

    internal fun isCaptureDecision(decision: Decision): Boolean =
        decision == Decision.ALLOW || decision == Decision.GRACE_ALLOW

    private val simExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "paybirr-sim-lock").apply { isDaemon = true }
    }
    private val signOutRunning = AtomicBoolean(false)
    private val watchStarted = AtomicBoolean(false)
    @Volatile private var cachedUid: String? = null
    @Volatile private var cachedIds: Set<Int>? = null
    @Volatile private var lastDecision: Decision? = null

    /** MainActivity sets this while Flutter is on screen; called after a SIM sign-out. */
    @Volatile var uiSignOutListener: (() -> Unit)? = null

    private fun statePrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(STATE_PREFS, Context.MODE_PRIVATE)

    fun hasPermission(context: Context): Boolean = try {
        ContextCompat.checkSelfPermission(
            context.applicationContext,
            Manifest.permission.READ_PHONE_STATE,
        ) == PackageManager.PERMISSION_GRANTED
    } catch (e: Exception) {
        Log.w(TAG, "SIM_PERMISSION_CHECK_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** Active subscription IDs, or null when they cannot be read (fail closed by caller). */
    private fun readActiveIds(context: Context): Set<Int>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) return null
        if (!hasPermission(context)) return null
        return try {
            val sm = context.applicationContext
                .getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                ?: return null
            @Suppress("MissingPermission")
            val list = sm.activeSubscriptionInfoList ?: emptyList()
            list.map { it.subscriptionId }.filter { it >= 0 }.toSet()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_READ_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    private fun registeredIds(context: Context, uid: String): Set<Int>? {
        if (cachedUid == uid) cachedIds?.let { return it }
        val ids = EncryptedPrefsManager.readOwnerSimIds(context, uid)
        if (ids != null) {
            cachedIds = ids
            cachedUid = uid
        }
        return ids
    }

    /** Current rule for [uid] without side effects. Any error → PAUSE_READ_FAILED. */
    fun evaluate(context: Context, uid: String): Decision = try {
        when (statePrefs(context).getString(KEY_STATE_PREFIX + uid, null)) {
            null -> Decision.GRACE_ALLOW
            STATE_REQUIRED -> Decision.PAUSE_NOT_REGISTERED
            else -> {
                // Enrolled but the IDs are unreadable (Keystore) → paused, never "legacy".
                val registered = registeredIds(context, uid) ?: emptySet()
                if (registered.isEmpty()) {
                    Decision.PAUSE_READ_FAILED
                } else {
                    decide(registered, true, hasPermission(context), readActiveIds(context))
                }
            }
        }
    } catch (e: Exception) {
        Log.w(TAG, "SIM_EVALUATE_FAILED error=${e.javaClass.simpleName}")
        Decision.PAUSE_READ_FAILED
    }

    /** Capture / sharing gate used by the listener, matcher and sync (owner scope only). */
    fun isCaptureAllowed(context: Context, uid: String?): Boolean {
        if (uid.isNullOrBlank()) return false
        return isCaptureDecision(evaluate(context, uid))
    }

    /**
     * Evaluates and acts: SIGN_OUT → full native sign-out; paused → allowed again →
     * recover still-showing SMS and resume matching. Worker threads only.
     */
    fun enforce(context: Context, uid: String?): Decision {
        if (uid.isNullOrBlank()) return Decision.PAUSE_READ_FAILED
        val decision = evaluate(context, uid)
        val previous = lastDecision
        lastDecision = decision
        if (decision == Decision.SIGN_OUT) {
            signOutForUnregisteredSim(context, uid)
        } else if (decision == Decision.ALLOW && previous != null && !isCaptureDecision(previous)) {
            Log.i(TAG, "SIM_LOCK_RESUMED")
            try {
                PaybirrNotificationListenerService.requestRecoveryAfterSimLockResume()
                MatchKick.kick(context.applicationContext, "sim_lock_resumed", expedite = true, alsoMatch = true)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_LOCK_RESUME_KICK_FAILED error=${e.javaClass.simpleName}")
            }
        }
        return decision
    }

    private fun currentUid(context: Context): String? = try {
        if (FirebaseApp.getApps(context.applicationContext).isEmpty()) {
            FirebaseApp.initializeApp(context.applicationContext)
        }
        FirebaseAuth.getInstance().currentUser?.uid?.takeIf { it.isNotBlank() }
    } catch (e: Exception) {
        Log.w(TAG, "SIM_AUTH_READ_FAILED error=${e.javaClass.simpleName}")
        null
    }

    /** For Flutter: enforce for the signed-in uid on the SIM worker and reply its wire name. */
    fun checkAsync(context: Context, uid: String, reply: (String) -> Unit) {
        val app = context.applicationContext
        simExecutor.execute {
            val wire = try {
                if (currentUid(app) != uid) "signed_out" else enforce(app, uid).wire
            } catch (e: Exception) {
                Log.w(TAG, "SIM_CHECK_FAILED error=${e.javaClass.simpleName}")
                Decision.PAUSE_READ_FAILED.wire
            }
            reply(wire)
        }
    }

    /**
     * After OTP + PIN (or a PIN unlock that must enrol): store the active SIM IDs.
     * Returns "registered", "no_permission", "no_sim", "unsupported" or "failed".
     */
    fun registerAsync(context: Context, uid: String, reply: (String) -> Unit) {
        val app = context.applicationContext
        simExecutor.execute {
            val wire = try {
                register(app, uid)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_REGISTER_FAILED error=${e.javaClass.simpleName}")
                "failed"
            }
            reply(wire)
        }
    }

    private fun register(context: Context, uid: String): String {
        if (currentUid(context) != uid) return "failed"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) return "unsupported"
        if (!hasPermission(context)) return "no_permission"
        val active = readActiveIds(context) ?: return "failed"
        if (active.isEmpty()) return "no_sim"
        if (!EncryptedPrefsManager.saveOwnerSimIds(context, uid, active)) return "failed"
        cachedUid = uid
        cachedIds = active
        if (!statePrefs(context).edit().putString(KEY_STATE_PREFIX + uid, STATE_ENROLLED).commit()) {
            return "failed"
        }
        Log.i(TAG, "SIM_REGISTERED count=${active.size}")
        enforce(context, uid)
        return "registered"
    }

    /** Owner declined / could not enrol: capture stays paused until enrolment. */
    fun markRequired(context: Context, uid: String): Boolean = try {
        val prefs = statePrefs(context)
        if (prefs.getString(KEY_STATE_PREFIX + uid, null) == STATE_ENROLLED) {
            true
        } else {
            prefs.edit().putString(KEY_STATE_PREFIX + uid, STATE_REQUIRED).commit()
        }
    } catch (e: Exception) {
        Log.w(TAG, "SIM_MARK_REQUIRED_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** Atomically reads and clears the "signed out because of a new SIM" notice. */
    fun consumeSignOutNotice(context: Context): Boolean = try {
        val prefs = statePrefs(context)
        val at = prefs.getLong(KEY_SIGNOUT_NOTICE_AT, 0L)
        if (at > 0L && !prefs.edit().remove(KEY_SIGNOUT_NOTICE_AT).commit()) {
            Log.w(TAG, "SIM_NOTICE_CLEAR_NOT_PERSISTED")
        }
        at > 0L
    } catch (e: Exception) {
        Log.w(TAG, "SIM_NOTICE_CONSUME_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /**
     * Same native teardown as a PR 1 background displacement (SQLite rows kept, G1),
     * plus Firebase sign-out. Idempotent; only for the uid that is still signed in.
     */
    private fun signOutForUnregisteredSim(context: Context, uid: String) {
        if (!signOutRunning.compareAndSet(false, true)) return
        val app = context.applicationContext
        try {
            if (currentUid(app) != uid) return
            Log.w(TAG, "SIM_LOCK_SIGN_OUT reason=UNREGISTERED_SIM")
            try {
                EncryptedPrefsManager.pauseCapture(app, uid)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_PAUSE_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                FirestoreSyncWorker.cancel(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_WORK_CANCEL_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                if (EncryptedPrefsManager.clearBusinessScope(app)) {
                    EncryptedPrefsManager.clearCaptureControlsOnFullSignOut(app)
                }
                RemotePatternSync.resetAllowedBanksOnSignOut(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_SCOPE_CLEAR_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                MatchKick.stopAll(app)
                OfferStatusWatch.onPause()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                statePrefs(app).edit().putLong(KEY_SIGNOUT_NOTICE_AT, System.currentTimeMillis()).commit()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_NOTICE_SAVE_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                FirebaseAuth.getInstance().signOut()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_FIREBASE_FAILED error=${e.javaClass.simpleName}")
            }
            lastDecision = null
            try {
                uiSignOutListener?.invoke()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_UI_PUSH_FAILED error=${e.javaClass.simpleName}")
            }
        } finally {
            signOutRunning.set(false)
        }
    }

    /**
     * Check 1: Android SIM-change callback (also fires once on registration). One
     * listener per process; created on the main thread (older APIs need its Looper).
     */
    fun startWatching(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP_MR1) return
        val app = context.applicationContext
        if (Looper.myLooper() != Looper.getMainLooper()) {
            Handler(Looper.getMainLooper()).post { startWatching(app) }
            return
        }
        if (!watchStarted.compareAndSet(false, true)) return
        try {
            val sm = app.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
            if (sm == null) {
                watchStarted.set(false)
                return
            }
            val listener = object : SubscriptionManager.OnSubscriptionsChangedListener() {
                override fun onSubscriptionsChanged() {
                    simExecutor.execute {
                        try {
                            val uid = currentUid(app) ?: return@execute
                            enforce(app, uid)
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_CHANGE_CHECK_FAILED error=${e.javaClass.simpleName}")
                        }
                    }
                }
            }
            @Suppress("DEPRECATION")
            sm.addOnSubscriptionsChangedListener(listener)
            Log.i(TAG, "SIM_WATCH_STARTED")
        } catch (e: Exception) {
            watchStarted.set(false)
            Log.w(TAG, "SIM_WATCH_START_FAILED error=${e.javaClass.simpleName}")
        }
    }
}
