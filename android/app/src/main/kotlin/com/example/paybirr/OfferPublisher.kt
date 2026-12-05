package com.example.paybirr

import android.content.Context
import android.os.SystemClock
import android.util.Log
import com.google.android.gms.tasks.Task
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.Source
import com.google.firebase.firestore.Transaction
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout
import java.util.Date

/**
 * Step 4 / Task 6 part B1 — runs on the OWNER's phone (background, under the match lock).
 * For each ONE_TAP / LAST_FOUR row: one Firestore transaction that reads by id (no queries)
 * and writes offer + owner-only secret + daily counter + index ([OfferPlanner] decides).
 *
 * Writes nothing to paymentEvents and does not touch FirestoreSyncWorker (D27 / O3).
 * Every failure is bounded: RETRY with backoff, then FAILED (owner review). Never crashes.
 * Logs carry counts/enums only — no name, amount, reference, digits or id.
 */
object OfferPublisher {
    private const val TAG = "PaybirrOffer"
    private const val MAX_ROWS_PER_RUN = 10
    // Owner 2026-11-01 (§7l): a failed publish is retried fast first (3, 6 s), then every
    // 15–60 s. The bound is TIME, not a count: network-return triggers (MatchKick) may retry
    // often, and a count would send a payment to owner review while it can still be offered.
    // A row older than the claim window is first asked of the SERVER (reconcileOld: published,
    // maybe claimed, or LATE) — never marked FAILED just because the network was down. Only a
    // row still unanswered after [GIVE_UP_AFTER_MS] (a day: also survives a phone-clock jump)
    // becomes FAILED (owner review).
    private const val NETWORK_TIMEOUT_MS = 20_000L
    private val BACKOFF_MS = longArrayOf(3_000L, 6_000L, 15_000L, 30_000L, 60_000L)
    // C7 (owner 2026-11-03): rules refused the publish (e.g. 20/50 daily limit) but the Q3
    // downgrade has not succeeded yet. After the fast steps above, retry every 5 min instead of
    // every 60 s (quota); the row stops retrying once it is too old for any request (WINDOW_MS).
    private const val DENIED_SLOW_RETRY_MS = 5L * 60_000L
    private const val GIVE_UP_AFTER_MS = 24L * 60L * 60_000L
    private const val MAX_PAYER_NAME = 60
    // Requests named by earlier offers, read to tell live competitors from closed ones
    // (owner 2026-10-29). Over budget → unread → treated as live (fail closed).
    private const val MAX_OTHER_REQUEST_READS = 10
    private const val STATE_DISPLACED_ABORT = "DISPLACED_ABORT"
    private const val STATE_SIM_ABORT = "SIM_ABORT"

    class PublishResult(val saved: Int, val more: Boolean, val failed: Boolean = false, val reached: Boolean = false)

    /** Current-SIM gate for every sharing boundary; fixed decision names only. */
    private fun simAllowed(context: Context, authUid: String, boundary: String): Boolean {
        val decision = SimLock.evaluateForCapture(context, authUid)
        if (decision == SimLock.Decision.OK) return true
        Log.i(TAG, "OFFER_SIM_BLOCKED boundary=$boundary reason=${decision.name}")
        return false
    }

    private class TxResult(
        val plan: OfferPlanner.Plan,
        val ownStatus: String?,
        val serverNowMs: Long,
        val ownClaimedBy: String? = null, // §7t: who confirmed an already existing offer
    )

    private class Refs(firestore: FirebaseFirestore, businessId: String, offerId: String, amountMinor: Long, bank: String) {
        val business: DocumentReference = firestore.collection("businesses").document(businessId)
        val offer: DocumentReference = offerDoc(offerId)
        val secret: DocumentReference = secretDoc(offerId)
        val counter: DocumentReference = business.collection("dailyCounters").document("offers")
        val index: DocumentReference = business.collection("offerIndex").document("${amountMinor}_$bank")
        fun offerDoc(id: String): DocumentReference = business.collection("offers").document(id)
        fun secretDoc(id: String): DocumentReference = business.collection("offerSecrets").document(id)
        fun requestDoc(id: String): DocumentReference = business.collection("paymentRequests").document(id)
        fun hintDoc(id: String): DocumentReference = business.collection("offerHints").document(id)
        fun receiptDoc(id: String): DocumentReference = business.collection("offerReceipts").document(id)
    }

    suspend fun publishPending(
        context: Context,
        firestore: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
    ): PublishResult {
        return try {
            publishInternal(context, firestore, sqliteDb, businessId, authUid)
        } catch (e: CancellationException) {
            if (e is TimeoutCancellationException) PublishResult(0, true, failed = true) else throw e
        } catch (e: Exception) {
            QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
            Log.e(TAG, "OFFER_RUN_FAILED error=${e.javaClass.simpleName} action=KEEP_UNPUBLISHED")
            PublishResult(0, true, failed = true)
        }
    }

