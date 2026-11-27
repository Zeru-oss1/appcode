package com.example.paybirr

import java.util.Calendar
import java.util.TimeZone

/**
 * Date/time printed by the bank inside the SMS (Task 6 part A). Pure JVM code. Used to
 * reject an old or edited copy of a real message (owner rule 2026-10-23), and as the
 * payment time.
 *
 * Telebirr prints the same 24-hour East Africa Time (UTC+3) in both languages (owner
 * confirmed 2026-10-23; the English sample's "15:25" shows the 24-hour format):
 * - English "... on 13/10/2026 15:25:36. ..."
 * - Amharic "... በ 07/10/2026 03:49:37 ተቀብለዋል ..."
 * - Awash (O95) "... on : 2026-11-20 11:47:43 with Txn ID ..." — read by AwashSms.
 * Other banks (e.g. CBE) print no time → null; the arrival time is used, unchecked.
 */
object BankEventTime {
    private val TELEBIRR_EN =
        Regex("""\bon\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\b""")
    private val TELEBIRR_AM =
        Regex("""በ\s*(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})""")

    // Owner rule 2026-10-23: the bank's own date/time must agree with when the SMS arrived.
    private const val AHEAD_TOLERANCE_MS = 5L * 60L * 1000L // phone/server clock skew
    // Owner 2026-10-23: a real bank SMS is late 5–10 min at most; 2 h covers a phone
    // without signal. Only judges "real message or old copy" — unrelated to requests.
    private const val MAX_AGE_MS = 2L * 60L * 60L * 1000L
    // Banks whose real SMS always carries a time (real samples, .kiro/bank_message_sample.md).
    // O95 (owner 2026-11-20): Awash prints "on : 2026-11-20 11:47:43" (AwashSms) → the
    // Telebirr rule: the printed time must agree with the arrival, a missing one = review.
    private val BANKS_WITH_TIME = setOf("telebirr", "awash")

    sealed class PaymentTime {
        class Known(val ms: Long) : PaymentTime()
        /** Bank time disagrees with arrival, or an expected time is missing → owner review. */
        object Suspect : PaymentTime()
        /** Neither the arrival nor the bank time can be trusted → owner review. */
        object Unknown : PaymentTime()
    }

    /**
     * Bank time present → must lie in [arrival − 2 h, arrival + 5 min]; then it is the
     * payment time. Telebirr without a readable time → Suspect (also covers rows captured
     * before the time was stored). Banks that print no time (e.g. CBE) → arrival, unchecked.
     * A disagreeing bank time is never silently replaced by the arrival time.
     * [arrivalServerMs] null = arrival not trustworthy (phone restarted since capture).
     */
    fun paymentTime(arrivalServerMs: Long?, bankTimeMs: Long?, bank: String): PaymentTime {
        if (arrivalServerMs == null) {
            return if (bankTimeMs != null) PaymentTime.Known(bankTimeMs) else PaymentTime.Unknown
        }
        if (bankTimeMs != null) {
            val agrees = bankTimeMs <= arrivalServerMs + AHEAD_TOLERANCE_MS &&
                bankTimeMs >= arrivalServerMs - MAX_AGE_MS
            return if (agrees) PaymentTime.Known(bankTimeMs) else PaymentTime.Suspect
        }
        return if (bank in BANKS_WITH_TIME) PaymentTime.Suspect else PaymentTime.Known(arrivalServerMs)
    }

    /**
     * O104 (§8a): the same rule at capture, before any network. [offsetMs] = server − phone
     * clock; null = the clock cannot be trusted → false (the matcher judges it online later).
     */
    fun suspectAtCapture(arrivalPhoneMs: Long, offsetMs: Long?, bankTimeMs: Long?, bank: String): Boolean =
        offsetMs != null && paymentTime(arrivalPhoneMs + offsetMs, bankTimeMs, bank) == PaymentTime.Suspect

    // A phone clock before this (2026-01-01 UTC) was reset (e.g. after a dead battery), even
    // with automatic time on, until the network sets it again.
    const val MIN_PLAUSIBLE_PHONE_MS = 1_767_225_600_000L

    /** §8a (review R3): the phone clock may stand in for server time at capture. Pure. */
    fun phoneClockUsable(autoTimeOn: Boolean, phoneNowMs: Long): Boolean =
        autoTimeOn && phoneNowMs >= MIN_PLAUSIBLE_PHONE_MS

