package com.example.paybirr

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SubscriptionManager
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.firebase.auth.FirebaseAuth
import java.util.concurrent.Executors

/**
 * PR 2 — owner-only SIM lock (`subscriptionId`), fully on the phone and offline.
 *
 * - At OTP + PIN the owner's active SIM subscription ids are stored per uid
 *   ([EncryptedPrefsManager.setSimLockIds]); they never leave the phone and are never logged.
 * - Check 1: [SubscriptionManager.OnSubscriptionsChangedListener] ([ensureWatching]).
 * - Check 2: every bank notification, before its content is read ([evaluateForCapture]).
 * - An unregistered NEW subscription id → capture stops at once and the owner is fully
 *   signed out ([handleNewSimSignOut]). No SIM, no permission, no registration or an
 *   unreadable list only PAUSE capture (never a sign-out).
 */
object SimLock {
    private const val TAG = "PaybirrSimLock"

    enum class Decision {
        OK,
        PAUSE_NO_PERMISSION,
        PAUSE_NOT_REGISTERED,
        PAUSE_UNREADABLE,
        PAUSE_NO_SIM,
        SIGN_OUT_NEW_SIM,
    }

    /**
     * Pure rule. [registered] null = this uid has no registration yet; [active] null = the
     * SIM list could not be read. Sign-out happens ONLY when an active id is not registered.
     */
    internal fun decide(permissionGranted: Boolean, registered: Set<Int>?, active: Set<Int>?): Decision =
        when {
            !permissionGranted -> Decision.PAUSE_NO_PERMISSION
            registered == null -> Decision.PAUSE_NOT_REGISTERED
            active == null -> Decision.PAUSE_UNREADABLE
            active.isEmpty() -> Decision.PAUSE_NO_SIM
            active.any { it !in registered } -> Decision.SIGN_OUT_NEW_SIM
            else -> Decision.OK
        }

    private val lock = Any()
    private val worker = Executors.newSingleThreadExecutor()
    @Volatile private var watching = false
    private var listener: SubscriptionManager.OnSubscriptionsChangedListener? = null

    /** Set by MainActivity while Flutter is on screen; called on the main thread. */
    @Volatile var foregroundSignOutListener: (() -> Unit)? = null

