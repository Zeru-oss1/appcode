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
import com.google.android.gms.tasks.Tasks
import com.google.firebase.auth.FirebaseAuth
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * PR 2 — owner-only SIM lock (`subscriptionId`), fully on the phone and offline.
 *
 * - At OTP + PIN the owner's active SIM subscription ids are stored per uid
 *   ([EncryptedPrefsManager.writeSimLockIds]); they never leave the phone and are never logged.
 * - Check 1: [SubscriptionManager.OnSubscriptionsChangedListener] ([ensureWatching]).
 * - Check 2: every bank notification, before its content is read ([evaluateForCapture]),
 *   again before every SQLite insert ([stillEligibleForStore]) and before sharing
 *   ([PaymentMatchRunner]).
 * - An unregistered NEW subscription id → capture stops at once and the owner is fully
 *   signed out ([handleNewSimSignOut]). No SIM, no permission, no/unfinished/damaged
 *   registration or an unreadable list only PAUSE capture and sharing (never a sign-out).
 */
object SimLock {
    private const val TAG = "PaybirrSimLock"

    enum class Decision {
        OK,
        PAUSE_NO_PERMISSION,
        PAUSE_REGISTRATION_UNREADABLE,
        PAUSE_REGISTRATION_PENDING,
        PAUSE_NOT_REGISTERED,
        PAUSE_UNREADABLE,
        PAUSE_NO_SIM,
        SIGN_OUT_NEW_SIM,
    }

    /**
     * Pure rule. [registered] null = this uid has no registration yet; [active] null = the
     * SIM list could not be read. Sign-out happens ONLY when an active id is not registered.
     * [registrationUnreadable] = the stored list is damaged/unreadable; [pending] = an OTP
     * happened and the replacement list is not written yet. Both only pause.
     */
    internal fun decide(
        permissionGranted: Boolean,
        registered: Set<Int>?,
        active: Set<Int>?,
        registrationUnreadable: Boolean = false,
        pending: Boolean = false,
    ): Decision =
        when {
            !permissionGranted -> Decision.PAUSE_NO_PERMISSION
            registrationUnreadable -> Decision.PAUSE_REGISTRATION_UNREADABLE
            pending -> Decision.PAUSE_REGISTRATION_PENDING
            registered == null -> Decision.PAUSE_NOT_REGISTERED
            active == null -> Decision.PAUSE_UNREADABLE
            active.isEmpty() -> Decision.PAUSE_NO_SIM
            active.any { it !in registered } -> Decision.SIGN_OUT_NEW_SIM
            else -> Decision.OK
        }

    // Registration changes and destructive sign-out share one lock, so a sign-out decided
    // from a list that was just replaced never runs. The UI-thread listener setup uses its
    // own lock and never waits for that work.
    private val enforceLock = Any()
    private val watchLock = Any()
    private val worker = Executors.newSingleThreadExecutor()
    @Volatile private var watching = false
    private var listener: SubscriptionManager.OnSubscriptionsChangedListener? = null
    @Volatile private var lastKnownPermission: Boolean? = null

    // In-memory copy of a confirmed list (per process), so the per-notification check does
    // not open encrypted storage each time. Only a real, non-pending list is cached;
    // [cacheLock] is a leaf lock and a read that raced with a change never wins.
    private class Cached(val uid: String, val ids: Set<Int>)
    private val cacheLock = Any()
    private var cacheGeneration = 0L
    @Volatile private var cached: Cached? = null

    private fun record(context: Context, uid: String): EncryptedPrefsManager.SimLockRecord {
        val c = cached
        if (c != null && c.uid == uid) {
            return EncryptedPrefsManager.SimLockRecord(EncryptedPrefsManager.SimLockStored.IDS, c.ids, false)
        }
        val generation = synchronized(cacheLock) { cacheGeneration }
        val rec = EncryptedPrefsManager.readSimLock(context, uid)
        if (rec.stored == EncryptedPrefsManager.SimLockStored.IDS && !rec.pending) {
            synchronized(cacheLock) {
                if (cacheGeneration == generation) cached = Cached(uid, rec.ids)
            }
        }
        return rec
    }

    private fun invalidateCache() {
        synchronized(cacheLock) {
            cacheGeneration++
            cached = null
        }
    }

