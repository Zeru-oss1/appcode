package com.example.paybirr

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.firebase.auth.FirebaseAuth
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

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
        const val ACTION_LOCAL_LEDGER_CHANGED =
            "com.example.paybirr.LOCAL_LEDGER_CHANGED"
        
        // Order 5: Standard Firestore auto-ID format (exactly 20 alphanumeric)
        private val FIRESTORE_AUTO_ID_REGEX = Regex("^[A-Za-z0-9]{20}$")
    }

    private var notificationChannel: MethodChannel? = null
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
        
        // Listen to Auth state changes to persist business_id and trigger pending queue sync,
        // or wipe stored business_id immediately upon logout (Constraint 2: Explicit Logout Sanitation).
        // Auth state changes (token expiry) no longer clear the business_id.
        // business_id is ONLY persisted on explicit login and ONLY cleared on explicit logout via Flutter UI.
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                        val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
                        result.success(businessId)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ getPersistentBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                "clearPersistentBusinessId" -> {
                    try {
                        EncryptedPrefsManager.clearPersistentBusinessId(applicationContext)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ clearPersistentBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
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
                    // Read-only query for UI display
                    try {
                        val db = NativePaymentDatabase(applicationContext)
                        val failed = db.getFailedEvents()
                        db.close()
                        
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
                        if (scope == null) {
                            Log.w(TAG, "🚫 getOwnerIncoming: no auth/business scope (fail closed)")
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        val limit = call.argument<Int>("limit") ?: 50
                        val db = NativePaymentDatabase(applicationContext)
                        try {
                            val rows = db.getIncomingForOwner(scope.first, scope.second, limit)
                            Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_RESULT method=getOwnerIncoming count=${rows.size}")
                            result.success(rows)
                        } finally {
                            db.close()
                        }
                    } catch (e: Exception) {
                        Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_FAILED method=getOwnerIncoming error=${e.javaClass.simpleName}")
                        result.error("DB_ERROR", "Failed to read owner payments", null)
                    }
                }

                "getOwnerTotals" -> {
                    Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_STARTED method=getOwnerTotals")
                    try {
                        val scope = resolveOwnerScope()
                        val fromMs = call.argument<Number>("fromMs")?.toLong()
                        val toMs = call.argument<Number>("toMs")?.toLong()
                        if (scope == null || fromMs == null || toMs == null) {
                            Log.w(TAG, "🚫 getOwnerTotals: missing scope or range (fail closed)")
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        val db = NativePaymentDatabase(applicationContext)
                        try {
                            val rows = db.getOwnerTotals(scope.first, scope.second, fromMs, toMs)
                            Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_RESULT method=getOwnerTotals groups=${rows.size}")
                            result.success(rows)
                        } finally {
                            db.close()
                        }
                    } catch (e: Exception) {
                        Log.i("PaybirrCaptureDiag", "UI_LEDGER_NATIVE_QUERY_FAILED method=getOwnerTotals error=${e.javaClass.simpleName}")
                        result.error("DB_ERROR", "Failed to read owner totals", null)
                    }
                }

                // Explicitly persist business_id from Flutter Auth session
                // ✅ SINGLE SOURCE OF TRUTH: This is the ONLY method that should save businessId
                // Always schedules FirestoreSyncWorker to maintain sync queue integrity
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
                        
                        // Step 1: Write to EncryptedSharedPreferences
                        EncryptedPrefsManager.savePersistentBusinessId(applicationContext, businessId)
                        Log.i("PaybirrCaptureDiag", "IDENTITY_BUSINESS_SAVE_RETURNED")
                        
                        // Step 2: Schedule FirestoreSyncWorker (CRITICAL for Sub-Task 1.4.4 & 1.4.11)
                        FirestoreSyncWorker.schedule(applicationContext)
                        Log.d(TAG, "📅 FirestoreSyncWorker scheduled (zero-cost check on empty queue)")
                        
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ setBusinessId failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                "clearBusinessId", "clearAuthData" -> {
                    try {
                        EncryptedPrefsManager.clearPersistentBusinessId(applicationContext)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ clearBusinessId/clearAuthData failed (Keystore/EncryptedPrefs error)", e)
                        result.error("ENCRYPTED_PREFS_ERROR", e.message ?: "EncryptedSharedPreferences failure", e.stackTraceToString())
                    }
                }

                // Manual sync trigger (testing / pull-to-refresh)
                "triggerSync" -> {
                    try {
                        FirestoreSyncWorker.schedule(applicationContext)
                        result.success(true)
                        Log.d(TAG, "📅 Manual sync triggered")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ triggerSync failed", e)
                        result.error("SYNC_ERROR", "Failed to trigger sync: ${e.message}", null)
                    }
                }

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
        // Activity resume is not proof of a screen reload; correlate with query markers.
        Log.i("PaybirrCaptureDiag", "UI_ACTIVITY_RESUMED")
    }

    override fun onDestroy() {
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
     * Owner scope for local reads. Resolved NATIVELY (never trusted from Dart):
     * FirebaseAuth uid + EncryptedPrefs business_id. Fail closed -> null (Rule 2/18).
     * Returns Pair(businessId, authUid).
     */
    private fun resolveOwnerScope(): Pair<String, String>? {
        val uid = FirebaseAuth.getInstance().currentUser?.uid
        val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
        if (uid.isNullOrBlank() || businessId.isNullOrBlank()) {
            Log.i("PaybirrCaptureDiag", "UI_LEDGER_SCOPE_MISSING authPresent=${!uid.isNullOrBlank()} businessPresent=${!businessId.isNullOrBlank()}")
            return null
        }
        Log.i("PaybirrCaptureDiag", "UI_LEDGER_SCOPE_PRESENT")
        return Pair(businessId, uid)
    }
}
