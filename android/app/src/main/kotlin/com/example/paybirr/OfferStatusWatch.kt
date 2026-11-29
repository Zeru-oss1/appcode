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
    // = firestore.rules isEmployeeReject and Dart Offer.reasonNotMine.
    internal const val REASON_NOT_MINE = "not_mine"

    @Volatile private var foreground = false
    private var appContext: Context? = null
    private var registration: ListenerRegistration? = null
    private var watchedKey: String? = null
    private var timerJob: Job? = null
    private val latest = HashMap<String, DocumentSnapshot>() // offerId → last SERVER snapshot
    // §8b: candidate requests of the open offers (≤ LIMIT ids, owner app on screen only), so a
    // request cancelled after 3 wrong entries ends the offer at once instead of after ~11 min.
    private var reqRegistration: ListenerRegistration? = null
    private var reqKey: String? = null
    private var reqBrokenKey: String? = null // listener failed for this id set: do not retry it
    private val reqSeen = HashSet<String>() // ids covered by a SERVER snapshot (absent = deleted)
    private val latestReq = HashMap<String, DocumentSnapshot>()

    /** Activity resumed: watch again (the listener's first server snapshot does the refresh). */
    fun onResume(context: Context) {
        if (RemotePatternSync.isMaintenanceEnabled()) {
            foreground = false
            stop()
            return
        }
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
        stopRequests()
        reqBrokenKey = null
        timerJob?.cancel()
        timerJob = null
    }

    @Synchronized
    private fun stopRequests() {
        try {
            reqRegistration?.remove()
        } catch (e: Exception) {
            Log.w(TAG, "REQUEST_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
        }
        reqRegistration = null
        reqKey = null
        reqSeen.clear()
        latestReq.clear()
    }

    /**
     * §8b: listens to [ids] (candidate requests of the watched open offers, ≤ LIMIT). Re-attached
     * only when the id set changes. Cost (estimate): one read per request when attached, then one
     * per change (entry, +5, cancel, confirm). Foreground only; stopped with [stop].
     */
    @Synchronized
    private fun watchRequests(app: Context, s: MatchKick.Scope, ids: List<String>) {
        if (!foreground) return
        val key = "${s.businessId}|${s.authUid}|${ids.sorted().joinToString(",")}"
        if (ids.isEmpty()) {
            stopRequests()
            return
        }
        if (reqKey == key && reqRegistration != null) return
        if (reqBrokenKey == key) return
        stopRequests()
        reqKey = key
        try {
            // firestore.rules paymentRequests list: owner + limit ≤ 10.
            val query = FirebaseFirestore.getInstance()
                .collection("businesses").document(s.businessId)
                .collection("paymentRequests")
                .whereIn(FieldPath.documentId(), ids)
                .limit(LIMIT)
            reqRegistration = query.addSnapshotListener(MetadataChanges.INCLUDE) { snap, err ->
                try {
                    if (err != null || snap == null) {
                        QuotaPause.noteIfQuota(err, SystemClock.elapsedRealtime())
                        Log.w(TAG, "REQUEST_WATCH_ERROR code=${(err as? FirebaseFirestoreException)?.code}")
                        synchronized(this) {
                            if (reqKey == key) {
                                stopRequests()
                                reqBrokenKey = key // the ~11 min path still ends the offer
                            }
                        }
                        return@addSnapshotListener
                    }
                    if (snap.metadata.isFromCache) return@addSnapshotListener
                    synchronized(this) {
                        if (reqKey != key) return@addSnapshotListener
                        latestReq.clear()
                        for (d in snap.documents) latestReq[d.id] = d
                        reqSeen.clear()
                        reqSeen.addAll(ids)
                    }
                    refreshLater(app, 0L)
                } catch (e: Exception) {
                    Log.w(TAG, "REQUEST_WATCH_EVENT_FAILED error=${e.javaClass.simpleName}")
                }
            }
            Log.i(TAG, "REQUEST_WATCH_STARTED requests=${ids.size}")
        } catch (e: Exception) {
            Log.w(TAG, "REQUEST_WATCH_START_FAILED error=${e.javaClass.simpleName}")
            stopRequests()
            reqBrokenKey = key
        }
    }

    /** §8b: (status, matchedOfferId) of [ids] from the request listener, or null if not all heard. */
    @Synchronized
    private fun heardRequests(s: MatchKick.Scope, ids: List<String>): List<Pair<String?, String?>>? {
        val k = reqKey ?: return null
        if (reqRegistration == null || !k.startsWith("${s.businessId}|${s.authUid}|")) return null
        if (ids.isEmpty() || !ids.all { it in reqSeen }) return null
        return ids.map { id -> latestReq[id]?.let { it.getString("status") to it.getString("matchedOfferId") } ?: (null to null) }
    }

    /** (Re)attaches the listener when this phone's set of open offers changed. */
    private fun update(context: Context) {
        val app = context.applicationContext
        MatchKick.launchTask {
            val s = MatchKick.resolveScope(app) ?: run { stop(); return@launchTask }
            if (RemotePatternSync.isMaintenanceEnabled()) {
                stop()
                return@launchTask
            }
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

    // endMs null = not claimable through this request. §8a: wrongDigits / entryOfferId come
    // from the same request document (no extra read).
    private class Live(
        val endMs: Long?,
        val wrongDigits: Boolean = false,
        val entryOfferId: String? = null,
        val status: String? = null, // §8b: null = request missing
        val matchedOfferId: String? = null,
    )

    /**
     * §8b (owner phone test): firestore.rules isEmployeeClaim needs req.status == 'pending', so an
     * open offer whose every candidate request is no longer pending can never be confirmed — even
     * inside its 10-minute window. A request confirmed for THIS offer (or with no offer id) is a
     * claim, not an end. [states] = (status, matchedOfferId), status null = request missing. Pure.
     */
    internal fun nobodyCanClaim(offerId: String, states: List<Pair<String?, String?>>): Boolean =
        states.isNotEmpty() && states.all { (status, matched) ->
            status != "pending" && !(status == "confirmed" && (matched == null || matched == offerId))
        }

    /**
     * §8b (review R1): an all-closed offer is ended only once no new request can still be added to
     * it (O91 append: rules allow requests made up to paidAt + grace; MatchKick keeps adding until
     * arrival + grace + 30 s). Ending earlier would strand a real payment whose employee makes the
     * request a moment later. Server ms. Pure; JUnit-tested.
     */
    internal fun earliestInstantEnd(paidAtServerMs: Long): Long =
        paidAtServerMs + PaymentMatcher.GRACE_BEFORE_REQUEST_MS + SPARE_MS

    /** §8b: a candidate was confirmed for this offer → the claim is landing; never "ended". Pure. */
    internal fun claimLanding(offerId: String, states: List<Pair<String?, String?>>): Boolean =
        states.any { (status, matched) -> status == "confirmed" && (matched == null || matched == offerId) }

    /**
     * §8a: all 3 entries used AND the employee app closed the request (it cancels only when the
     * tries are used up). A correct 3rd entry whose claim failed offline stays pending → not this.
     */
    internal fun usedAllEntries(attempt3: String?, status: String?): Boolean =
        !attempt3.isNullOrBlank() && status == "cancelled"

    /** §8a: entries named another offer (entryOfferId) → not wrong digits for [offerId]. Pure. */
    internal fun wrongDigitsOn(offerId: String, wrongDigits: Boolean, entryOfferId: String?): Boolean =
        wrongDigits && (entryOfferId.isNullOrBlank() || entryOfferId == offerId)

    /** §8a: local state of an open offer nobody can confirm any more. Pure; JUnit-tested. */
    internal fun endedState(anyWrongDigits: Boolean): String =
        if (anyWrongDigits) NativePaymentDatabase.OFFER_WRONG_DIGITS else NativePaymentDatabase.OFFER_EXPIRED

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

    /**
     * §8a: local state of a server owner_review offer. Sent back by the employee (not_mine) is
     * kept apart for the owner's detail sheet; every other reason stays REVIEW. Pure; JUnit-tested.
     */
    internal fun reviewStateFor(reviewReason: String?): String =
        if (reviewReason == REASON_NOT_MINE) NativePaymentDatabase.OFFER_NOT_MINE else NativePaymentDatabase.OFFER_REVIEW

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
                if (db.saveOfferStatus(rowId, reviewStateFor(doc.getString("reviewReason")), null)) changed++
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
                // §8b: inside the window, the request listener may already show that every
                // candidate is closed (e.g. cancelled after 3 wrong entries) → verify now.
                val cands = (doc.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>()
                val heard = cands?.let { heardRequests(s, it) }
                val paidAt = doc.getTimestamp("paidAt")?.toDate()?.time
                next = minOf(next ?: Long.MAX_VALUE, windowEnd - offset)
                if (heard != null && paidAt != null && nobodyCanClaim(offerId, heard)) {
                    val allowedAt = earliestInstantEnd(paidAt)
                    if (System.currentTimeMillis() + offset >= allowedAt) {
                        pastWindow += offerId
                    } else {
                        next = minOf(next ?: Long.MAX_VALUE, allowedAt - offset)
                    }
                }
            } else {
                pastWindow += offerId
            }
        }
        // §8b: keep the request listener on the candidates of the offers still open, newest offer
        // first (rows are newest first); beyond LIMIT ids the ~11 min path still applies.
        val watchIds = rows.mapNotNull { it[NativePaymentDatabase.COL_OFFER_ID] as? String }.distinct()
            .mapNotNull { docs[it] }
            .filter { it.getString("status") == OfferPlanner.STATUS_OPEN }
            .flatMap { (it.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>() ?: emptyList() }
            .distinct().take(LIMIT.toInt())
        if (sameScope(app, s)) watchRequests(app, s, watchIds)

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
                val states = candidates.map { lives.getValue(it).let { l -> l.status to l.matchedOfferId } }
                if (claimLanding(offerId, states)) { // the offer read raced a claim: read again
                    unresolved = true
                    continue
                }
                // §8b: every candidate closed → over as soon as no request can be added any more,
                // even inside the 10-minute window.
                val paidAt = d.getTimestamp("paidAt")?.toDate()?.time
                val byWindow = noLongerClaimableAt(createdAt, candidates.map { lives.getValue(it).endMs })
                val end = if (paidAt != null && nobodyCanClaim(offerId, states)) {
                    minOf(earliestInstantEnd(paidAt), byWindow)
                } else {
                    byWindow
                }
                val serverNow = System.currentTimeMillis() + offset
                if (serverNow < end) {
                    next = minOf(next ?: Long.MAX_VALUE, end - offset)
                } else if (db.saveOfferStatus(rowId, endedState(candidates.any { lives.getValue(it).let { l -> wrongDigitsOn(offerId, l.wrongDigits, l.entryOfferId) } }), null)) {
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
                        val wrong = d.exists() && usedAllEntries(d.getString("attempt3"), d.getString("status"))
                        val entryOffer = d.getString("entryOfferId")
                        val st = if (d.exists()) d.getString("status") else null
                        val matched = d.getString("matchedOfferId")
                        when {
                            // Gone or no longer pending: the rules refuse a claim through it.
                            !d.exists() || st != "pending" -> id to Live(null, wrong, entryOffer, st, matched)
                            // Review §7t-6: pending but unreadable time = unknown (not "over").
                            created == null -> null
                            // firestore.rules requestLive: createdAt + 5 × (1 + extensions) + 2 min.
                            else -> id to Live(requestLiveEnd(created, ext), wrong, entryOffer, st, matched)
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
