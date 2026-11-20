package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * O95: Awash credit SMS fields. Plain JVM; the owner's 2 receiver + 2 payer samples of the
 * same two payments, exactly as shared 2026-11-20 (.kiro/bank_message_sample.md, Awash).
 */
class AwashSmsTest {
    private val max = 300_000L // same cap NativePaymentParser passes (owner D5, 2026-11-10)

    private val receiver1 = "Dear Customer, ETB 3,500 has been credited to your account from MISGANAW BINALF on : " +
        "2026-11-20 11:47:43  with Txn ID: 261120114731937 . Your available balance is now ETB 3,551.23. " +
        "Receipt  Link: https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M. Contact center  8980. " +
        "Help us do better – Please take our mini survey: https://shorturl.at/WISQB \n\n" +
        "Alert: Awash Bank will never ask for your PIN, pass"
    private val receiver2 = "Dear Customer, ETB 20 has been credited to your account from MISGANAW BINALF on : " +
        "2026-11-20 11:58:16  with Txn ID: 261120115842063 . Your available balance is now ETB 3,571.23. " +
        "Receipt  Link: https://awashpay.awashbank.com:8225/-2KK4XB1TSF-6KYS1Z. Contact center  8980. " +
        "Help us do better – Please take our mini survey: https://shorturl.at/WISQB \n\n" +
        "Alert: Awash Bank will never ask for your PIN, passwor"
    private val payer1 = "Dear Customer, You have sent ETB 3,500 To (013351192603900) - KEBEDE ABEBE MEKONNIN by " +
        "Transaction ID: 261120114731937 charge- 1.00 VAT- 0.15 EDRRF 0.05 ETB Date 2026-11-20 11:47:43 . " +
        "Your Available Balance is 148.80. Download the receipt by link " +
        "https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M.  Help us do better – Please take our mini " +
        "survey: https://shorturl.at/WISQB \n\nAlert: Awash Bank wil"
    private val payer2 = "Dear Customer, You have sent ETB 20 To (013351192603900) - KEBEDE ABEBE MEKONNIN by " +
        "Transaction ID: 261120115842063 charge- 0.50 VAT- 0.08 EDRRF 0.03 ETB Date 2026-11-20 11:58:16 . " +
        "Your Available Balance is 128.19. Download the receipt by link " +
        "https://awashpay.awashbank.com:8225/-2KK4XB1TSF-6KYS1Z.  Help us do better – Please take our mini " +
        "survey: https://shorturl.at/WISQB \n\nAlert: Awash Bank will n"

    // 2026-11-20 11:47:43 / 11:58:16 East Africa Time (UTC+3) = 08:47:43 / 08:58:16 UTC.
    private val time1 = 1_795_164_463_000L
    private val time2 = 1_795_165_096_000L

    @Test fun receiverSample1() {
        val f = AwashSms.read(receiver1, max)!!
        assertEquals(350_000L, f.amountMinor) // 3,500 ETB, exact minor units
        assertEquals("MISGANAW BINALF", f.payerName)
        assertEquals("261120114731937", f.txnId)
        assertEquals(time1, f.bankTimeMs)
        assertEquals(355_123L, f.balanceMinor)
        assertEquals("https://awashpay.awashbank.com:8225/-2KK4XAE17L-6KYL1M", f.receiptLink)
    }

    @Test fun receiverSample2() {
        val f = AwashSms.read(receiver2, max)!!
        assertEquals(2_000L, f.amountMinor) // 20 ETB
        assertEquals("MISGANAW BINALF", f.payerName)
        assertEquals("261120115842063", f.txnId)
        assertEquals(time2, f.bankTimeMs)
        assertEquals(357_123L, f.balanceMinor)
        assertEquals("https://awashpay.awashbank.com:8225/-2KK4XB1TSF-6KYS1Z", f.receiptLink)
    }