    fun hasPermission(context: Context): Boolean = try {
        ContextCompat.checkSelfPermission(context, Manifest.permission.READ_PHONE_STATE) ==
            PackageManager.PERMISSION_GRANTED
    } catch (e: Exception) {
        Log.w(TAG, "SIM_PERMISSION_CHECK_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** Active subscription ids; empty = no SIM; null = unreadable. Never logged. */
    @SuppressLint("MissingPermission")
    fun readActiveIds(context: Context): Set<Int>? {
        if (!hasPermission(context)) return null
        return try {
            val sm = context.applicationContext
                .getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                ?: return null
            val list = sm.activeSubscriptionInfoList ?: return emptySet()
            list.mapNotNull { info ->
                info?.subscriptionId?.takeIf { it != SubscriptionManager.INVALID_SUBSCRIPTION_ID }
            }.toSet()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_LIST_READ_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    fun evaluate(context: Context, uid: String): Decision {
        val granted = hasPermission(context)
        val registered = EncryptedPrefsManager.getSimLockIds(context, uid)
        val active = if (granted) readActiveIds(context) else null
        return decide(granted, registered, active)
    }

    /**
     * Check 2 (capture worker thread): OK = the notification may be read. A new SIM signs
     * out here and now; any error fails closed as a pause.
     */
    fun evaluateForCapture(context: Context, uid: String): Decision {
        val decision = try {
            evaluate(context, uid)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_CAPTURE_CHECK_FAILED error=${e.javaClass.simpleName}")
            Decision.PAUSE_UNREADABLE
        }
        if (decision == Decision.SIGN_OUT_NEW_SIM) handleNewSimSignOut(context, uid)
        return decision
    }

    enum class RegisterResult { REGISTERED, ALREADY, NO_PERMISSION, FAILED }

    /**
     * [replace] = after OTP + PIN: the current SIMs replace the old list (no permission →
     * old list removed, so capture stays paused until it is granted). Otherwise (PIN unlock
     * migration / Home card) only a missing list is created; an existing one never changes.
     */
    fun register(context: Context, uid: String, replace: Boolean): RegisterResult = try {
        if (!hasPermission(context)) {
            if (replace) EncryptedPrefsManager.clearSimLockIds(context, uid)
            RegisterResult.NO_PERMISSION
        } else if (!replace && EncryptedPrefsManager.getSimLockIds(context, uid) != null) {
            RegisterResult.ALREADY
        } else {
            val active = readActiveIds(context)
            if (active == null) {
                if (replace) EncryptedPrefsManager.clearSimLockIds(context, uid)
                RegisterResult.FAILED
            } else if (EncryptedPrefsManager.setSimLockIds(context, uid, active)) {
                Log.i(TAG, "SIM_REGISTERED count=${active.size} replace=$replace")
                RegisterResult.REGISTERED
            } else {
                RegisterResult.FAILED
            }
        }
    } catch (e: Exception) {
        Log.w(TAG, "SIM_REGISTER_FAILED error=${e.javaClass.simpleName}")
        RegisterResult.FAILED
    }

    fun isRegistered(context: Context, uid: String): Boolean = try {
        EncryptedPrefsManager.getSimLockIds(context, uid) != null
    } catch (e: Exception) {
        Log.w(TAG, "SIM_REGISTRATION_READ_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** Check 1: one process-wide listener (idempotent; kept for the process lifetime). */
    fun ensureWatching(context: Context) {
        val app = context.applicationContext
        if (Looper.myLooper() != Looper.getMainLooper()) {
            Handler(Looper.getMainLooper()).post { ensureWatching(app) }
            return
        }
        synchronized(lock) {
            if (watching) return
            try {
                val sm = app.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                    ?: return
                val l = object : SubscriptionManager.OnSubscriptionsChangedListener() {
                    override fun onSubscriptionsChanged() {
                        worker.execute { checkNow(app) }
                    }
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    sm.addOnSubscriptionsChangedListener(worker, l)
                } else {
                    @Suppress("DEPRECATION")
                    sm.addOnSubscriptionsChangedListener(l)
                }
                listener = l
                watching = true
                Log.i(TAG, "SIM_WATCH_STARTED")
            } catch (e: Exception) {
                Log.w(TAG, "SIM_WATCH_START_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** Worker thread: acts only for a signed-in owner with a live capture scope. */
    private fun checkNow(context: Context) {
        try {
            val uid = FirebaseAuth.getInstance().currentUser?.uid?.takeIf { it.isNotBlank() } ?: return
            if (EncryptedPrefsManager.getValidScope(context, uid) == null) return
            val decision = evaluate(context, uid)
            Log.i(TAG, "SIM_CHECK source=SUBSCRIPTIONS_CHANGED decision=${decision.name}")
            if (decision == Decision.SIGN_OUT_NEW_SIM) handleNewSimSignOut(context, uid)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_CHECK_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * Same clean exit as PR 1's background displacement, offline: close the capture gate,
     * stop workers, clear the scope (SQLite rows stay, G1), leave a notice for LoginPage
     * and sign out of Firebase. Flutter finishes `signOutFully(clearRememberedPhone: true)`.
     */
    fun handleNewSimSignOut(context: Context, uid: String) {
        val app = context.applicationContext
        synchronized(lock) {
            val stillSignedIn = try {
                FirebaseAuth.getInstance().currentUser?.uid == uid
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_AUTH_READ_FAILED error=${e.javaClass.simpleName}")
                true
            }
            if (!stillSignedIn) return
            Log.w(TAG, "SIM_NEW_SUBSCRIPTION action=SIGN_OUT")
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
            EncryptedPrefsManager.recordSimLockNotice(app)
            try {
                FirebaseAuth.getInstance().signOut()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_FIREBASE_FAILED error=${e.javaClass.simpleName}")
            }
        }
        val callback = foregroundSignOutListener ?: return
        Handler(Looper.getMainLooper()).post {
            try {
                callback()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_UI_NOTIFY_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }
}
