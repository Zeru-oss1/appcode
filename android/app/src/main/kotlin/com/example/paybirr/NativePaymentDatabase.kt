package com.example.paybirr

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteConstraintException
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteDatabaseLockedException
import android.database.sqlite.SQLiteOpenHelper
import android.util.Log
import android.util.LruCache

/**
 * Native Kotlin SQLite database for payment events.
 *
 * ARCHITECTURE ROLE:
 *   - PRIMARY offline queue for payment events.
 *   - Persistent and in-memory deduplication (processed_transactions + LruCache).
 *   - Dead-letter handling for permanent parse failures (metadata only, no raw payload).
 *   - Enforces Business Isolation via business_id column.
 *   - Uses Strict Transactions (beginTransaction / endTransaction) for all writes.
 */
class NativePaymentDatabase(private val context: Context) : SQLiteOpenHelper(
    context,
    DATABASE_NAME,
    null,
    DATABASE_VERSION,
) {
    companion object {
        private const val TAG = "PaybirrNativeDB"
        const val DATABASE_NAME = "paybirr_native.db"
        private const val DATABASE_VERSION = 12 // 12: §7t offer_claimed_by; 11: part C local_only; 10: part B1 offer columns; 9: part A match columns

        // payment_events (pending_sync) columns
        private const val TABLE_EVENTS = "payment_events"
        const val COL_ID = "id"
        const val COL_BUSINESS_ID = "business_id" // Strict Business Partitioning
        const val COL_AUTH_UID = "auth_uid" // FIX: Dual-key for cross-account protection
        const val COL_PROVIDER = "provider_id"
        const val COL_STATUS = "parse_status"
        const val COL_AMOUNT = "amount_minor"
        const val COL_SENDER = "sender_name"
        const val COL_SENDER_ACCOUNT = "sender_account" // Masked account (e.g., "2519****7951")
        const val COL_TXN_ID = "transaction_id"
        const val COL_BALANCE = "balance_minor"
        const val COL_SOURCE_TIME = "source_event_time"
        const val COL_CREATED_AT = "created_at"
        const val COL_SYNC_STATUS = "sync_status" // pending, syncing, synced, dead_letter
        const val COL_SYNC_ATTEMPTS = "sync_attempts"
        const val COL_LAST_SYNC = "last_sync_attempt"
        const val COL_SYNCED_AT = "synced_at"
        const val COL_DEAD_REASON = "dead_reason" // If parse failed

        // Task 6 part A — local only, never uploaded.
        const val COL_BANK_TIME = "bank_event_time" // payment time printed in the bank SMS (ms), null if absent
        const val COL_MATCH_STATUS = "match_status" // null = not decided yet; else MATCH_*
        const val COL_MATCH_REQUEST_ID = "match_request_id"
        const val COL_MATCH_EMPLOYEE_ID = "match_employee_id"
        const val COL_MATCH_ATTEMPTS = "match_attempts"
        const val COL_MATCH_NEXT_AT = "match_next_at" // phone ms; when a RETRY row is checked again
        // Clock anchor at capture: elapsedRealtime + boot count, so the arrival time can be
        // rebuilt in server time even if the phone clock is changed before matching.
        const val COL_CAPTURE_ELAPSED = "capture_elapsed"
        const val COL_CAPTURE_BOOT = "capture_boot"

        // Task 6 part B1 (v10): what the owner phone published for a ONE_TAP / LAST_FOUR row.
        const val COL_MATCH_CANDIDATES = "match_candidates" // "reqId:empId,…" (≤ 10), from part A
        const val COL_MATCH_PAID_AT = "match_paid_at" // payment time, server ms, from part A
        const val COL_OFFER_ID = "offer_id"
        const val COL_OFFER_STATE = "offer_state" // null = not published yet; else OFFER_*
        const val COL_OFFER_ATTEMPTS = "offer_attempts"
        const val COL_OFFER_NEXT_AT = "offer_next_at" // phone ms; when a RETRY publish runs again
        const val COL_OFFER_CLAIMED_BY = "offer_claimed_by" // §7t: employee uid that confirmed it (owner screen)

        const val OFFER_OPEN = "open"
        const val OFFER_REVIEW = "owner_review"
        const val OFFER_CLAIMED = "claimed"
        const val OFFER_PUBLISHED = "published" // existed already, status unreadable
        const val OFFER_LATE = "late" // no candidate request still claimable → owner review
        const val OFFER_NO_CODE = "no_code"
        const val OFFER_OVERFLOW = "overflow"
        const val OFFER_DENIED = "denied" // rules refused (e.g. daily limit) → owner review
        const val OFFER_RETRY = "retry"
        const val OFFER_FAILED = "failed" // gave up after bounded retries → owner review
        // §7t (owner 2026-11-03): open offer nobody confirmed and no longer confirmable (verify
        // window and every candidate request's life are over, judged on server time) → owner review.
        // Local only; the server offer stays "open" but the rules refuse any later claim.
        const val OFFER_EXPIRED = "expired"
        // §8a (owner 2026-11-04): the employee sent it back ([❌ የእኔ አይደለም], server
        // owner_review + reviewReason not_mine). Local only, so the owner's detail sheet can
        // say "reached the employee, not confirmed"; counted exactly like OFFER_REVIEW.
        const val OFFER_NOT_MINE = "not_mine"
        // §8a (owner 2026-11-05): no longer confirmable AND a candidate request used its
        // last (3rd) entry without being confirmed. Local only → owner review (detail sheet).
        const val OFFER_WRONG_DIGITS = "wrong_digits"

        // v6 (2026-10-25). v5's "matched"/"suggested" were never written on a device; any such
        // row is simply final, like every non-null status except RETRY.
        const val MATCH_ONE_TAP = "one_tap" // 1 employee, <300 birr, 1 request ↔ 1 payment
        const val MATCH_LAST_FOUR = "last_four" // customer's last 4 digits decide (part B)
        const val MATCH_CONFLICT = "conflict" // owner review
        const val MATCH_LATE = "late" // Q1: SMS too late for its request → owner review
        const val MATCH_NONE = "none"
        const val MATCH_INELIGIBLE = "ineligible"
        const val MATCH_RETRY = "retry"
        const val MATCH_LEGACY = "legacy" // stored before v9; never matched (already handled by old sync)
        const val MATCH_SUSPECT = "suspect" // bank time disagrees with arrival (old or edited copy?) → owner review
        // §7u (owner 2026-11-04): the owner pressed [ዝለል] — this payment is his own income and is
        // never offered to an employee. Still counted in his totals (money never changes).
        const val MATCH_SKIPPED = "skipped"

        // Sync Status Constants
        const val STATUS_PENDING = "pending"
        const val STATUS_PROCESSING = "processing"
        const val STATUS_SYNCING = "syncing"
        const val STATUS_SYNCED = "synced"
        const val STATUS_FAILED = "failed"
        const val STATUS_DEAD_LETTER = "dead_letter"
        // Task 6 part C (owner D1 2026-11-03): a payment is never uploaded to paymentEvents.
        // Employees get it only through an offer (OfferPublisher); the row stays on this phone.
        const val STATUS_LOCAL_ONLY = "local_only"

        // A `processing` row whose lock is older than this belongs to a run that was
        // killed (WorkManager stops a worker after ~10 min; the worker stops itself at 6).
        private const val PROCESSING_LEASE_MS = 15L * 60L * 1000L

        // processed_transactions columns (persistent deduplication)
        private const val TABLE_DEDUP = "processed_transactions"
        private const val COL_DEDUP_TXN = "txn_id"
        private const val COL_DEDUP_BUSINESS_ID = "business_id"
        private const val COL_DEDUP_TS = "timestamp"

        /** Settings.Global.BOOT_COUNT (API 24+), null when unavailable — then the anchor is not used. */
        fun bootCount(context: Context): Long? {
            if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.N) return null
            return try {
                android.provider.Settings.Global.getInt(
                    context.contentResolver, android.provider.Settings.Global.BOOT_COUNT
                ).toLong()
            } catch (e: Exception) {
                Log.w(TAG, "BOOT_COUNT_UNAVAILABLE error=${e.javaClass.simpleName}")
                null
            }
        }

        /**
         * O104: the phone clock is network-set and plausible (existing rule
         * [BankEventTime.phoneClockUsable]). Unreadable setting → false (fail closed: not trusted).
         */
        fun phoneClockTrusted(context: Context): Boolean {
            return try {
                val autoTime = android.provider.Settings.Global.getInt(
                    context.contentResolver, android.provider.Settings.Global.AUTO_TIME, 0
                ) == 1
                BankEventTime.phoneClockUsable(autoTime, System.currentTimeMillis())
            } catch (e: Exception) {
                Log.w(TAG, "PHONE_CLOCK_CHECK_FAILED error=${e.javaClass.simpleName}")
                false
            }
        }

        // In-memory LruCache for fast deduplication lookups
        private val dedupCache = LruCache<String, Boolean>(1000)

        /**
         * Rule 5 Strict Adherence: Strict deterministic composite ID generation for fallback.
         * Formats: COMPOSITE_{providerId}_{amount}_{hash of raw SMS}_{rounded_minute_timestamp}
         */
        fun generateDeterministicId(
            providerId: String,
            transactionId: String?,
            amountMinor: Long?,
            senderName: String?,
            balanceMinor: Long?,
            sourceEventTimeMs: Long,
            rawText: String
        ): String {
            if (!transactionId.isNullOrBlank()) {
                return transactionId.trim()
            }
            
            // Round the sourceEventTime down to the nearest minute.
            val roundedMinuteTimestamp = (sourceEventTimeMs / 60000L) * 60000L
            
            // Generate a SHA-256 hash of the cleaned raw SMS text.
            val md = java.security.MessageDigest.getInstance("SHA-256")
            val hashBytes = md.digest(rawText.toByteArray(Charsets.UTF_8))
            val hashOfRawSms = hashBytes.joinToString("") { "%02x".format(it) }
            
            val amount = amountMinor ?: 0L
            
            return "COMPOSITE_${providerId}_${amount}_${hashOfRawSms}_${roundedMinuteTimestamp}"
        }
    }

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)

        // These PRAGMAs return result rows on some Android SQLite builds
        // (including Samsung Android 9), so execSQL() throws before the DB opens.
        db.rawQuery("PRAGMA journal_mode=WAL", null).use { cursor ->
            if (cursor.moveToFirst()) {
                Log.d(TAG, "SQLite journal_mode=${cursor.getString(0)}")
            }
        }
        db.rawQuery("PRAGMA busy_timeout=5000", null).use { cursor ->
            cursor.moveToFirst()
        }
        Log.d(TAG, "✅ SQLite WAL and Busy Timeout configured")
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE $TABLE_EVENTS (
                $COL_ID             TEXT PRIMARY KEY,
                $COL_BUSINESS_ID    TEXT,
                $COL_AUTH_UID       TEXT NOT NULL,
                $COL_PROVIDER       TEXT NOT NULL,
                $COL_STATUS         TEXT NOT NULL,
                $COL_AMOUNT         INTEGER,
                $COL_SENDER         TEXT,
                $COL_SENDER_ACCOUNT TEXT,
                $COL_TXN_ID         TEXT,
                $COL_BALANCE        INTEGER,
                $COL_SOURCE_TIME    INTEGER,
                $COL_CREATED_AT     INTEGER NOT NULL,
                $COL_SYNC_STATUS    TEXT NOT NULL DEFAULT 'pending',
                $COL_SYNC_ATTEMPTS  INTEGER NOT NULL DEFAULT 0,
                $COL_LAST_SYNC      INTEGER,
                $COL_SYNCED_AT      INTEGER,
                $COL_DEAD_REASON    TEXT,
                $COL_BANK_TIME      INTEGER,
                $COL_MATCH_STATUS   TEXT,
                $COL_MATCH_REQUEST_ID TEXT,
                $COL_MATCH_EMPLOYEE_ID TEXT,
                $COL_MATCH_ATTEMPTS INTEGER NOT NULL DEFAULT 0,
                $COL_MATCH_NEXT_AT  INTEGER,
                $COL_CAPTURE_ELAPSED INTEGER,
                $COL_CAPTURE_BOOT   INTEGER,
                $COL_MATCH_CANDIDATES TEXT,
                $COL_MATCH_PAID_AT  INTEGER,
                $COL_OFFER_ID       TEXT,
                $COL_OFFER_STATE    TEXT,
                $COL_OFFER_ATTEMPTS INTEGER NOT NULL DEFAULT 0,
                $COL_OFFER_NEXT_AT  INTEGER,
                $COL_OFFER_CLAIMED_BY TEXT
            )
        """.trimIndent())

        db.execSQL("CREATE INDEX idx_sync ON $TABLE_EVENTS($COL_SYNC_STATUS)")
        db.execSQL("CREATE INDEX idx_business ON $TABLE_EVENTS($COL_BUSINESS_ID)")
        db.execSQL("CREATE INDEX idx_auth ON $TABLE_EVENTS($COL_AUTH_UID)")
        db.execSQL("CREATE INDEX idx_created ON $TABLE_EVENTS($COL_CREATED_AT DESC)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_match ON $TABLE_EVENTS($COL_MATCH_STATUS)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_offer ON $TABLE_EVENTS($COL_OFFER_STATE)")

        // processed_transactions table
        db.execSQL("""
            CREATE TABLE $TABLE_DEDUP (
                $COL_DEDUP_TXN       TEXT PRIMARY KEY,
                $COL_DEDUP_BUSINESS_ID TEXT,
                $COL_DEDUP_TS        INTEGER NOT NULL
            )
        """.trimIndent())

        Log.d(TAG, "✅ NativePaymentDatabase created (WAL mode + dual-key: business_id + auth_uid)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Add auth_uid column if upgrading from older version
        if (oldVersion < 7) {
            try {
                db.execSQL("ALTER TABLE $TABLE_EVENTS ADD COLUMN $COL_AUTH_UID TEXT")
                db.execSQL("CREATE INDEX idx_auth ON $TABLE_EVENTS($COL_AUTH_UID)")
                Log.d(TAG, "✅ Added auth_uid column for dual-key security")
            } catch (e: Exception) {
                // Column might already exist, drop and recreate
                db.execSQL("DROP TABLE IF EXISTS $TABLE_EVENTS")
                db.execSQL("DROP TABLE IF EXISTS $TABLE_DEDUP")
                db.execSQL("DROP TABLE IF EXISTS orphan_payments")
                onCreate(db)
            }
        }

        // Add sender_account column (Work B3: masked account extraction)
        if (oldVersion < 8) {
            // Guarded: after the <7 fallback above recreated the table, the column already
            // exists and a bare ALTER threw inside onUpgrade (crash on every DB open).
            addColumnIfMissing(db, "$COL_SENDER_ACCOUNT TEXT")
            Log.d(TAG, "✅ Added sender_account column (masked account storage)")
        }

        // Task 6 part A: local match result. Rows stored before v9 were already handled by
        // the old upload-everything sync, so they are marked legacy and never matched.
        if (oldVersion < 9) {
            addColumnIfMissing(db, "$COL_BANK_TIME INTEGER")
            addColumnIfMissing(db, "$COL_MATCH_STATUS TEXT")
            addColumnIfMissing(db, "$COL_MATCH_REQUEST_ID TEXT")
            addColumnIfMissing(db, "$COL_MATCH_EMPLOYEE_ID TEXT")
            addColumnIfMissing(db, "$COL_MATCH_ATTEMPTS INTEGER NOT NULL DEFAULT 0")
            addColumnIfMissing(db, "$COL_MATCH_NEXT_AT INTEGER")
            addColumnIfMissing(db, "$COL_CAPTURE_ELAPSED INTEGER")
            addColumnIfMissing(db, "$COL_CAPTURE_BOOT INTEGER")
            db.execSQL("CREATE INDEX IF NOT EXISTS idx_match ON $TABLE_EVENTS($COL_MATCH_STATUS)")
            db.execSQL("UPDATE $TABLE_EVENTS SET $COL_MATCH_STATUS = '$MATCH_LEGACY' WHERE $COL_MATCH_STATUS IS NULL")
            Log.d(TAG, "✅ v9 match columns added")
        }
        if (oldVersion < 10) {
            addColumnIfMissing(db, "$COL_MATCH_CANDIDATES TEXT")
            addColumnIfMissing(db, "$COL_MATCH_PAID_AT INTEGER")
            addColumnIfMissing(db, "$COL_OFFER_ID TEXT")
            addColumnIfMissing(db, "$COL_OFFER_STATE TEXT")
            addColumnIfMissing(db, "$COL_OFFER_ATTEMPTS INTEGER NOT NULL DEFAULT 0")
            addColumnIfMissing(db, "$COL_OFFER_NEXT_AT INTEGER")
            db.execSQL("CREATE INDEX IF NOT EXISTS idx_offer ON $TABLE_EVENTS($COL_OFFER_STATE)")
            // Rows decided by part A before v10 have no candidates: never published (owner review).
            db.execSQL(
                "UPDATE $TABLE_EVENTS SET $COL_OFFER_STATE = '$OFFER_LATE' WHERE $COL_OFFER_STATE IS NULL AND " +
                    "$COL_MATCH_STATUS IN ('$MATCH_ONE_TAP', '$MATCH_LAST_FOUR')"
            )
            Log.d(TAG, "✅ v10 offer columns added")
        }
        // Task 6 part C (owner D1, 2026-11-03): upload to paymentEvents stopped. Every row the
        // old sync still wanted to send (any account on this phone) becomes local-only, so no
        // old worker or callback can upload it later. Nothing is deleted; matching/offers do
        // not read sync_status. One statement: safe to run again after a crash.
        if (oldVersion < 11) {
            db.execSQL(
                "UPDATE $TABLE_EVENTS SET $COL_SYNC_STATUS = '$STATUS_LOCAL_ONLY' WHERE $COL_SYNC_STATUS IN " +
                    "('$STATUS_PENDING', '$STATUS_PROCESSING', '$STATUS_SYNCING', '$STATUS_FAILED')"
            )
            Log.d(TAG, "✅ v11 unsent rows kept local-only")
        }
        if (oldVersion < 12) {
            addColumnIfMissing(db, "$COL_OFFER_CLAIMED_BY TEXT")
            Log.d(TAG, "✅ v12 offer_claimed_by column added")
        }
    }

    /** ALTER TABLE ADD COLUMN that tolerates "duplicate column" (logged, never thrown). */
    private fun addColumnIfMissing(db: SQLiteDatabase, columnDef: String) {
        try {
            db.execSQL("ALTER TABLE $TABLE_EVENTS ADD COLUMN $columnDef")
        } catch (e: android.database.sqlite.SQLiteException) {
            Log.w(TAG, "MIGRATION_COLUMN_EXISTS column=${columnDef.substringBefore(' ')} error=${e.javaClass.simpleName}")
        }
    }

    // ─── Deduplication ────────────────────────────────────────────────────────

    /**
     * O8: no longer used by capture — it commits the marker in its own transaction, so a failed
     * insert afterwards left the payment blocked for good. Use [storeCapturedPayment].
     */
    fun checkAndMarkDuplicate(transactionId: String, businessId: String?): Boolean {
        if (dedupCache.get(transactionId) != null) {
            return true
        }

        val db = writableDatabase
        db.beginTransaction()
        try {
            val cv = ContentValues().apply {
                put(COL_DEDUP_TXN, transactionId)
                put(COL_DEDUP_BUSINESS_ID, businessId)
                put(COL_DEDUP_TS, System.currentTimeMillis())
            }

            db.insertOrThrow(TABLE_DEDUP, null, cv)
            db.setTransactionSuccessful()
            dedupCache.put(transactionId, true)
            return false

        } catch (e: SQLiteConstraintException) {
            Log.d(TAG, "DEDUP_DUPLICATE_CONSTRAINT")
            dedupCache.put(transactionId, true)
            return true
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "DEDUP_DB_LOCKED error=${e.javaClass.simpleName}")
            return true // Fail safe
        } catch (e: Exception) {
            Log.e(TAG, "DEDUP_FAILED error=${e.javaClass.simpleName}")
            return false
        } finally {
            db.endTransaction()
        }
    }

    // ─── Payment Events ───────────────────────────────────────────────────────

    /**
     * FIX: Insert payment event with DUAL-KEY (business_id + auth_uid)
     * Prevents cross-account data leaks (Rule 18)
     */
    fun insertPaymentEventWithAuth(
        result: NativePaymentParser.ParseResult,
        businessId: String,
        authUid: String,
        sourceEventTimeMs: Long
    ): String? {
        // O104 (§8a): an old/edited copy is SUSPECT from the first moment, offline too.
        val suspectAtCapture = isSuspectAtCapture(result, authUid, sourceEventTimeMs)
        val id = generateDeterministicId(
            providerId = result.providerId,
            transactionId = result.transactionId,
            amountMinor = result.amountMinor,
            senderName = result.senderName,
            balanceMinor = result.balanceMinor,
            sourceEventTimeMs = sourceEventTimeMs,
            rawText = result.rawText
        )
        val db = writableDatabase

        db.beginTransaction()
        return try {
            val isPermanentFailure = result.status == NativePaymentParser.ParseStatus.PARSE_FAILED || 
                                     result.status == NativePaymentParser.ParseStatus.AMOUNT_MISSING || 
                                     result.status == NativePaymentParser.ParseStatus.SENDER_MISSING ||
                                     result.status == NativePaymentParser.ParseStatus.MISSING_REFERENCE
            
            val syncStatus = if (isPermanentFailure) STATUS_DEAD_LETTER else STATUS_LOCAL_ONLY

            val cv = ContentValues().apply {
                put(COL_ID, id)
                put(COL_BUSINESS_ID, businessId)
                put(COL_AUTH_UID, authUid) // FIX: Store auth_uid for verification
                if (suspectAtCapture) put(COL_MATCH_STATUS, MATCH_SUSPECT)
                put(COL_PROVIDER, result.providerId)
                put(COL_STATUS, result.status.name)
                put(COL_AMOUNT, result.amountMinor)
                put(COL_SENDER, result.senderName)
                put(COL_SENDER_ACCOUNT, result.senderAccount) // Work B3: masked account
                put(COL_TXN_ID, result.transactionId)
                put(COL_BALANCE, result.balanceMinor)
                put(COL_SOURCE_TIME, sourceEventTimeMs)
                put(COL_BANK_TIME, result.bankTimeMs)
                put(COL_CAPTURE_ELAPSED, android.os.SystemClock.elapsedRealtime())
                put(COL_CAPTURE_BOOT, bootCount(context))
                put(COL_CREATED_AT, System.currentTimeMillis())
                put(COL_SYNC_STATUS, syncStatus)
                put(COL_SYNC_ATTEMPTS, 0)
                if (isPermanentFailure) {
                    put(COL_DEAD_REASON, "Permanent parse failure")
                }
            }

            db.insertOrThrow(TABLE_EVENTS, null, cv)
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENT_INSERTED syncStatus=$syncStatus")
            id
        } catch (e: SQLiteConstraintException) {
            Log.w(TAG, "EVENT_INSERT_CONSTRAINT")
            null
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "EVENT_INSERT_DB_LOCKED error=${e.javaClass.simpleName}")
            null
        } catch (e: Exception) {
            Log.e(TAG, "EVENT_INSERT_FAILED error=${e.javaClass.simpleName}")
            null
        } finally {
            db.endTransaction()
        }
    }

    /** O8: result of [storeCapturedPayment]. Only INSERTED and DUPLICATE are final. */
    enum class StoreOutcome { INSERTED, DUPLICATE, LOCKED, FAILED }

    /**
     * O8: the dedup marker and the payment row are written in ONE transaction — both commit or
     * neither does, and the in-memory cache is updated only after the commit. A failed save
     * therefore leaves nothing (DB or cache) that would block a retry.
     *
     * DUPLICATE is returned only when the payment row is confirmed to exist — or, since the
     * age cleanup (retention R1), when the row was removed by that cleanup ([removedByRetention]):
     * a deleted payment must never come back as a new one (RDP-44). Any other marker with no
     * payment row can only come from the old two-step code, so the row is stored and the
     * marker kept. Any other constraint, lock or error → LOCKED / FAILED.
     *
     * [recovered] = written by the O8 recovery scan, possibly hours after the SMS arrived; see
     * [eventValues] for how its arrival time is kept.
     */
    fun storeCapturedPayment(
        result: NativePaymentParser.ParseResult,
        businessId: String,
        authUid: String,
        sourceEventTimeMs: Long,
        recovered: Boolean = false,
        // O120/D4 (owner 2026-11-10): a no-time bank payment without a trusted SMS time is kept
        // but never matched — saved as suspect, the same state an old/edited copy gets (O104).
        forceSuspect: Boolean = false,
    ): StoreOutcome {
        val txnId = result.transactionId?.takeIf { it.isNotBlank() }
        // The cache only ever holds references already committed to this database.
        if (txnId != null && dedupCache.get(txnId) != null) return StoreOutcome.DUPLICATE

        val suspectAtCapture = (forceSuspect && result.status == NativePaymentParser.ParseStatus.PARSED) ||
            isSuspectAtCapture(result, authUid, sourceEventTimeMs)
        val id = generateDeterministicId(
            providerId = result.providerId,
            transactionId = result.transactionId,
            amountMinor = result.amountMinor,
            senderName = result.senderName,
            balanceMinor = result.balanceMinor,
            sourceEventTimeMs = sourceEventTimeMs,
            rawText = result.rawText
        )

        val db = try {
            writableDatabase
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "STORE_DB_LOCKED stage=OPEN")
            return StoreOutcome.LOCKED
        } catch (e: Exception) {
            Log.e(TAG, "STORE_FAILED stage=OPEN error=${e.javaClass.simpleName}")
            return StoreOutcome.FAILED
        }
        try {
            db.beginTransaction()
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "STORE_DB_LOCKED stage=BEGIN")
            return StoreOutcome.LOCKED
        } catch (e: Exception) {
            Log.e(TAG, "STORE_FAILED stage=BEGIN error=${e.javaClass.simpleName}")
            return StoreOutcome.FAILED
        }

        var outcome = StoreOutcome.FAILED
        try {
            var markerExisted = false
            if (txnId != null) {
                try {
                    // Keep the SMS/event time as the marker's age when it is available. If a
                    // row was recovered days late and later deleted, a replay with newer time
                    // evidence still compares against the original event, not the recovery time.
                    val markerTs = sourceEventTimeMs.takeIf { it > 0L }
                        ?.coerceAtMost(System.currentTimeMillis()) ?: System.currentTimeMillis()
                    db.insertOrThrow(TABLE_DEDUP, null, ContentValues().apply {
                        put(COL_DEDUP_TXN, txnId)
                        put(COL_DEDUP_BUSINESS_ID, businessId)
                        put(COL_DEDUP_TS, markerTs)
                    })
                } catch (e: SQLiteConstraintException) {
                    markerExisted = true
                }
            }

            if (markerExisted && txnId != null && rowExists(db, TABLE_EVENTS, COL_TXN_ID, txnId)) {
                outcome = StoreOutcome.DUPLICATE
            } else if (markerExisted && txnId != null && removedByRetention(db, txnId, sourceEventTimeMs)) {
                // Retention R1: this payment was deleted by age. The same SMS seen again
                // (recovery scan, re-posted notification) is not a new payment.
                outcome = StoreOutcome.DUPLICATE
                Log.i(TAG, "STORE_SKIPPED reason=RETENTION_EXPIRED")
            } else {
                try {
                    db.insertOrThrow(
                        TABLE_EVENTS, null,
                        eventValues(id, result, businessId, authUid, sourceEventTimeMs, suspectAtCapture, recovered)
                    )
                    db.setTransactionSuccessful()
                    outcome = StoreOutcome.INSERTED
                    if (markerExisted) Log.w(TAG, "STORE_STALE_DEDUP_MARKER_REPAIRED")
                } catch (e: SQLiteConstraintException) {
                    outcome = if (rowExists(db, TABLE_EVENTS, COL_ID, id)) {
                        StoreOutcome.DUPLICATE
                    } else {
                        Log.e(TAG, "STORE_FAILED stage=INSERT reason=CONSTRAINT_NOT_DUPLICATE")
                        StoreOutcome.FAILED
                    }
                }
            }
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "STORE_DB_LOCKED stage=WRITE")
            outcome = StoreOutcome.LOCKED
        } catch (e: Exception) {
            Log.e(TAG, "STORE_FAILED stage=WRITE error=${e.javaClass.simpleName}")
            outcome = StoreOutcome.FAILED
        } finally {
            // The commit happens here and can itself fail: then nothing was stored.
            try {
                db.endTransaction()
            } catch (e: SQLiteDatabaseLockedException) {
                Log.w(TAG, "STORE_DB_LOCKED stage=COMMIT")
                if (outcome == StoreOutcome.INSERTED) outcome = StoreOutcome.LOCKED
            } catch (e: Exception) {
                Log.e(TAG, "STORE_FAILED stage=COMMIT error=${e.javaClass.simpleName}")
                if (outcome == StoreOutcome.INSERTED) outcome = StoreOutcome.FAILED
            }
        }

        if (txnId != null && (outcome == StoreOutcome.INSERTED || outcome == StoreOutcome.DUPLICATE)) {
            dedupCache.put(txnId, true)
        }
        return outcome
    }

    private fun rowExists(db: SQLiteDatabase, table: String, column: String, value: String): Boolean =
        db.rawQuery("SELECT 1 FROM $table WHERE $column = ? LIMIT 1", arrayOf(value)).use { it.moveToFirst() }

    /**
     * Retention R1 (RDP-44): the dedup marker of [txnId] exists but its payment row does not.
     * True when the age cleanup removed that row: the marker (kept on purpose) or the SMS
     * itself is older than the latest cut-off a cleanup on this phone used. No cleanup ran
     * yet → false, and the stale-marker repair works exactly as before.
     */
    private fun removedByRetention(db: SQLiteDatabase, txnId: String, sourceEventTimeMs: Long): Boolean {
        val highWater = RetentionStore.highWaterCutoffMs(context)
        if (highWater <= 0L) return false
        val markerTs = db.rawQuery(
            "SELECT $COL_DEDUP_TS FROM $TABLE_DEDUP WHERE $COL_DEDUP_TXN = ? LIMIT 1",
            arrayOf(txnId)
        ).use { if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null }
        return RetentionPolicy.expiredAtCapture(markerTs, sourceEventTimeMs, highWater)
    }

    /**
     * Same columns and values as [insertPaymentEventWithAuth] writes, except for a [recovered]
     * row: written late, so "now" is not when the SMS arrived. Its arrival stays the
     * notification's postTime ([sourceEventTimeMs]): created_at = postTime (the day's income and
     * the "young" flag see the real arrival) and no capture clock is stored, so the matcher
     * takes source_time — its existing fallback for rows without one (PaymentMatchRunner
     * .arrivalServerMs). Otherwise a payment recovered more than 2 h after its bank time would
     * be judged against the recovery moment, become suspect and leave the day's income.
     */
    private fun eventValues(
        id: String,
        result: NativePaymentParser.ParseResult,
        businessId: String,
        authUid: String,
        sourceEventTimeMs: Long,
        suspectAtCapture: Boolean,
        recovered: Boolean
    ): ContentValues {
        val isPermanentFailure = result.status == NativePaymentParser.ParseStatus.PARSE_FAILED ||
            result.status == NativePaymentParser.ParseStatus.AMOUNT_MISSING ||
            result.status == NativePaymentParser.ParseStatus.SENDER_MISSING ||
            result.status == NativePaymentParser.ParseStatus.MISSING_REFERENCE
        val syncStatus = if (isPermanentFailure) STATUS_DEAD_LETTER else STATUS_LOCAL_ONLY

        return ContentValues().apply {
            put(COL_ID, id)
            put(COL_BUSINESS_ID, businessId)
            put(COL_AUTH_UID, authUid)
            if (suspectAtCapture) put(COL_MATCH_STATUS, MATCH_SUSPECT)
            put(COL_PROVIDER, result.providerId)
            put(COL_STATUS, result.status.name)
            put(COL_AMOUNT, result.amountMinor)
            put(COL_SENDER, result.senderName)
            put(COL_SENDER_ACCOUNT, result.senderAccount)
            put(COL_TXN_ID, result.transactionId)
            put(COL_BALANCE, result.balanceMinor)
            put(COL_SOURCE_TIME, sourceEventTimeMs)
            put(COL_BANK_TIME, result.bankTimeMs)
            if (!recovered) {
                put(COL_CAPTURE_ELAPSED, android.os.SystemClock.elapsedRealtime())
                put(COL_CAPTURE_BOOT, bootCount(context))
            }
            // minOf: a phone clock moved back after the post must not file the row in the future.
            put(
                COL_CREATED_AT,
                if (recovered) minOf(sourceEventTimeMs, System.currentTimeMillis()) else System.currentTimeMillis()
            )
            put(COL_SYNC_STATUS, syncStatus)
            put(COL_SYNC_ATTEMPTS, 0)
            if (isPermanentFailure) {
                put(COL_DEAD_REASON, "Permanent parse failure")
            }
        }
    }

    /**
     * O104 (§8a): bank date/time vs arrival, judged at capture without any network. Arrival is
     * put on the server clock with the matcher's cached sample, else the phone clock is used only
     * when it is network-set (automatic time) — a hand-set wrong clock must not mark real
     * payments suspect for good. Clock unknown → false: the matcher still judges it online
     * (unchanged second check). Never throws: the payment is stored either way (Rule 6).
     */
    private fun isSuspectAtCapture(result: NativePaymentParser.ParseResult, authUid: String, arrivalPhoneMs: Long): Boolean {
        return try {
            if (result.status != NativePaymentParser.ParseStatus.PARSED) return false
            val offset = PaymentMatchRunner.cachedServerOffsetMs(authUid)
                ?: if (BankEventTime.phoneClockUsable(phoneClockIsNetworkTime(), System.currentTimeMillis())) 0L else null
            BankEventTime.suspectAtCapture(
                arrivalPhoneMs, offset, result.bankTimeMs, PaymentMatcher.bankForProvider(result.providerId) ?: "",
            )
        } catch (e: Exception) {
            Log.w(TAG, "CAPTURE_TIME_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    private fun phoneClockIsNetworkTime(): Boolean =
        android.provider.Settings.Global.getInt(context.contentResolver, android.provider.Settings.Global.AUTO_TIME, 0) == 1

    /** @deprecated Use insertPaymentEventWithAuth for dual-key security */
    @Deprecated("Use insertPaymentEventWithAuth")
    fun insertPaymentEvent(
        result: NativePaymentParser.ParseResult,
        businessId: String?,
        sourceEventTimeMs: Long
    ): String? {
        val id = generateDeterministicId(
            providerId = result.providerId,
            transactionId = result.transactionId,
            amountMinor = result.amountMinor,
            senderName = result.senderName,
            balanceMinor = result.balanceMinor,
            sourceEventTimeMs = sourceEventTimeMs,
            rawText = result.rawText
        )
        val db = writableDatabase

        db.beginTransaction()
        return try {
            val isPermanentFailure = result.status == NativePaymentParser.ParseStatus.PARSE_FAILED || 
                                     result.status == NativePaymentParser.ParseStatus.AMOUNT_MISSING || 
                                     result.status == NativePaymentParser.ParseStatus.SENDER_MISSING ||
                                     result.status == NativePaymentParser.ParseStatus.MISSING_REFERENCE
            
            val syncStatus = if (isPermanentFailure) STATUS_DEAD_LETTER else STATUS_LOCAL_ONLY

            val cv = ContentValues().apply {
                put(COL_ID, id)
                put(COL_BUSINESS_ID, businessId) // Strict Business Partitioning
                put(COL_PROVIDER, result.providerId)
                put(COL_STATUS, result.status.name)
                put(COL_AMOUNT, result.amountMinor)
                put(COL_SENDER, result.senderName)
                put(COL_TXN_ID, result.transactionId)
                put(COL_BALANCE, result.balanceMinor)
                put(COL_SOURCE_TIME, sourceEventTimeMs)
                put(COL_CREATED_AT, System.currentTimeMillis())
                put(COL_SYNC_STATUS, syncStatus)
                put(COL_SYNC_ATTEMPTS, 0)
                if (isPermanentFailure) {
                    put(COL_DEAD_REASON, "Permanent parse failure")
                }
            }

            db.insertOrThrow(TABLE_EVENTS, null, cv)
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENT_INSERTED syncStatus=$syncStatus")
            id
        } catch (e: SQLiteConstraintException) {
            Log.w(TAG, "EVENT_INSERT_CONSTRAINT")
            null
        } catch (e: SQLiteDatabaseLockedException) {
            Log.w(TAG, "EVENT_INSERT_DB_LOCKED error=${e.javaClass.simpleName}")
            null
        } catch (e: Exception) {
            Log.e(TAG, "EVENT_INSERT_FAILED error=${e.javaClass.simpleName}")
            null
        } finally {
            db.endTransaction()
        }
    }

    // ─── Utility Methods ──────────────────────────────────────────────────────

    /**
     * G1 / O12: locks only rows that belong to BOTH [businessId] AND [authUid].
     * Rows of any other owner, and legacy rows without auth_uid, are never selected,
     * locked, rewritten or uploaded by this run.
     */
    fun getAndLockPendingSync(businessId: String, authUid: String, limit: Int = 490): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        val db = writableDatabase
        db.beginTransaction()
        return try {
            val now = System.currentTimeMillis()
            val cursor = db.query(
                TABLE_EVENTS,
                null,
                // One bound argument per placeholder. Previously 3 placeholders / 2 arguments:
                // business_id was compared with NULL, so the worker always found 0 rows.
                // PROCESSING is a LEASE: a row locked by another run is taken over only when
                // its lock (last_sync_attempt, set below when locking) is older than
                // PROCESSING_LEASE_MS, i.e. that run was killed. A live run keeps its rows.
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND ($COL_SYNC_STATUS IN (?, ?) OR " +
                    "($COL_SYNC_STATUS = ? AND ($COL_LAST_SYNC IS NULL OR $COL_LAST_SYNC < ?)))",
                arrayOf(
                    businessId,
                    authUid,
                    STATUS_PENDING,
                    STATUS_SYNCING,
                    STATUS_PROCESSING,
                    (now - PROCESSING_LEASE_MS).toString(),
                ),
                null, null,
                "$COL_CREATED_AT ASC",
                limit.toString()
            )
            val results = cursorToMapList(cursor)
            
            // Immediately lock these rows
            if (results.isNotEmpty()) {
                val ids = results.map { it[COL_ID] as String }
                val placeholders = ids.joinToString(",") { "?" }
                val cv = ContentValues().apply {
                    put(COL_SYNC_STATUS, STATUS_PROCESSING)
                    put(COL_LAST_SYNC, now) // lease start
                }
                db.update(TABLE_EVENTS, cv, "$COL_ID IN ($placeholders)", ids.toTypedArray())
            }
            
            db.setTransactionSuccessful()
            results
        } catch (e: Exception) {
            Log.e(TAG, "PENDING_LOCK_FAILED error=${e.javaClass.simpleName}")
            emptyList()
        } finally {
            db.endTransaction()
        }
    }

    // ─── Task 6 part A: local matching ────────────────────────────────────────

    /**
     * Parsed rows of THIS owner (business + uid) whose match is not decided yet, or a
     * RETRY row whose wait is over. Oldest payment first, bounded by [limit]. Bounded in
     * total too: rows from before v9 are `legacy`, and every row is decided within 2 checks.
     */
    fun getRowsToMatch(businessId: String, authUid: String, nowMs: Long, limit: Int): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        return try {
            val cursor = readableDatabase.query(
                TABLE_EVENTS,
                arrayOf(
                    COL_ID, COL_PROVIDER, COL_AMOUNT, COL_SENDER, COL_TXN_ID,
                    COL_SOURCE_TIME, COL_BANK_TIME, COL_MATCH_ATTEMPTS,
                    COL_CAPTURE_ELAPSED, COL_CAPTURE_BOOT,
                ),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_STATUS = ? AND " +
                    "($COL_MATCH_STATUS IS NULL OR ($COL_MATCH_STATUS = ? AND ($COL_MATCH_NEXT_AT IS NULL OR $COL_MATCH_NEXT_AT <= ?)))",
                arrayOf(
                    businessId,
                    authUid,
                    NativePaymentParser.ParseStatus.PARSED.name,
                    MATCH_RETRY,
                    nowMs.toString(),
                ),
                null, null,
                "$COL_SOURCE_TIME ASC",
                limit.toString()
            )
            cursorToMapList(cursor)
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_ROWS_QUERY_FAILED error=${e.javaClass.simpleName}")
            emptyList()
        }
    }

    /** Earliest re-check time (phone ms) of this owner's RETRY rows, or null when none wait. */
    fun nextRetryAt(businessId: String, authUid: String): Long? {
        if (businessId.isBlank() || authUid.isBlank()) return null
        return try {
            readableDatabase.rawQuery(
                "SELECT MIN($COL_MATCH_NEXT_AT) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND " +
                    "$COL_AUTH_UID = ? AND $COL_MATCH_STATUS = ?",
                arrayOf(businessId, authUid, MATCH_RETRY)
            ).use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_NEXT_RETRY_QUERY_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /**
     * Part B1: ONE_TAP / LAST_FOUR rows not yet published (or whose RETRY time has come),
     * oldest payment first. Bounded by [limit].
     */
    fun getRowsToPublish(businessId: String, authUid: String, nowMs: Long, limit: Int): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        return try {
            val cursor = readableDatabase.query(
                TABLE_EVENTS,
                arrayOf(
                    COL_ID, COL_AMOUNT, COL_PROVIDER, COL_SENDER, COL_SENDER_ACCOUNT, COL_TXN_ID,
                    COL_MATCH_STATUS, COL_MATCH_CANDIDATES, COL_MATCH_PAID_AT, COL_OFFER_ATTEMPTS,
                    COL_SOURCE_TIME,
                ),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_MATCH_STATUS IN (?, ?) AND " +
                    "($COL_OFFER_STATE IS NULL OR ($COL_OFFER_STATE = ? AND ($COL_OFFER_NEXT_AT IS NULL OR $COL_OFFER_NEXT_AT <= ?)))",
                arrayOf(businessId, authUid, MATCH_ONE_TAP, MATCH_LAST_FOUR, OFFER_RETRY, nowMs.toString()),
                null, null,
                "$COL_MATCH_PAID_AT ASC",
                limit.toString()
            )
            cursorToMapList(cursor)
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_ROWS_QUERY_FAILED error=${e.javaClass.simpleName}")
            emptyList()
        }
    }

    /**
     * Owner 2026-11-01 (§7l): rows this phone still has to match or publish (undecided, a
     * request recheck, or an unpublished / RETRY offer), captured in the last [sinceMs].
     * Count only — the caller never sees payment data.
     */
    fun countWaiting(businessId: String, authUid: String, sinceMs: Long): Int {
        if (businessId.isBlank() || authUid.isBlank()) return 0
        return try {
            readableDatabase.rawQuery(
                "SELECT COUNT(*) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND " +
                    "$COL_STATUS = ? AND $COL_SOURCE_TIME >= ? AND (" +
                    "$COL_MATCH_STATUS IS NULL OR $COL_MATCH_STATUS = ? OR " +
                    "($COL_MATCH_STATUS IN (?, ?) AND ($COL_OFFER_STATE IS NULL OR $COL_OFFER_STATE = ?)))",
                arrayOf(
                    businessId, authUid, NativePaymentParser.ParseStatus.PARSED.name, sinceMs.toString(),
                    MATCH_RETRY, MATCH_ONE_TAP, MATCH_LAST_FOUR, OFFER_RETRY,
                )
            ).use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }
        } catch (e: Exception) {
            Log.e(TAG, "WAITING_COUNT_FAILED error=${e.javaClass.simpleName}")
            0
        }
    }

    /** Rows captured since [sinceMs] that ended for the owner to review (no request could take them). */
    fun countEndedForReview(businessId: String, authUid: String, sinceMs: Long): Int {
        if (businessId.isBlank() || authUid.isBlank()) return 0
        return try {
            readableDatabase.rawQuery(
                "SELECT COUNT(*) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND " +
                    "$COL_SOURCE_TIME >= ? AND ($COL_MATCH_STATUS IN (?, ?, ?) OR " +
                    "$COL_OFFER_STATE IN (?, ?, ?, ?, ?, ?, ?, ?))",
                arrayOf(
                    businessId, authUid, sinceMs.toString(), MATCH_LATE, MATCH_CONFLICT, MATCH_SUSPECT,
                    OFFER_LATE, OFFER_REVIEW, OFFER_NOT_MINE, OFFER_WRONG_DIGITS, OFFER_DENIED, OFFER_FAILED,
                    OFFER_OVERFLOW, OFFER_NO_CODE,
                )
            ).use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }
        } catch (e: Exception) {
            Log.e(TAG, "REVIEW_COUNT_FAILED error=${e.javaClass.simpleName}")
            0
        }
    }

    /**
     * Owner 2026-11-01 (§7l): the network is back (or a request arrived) — do not sit out an
     * old backoff. RETRY publishes become due now; [alsoMatch] makes request rechecks due too.
     */
    fun expediteRetries(businessId: String, authUid: String, nowMs: Long, alsoMatch: Boolean): Int {
        if (businessId.isBlank() || authUid.isBlank()) return 0
        return try {
            val db = writableDatabase
            var changed = db.update(
                TABLE_EVENTS,
                ContentValues().apply { put(COL_OFFER_NEXT_AT, nowMs) },
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_OFFER_STATE = ? AND $COL_OFFER_NEXT_AT > ?",
                arrayOf(businessId, authUid, OFFER_RETRY, nowMs.toString())
            )
            if (alsoMatch) {
                changed += db.update(
                    TABLE_EVENTS,
                    ContentValues().apply { put(COL_MATCH_NEXT_AT, nowMs) },
                    "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_MATCH_STATUS = ? AND $COL_MATCH_NEXT_AT > ?",
                    arrayOf(businessId, authUid, MATCH_RETRY, nowMs.toString())
                )
            }
            changed
        } catch (e: Exception) {
            Log.e(TAG, "EXPEDITE_FAILED error=${e.javaClass.simpleName}")
            0
        }
    }

    /**
     * Owner 2026-11-03 (part 2, issue 1 / O91): published OPEN offers captured since [sinceMs]
     * (newest first, bounded) — a request made a moment later may still be added to them.
     */
    fun getOpenOfferRows(businessId: String, authUid: String, sinceMs: Long, limit: Int): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        return try {
            val cursor = readableDatabase.query(
                TABLE_EVENTS,
                arrayOf(
                    COL_ID, COL_OFFER_ID, COL_AMOUNT, COL_PROVIDER, COL_MATCH_PAID_AT,
                    COL_MATCH_CANDIDATES, COL_SOURCE_TIME,
                ),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_OFFER_STATE = ? AND " +
                    "$COL_OFFER_ID IS NOT NULL AND $COL_SOURCE_TIME >= ?",
                arrayOf(businessId, authUid, OFFER_OPEN, sinceMs.toString()),
                null, null,
                "$COL_SOURCE_TIME DESC",
                limit.toString()
            )
            cursorToMapList(cursor)
        } catch (e: Exception) {
            Log.e(TAG, "OPEN_OFFER_ROWS_QUERY_FAILED error=${e.javaClass.simpleName}")
            emptyList()
        }
    }

    /** Latest arrival (phone ms) of a row whose offer is published and OPEN, or null. */
    fun latestOpenOfferArrival(businessId: String, authUid: String): Long? {
        if (businessId.isBlank() || authUid.isBlank()) return null
        return try {
            readableDatabase.rawQuery(
                "SELECT MAX($COL_SOURCE_TIME) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND " +
                    "$COL_AUTH_UID = ? AND $COL_OFFER_STATE = ?",
                arrayOf(businessId, authUid, OFFER_OPEN)
            ).use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
        } catch (e: Exception) {
            Log.e(TAG, "OPEN_OFFER_ARRIVAL_QUERY_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /** O91: a request was added to this row's open offer (server already has it). */
    fun saveOfferCandidates(id: String, encodedCandidates: String): Boolean {
        return try {
            writableDatabase.update(
                TABLE_EVENTS,
                ContentValues().apply { put(COL_MATCH_CANDIDATES, encodedCandidates) },
                "$COL_ID = ? AND $COL_OFFER_STATE = ?",
                arrayOf(id, OFFER_OPEN)
            ) == 1
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_CANDIDATES_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /**
     * §7t: the server state of an OPEN offer as the owner phone last read it — CLAIMED (with the
     * employee uid), REVIEW, NOT_MINE (§8a), EXPIRED or WRONG_DIGITS (§8a). Only an OPEN row
     * changes (one statement, race-safe with O91 appends); true = this call changed it.
     */
    fun saveOfferStatus(id: String, state: String, claimedBy: String?): Boolean {
        if (state != OFFER_CLAIMED && state != OFFER_REVIEW && state != OFFER_NOT_MINE &&
            state != OFFER_EXPIRED && state != OFFER_WRONG_DIGITS
        ) return false
        return try {
            writableDatabase.update(
                TABLE_EVENTS,
                ContentValues().apply {
                    put(COL_OFFER_STATE, state)
                    if (claimedBy != null) put(COL_OFFER_CLAIMED_BY, claimedBy)
                },
                "$COL_ID = ? AND $COL_OFFER_STATE = ?",
                arrayOf(id, OFFER_OPEN)
            ) == 1
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_STATUS_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /**
     * §7t E6: true while a parsed payment captured since [sinceMs] is still undecided — new
     * work that must not wait behind O91 appends or owner-screen status reads. Fails open
     * (false) so an error never blocks those forever; they are best-effort.
     */
    fun hasUndecided(businessId: String, authUid: String, sinceMs: Long): Boolean {
        if (businessId.isBlank() || authUid.isBlank()) return false
        return try {
            readableDatabase.rawQuery(
                "SELECT 1 FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND " +
                    "$COL_STATUS = ? AND $COL_SOURCE_TIME >= ? AND $COL_MATCH_STATUS IS NULL LIMIT 1",
                arrayOf(businessId, authUid, NativePaymentParser.ParseStatus.PARSED.name, sinceMs.toString())
            ).use { c -> c.moveToFirst() }
        } catch (e: Exception) {
            Log.e(TAG, "UNDECIDED_QUERY_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** O91: the server says this OPEN offer is claimed (final) — it is not checked again. */
    fun markOfferClaimed(id: String, claimedBy: String? = null): Boolean {
        val state = OFFER_CLAIMED
        return try {
            writableDatabase.update(
                TABLE_EVENTS,
                ContentValues().apply {
                    put(COL_OFFER_STATE, state)
                    if (claimedBy != null) put(COL_OFFER_CLAIMED_BY, claimedBy)
                },
                "$COL_ID = ? AND $COL_OFFER_STATE = ?",
                arrayOf(id, OFFER_OPEN)
            ) == 1
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_FINAL_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** Latest arrival (phone ms) of a row still waiting for its request, or null. */
    fun latestRecheckArrival(businessId: String, authUid: String): Long? {
        if (businessId.isBlank() || authUid.isBlank()) return null
        return try {
            readableDatabase.rawQuery(
                "SELECT MAX($COL_SOURCE_TIME) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND " +
                    "$COL_AUTH_UID = ? AND $COL_MATCH_STATUS = ?",
                arrayOf(businessId, authUid, MATCH_RETRY)
            ).use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
        } catch (e: Exception) {
            Log.e(TAG, "RECHECK_ARRIVAL_QUERY_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /** Earliest phone time a RETRY publish is due, or null. */
    fun nextOfferRetryAt(businessId: String, authUid: String): Long? {
        if (businessId.isBlank() || authUid.isBlank()) return null
        return try {
            readableDatabase.rawQuery(
                "SELECT MIN($COL_OFFER_NEXT_AT) FROM $TABLE_EVENTS WHERE $COL_BUSINESS_ID = ? AND " +
                    "$COL_AUTH_UID = ? AND $COL_OFFER_STATE = ?",
                arrayOf(businessId, authUid, OFFER_RETRY)
            ).use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_NEXT_RETRY_QUERY_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /**
     * Stores one publish result. Only a row not yet published (or in RETRY) is changed, so a
     * late result of an overlapping run can never overwrite a final state. Returns true if saved.
     */
    fun saveOfferResult(
        id: String,
        offerId: String?,
        state: String,
        attempts: Int,
        nextAtMs: Long?,
        claimedBy: String? = null, // §7t: employee uid when already claimed
    ): Boolean {
        return try {
            val cv = ContentValues().apply {
                put(COL_OFFER_ID, offerId)
                put(COL_OFFER_STATE, state)
                put(COL_OFFER_ATTEMPTS, attempts)
                put(COL_OFFER_NEXT_AT, nextAtMs)
                if (claimedBy != null) put(COL_OFFER_CLAIMED_BY, claimedBy)
            }
            writableDatabase.update(
                TABLE_EVENTS, cv,
                "$COL_ID = ? AND ($COL_OFFER_STATE IS NULL OR $COL_OFFER_STATE = ?)",
                arrayOf(id, OFFER_RETRY)
            ) == 1
        } catch (e: Exception) {
            Log.e(TAG, "OFFER_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** Request ids already given to a local payment of this owner (one request = one payment). */
    fun getTakenRequestIds(businessId: String, authUid: String, sinceCreatedMs: Long): Set<String> {
        if (businessId.isBlank() || authUid.isBlank()) return emptySet()
        return try {
            readableDatabase.query(
                true,
                TABLE_EVENTS,
                arrayOf(COL_MATCH_REQUEST_ID),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_MATCH_REQUEST_ID IS NOT NULL AND $COL_CREATED_AT >= ?",
                arrayOf(businessId, authUid, sinceCreatedMs.toString()),
                null, null, null,
                "500"
            ).use { c ->
                val ids = HashSet<String>()
                while (c.moveToNext()) c.getString(0)?.let { ids.add(it) }
                ids
            }
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_TAKEN_QUERY_FAILED error=${e.javaClass.simpleName}")
            // Fail closed: the caller must not match without knowing what is taken.
            throw e
        }
    }

    /**
     * "amount|bank" keys ([PaymentMatcher.offerKey]) of payments offered (ONE_TAP or LAST_FOUR)
     * since [sinceCreatedMs] and still only on this phone ([PaymentMatcher.isLocalOnlyOffer]):
     * a new same-amount payment must not be ONE_TAP then. Published ones: OfferPlanner decides.
     */
    fun getRecentOfferKeys(businessId: String, authUid: String, sinceCreatedMs: Long): Set<String> {
        if (businessId.isBlank() || authUid.isBlank()) return emptySet()
        return try {
            readableDatabase.query(
                true,
                TABLE_EVENTS,
                arrayOf(COL_AMOUNT, COL_PROVIDER, COL_OFFER_STATE),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_MATCH_STATUS IN (?, ?) AND $COL_CREATED_AT >= ?",
                arrayOf(businessId, authUid, MATCH_ONE_TAP, MATCH_LAST_FOUR, sinceCreatedMs.toString()),
                null, null, null,
                "200"
            ).use { c ->
                val keys = HashSet<String>()
                while (c.moveToNext()) {
                    if (c.isNull(0)) continue
                    if (!PaymentMatcher.isLocalOnlyOffer(c.getString(2))) continue
                    val bank = PaymentMatcher.bankForProvider(c.getString(1)) ?: continue
                    keys.add(PaymentMatcher.offerKey(c.getLong(0), bank))
                }
                keys
            }
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_OFFER_KEYS_QUERY_FAILED error=${e.javaClass.simpleName}")
            // Fail closed, like getTakenRequestIds: no ONE_TAP without knowing earlier offers.
            throw e
        }
    }

    /**
     * Q3: turns earlier, unconfirmed ONE_TAP rows whose amount + bank is in [offeredKeys]
     * into LAST_FOUR (request link cleared: the 4 digits decide now). Rows in [excludeIds]
     * (this run) are untouched. Returns the number changed. Throws on failure so the caller
     * offers nothing new (fail closed).
     */
    fun downgradeOneTapOffers(
        businessId: String,
        authUid: String,
        offeredKeys: Set<String>,
        excludeIds: Set<String>,
        sinceCreatedMs: Long,
    ): Int {
        if (businessId.isBlank() || authUid.isBlank() || offeredKeys.isEmpty()) return 0
        val db = writableDatabase
        db.beginTransaction()
        try {
            // Only rows not yet published: a published offer is downgraded on the server by
            // OfferPlanner (Q3), only while its request is still pending (owner 2026-10-30).
            val earlier = db.query(
                TABLE_EVENTS,
                arrayOf(COL_ID, COL_AMOUNT, COL_PROVIDER, COL_OFFER_STATE),
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_MATCH_STATUS = ? AND $COL_CREATED_AT >= ?",
                arrayOf(businessId, authUid, MATCH_ONE_TAP, sinceCreatedMs.toString()),
                null, null, null, "200"
            ).use { c ->
                val list = ArrayList<PaymentMatcher.EarlierOffer>()
                while (c.moveToNext()) {
                    val id = c.getString(0) ?: continue
                    if (c.isNull(1)) continue
                    if (!PaymentMatcher.isLocalOnlyOffer(c.getString(3))) continue
                    val bank = PaymentMatcher.bankForProvider(c.getString(2)) ?: continue
                    list += PaymentMatcher.EarlierOffer(id, PaymentMatcher.offerKey(c.getLong(1), bank))
                }
                list
            }
            var changed = 0
            for (id in PaymentMatcher.oneTapToDowngrade(earlier, offeredKeys, excludeIds)) {
                val cv = ContentValues().apply {
                    put(COL_MATCH_STATUS, MATCH_LAST_FOUR)
                    putNull(COL_MATCH_REQUEST_ID)
                    putNull(COL_MATCH_EMPLOYEE_ID)
                }
                changed += db.update(
                    TABLE_EVENTS, cv,
                    "$COL_ID = ? AND $COL_MATCH_STATUS = ? AND ($COL_OFFER_STATE IS NULL OR $COL_OFFER_STATE = ?)",
                    arrayOf(id, MATCH_ONE_TAP, OFFER_RETRY)
                )
            }
            db.setTransactionSuccessful()
            return changed
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_ONE_TAP_DOWNGRADE_FAILED error=${e.javaClass.simpleName}")
            throw e
        } finally {
            db.endTransaction()
        }
    }

    /**
     * Stores one match decision. Returns false (nothing written) when another run already
     * decided this row, or when [requestId] was meanwhile given to a different payment —
     * so two overlapping runs can never give one request to two payments.
     */
    fun saveMatchDecision(
        id: String,
        status: String,
        requestId: String?,
        employeeId: String?,
        attempts: Int,
        nextAtMs: Long?,
        candidates: String? = null,
        paidAtMs: Long? = null,
    ): Boolean {
        val db = writableDatabase
        db.beginTransaction()
        return try {
            if (requestId != null) {
                val takenElsewhere = db.query(
                    TABLE_EVENTS, arrayOf(COL_ID),
                    "$COL_MATCH_REQUEST_ID = ? AND $COL_ID != ?",
                    arrayOf(requestId, id),
                    null, null, null, "1"
                ).use { it.moveToFirst() }
                if (takenElsewhere) {
                    Log.w(TAG, "MATCH_REQUEST_ALREADY_TAKEN")
                    return false
                }
            }
            val cv = ContentValues().apply {
                put(COL_MATCH_STATUS, status)
                put(COL_MATCH_REQUEST_ID, requestId)
                put(COL_MATCH_EMPLOYEE_ID, employeeId)
                put(COL_MATCH_ATTEMPTS, attempts)
                put(COL_MATCH_NEXT_AT, nextAtMs)
                put(COL_MATCH_CANDIDATES, candidates)
                put(COL_MATCH_PAID_AT, paidAtMs)
            }
            val updated = db.update(
                TABLE_EVENTS, cv,
                "$COL_ID = ? AND ($COL_MATCH_STATUS IS NULL OR $COL_MATCH_STATUS = ?)",
                arrayOf(id, MATCH_RETRY)
            )
            db.setTransactionSuccessful()
            updated == 1
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_SAVE_FAILED error=${e.javaClass.simpleName}")
            false
        } finally {
            db.endTransaction()
        }
    }

    /**
     * §7u (owner 2026-11-04): the owner skips a payment that is still being checked: it leaves
     * matching at once and shows as "ያልተጋራ". ONE statement, scoped to this owner (Rule 18), only
     * when nothing was offered yet (offer_state NULL) and the match is undecided / retry / ended
     * without a request. A row already matched (one_tap / last_four), held for review (conflict /
     * suspect) or offered is never touched. The matcher's own save refuses a `skipped` row
     * ([saveMatchDecision] only writes NULL / retry), so no later run can overwrite this.
     * Nothing is deleted and the payment stays in every total. True = this call changed the row.
     */
    fun skipPaymentForOwner(businessId: String, authUid: String, id: String): Boolean {
        if (businessId.isBlank() || authUid.isBlank() || id.isBlank()) return false
        return try {
            writableDatabase.update(
                TABLE_EVENTS,
                ContentValues().apply {
                    put(COL_MATCH_STATUS, MATCH_SKIPPED)
                    putNull(COL_MATCH_NEXT_AT)
                },
                "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_ID = ? AND $COL_OFFER_STATE IS NULL AND " +
                    "($COL_MATCH_STATUS IS NULL OR $COL_MATCH_STATUS IN (?, ?, ?, ?))",
                arrayOf(businessId, authUid, id, MATCH_RETRY, MATCH_NONE, MATCH_LATE, MATCH_INELIGIBLE)
            ) == 1
        } catch (e: Exception) {
            Log.e(TAG, "SKIP_PAYMENT_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /** O104: what [Stop] did to the row. [wire] goes to Dart. */
    enum class OwnerSkipResult(val wire: String) {
        SKIPPED("skipped"),
        SUSPECT("suspect"),
        NEED_CLOCK("need_clock"),
        REFUSED("refused"),
    }

    /**
     * O104 (owner 2026-11-27): [Stop] with a bank-time guard. Same rows and owner scope as
     * [skipPaymentForOwner]. A row the matcher already judged on time (retry / none / late) is
     * skipped as before. A row whose time was never judged (match NULL, or `ineligible`, which the
     * matcher ends before any time check) is judged here first with the same rule
     * ([BankEventTime.localTimeVerdict], no network; [offsetMs] null = no trusted clock):
     * KNOWN → skipped · SUSPECT → `suspect` (owner review, not income — as the matcher does) ·
     * UNKNOWN → nothing changes. Read, verdict and update run in ONE transaction and the update
     * re-checks the status it read, so a matcher run cannot slip in between. Never deletes.
     */
    fun skipPaymentForOwnerChecked(
        businessId: String,
        authUid: String,
        id: String,
        offsetMs: Long?,
        phoneNowMs: Long,
        elapsedNowMs: Long,
        bootNow: Long?,
    ): OwnerSkipResult {
        if (businessId.isBlank() || authUid.isBlank() || id.isBlank()) return OwnerSkipResult.REFUSED
        val db = writableDatabase
        db.beginTransaction()
        return try {
            val scope = "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_ID = ? AND $COL_OFFER_STATE IS NULL"
            class Snapshot(
                val status: String?,
                val provider: String?,
                val arrival: Long?,
                val bankTime: Long?,
                val captureElapsed: Long?,
                val captureBoot: Long?,
            )
            val row = db.query(
                TABLE_EVENTS,
                arrayOf(COL_MATCH_STATUS, COL_PROVIDER, COL_SOURCE_TIME, COL_BANK_TIME, COL_CAPTURE_ELAPSED, COL_CAPTURE_BOOT),
                scope,
                arrayOf(businessId, authUid, id),
                null, null, null, "1"
            ).use { c ->
                if (!c.moveToFirst()) {
                    null
                } else {
                    fun longOrNull(i: Int): Long? = if (c.isNull(i)) null else c.getLong(i)
                    Snapshot(
                        status = if (c.isNull(0)) null else c.getString(0),
                        provider = if (c.isNull(1)) null else c.getString(1),
                        arrival = longOrNull(2),
                        bankTime = longOrNull(3),
                        captureElapsed = longOrNull(4),
                        captureBoot = longOrNull(5),
                    )
                }
            }
            val result = if (row == null) {
                OwnerSkipResult.REFUSED
            } else when (row.status) {
                MATCH_RETRY, MATCH_NONE, MATCH_LATE ->
                    if (moveMatchStatus(db, scope, businessId, authUid, id, row.status, MATCH_SKIPPED)) {
                        OwnerSkipResult.SKIPPED
                    } else {
                        OwnerSkipResult.REFUSED
                    }
                null, MATCH_INELIGIBLE -> {
                    val verdict = BankEventTime.localTimeVerdict(
                        offsetMs = offsetMs,
                        arrivalPhoneMs = row.arrival,
                        captureElapsedMs = row.captureElapsed,
                        captureBoot = row.captureBoot,
                        phoneNowMs = phoneNowMs,
                        elapsedNowMs = elapsedNowMs,
                        bootNow = bootNow,
                        bankTimeMs = row.bankTime,
                        bank = PaymentMatcher.bankForProvider(row.provider) ?: "",
                    )
                    when (verdict) {
                        BankEventTime.LocalTimeVerdict.KNOWN ->
                            if (moveMatchStatus(db, scope, businessId, authUid, id, row.status, MATCH_SKIPPED)) {
                                OwnerSkipResult.SKIPPED
                            } else {
                                OwnerSkipResult.REFUSED
                            }
                        BankEventTime.LocalTimeVerdict.SUSPECT ->
                            if (moveMatchStatus(db, scope, businessId, authUid, id, row.status, MATCH_SUSPECT)) {
                                OwnerSkipResult.SUSPECT
                            } else {
                                OwnerSkipResult.REFUSED
                            }
                        BankEventTime.LocalTimeVerdict.UNKNOWN -> OwnerSkipResult.NEED_CLOCK
                    }
                }
                else -> OwnerSkipResult.REFUSED
            }
            db.setTransactionSuccessful()
            result
        } catch (e: Exception) {
            Log.e(TAG, "SKIP_PAYMENT_CHECKED_FAILED error=${e.javaClass.simpleName}")
            OwnerSkipResult.REFUSED
        } finally {
            db.endTransaction()
        }
    }

    /** O104: one row from exactly [from] (NULL-safe) to [to]; true = this call changed it. */
    private fun moveMatchStatus(
        db: SQLiteDatabase,
        scope: String,
        businessId: String,
        authUid: String,
        id: String,
        from: String?,
        to: String,
    ): Boolean {
        val statusClause = if (from == null) "$COL_MATCH_STATUS IS NULL" else "$COL_MATCH_STATUS = ?"
        return db.update(
            TABLE_EVENTS,
            ContentValues().apply {
                put(COL_MATCH_STATUS, to)
                putNull(COL_MATCH_NEXT_AT)
            },
            "$scope AND $statusClause",
            listOfNotNull(businessId, authUid, id, from).toTypedArray()
        ) == 1
    }

    /**
     * Returns to PENDING only the given rows (the ones a single worker run locked) that
     * are still PROCESSING. Rows already marked synced / failed / pending are untouched,
     * and rows locked by any other run are never released by this run.
     * Called whenever a run ends (success, retry, error or cancellation). Never deletes.
     *
     * The former wipeAllData() was removed on purpose: no Firebase / auth / rules error
     * may delete unsent payments. Any future logout cleanup must be a separate,
     * explicit, owner-approved flow.
     */
    fun releaseProcessingLocks(ids: Collection<String>): Int {
        if (ids.isEmpty()) return 0
        val db = writableDatabase
        db.beginTransaction()
        var released = 0
        try {
            val cv = ContentValues().apply {
                put(COL_SYNC_STATUS, STATUS_PENDING)
            }
            // Stay far below SQLite's bound-variable limit (999 on older Android).
            for (chunk in ids.chunked(400)) {
                val placeholders = chunk.joinToString(",") { "?" }
                released += db.update(
                    TABLE_EVENTS,
                    cv,
                    "$COL_SYNC_STATUS = ? AND $COL_ID IN ($placeholders)",
                    (listOf(STATUS_PROCESSING) + chunk).toTypedArray()
                )
            }
            db.setTransactionSuccessful()
            if (released > 0) Log.d(TAG, "PROCESSING_LOCKS_RELEASED count=$released")
        } catch (e: Exception) {
            Log.e(TAG, "PROCESSING_LOCK_RELEASE_FAILED error=${e.javaClass.simpleName}")
            released = 0
        } finally {
            db.endTransaction()
        }
        return released
    }

    /**
     * @deprecated Returns ALL rows with no business_id / auth_uid filter and no LIMIT
     * (violates Rule 18 and Rule 9). Do not add new callers — use [getIncomingForOwner].
     * Kept (not deleted) per AGENTS.md rule 4; removal needs the owner's approval.
     */
    @Deprecated("No business isolation, no LIMIT. Use getIncomingForOwner")
    fun getAllForDisplay(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(COL_ID, COL_PROVIDER, COL_STATUS, COL_AMOUNT, COL_SENDER,
                COL_TXN_ID, COL_BALANCE, COL_SOURCE_TIME, COL_CREATED_AT,
                COL_SYNC_STATUS, COL_SYNCED_AT),
            null, null, null, null,
            "$COL_CREATED_AT DESC",
        )
        return cursorToMapList(cursor)
    }

    // ─── Owner ledger (local-first, zero Firestore cost) ─────────────────────

    /**
     * SQL fragment: a row counts as owner INCOMING income only when the amount is
     * positive AND it is not a permanent PARSE failure (unparseable / outgoing "sent" SMS).
     * A row that parsed fine but was later rejected by sync is still real income, so a
     * dead_letter caused by sync (different dead_reason) is NOT excluded.
     */
    private val incomingOnlyClause: String
        get() = "$COL_AMOUNT IS NOT NULL AND $COL_AMOUNT > 0 AND " +
            "NOT ($COL_SYNC_STATUS = '$STATUS_DEAD_LETTER' AND $COL_DEAD_REASON = 'Permanent parse failure')"

    private val ownerIncomingColumns = arrayOf(
        COL_ID, COL_PROVIDER, COL_AMOUNT, COL_SENDER, COL_SENDER_ACCOUNT, COL_TXN_ID,
        COL_SOURCE_TIME, COL_CREATED_AT, COL_SYNC_STATUS,
        // Part C (owner D5b): the owner screen shows the real Task 6 state.
        COL_MATCH_STATUS, COL_OFFER_STATE,
        // §7t: which employee(s) it was offered to / who confirmed it (names on screen).
        COL_MATCH_CANDIDATES, COL_OFFER_CLAIMED_BY,
    )

    /**
     * Incoming payments captured on THIS phone for ONE business + ONE auth user (Rule 18).
     * Bounded by LIMIT (Rule 9). No raw SMS is selected (Rule 11).
     */
    fun getIncomingForOwner(businessId: String, authUid: String, limit: Int = 50): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        val safeLimit = limit.coerceIn(1, 200)
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            ownerIncomingColumns,
            "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $incomingOnlyClause",
            arrayOf(businessId, authUid),
            null, null,
            "$COL_CREATED_AT DESC",
            safeLimit.toString()
        )
        return cursorToMapList(cursor)
    }

    /**
     * Retention R3: same scope, incoming predicate and [fromMs, toMs) clock as
     * getOwnerTotals. An id breaks ties between rows captured in the same ms.
     * Read one extra row to distinguish a full last page from a next page.
     */
    fun getOwnerIncomingRange(
        businessId: String,
        authUid: String,
        fromMs: Long,
        toMs: Long,
        limit: Int,
        cursorCreatedAt: Long?,
        cursorId: String?,
    ): List<Map<String, Any?>> {
        require(businessId.isNotBlank() && authUid.isNotBlank() && fromMs < toMs)
        require((cursorCreatedAt == null && cursorId == null) ||
            (cursorCreatedAt != null && cursorCreatedAt >= fromMs &&
                cursorCreatedAt < toMs && !cursorId.isNullOrBlank()))
        val args = mutableListOf(businessId, authUid, fromMs.toString(), toMs.toString())
        var where = "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? " +
            "AND $COL_CREATED_AT >= ? AND $COL_CREATED_AT < ? AND $incomingOnlyClause"
        if (cursorCreatedAt != null && cursorId != null) {
            where += " AND ($COL_CREATED_AT < ? OR ($COL_CREATED_AT = ? AND $COL_ID < ?))"
            args.add(cursorCreatedAt.toString())
            args.add(cursorCreatedAt.toString())
            args.add(cursorId)
        }
        val cursor = readableDatabase.query(
            TABLE_EVENTS, ownerIncomingColumns, where, args.toTypedArray(), null, null,
            "$COL_CREATED_AT DESC, $COL_ID DESC", (limit.coerceIn(1, 15) + 1).toString()
        )
        return cursorToMapList(cursor)
    }

    /**
     * Count and SUM(amount_minor) of incoming payments captured in [fromMs, toMs), per
     * Task 6 state (match_status, offer_state) and `young` (captured within the last
     * [PaymentMatcher.GRACE_BEFORE_REQUEST_MS]: a request made now may still take it, O91).
     * Dart (OwnerLocalLedgerService.ownerStateOf) turns each group into one owner state.
     * Money stays integer minor units (Rule 5). Bounded: few state pairs × 2, LIMIT 100.
     */
    fun getOwnerTotals(businessId: String, authUid: String, fromMs: Long, toMs: Long): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        val youngSince = System.currentTimeMillis() - PaymentMatcher.GRACE_BEFORE_REQUEST_MS
        val db = readableDatabase
        val cursor = db.rawQuery(
            "SELECT $COL_MATCH_STATUS AS match_status, $COL_OFFER_STATE AS offer_state, " +
                "CASE WHEN $COL_CREATED_AT >= ? THEN 1 ELSE 0 END AS young, COUNT(*) AS item_count, " +
                "MIN($COL_CREATED_AT) AS earliest_capture_ms, " +
                "COALESCE(SUM($COL_AMOUNT), 0) AS sum_minor " +
                "FROM $TABLE_EVENTS " +
                "WHERE $COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? " +
                "AND $COL_CREATED_AT >= ? AND $COL_CREATED_AT < ? AND $incomingOnlyClause " +
                "GROUP BY match_status, offer_state, young LIMIT 100",
            arrayOf(youngSince.toString(), businessId, authUid, fromMs.toString(), toMs.toString())
        )
        return cursorToMapList(cursor)
    }

    /**
     * O19 / G1: `failed` rows of ONE business + ONE auth user only (Rule 18), newest
     * first, bounded by LIMIT (Rule 9). Blank scope -> empty list; there is no global
     * fallback. Read-only: rows are never changed here.
     */
    fun getFailedEventsForOwner(businessId: String, authUid: String, limit: Int): List<Map<String, Any?>> {
        if (businessId.isBlank() || authUid.isBlank()) return emptyList()
        val safeLimit = limit.coerceIn(1, 200)
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(
                COL_ID, COL_BUSINESS_ID, COL_PROVIDER, COL_AMOUNT, COL_SENDER,
                COL_TXN_ID, COL_CREATED_AT, COL_SYNC_ATTEMPTS, COL_DEAD_REASON
            ),
            "$COL_BUSINESS_ID = ? AND $COL_AUTH_UID = ? AND $COL_SYNC_STATUS = ?",
            arrayOf(businessId, authUid, STATUS_FAILED),
            null, null,
            "$COL_CREATED_AT DESC",
            safeLimit.toString()
        )
        return cursorToMapList(cursor)
    }

    fun markSynced(id: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val cv = ContentValues().apply {
                put(COL_SYNC_STATUS, STATUS_SYNCED)
                put(COL_SYNCED_AT, System.currentTimeMillis())
            }
            db.update(TABLE_EVENTS, cv, "$COL_ID = ?", arrayOf(id))
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENT_MARKED_SYNCED")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to mark synced", e)
        } finally {
            db.endTransaction()
        }
    }

    fun setPending(id: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val cv = ContentValues().apply {
                put(COL_SYNC_STATUS, STATUS_PENDING)
            }
            db.update(TABLE_EVENTS, cv, "$COL_ID = ?", arrayOf(id))
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENT_SET_PENDING")
        } catch (e: Exception) {
            Log.e(TAG, "EVENT_SET_PENDING_FAILED error=${e.javaClass.simpleName}")
        } finally {
            db.endTransaction()
        }
    }

    fun incrementSyncAttempt(id: String, permanentErrorReason: String? = null) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (permanentErrorReason != null) {
                db.execSQL("""
                    UPDATE $TABLE_EVENTS
                    SET $COL_SYNC_STATUS = 'dead_letter',
                        $COL_DEAD_REASON = ?,
                        $COL_SYNC_ATTEMPTS = $COL_SYNC_ATTEMPTS + 1,
                        $COL_LAST_SYNC = ${System.currentTimeMillis()}
                    WHERE $COL_ID = ?
                """.trimIndent(), arrayOf(permanentErrorReason, id))
            } else {
                db.execSQL("""
                    UPDATE $TABLE_EVENTS
                    SET $COL_SYNC_STATUS = CASE 
                            WHEN $COL_SYNC_ATTEMPTS >= 5 THEN 'failed' 
                            ELSE 'pending' 
                        END,
                        $COL_SYNC_ATTEMPTS = $COL_SYNC_ATTEMPTS + 1,
                        $COL_LAST_SYNC = ${System.currentTimeMillis()}
                    WHERE $COL_ID = ?
                """.trimIndent(), arrayOf(id))
            }
            db.setTransactionSuccessful()
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to increment sync attempt", e)
        } finally {
            db.endTransaction()
        }
    }
    
    /**
     * Marks one row `failed` with a fixed, non-identifying reason code. Used when retrying
     * cannot help (malformed document / invalid document path). The row stays on the
     * phone and remains visible to the owner. Never deletes.
     */
    fun markSyncFailed(id: String, reason: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.execSQL(
                "UPDATE $TABLE_EVENTS SET $COL_SYNC_STATUS = ?, $COL_DEAD_REASON = ?, " +
                    "$COL_SYNC_ATTEMPTS = $COL_SYNC_ATTEMPTS + 1, $COL_LAST_SYNC = ? WHERE $COL_ID = ?",
                arrayOf<Any>(STATUS_FAILED, reason, System.currentTimeMillis(), id)
            )
            db.setTransactionSuccessful()
            Log.w(TAG, "EVENT_MARKED_SYNC_FAILED reason=$reason")
        } catch (e: Exception) {
            Log.e(TAG, "EVENT_MARK_SYNC_FAILED_FAILED error=${e.javaClass.simpleName}")
        } finally {
            db.endTransaction()
        }
    }

    fun deleteEvent(id: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete(TABLE_EVENTS, "$COL_ID = ?", arrayOf(id))
            db.setTransactionSuccessful()
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to delete event", e)
        } finally {
            db.endTransaction()
        }
    }

    /**
     * Retention R1 (RDP-41 / RDP-44, owner 2026-11-24): really deletes at most [limit] payment
     * rows captured before [cutoffMs] (created_at) — every state, shared or not, oldest first.
     * [otherBusinesses] = false: rows of [businessId] only. true: rows of every OTHER shop on
     * this phone (D-R2). A row a live run holds (processing lease not yet over, RDP-37) is
     * left for a later pass. Dedup markers are kept on purpose: with them a deleted payment
     * can never be stored again (see [storeCapturedPayment]).
     *
     * Bounded (Rule 9) and one transaction per call. Background only — never the UI thread.
     * Returns the number of rows deleted, or -1 when nothing was deleted because of an error.
     */
    fun deleteExpiredBatch(
        businessId: String,
        cutoffMs: Long,
        otherBusinesses: Boolean,
        nowMs: Long,
        limit: Int,
    ): Int {
        if (businessId.isBlank() || cutoffMs <= 0L) return -1
        val safeLimit = limit.coerceIn(1, 400)
        val scope = if (otherBusinesses) {
            "($COL_BUSINESS_ID IS NULL OR $COL_BUSINESS_ID != ?)"
        } else {
            "$COL_BUSINESS_ID = ?"
        }
        var deleted = -1
        try {
            val db = writableDatabase
            db.beginTransaction()
            try {
                val eligibleIds = ArrayList<String>(safeLimit)
                db.query(
                    TABLE_EVENTS,
                    arrayOf(COL_ID, COL_CREATED_AT, COL_BANK_TIME),
                    "$scope AND $COL_CREATED_AT < ? AND ($COL_BANK_TIME IS NULL OR $COL_BANK_TIME < ?) " +
                        "AND ($COL_SYNC_STATUS IS NULL OR $COL_SYNC_STATUS != ? " +
                        "OR $COL_LAST_SYNC IS NULL OR $COL_LAST_SYNC < ?)",
                    arrayOf(
                        businessId,
                        cutoffMs.toString(),
                        cutoffMs.toString(),
                        STATUS_PROCESSING,
                        (nowMs - PROCESSING_LEASE_MS).toString(),
                    ),
                    null,
                    null,
                    "$COL_CREATED_AT ASC",
                    safeLimit.toString(),
                ).use { cursor ->
                    while (cursor.moveToNext()) {
                        val createdAt = if (cursor.isNull(1)) null else cursor.getLong(1)
                        val bankTime = if (cursor.isNull(2)) null else cursor.getLong(2)
                        if (RetentionPolicy.shouldDelete(createdAt, bankTime, cutoffMs)) {
                            val id = cursor.getString(0)
                            if (!id.isNullOrBlank()) eligibleIds += id
                        }
                    }
                }
                val count = if (eligibleIds.isEmpty()) {
                    0
                } else {
                    val placeholders = eligibleIds.joinToString(",") { "?" }
                    db.delete(TABLE_EVENTS, "$COL_ID IN ($placeholders)", eligibleIds.toTypedArray())
                }
                db.setTransactionSuccessful()
                deleted = count
            } finally {
                db.endTransaction()
            }
        } catch (e: Exception) {
            // Thrown before or at the commit: the transaction rolled back, nothing was deleted.
            Log.e(TAG, "RETENTION_DELETE_FAILED error=${e.javaClass.simpleName}")
            deleted = -1
        }
        return deleted
    }

    /** Retention R1 (RDP-45c): total payment rows on this phone, or -1 when unreadable. */
    fun countPaymentRows(): Long = try {
        readableDatabase.rawQuery("SELECT COUNT(*) FROM $TABLE_EVENTS", null)
            .use { if (it.moveToFirst()) it.getLong(0) else -1L }
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_COUNT_FAILED error=${e.javaClass.simpleName}")
        -1L
    }

    /**
     * Retention R1 (RDP-45a, PREMIUM_SPEC §10.3): gives the space of deleted rows back to the
     * phone. Background only. A busy database simply fails here and is tried another time.
     */
    fun vacuum(): Boolean = try {
        writableDatabase.execSQL("VACUUM")
        true
    } catch (e: Exception) {
        Log.w(TAG, "RETENTION_VACUUM_FAILED error=${e.javaClass.simpleName}")
        false
    }

    /**
     * NEW: Move queued events for a specific businessId to failed_events
     * Used during rollback when business creation is rejected
     * 
     * @param businessId The businessId that was rejected
     * @param reason The rejection reason
     * @return Number of events moved
     */
    fun moveEventsToFailed(businessId: String, reason: String): Int {
        val db = writableDatabase
        db.beginTransaction()
        var movedCount = 0
        try {
            val cv = ContentValues().apply {
                put(COL_SYNC_STATUS, STATUS_FAILED)
                put(COL_DEAD_REASON, reason)
                put(COL_LAST_SYNC, System.currentTimeMillis())
            }
            
            // Update all pending/syncing events for this businessId
            movedCount = db.update(
                TABLE_EVENTS,
                cv,
                "$COL_BUSINESS_ID = ? AND $COL_SYNC_STATUS IN ('pending', 'syncing')",
                arrayOf(businessId)
            )
            
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENTS_MOVED_TO_FAILED count=$movedCount")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to move events to failed", e)
        } finally {
            db.endTransaction()
        }
        return movedCount
    }

    /**
     * NEW: Get all pending events that have a businessId set
     * Used for reconciliation check during crash recovery
     * 
     * @return List of events with businessId
     */
    fun getPendingEventsWithBusinessId(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(COL_ID, COL_BUSINESS_ID, COL_PROVIDER, COL_AMOUNT, COL_SENDER, COL_TXN_ID, COL_CREATED_AT),
            "$COL_BUSINESS_ID IS NOT NULL AND $COL_BUSINESS_ID != '' AND $COL_SYNC_STATUS IN ('pending', 'syncing')",
            null, null, null,
            "$COL_CREATED_AT DESC"
        )
        return cursorToMapList(cursor)
    }

    /**
     * NEW: Get events that need business existence confirmation
     * Returns events that exhausted retry window but haven't been confirmed as orphans
     * 
     * @return List of events needing confirmation
     */
    fun getEventsNeedingConfirmation(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(COL_ID, COL_BUSINESS_ID, COL_PROVIDER, COL_AMOUNT, COL_SENDER, COL_TXN_ID, COL_SYNC_ATTEMPTS, COL_CREATED_AT),
            "$COL_SYNC_STATUS = 'dead_letter' AND $COL_DEAD_REASON LIKE '%business may not exist%'",
            null, null, null,
            "$COL_CREATED_AT DESC"
        )
        return cursorToMapList(cursor)
    }

    /**
     * NEW: Confirm event as orphan and mark as permanently failed
     * Called after Flutter confirms business doesn't exist
     * 
     * @param eventId The event ID to mark as confirmed orphan
     */
    fun confirmEventAsOrphan(eventId: String) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val cv = ContentValues().apply {
                put(COL_SYNC_STATUS, STATUS_FAILED)
                put(COL_DEAD_REASON, "Confirmed: Business document does not exist")
            }
            db.update(TABLE_EVENTS, cv, "$COL_ID = ?", arrayOf(eventId))
            db.setTransactionSuccessful()
            Log.d(TAG, "EVENT_CONFIRMED_ORPHAN")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to confirm orphan", e)
        } finally {
            db.endTransaction()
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

    /**
     * NEW: Get all failed events (REQUIRES_MANUAL_REVIEW)
     * Used by Dart UI to display failed events to owner
     * 
     * @return List of failed events with full details
     */
    fun getFailedEvents(): List<Map<String, Any?>> {
        val db = readableDatabase
        val cursor = db.query(
            TABLE_EVENTS,
            arrayOf(
                COL_ID, 
                COL_BUSINESS_ID, 
                COL_PROVIDER, 
                COL_AMOUNT, 
                COL_SENDER, 
                COL_TXN_ID, 
                COL_CREATED_AT,
                COL_SYNC_ATTEMPTS,
                COL_DEAD_REASON
            ),
            "$COL_SYNC_STATUS = ?",
            arrayOf(STATUS_FAILED),
            null, null,
            "$COL_CREATED_AT DESC"
        )
        return cursorToMapList(cursor)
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
}
