package com.example.paybirr

import android.app.Notification
import android.content.Intent
import android.app.Person
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Build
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
    }

    private var firebaseAuth: FirebaseAuth? = null
    private var diagnosticSequence = 0L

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

    // Process-local callback sequence only; never a payment or user identifier.
    private fun diagnostic(code: String) {
        if (!verboseDiagnostics) return
        Log.i("PaybirrCaptureDiag", "$code callback=$diagnosticSequence")
    }

    // Always emitted: fixed failure code, status or exception class only.
    private fun diagnosticFailure(code: String) {
        Log.w("PaybirrCaptureDiag", "$code callback=$diagnosticSequence")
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
    private var defaultSmsUnavailableReported = false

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
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        diagnostic("LISTENER_DESTROYED")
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
        
        NotificationProcessor.start(applicationContext)
        // Owner 2026-11-01 (§7l): network back → waiting payments go out at once.
        MatchKick.startNetworkWatch(applicationContext)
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

        // ── 1b. CAPTURE SCOPE GATE (G1, fail closed) ──
        // Runs BEFORE any notification content is read. Logged out, no business,
        // incomplete scope or another owner's scope -> drop: nothing read, stored,
        // queued or synced.
        val scope = resolveCaptureScope() ?: return
        val authUid = scope.ownerUid
        val businessId = scope.businessId

        // Replay protection: a notification posted before this scope existed (e.g. an
        // old grouped SMS re-posted after login) is never assigned to this owner.
        val timestamp = sbn.postTime
        if (timestamp < scope.establishedAtMs) {
            diagnosticFailure("CAPTURE_REPLAY_BEFORE_SCOPE source=POST_TIME")
            return
        }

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
        diagnostic("CAPTURE_SENDER_GATE_PASSED")
        if (verboseDiagnostics) logRealSenderShape(notification, provider)

        // ── 3. Deep Extraction ──
        // One notification can carry SEVERAL SMS bodies, so each is kept separate.
        val segments = extractSegments(notification, scope.establishedAtMs)
        if (segments.isEmpty()) {
            diagnostic("CAPTURE_SEGMENTS_EMPTY")
            return
        }

        diagnostic("CAPTURE_SEGMENTS_EXTRACTED count=${segments.size}")
        if (verboseDiagnostics) {
            segments.forEachIndexed { index, segment -> logSegmentShape(index, segment) }
        }

        // ── 4. PARSE + STORE under the scope resolved in 1b (Rule 2: Fail-Closed) ──
        try {
            // The provider comes ONLY from the exact sender table (O41); normalizeSender
            // already removed Samsung's invisible Unicode format marks.
            val providerHint = provider
            diagnostic("CAPTURE_PROVIDER_ROUTE route=${providerRoute(providerHint)}")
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

            // Stale protection: sign-out / account change while this callback ran.
            if (!isScopeStillCurrent(scope)) {
                diagnosticFailure("CAPTURE_SCOPE_CHANGED action=DROP_BEFORE_STORE")
                return
            }

            val db = NativePaymentDatabase(applicationContext)
            try {
                for (result in toStore) {
                    // Strict Deduplication
                    val txnId = result.transactionId
                    if (txnId != null && db.checkAndMarkDuplicate(txnId, businessId)) {
                        // The DB also returns true on lock failure: do not call this proof of a duplicate.
                        diagnosticFailure("CAPTURE_DEDUP_REJECTED reason=DUPLICATE_OR_LOCK")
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
                        diagnosticFailure("CAPTURE_SQLITE_NOT_INSERTED reason=CONSTRAINT_LOCK_OR_ERROR")
                    } else {
                        diagnostic("CAPTURE_SQLITE_INSERTED status=${result.status.name}")
                    }

                    // ── 5. DECOUPLED SYNC HANDOFF ──
                    if (insertedId != null) {
                        // Foreground UI refresh is independent of Firestore success.
                        // The broadcast carries no payment data or identity; MainActivity
                        // converts it to a MethodChannel tick only while Flutter is alive.
                        //
                        // setPackage MUST be PayBirr's own package. The local `packageName`
                        // above (line ~177) is the SMS app that posted the notification
                        // (sbn.packageName) and it SHADOWS Context.packageName — sending it
                        // there delivered the signal to the SMS app, where no PayBirr
                        // receiver exists, so the tick was silently dropped (open issue O2).
                        sendBroadcast(
                            Intent(MainActivity.ACTION_LOCAL_LEDGER_CHANGED)
                                .setPackage(applicationContext.packageName)
                        )
                        diagnostic("UI_LEDGER_SIGNAL_SENT")

                        // Task 6 part A: background matching (no upload). The immediate-sync
                        // path never schedules a worker on success, so it is started here.
                        PaymentMatchWorker.scheduleNow(applicationContext)
                        if (result.status == NativePaymentParser.ParseStatus.PARSED) {
                            // Owner 2026-11-01 (§7l): start matching here, without waiting for
                            // WorkManager (the worker above stays as the durable backup), and
                            // tell the owner at once if this phone cannot reach the server.
                            OwnerWaitNotice.onSmsSaved(applicationContext)
                            MatchKick.kick(applicationContext, "sms")
                            MatchKick.noticeIfOffline(applicationContext)
                        }

                        val syncEvent = NotificationProcessor.SyncEvent(insertedId, businessId)
                        val handoff = NotificationProcessor.channel.trySend(syncEvent)
                        diagnostic("SYNC_HANDOFF_RESULT accepted=${handoff.isSuccess}")
                    }
                }
            } finally {
                db.close()
            }
        } catch (e: Exception) {
            diagnosticFailure("CAPTURE_PERSISTENCE_FAILED error=${e.javaClass.simpleName}")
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
        providerHint.startsWith("cbe") -> "DISABLED_PROVIDER"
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
    private fun extractSegments(notification: Notification, notBeforeMs: Long): List<String> {
        val extras = notification.extras
        val raw = ArrayList<String>()
        var droppedBeforeScope = 0

        // MessagingStyle (Google Messages and newer OEM SMS apps): one full, untruncated
        // body per message. Read straight from the extras bundle — the framework's own
        // extractor is not public API — and guarded, since the layout is OEM-dependent.
        try {
            extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.forEach { entry ->
                val bundle = entry as? Bundle
                val messageTime = bundle?.getLong("time", 0L) ?: 0L
                if (messageTime > 0L && messageTime < notBeforeMs) {
                    droppedBeforeScope++
                } else {
                    val body = bundle?.getCharSequence("text")?.toString()
                    if (!body.isNullOrBlank()) raw.add(body)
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
                line?.toString()?.let { raw.add(it) }
            }

            // Full single body first, then the collapsed (possibly truncated) one.
            extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.let { raw.add(it) }
            extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.let { raw.add(it) }
            extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.let { raw.add(it) }
            extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString()?.let { raw.add(it) }
        }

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
        if (kept.isEmpty() && !skipMirrorFields) {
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