    private suspend fun publishInternal(
        context: Context,
        firestore: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
    ): PublishResult {
        if (!simAllowed(context, authUid, "PUBLISH_START")) {
            // A6: no server was asked → reached=false keeps "check internet" honest.
            return PublishResult(0, more = true, failed = false, reached = false)
        }
        val phoneNow = System.currentTimeMillis()
        val rows = sqliteDb.getRowsToPublish(businessId, authUid, phoneNow, MAX_ROWS_PER_RUN)
        if (rows.isEmpty()) return PublishResult(0, false)
        val more = rows.size >= MAX_ROWS_PER_RUN

        val offset = PaymentMatchRunner.serverOffsetMs(authUid)
        var saved = 0
        var saveFailed = false
        var reached = false
        val counts = HashMap<String, Int>()
        var paused = false
        for (row in rows) {
            if (!simAllowed(context, authUid, "PUBLISH_ROW")) {
                return PublishResult(saved, more = true, failed = saveFailed, reached = reached)
            }
            // C7: the shared quota ran out (this run or earlier) → leave the rest untouched.
            if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
                paused = true
                break
            }
            val id = row[NativePaymentDatabase.COL_ID] as? String ?: continue
            val attempts = (row[NativePaymentDatabase.COL_OFFER_ATTEMPTS] as? Long)?.toInt() ?: 0
            val res = if (offset == null) {
                retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row))
            } else {
                publishOne(context, firestore, row, businessId, authUid, offset, attempts)
            }
            if (res.state == STATE_DISPLACED_ABORT || res.state == STATE_SIM_ABORT) {
                // Owner displacement or SIM pause: leave this and all later rows untouched.
                // SQLite keeps them for a later eligible run; this is not a network failure.
                // A6: a SIM pause asked no server → only earlier rows' answers count.
                return PublishResult(
                    saved,
                    more = res.state == STATE_SIM_ABORT,
                    failed = false,
                    reached = if (res.state == STATE_SIM_ABORT) reached else true,
                )
            }
            reached = reached || res.reached
            val (state, offerId, nextAt, nextAttempts) = res
            counts[state] = (counts[state] ?: 0) + 1
            // Not saved = the row stays unpublished; the worker's bounded retry runs it again
            // (an offer that did commit is then found by id: ALREADY_PUBLISHED).
            if (sqliteDb.saveOfferResult(id, offerId, state, nextAttempts, nextAt, res.claimedBy)) saved++ else saveFailed = true
        }
        Log.i(TAG, "OFFER_RUN_DONE rows=${rows.size} " + counts.entries.joinToString(" ") { "${it.key}=${it.value}" } + " more=$more")
        return PublishResult(saved, more || paused, failed = saveFailed || paused, reached = reached)
    }

    private fun arrivalOf(row: Map<String, Any?>): Long? = row[NativePaymentDatabase.COL_SOURCE_TIME] as? Long

    private data class RowResult(
        val state: String,
        val offerId: String?,
        val nextAtMs: Long?,
        val attempts: Int,
        val reached: Boolean = false,
        val claimedBy: String? = null, // §7t: employee uid when the offer is already claimed
    )

    private fun retryOrFail(attempts: Int, phoneNow: Long, arrivalMs: Long?, slowTail: Boolean = false): RowResult {
        val next = attempts + 1
        return if (arrivalMs == null || phoneNow - arrivalMs > GIVE_UP_AFTER_MS) {
            RowResult(NativePaymentDatabase.OFFER_FAILED, null, null, next)
        } else {
            val backoff = if (slowTail && attempts >= BACKOFF_MS.size) {
                DENIED_SLOW_RETRY_MS
            } else {
                BACKOFF_MS[attempts.coerceIn(0, BACKOFF_MS.size - 1)]
            }
            RowResult(NativePaymentDatabase.OFFER_RETRY, null, phoneNow + backoff, next)
        }
    }

    /** C7: quota exhausted → this row waits out the whole pause (kept in SQLite, never dropped). */
    private fun quotaWait(attempts: Int, phoneNow: Long, arrivalMs: Long?): RowResult {
        val next = attempts + 1
        return if (arrivalMs == null || phoneNow - arrivalMs > GIVE_UP_AFTER_MS) {
            RowResult(NativePaymentDatabase.OFFER_FAILED, null, null, next)
        } else {
            RowResult(NativePaymentDatabase.OFFER_RETRY, null, phoneNow + QuotaPause.PAUSE_MS, next)
        }
    }

    private suspend fun publishOne(
        context: Context,
        firestore: FirebaseFirestore,
        row: Map<String, Any?>,
        businessId: String,
        authUid: String,
        offset: Long,
        attempts: Int,
    ): RowResult {
        val amount = row[NativePaymentDatabase.COL_AMOUNT] as? Long
        val bank = PaymentMatcher.bankForProvider(row[NativePaymentDatabase.COL_PROVIDER] as? String)
        val reference = (row[NativePaymentDatabase.COL_TXN_ID] as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val paidAt = row[NativePaymentDatabase.COL_MATCH_PAID_AT] as? Long
        val candidates = OfferPlanner.decodeCandidates(row[NativePaymentDatabase.COL_MATCH_CANDIDATES] as? String)
        // Nothing to offer: decided locally, no network.
        if (amount == null || bank == null || reference == null || paidAt == null || candidates.isEmpty()) {
            return RowResult(NativePaymentDatabase.OFFER_LATE, null, null, attempts)
        }

        val offerId = OfferPlanner.offerId(businessId, reference)
        // Too old for any live request. R4 first: an earlier commit whose result was never saved
        // (app killed) must be recorded as published, not as late (review 2026-10-26).
        if (paidAt < System.currentTimeMillis() + offset - OfferPlanner.WINDOW_MS) {
            if (!simAllowed(context, authUid, "PUBLISH_RECONCILE")) {
                return RowResult(STATE_SIM_ABORT, null, null, attempts)
            }
            return reconcileOld(Refs(firestore, businessId, offerId, amount, bank), offerId, attempts, arrivalOf(row))
        }
        val code = PaymentMatcher.verificationCode(row[NativePaymentDatabase.COL_SENDER_ACCOUNT] as? String, reference, bank)
        val new = OfferPlanner.NewOffer(
            offerId = offerId,
            amountMinor = amount,
            bank = bank,
            paidAtMs = paidAt,
            wantOneTap = row[NativePaymentDatabase.COL_MATCH_STATUS] == NativePaymentDatabase.MATCH_ONE_TAP,
            code = code,
            candidates = candidates,
        )
        val payerName = (row[NativePaymentDatabase.COL_SENDER] as? String)?.trim()?.take(MAX_PAYER_NAME)
        val firstName = OfferPlanner.firstNameHint(row[NativePaymentDatabase.COL_SENDER] as? String)
        val refs = Refs(firestore, businessId, offerId, amount, bank)

        // Last local check before the Firestore transaction; a pause never increments the
        // row's network-attempt counter, and a new SIM also runs the offline sign-out.
        if (!simAllowed(context, authUid, "PUBLISH_TRANSACTION")) {
            return RowResult(STATE_SIM_ABORT, null, null, attempts)
        }
        return try {
            val tx = withTimeout(NETWORK_TIMEOUT_MS) {
                firestore.runTransaction { t -> runPlan(t, refs, new, businessId, payerName, offset) }.await()
            }
            val receipt = receiptFields(
                reference,
                payerName,
                OfferPlanner.maskAccount(row[NativePaymentDatabase.COL_SENDER_ACCOUNT] as? String),
            )
            if (simAllowed(context, authUid, "PUBLISH_SIDE_WRITES")) {
                startSideWrites(refs, offerId, tx.plan, tx.ownStatus, firstName, receipt)
            }
            // Timing only (ms since the SMS reached this phone): no id, name, amount or code.
            val arrival = row[NativePaymentDatabase.COL_SOURCE_TIME] as? Long
            if (arrival != null && tx.plan.outcome == OfferPlanner.Outcome.PUBLISH) {
                Log.i(TAG, "OFFER_TIMING smsToOfferMs=${System.currentTimeMillis() - arrival} status=${tx.plan.status}")
            }
            toRowResult(tx, offerId, attempts).copy(reached = true)
        } catch (e: TimeoutCancellationException) {
            // The commit may still land: the retry then finds the offer (ALREADY_PUBLISHED, R4).
            Log.w(TAG, "OFFER_PUBLISH_TIMEOUT action=RETRY")
            retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row))
        } catch (e: CancellationException) {
            throw e
        } catch (e: FirebaseFirestoreException) {
            if (e.code == FirebaseFirestoreException.Code.PERMISSION_DENIED) {
                when (OwnerDeviceDisplacement.classifyDenialAndHandleIfDisplaced(context, firestore, authUid)) {
                    OwnerDeviceDisplacement.DenialStatus.DISPLACED -> {
                        Log.w(TAG, "OFFER_PUBLISH_STOPPED reason=OWNER_DISPLACED")
                        return RowResult(STATE_DISPLACED_ABORT, null, null, attempts, reached = true)
                    }
                    OwnerDeviceDisplacement.DenialStatus.PENDING_ACTIVATION -> {
                        // Same phone mid-PIN/Forgot-PIN OTP flow before pointer claim finishes:
                        // retry transiently without marking OFFER_DENIED.
                        return retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row))
                    }
                    OwnerDeviceDisplacement.DenialStatus.NOT_DISPLACED -> Unit
                }
                if (!simAllowed(context, authUid, "PUBLISH_DOWNGRADE")) {
                    return RowResult(STATE_SIM_ABORT, null, null, attempts)
                }
                // The rules said no (daily limit, or anything else) → owner review. Q3 must still hold.
                Log.w(TAG, "OFFER_PUBLISH_DENIED action=OWNER_REVIEW")
                if (safetyDowngrade(firestore, refs, offset, code)) {
                    RowResult(NativePaymentDatabase.OFFER_DENIED, null, null, attempts + 1)
                } else if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
                    // The downgrade hit the quota: nothing can be written before the pause ends.
                    quotaWait(attempts, System.currentTimeMillis(), arrivalOf(row))
                } else {
                    // Q3 not yet guaranteed for earlier offers → try again (bounded; slower
                    // after the fast steps, C7).
                    retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row), slowTail = true)
                }
            } else if (QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())) {
                Log.w(TAG, "OFFER_PUBLISH_QUOTA action=PAUSE_30_MIN")
                quotaWait(attempts, System.currentTimeMillis(), arrivalOf(row))
            } else {
                Log.w(TAG, "OFFER_PUBLISH_FAILED code=${e.code} action=RETRY")
                retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row))
            }
        } catch (e: Exception) {
            if (QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())) {
                Log.w(TAG, "OFFER_PUBLISH_QUOTA action=PAUSE_30_MIN")
                quotaWait(attempts, System.currentTimeMillis(), arrivalOf(row))
            } else {
                Log.w(TAG, "OFFER_PUBLISH_FAILED error=${e.javaClass.simpleName} action=RETRY")
                retryOrFail(attempts, System.currentTimeMillis(), arrivalOf(row))
            }
        }
    }

    private fun toRowResult(tx: TxResult, offerId: String, attempts: Int): RowResult {
        val plan = tx.plan
        return when (plan.outcome) {
            OfferPlanner.Outcome.PUBLISH ->
                RowResult(
                    plan.status ?: NativePaymentDatabase.OFFER_PUBLISHED, offerId, null, attempts + 1,
                    claimedBy = if (plan.status == NativePaymentDatabase.OFFER_CLAIMED) plan.claimedBy else null,
                )
            OfferPlanner.Outcome.ALREADY_PUBLISHED -> {
                val state = when (tx.ownStatus) {
                    OfferPlanner.STATUS_OPEN -> NativePaymentDatabase.OFFER_OPEN
                    OfferPlanner.STATUS_REVIEW -> NativePaymentDatabase.OFFER_REVIEW
                    OfferPlanner.STATUS_CLAIMED -> NativePaymentDatabase.OFFER_CLAIMED
                    else -> NativePaymentDatabase.OFFER_PUBLISHED
                }
                RowResult(
                    state, offerId, null, attempts + 1,
                    claimedBy = if (state == NativePaymentDatabase.OFFER_CLAIMED) tx.ownClaimedBy else null,
                )
            }
            OfferPlanner.Outcome.LATE -> RowResult(NativePaymentDatabase.OFFER_LATE, null, null, attempts + 1)
            OfferPlanner.Outcome.NO_CODE -> RowResult(NativePaymentDatabase.OFFER_NO_CODE, null, null, attempts + 1)
            OfferPlanner.Outcome.OVERFLOW -> RowResult(NativePaymentDatabase.OFFER_OVERFLOW, null, null, attempts + 1)
            OfferPlanner.Outcome.TRY_LATER -> {
                val wait = ((plan.retryAtServerMs ?: tx.serverNowMs) - tx.serverNowMs).coerceAtLeast(0L)
                RowResult(NativePaymentDatabase.OFFER_RETRY, null, System.currentTimeMillis() + wait, attempts)
            }
        }
    }

    /** Inside the transaction: read by id only, decide, write. May run several times (contention). */
    private fun runPlan(
        t: Transaction,
        refs: Refs,
        new: OfferPlanner.NewOffer,
        businessId: String,
        payerName: String?,
        offset: Long,
    ): TxResult {
        val own = t.get(refs.offer)
        val serverNowAtStart = System.currentTimeMillis() + offset
        if (own.exists()) {
            return TxResult(
                OfferPlanner.Plan(OfferPlanner.Outcome.ALREADY_PUBLISHED),
                own.getString("status"),
                serverNowAtStart,
                own.getString("claimedBy"),
            )
        }
        val counterSnap = t.get(refs.counter)
        val indexSnap = t.get(refs.index)
        val entries = readEntries(indexSnap)
        val serverNow = System.currentTimeMillis() + offset
        val existing = HashMap<String, OfferPlanner.ExistingOffer>()
        for (entry in OfferPlanner.liveEntries(entries, serverNow)) {
            if (entry.offerId == new.offerId || existing.containsKey(entry.offerId)) continue
            val o = t.get(refs.offerDoc(entry.offerId))
            if (!o.exists()) continue
            existing[entry.offerId] = readExisting(t, refs, entry.offerId, o)
        }
        val requests = HashMap<String, OfferPlanner.RemoteRequest>()
        for (c in new.candidates.distinctBy { it.requestId }.take(OfferPlanner.MAX_CANDIDATES)) {
            requests[c.requestId] = toRemote(c.requestId, t.get(refs.requestDoc(c.requestId)))
        }
        readOtherRequests(t, refs, existing.values, requests)
        val day = counterSnap.get("day") as? Long
        val count = counterSnap.get("count") as? Long
        val counter = if (counterSnap.exists() && day != null && count != null) OfferPlanner.Counter(day, count) else null
        val overflowUntil = indexSnap.getTimestamp("overflowUntil")?.toDate()?.time

        val plan = OfferPlanner.plan(new, false, serverNow, requests, entries, overflowUntil, existing, counter)
        write(t, refs, plan, new, businessId, payerName)
        return TxResult(plan, null, serverNow)
    }

    private fun write(
        t: Transaction,
        refs: Refs,
        plan: OfferPlanner.Plan,
        new: OfferPlanner.NewOffer,
        businessId: String,
        payerName: String?,
    ) {
        for (id in plan.downgrade) {
            t.update(refs.offerDoc(id), downgradeFields())
        }
        for (id in plan.review) {
            t.update(
                refs.offerDoc(id),
                downgradeFields() + mapOf(
                    "status" to OfferPlanner.STATUS_REVIEW,
                    "reviewReason" to OfferPlanner.REASON_EQUAL_CODE,
                ),
            )
        }
        plan.indexEntries?.let { entries ->
            val data = hashMapOf<String, Any>(
                "entries" to entries.map { mapOf("id" to it.offerId, "at" to Timestamp(Date(it.paidAtMs))) },
                "updatedAt" to FieldValue.serverTimestamp(),
            )
            plan.overflowUntilMs?.let { data["overflowUntil"] = Timestamp(Date(it)) }
            t.set(refs.index, data) // full overwrite: a past overflowUntil disappears
        }
        if (plan.outcome != OfferPlanner.Outcome.PUBLISH) return

        val code = new.code ?: return
        val counter = plan.counter ?: return
        val status = plan.status ?: return
        val mode = plan.mode ?: return
        val offer = hashMapOf<String, Any>(
            "offerId" to new.offerId,
            "businessId" to businessId,
            "amountMinor" to new.amountMinor,
            "bank" to new.bank,
            "paidAt" to Timestamp(Date(new.paidAtMs)),
            "mode" to mode,
            "codeKind" to OfferPlanner.kindName(code.kind),
            "candidateRequestIds" to plan.candidates.map { it.requestId },
            "candidateEmployeeIds" to plan.candidates.map { it.employeeId }.distinct(),
            "status" to status,
            "createdAt" to FieldValue.serverTimestamp(),
        )
        // §3j: the payer name is shown only for an open name check (ONE_TAP).
        if (mode == OfferPlanner.MODE_ONE_TAP && status == OfferPlanner.STATUS_OPEN && !payerName.isNullOrEmpty()) {
            offer["payerName"] = payerName
        }
        if (status == OfferPlanner.STATUS_REVIEW) offer["reviewReason"] = plan.reviewReason ?: OfferPlanner.REASON_EQUAL_CODE
        val claimedRequestId = plan.claimedRequestId
        val claimedBy = plan.claimedBy
        if (status == OfferPlanner.STATUS_CLAIMED) {
            // Rules re-check that this request's entry equals the secret written below.
            // Never commit a half plan: aborting the transaction → bounded RETRY.
            if (claimedRequestId == null || claimedBy == null) throw IllegalStateException("claimed plan without request")
            offer["claimedRequestId"] = claimedRequestId
            offer["claimedBy"] = claimedBy
            offer["claimedAt"] = FieldValue.serverTimestamp()
            offer["autoMatched"] = true
            t.update(
                refs.requestDoc(claimedRequestId),
                mapOf(
                    "status" to "confirmed",
                    "matchedOfferId" to new.offerId,
                    "matchedAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
        }
        t.set(refs.offer, offer)
        t.set(refs.secret, mapOf("kind" to OfferPlanner.kindName(code.kind), "code" to code.value))
        t.set(
            refs.counter,
            mapOf(
                "day" to counter.day,
                "count" to counter.count,
                "lastOfferId" to new.offerId,
                "updatedAt" to FieldValue.serverTimestamp(),
            ),
        )
    }

    /**
     * Owner 2026-10-31/11-01 (§7k/§7l): side documents, never in the offer and never in the
     * money transaction (its rules already use most of their 20 document reads):
     * - `offerHints/{id}` first name — readable with `showNames` (2+ similar open payments for
     *   the employee's request, or one payment for 2+ equal open requests — owner 2026-11-02)
     *   or by the employee who claimed it;
     * - `offerReceipts/{id}` last 4 reference characters — readable ONLY by the employee who
     *   claimed it, after the claim (before it, the reference may be the code itself);
     * - `showNames` / `sameCode` flags on the open offers concerned.
     * Not awaited (2026-11-01: a slow network must not hold the run lock and delay the next
     * payment): Firestore keeps unsent writes on the phone and sends them when it can. If one
     * fails (old rules, offer already claimed), the employee just sees "ደንበኛ" / no receipt —
     * the offer and the claim are never affected.
     */
    private fun startSideWrites(
        refs: Refs,
        offerId: String,
        plan: OfferPlanner.Plan,
        ownStatus: String?,
        firstName: String?,
        receipt: Map<String, Any>?,
    ) {
        val writes = ArrayList<Task<Void>>()
        try {
            // A commit whose answer was lost comes back as ALREADY_PUBLISHED: its side documents
            // may be missing (rules refuse a second copy, so writing again is harmless).
            val recover = plan.outcome == OfferPlanner.Outcome.ALREADY_PUBLISHED &&
                (ownStatus == OfferPlanner.STATUS_OPEN || ownStatus == OfferPlanner.STATUS_CLAIMED)
            val fresh = plan.outcome == OfferPlanner.Outcome.PUBLISH && plan.status == OfferPlanner.STATUS_OPEN
            if (!recover && !fresh) return
            if (firstName != null) {
                writes += refs.hintDoc(offerId).set(mapOf("firstName" to firstName, "createdAt" to FieldValue.serverTimestamp()))
            }
            if (receipt != null) {
                writes += refs.receiptDoc(offerId).set(receipt + ("createdAt" to FieldValue.serverTimestamp()))
            }
            if (fresh && plan.nameThis) {
                // Issued after the hint (one client keeps write order); each offer alone, so one
                // claimed meanwhile (denied) does not stop the others.
                val same = plan.sameCode.toSet()
                val key = plan.sameCodeKey
                for (id in plan.showNames + offerId) {
                    val flag = hashMapOf<String, Any>("showNames" to true, "updatedAt" to FieldValue.serverTimestamp())
                    if (same.isNotEmpty() && (id in same || id == offerId)) {
                        flag["sameCode"] = true
                        if (key != null) flag["sameCodeKey"] = key
                    }
                    writes += refs.offerDoc(id).update(flag)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "OFFER_SIDE_WRITE_FAILED error=${e.javaClass.simpleName}")
        }
        for (w in writes) {
            w.addOnFailureListener { e -> Log.w(TAG, "OFFER_SIDE_WRITE_FAILED error=${e.javaClass.simpleName} action=NAME_NOT_SHOWN") }
        }
    }

    /**
     * Owner 2026-11-01/11-03 (O85): what the claimer sees AFTER his claim (rules: only him) —
     * last 4 reference characters (kept for older employee apps), the full reference, the full
     * payer name and the masked account. Null when there is no reference tail. Never logged.
     */
    internal fun receiptFields(reference: String?, payerName: String?, maskedAccount: String?): Map<String, Any>? {
        val tail = refTail(reference) ?: return null
        val out = hashMapOf<String, Any>("refTail" to tail)
        OfferPlanner.receiptReference(reference)?.let { out["reference"] = it }
        payerName?.trim()?.take(MAX_PAYER_NAME)?.takeIf { it.isNotEmpty() }?.let { out["payerName"] = it }
        maskedAccount?.let { out["payerAccount"] = it }
        return out
    }

    /** Last 4 letters/digits of the reference, upper case; null when shorter. Never logged. */
    internal fun refTail(reference: String?): String? {
        val clean = reference?.filter { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' }?.uppercase() ?: return null
        return if (clean.length >= 4) clean.takeLast(4) else null
    }

    private fun downgradeFields(): Map<String, Any> = mapOf(
        "mode" to OfferPlanner.MODE_LAST_FOUR,
        "payerName" to FieldValue.delete(),
        "updatedAt" to FieldValue.serverTimestamp(),
    )

    /**
     * Owner 2026-11-03 (part 2, issue 2): a claimed offer is final — its secret is not read
     * (one read less) and the planner drops it from the index.
     */
    private fun readExisting(t: Transaction, refs: Refs, id: String, o: DocumentSnapshot): OfferPlanner.ExistingOffer =
        if (o.getString("status") == OfferPlanner.STATUS_CLAIMED) {
            OfferPlanner.ExistingOffer(id, OfferPlanner.STATUS_CLAIMED, o.getString("mode"), null, null)
        } else {
            toExisting(id, o, t.get(refs.secretDoc(id)))
        }

    private fun toExisting(id: String, o: DocumentSnapshot, s: DocumentSnapshot) = OfferPlanner.ExistingOffer(
        id, o.getString("status"), o.getString("mode"), s.getString("kind"), s.getString("code"),
        (o.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>().orEmpty(),
        o.getTimestamp("createdAt")?.toDate()?.time,
    )

    /** A missing request becomes all-null fields: never claimable, never live. */
    private fun toRemote(id: String, r: DocumentSnapshot): OfferPlanner.RemoteRequest =
        if (!r.exists()) {
            OfferPlanner.RemoteRequest(id, null, null, null, null, null, 0)
        } else {
            OfferPlanner.RemoteRequest(
                requestId = id,
                employeeId = r.getString("employeeId"),
                status = r.getString("status"),
                amountMinor = r.get("amountMinor") as? Long,
                bank = r.getString("bank"),
                createdAtMs = r.getTimestamp("createdAt")?.toDate()?.time,
                extensions = ((r.get("extensions") as? Long) ?: 0L).toInt(),
                // Owner 2026-11-01 (§7l): up to 3 entries per request.
                attempts = listOfNotNull(r.getString("attempt1"), r.getString("attempt2"), r.getString("attempt3")),
            )
        }

    /** Requests of earlier open / review offers, by id, within [MAX_OTHER_REQUEST_READS]. */
    private fun readOtherRequests(
        t: Transaction,
        refs: Refs,
        offers: Collection<OfferPlanner.ExistingOffer>,
        into: MutableMap<String, OfferPlanner.RemoteRequest>,
    ) {
        var reads = 0
        for (o in offers) {
            if (o.status != OfferPlanner.STATUS_OPEN && o.status != OfferPlanner.STATUS_REVIEW) continue
            for (id in o.candidateRequestIds) {
                if (into.containsKey(id) || id.isBlank() || id.contains('/')) continue
                if (reads >= MAX_OTHER_REQUEST_READS) return
                into[id] = toRemote(id, t.get(refs.requestDoc(id)))
                reads++
            }
        }
    }

    private fun readEntries(index: DocumentSnapshot): List<OfferPlanner.IndexEntry> {
        if (!index.exists()) return emptyList()
        val raw = index.get("entries") as? List<*> ?: return emptyList()
        return raw.mapNotNull { item ->
            val map = item as? Map<*, *> ?: return@mapNotNull null
            val id = map["id"] as? String ?: return@mapNotNull null
            val at = (map["at"] as? Timestamp)?.toDate()?.time ?: return@mapNotNull null
            OfferPlanner.IndexEntry(id, at)
        }
    }

    /** One read by id: an old row whose offer exists keeps its published state; else LATE. */
    private suspend fun reconcileOld(refs: Refs, offerId: String, attempts: Int, arrivalMs: Long?): RowResult {
        return try {
            val snap = withTimeout(NETWORK_TIMEOUT_MS) { refs.offer.get(Source.SERVER).await() }
            if (!snap.exists()) {
                RowResult(NativePaymentDatabase.OFFER_LATE, null, null, attempts, reached = true)
            } else {
                val state = when (snap.getString("status")) {
                    OfferPlanner.STATUS_OPEN -> NativePaymentDatabase.OFFER_OPEN
                    OfferPlanner.STATUS_REVIEW -> NativePaymentDatabase.OFFER_REVIEW
                    OfferPlanner.STATUS_CLAIMED -> NativePaymentDatabase.OFFER_CLAIMED
                    else -> NativePaymentDatabase.OFFER_PUBLISHED
                }
                RowResult(
                    state, offerId, null, attempts, reached = true,
                    claimedBy = if (state == NativePaymentDatabase.OFFER_CLAIMED) snap.getString("claimedBy") else null,
                )
            }
        } catch (e: TimeoutCancellationException) {
            retryOrFail(attempts, System.currentTimeMillis(), arrivalMs)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            if (QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())) {
                Log.w(TAG, "OFFER_RECONCILE_QUOTA action=PAUSE_30_MIN")
                quotaWait(attempts, System.currentTimeMillis(), arrivalMs)
            } else {
                Log.w(TAG, "OFFER_RECONCILE_FAILED error=${e.javaClass.simpleName} action=RETRY")
                retryOrFail(attempts, System.currentTimeMillis(), arrivalMs)
            }
        }
    }

    /** Result of [appendCandidate]; [offerStatus] = what the server holds (null = unknown/missing). */
    class AppendResult(
        val appended: Boolean,
        val offerStatus: String?,
        val failed: Boolean = false,
        /** Refused for the whole offer (equal code / Q3 / quarantine): try no other request now. */
        val unsafe: Boolean = false,
        /** §7t: who confirmed it, when [offerStatus] is claimed. */
        val claimedBy: String? = null,
        /** PR 2: no SIM-eligible append; keep every row unchanged for a later run. */
        val simPaused: Boolean = false,
        /** PR 1: true when another owner phone took over; stop all remaining work. */
        val displaced: Boolean = false,
    )

    /**
     * Owner 2026-11-03 (part 2, issue 1 / O91): one transaction that adds request [c] to the
     * still OPEN offer [offerId] — no new offer, no daily count, no index change, no secret.
     * [OfferPlanner.planAppend] decides from documents read by id here; firestore.rules
     * (isOwnerCandidateAppend) re-checks every condition. Never throws.
     */
    suspend fun appendCandidate(
        context: Context,
        firestore: FirebaseFirestore,
        businessId: String,
        authUid: String,
        offerId: String,
        c: OfferPlanner.Candidate,
        offset: Long,
    ): AppendResult {
        if (businessId.isBlank() || offerId.isBlank() || c.requestId.isBlank() || c.requestId.contains('/')) {
            return AppendResult(false, null)
        }
        if (!simAllowed(context, authUid, "APPEND_TRANSACTION")) {
            return AppendResult(false, null, simPaused = true)
        }
        val business = firestore.collection("businesses").document(businessId)
        val offerRef = business.collection("offers").document(offerId)
        fun requestRef(id: String) = business.collection("paymentRequests").document(id)
        return try {
            withTimeout(NETWORK_TIMEOUT_MS) {
                firestore.runTransaction { t ->
                    val o = t.get(offerRef)
                    if (!o.exists()) return@runTransaction AppendResult(false, null)
                    val target = OfferPlanner.AppendTarget(
                        offerId = offerId,
                        status = o.getString("status"),
                        mode = o.getString("mode"),
                        amountMinor = o.get("amountMinor") as? Long,
                        bank = o.getString("bank"),
                        paidAtMs = o.getTimestamp("paidAt")?.toDate()?.time,
                        candidateRequestIds = (o.get("candidateRequestIds") as? List<*>)?.filterIsInstance<String>().orEmpty(),
                        candidateEmployeeIds = (o.get("candidateEmployeeIds") as? List<*>)?.filterIsInstance<String>().orEmpty(),
                        showNames = o.getBoolean("showNames") == true,
                    )
                    if (target.status != OfferPlanner.STATUS_OPEN) {
                        return@runTransaction AppendResult(false, target.status, claimedBy = o.getString("claimedBy"))
                    }
                    val amount = target.amountMinor ?: return@runTransaction AppendResult(false, target.status)
                    val bank = target.bank ?: return@runTransaction AppendResult(false, target.status)
                    // Review 2026-11-03: the same protections as at publish (equal code, Q3,
                    // quarantine), read in THIS transaction — else refuse.
                    val refs = Refs(firestore, businessId, offerId, amount, bank)
                    val indexSnap = t.get(refs.index)
                    val own = t.get(refs.secret)
                    val checkNow = System.currentTimeMillis() + offset
                    val entries = readEntries(indexSnap)
                    val existing = HashMap<String, OfferPlanner.ExistingOffer>()
                    for (entry in OfferPlanner.liveEntries(entries, checkNow)) {
                        if (entry.offerId == offerId || existing.containsKey(entry.offerId)) continue
                        val other = t.get(refs.offerDoc(entry.offerId))
                        if (other.exists()) existing[entry.offerId] = readExisting(t, refs, entry.offerId, other)
                    }
                    val safe = OfferPlanner.appendSafe(
                        offerId,
                        own.getString("kind"),
                        own.getString("code"),
                        entries,
                        existing,
                        indexSnap.getTimestamp("overflowUntil")?.toDate()?.time,
                        checkNow,
                    )
                    if (!safe) return@runTransaction AppendResult(false, target.status, unsafe = true)
                    val request = toRemote(c.requestId, t.get(requestRef(c.requestId)))
                    val others = HashMap<String, OfferPlanner.RemoteRequest>()
                    for (id in target.candidateRequestIds.take(OfferPlanner.MAX_CANDIDATES)) {
                        if (id.isBlank() || id.contains('/')) continue
                        others[id] = toRemote(id, t.get(requestRef(id)))
                    }
                    val serverNow = System.currentTimeMillis() + offset
                    val plan = OfferPlanner.planAppend(target, c, request, others, serverNow)
                        ?: return@runTransaction AppendResult(false, target.status)
                    val update = hashMapOf<String, Any>(
                        "candidateRequestIds" to plan.requestIds,
                        "candidateEmployeeIds" to plan.employeeIds,
                        "updatedAt" to FieldValue.serverTimestamp(),
                    )
                    if (plan.downgrade) {
                        update["mode"] = OfferPlanner.MODE_LAST_FOUR
                        update["payerName"] = FieldValue.delete()
                    }
                    if (plan.showNames && !target.showNames) update["showNames"] = true
                    t.update(offerRef, update)
                    AppendResult(true, target.status)
                }.await()
            }
        } catch (e: CancellationException) {
            if (e !is TimeoutCancellationException) throw e
            Log.w(TAG, "OFFER_APPEND_TIMEOUT")
            AppendResult(false, null, failed = true)
        } catch (e: FirebaseFirestoreException) {
            if (e.code == FirebaseFirestoreException.Code.PERMISSION_DENIED) {
                when (OwnerDeviceDisplacement.classifyDenialAndHandleIfDisplaced(context, firestore, authUid)) {
                    OwnerDeviceDisplacement.DenialStatus.DISPLACED -> {
                        Log.w(TAG, "OFFER_APPEND_STOPPED reason=OWNER_DISPLACED")
                        return AppendResult(false, null, displaced = true)
                    }
                    OwnerDeviceDisplacement.DenialStatus.PENDING_ACTIVATION -> {
                        return AppendResult(false, null, failed = true)
                    }
                    OwnerDeviceDisplacement.DenialStatus.NOT_DISPLACED -> Unit
                }
                // The rules said no (raced with a claim, employee removed …): nothing changed;
                // only this request is skipped.
                Log.w(TAG, "OFFER_APPEND_DENIED")
                AppendResult(false, null)
            } else {
                QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
                Log.w(TAG, "OFFER_APPEND_FAILED code=${e.code}")
                AppendResult(false, null, failed = true)
            }
        } catch (e: Exception) {
            Log.w(TAG, "OFFER_APPEND_FAILED error=${e.javaClass.simpleName}")
            AppendResult(false, null, failed = true)
        }
    }

    /** After a denied publish: keep Q3 and §3q true for offers already out there. True = done. */
    private suspend fun safetyDowngrade(
        firestore: FirebaseFirestore,
        refs: Refs,
        offset: Long,
        code: PaymentMatcher.VerificationCode?,
    ): Boolean {
        return try {
            val changed = withTimeout(NETWORK_TIMEOUT_MS) {
                firestore.runTransaction { t ->
                    val index = t.get(refs.index)
                    val serverNow = System.currentTimeMillis() + offset
                    val entries = readEntries(index)
                    val existing = HashMap<String, OfferPlanner.ExistingOffer>()
                    for (entry in OfferPlanner.liveEntries(entries, serverNow)) {
                        val o = t.get(refs.offerDoc(entry.offerId))
                        if (o.exists()) existing[entry.offerId] = readExisting(t, refs, entry.offerId, o)
                    }
                    val requests = HashMap<String, OfferPlanner.RemoteRequest>()
                    readOtherRequests(t, refs, existing.values, requests)
                    val plan = OfferPlanner.safetyDowngrade(entries, existing, code, serverNow, requests)
                    for (id in plan.downgrade) t.update(refs.offerDoc(id), downgradeFields())
                    for (id in plan.review) {
                        t.update(
                            refs.offerDoc(id),
                            downgradeFields() + mapOf(
                                "status" to OfferPlanner.STATUS_REVIEW,
                                "reviewReason" to OfferPlanner.REASON_EQUAL_CODE,
                            ),
                        )
                    }
                    plan.downgrade.size + plan.review.size
                }.await()
            }
            Log.i(TAG, "OFFER_SAFETY_DOWNGRADE changed=$changed")
            true
        } catch (e: CancellationException) {
            if (e !is TimeoutCancellationException) throw e
            Log.w(TAG, "OFFER_SAFETY_DOWNGRADE_TIMEOUT")
            false
        } catch (e: Exception) {
            QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
            Log.w(TAG, "OFFER_SAFETY_DOWNGRADE_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }
}
