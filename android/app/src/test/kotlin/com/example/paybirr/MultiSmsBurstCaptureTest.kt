package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * O132: pure JVM unit tests for multi-SMS notification parsing (all 4 banks), segment selection,
 * mirror conflict detection, fail-closed SMS counting, and owner G1 bank-time replay rule.
 * Uses synthetic test data only (no real customer names, phone numbers, or references).
 */
class MultiSmsBurstCaptureTest {
    private val max = 300_000L

    // ── Synthetic Telebirr samples (EN + AM + outgoing) ──

    private val tbEn1 = "Dear ShopOwner\n" +
        "You have received ETB 250.50 from Alpha Beta(2519****1111) on 15/11/2026 10:15:20. " +
        "Your transaction number is TBREF00001. Your current E-Money Account balance is ETB 1,250.50.\n" +
        "Thank you for using telebirr"

    private val tbEn2 = "Dear ShopOwner\n" +
        "You have received ETB 400.00 from Gamma Delta Epsilon(2519****2222) on 15/11/2026 10:15:24. " +
        "Your transaction number is TBREF00002. Your current E-Money Account balance is ETB 1,650.50.\n" +
        "Thank you for using telebirr"

    private val tbEn3 = "Dear ShopOwner\n" +
        "You have received ETB 75.25 from Zeta Eta(2519****3333) on 15/11/2026 10:15:29. " +
        "Your transaction number is TBREF00003. Your current E-Money Account balance is ETB 1,725.75.\n" +
        "Thank you for using telebirr"

    private val tbAm1 = "ውድ ባለቤት\n" +
        "ከ ተስፋ አበበ(2519****4444) 120.00 ብር በ 15/11/2026 11:05:10 ተቀብለዋል፡፡ " +
        "የሂሳብ እንቅስቃሴ ቁጥርዎ TBAM000001 ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  520.00 ብር ነዉ፡፡"

    private val tbAm2 = "ውድ ባለቤት\n" +
        "ከ ብርሃኑ ታደሰ(2519****5555) 310.75 ብር በ 15/11/2026 11:05:15 ተቀብለዋል፡፡ " +
        "የሂሳብ እንቅስቃሴ ቁጥርዎ TBAM000002 ነዉ፡፡ አሁን ያለዎት ቀሪ ሂሳብ  830.75 ብር ነዉ፡፡"

    private val tbOutgoing = "Dear ShopOwner\n" +
        "You have transferred ETB 500.00 to Supplier One(2519****9999) on 15/11/2026 10:10:00. " +
        "Your transaction number is TBOUT00001. Your current E-Money Account balance is ETB 1,000.00."

    // ── Synthetic CBE samples ──

    private val cbe1 = "Dear Shop Owner You have received ETB 600.00 from account 1**1111 (Payer One) " +
        "to your account 1**9000. Your current balance is ETB650.00. Thanks for Banking with CBE. " +
        "https://mbreciept.cbe.com.et/v2-CBEREF0000000001  for feedback: https://forms.gle/example1"

    private val cbe2 = "Dear Shop Owner You have received ETB 1,250.50 from account 1**2222 (Payer Two) " +
        "to your account 1**9000. Your current balance is ETB1,900.50. Thanks for Banking with CBE. " +
        "https://mbreciept.cbe.com.et/v2-CBEREF0000000002  for feedback: https://forms.gle/example2"

    private val cbe3 = "Dear Shop Owner You have received ETB 90.00 from account 1**3333 (Payer Three) " +
        "to your account 1**9000. Your current balance is ETB1,990.50. Thanks for Banking with CBE. " +
        "https://mbreciept.cbe.com.et/v2-CBEREF0000000003  for feedback: https://forms.gle/example3"

    // ── Synthetic BOA samples ──

    private val boa1 = "Dear Owner, your account 1*****99 was credited with ETB 100.00 by Payer Alpha. " +
        "Available Balance: ETB 500.00.\n" +
        "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26301AAAAA00001\n" +
        "Feedback: https://cs.bankofabyssinia.com/cs/?trx=CFT26301AAAAA\n" +
        "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."