    // Owner 2026-11-20: 3,500 ETB → 1937, 20 ETB → 2063 (last 4 digits of the Txn ID).
    @Test fun theCheckCodeIsTheLastFourDigitsOfTheTxnId() {
        val one = PaymentMatcher.verificationCode(null, AwashSms.read(receiver1, max)!!.txnId, "awash")!!
        assertEquals(PaymentMatcher.CodeKind.PHONE_OR_ACCOUNT, one.kind) // 4 digits, rules kind "phone"
        assertEquals("1937", one.value)
        val two = PaymentMatcher.verificationCode(null, AwashSms.read(receiver2, max)!!.txnId, "awash")!!
        assertEquals("2063", two.value)
        assertTrue(PaymentMatcher.entryMatches("1937", one))
        assertFalse(PaymentMatcher.entryMatches("2063", one))
        // Too short a Txn ID → no code → owner review, never a guessed one.
        assertNull(PaymentMatcher.verificationCode(null, "123", "awash"))
        // Other banks unchanged: without the bank the old rule still applies.
        assertEquals("37", PaymentMatcher.verificationCode(null, "261120114731937")!!.value)
    }

    // The customer reads the same number as "Transaction ID" in their own SMS.
    @Test fun thePayerSmsShowsTheSameTxnId() {
        assertTrue(payer1.contains("Transaction ID: " + AwashSms.read(receiver1, max)!!.txnId))
        assertTrue(payer2.contains("Transaction ID: " + AwashSms.read(receiver2, max)!!.txnId))
    }

    // The payer's own "You have sent" SMS is never the shop's income.
    @Test fun thePayerSmsIsNeverIncome() {
        assertTrue(AwashSms.isOutgoing(payer1))
        assertTrue(AwashSms.isOutgoing(payer2))
        assertNull(AwashSms.read(payer1, max))
        assertNull(AwashSms.read(payer2, max))
        assertFalse(AwashSms.isOutgoing(receiver1))
    }

    // A preview cut inside the Txn ID or the receipt link never yields a shorter value.
    @Test fun aCutTxnIdOrLinkIsNeverTaken() {
        val cutTxn = receiver1.substring(0, receiver1.indexOf("31937")) + "…"
        assertNull(AwashSms.read(cutTxn, max))
        val cutDigitsNoDot = receiver1.substring(0, receiver1.indexOf(" . Your"))
        assertNull(AwashSms.read(cutDigitsNoDot, max))
        val cutLink = receiver1.substring(0, receiver1.indexOf("6KYL1M") + 3) + "…"
        val f = AwashSms.read(cutLink, max)!!
        assertEquals("261120114731937", f.txnId) // the payment itself is complete
        assertNull(f.receiptLink)
        val cutName = "Dear Customer, ETB 3,500 has been credited to your account from MISGANAW BI…"
        assertNull(AwashSms.read(cutName, max))
    }

    // The time comes from the SMS's own date/time part, never from the Txn ID.
    @Test fun theTimeComesFromTheDatePartNotTheTxnId() {
        val otherTime = receiver1.replace("2026-11-20 11:47:43", "2026-11-19 09:05:01")
        assertEquals(
            BankEventTime.eastAfricaMs(2026, 11, 19, 9, 5, 1),
            AwashSms.read(otherTime, max)!!.bankTimeMs,
        )
        val impossible = receiver1.replace("2026-11-20 11:47:43", "2026-02-31 11:47:43")
        assertNull(AwashSms.read(impossible, max)!!.bankTimeMs)
    }

    // Telebirr's time rule (owner): the printed time must agree with the arrival.
    @Test fun awashFollowsTheTelebirrTimeRule() {
        assertTrue(BankEventTime.bankPrintsTime("awash"))
        val known = BankEventTime.paymentTime(time1 + 60_000L, time1, "awash")
        assertTrue(known is BankEventTime.PaymentTime.Known)
        assertEquals(time1, (known as BankEventTime.PaymentTime.Known).ms)
        // An old copy (3 h before arrival) or a missing time → owner review.
        assertEquals(BankEventTime.PaymentTime.Suspect, BankEventTime.paymentTime(time1 + 3 * 3_600_000L, time1, "awash"))
        assertEquals(BankEventTime.PaymentTime.Suspect, BankEventTime.paymentTime(time1, null, "awash"))
    }

    @Test fun bankIdAndEmployeeReceipt() {
        assertEquals("awash", PaymentMatcher.bankForProvider("awash"))
        assertEquals("261120114731937", OfferPlanner.receiptReference("261120114731937"))
        // The Txn ID is never stored as an account: Awash rows carry no account → no masked account.
        assertNull(OfferPlanner.maskAccount(null))
    }

