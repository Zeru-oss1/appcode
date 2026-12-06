package com.example.paybirr

import android.app.Notification
import android.content.Intent
import android.app.Person
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.SystemClock
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import java.util.concurrent.atomic.AtomicBoolean

/**
 * NATIVE KOTLIN NOTIFICATION LISTENER - SECURE ARCHITECTURE
 *
 * CRITICAL FIXES:
 * 1. Firebase initialization in Service context
 * 2. Cryptographic auth check (FirebaseAuth.currentUser)
 * 3. Dual-key storage (business_id + auth_uid) for cross-account protection
 * 4. Fail-closed if unauthenticated (Rule 2)
 *
 * G1 / O12 (capture scope, RDP-30):
 * - The UID-bound scope (business_id + business_owner_uid + scope_established_at)
 *   is checked right after the package gate and BEFORE any notification content
 *   (title, text, extras) is read. No valid scope -> nothing is read or stored.
 * - Replay protection: a notification posted before the scope was established
 *   (postTime) is dropped, and MessagingStyle messages whose own timestamp is
 *   before the scope are dropped too.
 * - Stale protection: the scope is re-checked right before the SQLite insert.
 *
 * CONSTRAINT: NO SharedPreferences business_id fallback.
 * If FirebaseAuth.currentUser is null, SMS is DROPPED.
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"

        // O41 / O17 (owner's decision 2026-10-12): a sender is trusted ONLY by an EXACT
        // match in this table (real SMS sender ID -> provider). No "contains", no names.
        // To add a bank later: add ONE line with its real sender ID, verified from a real
        // SMS sample (Rule 2 - never guessed), plus its parser in NativePaymentParser.
        private val PROVIDER_BY_SENDER_ID = mapOf(
            "127" to "telebirr",
            // O94 (owner 2026-11-10): the CBE SMS notification title is exactly "CBE"; 3 real samples.
            "cbe" to "cbe",
            // O95 (owner 2026-11-20): the BOA (Bank of Abyssinia) SMS notification title is
            // exactly "BOA"; 2 real samples. Premium bank: the plan is enforced on the server
            // (firestore.rules bankAllowedForShop) — this phone always records the payment.
            "boa" to "boa",
            // O95 (owner 2026-11-20): the Awash SMS notification title is exactly "AWASH BANK"
            // (capital letters; compared after normalizeSender → lower case); 2 real receiver
            // samples. Premium bank: the plan is enforced on the server (bankAllowedForShop).
            "awash bank" to "awash",
        )

        // SMS-source FALLBACK ONLY (see classifySmsSource): exact stock OEM/Google SMS
        // app IDs, consulted only when Android cannot report a default SMS app.
        // Never a substitute for the default-app check; never matched by name fragment.
        private val TRUSTED_SMS_PACKAGES = setOf(
            "com.samsung.android.messaging",
            "com.google.android.apps.messaging",
            "com.android.mms",
            "com.miui.sms",
            "com.huawei.sms",
            "com.oppo.mms",
            "com.vivo.mms",
            "com.oneplus.mms",
            "com.sonyericsson.conversations",
            "com.lge.message"
        )

        // O8: capture work runs off the main thread on ONE process-wide worker — never one per
        // service instance and never shut down — so work stays serial and in order across
        // service recreation. offer() never blocks; 64 waiting notifications is far above any
        // real SMS burst, and a full queue is logged and covered by a recovery scan.
        private const val QUEUE_CAPACITY = 64
        // Recovery re-reads SMS notifications still showing. Bounded in age and count; the
        // atomic dedup store and replay protection stop any recount.
        private const val RECOVERY_LOOKBACK_MS = 12L * 60L * 60L * 1000L
        private const val RECOVERY_MAX_ITEMS = 20
        // SQLite busy_timeout already waits up to 5 s per attempt; two short extra tries.
        private val STORE_LOCK_RETRY_DELAYS_MS = longArrayOf(250L, 1_000L)

        private const val DIAG_TAG = "PaybirrCaptureDiag"

        @Volatile private var connectedListener: PaybirrNotificationListenerService? = null
        private val recoveryPending = AtomicBoolean(false)
        // Read and written only on the capture worker thread.
        private var recoveryRunning = false
        private var recoveryStoreFailed = false

        private val captureQueue = CaptureQueue<CaptureWork>(
            capacity = QUEUE_CAPACITY,
            threadName = "paybirr-capture",
            handler = { work -> handleWork(work) },
            onIdle = { runRecoveryIfPending() },
            onFailure = { code -> Log.w(DIAG_TAG, "$code callback=${CaptureCallbackId.current()}") },
        )

        private fun handleWork(work: CaptureWork) {
            when (work) {
                is CaptureWork.Live ->
                    CaptureCallbackId.bind(work.callbackId) { work.service.processLive(work) }
                CaptureWork.Recovery -> runRecoveryIfPending()
            }
        }

        /**
         * PR 2: the SIM lock became OK again (permission back / SIMs registered). Re-scans the
         * still-visible notifications through the normal scope + SIM + bank gates. No-op when
         * the listener is not connected (its next connect scans anyway).
         */
        fun requestRecoveryFromApp() {
            if (connectedListener == null) return
            requestRecovery()
        }

        /** Never blocks. If the queue is full, the busy worker runs the scan when it drains. */
        private fun requestRecovery() {
            recoveryPending.set(true)
            if (!captureQueue.offer(CaptureWork.Recovery)) {
                Log.w(DIAG_TAG, "CAPTURE_RECOVERY_DEFERRED reason=QUEUE_FULL callback=${CaptureCallbackId.current()}")
            }
        }

        /** Worker thread. At most one scan per request; a scan never re-arms itself. */
        private fun runRecoveryIfPending() {
            if (!recoveryPending.compareAndSet(true, false)) return
            val listener = connectedListener
            if (listener == null) {
                // The next onListenerConnected asks again.
                Log.w(DIAG_TAG, "CAPTURE_RECOVERY_SKIPPED reason=NOT_CONNECTED callback=0")
                return
            }
            recoveryRunning = true
            recoveryStoreFailed = false
            try {
                listener.recoverActiveNotifications()
            } finally {
                recoveryRunning = false
            }
        }
    }

    private var firebaseAuth: FirebaseAuth? = null

    // Verbose capture diagnostics follow the build type: ON for debuggable builds
    // (owner `flutter run` device tests), OFF for release builds. Failure markers
    // (diagnosticFailure) are emitted regardless, so production errors stay visible.
    private val verboseDiagnostics: Boolean by lazy {
        try {
            (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        } catch (e: Exception) {
            Log.w(TAG, "CAPTURE_DIAGNOSTIC_MODE_UNKNOWN error=${e.javaClass.simpleName}")
            false
        }
    }

    // Process-local callback id only, never a payment or user identifier. O8: bound per thread
    // (CaptureCallbackId), so main-thread and worker lines of one notification share one id.
    private fun diagnostic(code: String) {
        if (!verboseDiagnostics) return
        Log.i(DIAG_TAG, "$code callback=${CaptureCallbackId.current()}")
    }

    // Always emitted: fixed failure code, status or exception class only.
    private fun diagnosticFailure(code: String) {
        Log.w(DIAG_TAG, "$code callback=${CaptureCallbackId.current()}")
    }

    /**
     * G1: the capture scope for THIS callback, or null (fail closed).
     * Requires a signed-in FirebaseAuth user AND a complete scope bound to that uid.
     * Reads no notification content. Logs fixed codes only.
     */
    private fun resolveCaptureScope(): EncryptedPrefsManager.BusinessScope? {
        return try {
            val authUid = firebaseAuth?.currentUser?.uid
            if (authUid.isNullOrBlank()) {
                diagnosticFailure("CAPTURE_AUTH_MISSING")
                return null
            }
            val scope = EncryptedPrefsManager.getValidScope(applicationContext, authUid)
            if (scope == null) {
                diagnosticFailure("CAPTURE_SCOPE_MISSING")
                return null
            }
            // PR 2 SIM lock (check 2): before any notification content is read. A new,
            // unregistered SIM signs the owner out right here (offline); no SIM, no
            // permission or no registration only pause capture.
            val sim = SimLock.evaluateForCapture(applicationContext, authUid)
            if (sim != SimLock.Decision.OK) {
                diagnosticFailure("CAPTURE_SIM_BLOCKED reason=${sim.name}")
                return null
            }
            diagnostic("CAPTURE_SCOPE_PRESENT")
            scope
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_SCOPE_CHECK_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /** G1: true only if the same uid, business and binding time are still current. */
    private fun isScopeStillCurrent(scope: EncryptedPrefsManager.BusinessScope): Boolean {
        return try {
            val current = EncryptedPrefsManager.getValidScope(
                applicationContext,
                firebaseAuth?.currentUser?.uid,
            )
            current != null &&
                current.ownerUid == scope.ownerUid &&
                current.businessId == scope.businessId &&
                current.establishedAtMs == scope.establishedAtMs
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_SCOPE_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    private enum class SmsSource { DEFAULT_SMS_APP, TRUSTED_FALLBACK, REJECTED }

    /**
     * Decides whether a notification comes from the phone's SMS app BEFORE any
     * notification text is read.
     *
     * 1. Android reports a default SMS app -> only that exact package is accepted.
     *    It is re-read on every callback, so a default-app change applies at once.
     * 2. Lookup failed or no default reported -> only an exact TRUSTED_SMS_PACKAGES
     *    entry is accepted (fallback). Unknown packages are never trusted, and name
     *    fragments such as "sms", "messaging" or "mms" grant nothing.
     *
     * Unrelated packages (VPN, system, other apps) return REJECTED without any log.
     */
    // "No default SMS app known" is reported once per transition, not per callback.
    @Volatile private var defaultSmsUnavailableReported = false

    private fun classifySmsSource(sourcePackage: String): SmsSource {
        var lookupError: String? = null
        val defaultSmsPackage = try {
            Telephony.Sms.getDefaultSmsPackage(applicationContext)
        } catch (e: Exception) {
            lookupError = e.javaClass.simpleName
            null
        }

        if (!defaultSmsPackage.isNullOrBlank()) {
            defaultSmsUnavailableReported = false
            if (sourcePackage == defaultSmsPackage) return SmsSource.DEFAULT_SMS_APP
            // A known SMS app that is not the current default: one verbose marker only.
            if (TRUSTED_SMS_PACKAGES.contains(sourcePackage)) {
                diagnostic("CAPTURE_PACKAGE_REJECTED reason=NOT_DEFAULT_SMS_APP")
            }
            return SmsSource.REJECTED
        }

        if (!defaultSmsUnavailableReported) {
            defaultSmsUnavailableReported = true
            val reason = if (lookupError != null) "LOOKUP_FAILED" else "NO_DEFAULT"
            diagnosticFailure(
                "CAPTURE_DEFAULT_SMS_UNAVAILABLE reason=$reason" +
                    " error=${lookupError ?: "NONE"} fallback=TRUSTED_EXACT_ONLY"
            )
        }

        if (!TRUSTED_SMS_PACKAGES.contains(sourcePackage)) return SmsSource.REJECTED
        diagnostic("CAPTURE_SMS_SOURCE_FALLBACK_ACCEPTED")
        return SmsSource.TRUSTED_FALLBACK
    }

    override fun onListenerDisconnected() {
        diagnosticFailure("LISTENER_DISCONNECTED")
        if (connectedListener === this) connectedListener = null
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        diagnostic("LISTENER_DESTROYED")
        // O8: queued work is NOT cleared here; it keeps running on the process-wide worker.
        val pending = captureQueue.depth()
        if (pending > 0) diagnosticFailure("CAPTURE_QUEUE_PENDING_AT_DESTROY depth=$pending")
        if (connectedListener === this) connectedListener = null
        MatchKick.stopNetworkWatch(applicationContext)
        super.onDestroy()
    }

    override fun onCreate() {
        super.onCreate()
        diagnostic("LISTENER_CREATED")
        
        // FIX #1: Initialize Firebase in Service context
        try {
            FirebaseApp.initializeApp(applicationContext)
            firebaseAuth = FirebaseAuth.getInstance()
            Log.d(TAG, "✅ Firebase initialized in Service")
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_FIREBASE_INIT_FAILED error=${e.javaClass.simpleName}")
        }

        // Task 9: start signed Remote Config real-time listener & load cached verified patterns.
        try {
            RemotePatternSync.start(applicationContext)
        } catch (e: Exception) {
            diagnosticFailure("REMOTE_CONFIG_START_FAILED error=${e.javaClass.simpleName}")
        }
        
        NotificationProcessor.start(applicationContext)
        // Owner 2026-11-01 (§7l): network back → waiting payments go out at once.
        MatchKick.startNetworkWatch(applicationContext)
        // PR 2 SIM lock (check 1): SIM added/changed → checked at once, even offline.
        try {
            SimLock.ensureWatching(applicationContext)
        } catch (e: Exception) {
            diagnosticFailure("SIM_WATCH_START_FAILED error=${e.javaClass.simpleName}")
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "🟢 NotificationListenerService onStartCommand()")
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? {
        Log.d(TAG, "🟢 NotificationListenerService Bound to system")
        return super.onBind(intent)
    }

    override fun onListenerConnected() {
        diagnostic("LISTENER_CONNECTED")
        NotificationProcessor.start(applicationContext)
        // O8: a (re)connect follows a process kill, reboot, force-stop relaunch or rebind —
        // pick up payment SMS still showing that were never stored (on the capture worker).
        connectedListener = this
        requestRecovery()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        CaptureCallbackId.bind(CaptureCallbackId.allocate()) { acceptOnMainThread(sbn) }
    }

    /**
     * O8: the only capture step left on the main thread — cheap and content-free. Scope crypto,
     * parsing, SQLite and signals run on the capture worker ([processLive]).
     */
    private fun acceptOnMainThread(sbn: StatusBarNotification?) {
        // ── 1. SMS source gate — runs FIRST ──
        // Unrelated notifications (VPN, system, other apps) stop here: no notification
        // text, sender check, parsing, database or sync work, and no diagnostic output.
        // Android still delivers the callback; only the app's own work is skipped.
        if (sbn == null) return
        val packageName = sbn.packageName ?: return
        val smsSource = classifySmsSource(packageName)
        if (smsSource == SmsSource.REJECTED) return

        diagnostic("CAPTURE_CALLBACK_RECEIVED")
        diagnostic("CAPTURE_PACKAGE_GATE_PASSED source=${smsSource.name}")

        // Bound to the account signed in NOW (in-memory read, no notification content). The
        // worker stores it only if this same uid still owns the current scope (G1).
        val uidAtPost = try {
            firebaseAuth?.currentUser?.uid?.takeIf { it.isNotBlank() }
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_SCOPE_CHECK_FAILED error=${e.javaClass.simpleName}")
            null
        }
        if (uidAtPost == null) {
            diagnosticFailure("CAPTURE_AUTH_MISSING")
            return
        }

        val work = CaptureWork.Live(
            service = this,
            sbn = sbn,
            callbackId = CaptureCallbackId.current(),
            uidAtPost = uidAtPost,
            enqueuedAtElapsed = SystemClock.elapsedRealtime(),
        )
        if (captureQueue.offer(work)) {
            diagnostic("CAPTURE_QUEUED depth=${captureQueue.depth()}")
        } else {
            diagnosticFailure("CAPTURE_QUEUE_FULL action=RECOVER_AFTER_DRAIN")
            requestRecovery()
        }
    }

    /** O8, worker thread: the G1 scope gate for a waiting notification, then capture. */
    private fun processLive(work: CaptureWork.Live) {
        try {
            diagnostic("CAPTURE_DEQUEUED waitMs=${SystemClock.elapsedRealtime() - work.enqueuedAtElapsed}")

            // ── 1b. CAPTURE SCOPE GATE (G1, fail closed) ──
            // Runs BEFORE any notification content is read. Logged out, no business,
            // incomplete scope or another owner's scope -> drop: nothing read, stored,
            // queued or synced.
            val scope = resolveCaptureScope() ?: return
            when (queuedScopeDecision(work.uidAtPost, work.sbn.postTime, scope.ownerUid, scope.establishedAtMs)) {
                QueuedScopeDecision.STORE -> captureFromNotification(work.sbn, scope)
                // Sign-out or account switch while it waited: never written to the new account.
                QueuedScopeDecision.DROP_ACCOUNT_CHANGED ->
                    diagnosticFailure("CAPTURE_SCOPE_CHANGED action=DROP_WHILE_QUEUED")
                // Replay protection: a notification posted before this scope existed (e.g. an
                // old grouped SMS re-posted after login) is never assigned to this owner.
                QueuedScopeDecision.DROP_BEFORE_SCOPE ->
                    diagnosticFailure("CAPTURE_REPLAY_BEFORE_SCOPE source=POST_TIME")
                QueuedScopeDecision.DROP_SCOPE_MISSING -> diagnosticFailure("CAPTURE_SCOPE_MISSING")
            }
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_PERSISTENCE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * Worker thread. [scope] has passed the G1 gate for [sbn]. Shared by live and recovered
     * notifications: reads content, parses, stores, then signals.
     */
    private fun captureFromNotification(sbn: StatusBarNotification, scope: EncryptedPrefsManager.BusinessScope) {
        val timestamp = sbn.postTime

        val notification = sbn.notification
        val extras = notification.extras

        // ── 2. Determine Sender Identity ──
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val bigTitle = extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString() ?: ""
        val sender = if (title.isNotBlank()) title else bigTitle
        if (verboseDiagnostics) {
            logSenderShape(title, bigTitle, sender)
            logNotificationShape(notification)
        }
        
        val provider = providerForSender(sender)
        if (provider == null) {
            diagnostic("CAPTURE_SENDER_REJECTED")
            return
        }
        if (DisabledBanksStore.isDisabled(applicationContext, scope.businessId, provider)) {
            diagnostic("CAPTURE_BANK_DISABLED")
            return
        }
        val bankReEnabledAtMs = DisabledBanksStore.reEnabledAtMs(applicationContext, scope.businessId, provider)
        val effectiveNotBeforeMs = maxOf(scope.establishedAtMs, bankReEnabledAtMs)
        if (bankReEnabledAtMs > 0L && timestamp > 0L && timestamp < bankReEnabledAtMs) {
            diagnostic("CAPTURE_REPLAY_BEFORE_BANK_ENABLED")
            return
        }
        diagnostic("CAPTURE_SENDER_GATE_PASSED")
        if (verboseDiagnostics) logRealSenderShape(notification, provider)

        // ── 3. Deep Extraction ──
        // One notification can carry SEVERAL SMS bodies, so each is kept separate.
        val extracted = extractSegments(notification, effectiveNotBeforeMs)
        val segments = extracted.segments
        if (segments.isEmpty()) {
            diagnostic("CAPTURE_SEGMENTS_EMPTY")
            return
        }

        diagnostic("CAPTURE_SEGMENTS_EXTRACTED count=${segments.size}")
        if (verboseDiagnostics) {
            segments.forEachIndexed { index, segment -> logSegmentShape(index, segment.text) }
        }

        // ── 4. PARSE + STORE under the scope resolved in 1b (Rule 2: Fail-Closed) ──
        try {
            // The provider comes ONLY from the exact sender table (O41); normalizeSender
            // already removed Samsung's invisible Unicode format marks.
            val providerHint = provider
            diagnostic("CAPTURE_PROVIDER_ROUTE route=${providerRoute(providerHint)}")
            // O132: parse EVERY incoming payment in EVERY segment (a BigText or grouped
            // notification may join multiple SMS or mix outgoing + incoming).
            val parsedSegments = segments.flatMap { seg ->
                NativePaymentParser.parseAll(providerHint, seg.text).map { seg to it }
            }
            val results = parsedSegments.map { it.second }
            results.forEach { result ->
                diagnostic("CAPTURE_PARSE_RESULT status=${result.status.name}")
                if (result.status != NativePaymentParser.ParseStatus.PARSED) {
                    diagnostic("CAPTURE_PARSE_REJECTED status=${result.status.name}")
                }
                diagnostic("CAPTURE_REFERENCE_CHECK present=${!result.transactionId.isNullOrBlank()}")
            }
            val parsedRaw = parsedSegments.filter { it.second.status == NativePaymentParser.ParseStatus.PARSED }
            // Deduplicate mirror copies within THIS notification by (provider, reference),
            // keeping the timed MessagingStyle copy first and flagging any amount/sender
            // disagreement for owner review instead of picking silently.
            val dedupedParsed = NotificationSegments.deduplicateParsed(
                parsedRaw.map { (seg, res) ->
                    NotificationSegments.ParsedEntry(
                        payload = seg to res,
                        providerId = res.providerId,
                        reference = res.transactionId,
                        amountMinor = res.amountMinor,
                        senderName = res.senderName,
                        messageTimeMs = seg.messageTimeMs,
                    )
                }
            )
            val isOutgoingNotification =
                results.any { it.status == NativePaymentParser.ParseStatus.OUTGOING_REJECTED }

            // Real payments win. When nothing parsed, ONE row keeps the message visible
            // instead of dropping it silently — except for a pure outgoing transfer.
            if (dedupedParsed.isNotEmpty()) {
                val skippedPartial = parsedSegments.count { (_, res) ->
                    res.status != NativePaymentParser.ParseStatus.PARSED &&
                        res.status != NativePaymentParser.ParseStatus.OUTGOING_REJECTED &&
                        res.status != NativePaymentParser.ParseStatus.PROVIDER_UNSUPPORTED
                }
                if (skippedPartial > 0) diagnostic("CAPTURE_PARTIAL_SKIPPED count=$skippedPartial")
            }
            val toStore: List<StoreItem> = when {
                dedupedParsed.isNotEmpty() -> dedupedParsed.map {
                    StoreItem(it.payload.first, it.payload.second, it.mirrorConflict)
                }
                isOutgoingNotification -> emptyList()
                else -> parsedSegments
                    .filterNot { it.second.status == NativePaymentParser.ParseStatus.PROVIDER_UNSUPPORTED }
                    .take(1)
                    .map { StoreItem(it.first, it.second) }
            }
            if (toStore.isEmpty()) {
                diagnostic("CAPTURE_NOTHING_ELIGIBLE_TO_STORE")
                return
            }

            // O120: an older SMS re-shown by a notification update keeps its own time. The
            // newest time counts every MessagingStyle message (also blank/duplicate ones); a
            // payment read from a timeless mirror is matched to its message by reference.
            val newestMessageTime = extracted.newestMessageTimeMs
            // Every MessagingStyle message with its own time and every reference parsed from it.
            val timedRefs = extracted.timedMessages.flatMap { seg ->
                val messageTime = seg.messageTimeMs ?: 0L
                NativePaymentParser.parseAll(providerHint, seg.text)
                    .mapNotNull { res -> res.transactionId?.takeIf { it.isNotBlank() }?.let { messageTime to it } }
            }
            val olderMessages = timedRefs.filter { newestMessageTime != null && it.first < newestMessageTime }
            // O120/D4 (owner 2026-11-10): fail-closed SMS count for banks that print no time (CBE, BOA).
            val smsCount = smsCountOf(notification, segments, parsedSegments, providerHint)
            val clockUsable = phoneClockUsableNow()

            // Stale protection: sign-out / account change while this callback ran.
            if (!isScopeStillCurrent(scope)) {
                diagnosticFailure("CAPTURE_SCOPE_CHANGED action=DROP_BEFORE_STORE")
                return
            }

            var insertedAny = false
            var insertedParsed = false
            val db = NativePaymentDatabase(applicationContext)
            try {
                for (item in toStore) {
                    val segment = item.segment
                    val result = item.result
                    diagnostic("CAPTURE_SQLITE_INSERT_STARTED")
                    val storeStartedAt = SystemClock.elapsedRealtime()
                    val bank = PaymentMatcher.bankForProvider(result.providerId)

                    // Owner decision 2026-11-26 (O132 / G1) + O163: for banks that print
                    // their own date/time (Telebirr, Awash), drop any payment whose printed
                    // time is earlier than effectiveNotBeforeMs (max of shop bind time and
                    // bank re-enable time), including inside grouped/BigText notifications.
                    if (
                        result.status == NativePaymentParser.ParseStatus.PARSED &&
                        bank != null && BankEventTime.bankPrintsTime(bank) &&
                        BankEventTime.isBankTimeBeforeScope(result.bankTimeMs, effectiveNotBeforeMs)
                    ) {
                        diagnosticFailure(
                            if (bankReEnabledAtMs > scope.establishedAtMs) {
                                "CAPTURE_REPLAY_BEFORE_BANK_ENABLED source=BANK_TIME"
                            } else {
                                "CAPTURE_REPLAY_BEFORE_SCOPE source=BANK_TIME"
                            }
                        )
                        continue
                    }

                    // O120: own time → stored like an O8 recovered row (own arrival, no live
                    // capture clock, which belongs to the newest message).
                    val ownTime = BankEventTime.ownArrivalForPayment(
                        segment.messageTimeMs, result.transactionId, olderMessages, newestMessageTime, timestamp
                    )
                    if (ownTime != null) diagnostic("CAPTURE_OWN_MESSAGE_TIME")
                    if (verboseDiagnostics) logTimeEvidence(segment, smsCount, notification, sbn.key, timestamp)
                    // O120/D4 (owner 2026-11-10): a bank that prints no time is timed only by trusted
                    // SMS-app evidence; without it the payment is kept but never matched (review).
                    val noBankTime = if (
                        result.status == NativePaymentParser.ParseStatus.PARSED &&
                        bank != null && !BankEventTime.bankPrintsTime(bank)
                    ) {
                        val reference = result.transactionId?.takeIf { it.isNotBlank() }
                        BankEventTime.noBankTimeArrival(
                            segment.messageTimeMs,
                            reference?.let { ref -> timedRefs.filter { it.second == ref }.minOfOrNull { it.first } },
                            notification.`when`, smsCount, timestamp, effectiveNotBeforeMs, clockUsable,
                        )
                    } else null
                    if (noBankTime != null) diagnostic("CAPTURE_NO_BANK_TIME trust=${noBankTime.trust.name}")
                    // Owner rule (1) + G1 + O163: an SMS from before the shop bind or before
                    // the bank was turned back ON is dropped (never stored).
                    if (noBankTime?.trust == BankEventTime.ArrivalTrust.BEFORE_SCOPE) {
                        diagnosticFailure(
                            if (bankReEnabledAtMs > scope.establishedAtMs) {
                                "CAPTURE_REPLAY_BEFORE_BANK_ENABLED source=WHEN"
                            } else {
                                "CAPTURE_REPLAY_BEFORE_SCOPE source=WHEN"
                            }
                        )
                        continue
                    }
                    if (item.mirrorConflict) {
                        diagnosticFailure("CAPTURE_MIRROR_CONFLICT action=OWNER_REVIEW")
                    }
                    val trustedArrival = noBankTime?.arrivalMs
                    val untrustedTime = noBankTime != null && trustedArrival == null
                    val sourceLabel = when {
                        recoveryRunning -> "RECOVERY"
                        item.mirrorConflict -> "MIRROR_CONFLICT"
                        trustedArrival != null -> "SMS_TIME"
                        untrustedTime -> "UNTRUSTED_TIME"
                        ownTime != null -> "OWN_TIME"
                        else -> "LIVE"
                    }
                    // O8: dedup marker + row (business_id + auth_uid) in ONE transaction.
                    val outcome = storeWithRetry(
                        db, result, scope, trustedArrival ?: ownTime ?: timestamp,
                        recovered = recoveryRunning || ownTime != null || trustedArrival != null,
                        forceSuspect = untrustedTime || item.mirrorConflict,
                    ) ?: continue
                    when (outcome) {
                        NativePaymentDatabase.StoreOutcome.INSERTED -> {
                            insertedAny = true
                            if (result.status == NativePaymentParser.ParseStatus.PARSED) {
                                insertedParsed = true
                            }
                            diagnostic(
                                "CAPTURE_SQLITE_INSERTED status=${result.status.name} " +
                                    "source=$sourceLabel"
                            )
                            diagnostic(
                                "CAPTURE_TIMING stage=STORED storeMs=${SystemClock.elapsedRealtime() - storeStartedAt} " +
                                    "sincePostMs=${System.currentTimeMillis() - timestamp}"
                            )
                        }
                        NativePaymentDatabase.StoreOutcome.DUPLICATE ->
                            diagnosticFailure("CAPTURE_DEDUP_REJECTED reason=DUPLICATE")
                        NativePaymentDatabase.StoreOutcome.LOCKED,
                        NativePaymentDatabase.StoreOutcome.FAILED -> {
                            diagnosticFailure("CAPTURE_SQLITE_NOT_INSERTED reason=${outcome.name}")
                            onStoreFailed()
                        }
                    }
                }
            } finally {
                try {
                    db.close()
                } catch (e: Exception) {
                    diagnosticFailure("CAPTURE_DB_CLOSE_FAILED error=${e.javaClass.simpleName}")
                }
                // ── 5. DECOUPLED SYNC HANDOFF ── emitted ONCE per notification after all rows
                // are committed (also on partial success or mid-loop exception, so already-saved
                // rows are never left waiting for a later trigger).
                if (insertedAny) {
                    emitPostStoreSignals(insertedParsed)
                }
            }
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_PERSISTENCE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * O132: sends UI refresh + background match signals once per notification after rows
     * are committed. Never throws (Rule 8): already-saved rows stay durable in SQLite.
     */
    private fun emitPostStoreSignals(insertedParsed: Boolean) {
        try {
            val signalsStartedAt = SystemClock.elapsedRealtime()
            // Foreground UI refresh is independent of Firestore success.
            // The broadcast carries no payment data or identity; MainActivity
            // converts it to a MethodChannel tick only while Flutter is alive.
            //
            // setPackage MUST be PayBirr's own package (open issue O2).
            applicationContext.sendBroadcast(
                Intent(MainActivity.ACTION_LOCAL_LEDGER_CHANGED)
                    .setPackage(applicationContext.packageName)
            )
            diagnostic("UI_LEDGER_SIGNAL_SENT")

            // Task 9 Maintenance Mode (owner decision 2026-11-28): keep silent local SQLite
            // capture on the owner's phone (Rule 6 — no payment is ever lost), while pausing all
            // matching, employee sharing, and Firestore network kicks until Maintenance turns OFF.
            if (RemotePatternSync.isMaintenanceEnabledBackground(applicationContext)) {
                RemotePatternSync.maybeRefreshDuringMaintenance(applicationContext)
                diagnostic("CAPTURE_MATCH_PAUSED_MAINTENANCE")
                diagnostic("CAPTURE_TIMING stage=SIGNALS_SENT ms=${SystemClock.elapsedRealtime() - signalsStartedAt}")
                return
            }

            // Task 6 part A: background matching (no upload).
            PaymentMatchWorker.scheduleNow(applicationContext)
            if (insertedParsed) {
                // Owner 2026-11-01 (§7l): start matching here, without waiting for
                // WorkManager (the worker above stays as the durable backup), and
                // tell the owner at once if this phone cannot reach the server.
                OwnerWaitNotice.onSmsSaved(applicationContext)
                MatchKick.kick(applicationContext, "sms")
                MatchKick.noticeIfOffline(applicationContext)
            }
            // Task 6 part C (owner D1): no paymentEvents upload any more — the row
            // stays local_only; matching above is the only network work.
            diagnostic("CAPTURE_TIMING stage=SIGNALS_SENT ms=${SystemClock.elapsedRealtime() - signalsStartedAt}")
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_SIGNAL_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /**
     * O8, worker thread. LOCKED is retried a bounded number of times (not during a recovery
     * pass); the G1 scope and current SIM eligibility are rechecked atomically before every
     * attempt. Null = either changed meanwhile; nothing is stored.
     */
    private fun storeWithRetry(
        db: NativePaymentDatabase,
        result: NativePaymentParser.ParseResult,
        scope: EncryptedPrefsManager.BusinessScope,
        postTimeMs: Long,
        recovered: Boolean,
        forceSuspect: Boolean = false,
    ): NativePaymentDatabase.StoreOutcome? {
        val retries = if (recoveryRunning) 0 else STORE_LOCK_RETRY_DELAYS_MS.size
        var attempt = 0
        while (true) {
            val outcome = SimLock.storeWhileEligible(
                context = applicationContext,
                uid = scope.ownerUid,
                isScopeCurrent = { isScopeStillCurrent(scope) },
                onSimBlocked = {
                    diagnosticFailure("CAPTURE_SIM_BLOCKED reason=STORE_RECHECK")
                },
                store = {
                    db.storeCapturedPayment(
                        result, scope.businessId, scope.ownerUid, postTimeMs,
                        recovered = recovered, forceSuspect = forceSuspect,
                    )
                },
            ) ?: run {
                diagnosticFailure("CAPTURE_STORE_ABORTED reason=SCOPE_OR_SIM_CHANGED")
                return null
            }
            if (outcome != NativePaymentDatabase.StoreOutcome.LOCKED || attempt >= retries) {
                return outcome
            }
            diagnosticFailure("CAPTURE_SQLITE_LOCKED action=RETRY attempt=${attempt + 1}")
            try {
                Thread.sleep(STORE_LOCK_RETRY_DELAYS_MS[attempt])
            } catch (e: InterruptedException) {
                Thread.currentThread().interrupt()
                return outcome
            }
            attempt++
        }
    }

    /**
     * O8, worker thread: a failed live save gets one recovery pass after the queue drains.
     * A failure inside a recovery pass ends that pass (a locked DB must not hold the worker).
     */
    private fun onStoreFailed() {
        if (recoveryRunning) {
            recoveryStoreFailed = true
            return
        }
        recoveryPending.set(true)
        diagnosticFailure("CAPTURE_STORE_RETRY action=RECOVER_AFTER_DRAIN")
    }

    /**
     * O8, worker thread: re-reads SMS notifications still showing (after a reconnect, a full
     * queue or a failed save) through the same gates as a live one. Duplicates are refused by
     * the store, so nothing is counted twice. A dismissed notification cannot be recovered.
     */
    private fun recoverActiveNotifications() {
        val active: Array<StatusBarNotification> = try {
            activeNotifications ?: emptyArray<StatusBarNotification>()
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_RECOVERY_FAILED error=${e.javaClass.simpleName}")
            return
        }
        val oldestPostTime = System.currentTimeMillis() - RECOVERY_LOOKBACK_MS
        val allowedByPackage = HashMap<String, Boolean>()
        val candidates = active
            .filter { sbn ->
                val pkg = sbn.packageName ?: return@filter false
                val allowed = allowedByPackage.getOrPut(pkg) {
                    classifySmsSource(pkg) != SmsSource.REJECTED
                }
                allowed && sbn.postTime >= oldestPostTime
            }
            .sortedBy { it.postTime }
            .takeLast(RECOVERY_MAX_ITEMS)
        diagnostic("CAPTURE_RECOVERY_SCAN active=${active.size} candidates=${candidates.size}")

        for (sbn in candidates) {
            if (recoveryStoreFailed) {
                diagnosticFailure("CAPTURE_RECOVERY_STOPPED reason=STORE_FAILED")
                break
            }
            CaptureCallbackId.bind(CaptureCallbackId.allocate()) {
                try {
                    diagnostic("CAPTURE_RECOVERY_ITEM")
                    val scope = resolveCaptureScope()
                    if (scope != null) {
                        // No arrival-time uid exists here: replay protection decides (as before O8).
                        when (queuedScopeDecision(null, sbn.postTime, scope.ownerUid, scope.establishedAtMs)) {
                            QueuedScopeDecision.STORE -> captureFromNotification(sbn, scope)
                            QueuedScopeDecision.DROP_BEFORE_SCOPE ->
                                diagnostic("CAPTURE_REPLAY_BEFORE_SCOPE source=RECOVERY")
                            QueuedScopeDecision.DROP_ACCOUNT_CHANGED,
                            QueuedScopeDecision.DROP_SCOPE_MISSING ->
                                diagnosticFailure("CAPTURE_SCOPE_MISSING")
                        }
                    }
                } catch (e: Exception) {
                    diagnosticFailure("CAPTURE_RECOVERY_FAILED error=${e.javaClass.simpleName}")
                }
            }
        }
    }

    // ── Swipe-away routing diagnostics (STEP 2, diagnostic-only) ──
    // Fixed enums / booleans / counts / exception class names ONLY.
    // Never logs title, sender, SMS text, name, phone, account, amount, balance,
    // reference, auth UID or business ID, and never a hash of any of them.

    private fun logSenderShape(title: String, bigTitle: String, sender: String) {
        try {
            val titleSource = when {
                title.isNotBlank() -> "TITLE"
                bigTitle.isNotBlank() -> "BIG_TITLE"
                else -> "NONE"
            }
            val clean = normalizeSender(sender)
            diagnostic(
                "CAPTURE_SENDER_SHAPE titleSource=$titleSource" +
                    " is127=${clean == "127"}" +
                    " category=${senderCategory(clean)}" +
                    " digitsOnly=${clean.isNotEmpty() && clean.all { it.isDigit() }}"
            )
        } catch (e: Exception) {
            diagnostic("CAPTURE_SENDER_SHAPE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun senderCategory(clean: String): String = when {
        clean.isEmpty() -> "NONE"
        clean == "127" -> "EXACT_127"
        clean.startsWith("telebirr") -> "TELEBIRR_PREFIX"
        clean.contains("telebirr") -> "TELEBIRR_OTHER"
        clean.contains("127") -> "CONTAINS_127"
        clean == "8432" -> "EXACT_8432"
        clean.contains("8432") -> "CONTAINS_8432"
        clean.contains("cbe") || clean.contains("commercial bank of ethiopia") -> "CBE"
        PROVIDER_BY_SENDER_ID.containsKey(clean) -> "EXACT_TRUSTED"
        else -> "UNTRUSTED"
    }

    private fun logNotificationShape(notification: Notification) {
        try {
            val extras = notification.extras
            val groupSummary = (notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0
            val messages = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            val messageCount = messages?.size ?: 0
            val lastMessageSender = (messages?.lastOrNull() as? Bundle)
                ?.getCharSequence("sender")?.toString()
            val lastSenderShape = when {
                messageCount == 0 -> "NO_MESSAGES"
                lastMessageSender.isNullOrBlank() -> "ABSENT"
                normalizeSender(lastMessageSender) == "127" -> "EXACT_127"
                else -> "OTHER"
            }
            val lineCount = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.size ?: 0
            val hasBigText = !extras.getCharSequence(Notification.EXTRA_BIG_TEXT).isNullOrBlank()
            diagnostic(
                "CAPTURE_NOTIFICATION_SHAPE groupSummary=$groupSummary" +
                    " messagingStyle=${messageCount > 0} messages=$messageCount" +
                    " lastMessageSender=$lastSenderShape" +
                    " textLines=$lineCount bigText=$hasBigText"
            )
        } catch (e: Exception) {
            diagnostic("CAPTURE_NOTIFICATION_SHAPE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun logSegmentShape(index: Int, segment: String) {
        try {
            val lower = segment.lowercase()
            val trimmed = segment.trimEnd()
            diagnostic(
                "CAPTURE_SEGMENT_SHAPE index=$index" +
                    " lengthBucket=${lengthBucket(segment.length)}" +
                    " ellipsis=${trimmed.contains('\u2026') || trimmed.endsWith("...")}" +
                    " ethiopic=${segment.any { it in '\u1200'..'\u137F' }}" +
                    " receivedWord=${lower.contains("received")}" +
                    " transferredWord=${lower.contains("transferred")}" +
                    " etbWord=${lower.contains("etb")}" +
                    " amharicReceivedWord=${segment.contains("\u1270\u1240\u1265\u1208\u12CB\u120D")}" +
                    " referenceWord=${lower.contains("transaction number")}"
            )
        } catch (e: Exception) {
            diagnostic("CAPTURE_SEGMENT_SHAPE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun lengthBucket(length: Int): String = when {
        length < 40 -> "LT40"
        length < 100 -> "LT100"
        length < 200 -> "LT200"
        else -> "GE200"
    }

    private fun providerRoute(providerHint: String): String = when {
        providerHint.startsWith("telebirr") -> "TELEBIRR"
        providerHint.startsWith("cbe") -> "CBE"
        providerHint.startsWith("boa") -> "BOA"
        providerHint.startsWith("awash") -> "AWASH"
        else -> "OTHER"
    }

    private fun normalizeSender(sender: String): String {
        return sender
            .filterNot { Character.getType(it) == Character.FORMAT.toInt() }
            .trim()
            .lowercase()
    }

    /** O41: provider for an EXACT trusted sender ID, else null. Never "contains". */
    private fun providerForSender(sender: String): String? {
        if (sender.isBlank()) return null
        return PROVIDER_BY_SENDER_ID[normalizeSender(sender)]
    }

    /**
     * O41 step 2 - DIAGNOSTIC ONLY, decides nothing. The title is the CONTACT NAME when
     * the number is saved, so a contact named "127" can fake the sender. This checks
     * whether the SMS app also puts the REAL address in the notification (Person URI),
     * so a later, separately approved fix can require it - for every bank in the table.
     * Logs fixed enums/booleans only: never the URI, number or name.
     */
    @Suppress("DEPRECATION")
    private fun logRealSenderShape(notification: Notification, provider: String) {
        try {
            val extras = notification.extras
            val uris = ArrayList<String>()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                extras.getParcelableArrayList<Person>(Notification.EXTRA_PEOPLE_LIST)
                    ?.forEach { person -> person?.uri?.let { uris.add(it) } }
                val lastMessage = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
                    ?.lastOrNull() as? Bundle
                lastMessage?.getParcelable<Person>("sender_person")?.uri?.let { uris.add(it) }
            }
            extras.getStringArray(Notification.EXTRA_PEOPLE)?.forEach { if (it != null) uris.add(it) }

            val kinds = uris.map { uriKind(it) }.distinct().sorted().joinToString("+").ifEmpty { "NONE" }
            val expectedId = PROVIDER_BY_SENDER_ID.entries.firstOrNull { it.value == provider }?.key
            val telMatchesTrusted = expectedId != null && uris.any { telDigits(it) == expectedId }
            val telOtherNumber = uris.any { uri -> telDigits(uri).let { it != null && it != expectedId } }
            diagnostic(
                "CAPTURE_REAL_SENDER_SHAPE uriCount=${uris.size} kinds=$kinds" +
                    " telMatchesTrusted=$telMatchesTrusted telOtherNumber=$telOtherNumber"
            )
        } catch (e: Exception) {
            diagnostic("CAPTURE_REAL_SENDER_SHAPE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun uriKind(uri: String): String = when {
        uri.startsWith("tel:", ignoreCase = true) -> "TEL"
        uri.startsWith("content://", ignoreCase = true) -> "CONTACT"
        uri.startsWith("mailto:", ignoreCase = true) -> "MAIL"
        else -> "OTHER"
    }

    /** Digits of a tel: URI ("tel:127" -> "127"), else null. In memory only; never logged. */
    private fun telDigits(uri: String): String? {
        if (!uri.startsWith("tel:", ignoreCase = true)) return null
        val digits = Uri.decode(uri.substring(4)).filter { it.isDigit() }
        return digits.ifEmpty { null }
    }

    /** One payment item selected for storage from this notification. */
    private class StoreItem(
        val segment: NotificationSegments.Segment,
        val result: NativePaymentParser.ParseResult,
        val mirrorConflict: Boolean = false,
    )

    /**
     * D4 diagnostics (owner 2026-11-10): which time evidence this phone's SMS app gives, how old
     * the SMS was when PayBirr read it, and whether this post sounded/vibrated (a fresh SMS does;
     * a silent re-show usually does not) — source + coarse buckets only, never a time or content.
     * Lets the owner check on the phone that the SMS app keeps a message's real time on re-show.
     */
    private fun logTimeEvidence(segment: NotificationSegments.Segment, smsCount: Int, notification: Notification, key: String, postTimeMs: Long) {
        try {
            val whenMs = notification.`when`
            val evidence = BankEventTime.timeEvidence(segment.messageTimeMs, smsCount, whenMs, postTimeMs)
            val whenAge = if (whenMs > 0L) BankEventTime.ageBucket(postTimeMs - whenMs) else "ABSENT"
            diagnostic(
                "CAPTURE_TIME_EVIDENCE source=${evidence.source.name}" +
                    " age=${evidence.ms?.let { BankEventTime.ageBucket(postTimeMs - it) } ?: "NONE"}" +
                    " readDelay=${BankEventTime.ageBucket(System.currentTimeMillis() - postTimeMs)}" +
                    " whenAge=$whenAge alerted=${alertBucket(key, postTimeMs)} sms=$smsCount recovery=$recoveryRunning"
            )
        } catch (e: Exception) {
            diagnostic("CAPTURE_TIME_EVIDENCE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    /** When this notification last sounded/vibrated, relative to its post (Android 10+). Diagnostics only. */
    private fun alertBucket(key: String, postTimeMs: Long): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return "UNSUPPORTED"
        return try {
            val ranking = NotificationListenerService.Ranking()
            if (currentRanking?.getRanking(key, ranking) != true) return "UNKNOWN"
            val alertedAt = ranking.lastAudiblyAlertedMillis
            // A fresh SMS alerts at (just after) its post; an older alert means a silent re-show.
            when {
                alertedAt <= 0L -> "NEVER"
                alertedAt >= postTimeMs -> "AT_POST"
                else -> "BEFORE_POST_" + BankEventTime.ageBucket(postTimeMs - alertedAt)
            }
        } catch (e: Exception) {
            "FAILED_${e.javaClass.simpleName}"
        }
    }

    /**
     * SMS in the notification (fail closed for O120/D4 `when` trust):
     * - Grouped layouts (MessagingStyle / InboxStyle) count their entries.
     * - Across parsed incoming candidates: counts DISTINCT (provider, reference) keys PLUS
     *   every unreferenced incoming candidate (never undercounts two different SMS across
     *   TEXT vs BIG_TEXT, while avoiding double-counting an exact mirror of one payment).
     * - SUB_TEXT / INFO_TEXT labels (e.g. "SIM1") have no incoming match and never count.
     */
    private fun smsCountOf(
        notification: Notification,
        segments: List<NotificationSegments.Segment>,
        parsedSegments: List<Pair<NotificationSegments.Segment, NativePaymentParser.ParseResult>>,
        providerHint: String,
    ): Int {
        return try {
            val extras = notification.extras
            val msgCount = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.size ?: 0
            val inboxCount = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.size ?: 0
            val incomingKeys = ArrayList<String?>()
            for ((seg, res) in parsedSegments) {
                when (res.status) {
                    NativePaymentParser.ParseStatus.PARSED -> {
                        val ref = res.transactionId?.trim()?.takeIf { it.isNotEmpty() }
                        incomingKeys.add(if (ref != null) "${res.providerId.lowercase()}|$ref" else null)
                    }
                    NativePaymentParser.ParseStatus.SENDER_MISSING,
                    NativePaymentParser.ParseStatus.MISSING_REFERENCE -> incomingKeys.add(null)
                    NativePaymentParser.ParseStatus.AMOUNT_MISSING -> {
                        if (NativePaymentParser.incomingCount(providerHint, seg.text) > 0) {
                            incomingKeys.add(null)
                        }
                    }
                    else -> Unit
                }
            }
            val maxSegIncoming = segments.maxOfOrNull {
                NativePaymentParser.incomingCount(providerHint, it.text).coerceAtMost(1_000)
            } ?: 0
            NotificationSegments.computeSmsCount(msgCount, inboxCount, incomingKeys, maxSegIncoming)
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_SMS_COUNT_FAILED error=${e.javaClass.simpleName}")
            // Unknown → never "one SMS", so `when` is not trusted (fail closed).
            Int.MAX_VALUE
        }
    }

    /**
     * §8a rule reused (BankEventTime.phoneClockUsable): automatic network time on and a plausible
     * clock. Any failure → false, so a no-time bank payment goes to owner review (fail closed).
     */
    private fun phoneClockUsableNow(): Boolean {
        return try {
            val autoTime = android.provider.Settings.Global.getInt(
                contentResolver, android.provider.Settings.Global.AUTO_TIME, 0
            ) == 1
            BankEventTime.phoneClockUsable(autoTime, System.currentTimeMillis())
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_CLOCK_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /**
     * O120: [timedMessages] = every MessagingStyle body with its own time (before the preview
     * dedup); [newestMessageTimeMs] = the newest MessagingStyle time, blank bodies included.
     */
    private class Extracted(
        val segments: List<NotificationSegments.Segment>,
        val timedMessages: List<NotificationSegments.Segment>,
        val newestMessageTimeMs: Long?,
    )

    /**
     * Returns every SMS body carried by one notification as its own segment, most
     * complete first.
     *
     * A grouped/summary notification bundles several messages — typically an outgoing
     * "you have transferred" next to an incoming "you have received" — plus a collapsed
     * preview of the newest one that the system truncates with an ellipsis. Reading all
     * of it as a single blob lost payments (Rule 6) and parsed cut-off names and amounts
     * (Rule 5), so the bodies are separated here and parsed one by one.
     *
     * MessagingStyle and BigText are never truncated, so they are preferred; a preview
     * that is only a shortened copy of a fuller segment is dropped. Pure in-memory
     * string work — no I/O, so it stays cheap on the listener callback (Rule 9).
     *
     * G1 replay protection: a MessagingStyle message whose own timestamp is earlier
     * than [notBeforeMs] (the scope binding time) is skipped. When any message was
     * skipped, the mirror fields (TEXT_LINES, BIG_TEXT, TEXT, SUB_TEXT, INFO_TEXT and
     * the deep-text fallback) are NOT read, because they may repeat the old message.
     */
    private fun extractSegments(notification: Notification, notBeforeMs: Long): Extracted {
        val extras = notification.extras
        val raw = ArrayList<NotificationSegments.Segment>()
        var droppedBeforeScope = 0
        var newestMessageTime: Long? = null

        // MessagingStyle (Google Messages and newer OEM SMS apps): one full, untruncated
        // body per message. Read straight from the extras bundle — the framework's own
        // extractor is not public API — and guarded, since the layout is OEM-dependent.
        try {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { entry ->
                val bundle = entry as? Bundle
                val messageTime = bundle?.getLong("time", 0L) ?: 0L
                if (messageTime > 0L) newestMessageTime = maxOf(messageTime, newestMessageTime ?: messageTime)
                if (messageTime > 0L && messageTime < notBeforeMs) {
                    droppedBeforeScope++
                } else {
                    val body = bundle?.getCharSequence("text")?.toString()
                    if (!body.isNullOrBlank()) {
                        raw.add(
                            NotificationSegments.Segment(
                                text = body,
                                messageTimeMs = messageTime.takeIf { it > 0L },
                                source = NotificationSegments.Source.MESSAGING,
                            )
                        )
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "⚠️ MessagingStyle extras skipped: ${e.javaClass.simpleName}")
        }

        val skipMirrorFields = droppedBeforeScope > 0
        if (skipMirrorFields) {
            diagnosticFailure("CAPTURE_REPLAY_BEFORE_SCOPE source=MESSAGE_TIME count=$droppedBeforeScope")
        } else {
            // InboxStyle: one entry per message in the group.
            extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach { line ->
                line?.toString()?.let {
                    raw.add(NotificationSegments.Segment(it, null, NotificationSegments.Source.INBOX))
                }
            }

            // Mirror fields (BigText / collapsed preview / metadata). Structured entries
            // above are never swallowed by a joined BigText (O132).
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.let {
                raw.add(NotificationSegments.Segment(it, null, NotificationSegments.Source.MIRROR))
            }
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.let {
                raw.add(NotificationSegments.Segment(it, null, NotificationSegments.Source.MIRROR))
            }
            extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.let {
                raw.add(NotificationSegments.Segment(it, null, NotificationSegments.Source.MIRROR))
            }
            extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString()?.let {
                raw.add(NotificationSegments.Segment(it, null, NotificationSegments.Source.MIRROR))
            }
        }

        val kept = NotificationSegments.select(raw)
        val timedMessages = raw.filter { it.messageTimeMs != null }

        // Fail-safe: if nothing could be separated, fall back to the old combined read.
        if (kept.isEmpty() && !skipMirrorFields) {
            val combined = extractDeepText(notification)
            if (combined.isNotBlank()) {
                return Extracted(
                    listOf(NotificationSegments.Segment(combined, null, NotificationSegments.Source.MIRROR)),
                    timedMessages,
                    newestMessageTime,
                )
            }
        }
        return Extracted(kept, timedMessages, newestMessageTime)
    }

    /**
     * Combined read of every text field. Superseded by [extractSegments] (it cannot tell
     * an outgoing message from an incoming one), kept only as its fail-safe.
     */
    private fun extractDeepText(notification: Notification): String {
        val extras = notification.extras
        val sb = StringBuilder()

        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        if (!text.isNullOrBlank()) sb.append(text).append("\n")

        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        if (!bigText.isNullOrBlank() && bigText != text) sb.append(bigText).append("\n")

        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()
        if (!subText.isNullOrBlank() && subText != text) sb.append(subText).append("\n")

        val infoText = extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString()
        if (!infoText.isNullOrBlank()) sb.append(infoText).append("\n")

        val textLines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
        if (textLines != null) {
            for (line in textLines) {
                if (line != null) sb.append(line.toString()).append("\n")
            }
        }

        return sb.toString().trim()
    }
}

/** O8: what the capture worker runs. A live item holds no content read on the main thread. */
private sealed class CaptureWork {
    class Live(
        val service: PaybirrNotificationListenerService,
        val sbn: StatusBarNotification,
        val callbackId: Long,
        val uidAtPost: String,
        val enqueuedAtElapsed: Long,
    ) : CaptureWork()

    object Recovery : CaptureWork()
}
