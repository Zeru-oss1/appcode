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

        // Set MethodChannel handler (Flutter side handles the calls)
        notificationChannel?.setMethodCallHandler { call, result ->
            // Flutter → Android calls (if needed in future)
            // For now, we only do Android → Flutter (via invokeMethod)
            result.notImplemented()
        }

        // Notify NotificationListenerService that channel is ready
        PaybirrNotificationListenerService.getInstance()?.setMethodChannel(notificationChannel!!)
    }

    override fun onDestroy() {
        super.onDestroy()
        notificationChannel = null
    }
}

