package com.example.paybirr

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity - Entry point for Paybirr Android app
 *
 * Responsibilities:
 * - Setup MethodChannel for notification communication
 * - Bridge between NotificationListenerService and Flutter
 * - Handle app lifecycle
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL_NAME = "paybirr/notifications"
        
        // Static reference to MethodChannel for NotificationListenerService
        @Volatile
        private var notificationChannel: MethodChannel? = null

        /**
         * Get MethodChannel instance
         *
         * Called by PaybirrNotificationListenerService to send notifications
         */
        fun getNotificationChannel(): MethodChannel? = notificationChannel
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
                else -> {
                    result.notImplemented()
                }
            }
        }

        // Notify NotificationListenerService that channel is ready
        PaybirrNotificationListenerService.getInstance()?.setMethodChannel(notificationChannel!!)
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

    override fun onDestroy() {
        super.onDestroy()
        notificationChannel = null
    }
}

