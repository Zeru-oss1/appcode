package com.example.paybirr

import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.util.Log

/**
 * MainActivity - Entry point for Paybirr Android app
 *
 * HEADLESS ISOLATE ARCHITECTURE:
 * This activity now supports background callback registration for headless
 * Dart isolate execution. When the app is killed, Kotlin can spawn a
 * background Flutter engine to process queued notifications.
 *
 * Responsibilities:
 * - Setup MethodChannel for notification communication
 * - Register background callback handle (for headless isolate)
 * - Bridge between NotificationListenerService and Flutter
 * - Handle app lifecycle
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "PaybirrMainActivity"
        private const val CHANNEL_NAME = "com.example.paybirr/notification_listener"
        private const val PREFS_NAME = "paybirr_background_prefs"
        private const val CALLBACK_HANDLE_KEY = "paybirr_background_callback_handle"
        
        // Static reference to MethodChannel for NotificationListenerService
        @Volatile
        private var notificationChannel: MethodChannel? = null

        /**
         * Get MethodChannel instance
         *
         * Called by PaybirrNotificationListenerService to send notifications
         */
        fun getNotificationChannel(): MethodChannel? = notificationChannel
        
        /**
         * Get stored background callback handle
         *
         * @return Callback handle (raw long value) or null if not registered
         */
        fun getBackgroundCallbackHandle(context: Context): Long? {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val handle = prefs.getLong(CALLBACK_HANDLE_KEY, -1L)
            return if (handle == -1L) null else handle
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Flutter engine will be configured in configureFlutterEngine()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Setup MethodChannel for notification communication
        notificationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME
        )

        // Set MethodChannel handler for Flutter → Android calls
        notificationChannel?.setMethodCallHandler { call, result ->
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
                "registerBackgroundCallback" -> {
                    val callbackHandle = call.argument<Long>("callbackHandle")
                    handleRegisterBackgroundCallback(callbackHandle, result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // Notify NotificationListenerService that channel is ready
        PaybirrNotificationListenerService.getInstance()?.setMethodChannel(notificationChannel!!)
        
        Log.d(TAG, "✅ MethodChannel configured - ready for notification communication")
    }

    /**
     * Handle getQueuedNotifications call from Flutter
     *
     * Returns: List<Map<String, Any>> with queued events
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
            
            result.success(maps)
        } catch (e: Exception) {
            result.error("ERROR", "Failed to get queued notifications: ${e.message}", null)
        }
    }

    /**
     * Handle deleteQueuedNotifications call from Flutter
     *
     * FIX #3: Delete by UUID list (safe for concurrent processing)
     *
     * @param uuids List of UUIDs to delete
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
            result.success(deleted)
        } catch (e: Exception) {
            result.error("ERROR", "Failed to delete notifications: ${e.message}", null)
        }
    }

    /**
     * Handle incrementRetryCount call from Flutter (FIX #2: Dead-Letter Queue)
     *
     * @param uuid Event UUID to increment retry count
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
            result.success(newRetryCount)
        } catch (e: Exception) {
            result.error("ERROR", "Failed to increment retry count: ${e.message}", null)
        }
    }
    
    /**
     * Handle registerBackgroundCallback call from Flutter
     *
     * HEADLESS ISOLATE REGISTRATION:
     * Saves the callback handle to SharedPreferences so Kotlin can retrieve
     * it later to spawn a background Flutter engine when the app is killed.
     *
     * @param callbackHandle Raw callback handle from Dart (Long value)
     */
    private fun handleRegisterBackgroundCallback(
        callbackHandle: Long?,
        result: MethodChannel.Result
    ) {
        try {
            if (callbackHandle == null) {
                result.error("INVALID_ARGUMENT", "Callback handle is required", null)
                return
            }
            
            // Save callback handle to SharedPreferences
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putLong(CALLBACK_HANDLE_KEY, callbackHandle).apply()
            
            Log.d(TAG, "✅ Background callback registered: $callbackHandle")
            result.success(true)
            
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to register background callback", e)
            result.error("ERROR", "Failed to register callback: ${e.message}", null)
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        notificationChannel = null
    }
}

