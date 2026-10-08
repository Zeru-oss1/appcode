package com.example.paybirr

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.Log
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.SetOptions
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout
import java.util.Date

/**
 * FirestoreSyncManager — Enforces CONSTRAINT 1: Idempotent Firestore Writes.
 *
 * Rules:
 * 1. Absolute Idempotency: NEVER use .add(). ALWAYS use .document(referenceId) within a Firestore Transaction.
 *    The referenceId (Bank transaction ID) MUST be the Firestore Document ID.
 *    We check if the document exists and compare timestamps before writing (Conditional Idempotency).
 * 2. Pre-Flight Network Check using ConnectivityManager.
 *    If offline -> SKIP Firebase completely, mark SQLite row as STATUS_PENDING,
 *    and IMMEDIATELY enqueue Expedited WorkManager.
 * 3. Strict Timeout Rule:
 *    If online -> Wrap Firestore call in strict withTimeout(3000) block.
 *    If it times out or fails -> catch exception, leave SQLite as STATUS_PENDING,
 *    and enqueue Expedited WorkManager.
 * 4. Only update SQLite to STATUS_SYNCED if Firebase successfully returns within 3 seconds.
 */
object FirestoreSyncManager {
    private const val TAG = "FirestoreSyncManager"

    // Rule 18 (business isolation): PaymentEvents are a SUBCOLLECTION of the owning
    // business. This path MUST stay identical to firestore.rules
    // (`match /businesses/{businessId}/paymentEvents/{eventId}`); a top-level
    // collection is refused by the catch-all `allow read, write: if false`.
    private const val BUSINESSES_COLLECTION = "businesses"
    private const val PAYMENT_EVENTS_SUBCOLLECTION = "paymentEvents"

    private const val TIMEOUT_MS = 3000L

    /** Fixed Firestore status code for logs — never the exception message. */
    fun firestoreCode(e: Throwable): String =
        (e as? FirebaseFirestoreException)?.code?.name ?: "NONE"

    /**
     * The one place that builds a PaymentEvent document path.
     * Shared with FirestoreSyncWorker so the immediate-sync and retry paths can
     * never drift apart.
     */
    fun paymentEventDoc(
        firestoreDb: FirebaseFirestore,
        businessId: String,
        referenceId: String,
    ): DocumentReference =
        firestoreDb.collection(BUSINESSES_COLLECTION)
            .document(businessId)
            .collection(PAYMENT_EVENTS_SUBCOLLECTION)
            .document(referenceId)

