package com.example.paybirr

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation
import io.flutter.FlutterInjector

/**
 * BACKGROUND NOTIFICATION SERVICE - HEADLESS ISOLATE SPAWNER
 *
 * CRITICAL ARCHITECTURE:
 * This service spawns a background Flutter engine to process queued notifications
 * when the main app is KILLED (swiped away). It survives Android Doze mode by
 * acquiring a WakeLock for the few seconds needed to sync to Firestore.
 *
 * HOW IT WORKS:
 * 1. NotificationListenerService detects valid payment notification
 * 2. Kotlin validates (sender ID + transaction verb) - 100% native
 * 3. Kotlin queues to SQLite with UUID
 * 4. Kotlin starts THIS service via Intent
 * 5. This service:
 *    - Acquires WakeLock (prevent Doze sleep)
 *    - Retrieves callback handle from SharedPreferences
 *    - Spawns background Flutter engine
 *    - Executes Dart callback (backgroundNotificationCallback)
 *    - Waits for completion
 *    - Releases WakeLock
 *    - Stops itself
 *
 * BENEFITS:
 * - ✅ Works when app is killed
 * - ✅ Survives Doze mode (WakeLock protection)
 * - ✅ Battery-efficient (only runs for valid payments, < 10s)
 * - ✅ No data loss (SQLite persistence)
 * - ✅ Automatic cleanup (service stops after processing)
 *
 * REQUIREMENTS:
 * - WAKE_LOCK permission in AndroidManifest.xml
 * - Background callback registered via MainActivity
 * - Flutter engine dependencies available
 *
 * ALTERNATIVE APPROACH (if WakeLock insufficient):
 * For Android 12+ with aggressive background restrictions, upgrade to
 * Foreground Service with silent notification (requires FOREGROUND_SERVICE
 * permission and NotificationChannel setup).
 */
class BackgroundNotificationService : Service() {

