package com.example.paybirr

import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.util.Log
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldPath
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.ListenerRegistration
import com.google.firebase.firestore.MetadataChanges
import com.google.firebase.firestore.Source
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout

/**
 * §7t (owner 2026-11-03, E4): the owner phone learns what happened to a payment it sent to an
 * employee — confirmed (claimed, by whom), sent back (owner_review) or no longer confirmable
 * (local EXPIRED) — so the owner screen never says "sent" forever.
 *
 * Cost bounds: works ONLY while the owner app is in the foreground (MainActivity resume/pause)
 * and only for this phone's OPEN offers (≤ [LIMIT], newest first). One snapshot listener on
 * those offer ids gives claim / sent-back at once; a one-shot timer at the earliest possible
 * end judges expiry. Request documents are read only for an offer past its 10-minute window
 * (≤ [MAX_REQUEST_READS]). Nothing runs in the background or with the app closed: the next
 * open reads the current state once.
 *
 * Money safety: read-only on the server. Expiry is judged on server time with the same limits
 * as firestore.rules isEmployeeClaim (offer createdAt + 10 min, or a pending candidate request
 * live: createdAt + 5 × (1 + extensions) + 2 min) plus [SPARE_MS]; any unreadable piece keeps
 * the row "sent" (unknown is never called expired). It runs under the matching run lock, so it
 * never interleaves with an O91 append; it yields to a new undecided payment (E6).
 */
internal object OfferStatusWatch {
    private const val TAG = "PaybirrOfferWatch"
    private const val LIMIT = 10L // also Firestore's whereIn bound we rely on
    internal const val SPARE_MS = 60_000L // a claim in flight at the deadline has landed by then
    private const val LOOKBACK_MS = 14L * 24L * 60L * 60_000L // ≥ any retention; bounded by LIMIT
    private const val NETWORK_TIMEOUT_MS = 15_000L
    private const val MAX_REQUEST_READS = 20
    private const val YIELD_RETRY_MS = 15_000L // a new payment is being matched: check after it
    private const val MORE_ROWS_MS = 5_000L
    private const val UNRESOLVED_RETRY_MS = 60_000L

    @Volatile private var foreground = false
    private var appContext: Context? = null
    private var registration: ListenerRegistration? = null
    private var watchedKey: String? = null
    private var timerJob: Job? = null
    private val latest = HashMap<String, DocumentSnapshot>() // offerId → last SERVER snapshot

    /** Activity resumed: watch again (the listener's first server snapshot does the refresh). */
    fun onResume(context: Context) {
        foreground = true
        appContext = context.applicationContext
        update(context)
    }

    /** Activity paused: no listener, no timer while the owner is not looking. */
    fun onPause() {
        foreground = false
        stop()
    }

    /** After a matching run (new offer published?) — SQLite only unless the id set changed. */
    fun afterRun(context: Context) {
        if (foreground) update(context)
    }

    @Synchronized
    fun stop() {
        try {
            registration?.remove()
        } catch (e: Exception) {
            Log.w(TAG, "OFFER_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
        }
        if (registration != null) Log.i(TAG, "OFFER_WATCH_STOPPED")
        registration = null
        watchedKey = null
        latest.clear()
        timerJob?.cancel()
        timerJob = null
    }

    /** (Re)attaches the listener when this phone's set of open offers changed. */
    private fun update(context: Context) {
        val app = context.applicationContext
        MatchKick.launchTask {
            val s = MatchKick.resolveScope(app) ?: run { stop(); return@launchTask }
            if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
                stop()
                return@launchTask
            }
            val rows = openRows(app, s)
            val ids = rows.mapNotNull { it[NativePaymentDatabase.COL_OFFER_ID] as? String }.distinct()
            if (ids.isEmpty()) {
                stop()
                return@launchTask
            }
            attach(app, s, ids)
        }
    }

    private fun openRows(app: Context, s: MatchKick.Scope): List<Map<String, Any?>> {
        val db = NativePaymentDatabase(app)
        return try {
            db.getOpenOfferRows(s.businessId, s.authUid, System.currentTimeMillis() - LOOKBACK_MS, LIMIT.toInt())
        } finally {
            db.close()
        }
    }