    private val boa2 = "Dear Owner, your account 1*****99 was credited with ETB 225.50 by Payer Beta. " +
        "Available Balance: ETB 725.50.\n" +
        "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26301BBBBB00002\n" +
        "Feedback: https://cs.bankofabyssinia.com/cs/?trx=CFT26301BBBBB\n" +
        "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."

    private val boa3 = "Dear Owner, your account 1*****99 was credited with ETB 50.00 by Payer Gamma. " +
        "Available Balance: ETB 775.50.\n" +
        "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26301CCCCC00003\n" +
        "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."

    // ── Synthetic Awash samples ──

    private val awash1 = "Dear Customer, ETB 350 has been credited to your account from PAYER ALPHA on : " +
        "2026-11-20 11:40:10  with Txn ID: 261120114011111 . Your available balance is now ETB 1,350.00. " +
        "Receipt  Link: https://awashpay.awashbank.com:8225/-AWREF11111-AAA111. Contact center  8980."

    private val awash2 = "Dear Customer, ETB 80.50 has been credited to your account from PAYER BETA on : " +
        "2026-11-20 11:40:15  with Txn ID: 261120114022222 . Your available balance is now ETB 1,430.50. " +
        "Receipt  Link: https://awashpay.awashbank.com:8225/-AWREF22222-BBB222. Contact center  8980."

    private val awash3 = "Dear Customer, ETB 1,000 has been credited to your account from PAYER GAMMA on : " +
        "2026-11-20 11:40:20  with Txn ID: 261120114033333 . Your available balance is now ETB 2,430.50. " +
        "Receipt  Link: https://awashpay.awashbank.com:8225/-AWREF33333-CCC333. Contact center  8980."

    private val awashOutgoing = "Dear Customer, You have sent ETB 500 To (013351192600000) - SUPPLIER ONE by " +
        "Transaction ID: 261120113599999 charge- 1.00 VAT- 0.15 EDRRF 0.05 ETB Date 2026-11-20 11:35:00 . " +
        "Your Available Balance is 900.00. Download the receipt by link " +
        "https://awashpay.awashbank.com:8225/-AWOUT99999-ZZZ999."

    // ── 1. Telebirr multi-SMS (EN, AM, mixed, outgoing+incoming, truncation) ──

    @Test fun telebirrEnglishReadsTwoAndThreeJoinedSmsWithoutMixingFields() {
        val two = TelebirrSms.readAll("$tbEn1\n$tbEn2", max)
        assertEquals(2, two.size)
        assertEquals(25_050L, two[0].amountMinor)
        assertEquals("Alpha Beta", two[0].senderName) // must NOT steal longer name from SMS 2
        assertEquals("2519****1111", two[0].senderAccount)
        assertEquals("TBREF00001", two[0].transactionId)
        assertEquals(125_050L, two[0].balanceMinor)
        assertEquals(BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 20), two[0].bankTimeMs)

