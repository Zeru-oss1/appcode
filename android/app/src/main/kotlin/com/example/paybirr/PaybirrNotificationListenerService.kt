package com.example.paybirr

import android.app.Notification
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * Paybirr Notification Listener Service — FINAL REVISED ARCHITECTURE
 *
 * PROCESSING PIPELINE (entirely native, no Foreground Service):
 *
 *  1. onNotificationPosted()
 *       ↓ DYNAMIC SMS app filter + STATIC CROSS-VALIDATION
 *       ↓ Deep bundle text extraction (6 layers)
 *       ↓ Trusted sender validation ("127", "CBE", etc)
 *  2. NativePaymentParser.parse()
 *       ↓ Regex-based extraction (CBE currently disabled)
 *  3. NativePaymentDatabase.insertPaymentEvent()
 *       ↓ Persistent & In-memory deduplication
 *       ↓ WAL-mode SQLite write
 *  4. FirestoreSyncManager.attemptImmediateSync()
 *       → Immediate native Firestore write (Firebase Android SDK)
 *       → If network fails, schedules WorkManager for offline retry
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"

        @Volatile
        private var instance: PaybirrNotificationListenerService? = null

        fun getInstance(): PaybirrNotificationListenerService? = instance

        // Static allowlist for cross-validation
        private val TRUSTED_SMS_APPS = setOf(
            "com.samsung.android.messaging",
            "com.google.android.apps.messaging",
            "com.android.mms",
            "com.miui.sms",
            "com.huawei.sms",
            "com.oppo.mms",
            "com.vivo.mms",
            "com.oneplus.mms",
            "com.sonyericsson.conversations",
            "com.lge.message",
        )

        // Trusted SMS sender short-codes
        private val TRUSTED_SENDERS = setOf("127", "8326", "944")

        // Trusted sender names (lowercase) — for bank SMS via named sender
        private val TRUSTED_NAMES = setOf("cbe", "cbebirr", "awash", "awashbank", "dashen", "boa", "telebirr")

        private fun isTrustedSender(sender: String): Boolean {
            if (sender.isBlank()) return false
            val clean = sender.trim().lowercase()
            return TRUSTED_SENDERS.any { clean.contains(it) } ||
                TRUSTED_NAMES.any { clean.contains(it) }
        }
    }

    private var nativeDb: NativePaymentDatabase? = null

    // Single-thread executor for DB + parse work (prevents concurrent writes)
    private val executor = ThreadPoolExecutor(
        1, 1, 60L, TimeUnit.SECONDS,
        LinkedBlockingQueue(64),
    )

    override fun onCreate() {
        super.onCreate()
        instance = this
        nativeDb = NativePaymentDatabase(applicationContext)
        Log.d(TAG, "✅ Service created — NativePaymentDatabase ready")
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
        nativeDb?.close()
        nativeDb = null
        executor.shutdown()
        Log.d(TAG, "🛑 Service destroyed")
    }

    override fun onBind(intent: Intent?): IBinder? = super.onBind(intent)

    // ─── Core notification handler ────────────────────────────────────────────

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        executor.execute { processNotification(sbn) }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        super.onNotificationRemoved(sbn)
    }

    private fun processNotification(sbn: StatusBarNotification) {
        try {
            val packageName = sbn.packageName ?: return
            
            // Absolute rejection of System UI
            if (packageName == "com.android.systemui") {
                return
            }

            // ── Step 1: DYNAMIC SMS PACKAGE WITH CROSS-VALIDATION ────────────
            if (!isTrustedSource(packageName)) {
                Log.d(TAG, "⚠️ Rejected untrusted SMS source: $packageName")
                return
            }

            val notification = sbn.notification ?: return
            val extras = notification.extras ?: return

            // ── Step 2: Extract text (6-layer exhaustive extraction) ─────────
            val text = extractText(extras, packageName)
            if (text == null) {
                return // Logging is handled inside extractText
            }

            val senderId = extractSenderId(extras)
            if (!isTrustedSender(senderId)) {
                Log.d(TAG, "⚠️ Rejected untrusted sender: $senderId from pkg=$packageName")
                return
            }

            val timestamp = sbn.postTime

            // ── Step 3: Route notification ────────────────────────────────────
            val providerHint = when {
                senderId.contains("127") -> "telebirr_127"
                senderId.lowercase().contains("cbe") -> "cbe_sms"
                else -> "sms_unknown"
            }

            Log.d(TAG, "📩 Matched: hint=$providerHint pkg=$packageName")

            // ── Step 4: Native parse ───────────────────────────────────────────
            val parseResult = NativePaymentParser.parse(providerHint, text)

            when (parseResult.status) {
                NativePaymentParser.ParseStatus.PARSED -> {
                    // ── Step 5: Persistent deduplication ──────────────────────
                    val txnId = parseResult.transactionId
                    if (txnId != null) {
                        val db = nativeDb ?: return
                        if (db.isDuplicate(txnId)) {
                            Log.d(TAG, "🔁 Duplicate transaction dropped: $txnId")
                            return
                        }
                    }

                    // ── Step 6: Write to SQLite ────────────────────────────────
                    val insertedId = nativeDb?.insertPaymentEvent(parseResult, timestamp)
                    
                    if (insertedId != null) {
                        if (txnId != null) {
                            nativeDb?.markProcessed(txnId)
                        }
                        
                        // ── Step 7: Immediate Firestore Sync ─────────────────
                        FirestoreSyncManager.attemptImmediateSync(applicationContext, insertedId)
                    }
                }

                NativePaymentParser.ParseStatus.OUTGOING_REJECTED -> {
                    Log.d(TAG, "⚠️ Outgoing transfer — not recorded")
                }

                NativePaymentParser.ParseStatus.PROVIDER_UNSUPPORTED -> {
                    Log.d(TAG, "⚠️ Provider unsupported (CBE disabled): hint=$providerHint")
                }

                NativePaymentParser.ParseStatus.AMOUNT_MISSING,
                NativePaymentParser.ParseStatus.SENDER_MISSING,
                NativePaymentParser.ParseStatus.PARSE_FAILED -> {
                    Log.w(TAG, "❌ Parse failed: ${parseResult.status} hint=$providerHint. Saving as dead-letter.")
                    // DB logic automatically marks these as 'dead_letter' based on status
                    nativeDb?.insertPaymentEvent(parseResult, timestamp)
                }
            }

        } catch (e: Exception) {
            Log.e(TAG, "❌ Unexpected error in processNotification", e)
        }
    }

    private fun isTrustedSource(packageName: String): Boolean {
        // 1. Check default SMS package dynamically
        val defaultSmsPackage = try {
            Telephony.Sms.getDefaultSmsPackage(applicationContext)
        } catch (e: Exception) {
            null
        }

        if (defaultSmsPackage != null && packageName == defaultSmsPackage && TRUSTED_SMS_APPS.contains(packageName)) {
            return true
        }

        // 2. Fallback check against static allowlist
        return TRUSTED_SMS_APPS.contains(packageName)
    }

    // ─── Text extraction (6 layers) ───────────────────────────────────────────

    private fun extractText(extras: android.os.Bundle, packageName: String): String? {
        var text: String? = null

        // Layer 1
        text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.takeIf { it.isNotBlank() }

        // Layer 2
        if (text == null) {
            val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
            if (lines != null && lines.isNotEmpty()) {
                text = lines.mapNotNull { it?.toString()?.takeIf { s -> s.isNotBlank() } }.joinToString("\n")
            }
        }

        // Layer 3
        if (text == null || text.isBlank()) {
            text = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.takeIf { it.isNotBlank() }
        }

        // Layer 4
        if (text == null) {
            text = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString()?.takeIf { it.isNotBlank() }
        }

        // Layer 5
        if (text == null) {
            text = extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString()?.takeIf { it.isNotBlank() }
        }

        // Layer 6: MessagingStyle (Android 7+ WearableExtender / Sub-notifications)
        if (text == null) {
            val messages = try {
                extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            } catch (_: Exception) { null }

            if (!messages.isNullOrEmpty()) {
                val allMessages = messages.mapNotNull { 
                    (it as? android.os.Bundle)?.getCharSequence("text")?.toString()?.takeIf { s -> s.isNotBlank() }
                }.joinToString("\n")
                if (allMessages.isNotBlank()) text = allMessages
            }
        }

        if (text == null || text.isBlank()) {
            val keys = extras.keySet()?.joinToString(", ") ?: "none"
            Log.e(TAG, "❌ Empty payload from trusted SMS source. Bundle keys: [$keys]")
            return null
        }

        return text
    }

    // ─── Sender extraction ────────────────────────────────────────────────────

    private fun extractSenderId(extras: android.os.Bundle): String {
        // Primary: EXTRA_TITLE
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        if (!title.isNullOrBlank()) {
            return sanitize(title)
        }

        // Fallback: EXTRA_PEOPLE — raw URI like "tel:127"
        val people = extras.getStringArray(Notification.EXTRA_PEOPLE)
        if (!people.isNullOrEmpty()) {
            val uri = people[0] ?: ""
            return sanitize(uri.removePrefix("tel:"))
        }

        return ""
    }

    private fun sanitize(raw: String): String =
        raw.trim().replace(Regex("[\\u200B-\\u200D\\uFEFF]"), "").trim()
}