    @Synchronized
    private fun attach(app: Context, s: MatchKick.Scope, ids: List<String>) {
        if (!foreground) return
        val key = "${s.businessId}|${s.authUid}|${ids.sorted().joinToString(",")}"
        if (registration != null && watchedKey == key) return
        stop()
        watchedKey = key
        try {
            val query = FirebaseFirestore.getInstance()
                .collection("businesses").document(s.businessId)
                .collection("offers")
                .whereIn(FieldPath.documentId(), ids)
            // Review §7t-2: INCLUDE, so the "confirmed by the server" event arrives even when the
            // cached data was already equal (cache-only snapshots are still skipped below).
            registration = query.addSnapshotListener(MetadataChanges.INCLUDE) { snap, err ->
                try {
                    if (err != null || snap == null) {
                        QuotaPause.noteIfQuota(err, SystemClock.elapsedRealtime())
                        Log.w(TAG, "OFFER_WATCH_ERROR code=${(err as? FirebaseFirestoreException)?.code}")
                        stop()
                        // Fallback: one direct read now (quota pause permitting).
                        refreshLater(app, 0L)
                        return@addSnapshotListener
                    }
                    if (snap.metadata.isFromCache) return@addSnapshotListener
                    synchronized(this) {
                        if (watchedKey != key) return@addSnapshotListener
                        for (d in snap.documents) latest[d.id] = d
                    }
                    refreshLater(app, 0L)
                } catch (e: Exception) {
                    Log.w(TAG, "OFFER_WATCH_EVENT_FAILED error=${e.javaClass.simpleName}")
                }
            }
            Log.i(TAG, "OFFER_WATCH_STARTED offers=${ids.size}")
        } catch (e: Exception) {
            Log.w(TAG, "OFFER_WATCH_START_FAILED error=${e.javaClass.simpleName}")
            stop()
        }
    }

    @Synchronized
    private fun cachedFor(s: MatchKick.Scope, ids: List<String>): Map<String, DocumentSnapshot>? {
        val key = "${s.businessId}|${s.authUid}|${ids.sorted().joinToString(",")}"
        if (registration == null || watchedKey != key) return null
        if (!ids.all { latest.containsKey(it) }) return null
        return ids.associateWith { latest.getValue(it) }
    }

    @Synchronized
    private fun refreshLater(app: Context, delayMs: Long) {
        timerJob?.cancel()
        timerJob = MatchKick.launchTask {
            if (delayMs > 0L) delay(delayMs)
            val next = refresh(app)
            if (next != null && foreground) refreshLater(app, (next - System.currentTimeMillis()).coerceAtLeast(1_000L))
        }
    }

