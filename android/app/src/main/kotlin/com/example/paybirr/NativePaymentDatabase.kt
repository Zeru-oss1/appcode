package com.example.paybirr

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Log
import android.util.LruCache
import java.util.UUID

/**
 * Native Kotlin SQLite database for payment events.
 *
 * ARCHITECTURE ROLE:
 *   - PRIMARY offline queue for payment events.
 *   - Persistent and in-memory deduplication (processed_transactions + LruCache).
 *   - Dead-letter handling for permanent parse failures.
 *
 * PRAGMA:
 *   WAL mode enabled via execSQL() in onConfigure/onCreate.
 */
class NativePaymentDatabase(context: Context) : SQLiteOpenHelper(
    context,
    DATABASE_NAME,
    null,
    DATABASE_VERSION,
) {
    companion object {
        private const val TAG = "PaybirrNativeDB"
        const val DATABASE_NAME = "paybirr_native.db"
        private const val DATABASE_VERSION = 2 // Incremented for new architecture

        // payment_events columns
        private const val TABLE_EVENTS = "payment_events"
        const val COL_ID = "id"
        const val COL_PROVIDER = "provider_id"
        const val COL_STATUS = "parse_status"
        const val COL_AMOUNT = "amount_minor"
        const val COL_SENDER = "sender_name"
        const val COL_TXN_ID = "transaction_id"
        const val COL_BALANCE = "balance_minor"
        const val COL_SOURCE_TIME = "source_event_time"
        const val COL_RECEIVED_AT = "notification_received_at"
        const val COL_CREATED_AT = "created_at"
        const val COL_SYNC_STATUS = "sync_status" // pending, syncing, synced, dead_letter
        const val COL_SYNC_ATTEMPTS = "sync_attempts"
        const val COL_LAST_SYNC = "last_sync_attempt"
        const val COL_SYNCED_AT = "synced_at"
        const val COL_DEAD_REASON = "dead_reason" // If parse failed

        // processed_transactions columns (persistent deduplication)
        private const val TABLE_DEDUP = "processed_transactions"
        private const val COL_DEDUP_TXN = "txn_id"
        private const val COL_DEDUP_TS = "timestamp"
        private const val DEDUP_MAX_ROWS = 10000

        // In-memory LruCache for fast deduplication lookups
        private val dedupCache = LruCache<String, Boolean>(1000)
    }

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)
        db.execSQL("PRAGMA journal_mode=WAL")
        db.execSQL("PRAGMA busy_timeout=5000")
    }

    override fun onCreate(db: SQLiteDatabase) {
        // payment_events table
        db.execSQL("""
            CREATE TABLE $TABLE_EVENTS (
                $COL_ID             TEXT PRIMARY KEY,
                $COL_PROVIDER       TEXT NOT NULL,
                $COL_STATUS         TEXT NOT NULL,
                $COL_AMOUNT         INTEGER,
                $COL_SENDER         TEXT,
                $COL_TXN_ID         TEXT,
                $COL_BALANCE        INTEGER,
                $COL_SOURCE_TIME    INTEGER,
                $COL_RECEIVED_AT    INTEGER NOT NULL,
                $COL_CREATED_AT     INTEGER NOT NULL,
                $COL_SYNC_STATUS    TEXT NOT NULL DEFAULT 'pending',
                $COL_SYNC_ATTEMPTS  INTEGER NOT NULL DEFAULT 0,
                $COL_LAST_SYNC      INTEGER,
                $COL_SYNCED_AT      INTEGER,
                $COL_DEAD_REASON    TEXT
            )
        """.trimIndent())

        db.execSQL("CREATE INDEX idx_sync ON $TABLE_EVENTS($COL_SYNC_STATUS)")
        db.execSQL("CREATE INDEX idx_created ON $TABLE_EVENTS($COL_CREATED_AT DESC)")

        // processed_transactions table
        db.execSQL("""
            CREATE TABLE $TABLE_DEDUP (
                $COL_DEDUP_TXN TEXT PRIMARY KEY,
                $COL_DEDUP_TS  INTEGER NOT NULL
            )
        """.trimIndent())

        Log.d(TAG, "✅ NativePaymentDatabase created (WAL mode)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        db.execSQL("DROP TABLE IF EXISTS $TABLE_EVENTS")
        db.execSQL("DROP TABLE IF EXISTS $TABLE_DEDUP")
        onCreate(db)
    }

    // ─── Deduplication (SQLite + In-Memory) ───────────────────────────────────

    fun isDuplicate(transactionId: String): Boolean {
        // 1. Check in-memory cache first
        if (dedupCache.get(transactionId) != null) {
            return true
        }

        // 2. Check SQLite
        val db = readableDatabase
        val cursor = db.query(
            TABLE_DEDUP,
            arrayOf(COL_DEDUP_TXN),
            "$COL_DEDUP_TXN = ?",
            arrayOf(transactionId),
            null, null, null,
        )
        val found = cursor.moveToFirst()
        cursor.close()

        if (found) {
            dedupCache.put(transactionId, true)
        }
        return found
    }

    fun markProcessed(transactionId: String) {
        // 1. In-memory
        dedupCache.put(transactionId, true)

        // 2. SQLite
        val db = writableDatabase
        val cv = ContentValues().apply {
            put(COL_DEDUP_TXN, transactionId)
            put(COL_DEDUP_TS, System.currentTimeMillis())
        }
        db.insertWithOnConflict(TABLE_DEDUP, null, cv, SQLiteDatabase.CONFLICT_REPLACE)

        // Prune if necessary (could be optimized to run occasionally)
        pruneDeduplicationTable(db)
    }

    private fun pruneDeduplicationTable(db: SQLiteDatabase) {
        db.execSQL("""
            DELETE FROM $TABLE_DEDUP WHERE $COL_DEDUP_TXN NOT IN (
                SELECT $COL_DEDUP_TXN FROM $TABLE_DEDUP
                ORDER BY $COL_DEDUP_TS DESC
                LIMIT $DEDUP_MAX_ROWS
            )
        """.trimIndent())
    }

    // ─── Payment Events ───────────────────────────────────────────────────────

    fun insertPaymentEvent(
        result: NativePaymentParser.ParseResult,
        notificationReceivedAt: Long,
    ): String? {
        return try {
            val id = result.transactionId ?: "LOCAL_${UUID.randomUUID()}"
            val db = writableDatabase

            val isPermanentFailure = result.status == NativePaymentParser.ParseStatus.PARSE_FAILED || 
                                     result.status == NativePaymentParser.ParseStatus.AMOUNT_MISSING || 
                                     result.status == NativePaymentParser.ParseStatus.SENDER_MISSING
            
            val syncStatus = if (isPermanentFailure) "dead_letter" else "pending"

            val cv = ContentValues().apply {
                put(COL_ID, id)
                put(COL_PROVIDER, result.providerId)
                put(COL_STATUS, result.status.name)
                put(COL_AMOUNT, result.amountMinor)
                put(COL_SENDER, result.senderName)
                put(COL_TXN_ID, result.transactionId)
                put(COL_BALANCE, result.balanceMinor)
                put(COL_RECEIVED_AT, notificationReceivedAt)
                put(COL_CREATED_AT, System.currentTimeMillis())
                put(COL_SYNC_STATUS, syncStatus)
                put(COL_SYNC_ATTEMPTS, 0)
                if (isPermanentFailure) {
                    put(COL_DEAD_REASON, "Permanent parse failure")
                }
            }

            db.insertWithOnConflict(TABLE_EVENTS, null, cv, SQLiteDatabase.CONFLICT_IGNORE)
            Log.d(TAG, "📥 Inserted payment event: $id (status: $syncStatus)")
            id
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to insert payment event", e)
            null
        }
    }

    fun getPendingSync(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            null,
            "$COL_SYNC_STATUS = ? OR $COL_SYNC_STATUS = ?",
            arrayOf("pending", "syncing"), // Retry syncing ones if process died
            null, null,
            "$COL_CREATED_AT ASC",
        )
        return cursorToMapList(cursor)
    }

    fun getAllForDisplay(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(COL_ID, COL_PROVIDER, COL_STATUS, COL_AMOUNT, COL_SENDER,
                COL_TXN_ID, COL_BALANCE, COL_RECEIVED_AT, COL_CREATED_AT,
                COL_SYNC_STATUS, COL_SYNCED_AT),
            null, null, null, null,
            "$COL_CREATED_AT DESC",
        )
        return cursorToMapList(cursor)
    }

    fun markSynced(id: String) {
        val db = writableDatabase
        val cv = ContentValues().apply {
            put(COL_SYNC_STATUS, "synced")
            put(COL_SYNCED_AT, System.currentTimeMillis())
        }
        db.update(TABLE_EVENTS, cv, "$COL_ID = ?", arrayOf(id))
        Log.d(TAG, "✅ Marked as synced in SQLite: $id")
    }

    fun incrementSyncAttempt(id: String, permanentErrorReason: String? = null) {
        val db = writableDatabase
        if (permanentErrorReason != null) {
            // Move to dead letter due to permanent sync error (e.g. permission denied)
            db.execSQL("""
                UPDATE $TABLE_EVENTS
                SET $COL_SYNC_STATUS = 'dead_letter',
                    $COL_DEAD_REASON = ?,
                    $COL_SYNC_ATTEMPTS = $COL_SYNC_ATTEMPTS + 1,
                    $COL_LAST_SYNC = ${System.currentTimeMillis()}
                WHERE $COL_ID = ?
            """.trimIndent(), arrayOf(permanentErrorReason, id))
            Log.w(TAG, "💀 Moved to dead-letter (permanent error): $id")
        } else {
            // Just increment attempt, stay pending
            db.execSQL("""
                UPDATE $TABLE_EVENTS
                SET $COL_SYNC_STATUS = 'pending',
                    $COL_SYNC_ATTEMPTS = $COL_SYNC_ATTEMPTS + 1,
                    $COL_LAST_SYNC = ${System.currentTimeMillis()}
                WHERE $COL_ID = ?
            """.trimIndent(), arrayOf(id))
            Log.d(TAG, "⚠️ Incremented sync attempt for: $id")
        }
    }
    
    fun getEventById(id: String): Map<String, Any?>? {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            null,
            "$COL_ID = ?",
            arrayOf(id),
            null, null, null
        )
        val list = cursorToMapList(cursor)
        return list.firstOrNull()
    }

    private fun cursorToMapList(cursor: android.database.Cursor): List<Map<String, Any?>> {
        val results = mutableListOf<Map<String, Any?>>()
        cursor.use { c ->
            while (c.moveToNext()) {
                val row = mutableMapOf<String, Any?>()
                for (i in 0 until c.columnCount) {
                    row[c.getColumnName(i)] = when (c.getType(i)) {
                        android.database.Cursor.FIELD_TYPE_INTEGER -> c.getLong(i)
                        android.database.Cursor.FIELD_TYPE_FLOAT -> c.getDouble(i)
                        android.database.Cursor.FIELD_TYPE_STRING -> c.getString(i)
                        else -> null
                    }
                }
                results.add(row)
            }
        }
        return results
    }

    override fun close() {
        try {
            super.close()
        } catch (e: Exception) {
            Log.w(TAG, "Error closing database", e)
        }
    }
}