    /**
     * Arrival time on the server clock, or null when it cannot be trusted (moved unchanged from
     * PaymentMatchRunner for O104, so [Stop] and the matcher use one rule).
     * Same boot → rebuilt from elapsedRealtime (immune to phone clock changes since capture).
     * Boot count unknown (Android < 7, or a recovered row without a capture clock) → stored phone
     * time + today's offset (assumes no clock change in between). Phone restarted since capture → null.
     */
    fun arrivalServerMs(
        arrivalPhoneMs: Long,
        captureElapsedMs: Long?,
        captureBoot: Long?,
        serverNowMs: Long,
        elapsedNowMs: Long,
        bootNow: Long?,
        offsetMs: Long,
    ): Long? {
        if (bootNow == null || captureBoot == null || captureElapsedMs == null) {
            return arrivalPhoneMs + offsetMs
        }
        if (captureBoot != bootNow || captureElapsedMs > elapsedNowMs) return null
        return serverNowMs - (elapsedNowMs - captureElapsedMs)
    }

    /**
     * O104: server − phone offset usable WITHOUT any network: the matcher's cached sample, else 0
     * when the phone clock is network-set ([phoneClockUsable]), else null (no trusted clock).
     */
    fun offlineOffsetMs(cachedOffsetMs: Long?, phoneClockUsable: Boolean): Long? =
        cachedOffsetMs ?: if (phoneClockUsable) 0L else null

    enum class LocalTimeVerdict { KNOWN, SUSPECT, UNKNOWN }

    /**
     * O104 (owner 2026-11-27): [paymentTime] judged on the phone, without network, for [Stop] and
     * for a row the matcher would end `ineligible`. [offsetMs] null (no trusted clock) → UNKNOWN.
     * Pure.
     */
    fun localTimeVerdict(
        offsetMs: Long?,
        arrivalPhoneMs: Long?,
        captureElapsedMs: Long?,
        captureBoot: Long?,
        phoneNowMs: Long,
        elapsedNowMs: Long,
        bootNow: Long?,
        bankTimeMs: Long?,
        bank: String,
    ): LocalTimeVerdict {
        if (offsetMs == null || arrivalPhoneMs == null) return LocalTimeVerdict.UNKNOWN
        val arrival = arrivalServerMs(
            arrivalPhoneMs, captureElapsedMs, captureBoot, phoneNowMs + offsetMs, elapsedNowMs, bootNow, offsetMs,
        )
        return when (paymentTime(arrival, bankTimeMs, bank)) {
            is PaymentTime.Known -> LocalTimeVerdict.KNOWN
            PaymentTime.Suspect -> LocalTimeVerdict.SUSPECT
            PaymentTime.Unknown -> LocalTimeVerdict.UNKNOWN
        }
    }

    /**
     * O120: arrival (phone ms) for one SMS of a MessagingStyle notification, or null = use the
     * normal arrival. The post time and the live capture clock belong to the NEWEST message;
     * an older message re-shown by a notification update keeps its own time, so a no-time
     * bank (CBE) payment is never dated to a later SMS. Never later than [postTimeMs].
     */
    fun ownMessageArrivalMs(messageTimeMs: Long?, newestMessageTimeMs: Long?, postTimeMs: Long): Long? {
        if (messageTimeMs == null || messageTimeMs <= 0L) return null
        if (newestMessageTimeMs == null || messageTimeMs >= newestMessageTimeMs) return null
        return minOf(messageTimeMs, postTimeMs)
    }

    /**
     * O120, per stored payment: its own message time when older than the newest; else the
     * time of an older MessagingStyle message with the same reference (the payment was read
     * from a timeless mirror, e.g. BIG_TEXT, of that message). Null = normal arrival.
     * [olderMessages] = (message time, reference parsed from that message's own text).
     */
    fun ownArrivalForPayment(
        segmentTimeMs: Long?,
        reference: String?,
        olderMessages: List<Pair<Long, String?>>,
        newestMessageTimeMs: Long?,
        postTimeMs: Long,
    ): Long? {
        ownMessageArrivalMs(segmentTimeMs, newestMessageTimeMs, postTimeMs)?.let { return it }
        if (reference.isNullOrBlank()) return null
        return olderMessages
            .filter { it.second == reference }
            .mapNotNull { ownMessageArrivalMs(it.first, newestMessageTimeMs, postTimeMs) }
            .minOrNull()
    }

    /** Telebirr SMS time (English or Amharic) in server ms, or null when absent/invalid. */
    fun telebirrMs(text: String): Long? = parse(TELEBIRR_EN, text) ?: parse(TELEBIRR_AM, text)

    // ── D4 step A0 (owner 2026-11-10): evidence of when an SMS reached the phone ──

    enum class TimeSource { MESSAGE, WHEN, NONE }

    class TimeEvidence(val source: TimeSource, val ms: Long?)

    /**
     * Strongest first: the MessagingStyle message time ("time at which the message arrived",
     * Android docs); else `Notification.when` ("usually the time the event occurred"; AOSP
     * Messaging sets it to the SMS received time) — only when the notification carries ONE SMS
     * and 0 < when ≤ post time. A0 only LOGS this; capture is unchanged until the owner picks X.
     */
    fun timeEvidence(messageTimeMs: Long?, smsCount: Int, whenMs: Long, postTimeMs: Long): TimeEvidence {
        if (messageTimeMs != null && messageTimeMs > 0L) return TimeEvidence(TimeSource.MESSAGE, messageTimeMs)
        if (smsCount == 1 && whenMs > 0L && whenMs <= postTimeMs) return TimeEvidence(TimeSource.WHEN, whenMs)
        return TimeEvidence(TimeSource.NONE, null)
    }

