package com.example.paybirr

import android.content.Context
import android.os.SystemClock
import android.util.Log
import com.google.firebase.Timestamp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.Source
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout
import java.util.Date

/**
 * Step 4 / Task 6 part A — runs on the OWNER's phone inside background work (never on the
 * UI thread, never in the notification listener). Reads this shop's recent payment
 * requests and accepted-employee count once, lets [PaymentMatcher] decide ONE_TAP /
 * LAST_FOUR, and stores the decision in SQLite only.
 *
 * Part A writes nothing to Firestore and does not change what is uploaded (part C does).
 * Any error leaves rows undecided for the next run: it never crashes and never blocks sync.
 * Logs carry counts/enums only — no name, amount, reference, phone digits or id.
 */
object PaymentMatchRunner {
    private const val TAG = "PaybirrMatch"

    private const val PAGE_SIZE = 10L // firestore.rules: paymentRequests list limit <= 10
    private const val MAX_PAGES = 3 // Firestore read budget per run
    private const val MAX_ROWS_PER_RUN = 20
    private const val NETWORK_TIMEOUT_MS = 15_000L

    // Only for the "taken requests" lookup; saveMatchDecision re-checks every row anyway.
    private const val LOOKBACK_MS = 48L * 60L * 60L * 1000L

    // Earlier offers that can still compete for a live request (phone clock, generous margin).
    private const val OFFER_LOOKBACK_MS = PaymentMatcher.MAX_LIFE_MS + 2L * PaymentMatcher.GRACE_BEFORE_REQUEST_MS +
        10L * 60L * 1000L

    // 2 = "more than one": enough to tell 1 employee from several.
    private const val EMPLOYEE_COUNT_LIMIT = 2L

    // One query covers payments at most this far apart; the rest wait for a later run.
    private const val MAX_CLUSTER_SPAN_MS = 2L * 60L * 60L * 1000L


    // A request may be sent up to the grace AFTER the payment: first check + the F2 rechecks
    // (PaymentMatcher.NO_CANDIDATE_RECHECKS_MS) + 2 spare, so a clock re-reading never ends the
    // window early; the time window is the real bound, this only stops a pathological loop.
    // 2026-11-01: +12 spare — a request arriving (owner listener) makes rechecks due at once.
    private val MAX_ATTEMPTS = 1 + PaymentMatcher.NO_CANDIDATE_RECHECKS_MS.size + 12
    private const val RECHECK_MARGIN_MS = 15_000L

    // F3: one forced ID-token refresh serves the match run, the publish step and the
    // rechecks of the next minutes. 2026-11-01: 30 min (was 5) — the sample is kept on the
    // monotonic elapsedRealtime clock, so a phone-clock change cannot skew it, and the first
    // SMS after a quiet spell no longer waits for a token refresh.
    private const val CLOCK_CACHE_MS = 30L * 60L * 1000L
    @Volatile private var clockSample: ServerClockSample? = null

    // AWAIT_EXTENSION rechecks: each request can open at most 2 [+5] decisions, so a few
    // checks suffice; afterwards the row goes to owner review (never loops).
    private const val MAX_AWAIT_ATTEMPTS = 6

    private class Row(
        val id: String,
        val amountMinor: Long,
        val bank: String,
        val arrivalMs: Long, // phone clock when the SMS notification arrived
        val bankTimeMs: Long?, // time printed in the SMS (server frame), if any
        val attempts: Int,
        val captureElapsed: Long?,
        val captureBoot: Long?,
    )

    private class Fetched(val requests: List<PaymentMatcher.Request>, val complete: Boolean)

    /**
     * [decided] rows were stored; [more] = undecided rows remain beyond this run;
     * [failed] = a network/clock error stopped the run (the worker retries with backoff).
     */
    class RunResult(
        val decided: Int,
        val more: Boolean,
        val failed: Boolean = false,
        /** 2026-11-01: the server answered in this run (only then is "check internet" cleared). */
        val reached: Boolean = false,
    )

    // WORK_NOW and WORK_LATER are different unique works and may run at the same time.
    // Q3 (downgrade) + saving must see one consistent SQLite state → one run at a time.
    private val runLock = Mutex()

    /** §7t: OfferStatusWatch judges expiry under the same lock, never between O91 appends. */
    internal suspend fun <T> withRunLock(block: suspend () -> T): T = runLock.withLock { block() }

    // §7t E6 (owner 2026-11-03): a payment captured this recently and still undecided is new
    // work; O91 appends and owner-screen status reads wait for the next pass.
    internal const val NEW_PAYMENT_MS = 10L * 60_000L

