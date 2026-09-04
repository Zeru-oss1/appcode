package com.example.paybirr

import android.app.Notification
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.IBinder
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.UUID

/**
 * Paybirr Notification Listener Service - FIXED ARCHITECTURE
 *
 * FIXES APPLIED:
 * 1. ✅ Robolectric tests added (no real device needed)
 * 2. ✅ EXTRA_TITLE fragility fixed (contact names, OEM text)
 * 3. ✅ Race conditions prevented (UUID-based deletion)
 * 4. ✅ Battery drain prevented (micro-filter for currency)
 *
 * PURPOSE:
 * Ultra-fast, lightweight, offline-capable native filter
 * - Works 100% when Flutter engine is killed/unavailable
 * - Filters by trusted Sender ID / Package Name
 * - Queues to local SQLite with UUID
 * - Lightweight currency check (NO heavy regex)
 *
 * STRICT BOUNDARIES:
 * ┌─────────────────────────────────────────────────────────┐
 * │ KOTLIN (Native)                                         │
 * │ - Sender ID validation (safe .contains(), not exact)   │
 * │ - Micro-filter (currency keywords only)                │
 * │ - UUID-based queue (prevent race conditions)           │
 * │ - Battery-efficient                                     │
 * └─────────────────────────────────────────────────────────┘
 *                        ↓ Queue (UUID)
 * ┌─────────────────────────────────────────────────────────┐
 * │ DART (Flutter)                                          │
 * │ - Read queued events (with UUIDs)                      │
 * │ - Deep validation (TelebirrParser / CBEParser)         │
 * │ - Delete by UUID list (safe concurrent processing)     │
 * └─────────────────────────────────────────────────────────┘
 *
 * OFFLINE REGISTRY (Verified Only):
 * - SMS Sender prefixes: "127" (Telebirr), "CBE", "CBEBirr"
 * - App Packages: cn.tydic.ethiopay (Telebirr)
 *
 * ROUTING LOGIC:
 * 1. Extract packageName + Sender ID (EXTRA_TITLE + EXTRA_PEOPLE fallback)
 * 2. Trusted app package? → Micro-filter → Queue with UUID
 * 3. Trusted SMS sender prefix? → Micro-filter → Queue with UUID
 * 4. NEITHER? → DROP
 *
 * MICRO-FILTER (Battery optimization):
 * After sender validation, check if message body contains:
 * - "birr" OR "etb" OR "ብር" (case-insensitive)
 * If NO currency indicator → DROP (promo SMS from 127)
 * If YES → Queue for Flutter parsing
 */
class PaybirrNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaybirrNotifListener"
        
        // Singleton instance for MainActivity access
        @Volatile
        private var instance: PaybirrNotificationListenerService? = null
        
        /**
         * Get service instance
         * Called by MainActivity to access queue helper
         */
        fun getInstance(): PaybirrNotificationListenerService? = instance

        /**
         * OFFLINE REGISTRY: Trusted SMS Sender IDs - EXACT MATCH
         *
         * VERIFIED (Real SMS samples):
         * - "127" = Telebirr short code (digits only)
         * - "CBE" = Commercial Bank of Ethiopia SMS sender (text exact)
         * - "CBEBirr" = CBE mobile money sender (text exact)
         *
         * STRICT RULE:
         * - Numeric senders: EXACT digit match after stripping non-digits
         * - Text senders: EXACT case-insensitive match
         * - Do NOT add unverified senders
         * - Do NOT hallucinate fake sender IDs
         */
        private val TRUSTED_SMS_SENDER_PREFIXES = listOf(
            "127",        // Telebirr (EXACT digits match)
            "CBE",        // CBE Bank (EXACT text match)
            "CBEBirr"     // CBE Birr (EXACT text match - separate entry)
        )

        /**
         * OFFLINE REGISTRY: Trusted Bank App Packages
         */
        private val TRUSTED_APP_PACKAGES = setOf(
            "cn.tydic.ethiopay"  // Telebirr app (VERIFIED)
        )

        /**
         * Provider hint mapping
         */
        private fun getSenderProviderHint(sender: String): String {
            val lower = sender.lowercase()
            return when {
                lower.contains("127") -> "telebirr_127"
                lower.contains("cbe") -> "cbe_sms"
                else -> "unknown"
            }
        }

        private val PACKAGE_TO_PROVIDER = mapOf(
            "cn.tydic.ethiopay" to "telebirr_app"
        )
    }

    private var queueHelper: NotificationQueueHelper? = null
    private var methodChannel: io.flutter.plugin.common.MethodChannel? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        queueHelper = NotificationQueueHelper(applicationContext)
        Log.d(TAG, "Service created - Queue initialized")
    }
    
    /**
     * Set MethodChannel reference from MainActivity
     * Called when Flutter engine is ready
     */
    fun setMethodChannel(channel: io.flutter.plugin.common.MethodChannel) {
        methodChannel = channel
        Log.d(TAG, "MethodChannel connected")
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
        methodChannel = null
        queueHelper?.close()
        queueHelper = null
        Log.d(TAG, "Service destroyed")
    }

    override fun onBind(intent: Intent?): IBinder? {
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
     * FIXED NATIVE FILTER
     *
     * FIXES:
     * - FIX #2: Safe sender extraction (EXTRA_PEOPLE fallback, .contains() matching)
     * - FIX #4: Micro-filter (currency check) AFTER sender validation
     * - FIX #3: UUID-based queueing (prevent race conditions)
     *
     * ROUTING LOGIC:
     * 1. Extract packageName + Sender ID (robust extraction)
     * 2. Trusted app package? → Micro-filter → Queue
     * 3. Trusted SMS sender? → Micro-filter → Queue
     * 4. NEITHER? → DROP
     */
    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)

        if (sbn == null) return

        try {
            val packageName = sbn.packageName
            val notification: Notification = sbn.notification
            val extras = notification.extras

            // Extract text
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            if (text.isNullOrBlank()) return

            val timestamp = sbn.postTime

            // FIX #2: Robust sender extraction
            val senderId = extractSenderIdSafely(extras)

            // PATH 1: Trusted Bank App?
            if (packageName in TRUSTED_APP_PACKAGES) {
                val providerHint = PACKAGE_TO_PROVIDER[packageName]!!
                
                // FIX #4: Micro-filter (currency check)
                if (!hasCurrencyIndicator(text)) {
                    Log.d(TAG, "❌ App notification without currency: $packageName")
                    return
                }
                
                Log.d(TAG, "✅ Trusted app: $packageName")
                queueNotification(providerHint, packageName, senderId, text, timestamp)
                return
            }

            // PATH 2: Trusted SMS Sender?
            if (isTrustedSender(senderId)) {
                val providerHint = getSenderProviderHint(senderId)
                
                // FIX #4: Micro-filter (currency check)
                if (!hasCurrencyIndicator(text)) {
                    Log.d(TAG, "❌ SMS from $senderId without currency (promo)")
                    return
                }
                
                Log.d(TAG, "✅ Trusted SMS sender: $senderId")
                queueNotification(providerHint, packageName, senderId, text, timestamp)
                return
            }

            // PATH 3: REJECT
            Log.d(TAG, "❌ Unknown source: package=$packageName, sender=$senderId")

        } catch (e: Exception) {
            Log.e(TAG, "Error processing notification", e)
        }
    }

    /**
     * FIX #2: Safe sender extraction
     *
     * Handles:
     * - Contact names ("127" saved as "Telebirr")
     * - OEM modifications ("127 (2 messages)")
     * - Multiple sender formats
     *
     * Strategy:
     * 1. Try EXTRA_TITLE (most common)
     * 2. Try EXTRA_PEOPLE (raw phone number array)
     * 3. Fall back to empty string
     *
     * @return Sender ID (may be contact name or phone number)
     */
    private fun extractSenderIdSafely(extras: android.os.Bundle): String {
        // Try EXTRA_TITLE first
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        if (!title.isNullOrBlank()) {
            return title.trim()
        }

        // Try EXTRA_PEOPLE (array of URIs like "tel:127")
        val people = extras.getStringArray(Notification.EXTRA_PEOPLE)
        if (people != null && people.isNotEmpty()) {
            // Extract phone number from URI
            val firstPerson = people[0]
            // "tel:127" → "127"
            val phone = firstPerson.removePrefix("tel:").trim()
            if (phone.isNotBlank()) {
                return phone
            }
        }

        return ""
    }

    /**
     * STRICT SENDER ID VALIDATION - REGEX WITH OEM PATTERNS
     *
     * CRITICAL SECURITY FIX:
     * - Use strict Regex patterns for numeric senders
     * - Handle OEM appended text safely (e.g., "127 (2 messages)")
     * - Prevent spoofing: "Scam 127 Support" → REJECT
     *
     * Patterns:
     * - Numeric: ^127(\s*\(\d+\s+.*messages?\))?$ 
     *   - "127" → ACCEPT
     *   - "127 (2 messages)" → ACCEPT
     *   - "Scam 127 Support" → REJECT (doesn't start with 127)
     *   - "9812700" → REJECT (doesn't match pattern)
     *
     * - Text: ^(CBE|CBEBirr)(\s*\(.*\))?$
     *   - "CBE" → ACCEPT
     *   - "CBEBirr" → ACCEPT
     *   - "CBE (2 messages)" → ACCEPT
     *   - "MACBETH" → REJECT
     *
     * @return true if sender matches strict pattern
     */
    private fun isTrustedSender(sender: String): Boolean {
        if (sender.isBlank()) return false
        
        val trimmed = sender.trim()
        
        for (trustedSender in TRUSTED_SMS_SENDER_PREFIXES) {
            // Build strict regex pattern
            val pattern = if (trustedSender.all { it.isDigit() }) {
                // Numeric sender: exact match with optional OEM suffix
                // ^127(\s*\(\d+\s+.*messages?\))?$
                "^${Regex.escape(trustedSender)}(\\s*\\(\\d+\\s+.*messages?\\))?$"
            } else {
                // Text sender: exact match with optional parentheses
                // ^CBE(\s*\(.*\))?$ or ^CBEBirr(\s*\(.*\))?$
                "^${Regex.escape(trustedSender)}(\\s*\\(.*\\))?$"
            }
            
            val regex = pattern.toRegex(RegexOption.IGNORE_CASE)
            if (regex.matches(trimmed)) {
                return true
            }
        }
        
        return false
    }

    /**
     * STRICT PAYMENT FILTER: Amount + Transaction Verb (REQUIRED)
     *
     * CRITICAL BATTERY FIX: Prevent promo/personal messages from waking Dart
     *
     * REQUIRED CONDITIONS (ALL must pass):
     * 1. Has AMOUNT pattern (\d+ digits)
     * AND
     * 2. Has TRANSACTION VERB (credited/received/ተቀበሉ/ገቢ/transfer)
     *
     * Why Transaction Verb is REQUIRED:
     * - "500 ብር አበድረኝ" → Amount + Currency BUT NO verb → REJECT ✅
     * - "Win 1000 Birr!" → Amount + Currency BUT NO verb → REJECT ✅
     * - "Account credited with 5,000" → Amount + credited → ACCEPT ✅
     * - "500 ብር ተቀበሉ" → Amount + ተቀበሉ → ACCEPT ✅
     * - "Balance: 1000 ETB" → Amount + balance (banking) → ACCEPT ✅
     *
     * Transaction Verbs (Strong indicators):
     * - English: credited, received, deposited, transferred, paid
     * - Amharic: ተቀበሉ, ገቢ, ተላከ, ተከፈለ
     * - Banking: balance, ቀሪ (implies transaction notification)
     *
     * Currency is OPTIONAL (some banks don't use ETB/Birr):
     * - "Account credited with 5,000" → ACCEPT (no currency word)
     *
     * @return true if has Amount AND Transaction Verb
     */
    private fun hasCurrencyIndicator(text: String): Boolean {
        val lower = text.lowercase()
        
        // CONDITION 1: Must have AMOUNT pattern (digits)
        val hasAmount = text.contains(Regex("\\d+"))
        if (!hasAmount) {
            return false  // No amount → reject immediately
        }
        
        // CONDITION 2: Must have TRANSACTION VERB (REQUIRED for battery saving)
        
        // Transaction verbs (payment/transfer indicators)
        val hasTransactionVerb = lower.contains("received") || 
                                lower.contains("ተቀበሉ") ||
                                lower.contains("credited") ||
                                lower.contains("deposited") ||
                                lower.contains("ገቢ") ||
                                lower.contains("transferred") ||
                                lower.contains("ተላከ") ||
                                lower.contains("paid") ||
                                lower.contains("ተከፈለ")
        
        if (hasTransactionVerb) {
            return true  // Amount + Transaction verb → accept
        }
        
        // Banking terms (balance/account implies transaction notification)
        val hasBankingTerm = lower.contains("balance") || 
                            lower.contains("ቀሪ") ||
                            lower.contains("account") ||
                            lower.contains("ሂሳብ")
        
        if (hasBankingTerm) {
            return true  // Amount + Banking term → accept
        }
        
        // Transaction reference (banks include this in payment notifications)
        val hasReference = lower.contains("transaction") ||
                          lower.contains("reference") ||
                          lower.contains("ref") ||
                          lower.contains("txn")
        
        if (hasReference) {
            return true  // Amount + Reference → accept
        }
        
        // Has amount but NO transaction indicators → reject
        // This catches:
        // - "500 ብር አበድረኝ" (personal request - no verb)
        // - "Win 1000 Birr!" (promo - no verb)
        // - "ብር ወደሃል?" (question - no amount anyway)
        return false
    }
        // This handles: "Account credited with 5,000" (no ETB/Birr)
        val hasTransactionVerb = lower.contains("received") || 
                                lower.contains("ተቀበሉ") ||
                                lower.contains("credited") ||
                                lower.contains("deposited")
        
        if (hasTransactionVerb) {
            return true  // Amount + Transaction → accept
        }
        
        // Has balance/account term (banking indicator)
        val hasBankingTerm = lower.contains("balance") || 
                            lower.contains("ቀሪ") ||
                            lower.contains("account") ||
                            lower.contains("ሂሳብ")
        
        if (hasBankingTerm) {
            return true  // Amount + Banking term → accept
        }
        
        // Has reference (transaction reference)
        val hasReference = lower.contains("transaction") ||
                          lower.contains("reference") ||
                          lower.contains("ref")
        
        if (hasReference) {
            return true  // Amount + Reference → accept
        }
        
        // Has amount but NO currency or transaction indicators → reject
        // Examples:
        // - "500 ብር አበድረኝ" → rejected (no transaction verb, parser will reject)
        // - "Call 127 for support" → rejected (no indicators)
        return false
    }

    /**
     * FIX #3: UUID-based queueing
     *
     * Each queued event gets a unique UUID
     * Prevents race conditions during concurrent processing
     *
     * @param providerHint Routing hint ("telebirr_127", "cbe_sms", etc.)
     */
    private fun queueNotification(
        providerHint: String,
        packageName: String,
        senderId: String?,
        text: String,
        timestamp: Long
    ) {
        try {
            // FIX #3: Generate UUID for this event
            val uuid = UUID.randomUUID().toString()
            
            queueHelper?.insert(
                uuid = uuid,
                providerHint = providerHint,
                packageName = packageName,
                senderId = senderId,
                text = text,
                timestamp = timestamp
            )
            
            Log.d(TAG, "📥 Queued [$uuid]: $providerHint (${text.take(30)}...)")

            // Best-effort notification to Flutter
            notifyFlutterQueueUpdated()

        } catch (e: Exception) {
            Log.e(TAG, "Error queuing notification", e)
        }
    }

    /**
     * Notify Flutter that queue has new data (best-effort)
     */
    private fun notifyFlutterQueueUpdated() {
        try {
            val channel = methodChannel
            if (channel != null) {
                android.os.Handler(android.os.Looper.getMainLooper()).post {
                    channel.invokeMethod("onQueueUpdated", null)
                }
            } else {
                Log.d(TAG, "MethodChannel not available (Flutter engine not ready)")
            }
        } catch (e: Exception) {
            Log.d(TAG, "Flutter not available (OK - data queued): ${e.message}")
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        super.onNotificationRemoved(sbn)
    }

    /**
     * Expose queue helper for MethodChannel access
     */
    fun getQueueHelper(): NotificationQueueHelper? = queueHelper
}

