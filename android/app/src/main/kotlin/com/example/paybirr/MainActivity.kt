package com.example.paybirr

import android.os.Bundle
import android.util.Log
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

        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )

        channel.setMethodCallHandler { call, result ->
            when (call.method) {

                // Flutter UI reads payment events for display
                "getPaymentEvents" -> {
                    try {
                        val db = NativePaymentDatabase(applicationContext)
                        val events = db.getAllForDisplay()
                        db.close()
                        result.success(events)
                        Log.d(TAG, "📋 Returned ${events.size} events to Flutter")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ getPaymentEvents failed", e)
                        result.error("DB_ERROR", "Failed to read events: ${e.message}", null)
                    }
                }

                // Explicitly persist business_id from Flutter Auth session
                "setBusinessId" -> {
                    val businessId = call.argument<String>("businessId")
                    if (!businessId.isNullOrBlank()) {
                        EncryptedPrefsManager.savePersistentBusinessId(applicationContext, businessId)
                        FirestoreSyncWorker.schedule(applicationContext)
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "businessId cannot be blank", null)
                    }
                }

                "clearBusinessId", "clearAuthData" -> {
                    EncryptedPrefsManager.clearPersistentBusinessId(applicationContext)
                    result.success(true)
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

    override fun onDestroy() {
        super.onDestroy()
    }
}
