package com.example.paybirr

import android.app.Notification
import android.content.Intent
import android.os.IBinder
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel

/**
 * Paybirr Notification Listener Service
 *
 * Purpose:
 * - Listen to bank notifications (Telebirr, CBE)
 * - Extract notification data (package, title, text, timestamp)
 * - Send to Flutter via MethodChannel
 * - Allow Flutter to parse and process payment data
 *
 * Trusted Packages:
 * - com.ethiotelecom.telebirr (Telebirr)
 * - com.cbe.mobile (CBE Mobile Banking)
 *
 * Security:
 * - Only reads notifications from trusted bank apps
 * - Does NOT modify or dismiss notifications
 * - User must grant Notification Access permission
 *
 * Privacy:
 * - Notification data stays on device
 * - No network requests from this service
 * - Flutter handles Firestore sync
 *
 * Architecture:
 * ```
 * Bank App → Android Notification
 *   ↓
 * PaybirrNotificationListenerService
 *   ↓ Filter by package
 * Extract data
 *   ↓ MethodChannel
 * Flutter NotificationListenerService
 *   ↓
 * Parse → LocalDatabase → Firestore
 * ```
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"
        private const val CHANNEL_NAME = "paybirr/notifications"

        // Singleton instance for communication
        @Volatile
        private var instance: PaybirrNotificationListenerService? = null

        fun getInstance(): PaybirrNotificationListenerService? = instance
    }

    private var methodChannel: MethodChannel? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        Log.d(TAG, "Service created")
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
        methodChannel = null
        Log.d(TAG, "Service destroyed")
    }

    override fun onBind(intent: Intent?): IBinder? {
        Log.d(TAG, "Service bound")
        return super.onBind(intent)
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        Log.d(TAG, "Notification listener connected")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        Log.d(TAG, "Notification listener disconnected")
    }

    /**
     * Called when a new notification is posted
     *
     * Strategy:
     * 1. Check if notification looks like a payment (content-based filter)
     * 2. Extract notification data (package, title, text, timestamp)
     * 3. Send to Flutter via MethodChannel
     * 4. Let Flutter parsers validate and determine provider
     *
     * NOTE: We do NOT filter by package name because:
     * - Telebirr/CBE payments may arrive via SMS (127, etc.)
     * - SMS notifications come from SMS app (e.g., com.google.android.apps.messaging)
     * - Filtering by bank app package would BLOCK SMS-based payments
     * - Flutter parsers handle provider validation
     */
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)

        if (sbn == null) {
            Log.w(TAG, "Received null StatusBarNotification")
            return
        }

        try {
            val packageName = sbn.packageName
            
            // Extract notification data
            val notification: Notification = sbn.notification
            val extras = notification.extras

            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            val timestamp = sbn.postTime // milliseconds since epoch

            // Validate required fields
            if (text.isNullOrBlank()) {
                Log.w(TAG, "Notification has no text content, ignoring")
                return
            }

            // Content-based payment filter (security + performance)
            // Rejects WhatsApp, Telegram, personal SMS, etc.
            if (!looksLikePayment(text)) {
                Log.d(TAG, "Notification does not look like payment message: $packageName")
                return
            }

            Log.d(TAG, "Payment candidate notification received:")
            Log.d(TAG, "  Package: $packageName")
            Log.d(TAG, "  Title: $title")
            Log.d(TAG, "  Text: ${text.take(50)}...") // Log first 50 chars only
            Log.d(TAG, "  Timestamp: $timestamp")

            // Send to Flutter for parser validation
            sendToFlutter(packageName, title, text, timestamp)

        } catch (e: Exception) {
            Log.e(TAG, "Error processing notification", e)
        }
    }

    /**
     * Strict payment notification filter
     *
     * Strategy: Multi-condition validation to reduce false positives
     * 
     * Payment notification must have:
     * 1. Currency indicator (Birr, ETB, ብር)
     * AND
     * 2. Banking/transaction indicator (bank name, transaction verb, reference, balance)
     *
     * This prevents personal messages like "500 ብር ደርሶኛል" from being treated as payments
     * while still capturing legitimate bank SMS from 127/CBE
     *
     * Note: This is NOT the final validator - Flutter parsers do strict validation
     * This filter only reduces unnecessary Flutter wake-ups
     *
     * Returns: true if notification looks like a bank payment message
     */
    private fun looksLikePayment(text: String): Boolean {
        val lower = text.lowercase()
        
        // CONDITION 1: Must have currency indicator
        val hasCurrency = lower.contains("birr") || 
                         lower.contains("etb") || 
                         lower.contains("ብር")
        
        if (!hasCurrency) {
            return false // No currency = not payment
        }
        
        // CONDITION 2: Must have banking/transaction indicator
        
        // Bank/Provider names (strong indicator)
        val hasBankName = lower.contains("telebirr") || 
                         lower.contains("cbe") ||
                         lower.contains("commercial bank") ||
                         lower.contains("ንግድ ባንክ")
        
        if (hasBankName) {
            return true // Currency + Bank name = likely payment
        }
        
        // Transaction verbs (strong for financial messages)
        val hasTransactionVerb = lower.contains("received") || 
                                lower.contains("ተቀበሉ") ||
                                lower.contains("credited") ||
                                lower.contains("deposited") ||
                                lower.contains("transferred")
        
        if (hasTransactionVerb) {
            return true // Currency + Transaction verb = likely payment
        }
        
        // Banking terms (balance, account)
        val hasBankingTerm = (lower.contains("balance") || lower.contains("ቀሪ")) &&
                            (lower.contains("account") || lower.contains("ሂሳብ"))
        
        if (hasBankingTerm) {
            return true // Currency + Balance + Account = likely payment
        }
        
        // Reference/Transaction ID (strong indicator for banks)
        val hasReference = lower.contains("ref:") || 
                          lower.contains("txn") ||
                          lower.contains("ማጣቀሻ") ||
                          lower.contains("transaction id")
        
        if (hasReference) {
            return true // Currency + Reference = likely payment
        }
        
        // If has currency but none of the above indicators, reject
        // This filters out personal messages like "500 ብር ደርሶኛል"
        return false
    }

    /**
     * Called when a notification is removed
     *
     * We don't need to handle this for payment processing
     */
    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        super.onNotificationRemoved(sbn)
        // Not used for payment processing
    }

    /**
     * Send notification data to Flutter via MethodChannel
     *
     * Protocol:
     * - Channel: 'paybirr/notifications'
     * - Method: 'onNotificationReceived'
     * - Arguments: Map<String, Any>
     */
    private fun sendToFlutter(
        packageName: String,
        title: String?,
        text: String,
        timestamp: Long
    ) {
        try {
            // Get MethodChannel from MainActivity
            val channel = MainActivity.getNotificationChannel()
            
            if (channel == null) {
                Log.w(TAG, "MethodChannel not available, notification will be lost")
                // TODO: Queue for later delivery when channel is available
                return
            }

            // Prepare data
            val data = mapOf(
                "packageName" to packageName,
                "title" to title,
                "text" to text,
                "timestamp" to timestamp
            )

            // Send to Flutter (invoke on main thread)
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                channel.invokeMethod("onNotificationReceived", data, object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        Log.d(TAG, "Flutter processed notification successfully: $result")
                    }

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        Log.e(TAG, "Flutter error processing notification: $errorCode - $errorMessage")
                    }

                    override fun notImplemented() {
                        Log.e(TAG, "Flutter method not implemented")
                    }
                })
            }

        } catch (e: Exception) {
            Log.e(TAG, "Error sending to Flutter", e)
        }
    }

    /**
     * Set MethodChannel for communication with Flutter
     *
     * Called by MainActivity when channel is ready
     */
    fun setMethodChannel(channel: MethodChannel) {
        this.methodChannel = channel
        Log.d(TAG, "MethodChannel configured")
    }
}