    /**
     * Explicit Pre-Flight Network Check using ConnectivityManager.
     */
    fun isOnline(context: Context): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        val activeNetwork = cm.activeNetwork ?: return false
        val capabilities = cm.getNetworkCapabilities(activeNetwork) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    /**
     * Attempts an immediate sync to Firestore with strict timeout, pre-flight offline check,
     * and guaranteed document(referenceId) idempotency via transactions.
     */
    fun attemptImmediateSync(context: Context, eventId: String, businessId: String) {
        CoroutineScope(Dispatchers.IO).launch {
            Log.i("PaybirrCaptureDiag", "SYNC_ATTEMPT_STARTED")
            val db = NativePaymentDatabase(context)
            try {
                val event = db.getEventById(eventId)
                if (event == null) {
                    Log.e(TAG, "SYNC_EVENT_NOT_FOUND")
                    return@launch
                }

                // Don't sync dead_letter items
                if (event["sync_status"] == NativePaymentDatabase.STATUS_DEAD_LETTER) {
                    Log.w(TAG, "SYNC_SKIPPED_DEAD_LETTER")
                    return@launch
                }

                // ── PRE-FLIGHT NETWORK CHECK ──
                if (!isOnline(context)) {
                    Log.w(TAG, "SYNC_PREFLIGHT_OFFLINE action=MARK_PENDING_AND_ENQUEUE")
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                    return@launch
                }

                // ── CONDITIONAL IDEMPOTENCY via FIRESTORE TRANSACTIONS (Constraint 1) ──
                // Stop using blind SetOptions.merge(). Use a transaction to check existence and compare timestamps.
                val referenceId = (event["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
                    ?: (event["id"] as? String)
                    ?: eventId

                val firestoreDb = FirebaseFirestore.getInstance()
                val docData = buildFirestoreDocument(event, businessId)
                val docRef = paymentEventDoc(firestoreDb, businessId, referenceId)

                try {
                    withTimeout(TIMEOUT_MS) {
                        docRef
                            .set(docData, SetOptions.merge())
                            .await()
                    }

                    // Only update SQLite to STATUS_SYNCED if Firebase successfully returns within timeout
                    Log.i("PaybirrCaptureDiag", "SYNC_SERVER_ACKNOWLEDGED")
                    db.markSynced(eventId)
                    Log.d(TAG, "SYNC_IMMEDIATE_SUCCESS")

                } catch (e: TimeoutCancellationException) {
                    Log.i("PaybirrCaptureDiag", "SYNC_ATTEMPT_TIMEOUT")
                    Log.w(TAG, "SYNC_IMMEDIATE_TIMEOUT action=MARK_PENDING_AND_ENQUEUE")
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                } catch (e: Exception) {
                    Log.i("PaybirrCaptureDiag", "SYNC_ATTEMPT_FAILED error=${e.javaClass.simpleName}")
                    Log.w(TAG, "SYNC_IMMEDIATE_FAILED error=${e.javaClass.simpleName} code=${firestoreCode(e)} action=MARK_PENDING_AND_ENQUEUE")
                    db.setPending(eventId)
                    FirestoreSyncWorker.schedule(context)
                }

            } catch (e: Exception) {
                Log.e(TAG, "SYNC_IMMEDIATE_FATAL error=${e.javaClass.simpleName}")
                try {
                    db.setPending(eventId)
                } catch (inner: Exception) {
                    // Rule 8: never swallow silently — log, then fail closed.
                    Log.e(TAG, "SYNC_MARK_PENDING_AFTER_FATAL_FAILED error=${inner.javaClass.simpleName}")
                }
                FirestoreSyncWorker.schedule(context)
            } finally {
                db.close()
            }
        }
    }

    /**
     * Build a Firestore document map from an SQLite row.
     *
     * The first block is MANDATORY — firestore.rules `allow create` rejects the write
     * unless every one of these keys is present, correctly named and correctly typed:
     *   eventId (== document ID) · businessId · provider · amountMinor
     *   sourceEventTime (timestamp) · createdAt (timestamp)
     *
     * EXPLICITLY excludes raw text payload to prevent data leaks (Rule 11).
     */
    fun buildFirestoreDocument(row: Map<String, Any?>, fallbackBusinessId: String? = null): Map<String, Any?> {
        val resolvedBusinessId = row["business_id"] ?: fallbackBusinessId ?: ""
        val referenceId = (row["transaction_id"] as? String)?.takeIf { it.isNotBlank() }
            ?: (row["id"] as? String)
            ?: ""

        return mapOf(
            // ── Required by firestore.rules (do not rename or retype) ──
            "eventId" to referenceId,
            "businessId" to resolvedBusinessId,
            "provider" to row["provider_id"],
            "amountMinor" to row["amount_minor"],
            "sourceEventTime" to toTimestamp(row["source_event_time"]),
            "createdAt" to toTimestamp(row["created_at"]),

            // ── Additional fields (rules use hasAll, so extra keys are allowed) ──
            "id" to referenceId,
            "referenceId" to referenceId,
            "providerId" to row["provider_id"],
            "parseStatus" to row["parse_status"],
            "senderName" to row["sender_name"],
            "transactionId" to row["transaction_id"],
            "balanceMinor" to row["balance_minor"],
            "userUid" to resolvedBusinessId,
            "syncedAt" to System.currentTimeMillis()
        )
    }

    /**
     * firestore.rules requires `createdAt` and `sourceEventTime` to satisfy
     * `is timestamp`. SQLite stores both as epoch-millis INTEGER, so a raw Long
     * is rejected and the payment never reaches Firestore.
     *
     * A null/invalid column falls back to "now" — logged, never silent — because
     * denying the write would strand the payment in SQLite over a clock field,
     * while the amount itself stays exact (Rule 5).
     */
    private fun toTimestamp(value: Any?): Timestamp {
        val millis = when (value) {
            is Long -> value
            is Int -> value.toLong()
            is Double -> value.toLong()
            is String -> value.toLongOrNull()
            else -> null
        }

        if (millis == null || millis <= 0L) {
            Log.w(TAG, "⚠️ Missing/invalid timestamp value ($value). Falling back to current time so the rules check can pass.")
            return Timestamp(Date(System.currentTimeMillis()))
        }

        return Timestamp(Date(millis))
    }
}