    /** One pass. Returns when (phone ms) the next check is due, or null. Never throws. */
    private suspend fun refresh(app: Context): Long? {
        val s = MatchKick.resolveScope(app) ?: return null
        if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) return null
        val db = NativePaymentDatabase(app)
        try {
            // E6: a payment waiting to be matched goes first.
            if (db.hasUndecided(s.businessId, s.authUid, System.currentTimeMillis() - PaymentMatchRunner.NEW_PAYMENT_MS)) {
                return System.currentTimeMillis() + YIELD_RETRY_MS
            }
            return PaymentMatchRunner.withRunLock { refreshLocked(app, db, s) }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
            Log.w(TAG, "OFFER_WATCH_REFRESH_FAILED error=${e.javaClass.simpleName}")
            return null
        } finally {
            db.close()
        }
    }

    private class Live(val endMs: Long?) // null = not claimable through this request

    /**
     * firestore.rules requestLive: a pending request is claimable until
     * createdAt + 5 × (1 + extensions) + 2 min (server ms). Pure; JUnit-tested.
     */
    internal fun requestLiveEnd(createdAtMs: Long, extensions: Long): Long =
        createdAtMs + PaymentMatcher.INITIAL_LIFE_MS + PaymentMatcher.EXTENSION_STEP_MS * extensions.coerceAtLeast(0L) +
            PaymentMatcher.GRACE_AFTER_EXPIRY_MS

    /**
     * When (server ms) nobody can confirm this open offer any more, plus [SPARE_MS]:
     * isEmployeeClaim needs verifyWindowOpen (createdAt + 10 min) OR a live candidate
     * request. [requestEnds] null entries = request not claimable. Pure; JUnit-tested.
     */
    internal fun noLongerClaimableAt(offerCreatedAtMs: Long, requestEnds: List<Long?>): Long =
        maxOf(offerCreatedAtMs + OfferPlanner.VERIFY_WINDOW_MS, requestEnds.filterNotNull().maxOrNull() ?: Long.MIN_VALUE) +
            SPARE_MS

    private suspend fun refreshLocked(app: Context, db: NativePaymentDatabase, s: MatchKick.Scope): Long? {
        // Review §7t-5: re-check inside the lock (a run may have paused or a payment arrived).
        if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) return null
        if (db.hasUndecided(s.businessId, s.authUid, System.currentTimeMillis() - PaymentMatchRunner.NEW_PAYMENT_MS)) {
            return System.currentTimeMillis() + YIELD_RETRY_MS
        }
        val rows = db.getOpenOfferRows(s.businessId, s.authUid, System.currentTimeMillis() - LOOKBACK_MS, LIMIT.toInt())
        val ids = rows.mapNotNull { it[NativePaymentDatabase.COL_OFFER_ID] as? String }.distinct()
        if (ids.isEmpty()) {
            stop()
            return null
        }
        val firestore = FirebaseFirestore.getInstance()
        val offers = firestore.collection("businesses").document(s.businessId).collection("offers")
        suspend fun serverDocs(want: List<String>): Map<String, DocumentSnapshot> = withTimeout(NETWORK_TIMEOUT_MS) {
            offers.whereIn(FieldPath.documentId(), want).get(Source.SERVER).await()
        }.documents.associateBy { it.id }
        // Claimed / sent back may come from the listener's last server snapshot (cheap).
        val docs: Map<String, DocumentSnapshot> = cachedFor(s, ids) ?: serverDocs(ids)
        val offset = PaymentMatchRunner.serverOffsetMs(s.authUid)
        if (!sameScope(app, s)) return null

        var changed = 0
        var next: Long? = null
        var unresolved = false
        val pastWindow = ArrayList<String>() // offer ids that may be over
        val rowOf = HashMap<String, String>() // offer id → row id
        fun saveFinal(rowId: String, doc: DocumentSnapshot): Boolean = when (doc.getString("status")) {
            OfferPlanner.STATUS_CLAIMED -> {
                if (db.saveOfferStatus(rowId, NativePaymentDatabase.OFFER_CLAIMED, doc.getString("claimedBy"))) changed++
                true
            }
            OfferPlanner.STATUS_REVIEW -> {
                if (db.saveOfferStatus(rowId, NativePaymentDatabase.OFFER_REVIEW, null)) changed++
                true
            }
            else -> false
        }
        for (row in rows) {
            val rowId = row[NativePaymentDatabase.COL_ID] as? String ?: continue
            val offerId = row[NativePaymentDatabase.COL_OFFER_ID] as? String ?: continue
            rowOf[offerId] = rowId
            val doc = docs[offerId]
            if (doc == null) { // missing/unreadable → stays "sent", look again later
                unresolved = true
                continue
            }
            if (saveFinal(rowId, doc) || doc.getString("status") != OfferPlanner.STATUS_OPEN) continue
            val createdAt = doc.getTimestamp("createdAt")?.toDate()?.time
            if (offset == null || createdAt == null) {
                unresolved = true
                continue
            }
            val windowEnd = noLongerClaimableAt(createdAt, emptyList())
            if (System.currentTimeMillis() + offset < windowEnd) {
                next = minOf(next ?: Long.MAX_VALUE, windowEnd - offset)
            } else {
                pastWindow += offerId
            }
        }

        if (pastWindow.isNotEmpty() && offset != null) {
            // Review §7t-1 (HIGH): never expire from a cached view — a fresh SERVER read of the
            // offer (status + candidate list, e.g. an O91 append just committed) and of every
            // candidate request, all under the run lock.
            val fresh = serverDocs(pastWindow)
            val requestIds = pastWindow.flatMap { id ->
                (fresh[id]?.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>() ?: emptyList()
            }.distinct().take(MAX_REQUEST_READS)
            val lives = readRequests(firestore, s.businessId, requestIds)
            if (!sameScope(app, s)) return null
            for (offerId in pastWindow) {
                val rowId = rowOf[offerId] ?: continue
                val d = fresh[offerId]
                if (d == null) {
                    unresolved = true
                    continue
                }
                if (saveFinal(rowId, d) || d.getString("status") != OfferPlanner.STATUS_OPEN) continue
                val createdAt = d.getTimestamp("createdAt")?.toDate()?.time
                val candidates = (d.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>()
                // Any candidate not read (over budget / failed / no createdAt) → unknown → "sent".
                if (createdAt == null || candidates == null || candidates.any { it !in lives }) {
                    unresolved = true
                    continue
                }
                val end = noLongerClaimableAt(createdAt, candidates.map { lives.getValue(it).endMs })
                val serverNow = System.currentTimeMillis() + offset
                if (serverNow < end) {
                    next = minOf(next ?: Long.MAX_VALUE, end - offset)
                } else if (db.saveOfferStatus(rowId, NativePaymentDatabase.OFFER_EXPIRED, null)) {
                    changed++
                }
            }
        }

        // Review §7t-3: something could not be judged → look again soon (foreground only).
        if (unresolved) next = minOf(next ?: Long.MAX_VALUE, System.currentTimeMillis() + UNRESOLVED_RETRY_MS)
        if (changed > 0) {
            Log.i(TAG, "OFFER_WATCH_CHANGED rows=$changed")
            LedgerSignal.send(app)
            update(app) // the open set shrank
            if (rows.size >= LIMIT) next = minOf(next ?: Long.MAX_VALUE, System.currentTimeMillis() + MORE_ROWS_MS)
        }
        return next
    }

    private fun sameScope(app: Context, s: MatchKick.Scope): Boolean {
        // Rule 4.5: the account may have changed while we waited for the network.
        val now = MatchKick.resolveScope(app)
        return now != null && now.businessId == s.businessId && now.authUid == s.authUid
    }

    /** Request id → when it stops being claimable (server ms); absent = could not read. */
    private suspend fun readRequests(
        firestore: FirebaseFirestore,
        businessId: String,
        ids: List<String>,
    ): Map<String, Live> {
        if (ids.isEmpty()) return emptyMap()
        val col = firestore.collection("businesses").document(businessId).collection("paymentRequests")
        val out = HashMap<String, Live>()
        coroutineScope {
            ids.map { id ->
                async {
                    try {
                        val d = withTimeout(NETWORK_TIMEOUT_MS) { col.document(id).get(Source.SERVER).await() }
                        val created = d.getTimestamp("createdAt")?.toDate()?.time
                        val ext = (d.get("extensions") as? Number)?.toLong()?.coerceAtLeast(0L) ?: 0L
                        when {
                            // Gone or no longer pending: the rules refuse a claim through it.
                            !d.exists() || d.getString("status") != "pending" -> id to Live(null)
                            // Review §7t-6: pending but unreadable time = unknown (not "over").
                            created == null -> null
                            // firestore.rules requestLive: createdAt + 5 × (1 + extensions) + 2 min.
                            else -> id to Live(requestLiveEnd(created, ext))
                        }
                    } catch (e: kotlinx.coroutines.CancellationException) {
                        if (e !is kotlinx.coroutines.TimeoutCancellationException) throw e
                        null
                    } catch (e: Exception) {
                        QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
                        null
                    }
                }
            }.awaitAll().filterNotNull().forEach { (id, live) -> out[id] = live }
        }
        return out
    }
}

/** §7t: tells a running owner screen that SQLite changed (no payment data in the signal). */
internal object LedgerSignal {
    fun send(context: Context) {
        try {
            context.sendBroadcast(
                Intent(MainActivity.ACTION_LOCAL_LEDGER_CHANGED).setPackage(context.applicationContext.packageName)
            )
        } catch (e: Exception) {
            Log.w("PaybirrLedgerSignal", "LEDGER_SIGNAL_FAILED error=${e.javaClass.simpleName}")
        }
    }
}