    /** Set by MainActivity while Flutter is on screen; called on the main thread with the notice (`uid` or `uid|auth_time`). */
    @Volatile var foregroundSignOutListener: ((String) -> Unit)? = null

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
            // null = service unavailable (or "none" on old Android): unreadable, never an
            // empty registration. A real empty list stays empty (no SIM).
            val list = sm.activeSubscriptionInfoList ?: return null
            list.mapNotNull { info ->
                info?.subscriptionId?.takeIf { it != SubscriptionManager.INVALID_SUBSCRIPTION_ID }
            }.toSet()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_LIST_READ_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    private fun decideFor(context: Context, uid: String, rec: EncryptedPrefsManager.SimLockRecord): Decision {
        val granted = hasPermission(context)
        return decide(
            permissionGranted = granted,
            registered = if (rec.stored == EncryptedPrefsManager.SimLockStored.IDS) rec.ids else null,
            active = if (granted) readActiveIds(context) else null,
            registrationUnreadable = rec.stored == EncryptedPrefsManager.SimLockStored.UNREADABLE,
            pending = rec.pending,
        )
    }

    fun evaluate(context: Context, uid: String): Decision = decideFor(context, uid, record(context, uid))

    /**
     * Check 2 (capture worker thread / match worker): OK = may read or share. A new SIM signs
     * out here and now; any error fails closed as a pause.
     */
    fun evaluateForCapture(context: Context, uid: String): Decision {
        val decision = try {
            evaluate(context, uid)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_CAPTURE_CHECK_FAILED error=${e.javaClass.simpleName}")
            Decision.PAUSE_UNREADABLE
        }
        if (decision == Decision.SIGN_OUT_NEW_SIM) {
            try {
                handleNewSimSignOut(context, uid)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_DISPATCH_FAILED error=${e.javaClass.simpleName}")
            }
        }
        return decision
    }