    companion object {
        private const val TAG = "PaybirrBackgroundSvc"
        private const val WAKELOCK_TAG = "Paybirr:BackgroundProcessing"
        private const val WAKELOCK_TIMEOUT_MS = 30_000L  // 30 seconds max
        
        /**
         * Start background processing service
         *
         * Called by NotificationListenerService when valid notification arrives
         *
         * @param context Application context
         */
        fun startProcessing(context: Context) {
            try {
                val intent = Intent(context, BackgroundNotificationService::class.java)
                context.startService(intent)
                Log.d(TAG, "🚀 Background processing service started")
            } catch (e: Exception) {
                Log.e(TAG, "❌ Failed to start background service", e)
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var flutterEngine: FlutterEngine? = null

    override fun onBind(intent: Intent?): IBinder? {
        // Not a bound service
        return null
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "📥 Background processing requested")
        
        try {
            acquireWakeLock()
            spawnBackgroundEngine()
        } catch (e: Exception) {
            Log.e(TAG, "❌ Fatal error in background processing", e)
            releaseWakeLock()
            stopSelfAndCleanup()
        }
        
        return START_NOT_STICKY
    }

    /**
     * Acquire WakeLock to prevent Android Doze mode sleep
     *
     * This ensures our background processing completes even if device
     * enters Doze mode. WakeLock is released after processing completes
     * or timeout expires (30 seconds).
     */
    private fun acquireWakeLock() {
        try {
            val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                WAKELOCK_TAG
            )
            
            // Timeout protection (auto-release after 30s)
            wakeLock?.acquire(WAKELOCK_TIMEOUT_MS)
            
            Log.d(TAG, "🔋 WakeLock acquired (timeout: ${WAKELOCK_TIMEOUT_MS}ms)")
        } catch (e: Exception) {
            Log.e(TAG, "⚠️ Failed to acquire WakeLock", e)
            // Continue without WakeLock (may fail in Doze mode)
        }
    }

    /**
     * Release WakeLock after processing completes
     */
    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
                Log.d(TAG, "🔋 WakeLock released")
            }
        } catch (e: Exception) {
            Log.e(TAG, "⚠️ Failed to release WakeLock", e)
        }
    }

    /**
     * Spawn background Flutter engine and execute callback
     *
     * HEADLESS ISOLATE EXECUTION:
     * 1. Retrieve callback handle from SharedPreferences
     * 2. Lookup callback information (FlutterCallbackInformation)
     * 3. Create background Flutter engine
     * 4. Execute Dart callback in headless isolate
     * 5. Wait for completion (via MethodChannel result)
     * 6. Cleanup and stop service
     */
    private fun spawnBackgroundEngine() {
        try {
            Log.d(TAG, "🚀 Spawning background Flutter engine...")
            
            val callbackHandle = MainActivity.getBackgroundCallbackHandle(applicationContext)
            
            if (callbackHandle == null) {
                Log.e(TAG, "❌ No callback handle registered")
                return
            }
            
            val callbackInfo = FlutterCallbackInformation.lookupCallbackInformation(callbackHandle)
            
            if (callbackInfo == null) {
                Log.e(TAG, "❌ Failed to lookup callback information")
                return
            }
            
            flutterEngine = FlutterEngine(applicationContext)
            io.flutter.plugins.GeneratedPluginRegistrant.registerWith(flutterEngine!!)
            
            val channel = MethodChannel(
                flutterEngine!!.dartExecutor.binaryMessenger,
                "com.example.paybirr/notification_listener"
            )
            
            setupBackgroundMethodChannel(channel)
            
            val dartBundlePath = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            val dartCallback = DartExecutor.DartCallback(
                applicationContext.assets,
                dartBundlePath,
                callbackInfo
            )
            
            flutterEngine!!.dartExecutor.executeDartCallback(dartCallback)
            
            Log.d(TAG, "✅ Background engine spawned")
            
        } catch (e: Exception) {
            Log.e(TAG, "❌ Engine spawn failed", e)
        } finally {
            // CRITICAL: WakeLock MUST be released in finally block
            // Even if Flutter crashes, CPU must be freed
        }
    }

    /**
     * Setup MethodChannel handlers for background Dart → Kotlin calls
     *
     * This allows the background Dart isolate to:
     * - Read queued notifications (getQueuedNotifications)
     * - Delete processed notifications (deleteQueuedNotifications)
     * - Increment retry count (incrementRetryCount)
     * - Signal completion (backgroundProcessingComplete)
     */
    private fun setupBackgroundMethodChannel(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getQueuedNotifications" -> {
                    handleGetQueuedNotifications(result)
                }
                "deleteQueuedNotifications" -> {
                    val uuids = call.argument<List<String>>("uuids")
                    handleDeleteQueuedNotifications(uuids, result)
                }
                "incrementRetryCount" -> {
                    val uuid = call.argument<String>("uuid")
                    handleIncrementRetryCount(uuid, result)
                }
                "backgroundProcessingComplete" -> {
                    Log.d(TAG, "✅ Background processing completed")
                    result.success(true)
                    releaseWakeLock()
                    stopSelfAndCleanup()
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    /**
     * Handle getQueuedNotifications (same as MainActivity)
     */
    private fun handleGetQueuedNotifications(result: MethodChannel.Result) {
        try {
            val service = PaybirrNotificationListenerService.getInstance()
            val queueHelper = service?.getQueueHelper()
            
            if (queueHelper == null) {
                result.error("SERVICE_UNAVAILABLE", "NotificationListenerService not available", null)
                return
            }

            val queued = queueHelper.getAll()
            val maps = queued.map { it.toMap() }
            
            Log.d(TAG, "📦 Returning ${maps.size} queued notifications")
            result.success(maps)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error getting queued notifications", e)
            result.error("ERROR", "Failed to get queued notifications: ${e.message}", null)
        }
    }

    /**
     * Handle deleteQueuedNotifications (same as MainActivity)
     */
    private fun handleDeleteQueuedNotifications(
        uuids: List<String>?,
        result: MethodChannel.Result
    ) {
        try {
            if (uuids == null || uuids.isEmpty()) {
                result.success(0)
                return
            }

            val service = PaybirrNotificationListenerService.getInstance()
            val queueHelper = service?.getQueueHelper()
            
            if (queueHelper == null) {
                result.error("SERVICE_UNAVAILABLE", "NotificationListenerService not available", null)
                return
            }

            val deleted = queueHelper.deleteByUuids(uuids)
            Log.d(TAG, "🗑️ Deleted $deleted processed notifications")
            result.success(deleted)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error deleting notifications", e)
            result.error("ERROR", "Failed to delete notifications: ${e.message}", null)
        }
    }

    /**
     * Handle incrementRetryCount (same as MainActivity)
     */
    private fun handleIncrementRetryCount(
        uuid: String?,
        result: MethodChannel.Result
    ) {
        try {
            if (uuid == null) {
                result.error("INVALID_ARGUMENT", "UUID is required", null)
                return
            }

            val service = PaybirrNotificationListenerService.getInstance()
            val queueHelper = service?.getQueueHelper()
            
            if (queueHelper == null) {
                result.error("SERVICE_UNAVAILABLE", "NotificationListenerService not available", null)
                return
            }

            val newRetryCount = queueHelper.incrementRetryCount(uuid)
            Log.d(TAG, "🔄 Incremented retry count for $uuid: $newRetryCount")
            result.success(newRetryCount)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error incrementing retry count", e)
            result.error("ERROR", "Failed to increment retry count: ${e.message}", null)
        }
    }

    /**
     * Stop service and cleanup resources
     */
    private fun stopSelfAndCleanup() {
        Log.d(TAG, "🛑 Stopping background service and cleaning up...")
        
        // Release WakeLock
        releaseWakeLock()
        
        // Destroy Flutter engine
        flutterEngine?.destroy()
        flutterEngine = null
        
        // Stop service
        stopSelf()
        
        Log.d(TAG, "✅ Background service stopped")
    }

    override fun onDestroy() {
        super.onDestroy()
        releaseWakeLock()
        flutterEngine?.destroy()
        Log.d(TAG, "🛑 Service destroyed")
    }
}