    suspend fun run(
        context: Context,
        firestore: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
    ): RunResult {
        // Task 9 Maintenance Mode (owner decision 2026-11-28): pause all Firestore matching
        // and offer publishing while Maintenance is active; locally captured rows stay safe in SQLite.
        if (RemotePatternSync.isMaintenanceEnabledBackground(context)) {
            Log.i(TAG, "MATCH_RUN_SKIPPED reason=MAINTENANCE")
            return RunResult(0, false, failed = false, reached = true)
        }
        // C7 (owner D7): Spark quota used up → no reads/writes until the pause ends. The worker
        // schedules the next run for the pause end (no 60 s loop). reached = the server did
        // answer (quota), so the owner is not told to check the internet.
        if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
            Log.i(TAG, "MATCH_RUN_SKIPPED reason=QUOTA_PAUSE")
            return RunResult(0, false, failed = true, reached = true)
        }
        // PR 2 SIM lock: while reading is paused (no permission, no/unfinished registration,
        // no SIM) nothing is shared with the employee either; rows stay safe in SQLite and
        // go out on the next run once the SIM check is OK. A new SIM signs out here too.
        val sim = SimLock.evaluateForCapture(context, authUid)
        if (sim != SimLock.Decision.OK) {
            Log.i(TAG, "MATCH_RUN_SKIPPED reason=SIM_LOCK_${sim.name}")
            return RunResult(0, false, failed = false, reached = false) // A6: no server asked
        }
        return try {
            runLock.withLock {
                // Review C7: a run that waited for the lock re-checks (the previous run may have
                // hit the quota or maintenance may have been switched ON meanwhile).
                if (RemotePatternSync.isMaintenanceEnabledBackground(context)) {
                    return@withLock RunResult(0, false, failed = false, reached = true)
                }
                if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
                    return@withLock RunResult(0, false, failed = true, reached = true)
                }
                // A run may have waited behind another run: re-check AFTER taking the lock,
                // before any matching read or local decision for this account.
                val lockedSim = SimLock.evaluateForCapture(context, authUid)
                if (lockedSim != SimLock.Decision.OK) {
                    Log.i(TAG, "MATCH_RUN_SKIPPED reason=SIM_LOCK_${lockedSim.name}")
                    return@withLock RunResult(0, false, failed = false, reached = false) // A6
                }
                val t0 = SystemClock.elapsedRealtime()
                val matched = try {
                    runInternal(context, firestore, sqliteDb, businessId, authUid)
                } catch (e: CancellationException) {
                    if (e is TimeoutCancellationException) RunResult(0, true, failed = true) else throw e
                } catch (e: Exception) {
                    QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
                    Log.e(TAG, "MATCH_RUN_FAILED error=${e.javaClass.simpleName} action=KEEP_UNDECIDED")
                    RunResult(0, true, failed = true)
                }
                // Matching can take time. Nothing decided above may be published or appended
                // unless the SAME current SIM check still passes at the sharing boundary.
                val shareSim = SimLock.evaluateForCapture(context, authUid)
                if (shareSim != SimLock.Decision.OK) {
                    Log.i(TAG, "MATCH_SHARE_SKIPPED reason=SIM_LOCK_${shareSim.name}")
                    return@withLock RunResult(
                        matched.decided,
                        false,
                        failed = false,
                        reached = matched.reached,
                    )
                }
                // Part B1: publish what this and earlier runs decided (same lock: one writer).
                // C7: no further network phase once the quota pause has started in this run.
                val skipped = RunResult(0, false, failed = true, reached = true)
                val t1 = SystemClock.elapsedRealtime()
                val published = if (QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L) {
                    OfferPublisher.PublishResult(0, false, failed = true)
                } else {
                    OfferPublisher.publishPending(context, firestore, sqliteDb, businessId, authUid)
                }
                if (EncryptedPrefsManager.getValidScope(context, authUid) == null) {
                    Log.i(TAG, "MATCH_RUN_STOPPED reason=SCOPE_CLEARED")
                    return@withLock RunResult(matched.decided + published.saved, false, failed = false, reached = true)
                }
                // O91 (owner 2026-11-03): a request made just after a payment was published.
                // Its progress / failure / leftover work schedules the next run like the rest.
                // E6: a newer payment waiting to be matched goes first (more = true → next pass).
                val t2 = SystemClock.elapsedRealtime()
                val newWork = sqliteDb.hasUndecided(businessId, authUid, System.currentTimeMillis() - NEW_PAYMENT_MS)
                val appended = when {
                    QuotaPause.remainingMs(SystemClock.elapsedRealtime()) > 0L -> skipped
                    newWork -> RunResult(0, true)
                    else -> appendLeftovers(context, firestore, sqliteDb, businessId, authUid)
                }
                val t3 = SystemClock.elapsedRealtime()
                // §7t timing only: no id, name, amount or code.
                Log.i(TAG, "MATCH_RUN_TIMING matchMs=${t1 - t0} publishMs=${t2 - t1} appendMs=${t3 - t2} appendYield=$newWork")
                val decided = matched.decided + published.saved + appended.decided
                // §7t: the owner screen re-reads at once instead of waiting for a timer.
                if (decided > 0) LedgerSignal.send(context)
                RunResult(
                    decided,
                    matched.more || published.more || appended.more,
                    matched.failed || published.failed || appended.failed,
                    matched.reached || published.reached || appended.reached,
                )
            }
        } catch (e: TimeoutCancellationException) {
            Log.w(TAG, "MATCH_RUN_TIMEOUT action=KEEP_UNDECIDED")
            RunResult(0, true, failed = true)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e(TAG, "MATCH_RUN_FAILED error=${e.javaClass.simpleName} action=KEEP_UNDECIDED")
            RunResult(0, true, failed = true)
        }
    }

    /**
     * When the next run should start (phone ms), or null for "wait for the next payment".
     * Bounded: a continuation needs progress, and RETRY rows become final after a few checks.
     */
    fun nextRunAt(result: RunResult, nextRetryAt: Long?, nowMs: Long): Long? = when {
        result.decided > 0 && result.more -> nowMs + CONTINUE_DELAY_MS
        nextRetryAt != null && nextRetryAt > nowMs -> nextRetryAt
        nextRetryAt != null && result.decided > 0 -> nowMs + CONTINUE_DELAY_MS
        else -> null
    }

    private const val CONTINUE_DELAY_MS = 10_000L

    // O91: a request fits a payment made at most 2 min before it and stays live ≤ 15 + 2 min,
    // so only offers paid in this window can still gain one (+1 min margin). Bounded.
    private const val APPEND_LOOKBACK_MS = PaymentMatcher.GRACE_BEFORE_REQUEST_MS + PaymentMatcher.MAX_LIFE_MS +
        PaymentMatcher.GRACE_AFTER_EXPIRY_MS + 60_000L
    private const val APPEND_ROWS = 10
    private const val MAX_APPENDS_PER_RUN = 3

    /**
     * Owner 2026-11-03 (part 2, issue 1 / O91): request #1 took payment A; payment B (same amount
     * + bank, published while only #1 was open) is left over; #2 is made a moment later. B is
     * added to #2 when #2 would have been named had it existed at publish time. Local rows
     * first — no network when no young open offer exists; one bounded request query otherwise;
     * one transaction per addition (at most [MAX_APPENDS_PER_RUN]). Never throws; nothing here
     * marks a payment paid — the employee still verifies with the code (rules decide).
     */
    private suspend fun appendLeftovers(
        context: Context,
        firestore: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
    ): RunResult {
        try {
            val appendSim = SimLock.evaluateForCapture(context, authUid)
            if (appendSim != SimLock.Decision.OK) {
                Log.i(TAG, "OFFER_APPEND_SKIPPED reason=SIM_LOCK_${appendSim.name}")
                return RunResult(0, false, failed = false, reached = false) // A6
            }
            val phoneNow = System.currentTimeMillis()
            val rows = sqliteDb.getOpenOfferRows(businessId, authUid, phoneNow - APPEND_LOOKBACK_MS, APPEND_ROWS)
            if (rows.isEmpty()) return RunResult(0, false)
            val offset = serverOffsetMs(authUid) ?: return RunResult(0, true, failed = true)
            val serverNow = System.currentTimeMillis() + offset
            class Open(
                val id: String,
                val offerId: String,
                val payment: PaymentMatcher.Payment,
                val candidates: List<OfferPlanner.Candidate>,
            )
            val open = rows.mapNotNull { row ->
                val id = row[NativePaymentDatabase.COL_ID] as? String ?: return@mapNotNull null
                val offerId = row[NativePaymentDatabase.COL_OFFER_ID] as? String ?: return@mapNotNull null
                val amount = row[NativePaymentDatabase.COL_AMOUNT] as? Long ?: return@mapNotNull null
                val bank = PaymentMatcher.bankForProvider(row[NativePaymentDatabase.COL_PROVIDER] as? String)
                    ?: return@mapNotNull null
                val paidAt = row[NativePaymentDatabase.COL_MATCH_PAID_AT] as? Long ?: return@mapNotNull null
                val arrival = row[NativePaymentDatabase.COL_SOURCE_TIME] as? Long ?: return@mapNotNull null
                val candidates = OfferPlanner.decodeCandidates(row[NativePaymentDatabase.COL_MATCH_CANDIDATES] as? String)
                if (paidAt < serverNow - APPEND_LOOKBACK_MS || candidates.isEmpty()) return@mapNotNull null
                if (candidates.size >= OfferPlanner.MAX_CANDIDATES) return@mapNotNull null
                // Arrival on the server clock (approximate; the rules check paidAt only).
                Open(id, offerId, PaymentMatcher.Payment(amount, bank, paidAt, arrival + offset), candidates)
            }
            if (open.isEmpty()) return RunResult(0, false)
            val fetched = fetchPendingRequests(
                firestore,
                businessId,
                fromMs = open.minOf { it.payment.paidAtMs } - PaymentMatcher.MAX_LIFE_MS,
                toMs = open.maxOf { it.payment.paidAtMs } + PaymentMatcher.GRACE_BEFORE_REQUEST_MS,
            )
            // A request a local ONE_TAP payment took stays that payment's alone (its name check
            // must remain the only payment for it) — fail closed.
            val taken = sqliteDb.getTakenRequestIds(businessId, authUid, phoneNow - LOOKBACK_MS)
            val decideNow = System.currentTimeMillis() + offset
            var appended = 0
            var claimedSeen = 0
            var more = false
            for (o in open) {
                val named = o.candidates.map { it.requestId }.toMutableSet()
                val fits = PaymentMatcher.candidatesFor(o.payment, fetched.requests, decideNow)
                    .filter { it.requestId !in named && it.requestId !in taken }
                    .sortedBy { it.createdAtMs }
                var candidates = o.candidates
                for (r in fits) {
                    if (appended >= MAX_APPENDS_PER_RUN) {
                        more = true
                        break
                    }
                    // E6: a payment arrived meanwhile → stop here; the next pass continues.
                    if (sqliteDb.hasUndecided(businessId, authUid, System.currentTimeMillis() - NEW_PAYMENT_MS)) {
                        more = true
                        break
                    }
                    val c = OfferPlanner.Candidate(r.requestId, r.employeeId)
                    val result = OfferPublisher.appendCandidate(context, firestore, businessId, authUid, o.offerId, c, offset)
                    if (result.displaced) {
                        return RunResult(appended + claimedSeen, false, failed = false, reached = true)
                    }
                    if (result.simPaused) {
                        return RunResult(appended + claimedSeen, true, failed = false, reached = true)
                    }
                    if (result.failed) {
                        Log.i(TAG, "OFFER_APPEND_DONE added=$appended stopped=true")
                        return RunResult(appended + claimedSeen, true, failed = true, reached = true)
                    }
                    if (result.offerStatus == OfferPlanner.STATUS_CLAIMED) {
                        // §7t: counted as decided so the owner screen is signalled.
                        if (sqliteDb.markOfferClaimed(o.id, result.claimedBy)) claimedSeen++
                        break
                    }
                    if (result.offerStatus != OfferPlanner.STATUS_OPEN || result.unsafe) break
                    if (result.appended) {
                        appended++
                        candidates = candidates + c
                        named += c.requestId
                        sqliteDb.saveOfferCandidates(o.id, OfferPlanner.encodeCandidates(candidates))
                    }
                }
            }
            if (appended > 0) Log.i(TAG, "OFFER_APPEND_DONE added=$appended")
            return RunResult(appended + claimedSeen, more, reached = true)
        } catch (e: CancellationException) {
            if (e is TimeoutCancellationException) return RunResult(0, true, failed = true)
            throw e
        } catch (e: Exception) {
            QuotaPause.noteIfQuota(e, SystemClock.elapsedRealtime())
            Log.w(TAG, "OFFER_APPEND_RUN_FAILED error=${e.javaClass.simpleName}")
            return RunResult(0, true, failed = true)
        }
    }

    private suspend fun runInternal(
        context: Context,
        firestore: FirebaseFirestore,
        sqliteDb: NativePaymentDatabase,
        businessId: String,
        authUid: String,
    ): RunResult {
        val phoneNow = System.currentTimeMillis()
        val rows = sqliteDb.getRowsToMatch(businessId, authUid, phoneNow, MAX_ROWS_PER_RUN)
        if (rows.isEmpty()) return RunResult(0, false)
        val rowsMayRemain = rows.size >= MAX_ROWS_PER_RUN

        // 1. Rows that can never match are decided locally, without any network call.
        val eligible = ArrayList<Row>()
        var ineligible = 0
        var earlySuspect = 0
        // O104 part C: clock for the bank-time check of rows ended here (no network).
        var localClock: LocalClock? = null
        for (row in rows) {
            val id = row[NativePaymentDatabase.COL_ID] as? String ?: continue
            val attempts = (row[NativePaymentDatabase.COL_MATCH_ATTEMPTS] as? Long)?.toInt() ?: 0
            val amount = row[NativePaymentDatabase.COL_AMOUNT] as? Long
            val bank = PaymentMatcher.bankForProvider(row[NativePaymentDatabase.COL_PROVIDER] as? String)
            val reference = (row[NativePaymentDatabase.COL_TXN_ID] as? String)?.takeIf { it.isNotBlank() }
            val arrival = row[NativePaymentDatabase.COL_SOURCE_TIME] as? Long
            if (amount == null || !PaymentMatcher.matchableAmount(amount) ||
                bank == null || reference == null || arrival == null
            ) {
                // O104 part C (owner 2026-11-27): a disagreeing bank time is SUSPECT (not income),
                // never ineligible; no trusted clock or unknown → ineligible as before.
                val clock = localClock ?: LocalClock.now(context, authUid).also { localClock = it }
                val suspect = isSuspectBeforeIneligible(row, arrival, bank, clock)
                val status = if (suspect) NativePaymentDatabase.MATCH_SUSPECT else NativePaymentDatabase.MATCH_INELIGIBLE
                if (sqliteDb.saveMatchDecision(id, status, null, null, attempts + 1, null)) {
                    if (suspect) earlySuspect++ else ineligible++
                }
                continue
            }
            eligible += Row(
                id = id,
                amountMinor = amount,
                bank = bank,
                arrivalMs = arrival,
                bankTimeMs = row[NativePaymentDatabase.COL_BANK_TIME] as? Long,
                attempts = attempts,
                captureElapsed = row[NativePaymentDatabase.COL_CAPTURE_ELAPSED] as? Long,
                captureBoot = row[NativePaymentDatabase.COL_CAPTURE_BOOT] as? Long,
            )
        }
        if (eligible.isEmpty()) {
            Log.i(TAG, "MATCH_RUN_DONE ineligible=$ineligible earlySuspect=$earlySuspect more=$rowsMayRemain")
            return RunResult(ineligible + earlySuspect, rowsMayRemain)
        }

        // 2. Request times are server time; bring every payment time onto that clock.
        val offset = serverOffsetMs(authUid)
        if (offset == null) {
            Log.w(TAG, "MATCH_SERVER_CLOCK_UNKNOWN action=WAIT")
            return RunResult(ineligible + earlySuspect, true, failed = true)
        }
        val serverNow = System.currentTimeMillis() + offset
        val clock = ClockNow(serverNow, SystemClock.elapsedRealtime(), NativePaymentDatabase.bootCount(context), offset)

        // Bank date/time vs arrival: disagreement → SUSPECT; unknown time → owner review.
        val timed = ArrayList<Pair<Row, Long>>()
        var untimed = 0
        var suspect = 0
        for (row in eligible) {
            when (val t = paymentTime(row, clock)) {
                is BankEventTime.PaymentTime.Known -> timed += row to t.ms
                BankEventTime.PaymentTime.Suspect -> if (sqliteDb.saveMatchDecision(
                        row.id, NativePaymentDatabase.MATCH_SUSPECT, null, null, row.attempts + 1, null,
                    )
                ) {
                    suspect++
                }
                BankEventTime.PaymentTime.Unknown -> if (sqliteDb.saveMatchDecision(
                        row.id, NativePaymentDatabase.MATCH_CONFLICT, null, null, row.attempts + 1, null,
                    )
                ) {
                    untimed++
                }
            }
        }
        untimed += suspect
        if (timed.isEmpty()) return RunResult(ineligible + earlySuspect + untimed, rowsMayRemain)

        // 3. One cluster of nearby payments per run keeps the query window and reads small.
        val payments = timed.sortedBy { it.second }
        val firstPaidAt = payments.first().second
        val cluster = payments.filter { it.second <= firstPaidAt + MAX_CLUSTER_SPAN_MS }
        var more = cluster.size < payments.size || rowsMayRemain
        var decided = ineligible + earlySuspect + untimed

        // What the request query can see: requests created up to about this moment.
        val fetchServerStart = System.currentTimeMillis() + offset
        // F4: the two independent server reads run side by side. A failed or timed-out request
        // read still fails the whole run, exactly as before.
        val (fetched, employees) = coroutineScope {
            val requests = async {
                fetchPendingRequests(
                    firestore,
                    businessId,
                    fromMs = firstPaidAt - PaymentMatcher.MAX_LIFE_MS,
                    toMs = cluster.last().second + PaymentMatcher.GRACE_BEFORE_REQUEST_MS,
                )
            }
            val count = async { fetchAcceptedEmployeeCount(firestore, businessId, authUid) }
            requests.await() to count.await()
        }
        val taken = sqliteDb.getTakenRequestIds(businessId, authUid, phoneNow - LOOKBACK_MS)
        val recentOffers = sqliteDb.getRecentOfferKeys(businessId, authUid, phoneNow - OFFER_LOOKBACK_MS)

        // Requests we could not see might also fit. Owner review, not an offer: an offer for
        // a payment no request fits would show a private payment to employees (D27).
        if (!fetched.complete) {
            for ((row, _) in cluster) {
                if (sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_CONFLICT, null, null, row.attempts + 1, null)) {
                    decided++
                }
            }
            Log.i(TAG, "MATCH_RUN_DONE checked=${cluster.size} complete=false action=OWNER_REVIEW more=$more")
            return RunResult(decided, more, reached = true)
        }
        // Network reads above may have taken seconds: expiry checks use time taken NOW,
        // as one phone/server pair (review 2026-10-25).
        val decidePhoneNow = System.currentTimeMillis()
        val decideServerNow = decidePhoneNow + offset
        val decisions = PaymentMatcher.decideBatch(
            cluster.map { (row, paidAt) ->
                PaymentMatcher.Payment(row.amountMinor, row.bank, paidAt, arrivalServerMs(row, clock))
            },
            fetched.requests,
            taken,
            recentOffers,
            employees,
            decideServerNow,
        )

        // Q3: a new same-amount + same-bank offer turns earlier, still unconfirmed ONE_TAP
        // offers into LAST_FOUR. Done BEFORE saving: if it throws, the run fails and nothing
        // new is offered (fail closed). Downgrading too much is safe; too little is not.
        val offered = cluster.indices.filter {
            decisions[it].outcome == PaymentMatcher.Outcome.ONE_TAP ||
                decisions[it].outcome == PaymentMatcher.Outcome.LAST_FOUR
        }
        val downgraded = if (offered.isEmpty()) 0 else sqliteDb.downgradeOneTapOffers(
            businessId,
            authUid,
            offered.map { PaymentMatcher.offerKey(cluster[it].first.amountMinor, cluster[it].first.bank) }.toSet(),
            offered.map { cluster[it].first.id }.toSet(),
            phoneNow - OFFER_LOOKBACK_MS,
        )

        val counts = IntArray(PaymentMatcher.Outcome.values().size)
        for ((index, entry) in cluster.withIndex()) {
            val (row, paidAt) = entry
            val decision = decisions[index]
            counts[decision.outcome.ordinal]++
            val attempts = row.attempts + 1
            val saved = when (decision.outcome) {
                PaymentMatcher.Outcome.ONE_TAP, PaymentMatcher.Outcome.LAST_FOUR -> {
                    val candidates = decision.candidates.map { OfferPlanner.Candidate(it.requestId, it.employeeId) }
                    if (candidates.isEmpty() || candidates.size > OfferPlanner.MAX_CANDIDATES) {
                        // More fitting requests than an offer can name → owner review (fail closed).
                        sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_CONFLICT, null, null, attempts, null)
                    } else if (decision.outcome == PaymentMatcher.Outcome.ONE_TAP) {
                        val request = decision.request ?: continue
                        sqliteDb.saveMatchDecision(
                            row.id, NativePaymentDatabase.MATCH_ONE_TAP, request.requestId, request.employeeId, attempts, null,
                            OfferPlanner.encodeCandidates(candidates), paidAt,
                        )
                    } else {
                        sqliteDb.saveMatchDecision(
                            row.id, NativePaymentDatabase.MATCH_LAST_FOUR, null, null, attempts, null,
                            OfferPlanner.encodeCandidates(candidates), paidAt,
                        )
                    }
                }
                PaymentMatcher.Outcome.LATE ->
                    sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_LATE, null, null, attempts, null)
                PaymentMatcher.Outcome.AWAIT_EXTENSION -> {
                    val retryAt = decision.retryAtServerMs
                    if (retryAt != null && attempts < MAX_AWAIT_ATTEMPTS) {
                        // Server-frame deadline → phone time, plus a margin for the +5 write.
                        val nextAt = decidePhoneNow + (retryAt - decideServerNow).coerceAtLeast(0L) + RECHECK_MARGIN_MS
                        sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_RETRY, null, null, attempts, nextAt)
                    } else {
                        sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_LATE, null, null, attempts, null)
                    }
                }
                PaymentMatcher.Outcome.INELIGIBLE ->
                    sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_INELIGIBLE, null, null, attempts, null)
                PaymentMatcher.Outcome.NO_CANDIDATE -> {
                    // F2: only worth another look while a request may still legally arrive.
                    val recheckAt = PaymentMatcher.nextNoCandidateRecheck(paidAt, arrivalServerMs(row, clock), fetchServerStart)
                    if (attempts < MAX_ATTEMPTS && recheckAt != null) {
                        // Server frame → phone time (same pair as the decision).
                        val nextAt = decidePhoneNow + (recheckAt - decideServerNow).coerceAtLeast(0L)
                        sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_RETRY, null, null, attempts, nextAt)
                    } else {
                        sqliteDb.saveMatchDecision(row.id, NativePaymentDatabase.MATCH_NONE, null, null, attempts, null)
                    }
                }
            }
            // Another run decided this row or took that request meanwhile: the remaining
            // decisions assumed this one, so stop and decide them again in a later run.
            if (saved) {
                decided++
            } else {
                more = true
                break
            }
        }

        Log.i(
            TAG,
            "MATCH_RUN_DONE checked=${cluster.size} ineligible=$ineligible earlySuspect=$earlySuspect suspect=$suspect untimed=${untimed - suspect} requests=${fetched.requests.size} " +
                "employees=${employees ?: "unknown"} downgraded=$downgraded " +
                PaymentMatcher.Outcome.values().joinToString(" ") { "${it.name.lowercase()}=${counts[it.ordinal]}" } +
                " more=$more",
        )
        return RunResult(decided, more, reached = true)
    }

    private class ClockNow(val serverNowMs: Long, val elapsedNowMs: Long, val boot: Long?, val offsetMs: Long)

    /** O104 part C: a clock read without any network; [offsetMs] null = no trusted clock. */
    private class LocalClock(val offsetMs: Long?, val phoneNowMs: Long, val elapsedNowMs: Long, val boot: Long?) {
        companion object {
            fun now(context: Context, authUid: String): LocalClock {
                val offset = BankEventTime.offlineOffsetMs(
                    PaymentMatchRunner.cachedServerOffsetMs(authUid), NativePaymentDatabase.phoneClockTrusted(context),
                )
                val boot = if (offset == null) null else NativePaymentDatabase.bootCount(context)
                return LocalClock(offset, System.currentTimeMillis(), SystemClock.elapsedRealtime(), boot)
            }
        }
    }

    /**
     * O104 part C: true = the bank time of a row about to be ended `ineligible` disagrees with its
     * arrival on a trusted offline clock → SUSPECT instead. Any error → false (ineligible, as before).
     */
    private fun isSuspectBeforeIneligible(row: Map<String, Any?>, arrival: Long?, bank: String?, clock: LocalClock): Boolean {
        return try {
            BankEventTime.localTimeVerdict(
                offsetMs = clock.offsetMs,
                arrivalPhoneMs = arrival,
                captureElapsedMs = row[NativePaymentDatabase.COL_CAPTURE_ELAPSED] as? Long,
                captureBoot = row[NativePaymentDatabase.COL_CAPTURE_BOOT] as? Long,
                phoneNowMs = clock.phoneNowMs,
                elapsedNowMs = clock.elapsedNowMs,
                bootNow = clock.boot,
                bankTimeMs = row[NativePaymentDatabase.COL_BANK_TIME] as? Long,
                bank = bank ?: "",
            ) == BankEventTime.LocalTimeVerdict.SUSPECT
        } catch (e: Exception) {
            Log.w(TAG, "MATCH_EARLY_TIME_CHECK_FAILED error=${e.javaClass.simpleName}")
            false
        }
    }

    /**
     * Arrival time on the server clock, or null when it cannot be trusted.
     * Same boot → rebuilt from elapsedRealtime (immune to phone clock changes since capture).
     * Boot count unknown (Android < 7) → stored phone time + today's offset (assumes no clock
     * change in between). Phone restarted since capture → null.
     */
    private fun arrivalServerMs(row: Row, clock: ClockNow): Long? =
        BankEventTime.arrivalServerMs(
            row.arrivalMs, row.captureElapsed, row.captureBoot,
            clock.serverNowMs, clock.elapsedNowMs, clock.boot, clock.offsetMs,
        )

    private fun paymentTime(row: Row, clock: ClockNow): BankEventTime.PaymentTime =
        BankEventTime.paymentTime(arrivalServerMs(row, clock), row.bankTimeMs, row.bank)

    /**
     * Server time minus phone time, from a fresh ID token's issue time (no Firestore read).
     * F3: reused for [CLOCK_CACHE_MS] as a (server ms, elapsedRealtime) pair, so a phone-clock
     * change in between cannot skew it; the offset itself is always taken against the clock NOW.
     */
    /** O104: the cached server offset only (no network, never waits), or null. */
    internal fun cachedServerOffsetMs(authUid: String): Long? {
        val cached = clockSample?.serverNowMs(authUid, SystemClock.elapsedRealtime(), CLOCK_CACHE_MS) ?: return null
        return cached - System.currentTimeMillis()
    }

    internal suspend fun serverOffsetMs(authUid: String): Long? {
        return try {
            val user = FirebaseAuth.getInstance().currentUser ?: return null
            if (user.uid != authUid) return null
            val cached = clockSample?.serverNowMs(authUid, SystemClock.elapsedRealtime(), CLOCK_CACHE_MS)
            if (cached != null) return cached - System.currentTimeMillis()
            val before = System.currentTimeMillis()
            val elapsedBefore = SystemClock.elapsedRealtime()
            val token = withTimeout(NETWORK_TIMEOUT_MS) { user.getIdToken(true).await() }
            val after = System.currentTimeMillis()
            val elapsedAfter = SystemClock.elapsedRealtime()
            val issuedAtSec = token.issuedAtTimestamp
            if (issuedAtSec <= 0L) {
                null
            } else {
                clockSample = ServerClockSample(authUid, issuedAtSec * 1000L, (elapsedBefore + elapsedAfter) / 2)
                issuedAtSec * 1000L - (before + after) / 2
            }
        } catch (e: TimeoutCancellationException) {
            null
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "MATCH_SERVER_CLOCK_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    /**
     * PENDING requests of this shop created inside [fromMs]..[toMs] (server time), at most
     * MAX_PAGES pages. Needs the composite index paymentRequests (status ASC, createdAt ASC)
     * in firestore.indexes.json — without it the query fails and rows stay undecided.
     * complete=false when more may exist or one request was unreadable.
     */
    private suspend fun fetchPendingRequests(
        firestore: FirebaseFirestore,
        businessId: String,
        fromMs: Long,
        toMs: Long,
    ): Fetched {
        val base = firestore.collection("businesses").document(businessId)
            .collection("paymentRequests")
            .whereEqualTo("status", "pending")
            .whereGreaterThanOrEqualTo("createdAt", Timestamp(Date(fromMs)))
            .whereLessThanOrEqualTo("createdAt", Timestamp(Date(toMs)))
            .orderBy("createdAt", Query.Direction.ASCENDING)
            .limit(PAGE_SIZE)
        val out = ArrayList<PaymentMatcher.Request>()
        var complete = true
        var last: DocumentSnapshot? = null
        for (page in 0 until MAX_PAGES) {
            val query = last?.let { base.startAfter(it) } ?: base
            val snap = withTimeout(NETWORK_TIMEOUT_MS) { query.get(Source.SERVER).await() }
            for (doc in snap.documents) {
                val request = toRequest(doc)
                if (request == null) complete = false else out += request
            }
            if (snap.size() < PAGE_SIZE) return Fetched(out, complete)
            last = snap.documents.last()
        }
        return Fetched(out, complete = false)
    }

    /**
     * Accepted employees of this shop: 0, 1 or 2 (= "2 or more"), or null when unknown.
     * Null never allows ONE_TAP (owner rule: unknown count → LAST_FOUR).
     */
    private suspend fun fetchAcceptedEmployeeCount(
        firestore: FirebaseFirestore,
        businessId: String,
        authUid: String,
    ): Int? {
        return try {
            val snap = withTimeout(NETWORK_TIMEOUT_MS) {
                firestore.collection("connections")
                    .whereEqualTo("ownerUid", authUid)
                    .whereEqualTo("ownerBusinessId", businessId)
                    .whereEqualTo("status", "accepted")
                    .limit(EMPLOYEE_COUNT_LIMIT)
                    .get(Source.SERVER)
                    .await()
            }
            snap.size()
        } catch (e: CancellationException) {
            if (e is TimeoutCancellationException) null else throw e
        } catch (e: Exception) {
            Log.w(TAG, "MATCH_EMPLOYEE_COUNT_FAILED error=${e.javaClass.simpleName}")
            null
        }
    }

    private fun toRequest(doc: DocumentSnapshot): PaymentMatcher.Request? {
        return try {
            val employeeId = doc.getString("employeeId")
            val amount = doc.getLong("amountMinor")
            val createdAt = doc.getTimestamp("createdAt")?.toDate()?.time
            if (employeeId.isNullOrBlank() || amount == null || createdAt == null) {
                Log.w(TAG, "MATCH_REQUEST_INCOMPLETE")
                null
            } else {
                PaymentMatcher.Request(
                    requestId = doc.id,
                    employeeId = employeeId,
                    amountMinor = amount,
                    bank = doc.getString("bank"),
                    createdAtMs = createdAt,
                    extensions = (doc.getLong("extensions") ?: 0L).toInt(),
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "MATCH_REQUEST_UNREADABLE error=${e.javaClass.simpleName}")
            null
        }
    }
}

/**
 * F3: one server-clock reading tied to the boot clock (elapsedRealtime). Valid only for the same
 * signed-in user and for [maxAgeMs]; a reading from the future (elapsed went back) is refused.
 * The object lives in memory only, so a reboot or a new process always measures again.
 */
internal class ServerClockSample(val uid: String, val serverMs: Long, val elapsedMs: Long) {
    fun serverNowMs(uid: String, elapsedNowMs: Long, maxAgeMs: Long): Long? {
        if (uid != this.uid) return null
        val age = elapsedNowMs - elapsedMs
        if (age < 0L || age > maxAgeMs) return null
        return serverMs + age
    }
}