    /** Store gate (capture worker): true only while this notification may still be saved. */
    fun stillEligibleForStore(context: Context, uid: String): Boolean = try {
        evaluateForCapture(context, uid) == Decision.OK
    } catch (e: Exception) {
        Log.w(TAG, "SIM_STORE_CHECK_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /**
     * Last capture gate. Registration and a destructive SIM sign-out use [enforceLock], so
     * holding it through the SQLite write means neither can replace/unpause a list between
     * the final check and the insert. Lock order is enforceLock → captureWriteLock everywhere.
     */
    fun <T> storeWhileEligible(
        context: Context,
        uid: String,
        isScopeCurrent: () -> Boolean,
        onSimBlocked: () -> Unit,
        store: () -> T,
    ): T? = synchronized(enforceLock) {
        if (!isScopeCurrent()) return@synchronized null
        if (!stillEligibleForStore(context, uid)) {
            onSimBlocked()
            return@synchronized null
        }
        EncryptedPrefsManager.storeWhileCaptureIsCurrent(
            isCurrent = {
                isScopeCurrent() && evaluate(context, uid) == Decision.OK
            },
            store = store,
        )
    }

    enum class RegisterResult { REGISTERED, ALREADY, NO_PERMISSION, FAILED }

    /** Real OTP verified for [uid]: the old list is no longer trusted until replaced. */
    fun markReplacePending(context: Context, uid: String): Boolean = synchronized(enforceLock) {
        try {
            invalidateCache()
            EncryptedPrefsManager.markSimLockPending(context, uid)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_PENDING_MARK_FAILED error=${e.javaClass.simpleName}")
            false
        } finally {
            // A4: a read that started during the write must not leave the old list cached.
            invalidateCache()
        }
    }

    /**
     * [replace] = after OTP + PIN; a stored pending mark (OTP whose replacement did not finish,
     * e.g. app closed on the permission dialog or role chosen later) counts the same. Then the
     * current SIMs replace the old list; without permission or a readable non-empty list the
     * old list is removed and the pending mark stays (capture paused, login allowed).
     * Otherwise (PIN unlock migration / Home card) only a never-registered uid gets a list;
     * an existing or damaged list is never changed without OTP.
     */
    fun register(context: Context, uid: String, replace: Boolean): RegisterResult =
        synchronized(enforceLock) {
            try {
                invalidateCache()
                // A replacement may start ONLY after its durable pause marker exists.
                // Otherwise a failed list write could silently leave the old list trusted.
                if (replace && !EncryptedPrefsManager.markSimLockPending(context, uid)) {
                    Log.w(TAG, "SIM_REGISTER_BLOCKED reason=PENDING_MARK_FAILED")
                    return@synchronized RegisterResult.FAILED
                }
                val rec = EncryptedPrefsManager.readSimLock(context, uid)
                val effectiveReplace = replace || rec.pending
                when {
                    !effectiveReplace && rec.stored != EncryptedPrefsManager.SimLockStored.NONE ->
                        if (rec.stored == EncryptedPrefsManager.SimLockStored.IDS) RegisterResult.ALREADY
                        else RegisterResult.FAILED
                    !hasPermission(context) -> {
                        if (effectiveReplace) EncryptedPrefsManager.clearSimLockIds(context, uid)
                        RegisterResult.NO_PERMISSION
                    }
                    else -> {
                        val active = readActiveIds(context)
                        if (active.isNullOrEmpty()) {
                            if (effectiveReplace) EncryptedPrefsManager.clearSimLockIds(context, uid)
                            Log.i(TAG, "SIM_REGISTER_SKIPPED reason=${if (active == null) "UNREADABLE" else "NO_SIM"}")
                            RegisterResult.FAILED
                        } else if (EncryptedPrefsManager.writeSimLockIds(context, uid, active)) {
                            Log.i(TAG, "SIM_REGISTERED count=${active.size} replace=$effectiveReplace")
                            RegisterResult.REGISTERED
                        } else {
                            // A failed commit can alter SharedPreferences' in-memory copy.
                            // Reassert the durable pause; a successful pre-mark means a
                            // restart also sees PENDING instead of trusting the old list.
                            if (effectiveReplace) {
                                EncryptedPrefsManager.markSimLockPending(context, uid)
                            }
                            Log.w(TAG, "SIM_REGISTER_WRITE_FAILED")
                            RegisterResult.FAILED
                        }
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "SIM_REGISTER_FAILED error=${e.javaClass.simpleName}")
                RegisterResult.FAILED
            } finally {
                invalidateCache()
            }
        }

    /** Registered = a confirmed list exists and no replacement is pending. */
    fun isRegistered(context: Context, uid: String): Boolean = try {
        val rec = record(context, uid)
        rec.stored == EncryptedPrefsManager.SimLockStored.IDS && !rec.pending
    } catch (e: Exception) {
        Log.w(TAG, "SIM_REGISTRATION_READ_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /** Delete Account: removes only this uid's list + pending mark. */
    fun deleteForAccount(context: Context, uid: String): Boolean = synchronized(enforceLock) {
        try {
            invalidateCache()
            EncryptedPrefsManager.deleteSimLockForAccount(context, uid)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_DELETE_FAILED error=${e.javaClass.simpleName}")
            false
        } finally {
            invalidateCache()
        }
    }

    /**
     * B5 (owner 2026-12-04): may the owner come back with the PIN only? Side-effect free
     * (never signs out, never registers). The decision name only; no SIM id leaves here.
     */
    fun pinReturnDecision(context: Context, uid: String): Decision = try {
        evaluate(context, uid)
    } catch (e: Exception) {
        Log.w(TAG, "SIM_RETURN_CHECK_FAILED error=${e.javaClass.simpleName}")
        Decision.PAUSE_UNREADABLE
    }

    /**
     * A1: auth_time (seconds) of [uid]'s live session from the cached ID token, so the
     * notice names the session it signs out. Never on the main thread; short wait; null
     * when unknown (Flutter then treats the notice as older than any later OTP + PIN).
     */
    private fun sessionAuthTimeSec(uid: String): Long? {
        if (Looper.myLooper() == Looper.getMainLooper()) return null
        return try {
            val user = FirebaseAuth.getInstance().currentUser ?: return null
            if (user.uid != uid) return null
            val token = Tasks.await(user.getIdToken(false), 1500, TimeUnit.MILLISECONDS)
            (token.claims["auth_time"] as? Number)?.toLong()?.takeIf { it > 0L }
                ?: token.authTimestamp.takeIf { it > 0L }
        } catch (e: Exception) {
            Log.w(TAG, "SIM_SIGNOUT_AUTH_TIME_UNAVAILABLE error=${e.javaClass.simpleName}")
            null
        }
    }

    /**
     * Check 1: one process-wide listener (idempotent; kept for the process lifetime). If an
     * older Android refused it before the permission was granted, a later call retries.
     */
    fun ensureWatching(context: Context) {
        val app = context.applicationContext
        if (Looper.myLooper() != Looper.getMainLooper()) {
            Handler(Looper.getMainLooper()).post { ensureWatching(app) }
            return
        }
        synchronized(watchLock) {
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

    /**
     * App on screen again (e.g. back from Android Settings): (re)start the listener, check
     * the current SIM at once (no bank notification needed) and, if the permission came
     * back, look again at still-visible notifications for this shop.
     */
    fun onAppResumed(context: Context) {
        val app = context.applicationContext
        ensureWatching(app)
        worker.execute {
            try {
                val granted = hasPermission(app)
                val regained = granted && lastKnownPermission == false
                lastKnownPermission = granted
                val decision = checkNow(app)
                if (regained && decision == Decision.OK) onEligibilityRestored(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_RESUME_CHECK_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    /** After a successful registration: listener on, immediate check, visible SMS rescanned. */
    fun onRegistered(context: Context) {
        val app = context.applicationContext
        ensureWatching(app)
        worker.execute {
            try {
                if (checkNow(app) == Decision.OK) onEligibilityRestored(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_POST_REGISTER_CHECK_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }

    // Still-visible notifications pass the normal scope + SIM + bank gates (this shop only);
    // waiting payments are retried by the normal match run.
    private fun onEligibilityRestored(app: Context) {
        try {
            PaybirrNotificationListenerService.requestRecoveryFromApp()
        } catch (e: Exception) {
            Log.w(TAG, "SIM_RECOVERY_REQUEST_FAILED error=${e.javaClass.simpleName}")
        }
        try {
            MatchKick.kick(app, "sim_lock_ok", expedite = true)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_MATCH_KICK_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** Worker thread: acts only for a signed-in owner with a live capture scope. */
    private fun checkNow(context: Context): Decision? {
        return try {
            val uid = FirebaseAuth.getInstance().currentUser?.uid?.takeIf { it.isNotBlank() } ?: return null
            if (EncryptedPrefsManager.getValidScope(context, uid) == null) return null
            val decision = evaluate(context, uid)
            Log.i(TAG, "SIM_CHECK decision=${decision.name}")
            if (decision == Decision.SIGN_OUT_NEW_SIM) handleNewSimSignOut(context, uid)
            decision
        } catch (e: Exception) {
            Log.w(TAG, "SIM_CHECK_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /**
     * Same clean exit as PR 1's background displacement, offline: close the capture gate,
     * stop workers, clear the scope (SQLite rows stay, G1), leave a notice (with the uid)
     * for LoginPage and sign out of Firebase. Flutter finishes
     * `signOutFully(clearRememberedPhone: true)` and clears the notice only after that.
     */
    fun handleNewSimSignOut(context: Context, uid: String) {
        val app = context.applicationContext
        // Read before the lock: a slow token read never holds up registration/capture.
        val authTimeSec = sessionAuthTimeSec(uid)
        synchronized(enforceLock) {
            // A2: if the signed-in account cannot be read, nobody is signed out here (it
            // could be a different, newer account). Capture stays closed anyway: this
            // decision is not OK, so the notification is not stored or shared.
            val stillSignedIn = try {
                FirebaseAuth.getInstance().currentUser?.uid == uid
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_AUTH_READ_FAILED error=${e.javaClass.simpleName}")
                false
            }
            if (!stillSignedIn) return
            // Recheck from storage (not the cache) while no registration can change: a
            // decision made from a list that OTP + PIN has just replaced must not sign out.
            val current = try {
                invalidateCache()
                decideFor(app, uid, EncryptedPrefsManager.readSimLock(app, uid))
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_RECHECK_FAILED error=${e.javaClass.simpleName}")
                Decision.PAUSE_UNREADABLE
            }
            if (current != Decision.SIGN_OUT_NEW_SIM) {
                Log.i(TAG, "SIM_SIGNOUT_SKIPPED reason=${current.name}")
                return
            }
            Log.w(TAG, "SIM_NEW_SUBSCRIPTION action=SIGN_OUT")
            // Persist the forced-out UID BEFORE any destructive cleanup. If the process is
            // interrupted below, start-up still knows exactly which account must finish the
            // offline sign-out and show the blank LoginPage. No SIM id is stored in the notice.
            if (!EncryptedPrefsManager.recordSimLockNotice(app, uid, authTimeSec)) {
                Log.w(TAG, "SIM_SIGNOUT_NOTICE_NOT_PERSISTED")
            }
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
                DisabledBanksStore.reset(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_SCOPE_CLEAR_FAILED error=${e.javaClass.simpleName}")
            }
            // MatchKick.stopAll also ends the old account's offer watch; the on-screen
            // OfferStatusWatch state is left alone so a re-login in the open app resumes it.
            try {
                MatchKick.stopAll(app)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
            }
            try {
                FirebaseAuth.getInstance().signOut()
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_FIREBASE_FAILED error=${e.javaClass.simpleName}")
            }
        }
        val callback = foregroundSignOutListener ?: return
        val notice = EncryptedPrefsManager.simLockNoticeValue(uid, authTimeSec)
        Handler(Looper.getMainLooper()).post {
            try {
                callback(notice)
            } catch (e: Exception) {
                Log.w(TAG, "SIM_SIGNOUT_UI_NOTIFY_FAILED error=${e.javaClass.simpleName}")
            }
        }
    }
}
