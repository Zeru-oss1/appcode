package com.example.paybirr

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.pm.PackageInfoCompat
import com.google.firebase.auth.FirebaseAuth
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * MainActivity — Flutter entry point.
 *
 * Enforces CONSTRAINT 2 & 3:
 * - Persists user business_id into EncryptedSharedPreferences upon login.
 * - No 15-minute PeriodicWorkRequest or onResume periodic sync crutches.
 *
 * MethodChannel: "com.example.paybirr/notification_listener"
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "PaybirrMainActivity"
        private const val CHANNEL_NAME = "com.example.paybirr/notification_listener"
        private const val ENCRYPTED_PREFS_CHANNEL = "com.example.paybirr/encrypted_prefs"
        private const val SYNC_QUEUE_CHANNEL = "com.example.paybirr/sync_queue"
        private const val REMOTE_CONFIG_CHANNEL = "com.example.paybirr/remote_config"
        private const val APP_UPDATE_CHANNEL = "com.example.paybirr/app_update"
        private const val SIM_LOCK_CHANNEL = "com.example.paybirr/sim_lock"
        private const val REQUEST_PHONE_STATE = 4217
        private val simLockExecutor = Executors.newSingleThreadExecutor()
        const val ACTION_LOCAL_LEDGER_CHANGED =
            "com.example.paybirr.LOCAL_LEDGER_CHANGED"

        // O19 / G1: bounded failed-events list for the owner UI (Rule 9).
        private const val FAILED_EVENTS_UI_LIMIT = 100
        private val captureControlExecutor = Executors.newSingleThreadExecutor()
        private val ledgerRangeExecutor = Executors.newSingleThreadExecutor()
        private val employeeHistoryExecutor = Executors.newSingleThreadExecutor()
        
        // Order 5: Standard Firestore auto-ID format (exactly 20 alphanumeric)
        private val FIRESTORE_AUTO_ID_REGEX = Regex("^[A-Za-z0-9]{20}$")
    }

    private var notificationChannel: MethodChannel? = null
    private var remoteConfigChannel: MethodChannel? = null
    private var appUpdateChannel: MethodChannel? = null
    private var simLockChannel: MethodChannel? = null
    private var simLockSignOutListener: ((String) -> Unit)? = null
    private var pendingPhoneStateResult: MethodChannel.Result? = null
    private var activityResumed = false
    private var ledgerReceiverRegistered = false
    private val ledgerRefreshReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action != ACTION_LOCAL_LEDGER_CHANGED) return
            notificationChannel?.invokeMethod("onLocalLedgerChanged", null)
            Log.i("PaybirrCaptureDiag", "UI_LEDGER_SIGNAL_FORWARDED")
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Task 9: start signed Remote Config real-time listener & startup backup off UI thread.
        try {
            RemotePatternSync.start(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_ONCREATE_FAILED error=${e.javaClass.simpleName}")
        }
        
        // Listen to Auth state changes to persist business_id and trigger pending queue sync,
        // or wipe stored business_id immediately upon logout (Constraint 2: Explicit Logout Sanitation).
        // Auth state changes (token expiry) no longer clear the business_id.
        // business_id is ONLY persisted on explicit login and ONLY cleared on explicit logout via Flutter UI.
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureEmployeeHistoryChannel(flutterEngine)
        configureRemoteConfigChannel(flutterEngine)
        configureAppUpdateChannel(flutterEngine)
        configureSimLockChannel(flutterEngine)

        // Main notification listener channel
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )
        notificationChannel = channel
        if (!ledgerReceiverRegistered) {
            ContextCompat.registerReceiver(
                this,
                ledgerRefreshReceiver,
                IntentFilter(ACTION_LOCAL_LEDGER_CHANGED),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            ledgerReceiverRegistered = true
        }

        // The labels in both roles use the installed Android package metadata.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.paybirr/app_version")
            .setMethodCallHandler { call, result ->
                if (call.method != "getInstalledVersion") {
                    result.notImplemented()
                } else {
                    try {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(mapOf(
                            "version" to info.versionName,
                            "build" to PackageInfoCompat.getLongVersionCode(info).toString(),
                        ))
                    } catch (e: Exception) {
                        Log.w(TAG, "Installed app version unavailable")
                        result.error("VERSION_UNAVAILABLE", null, null)
                    }
                }
            }

        // Task 4: Encrypted preferences channel for businessId storage
        val encryptedPrefsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ENCRYPTED_PREFS_CHANNEL,
        )

        // NEW: Sync queue channel for rollback operations
        val syncQueueChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SYNC_QUEUE_CHANNEL,
        )

        // Task 4: Handle encrypted preferences operations
        encryptedPrefsChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPersistentBusinessId" -> {
                    try {
                        // G1: only the scope bound to the CURRENT uid is ever returned.
                        val uid = FirebaseAuth.getInstance().currentUser?.uid
                        val businessId = EncryptedPrefsManager.getScopedBusinessId(applicationContext, uid)
                        result.success(businessId)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ getPersistentBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                "clearPersistentBusinessId" -> {
                    try {
                        FirestoreSyncWorker.cancel(applicationContext)
                        val committed = EncryptedPrefsManager.clearBusinessScope(applicationContext)
                        result.success(committed)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ clearPersistentBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                "getOwnerDeviceIdentity" -> {
                    val uid = (call.argument<String>("uid") ?: FirebaseAuth.getInstance().currentUser?.uid ?: "").trim()
                    val app = applicationContext
                    captureControlExecutor.execute {
                        try {
                            val deviceId = EncryptedPrefsManager.getOrCreateOwnerDeviceId(app, uid)
                            val deviceLabel = EncryptedPrefsManager.buildDeviceLabel()
                            runOnUiThread {
                                result.success(
                                    mapOf(
                                        "deviceId" to deviceId,
                                        "deviceLabel" to deviceLabel,
                                    ),
                                )
                            }
                        } catch (e: Exception) {
                            Log.w(TAG, "OWNER_DEVICE_IDENTITY_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread {
                                result.error("DEVICE_IDENTITY_ERROR", null, null)
                            }
                        }
                    }
                }

                "consumeDisplacementNotice" -> {
                    val app = applicationContext
                    captureControlExecutor.execute {
                        try {
                            val label = EncryptedPrefsManager.consumeDisplacementNotice(app)
                            OwnerDeviceDisplacement.dismissNotification(app)
                            runOnUiThread { result.success(label) }
                        } catch (e: Exception) {
                            Log.w(TAG, "CONSUME_DISPLACEMENT_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread { result.success(null) }
                        }
                    }
                }

                "clearDisplacementNotice" -> {
                    val app = applicationContext
                    captureControlExecutor.execute {
                        try {
                            EncryptedPrefsManager.clearDisplacementNotice(app)
                            OwnerDeviceDisplacement.dismissNotification(app)
                            runOnUiThread { result.success(true) }
                        } catch (e: Exception) {
                            Log.w(TAG, "CLEAR_DISPLACEMENT_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread { result.success(false) }
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }

        // Sync queue channel - NO DART POLLING (Battery Saver & Background Safety)
        // Background sync handled entirely by Native Kotlin WorkManager
        // Dart should ONLY query for UI display (failed_events view)
        syncQueueChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getFailedEvents" -> {
                    // Read-only query for UI display. O19 / G1: scoped to the current
                    // uid + uid-bound business; no scope -> empty list (no global fallback).
                    try {
                        val scope = resolveOwnerScope()
                        if (scope == null) {
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        val db = NativePaymentDatabase(applicationContext)
                        val failed = try {
                            db.getFailedEventsForOwner(scope.first, scope.second, FAILED_EVENTS_UI_LIMIT)
                        } finally {
                            db.close()
                        }

                        result.success(failed)
                        Log.d(TAG, "📋 UI query: ${failed.size} failed events")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ getFailedEvents failed", e)
                        result.error("DB_ERROR", "Failed to query: ${e.message}", null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {

                // Flutter UI reads payment events for display
                "getPaymentEvents" -> {
                    try {
                        // Rule 18/9: scoped to this business + auth user, bounded by LIMIT.
                        // (Previously getAllForDisplay(): unfiltered, unbounded.)
                        val scope = resolveOwnerScope()
                        if (scope == null) {
                            Log.w(TAG, "🚫 getPaymentEvents: no auth/business scope (fail closed)")
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        val db = NativePaymentDatabase(applicationContext)
                        val events = try {
                            db.getIncomingForOwner(scope.first, scope.second, 200)
                        } finally {
                            db.close()
                        }
                        result.success(events)
                        Log.d(TAG, "📋 Returned ${events.size} events to Flutter")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ getPaymentEvents failed", e)
                        result.error("DB_ERROR", "Failed to read events: ${e.message}", null)
                    }
                }

                // Owner ledger: incoming payments on THIS phone (local, bounded, scoped natively)
                "getOwnerIncoming" -> {
                    Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_STARTED method=getOwnerIncoming")
                    try {
                        val scope = resolveOwnerScope()
                        val expected = call.argument<String>("expectedBusinessId")
                        if (expected != null && scope?.first != expected) {
                            result.error("LEDGER_UNAVAILABLE", null, null)
                            return@setMethodCallHandler
                        }
                        if (scope == null) {
                            Log.w(TAG, "🚫 getOwnerIncoming: no auth/business scope (fail closed)")
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        val limit = call.argument<Int>("limit") ?: 50
                        readOwnerLedger(scope, "getOwnerIncoming", result) { db ->
                            db.getIncomingForOwner(scope.first, scope.second, limit)
                        }
                    } catch (e: Exception) {
                        Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_FAILED method=getOwnerIncoming error=${e.javaClass.simpleName}")
                        result.error("DB_ERROR", "Failed to read owner payments", null)
                    }
                }

                "getOwnerIncomingRange" -> {
                    try {
                        val scope = resolveOwnerScope()
                        val fromMs = call.argument<Number>("fromMs")?.toLong()
                        val toMs = call.argument<Number>("toMs")?.toLong()
                        val limit = call.argument<Int>("limit") ?: 15
                        val cursorCreatedAt = call.argument<Number>("cursorCreatedAt")?.toLong()
                        val cursorId = call.argument<String>("cursorId")
                        val expected = call.argument<String>("expectedBusinessId")
                        if (scope == null || scope.first != expected || fromMs == null || toMs == null) {
                            result.error("LEDGER_UNAVAILABLE", null, null)
                            return@setMethodCallHandler
                        }
                        readOwnerLedger(scope, "getOwnerIncomingRange", result) { db ->
                            db.getOwnerIncomingRange(
                                scope.first, scope.second, fromMs, toMs, limit, cursorCreatedAt, cursorId
                            )
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "LEDGER_RANGE_START_FAILED error=${e.javaClass.simpleName}")
                        result.error("LEDGER_UNAVAILABLE", null, null)
                    }
                }

                "getOwnerTotals" -> {
                    Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_STARTED method=getOwnerTotals")
                    try {
                        val scope = resolveOwnerScope()
                        val expected = call.argument<String>("expectedBusinessId")
                        if (expected != null && scope?.first != expected) {
                            result.error("LEDGER_UNAVAILABLE", null, null)
                            return@setMethodCallHandler
                        }
                        val fromMs = call.argument<Number>("fromMs")?.toLong()
                        val toMs = call.argument<Number>("toMs")?.toLong()
                        if (scope == null || fromMs == null || toMs == null) {
                            Log.w(TAG, "🚫 getOwnerTotals: missing scope or range (fail closed)")
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        readOwnerLedger(scope, "getOwnerTotals", result) { db ->
                            db.getOwnerTotals(scope.first, scope.second, fromMs, toMs)
                        }
                    } catch (e: Exception) {
                        Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_FAILED method=getOwnerTotals error=${e.javaClass.simpleName}")
                        result.error("DB_ERROR", "Failed to read owner totals", null)
                    }
                }

                // §7u (owner 2026-11-04): [ዝለል] — leave matching at once; the payment stays in totals.
                "skipOwnerPayment" -> {
                    try {
                        val scope = resolveOwnerScope()
                        val id = call.argument<String>("id")
                        if (scope == null || id.isNullOrBlank()) {
                            Log.w(TAG, "🚫 skipOwnerPayment: missing scope or id (fail closed)")
                            result.success(NativePaymentDatabase.OwnerSkipResult.REFUSED.wire)
                            return@setMethodCallHandler
                        }
                        // O104: a row whose bank time was never judged is judged first, offline
                        // (cached server time, else an automatic phone clock; none → no change).
                        val offset = BankEventTime.offlineOffsetMs(
                            PaymentMatchRunner.cachedServerOffsetMs(scope.second),
                            NativePaymentDatabase.phoneClockTrusted(applicationContext),
                        )
                        val bootNow = NativePaymentDatabase.bootCount(applicationContext)
                        val db = NativePaymentDatabase(applicationContext)
                        try {
                            val outcome = db.skipPaymentForOwnerChecked(
                                scope.first, scope.second, id,
                                offset, System.currentTimeMillis(), SystemClock.elapsedRealtime(), bootNow,
                            )
                            Log.i("PaybirrCaptureDiag", "OWNER_SKIP result=${outcome.wire}")
                            result.success(outcome.wire)
                        } finally {
                            db.close()
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "OWNER_SKIP_FAILED error=${e.javaClass.simpleName}")
                        result.error("DB_ERROR", "Failed to skip payment", null)
                    }
                }

                // Task 9 (PREMIUM_SPEC §4.6): server-confirmed allowedBanks handed from
                // EntitlementsService. Accepted only for this phone's own bound owner scope,
                // so an employee phone or foreign shop id changes nothing.
                "setAllowedBanks" -> {
                    try {
                        val scope = resolveOwnerScope()
                        val businessId = call.argument<String>("businessId")
                        val rawBanks = call.argument<List<*>>("banks")
                        val banks = rawBanks?.mapNotNull { it as? String }?.filter { it.isNotBlank() }
                        if (scope == null || businessId.isNullOrBlank() || businessId != scope.first || banks.isNullOrEmpty()) {
                            Log.i(TAG, "ALLOWED_BANKS_REJECTED reason=SCOPE_OR_ARGS")
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        RemotePatternSync.setAllowedBanks(applicationContext, banks)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "ALLOWED_BANKS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }

                // O163: per-shop owner bank ON/OFF switches. Accepted only for this phone's
                // bound owner scope; empty list is valid (all banks enabled).
                "setDisabledBanks" -> {
                    try {
                        val scope = resolveOwnerScope()
                        val businessId = call.argument<String>("businessId")
                        val rawBanks = call.argument<List<*>>("banks")
                        if (scope == null || businessId.isNullOrBlank() || businessId != scope.first || rawBanks == null) {
                            Log.i(TAG, "DISABLED_BANKS_REJECTED reason=SCOPE_OR_ARGS")
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val banks = rawBanks.mapNotNull { it as? String }.filter { it.isNotBlank() }
                        val saved = DisabledBanksStore.update(applicationContext, businessId, banks)
                        result.success(saved)
                    } catch (e: Exception) {
                        Log.w(TAG, "DISABLED_BANKS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }

                // Retention R1 (owner D-R1, 2026-11-24): the plan's history length. Dart sends it
                // only after a server-confirmed read; Kotlin never guesses it. Accepted only for
                // this phone's own owner scope (resolved natively), so an employee's phone or a
                // foreign shop id changes nothing. Then the background cleanup is queued.
                "setRetentionDays" -> {
                    try {
                        val scope = resolveOwnerScope()
                        val businessId = call.argument<String>("businessId")
                        val days = call.argument<Number>("days")?.toInt()
                        val freeDays = call.argument<Number>("freeDays")?.toInt()
                        val longestDays = call.argument<Number>("longestDays")?.toInt()
                        val isPremium = call.argument<Boolean>("isPremium")
                        val premiumExpiresAtMs = call.argument<Number>("premiumExpiresAtMs")?.toLong()
                        if (scope == null || businessId.isNullOrBlank() || businessId != scope.first) {
                            Log.i(TAG, "RETENTION_DAYS_REJECTED reason=SCOPE")
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val saved = RetentionStore.saveConfirmedPlan(
                            context = applicationContext,
                            businessId = businessId,
                            days = days,
                            freeDays = freeDays,
                            longestDays = longestDays,
                            isPremium = isPremium,
                            premiumExpiresAtMs = premiumExpiresAtMs,
                        )
                        if (saved) RetentionWorker.schedule(applicationContext)
                        result.success(saved)
                    } catch (e: Exception) {
                        Log.w(TAG, "RETENTION_DAYS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }

                // Explicitly persist business_id from Flutter Auth session
                // ✅ SINGLE SOURCE OF TRUTH: This is the ONLY method that should save businessId
                // Then schedules matching for this owner (part C: no paymentEvents upload)
                "setBusinessId" -> {
                    try {
                        val businessId = call.argument<String>("businessId")
                        
                        if (businessId.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "businessId cannot be blank", null)
                            return@setMethodCallHandler
                        }
                        
                        // Optional: Validate Firestore auto-ID format (20 alphanumeric)
                        if (!FIRESTORE_AUTO_ID_REGEX.matches(businessId)) {
                            Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_FORMAT_UNEXPECTED")
                            // Continue anyway - format validation is not critical
                        }
                        
                        // G1 / O12: the scope is bound to the CURRENT FirebaseAuth uid.
                        // No signed-in user -> nothing is stored (fail closed).
                        val authUid = FirebaseAuth.getInstance().currentUser?.uid
                        if (authUid.isNullOrBlank()) {
                            Log.w("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_REJECTED reason=AUTH_MISSING")
                            result.error("AUTH_MISSING", "No signed-in user", null)
                            return@setMethodCallHandler
                        }
                        // Optional caller check: Dart passes the uid it resolved the business
                        // for. A different signed-in uid means a stale call -> reject.
                        val expectedOwnerUid = call.argument<String>("ownerUid")
                        if (!expectedOwnerUid.isNullOrBlank() && expectedOwnerUid != authUid) {
                            Log.w("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_REJECTED reason=OWNER_MISMATCH")
                            result.error("OWNER_MISMATCH", "Signed-in user changed", null)
                            return@setMethodCallHandler
                        }

                        // Same uid + same business already bound -> keep its binding time
                        // (a PIN re-entry after app-lock must not move the replay boundary).
                        val existing = EncryptedPrefsManager.getValidScope(applicationContext, authUid)
                        val establishedAtMs = if (existing != null && existing.businessId == businessId) {
                            existing.establishedAtMs
                        } else {
                            System.currentTimeMillis()
                        }

                        // Step 1: Atomic write business_id + business_owner_uid + scope_established_at
                        val committed = EncryptedPrefsManager.setBusinessScope(
                            applicationContext,
                            businessId,
                            authUid,
                            establishedAtMs,
                        )
                        if (!committed) {
                            result.error("SCOPE_SAVE_FAILED", "Capture scope was not stored", null)
                            return@setMethodCallHandler
                        }
                        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_RETURNED")

                        // After a valid binding, match THIS owner's payments captured while
                        // signed out. Part C: matching only — nothing is uploaded to paymentEvents.
                        PaymentMatchWorker.scheduleNow(applicationContext)
                        Log.d(TAG, "📅 PaymentMatchWorker scheduled after binding")
                        
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ setBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                "pauseOwnerCapture", "resumeOwnerCaptureAfterPin" -> {
                    val uid = call.argument<String>("ownerUid")
                    val pausing = call.method == "pauseOwnerCapture"
                    val context = applicationContext
                    // Pausing waits for an in-progress SQLite insert, off the UI thread.
                    // MethodChannel.Result MUST be invoked on the Android UI thread.
                    captureControlExecutor.execute {
                        try {
                            if (uid.isNullOrBlank() || FirebaseAuth.getInstance().currentUser?.uid != uid) {
                                runOnUiThread { result.success(false) }
                            } else if (pausing) {
                                val paused = EncryptedPrefsManager.pauseCapture(context, uid)
                                if (paused) {
                                    try {
                                        FirestoreSyncWorker.cancel(context)
                                    } catch (e: Exception) {
                                        // The durable scope gate also blocks new background work.
                                        Log.w(TAG, "CAPTURE_WORK_CANCEL_FAILED error=${e.javaClass.simpleName}")
                                        try {
                                            PaymentMatchWorker.cancel(context)
                                        } catch (matchError: Exception) {
                                            Log.w(TAG, "CAPTURE_MATCH_CANCEL_FAILED error=${matchError.javaClass.simpleName}")
                                        }
                                    }
                                }
                                runOnUiThread { result.success(paused) }
                            } else {
                                val resumed = EncryptedPrefsManager.resumeCaptureAfterPin(context, uid)
                                runOnUiThread { result.success(resumed) }
                            }
                        } catch (e: Exception) {
                            Log.w(TAG, "CAPTURE_CONTROL_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread { result.error("CAPTURE_CONTROL_FAILED", null, null) }
                        }
                    }
                }

                "clearBusinessId", "clearAuthData" -> {
                    try {
                        // G1: stop sync work first; a cancelled run unlocks its own rows
                        // back to `pending`. Rows are never deleted.
                        try {
                            FirestoreSyncWorker.cancel(applicationContext)
                        } catch (e: Exception) {
                            Log.w("PaybirrCaptureDiag", "SYNC_WORK_CANCEL_FAILED error=${e.javaClass.simpleName}")
                        }
                        val committed = EncryptedPrefsManager.clearBusinessScope(applicationContext)
                        if (committed) {
                            EncryptedPrefsManager.clearCaptureControlsOnFullSignOut(applicationContext)
                            RemotePatternSync.resetAllowedBanksOnSignOut(applicationContext)
                            DisabledBanksStore.reset(applicationContext)
                            result.success(true)
                        } else {
                            Log.w("PaybirrCaptureDiag", "IDENTITY_SCOPE_CLEAR_FAILED")
                            result.error("SCOPE_CLEAR_FAILED", "Capture scope was not cleared", null)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ clearBusinessId/clearAuthData failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                // Manual sync trigger (testing / pull-to-refresh)
                "triggerSync" -> {
                    try {
                        PaymentMatchWorker.scheduleNow(applicationContext) // part C: no upload
                        result.success(true)
                        Log.d(TAG, "📅 Manual sync triggered")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ triggerSync failed", e)
                        result.error("SYNC_ERROR", "Failed to trigger sync: ${e.message}", null)
                    }
                }

                // §7w: the two things the owner's Home banner must tell the truth about.
                // 1) Is PayBirr allowed to read notifications? (exact component match,
                //    not a substring, so a similarly named app can not fool it)
                "isNotificationListenerEnabled" -> {
                    try {
                        val me = ComponentName(applicationContext, PaybirrNotificationListenerService::class.java)
                        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                        val enabled = !flat.isNullOrEmpty() && flat.split(":").any {
                            ComponentName.unflattenFromString(it) == me
                        }
                        result.success(enabled)
                    } catch (e: Exception) {
                        Log.w(TAG, "NOTIF_LISTENER_CHECK_FAILED error=${e.javaClass.simpleName}")
                        result.success(false) // fail closed: the banner shows
                    }
                }
                "openNotificationListenerSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "NOTIF_LISTENER_SETTINGS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }
                // 2) Is the phone's battery saver allowed to stop PayBirr? (Android 6+)
                "isBatteryUnrestricted" -> {
                    try {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                                pm.isIgnoringBatteryOptimizations(packageName)
                        )
                    } catch (e: Exception) {
                        Log.w(TAG, "BATTERY_CHECK_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }
                "openBatterySettings" -> {
                    try {
                        val list = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            startActivity(list)
                        } catch (e: Exception) {
                            startActivity(
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "BATTERY_SETTINGS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }

                // O104 (owner 2026-11-27): the owner's phone time must be "Automatic". Read only;
                // capture never depends on it. Unreadable → false (fail closed: the page shows).
                "isPhoneClockTrusted" -> {
                    try {
                        result.success(NativePaymentDatabase.phoneClockTrusted(applicationContext))
                    } catch (e: Exception) {
                        Log.w(TAG, "PHONE_CLOCK_TRUST_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }
                "openDateSettings" -> {
                    try {
                        try {
                            startActivity(Intent(Settings.ACTION_DATE_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        } catch (e: Exception) {
                            Log.w(TAG, "DATE_SETTINGS_FAILED error=${e.javaClass.simpleName} action=OPEN_SETTINGS")
                            startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "SETTINGS_OPEN_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }

                // O59: time since boot, including deep sleep. Unaffected by
                // the user changing the phone clock (request timers).
                "elapsedRealtime" -> result.success(SystemClock.elapsedRealtime())

                // Legacy queue methods — now no-ops (Kotlin handles the queue)
                "getQueuedNotifications" -> result.success(emptyList<Any>())
                "deleteQueuedNotifications" -> result.success(0)
                "incrementRetryCount" -> result.success(0)
                "registerBackgroundCallback" -> result.success(true)
                "backgroundProcessingComplete" -> result.success(true)

                else -> result.notImplemented()
            }
        }

        Log.d(TAG, "✅ MethodChannel ready — Flutter UI can read payment events")
    }

    override fun onResume() {
        super.onResume()
        activityResumed = true
        // PR 2: back from Android Settings etc. → listener (re)started, SIM checked now.
        try {
            SimLock.onAppResumed(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_RESUME_FAILED error=${e.javaClass.simpleName}")
        }
        // Activity resume is not proof of a screen reload; correlate with query markers.
        Log.i("PaybirrCaptureDiag", "UI_ACTIVITY_RESUMED")
        // Task 9: backup check (30 minutes SDK-throttled) + ensure real-time listener is attached.
        try {
            RemotePatternSync.checkBackupOnResume(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "REMOTE_CONFIG_RESUME_FAILED error=${e.javaClass.simpleName}")
        }
        val inMaintenance = RemotePatternSync.isMaintenanceEnabled()
        // Owner 2026-11-01 (§7l): opening the app also retries waiting payments (cheap when
        // none wait: SQLite only). Never required — network and SMS triggers do the same.
        if (!inMaintenance) {
            try {
                MatchKick.kick(applicationContext, "resume", expedite = true)
            } catch (e: Exception) {
                Log.w(TAG, "RESUME_KICK_FAILED error=${e.javaClass.simpleName}")
            }
            // §7t E4: watch this owner's open offers only while the app is on screen.
            try {
                OfferStatusWatch.onResume(applicationContext)
            } catch (e: Exception) {
                Log.w(TAG, "OFFER_WATCH_RESUME_FAILED error=${e.javaClass.simpleName}")
            }
        }
        // Retention R1: old payments are deleted by one-time background work that starts 30 s
        // from now at the earliest and does a full pass at most once per interval. Nothing is
        // read or deleted here on the UI thread.
        try {
            RetentionWorker.schedule(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "RETENTION_SCHEDULE_FAILED error=${e.javaClass.simpleName}")
        }
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        // Task 9 Maintenance Mode: swallow hardware back on Android <= 12 before it reaches Navigator.
        if (RemotePatternSync.isMaintenanceEnabled()) {
            return
        }
        super.onBackPressed()
    }

    override fun onPause() {
        activityResumed = false
        try {
            OfferStatusWatch.onPause()
        } catch (e: Exception) {
            Log.w(TAG, "OFFER_WATCH_PAUSE_FAILED error=${e.javaClass.simpleName}")
        }
        super.onPause()
    }

    override fun onDestroy() {
        activityResumed = false
        RemotePatternSync.setUiMaintenanceListener(null)
        RemotePatternSync.setUiAppUpdateListener(null)
        remoteConfigChannel = null
        appUpdateChannel = null
        if (SimLock.foregroundSignOutListener === simLockSignOutListener) {
            SimLock.foregroundSignOutListener = null
        }
        simLockSignOutListener = null
        simLockChannel = null
        pendingPhoneStateResult?.success("denied")
        pendingPhoneStateResult = null
        notificationChannel = null
        if (ledgerReceiverRegistered) {
            try {
                unregisterReceiver(ledgerRefreshReceiver)
            } catch (e: IllegalArgumentException) {
                Log.w(TAG, "Ledger refresh receiver was already unregistered")
            }
            ledgerReceiverRegistered = false
        }
        super.onDestroy()
    }

    /**
     * PR 2 SIM lock bridge (owner only; Flutter decides the role). Subscription ids never
     * cross this channel — only booleans and fixed result codes.
     */
    private fun configureSimLockChannel(engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, SIM_LOCK_CHANNEL)
        simLockChannel = channel
        val listener: (String) -> Unit = { notice ->
            simLockChannel?.invokeMethod(
                "onSimLockSignedOut",
                mapOf("uid" to notice.substringBefore('|'), "notice" to notice),
            )
        }
        simLockSignOutListener = listener
        SimLock.foregroundSignOutListener = listener
        try {
            SimLock.ensureWatching(applicationContext)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_WATCH_START_FAILED error=${e.javaClass.simpleName}")
        }
        channel.setMethodCallHandler { call, result ->
            val context = applicationContext
            when (call.method) {
                "getStatus" -> {
                    val uid = call.argument<String>("ownerUid")
                    simLockExecutor.execute {
                        try {
                            val granted = SimLock.hasPermission(context)
                            val registered = !uid.isNullOrBlank() && SimLock.isRegistered(context, uid)
                            runOnUiThread {
                                result.success(mapOf("permission" to granted, "registered" to registered))
                            }
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_STATUS_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread { result.error("SIM_STATUS_FAILED", null, null) }
                        }
                    }
                }
                "register" -> {
                    val uid = call.argument<String>("ownerUid")
                    val replace = call.argument<Boolean>("replace") == true
                    simLockExecutor.execute {
                        val code = try {
                            if (uid.isNullOrBlank() || FirebaseAuth.getInstance().currentUser?.uid != uid) {
                                "failed"
                            } else {
                                when (SimLock.register(context, uid, replace)) {
                                    SimLock.RegisterResult.REGISTERED -> {
                                        SimLock.onRegistered(context)
                                        "registered"
                                    }
                                    SimLock.RegisterResult.ALREADY -> "already"
                                    SimLock.RegisterResult.NO_PERMISSION -> "no_permission"
                                    SimLock.RegisterResult.FAILED -> "failed"
                                }
                            }
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_REGISTER_CALL_FAILED error=${e.javaClass.simpleName}")
                            "failed"
                        }
                        runOnUiThread { result.success(code) }
                    }
                }
                "requestPermission" -> {
                    try {
                        if (SimLock.hasPermission(context)) {
                            result.success("granted")
                        } else if (pendingPhoneStateResult != null) {
                            result.success("denied")
                        } else {
                            pendingPhoneStateResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(android.Manifest.permission.READ_PHONE_STATE),
                                REQUEST_PHONE_STATE,
                            )
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "SIM_PERMISSION_REQUEST_FAILED error=${e.javaClass.simpleName}")
                        pendingPhoneStateResult = null
                        result.success("denied")
                    }
                }
                "openAppSettings" -> {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "SIM_APP_SETTINGS_FAILED error=${e.javaClass.simpleName}")
                        result.success(false)
                    }
                }
                // Off the UI thread (lock + disk read). A real null means "absent";
                // a read failure stays an error so Flutter keeps every forced-exit guard.
                "peekNotice" -> {
                    simLockExecutor.execute {
                        try {
                            val uid = EncryptedPrefsManager.peekSimLockNotice(context)
                            runOnUiThread { result.success(uid) }
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_NOTICE_READ_FAILED error=${e.javaClass.simpleName}")
                            runOnUiThread { result.error("SIM_NOTICE_READ_FAILED", null, null) }
                        }
                    }
                }
                "clearNotice" -> {
                    // A1: the exact stored value (`uid` or `uid|auth_time`).
                    val expected = call.argument<String>("notice")
                    simLockExecutor.execute {
                        val cleared = try {
                            !expected.isNullOrBlank() &&
                                EncryptedPrefsManager.clearSimLockNotice(context, expected)
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_NOTICE_CALL_FAILED error=${e.javaClass.simpleName}")
                            false
                        }
                        runOnUiThread { result.success(cleared) }
                    }
                }
                // B5: PIN-only return check — a fixed decision name only (no SIM id).
                "pinReturnDecision" -> {
                    val uid = call.argument<String>("ownerUid")
                    simLockExecutor.execute {
                        val decision = try {
                            if (uid.isNullOrBlank()) null
                            else SimLock.pinReturnDecision(context, uid).name
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_RETURN_CALL_FAILED error=${e.javaClass.simpleName}")
                            null
                        }
                        runOnUiThread { result.success(decision) }
                    }
                }
                // Real OTP verified: the old SIM list is not trusted until replaced.
                "markReplacePending" -> {
                    val uid = call.argument<String>("ownerUid")
                    simLockExecutor.execute {
                        val ok = try {
                            !uid.isNullOrBlank() &&
                                FirebaseAuth.getInstance().currentUser?.uid == uid &&
                                SimLock.markReplacePending(context, uid)
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_PENDING_CALL_FAILED error=${e.javaClass.simpleName}")
                            false
                        }
                        runOnUiThread { result.success(ok) }
                    }
                }
                // Delete Account: only this uid's SIM list; confirmed removed.
                "deleteForAccount" -> {
                    val uid = call.argument<String>("ownerUid")
                    simLockExecutor.execute {
                        val ok = try {
                            !uid.isNullOrBlank() && SimLock.deleteForAccount(context, uid)
                        } catch (e: Exception) {
                            Log.w(TAG, "SIM_DELETE_CALL_FAILED error=${e.javaClass.simpleName}")
                            false
                        }
                        runOnUiThread { result.success(ok) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_PHONE_STATE) return
        val pending = pendingPhoneStateResult ?: return
        pendingPhoneStateResult = null
        try {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED
            val code = when {
                granted -> "granted"
                !ActivityCompat.shouldShowRequestPermissionRationale(
                    this,
                    android.Manifest.permission.READ_PHONE_STATE,
                ) -> "blocked"
                else -> "denied"
            }
            pending.success(code)
        } catch (e: Exception) {
            Log.w(TAG, "SIM_PERMISSION_RESULT_FAILED error=${e.javaClass.simpleName}")
            pending.success("denied")
        }
    }

    private fun configureRemoteConfigChannel(engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, REMOTE_CONFIG_CHANNEL)
        remoteConfigChannel = channel

        RemotePatternSync.setUiMaintenanceListener { state ->
            runOnUiThread {
                try {
                    remoteConfigChannel?.invokeMethod(
                        "onMaintenanceStateChanged",
                        mapOf("enabled" to state.enabled, "message" to state.message),
                    )
                } catch (e: Exception) {
                    Log.w(TAG, "MAINTENANCE_CHANNEL_PUSH_FAILED error=${e.javaClass.simpleName}")
                }
                if (!state.enabled && activityResumed) {
                    try {
                        OfferStatusWatch.onResume(applicationContext)
                    } catch (e: Exception) {
                        Log.w(TAG, "MAINTENANCE_OFFER_WATCH_RESUME_FAILED error=${e.javaClass.simpleName}")
                    }
                }
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getMaintenanceState" -> {
                    try {
                        RemotePatternSync.getMaintenanceStateAsync(applicationContext) { state ->
                            runOnUiThread {
                                try {
                                    result.success(
                                        mapOf("enabled" to state.enabled, "message" to state.message),
                                    )
                                } catch (e: Exception) {
                                    Log.w(TAG, "MAINTENANCE_GET_REPLY_FAILED error=${e.javaClass.simpleName}")
                                }
                            }
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "MAINTENANCE_GET_FAILED error=${e.javaClass.simpleName}")
                        result.success(mapOf("enabled" to false, "message" to ""))
                    }
                }
                "refreshMaintenanceState" -> {
                    try {
                        RemotePatternSync.forceRefreshForRetry(applicationContext) { state ->
                            runOnUiThread {
                                try {
                                    result.success(
                                        mapOf("enabled" to state.enabled, "message" to state.message),
                                    )
                                } catch (e: Exception) {
                                    Log.w(TAG, "MAINTENANCE_REFRESH_REPLY_FAILED error=${e.javaClass.simpleName}")
                                }
                            }
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "MAINTENANCE_REFRESH_FAILED error=${e.javaClass.simpleName}")
                        result.success(
                            mapOf(
                                "enabled" to RemotePatternSync.isMaintenanceEnabled(),
                                "message" to RemotePatternSync.currentMaintenanceState().message,
                            ),
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * O97: Force/Soft update uses its own channel because Dart allows one handler per channel and
     * `remote_config` is owned by MaintenanceService. Same RemotePatternSync instance and listener.
     */
    private fun configureAppUpdateChannel(engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, APP_UPDATE_CHANNEL)
        appUpdateChannel = channel

        RemotePatternSync.setUiAppUpdateListener { state ->
            runOnUiThread {
                try {
                    appUpdateChannel?.invokeMethod("onAppUpdateStateChanged", appUpdateMap(state))
                } catch (e: Exception) {
                    Log.w(TAG, "APP_UPDATE_CHANNEL_PUSH_FAILED error=${e.javaClass.simpleName}")
                }
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppUpdateState" -> {
                    try {
                        RemotePatternSync.getAppUpdateStateAsync(applicationContext) { state ->
                            runOnUiThread {
                                try {
                                    result.success(appUpdateMap(state))
                                } catch (e: Exception) {
                                    Log.w(TAG, "APP_UPDATE_GET_REPLY_FAILED error=${e.javaClass.simpleName}")
                                }
                            }
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "APP_UPDATE_GET_FAILED error=${e.javaClass.simpleName}")
                        result.success(appUpdateMap(AppUpdateState()))
                    }
                }
                "refreshAppUpdateState" -> {
                    try {
                        RemotePatternSync.forceRefreshForRetry(applicationContext) { _ ->
                            runOnUiThread {
                                try {
                                    result.success(appUpdateMap(RemotePatternSync.currentAppUpdateState()))
                                } catch (e: Exception) {
                                    Log.w(TAG, "APP_UPDATE_REFRESH_REPLY_FAILED error=${e.javaClass.simpleName}")
                                }
                            }
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "APP_UPDATE_REFRESH_FAILED error=${e.javaClass.simpleName}")
                        result.success(appUpdateMap(RemotePatternSync.currentAppUpdateState()))
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** O97: one map shape for get / refresh / push; `installedBuild` comes from the same versionCode Task 9 uses. */
    private fun appUpdateMap(state: AppUpdateState): Map<String, Any> = mapOf(
        "installedBuild" to RemotePatternSync.installedVersionCode(),
        "minSupportedBuild" to state.minSupportedBuild,
        "latestBuild" to state.latestBuild,
        "url" to state.url,
        "messageAm" to state.messageAm,
        "messageEn" to state.messageEn,
        "packageName" to packageName,
    )

    private fun configureEmployeeHistoryChannel(engine: FlutterEngine) {
        val history = EmployeeHistoryFile(applicationContext)
        val recovery = EmployeeHistoryFile(applicationContext, recovery = true)
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.example.paybirr/employee_history")
            .setMethodCallHandler { call, result ->
                val method = call.method
                if (method !in setOf("read", "write", "erase", "readRecovery", "writeRecovery")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                employeeHistoryExecutor.execute {
                    try {
                        val uid = call.argument<String>("uid")
                        val firebase = FirebaseAuth.getInstance()
                        val answer: Any? = if (method == "erase") {
                            // Local lifecycle cleanup also runs after auth was cleared.
                            history.erase()
                            recovery.erase()
                            true
                        } else {
                            val shop = call.argument<String>("shop")
                            val verified = call.argument<Boolean>("verified") ?: true
                            require(!uid.isNullOrBlank() && uid == firebase.currentUser?.uid && !shop.isNullOrBlank())
                            val file = if (method.endsWith("Recovery")) recovery else history
                            if (method == "read" || method == "readRecovery") {
                                file.read(uid, shop, eraseOnMismatch = verified)
                            } else {
                                file.write(uid, shop, requireNotNull(call.argument<String>("rows")))
                                true
                            }
                        }
                        runOnUiThread {
                            if (method == "erase" || uid == firebase.currentUser?.uid) result.success(answer)
                            else result.error("HISTORY_UNAVAILABLE", null, null)
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "EMPLOYEE_HISTORY_IO_FAILED error=${e.javaClass.simpleName}")
                        runOnUiThread { result.error("HISTORY_UNAVAILABLE", null, null) }
                    }
                }
            }
    }

    /** SQLite and row collection run off the UI thread, for summaries as well
     * as pages. A queued answer never crosses an owner scope change. */
    private fun readOwnerLedger(
        scope: Pair<String, String>,
        method: String,
        result: MethodChannel.Result,
        read: (NativePaymentDatabase) -> List<Map<String, Any?>>,
    ) {
        ledgerRangeExecutor.execute {
            try {
                if (resolveOwnerScope() != scope) {
                    runOnUiThread { result.error("LEDGER_UNAVAILABLE", null, null) }
                    return@execute
                }
                val db = NativePaymentDatabase(applicationContext)
                val rows = try {
                    read(db)
                } finally {
                    db.close()
                }
                Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_RESULT method=$method rows=${rows.size}")
                runOnUiThread {
                    try {
                        if (resolveOwnerScope() == scope) result.success(rows)
                        else result.error("LEDGER_UNAVAILABLE", null, null)
                    } catch (e: Exception) {
                        Log.w(TAG, "LEDGER_READ_SCOPE_FAILED method=$method error=${e.javaClass.simpleName}")
                        result.error("LEDGER_UNAVAILABLE", null, null)
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "LEDGER_READ_FAILED method=$method error=${e.javaClass.simpleName}")
                runOnUiThread { result.error("DB_ERROR", null, null) }
            }
        }
    }

    /**
     * Owner scope for local reads. Resolved NATIVELY (never trusted from Dart):
     * FirebaseAuth uid + the EncryptedPrefs scope bound to that uid (G1).
     * Fail closed -> null (Rule 2/18). Returns Pair(businessId, authUid).
     */
    private fun resolveOwnerScope(): Pair<String, String>? {
        val uid = FirebaseAuth.getInstance().currentUser?.uid
        val businessId = EncryptedPrefsManager.getScopedBusinessId(applicationContext, uid)
        if (uid.isNullOrBlank() || businessId.isNullOrBlank()) {
            Log.i("PaybirrCaptureDiag", "UI_LEDGER_SCOPE_MISSING authPresent=${!uid.isNullOrBlank()} businessPresent=${!businessId.isNullOrBlank()}")
            return null
        }
        Log.i("PaybirrCaptureDiag", "UI_LEDGER_SCOPE_PRESENT")
        return Pair(businessId, uid)
    }
}