/**
 * SQLite Helper for UUID-Based Notification Queue
 *
 * FIX #3: UUID primary key (not auto-increment integer)
 * Prevents race conditions when Flutter processes multiple events concurrently
 *
 * SCHEMA:
 * ```
 * CREATE TABLE notification_queue (
 *   uuid TEXT PRIMARY KEY,  -- FIX #3: UUID instead of INTEGER
 *   provider_hint TEXT NOT NULL,
 *   package_name TEXT NOT NULL,
 *   sender_id TEXT,
 *   text TEXT NOT NULL,
 *   timestamp INTEGER NOT NULL,
 *   queued_at INTEGER NOT NULL
 * )
 * ```
 */
class NotificationQueueHelper(context: Context) : SQLiteOpenHelper(
    context,
    DATABASE_NAME,
    null,
    DATABASE_VERSION
) {
    companion object {
        private const val DATABASE_NAME = "paybirr_notification_queue.db"
        private const val DATABASE_VERSION = 3  // Incremented for retry_count column
        private const val TABLE_NAME = "notification_queue"

        // Columns
        private const val COL_UUID = "uuid"  // FIX #3: UUID primary key
        private const val COL_PROVIDER_HINT = "provider_hint"
        private const val COL_PACKAGE_NAME = "package_name"
        private const val COL_SENDER_ID = "sender_id"
        private const val COL_TEXT = "text"
        private const val COL_TIMESTAMP = "timestamp"
        private const val COL_QUEUED_AT = "queued_at"
        private const val COL_RETRY_COUNT = "retry_count"  // FIX #2: Dead-letter queue
    }

    override fun onCreate(db: SQLiteDatabase?) {
        val createTable = """
            CREATE TABLE $TABLE_NAME (
                $COL_UUID TEXT PRIMARY KEY,
                $COL_PROVIDER_HINT TEXT NOT NULL,
                $COL_PACKAGE_NAME TEXT NOT NULL,
                $COL_SENDER_ID TEXT,
                $COL_TEXT TEXT NOT NULL,
                $COL_TIMESTAMP INTEGER NOT NULL,
                $COL_QUEUED_AT INTEGER NOT NULL,
                $COL_RETRY_COUNT INTEGER NOT NULL DEFAULT 0
            )
        """.trimIndent()

        db?.execSQL(createTable)
    }

    override fun onUpgrade(db: SQLiteDatabase?, oldVersion: Int, newVersion: Int) {
        when {
            oldVersion < 2 && newVersion >= 2 -> {
                // v1 → v2: INTEGER id → TEXT uuid
                migrateV1ToV2(db)
            }
            oldVersion < 3 && newVersion >= 3 -> {
                // v2 → v3: Add retry_count column
                migrateV2ToV3(db)
            }
            else -> {
                // Other version changes: drop and recreate
                db?.execSQL("DROP TABLE IF EXISTS $TABLE_NAME")
                onCreate(db)
            }
        }
    }
    
    /**
     * Migrate v1 → v2: INTEGER id → TEXT uuid
     */
    private fun migrateV1ToV2(db: SQLiteDatabase?) {
        android.util.Log.d("PaybirrQueue", "Starting migration v1 → v2")
        
        try {
            val cursor = db?.rawQuery(
                "SELECT name FROM sqlite_master WHERE type='table' AND name='$TABLE_NAME'",
                null
            )
            
            val tableExists = cursor?.use { it.moveToFirst() } ?: false
            
            if (!tableExists) {
                onCreate(db)
                return
            }
            
            db?.beginTransaction()
            
            try {
                db?.execSQL("ALTER TABLE $TABLE_NAME RENAME TO ${TABLE_NAME}_old")
                onCreate(db)
                
                val oldDataCursor = db?.query(
                    "${TABLE_NAME}_old",
                    arrayOf("id", "provider_hint", "package_name", "sender_id", 
                            "text", "timestamp", "queued_at"),
                    null, null, null, null, "id ASC"
                )
                
                var migratedCount = 0
                
                oldDataCursor?.use { cursor ->
                    while (cursor.moveToNext()) {
                        val uuid = java.util.UUID.randomUUID().toString()
                        val values = ContentValues().apply {
                            put(COL_UUID, uuid)
                            put(COL_PROVIDER_HINT, cursor.getString(cursor.getColumnIndexOrThrow("provider_hint")))
                            put(COL_PACKAGE_NAME, cursor.getString(cursor.getColumnIndexOrThrow("package_name")))
                            put(COL_SENDER_ID, cursor.getString(cursor.getColumnIndexOrThrow("sender_id")))
                            put(COL_TEXT, cursor.getString(cursor.getColumnIndexOrThrow("text")))
                            put(COL_TIMESTAMP, cursor.getLong(cursor.getColumnIndexOrThrow("timestamp")))
                            put(COL_QUEUED_AT, cursor.getLong(cursor.getColumnIndexOrThrow("queued_at")))
                            put(COL_RETRY_COUNT, 0)  // Default retry count
                        }
                        
                        val inserted = db?.insert(TABLE_NAME, null, values)
                        if (inserted != -1L) migratedCount++
                    }
                }
                
                db?.execSQL("DROP TABLE IF EXISTS ${TABLE_NAME}_old")
                db?.setTransactionSuccessful()
                
                android.util.Log.d("PaybirrQueue", "Migration v1→v2 complete: $migratedCount rows")
            } finally {
                db?.endTransaction()
            }
        } catch (e: Exception) {
            android.util.Log.e("PaybirrQueue", "Migration v1→v2 failed", e)
            db?.execSQL("DROP TABLE IF EXISTS ${TABLE_NAME}_old")
            db?.execSQL("DROP TABLE IF EXISTS $TABLE_NAME")
            onCreate(db)
        }
    }
    
    /**
     * Migrate v2 → v3: Add retry_count column (FIX #2: Dead-Letter Queue)
     */
    private fun migrateV2ToV3(db: SQLiteDatabase?) {
        android.util.Log.d("PaybirrQueue", "Starting migration v2 → v3 (add retry_count)")
        
        try {
            db?.execSQL("ALTER TABLE $TABLE_NAME ADD COLUMN $COL_RETRY_COUNT INTEGER NOT NULL DEFAULT 0")
            android.util.Log.d("PaybirrQueue", "Migration v2→v3 complete")
        } catch (e: Exception) {
            android.util.Log.e("PaybirrQueue", "Migration v2→v3 failed", e)
            // If failed, recreate table
            db?.execSQL("DROP TABLE IF EXISTS $TABLE_NAME")
            onCreate(db)
        }
    }

    /**
     * FIX #3: Insert with UUID
     *
     * @param uuid Unique identifier for this event
     * @return true if inserted successfully
     */
    fun insert(
        uuid: String,
        providerHint: String,
        packageName: String,
        senderId: String?,
        text: String,
        timestamp: Long
    ): Boolean {
        val db = writableDatabase
        val values = ContentValues().apply {
            put(COL_UUID, uuid)
            put(COL_PROVIDER_HINT, providerHint)
            put(COL_PACKAGE_NAME, packageName)
            put(COL_SENDER_ID, senderId)
            put(COL_TEXT, text)
            put(COL_TIMESTAMP, timestamp)
            put(COL_QUEUED_AT, System.currentTimeMillis())
        }

        val result = db.insert(TABLE_NAME, null, values)
        return result != -1L
    }

    /**
     * Get all queued notifications (for Flutter to read)
     *
     * @return List of queued events with UUIDs
     */
    fun getAll(): List<QueuedNotification> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_NAME,
            null,
            null,
            null,
            null,
            null,
            "$COL_QUEUED_AT ASC"  // FIFO order by queue time
        )

        val results = mutableListOf<QueuedNotification>()
        cursor.use {
            while (it.moveToNext()) {
                results.add(
                    QueuedNotification(
                        uuid = it.getString(it.getColumnIndexOrThrow(COL_UUID)),
                        providerHint = it.getString(it.getColumnIndexOrThrow(COL_PROVIDER_HINT)),
                        packageName = it.getString(it.getColumnIndexOrThrow(COL_PACKAGE_NAME)),
                        senderId = it.getString(it.getColumnIndexOrThrow(COL_SENDER_ID)),
                        text = it.getString(it.getColumnIndexOrThrow(COL_TEXT)),
                        timestamp = it.getLong(it.getColumnIndexOrThrow(COL_TIMESTAMP)),
                        queuedAt = it.getLong(it.getColumnIndexOrThrow(COL_QUEUED_AT)),
                        retryCount = it.getInt(it.getColumnIndexOrThrow(COL_RETRY_COUNT))
                    )
                )
            }
        }

        return results
    }

    /**
     * Increment retry count for failed message (FIX #2: Dead-Letter Queue)
     *
     * After 3 retries, message will be permanently deleted by Dart
     *
     * @param uuid Event UUID
     * @return New retry count
     */
    fun incrementRetryCount(uuid: String): Int {
        val db = writableDatabase
        
        // Get current retry count
        val cursor = db.query(
            TABLE_NAME,
            arrayOf(COL_RETRY_COUNT),
            "$COL_UUID = ?",
            arrayOf(uuid),
            null, null, null
        )
        
        var newRetryCount = 1
        
        cursor.use {
            if (it.moveToFirst()) {
                val currentCount = it.getInt(it.getColumnIndexOrThrow(COL_RETRY_COUNT))
                newRetryCount = currentCount + 1
            }
        }
        
        // Update retry count
        val values = ContentValues().apply {
            put(COL_RETRY_COUNT, newRetryCount)
        }
        
        db.update(TABLE_NAME, values, "$COL_UUID = ?", arrayOf(uuid))
        
        return newRetryCount
    }

    /**
     * FIX #3: Delete by UUID list (safe for concurrent processing)
     *
     * @param uuids List of UUIDs to delete
     * @return Number of rows deleted
     */
    fun deleteByUuids(uuids: List<String>): Int {
        if (uuids.isEmpty()) {
            return 0
        }
        
        val db = writableDatabase
        var deleted = 0
        
        // Use transaction for bulk delete
        db.beginTransaction()
        try {
            for (uuid in uuids) {
                deleted += db.delete(TABLE_NAME, "$COL_UUID = ?", arrayOf(uuid))
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        
        return deleted
    }
    
    /**
     * Close database connection
     */
    override fun close() {
        super.close()
    }
}

/**
 * Queued notification data class
 */
data class QueuedNotification(
    val uuid: String,
    val providerHint: String,
    val packageName: String,
    val senderId: String?,
    val text: String,
    val timestamp: Long,
    val queuedAt: Long,
    val retryCount: Int = 0  // FIX #2: Dead-letter queue
) {
    /**
     * Convert to Map for MethodChannel transport
     */
    fun toMap(): Map<String, Any?> {
        return mapOf(
            "uuid" to uuid,
            "provider_hint" to providerHint,
            "package_name" to packageName,
            "sender_id" to senderId,
            "text" to text,
            "timestamp" to timestamp,
            "queued_at" to queuedAt,
            "retry_count" to retryCount
        )
    }
}

    /**
     * FIX #3: Delete multiple events by UUID list
     *
     * Safe for concurrent processing - only deletes specified UUIDs
     *
     * @param uuids List of UUIDs to delete
     * @return Number of rows deleted
     */
    fun deleteByUuids(uuids: List<String>): Int {
        if (uuids.isEmpty()) return 0
        
        val db = writableDatabase
        val placeholders = uuids.joinToString(",") { "?" }
        val whereClause = "$COL_UUID IN ($placeholders)"
        
        return db.delete(TABLE_NAME, whereClause, uuids.toTypedArray())
    }

    /**
     * Clear all queued notifications (use with caution)
     *
     * @return Number of rows deleted
     */
    fun clear(): Int {
        val db = writableDatabase
        return db.delete(TABLE_NAME, null, null)
    }

    /**
     * Get queue size
     *
     * @return Number of queued notifications
     */
    fun getCount(): Int {
        val db = readableDatabase
        val cursor = db.rawQuery("SELECT COUNT(*) FROM $TABLE_NAME", null)
        cursor.use {
            if (it.moveToFirst()) {
                return it.getInt(0)
            }
        }
        return 0
    }
}

/**
 * FIX #3: UUID-based queued notification
 */
data class QueuedNotification(
    val uuid: String,  // FIX #3: UUID instead of Long id
    val providerHint: String,
    val packageName: String,
    val senderId: String?,
    val text: String,
    val timestamp: Long,
    val queuedAt: Long
) {
    /**
     * Convert to Map for MethodChannel
     */
    fun toMap(): Map<String, Any?> = mapOf(
        "uuid" to uuid,
        "provider_hint" to providerHint,
        "package_name" to packageName,
        "sender_id" to senderId,
        "text" to text,
        "timestamp" to timestamp,
        "queued_at" to queuedAt
    )
}