        assertEquals(40_000L, two[1].amountMinor)
        assertEquals("Gamma Delta Epsilon", two[1].senderName)
        assertEquals("2519****2222", two[1].senderAccount)
        assertEquals("TBREF00002", two[1].transactionId)
        assertEquals(165_050L, two[1].balanceMinor)
        assertEquals(BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 24), two[1].bankTimeMs)

        val three = TelebirrSms.readAll("$tbEn1\n$tbEn2\n$tbEn3", max)
        assertEquals(3, three.size)
        assertEquals("TBREF00003", three[2].transactionId)
        assertEquals(7_525L, three[2].amountMinor)
        assertEquals(BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 29), three[2].bankTimeMs)
    }

    @Test fun telebirrAmharicReadsTwoJoinedSmsWithOwnInlineBankTimes() {
        val two = TelebirrSms.readAll("$tbAm1\n$tbAm2", max)
        assertEquals(2, two.size)
        assertEquals(12_000L, two[0].amountMinor)
        assertEquals("ተስፋ አበበ", two[0].senderName)
        assertEquals("2519****4444", two[0].senderAccount)
        assertEquals("TBAM000001", two[0].transactionId)
        assertEquals(52_000L, two[0].balanceMinor)
        assertEquals(BankEventTime.eastAfricaMs(2026, 11, 15, 11, 5, 10), two[0].bankTimeMs)

        assertEquals(31_075L, two[1].amountMinor)
        assertEquals("ብርሃኑ ታደሰ", two[1].senderName)
        assertEquals("2519****5555", two[1].senderAccount)
        assertEquals("TBAM000002", two[1].transactionId)
        assertEquals(83_075L, two[1].balanceMinor)
        assertEquals(BankEventTime.eastAfricaMs(2026, 11, 15, 11, 5, 15), two[1].bankTimeMs)
    }

    @Test fun telebirrEnglishAndAmharicMixedInOneTextAreBothRead() {
        val mixed = TelebirrSms.readAll("$tbEn1\n$tbAm1", max)
        assertEquals(2, mixed.size)
        assertEquals("TBREF00001", mixed[0].transactionId)
        assertEquals(25_050L, mixed[0].amountMinor)
        assertEquals("TBAM000001", mixed[1].transactionId)
        assertEquals(12_000L, mixed[1].amountMinor)
        assertNotEquals(mixed[0].bankTimeMs, mixed[1].bankTimeMs)
    }

    @Test fun telebirrMissingRefOnFirstNeverStealsSecondPaymentsRef() {
        val noRefFirst = "Dear ShopOwner\nYou have received ETB 250.50 from Alpha Beta(2519****1111) on 15/11/2026 10:15:20."
        val two = TelebirrSms.readAll("$noRefFirst\n$tbEn2", max)
        assertEquals(2, two.size)
        assertEquals(25_050L, two[0].amountMinor)
        assertNull(two[0].transactionId)
        assertEquals("TBREF00002", two[1].transactionId)
        assertEquals(40_000L, two[1].amountMinor)
        assertNotEquals(two[0].slice, two[1].slice)
    }

    @Test fun telebirrOutgoingMixedWithIncomingKeepsIncomingInEitherOrder() {
        val outThenIn = TelebirrSms.readAll("$tbOutgoing\n$tbEn1", max)
        assertEquals(1, outThenIn.size)
        assertEquals("TBREF00001", outThenIn[0].transactionId)
        assertEquals(25_050L, outThenIn[0].amountMinor)

        val inThenOut = TelebirrSms.readAll("$tbEn1\n$tbOutgoing", max)
        assertEquals(1, inThenOut.size)
        assertEquals("TBREF00001", inThenOut[0].transactionId)
        assertEquals(125_050L, inThenOut[0].balanceMinor)

        // Pure outgoing produces no incoming entries and is flagged outgoing.
        assertTrue(TelebirrSms.readAll(tbOutgoing, max).isEmpty())
        assertTrue(TelebirrSms.isOutgoing(tbOutgoing))
    }

    @Test fun telebirrCutFirstAmountNeverYieldsSmallerAmountWhileSecondStillParses() {
        val cutFirst = "You have received ETB 1250... from Alpha Beta\n$tbEn2"
        val entries = TelebirrSms.readAll(cutFirst, max)
        assertEquals(2, entries.size)
        assertNull(entries[0].amountMinor) // O122: never becomes 1250
        assertEquals(40_000L, entries[1].amountMinor)
        assertEquals("TBREF00002", entries[1].transactionId)
    }

    @Test fun twoNonParsedTelebirrSlicesProduceDistinctSlicesForFallbackIds() {
        val noRef1 = "Dear ShopOwner\nYou have received ETB 100.00 from Payer One(2519****1111) on 15/11/2026 10:00:00."
        val noRef2 = "Dear ShopOwner\nYou have received ETB 100.00 from Payer Two(2519****2222) on 15/11/2026 10:00:05."
        val entries = TelebirrSms.readAll("$noRef1\n$noRef2", max)
        assertEquals(2, entries.size)
        assertNull(entries[0].transactionId)
        assertNull(entries[1].transactionId)
        assertNotEquals(entries[0].slice, entries[1].slice)
    }

    // ── 2. CBE multi-SMS & cross-receipt isolation ──

    @Test fun cbeReadsTwoAndThreeJoinedSms() {
        val three = CbeSms.readAll("$cbe1\n$cbe2\n$cbe3", max)
        assertEquals(3, three.size)
        assertEquals(60_000L, three[0].amountMinor)
        assertEquals("Payer One", three[0].payerName)
        assertEquals("CBEREF0000000001", three[0].receiptId)
        assertEquals(65_000L, three[0].balanceMinor)

        assertEquals(125_050L, three[1].amountMinor)
        assertEquals("Payer Two", three[1].payerName)
        assertEquals("CBEREF0000000002", three[1].receiptId)
        assertEquals(190_050L, three[1].balanceMinor)

        assertEquals(9_000L, three[2].amountMinor)
        assertEquals("CBEREF0000000003", three[2].receiptId)
    }

    @Test fun cbeFirstWithoutReceiptNeverStealsSecondPaymentsReceiptOrBalance() {
        val cbe1NoReceipt = "Dear Shop Owner You have received ETB 600.00 from account 1**1111 (Payer One) " +
            "to your account 1**9000. Thanks for Banking with CBE."
        val two = CbeSms.readAll("$cbe1NoReceipt\n$cbe2", max)
        assertEquals(2, two.size)
        assertEquals(60_000L, two[0].amountMinor)
        assertNull(two[0].receiptId) // must NOT steal CBEREF0000000002
        assertNull(two[0].balanceMinor) // must NOT steal 1,900.50

        assertEquals(125_050L, two[1].amountMinor)
        assertEquals("CBEREF0000000002", two[1].receiptId)
        assertEquals(190_050L, two[1].balanceMinor)
    }

    // ── 3. BOA multi-SMS & cross-receipt isolation ──

    @Test fun boaReadsThreeJoinedSmsAndNeverStealsNextReceipt() {
        val three = BoaSms.readAll("$boa1\n$boa2\n$boa3", max)
        assertEquals(3, three.size)
        assertEquals("FT26301AAAAA00001", three[0].receiptId)
        assertEquals("FT26301BBBBB00002", three[1].receiptId)
        assertEquals("FT26301CCCCC00003", three[2].receiptId)

        val boa1NoReceipt = "Dear Owner, your account 1*****99 was credited with ETB 100.00 by Payer Alpha. " +
            "Available Balance: ETB 500.00.\nFor help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."
        val two = BoaSms.readAll("$boa1NoReceipt\n$boa2", max)
        assertEquals(2, two.size)
        assertNull(two[0].receiptId)
        assertEquals("FT26301BBBBB00002", two[1].receiptId)
    }

    // ── 4. Awash multi-SMS & outgoing+incoming mixed ──

    @Test fun awashReadsThreeJoinedSmsAndHandlesOutgoingMixed() {
        val three = AwashSms.readAll("$awash1\n$awash2\n$awash3", max)
        assertEquals(3, three.size)
        assertEquals("AWREF11111AAA111", three[0].receiptCode)
        assertEquals("****1111", AwashSms.maskedTxn(three[0].txnId))
        assertEquals("AWREF22222BBB222", three[1].receiptCode)
        assertEquals("****2222", AwashSms.maskedTxn(three[1].txnId))
        assertEquals("AWREF33333CCC333", three[2].receiptCode)
        assertEquals("****3333", AwashSms.maskedTxn(three[2].txnId))

        // Outgoing + incoming in either order still reads incoming.
        val outIn = AwashSms.readAll("$awashOutgoing\n$awash1", max)
        assertEquals(1, outIn.size)
        assertEquals("AWREF11111AAA111", outIn[0].receiptCode)

        val inOut = AwashSms.readAll("$awash1\n$awashOutgoing", max)
        assertEquals(1, inOut.size)
        assertEquals("AWREF11111AAA111", inOut[0].receiptCode)

        // First missing receipt link never steals second payment's receipt.
        val awash1NoLink = "Dear Customer, ETB 350 has been credited to your account from PAYER ALPHA on : " +
            "2026-11-20 11:40:10  with Txn ID: 261120114011111 . Your available balance is now ETB 1,350.00."
        val pair = AwashSms.readAll("$awash1NoLink\n$awash2", max)
        assertEquals(2, pair.size)
        assertNull(pair[0].receiptCode)
        assertEquals("AWREF22222BBB222", pair[1].receiptCode)
    }

    // ── 5. NotificationSegments: MessagingStyle + BigText + InboxStyle + dedup + conflicts ──

    @Test fun messagingStyleEntriesAreNeverSwallowedByJoinedBigText() {
        val t1 = 1_795_000_001_000L
        val t2 = 1_795_000_005_000L
        val raw = listOf(
            NotificationSegments.Segment(tbEn1, t1, NotificationSegments.Source.MESSAGING),
            NotificationSegments.Segment(tbEn2, t2, NotificationSegments.Source.MESSAGING),
            NotificationSegments.Segment("$tbEn1\n$tbEn2", null, NotificationSegments.Source.MIRROR),
            NotificationSegments.Segment("You have received ETB 400.00 from Gamma…", null, NotificationSegments.Source.MIRROR),
        )
        val kept = NotificationSegments.select(raw)
        assertEquals(2, kept.size)
        assertEquals(t1, kept[0].messageTimeMs)
        assertEquals(t2, kept[1].messageTimeMs)
        assertTrue(kept[0].text.contains("TBREF00001"))
        assertTrue(kept[1].text.contains("TBREF00002"))
    }

    @Test fun inboxStyleEntriesAreNotSwallowedByJoinedBigTextAndExtraBigTextSmsSurvives() {
        val inboxOnly = NotificationSegments.select(
            listOf(
                NotificationSegments.Segment(cbe1, null, NotificationSegments.Source.INBOX),
                NotificationSegments.Segment(cbe2, null, NotificationSegments.Source.INBOX),
                NotificationSegments.Segment("$cbe1\n$cbe2", null, NotificationSegments.Source.MIRROR),
            )
        )
        assertEquals(2, inboxOnly.size)

        // If BigText has an extra SMS3 not present in MessagingStyle, BigText is kept AFTER structured entries.
        val t1 = 1_795_000_001_000L
        val extraInMirror = NotificationSegments.select(
            listOf(
                NotificationSegments.Segment(tbEn1, t1, NotificationSegments.Source.MESSAGING),
                NotificationSegments.Segment("$tbEn1\n$tbEn2", null, NotificationSegments.Source.MIRROR),
            )
        )
        assertEquals(2, extraInMirror.size)
        assertEquals(t1, extraInMirror[0].messageTimeMs)
        assertEquals(NotificationSegments.Source.MIRROR, extraInMirror[1].source)
    }

    @Test fun deduplicateParsedPrefersTimedCopyAndFlagsConflictingMirrorData() {
        val t1 = 1_795_000_001_000L
        val same = NotificationSegments.deduplicateParsed(
            listOf(
                NotificationSegments.ParsedEntry("mirror", "telebirr", "TBREF00001", 25_050L, "Alpha Beta", null),
                NotificationSegments.ParsedEntry("timed", "telebirr", "TBREF00001", 25_050L, "alpha  beta", t1),
            )
        )
        assertEquals(1, same.size)
        assertEquals("timed", same[0].payload)
        assertEquals(t1, same[0].messageTimeMs)
        assertFalse(same[0].mirrorConflict)

        // Conflicting amount on the same reference must NEVER silently pick one.
        val conflict = NotificationSegments.deduplicateParsed(
            listOf(
                NotificationSegments.ParsedEntry("m1", "cbe", "CBEREF0000000001", 60_000L, "Payer One", t1),
                NotificationSegments.ParsedEntry("m2", "cbe", "CBEREF0000000001", 90_000L, "Payer One", null),
            )
        )
        assertEquals(1, conflict.size)
        assertTrue(conflict[0].mirrorConflict)
    }

    // ── 6. Fail-closed smsCount for O120/D4 ──

    @Test fun computeSmsCountAvoidsMirrorDoubleCountAndNeverUndercounts() {
        // Same CBE payment in BIG_TEXT and prefixed TEXT (same reference) → 1 (when trusted).
        assertEquals(
            1,
            NotificationSegments.computeSmsCount(
                messagingStyleCount = 0,
                inboxStyleCount = 0,
                incomingCandidateKeys = listOf("cbe|CBEREF0000000001", "cbe|CBEREF0000000001"),
                maxSegmentIncomingCount = 1,
            ),
        )

        // Different CBE SMS across TEXT and BIG_TEXT → 2 (when NOT trusted).
        assertEquals(
            2,
            NotificationSegments.computeSmsCount(
                messagingStyleCount = 0,
                inboxStyleCount = 0,
                incomingCandidateKeys = listOf("cbe|CBEREF0000000001", "cbe|CBEREF0000000002"),
                maxSegmentIncomingCount = 1,
            ),
        )

        // One parsed + one unreferenced incoming → 2 (fail closed).
        assertEquals(
            2,
            NotificationSegments.computeSmsCount(
                messagingStyleCount = 0,
                inboxStyleCount = 0,
                incomingCandidateKeys = listOf("cbe|CBEREF0000000001", null),
                maxSegmentIncomingCount = 1,
            ),
        )

        // Two CBE SMS in BigText without MessagingStyle → noBankTimeArrival returns NO_EVIDENCE (suspect).
        val post = 1_795_000_010_000L
        val scope = post - 3_600_000L
        val noTime = BankEventTime.noBankTimeArrival(null, null, post - 1_000L, 2, post, scope, true)
        assertNull(noTime.arrivalMs)
        assertEquals(BankEventTime.ArrivalTrust.NO_EVIDENCE, noTime.trust)
    }

    // ── 7. Owner decision 2026-11-26: Telebirr / Awash bank time before scope binding → DROP ──

    @Test fun bankTimeBeforeScopeIsDroppedForTimePrintingBanks() {
        val scopeAt = BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 22)!!
        val before = BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 20)!!
        val exact = scopeAt
        val after = BankEventTime.eastAfricaMs(2026, 11, 15, 10, 15, 24)!!

        assertTrue(BankEventTime.isBankTimeBeforeScope(before, scopeAt))
        assertFalse(BankEventTime.isBankTimeBeforeScope(exact, scopeAt))
        assertFalse(BankEventTime.isBankTimeBeforeScope(after, scopeAt))
        // Missing bank time is NOT dropped by scope check (falls through to existing Suspect review).
        assertFalse(BankEventTime.isBankTimeBeforeScope(null, scopeAt))
        assertFalse(BankEventTime.isBankTimeBeforeScope(before, 0L))
    }

    // ── 8. Long / malformed input safety (bounded, no crash) ──

    @Test fun longMalformedTextDoesNotCrashAnyBankParser() {
        val noise = "X".repeat(8_192)
        assertTrue(TelebirrSms.readAll(noise, max).isEmpty())
        assertTrue(CbeSms.readAll(noise, max).isEmpty())
        assertTrue(BoaSms.readAll(noise, max).isEmpty())
        assertTrue(AwashSms.readAll(noise, max).isEmpty())

        val padded = "$noise\n$tbEn1\n$noise"
        val res = TelebirrSms.readAll(padded, max)
        assertEquals(1, res.size)
        assertNotNull(res[0].transactionId)
        assertEquals("TBREF00001", res[0].transactionId)
    }
}
