package com.example.paybirr

import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity — Flutter entry point.
 *
 * FINAL ARCHITECTURE ROLE:
 *   - Expose MethodChannel API so Flutter UI can READ payment events for display.
 *   - Flutter does NOT manage the queue, parse, or sync.
 *   - All parsing and Firestore sync happens entirely in Kotlin.
 *
 * MethodChannel: "com.example.paybirr/notification_listener"
 *
 * Methods (Flutter → Kotlin):
 *   getPaymentEvents  → List<Map<String, Any?>> from NativePaymentDatabase
 *   triggerSync       → Schedule FirestoreSyncWorker manually (for testing)
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "PaybirrMainActivity"
        private const val CHANNEL_NAME = "com.example.paybirr/notification_listener"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Listen to Auth state changes to trigger offline queue sync when user signs in
        try {
            com.google.firebase.auth.FirebaseAuth.getInstance().addAuthStateListener { auth ->
                if (auth.currentUser != null) {
                    Log.d(TAG, "🔐 User authenticated natively. Triggering pending sync queue.")
                    FirestoreSyncWorker.schedule(applicationContext)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "⚠️ Failed to register native AuthStateListener (Firebase might not be initialized yet)")
        }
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