    /** Coarse age bucket for diagnostics (no exact times in logs). */
    fun ageBucket(ageMs: Long): String = when {
        ageMs < 0L -> "NEGATIVE"
        ageMs < 10_000L -> "LT10S"
        ageMs < 2L * 60_000L -> "LT2M"
        ageMs < 10L * 60_000L -> "LT10M"
        ageMs < 60L * 60_000L -> "LT1H"
        else -> "GE1H"
    }

    /** True when this bank prints its own date/time in the SMS (Telebirr). */
    fun bankPrintsTime(bank: String): Boolean = bank in BANKS_WITH_TIME

    /**
     * Owner decision 2026-11-26 (O132 / G1): for a bank that prints its own date/time in the SMS
     * (Telebirr, Awash), a payment whose printed time is earlier than when this shop was bound to
     * this phone ([scopeEstablishedAtMs]) is dropped outright (never stored, not even for review),
     * closing the BigText-only multi-SMS replay gap where a pre-binding SMS is bundled with a
     * fresh one under a post-binding postTime.
     */
    fun isBankTimeBeforeScope(bankTimeMs: Long?, scopeEstablishedAtMs: Long): Boolean =
        bankTimeMs != null && scopeEstablishedAtMs > 0L && bankTimeMs < scopeEstablishedAtMs

    /** Why a no-time bank's arrival was or was not trusted (logs and tests only). */
    enum class ArrivalTrust { MESSAGE_TIME, NOTIFICATION_WHEN, NO_EVIDENCE, CLOCK_NOT_AUTO, BEFORE_SCOPE, AFTER_POST }

    class NoBankTimeArrival(val arrivalMs: Long?, val trust: ArrivalTrust)

    /**
     * Owner 2026-11-10 (O120/D4, final): a bank whose SMS prints no time (CBE) is timed only by the
     * SMS app's own time for that message — its MessagingStyle time ([referenceTimeMs] = the same
     * message when the payment was read from a timeless mirror), else `when` of a one-SMS
     * notification. Trusted only with an automatic phone clock, not after the post and not before
     * the shop was bound to this phone ([scopeEstablishedAtMs]). Untrusted → [NoBankTimeArrival.arrivalMs]
     * null: the payment is kept but never matched (owner review). Pure.
     */
    fun noBankTimeArrival(
        segmentTimeMs: Long?,
        referenceTimeMs: Long?,
        whenMs: Long,
        smsCount: Int,
        postTimeMs: Long,
        scopeEstablishedAtMs: Long,
        phoneClockUsable: Boolean,
    ): NoBankTimeArrival {
        val evidence = timeEvidence(segmentTimeMs ?: referenceTimeMs, smsCount, whenMs, postTimeMs)
        val ms = evidence.ms ?: return NoBankTimeArrival(null, ArrivalTrust.NO_EVIDENCE)
        if (!phoneClockUsable) return NoBankTimeArrival(null, ArrivalTrust.CLOCK_NOT_AUTO)
        if (ms > postTimeMs) return NoBankTimeArrival(null, ArrivalTrust.AFTER_POST)
        if (ms < scopeEstablishedAtMs) return NoBankTimeArrival(null, ArrivalTrust.BEFORE_SCOPE)
        val trust = if (evidence.source == TimeSource.MESSAGE) ArrivalTrust.MESSAGE_TIME else ArrivalTrust.NOTIFICATION_WHEN
        return NoBankTimeArrival(ms, trust)
    }

    private fun parse(regex: Regex, text: String): Long? {
        return try {
            val m = regex.find(text) ?: return null
            val (day, month, year, hour, minute, second) = m.destructured
            eastAfricaMs(year.toInt(), month.toInt(), day.toInt(), hour.toInt(), minute.toInt(), second.toInt())
        } catch (e: Exception) {
            null
        }
    }

    /**
     * A bank's printed 24-hour East Africa Time (UTC+3) → ms, or null for an impossible
     * date/time such as 31/02 or 25:00. Shared by Telebirr and Awash (O95).
     */
    fun eastAfricaMs(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int): Long? {
        return try {
            // Calendar (not java.time) so it also works on old Android versions.
            val cal = Calendar.getInstance(TimeZone.getTimeZone("GMT+03:00"))
            cal.isLenient = false
            cal.clear()
            cal.set(year, month - 1, day, hour, minute, second)
            cal.timeInMillis // throws on an impossible date/time
        } catch (e: Exception) {
            null
        }
    }
}
