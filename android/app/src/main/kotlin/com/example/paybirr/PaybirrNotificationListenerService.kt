package com.example.paybirr

import android.app.Notification
import android.content.Intent
import android.os.Bundle
import android.os.IBinder
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth

/**
 * NATIVE KOTLIN NOTIFICATION LISTENER - SECURE ARCHITECTURE
 *
 * CRITICAL FIXES:
 * 1. Firebase initialization in Service context
 * 2. Cryptographic auth check (FirebaseAuth.currentUser)
 * 3. Dual-key storage (business_id + auth_uid) for cross-account protection
 * 4. Fail-closed if unauthenticated (Rule 2)
 *
 * CONSTRAINT: NO SharedPreferences business_id fallback.
 * If FirebaseAuth.currentUser is null, SMS is DROPPED.
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"

        private val TRUSTED_SENDERS = setOf("127", "8432", "telebirr", "cbe", "awash", "abyssinia", "boa", "dashen")
        private val TRUSTED_NAMES = setOf("telebirr", "commercial bank of ethiopia", "awash bank", "dashen bank")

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
    }

    private var firebaseAuth: FirebaseAuth? = null
    private var diagnosticSequence = 0L

    // Process-local callback sequence only; never a payment or user identifier.
    private fun diagnostic(code: String) {
        Log.i("PaybirrCaptureDiag", "$code callback=$diagnosticSequence")
    }

    override fun onListenerDisconnected() {
        diagnostic("LISTENER_DISCONNECTED")
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        diagnostic("LISTENER_DESTROYED")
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
            diagnostic("CAPTURE_FIREBASE_INIT_FAILED error=${e.javaClass.simpleName}")
        }
        
        NotificationProcessor.start(applicationContext)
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
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        diagnosticSequence++
        diagnostic("CAPTURE_CALLBACK_RECEIVED")
        if (sbn == null) {
            diagnostic("CAPTURE_NOTIFICATION_MISSING")
            return
        }

        val packageName = sbn.packageName ?: run {
            diagnostic("CAPTURE_PACKAGE_MISSING")
            return
        }
        val timestamp = sbn.postTime
        val notification = sbn.notification
        val extras = notification.extras

        // ── 1. Dynamic SMS Package Validation ──
        val defaultSmsPackage = try {
            Telephony.Sms.getDefaultSmsPackage(applicationContext)
        } catch (e: Exception) {
            null
        }

        val isDefaultSmsApp = defaultSmsPackage == packageName
        val isTrustedSmsApp = TRUSTED_SMS_PACKAGES.contains(packageName)
        
        if (packageName.contains("sms") || packageName.contains("messaging") || packageName.contains("mms")) {
            if (!isDefaultSmsApp && !isTrustedSmsApp) {
                diagnostic("CAPTURE_PACKAGE_REJECTED")
                return
            }
        }

        diagnostic("CAPTURE_PACKAGE_GATE_PASSED")

        // ── 2. Determine Sender Identity ──
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val bigTitle = extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString() ?: ""
        val sender = if (title.isNotBlank()) title else bigTitle
        
        if (!isTrustedSender(sender)) {
            diagnostic("CAPTURE_SENDER_REJECTED")
            return
        }
        diagnostic("CAPTURE_SENDER_GATE_PASSED")

        // ── 3. Deep Extraction ──
        // One notification can carry SEVERAL SMS bodies, so each is kept separate.
        val segments = extractSegments(notification)
        if (segments.isEmpty()) {
            diagnostic("CAPTURE_SEGMENTS_EMPTY")
            return
        }

        diagnostic("CAPTURE_SEGMENTS_EXTRACTED count=${segments.size}")

        // ── 4. CRYPTOGRAPHIC AUTH CHECK (Rule 2: Fail-Closed) ──
        try {
            // FIX #2: Use FirebaseAuth.currentUser (NOT SharedPreferences)
            val currentUser = firebaseAuth?.currentUser
            
            if (currentUser == null) {
                diagnostic("CAPTURE_AUTH_MISSING")
                return
            }
            
            val authUid = currentUser.uid
            diagnostic("CAPTURE_AUTH_PRESENT")
            
            // FIX #3: Get business_id from EncryptedPrefs (still needed for business context)
            val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
            
            if (businessId.isNullOrBlank()) {
                diagnostic("CAPTURE_BUSINESS_MISSING")
                return
            }

            diagnostic("CAPTURE_BUSINESS_PRESENT")

            // SMS sender 127 is Telebirr. Samsung wraps sender titles in invisible
            // Unicode format marks, so normalize before choosing the parser.
            val providerHint = when (normalizeSender(sender)) {
                "127" -> "telebirr"
                else -> normalizeSender(sender)
            }
            // Each segment is judged on its own. Judging the whole notification as one
            // blob meant a single "you have transferred" line rejected an incoming
            // payment that arrived in the same grouped notification (Rule 6).
            val results = segments.map { NativePaymentParser.parse(providerHint, it) }
            results.forEach { result ->
                diagnostic("CAPTURE_PARSE_RESULT status=${result.status.name}")
                if (result.status != NativePaymentParser.ParseStatus.PARSED) {
                    diagnostic("CAPTURE_PARSE_REJECTED status=${result.status.name}")
                }
                diagnostic("CAPTURE_REFERENCE_CHECK present=${!result.transactionId.isNullOrBlank()}")
            }
            val parsed = results.filter { it.status == NativePaymentParser.ParseStatus.PARSED }
            val isOutgoingNotification =
                results.any { it.status == NativePaymentParser.ParseStatus.OUTGOING_REJECTED }

            // Real payments win. When nothing parsed, ONE row for the longest segment keeps
            // the message visible instead of dropping it silently — except for a pure
            // outgoing transfer, which is not the shop's income and is ignored as before.
            val toStore = when {
                parsed.isNotEmpty() -> parsed
                isOutgoingNotification -> emptyList()
                else -> results
                    .filterNot { it.status == NativePaymentParser.ParseStatus.PROVIDER_UNSUPPORTED }
                    .take(1)
            }
            if (toStore.isEmpty()) {
                diagnostic("CAPTURE_NOTHING_ELIGIBLE_TO_STORE")
                return
            }

            val db = NativePaymentDatabase(applicationContext)
            try {
                for (result in toStore) {
                    // Strict Deduplication
                    val txnId = result.transactionId
                    if (txnId != null && db.checkAndMarkDuplicate(txnId, businessId)) {
                        // The DB also returns true on lock failure: do not call this proof of a duplicate.
                        diagnostic("CAPTURE_DEDUP_REJECTED reason=DUPLICATE_OR_LOCK")
                        continue
                    }

                    diagnostic("CAPTURE_DEDUP_GATE_PASSED")
                    diagnostic("CAPTURE_SQLITE_INSERT_STARTED")
                    // FIX #3: Insert with DUAL-KEY (business_id + auth_uid)
                    val insertedId = db.insertPaymentEventWithAuth(
                        result,
                        businessId,
                        authUid,  // ← NEW: Store auth_uid for cross-account protection
                        timestamp
                    )

                    // Method returns only after its transaction/finally has completed.
                    if (insertedId == null) {
                        diagnostic("CAPTURE_SQLITE_NOT_INSERTED reason=CONSTRAINT_LOCK_OR_ERROR")
                    } else {
                        diagnostic("CAPTURE_SQLITE_INSERTED status=${result.status.name}")
                    }

                    // ── 5. DECOUPLED SYNC HANDOFF ──
                    if (insertedId != null) {
                        // Foreground UI refresh is independent of Firestore success.
                        // The broadcast carries no payment data or identity; MainActivity
                        // converts it to a MethodChannel tick only while Flutter is alive.
                        sendBroadcast(
                            Intent(MainActivity.ACTION_LOCAL_LEDGER_CHANGED)
                                .setPackage(packageName)
                        )
                        diagnostic("UI_LEDGER_SIGNAL_SENT")

                        val syncEvent = NotificationProcessor.SyncEvent(insertedId, businessId)
                        val handoff = NotificationProcessor.channel.trySend(syncEvent)
                        diagnostic("SYNC_HANDOFF_RESULT accepted=${handoff.isSuccess}")
                    }
                }
            } finally {
                db.close()
            }
        } catch (e: Exception) {
            diagnostic("CAPTURE_PERSISTENCE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun normalizeSender(sender: String): String {
        return sender
            .filterNot { Character.getType(it) == Character.FORMAT.toInt() }
            .trim()
            .lowercase()
    }

    private fun isTrustedSender(sender: String): Boolean {
        if (sender.isBlank()) return false
        val clean = normalizeSender(sender)
        return TRUSTED_SENDERS.any { clean.contains(it) } ||
               TRUSTED_NAMES.any { clean.contains(it) }
    }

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
     */
    private fun extractSegments(notification: Notification): List<String> {
        val extras = notification.extras
        val raw = ArrayList<String>()

        // MessagingStyle (Google Messages and newer OEM SMS apps): one full, untruncated
        // body per message. Read straight from the extras bundle — the framework's own
        // extractor is not public API — and guarded, since the layout is OEM-dependent.
        try {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { entry ->
                val body = (entry as? Bundle)?.getCharSequence("text")?.toString()
                if (!body.isNullOrBlank()) raw.add(body)
            }
        } catch (e: Exception) {
            Log.w(TAG, "⚠️ MessagingStyle extras skipped: ${e.javaClass.simpleName}")
        }

        // InboxStyle: one entry per message in the group.
        extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach { line ->
            line?.toString()?.let { raw.add(it) }
        }

        // Full single body first, then the collapsed (possibly truncated) one.
        extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.let { raw.add(it) }
        extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.let { raw.add(it) }
        extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.let { raw.add(it) }
        extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString()?.let { raw.add(it) }

        // Longest first, so a preview is always compared against the full body.
        val ordered = raw.map { it.trim() }
            .filter { it.isNotBlank() }
            .distinct()
            .sortedByDescending { it.length }

        val kept = ArrayList<String>(ordered.size)
        for (candidate in ordered) {
            val needle = compareForm(candidate)
            if (needle.isBlank()) continue
            val isShortenedCopy = kept.any { compareForm(it).contains(needle) }
            if (!isShortenedCopy) kept.add(candidate)
        }

        // Fail-safe: if nothing could be separated, fall back to the old combined read.
        if (kept.isEmpty()) {
            val combined = extractDeepText(notification)
            if (combined.isNotBlank()) return listOf(combined)
        }
        return kept
    }

    /**
     * Comparison form for preview detection: the trailing ellipsis is removed and
     * whitespace collapsed, because the collapsed preview replaces the newlines of the
     * full body with spaces.
     */
    private fun compareForm(text: String): String {
        var t = text.trim()
        if (t.endsWith("…")) t = t.dropLast(1)
        if (t.endsWith("...")) t = t.dropLast(3)
        return t.replace(Regex("\\s+"), " ").trim()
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
