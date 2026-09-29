package com.example.paybirr

import android.app.Notification
import android.content.Intent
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
 * CONSTRAINT: NO SharedPreferences business_id fallback.
 * If FirebaseAuth.currentUser is null, SMS is DROPPED.
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"

        private val TRUSTED_SENDERS = setOf("127", "8432", "telebirr", "cbe", "awash", "abyssinia", "boa", "dashen")
        private val TRUSTED_NAMES = setOf("telebirr", "commercial bank of ethiopia", "awash bank", "dashen bank")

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

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "🟢 NotificationListenerService onCreate()")
        
        // FIX #1: Initialize Firebase in Service context
        try {
            FirebaseApp.initializeApp(applicationContext)
            firebaseAuth = FirebaseAuth.getInstance()
            Log.d(TAG, "✅ Firebase initialized in Service")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Firebase initialization failed", e)
        }
        
        NotificationProcessor.start(applicationContext)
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
        Log.d(TAG, "🟢 NotificationListenerService Connected to system")
        NotificationProcessor.start(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return

        val packageName = sbn.packageName ?: return
        val timestamp = sbn.postTime
        val notification = sbn.notification
        val extras = notification.extras

        // ── 1. Dynamic SMS Package Validation ──
        val defaultSmsPackage = try {
            Telephony.Sms.getDefaultSmsPackage(applicationContext)
        } catch (e: Exception) {
            null
        }

        val isDefaultSmsApp = defaultSmsPackage == packageName
        val isTrustedSmsApp = TRUSTED_SMS_PACKAGES.contains(packageName)
        
        if (packageName.contains("sms") || packageName.contains("messaging") || packageName.contains("mms")) {
            if (!isDefaultSmsApp && !isTrustedSmsApp) {
                Log.w(TAG, "🚫 Untrusted SMS package rejected: $packageName")
                return
            }
        }

        // ── 2. Determine Sender Identity ──
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val bigTitle = extras.getCharSequence(Notification.EXTRA_TITLE_BIG)?.toString() ?: ""
        val sender = if (title.isNotBlank()) title else bigTitle
        
        if (!isTrustedSender(sender)) return

        // ── 3. Deep Extraction ──
        val extractedText = extractDeepText(notification)
        if (extractedText.isBlank()) return

        Log.d(TAG, "✅ Notification extracted from $sender ($packageName)")

        // ── 4. CRYPTOGRAPHIC AUTH CHECK (Rule 2: Fail-Closed) ──
        try {
            // FIX #2: Use FirebaseAuth.currentUser (NOT SharedPreferences)
            val currentUser = firebaseAuth?.currentUser
            
            if (currentUser == null) {
                Log.w(TAG, "🚫 Unauthorized context (FirebaseAuth.currentUser is null). Dropping SMS per Rule 2.")
                return
            }
            
            val authUid = currentUser.uid
            Log.d(TAG, "✅ Authenticated user: $authUid")
            
            // FIX #3: Get business_id from EncryptedPrefs (still needed for business context)
            val businessId = EncryptedPrefsManager.getPersistentBusinessId(applicationContext)
            
            if (businessId.isNullOrBlank()) {
                Log.w(TAG, "🚫 No business_id (user not setup). Dropping SMS per Rule 2.")
                return
            }

            // SMS sender 127 is Telebirr. Samsung wraps sender titles in invisible
            // Unicode format marks, so normalize before choosing the parser.
            val providerHint = when (normalizeSender(sender)) {
                "127" -> "telebirr"
                else -> normalizeSender(sender)
            }
            val parseResult = NativePaymentParser.parse(providerHint, extractedText)
            
            if (parseResult.status == NativePaymentParser.ParseStatus.OUTGOING_REJECTED ||
                parseResult.status == NativePaymentParser.ParseStatus.PROVIDER_UNSUPPORTED) {
                return
            }

            val db = NativePaymentDatabase(applicationContext)

            // Strict Deduplication
            val txnId = parseResult.transactionId
            if (txnId != null) {
                val isDuplicate = db.checkAndMarkDuplicate(txnId, businessId)
                if (isDuplicate) {
                    Log.d(TAG, "🔁 Duplicate transaction dropped: $txnId")
                    db.close()
                    return
                }
            }

            // FIX #3: Insert with DUAL-KEY (business_id + auth_uid)
            val insertedId = db.insertPaymentEventWithAuth(
                parseResult, 
                businessId, 
                authUid,  // ← NEW: Store auth_uid for cross-account protection
                timestamp
            )
            db.close()

            // ── 5. DECOUPLED SYNC HANDOFF ──
            if (insertedId != null) {
                val syncEvent = NotificationProcessor.SyncEvent(insertedId, businessId)
                NotificationProcessor.channel.trySend(syncEvent)
            }
        } catch (e: Exception) {
            Log.e(TAG, "❌ Error during secure persistence", e)
        }
    }

    private fun normalizeSender(sender: String): String {
        return sender
            .filterNot { Character.getType(it) == Character.FORMAT.toInt() }
            .trim()
            .lowercase()
    }

    private fun isTrustedSender(sender: String): Boolean {
        if (sender.isBlank()) return false
        val clean = normalizeSender(sender)
        return TRUSTED_SENDERS.any { clean.contains(it) } ||
               TRUSTED_NAMES.any { clean.contains(it) }
    }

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