    @Test fun aGreetingOrBalanceAloneIsNotIncome() {
        assertNull(AwashSms.read("Dear Customer, Your available balance is now ETB 3,551.23.", max))
        assertNotNull(AwashSms.read(receiver1, max))
    }

    // Review 2026-11-20 (GPT-6.1 Sol 3): a cut preview followed by another full SMS on the
    // same line never lends its amount to the next payment's Txn ID.
    @Test fun aCutPreviewNeverTakesTheNextPaymentsTxnId() {
        val joined = "Dear Customer, ETB 10 has been credited to your account from ALPHA... " + receiver2
        val f = AwashSms.read(joined, max)!!
        assertEquals(2_000L, f.amountMinor) // 20 ETB of the full SMS, never the preview's 10
        assertEquals("261120115842063", f.txnId)
        assertEquals("MISGANAW BINALF", f.payerName)
    }

    // Review 2026-11-20 (GPT-6.1 Sol 5): a missing or differently written time keeps the
    // payment (Rule 6) with no bank time → the Telebirr rule sends it to owner review.
    @Test fun aMissingTimeKeepsThePaymentForReview() {
        val noTime = receiver1.replace("on : 2026-11-20 11:47:43  ", "")
        val f = AwashSms.read(noTime, max)!!
        assertEquals(350_000L, f.amountMinor)
        assertEquals("261120114731937", f.txnId)
        assertNull(f.bankTimeMs)
        assertEquals(BankEventTime.PaymentTime.Suspect, BankEventTime.paymentTime(time1, f.bankTimeMs, "awash"))
        val noSeconds = AwashSms.read(receiver1.replace("11:47:43", "11:47"), max)!!
        assertEquals("261120114731937", noSeconds.txnId)
        assertNull(noSeconds.bankTimeMs)
    }

    @Test fun namesWithSlashOrAmharicAreRead() {
        assertEquals("WASIHUN H/MARIAM", AwashSms.read(receiver1.replace("MISGANAW BINALF", "WASIHUN H/MARIAM"), max)!!.payerName)
        assertEquals("ምስጋናው ቢናልፍ", AwashSms.read(receiver1.replace("MISGANAW BINALF", "ምስጋናው ቢናልፍ"), max)!!.payerName)
    }

    // Review 2026-11-20 (GPT-6.1 Sol 2): equal last-4 of two Txn IDs prove nothing about one
    // payer → owner review like a REFERENCE code; phone codes keep P1 (no review).
    @Test fun equalTxnCodesGoToOwnerReview() {
        val awash = PaymentMatcher.verificationCode(null, "261120114731937", "awash")!!
        assertTrue(awash.fromReference)
        assertTrue(OfferPlanner.equalCodeNeedsReview(awash))
        val phone = PaymentMatcher.verificationCode("2519****1641", "DJD3R1UW8P")!!
        assertFalse(phone.fromReference)
        assertFalse(OfferPlanner.equalCodeNeedsReview(phone))
    }

    // Review finding 1 (owner option ሀ, 2026-11-20): the Awash offer id is keyed with the owner
    // phone's secret, so it is not SHA-256(shop|Txn ID) that an employee could recompute.
    @Test fun theAwashOfferIdIsKeyed() {
        val shop = "XDVNkq95SnIfMFVo1LDH"
        val txn = "261120114731937"
        val key = ByteArray(32) { it.toByte() }
        val keyed = OfferPlanner.keyedOfferId(key, shop, txn)
        assertTrue(Regex("^[0-9a-f]{64}$").matches(keyed)) // same shape the rules require
        assertEquals(keyed, OfferPlanner.keyedOfferId(key, shop, txn)) // stable → dedup holds
        assertFalse(keyed == OfferPlanner.offerId(shop, txn))
        assertFalse(keyed == OfferPlanner.keyedOfferId(ByteArray(32) { 7 }, shop, txn))
        assertFalse(keyed == OfferPlanner.keyedOfferId(key, shop, "261120115842063"))
        assertTrue(OfferPlanner.needsKeyedOfferId("awash"))
        for (other in listOf("telebirr", "cbe", "boa", null)) assertFalse(OfferPlanner.needsKeyedOfferId(other))
    }
}
