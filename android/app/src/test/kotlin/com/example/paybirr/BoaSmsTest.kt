package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** O95: BOA credit SMS fields. Plain JVM; samples from .kiro/bank_message_sample.md (BOA). */
class BoaSmsTest {
    private val max = 300_000L // same cap NativePaymentParser passes (owner D5, 2026-11-10)

    private val credit1 = "Dear Abebe, your account 1*****57 was credited with ETB 10.00 by Shewan Bogale Getie. " +
        "Available Balance: ETB 36.72."
    private val receipt1 = "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318HJONN05171"
    private val feedback1 = "Feedback: https://cs.bankofabyssinia.com/cs/?trx=CFT26318LJVNN"
    private val fayda = "Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect "
    private val help = "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."

    private val sample1 = listOf(credit1, receipt1, feedback1, fayda, help).joinToString("\n")
    private val sample2 = "Dear Yhunie, your account 1*****57 was credited with ETB 10.00 by Shewan Bogale Getie. " +
        "Available Balance: ETB 35.72.\n" +
        "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318W4JP405172\n" +
        "Feedback: https://cs.bankofabyssinia.com/cs/?trx=CFT26318W4JP5\n" +
        "Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect \n" +
        "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia."

    @Test fun sample1() {
        val f = BoaSms.read(sample1, max)!!
        assertEquals(1_000L, f.amountMinor)
        assertEquals("Shewan Bogale Getie", f.payerName)
        assertEquals("FT26318HJONN05171", f.receiptId)
        assertEquals(3_672L, f.balanceMinor)
    }

    @Test fun sample2() {
        val f = BoaSms.read(sample2, max)!!
        assertEquals(1_000L, f.amountMinor)
        assertEquals("Shewan Bogale Getie", f.payerName)
        assertEquals("FT26318W4JP405172", f.receiptId)
        assertEquals(3_572L, f.balanceMinor)
    }

    @Test fun theOwnerIsNeverThePayer() {
        val f = BoaSms.read(sample1, max)!!
        assertEquals(false, f.payerName!!.contains("Abebe"))
    }

    // Owner 2026-11-19: "Link your Fayda" is temporary — the app must keep working without it.
    @Test fun withoutTheFaydaLineNothingChanges() {
        val f = BoaSms.read(listOf(credit1, receipt1, feedback1, help).joinToString("\n"), max)!!
        assertEquals(1_000L, f.amountMinor)
        assertEquals("Shewan Bogale Getie", f.payerName)
        assertEquals("FT26318HJONN05171", f.receiptId)
    }

    @Test fun withoutFeedbackFaydaAndHelpTheReceiptIsTheLastThing() {
        val f = BoaSms.read(listOf(credit1, receipt1).joinToString("\n"), max)!!
        assertEquals(1_000L, f.amountMinor)
        assertEquals("FT26318HJONN05171", f.receiptId)
    }

    @Test fun linesInAnotherOrderOrOnOneLine() {
        val reordered = BoaSms.read(listOf(credit1, fayda, feedback1, receipt1, help).joinToString("\n"), max)!!
        assertEquals("FT26318HJONN05171", reordered.receiptId)
        val oneLine = BoaSms.read(sample1.replace("\n", " "), max)!!
        assertEquals(1_000L, oneLine.amountMinor)
        assertEquals("Shewan Bogale Getie", oneLine.payerName)
        assertEquals("FT26318HJONN05171", oneLine.receiptId)
    }

    @Test fun withoutTheBalanceSentenceThePaymentIsStillRead() {
        val text = "Dear Abebe, your account 1*****57 was credited with ETB 10.00 by Shewan Bogale Getie.\n" + receipt1 + "\n" + help
        val f = BoaSms.read(text, max)!!
        assertEquals(1_000L, f.amountMinor)
        assertEquals("Shewan Bogale Getie", f.payerName)
        assertEquals("FT26318HJONN05171", f.receiptId)
        assertNull(f.balanceMinor)
    }

    // The Feedback link carries another number (CFT…): never the payment's reference.
    @Test fun theFeedbackLinkIsNeverTheReceipt() {
        val f = BoaSms.read(listOf(credit1, feedback1, fayda, help).joinToString("\n"), max)!!
        assertNotNull(f.amountMinor)
        assertNull(f.receiptId)
    }

    // A cut or wrapped link must never become a shorter, different reference (dedup →
    // double count). Only the complete shape of the real samples is a receipt number.
    @Test fun aCutOrWrappedReceiptLinkIsNotAReference() {
        val link = "\nReceipt: https://cs.bankofabyssinia.com/slip/?trx="
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN05", max)!!.receiptId)
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN0517…", max)!!.receiptId)
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN0517...", max)!!.receiptId)
        // Review 2026-11-20: a line break (or a space) inside the number, with more text after it.
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN05\n171\n" + feedback1, max)!!.receiptId)
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN05 171 " + help, max)!!.receiptId)
        // A longer run of letters/digits is another shape → not guessed either.
        assertNull(BoaSms.read(credit1 + link + "FT26318HJONN051719\n" + help, max)!!.receiptId)
        val noLink = BoaSms.read(credit1, max)!!
        assertNotNull(noLink.amountMinor)
        assertNull(noLink.receiptId)
    }

    @Test fun aCompleteNumberIsTakenWhateverFollowsIt() {
        val link = "\nReceipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318HJONN05171"
        assertEquals("FT26318HJONN05171", BoaSms.read(credit1 + link, max)!!.receiptId)
        assertEquals("FT26318HJONN05171", BoaSms.read(credit1 + link + ".", max)!!.receiptId)
        assertEquals("FT26318HJONN05171", BoaSms.read(credit1 + link + "…", max)!!.receiptId)
        assertEquals("FT26318HJONN05171", BoaSms.read(credit1 + link + " " + help, max)!!.receiptId)
    }

    // Review 2026-11-20: one text can join two SMS. A credit whose own receipt is missing
    // must never take the NEXT payment's number (wrong amount on that reference + dedup
    // would then throw the real second payment away).
    @Test fun aCreditNeverTakesTheNextPaymentsReceipt() {
        val joined = credit1 + "\n" + help + "\n" + sample2
        val first = BoaSms.read(joined, max)!!
        assertEquals(1_000L, first.amountMinor)
        assertNull(first.receiptId)
        assertEquals(3_672L, first.balanceMinor)
        // Both complete: the first credit keeps its own number.
        assertEquals("FT26318HJONN05171", BoaSms.read(sample1 + "\n" + sample2, max)!!.receiptId)
    }

    @Test fun aDebitOrAnotherBoaTextIsNeverIncome() {
        val debit = "Dear Abebe, your account 1*****57 was debited with ETB 10.00. Available Balance: ETB 26.72.\n" + receipt1
        assertNull(BoaSms.read(debit, max))
        assertNull(BoaSms.read("Dear customer, your OTP is 123456. Bank of Abyssinia.", max))
        assertNull(BoaSms.read(listOf(receipt1, feedback1, fayda, help).joinToString("\n"), max))
    }

    @Test fun commaAndCentsAreExactMinorUnits() {
        val f = BoaSms.read(sample1.replace("ETB 10.00 by", "ETB 1,250.50 by"), max)!!
        assertEquals(125_050L, f.amountMinor)
        val whole = BoaSms.read(sample1.replace("ETB 10.00 by", "ETB 300 by"), max)!!
        assertEquals(30_000L, whole.amountMinor)
    }

    @Test fun anAmountAboveTheCapOrMalformedIsNotAnAmount() {
        val tooBig = BoaSms.read(sample1.replace("ETB 10.00 by", "ETB 300,001.00 by"), max)!!
        assertNull(tooBig.amountMinor)
        // Three decimals is not money as BOA writes it → no "credited" match at all.
        assertNull(BoaSms.read(sample1.replace("ETB 10.00 by", "ETB 10.005 by"), max))
    }

    // Review 2026-11-20: the name ends at the first full stop + space, whatever comes next,
    // so a later sentence can never become part of the payer name.
    @Test fun noLaterSentenceIsEverTakenIntoTheName() {
        val flat = "Dear Abebe, your account 1*****57 was credited with ETB 10.00 by Alice Abebe. " +
            "For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia. " +
            "Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26318HJONN05171"
        val f = BoaSms.read(flat, max)!!
        assertEquals("Alice Abebe", f.payerName)
        assertEquals(1_000L, f.amountMinor)
        assertEquals("FT26318HJONN05171", f.receiptId)
    }

    @Test fun dotsAndSlashesInsideANameWord() {
        val slash = BoaSms.read(sample1.replace("Shewan Bogale Getie", "Wasihun H/mariam W/tinsae"), max)!!
        assertEquals("Wasihun H/mariam W/tinsae", slash.payerName)
        val dotNoSpace = BoaSms.read(sample1.replace("Shewan Bogale Getie", "Kebede W.Mariam"), max)!!
        assertEquals("Kebede W.Mariam", dotNoSpace.payerName)
        // Known limit: an initial followed by a space ends the name there. A middle
        // initial gives the first part; a leading initial gives no name (never guessed).
        val middle = BoaSms.read(sample1.replace("Shewan Bogale Getie", "Abebe K. Tadesse"), max)!!
        assertEquals("Abebe K", middle.payerName)
        val leading = BoaSms.read(sample1.replace("Shewan Bogale Getie", "A. Kebede"), max)!!
        assertNull(leading.payerName)
    }

    @Test fun aPreviewCutInsideTheNameGivesNoName() {
        val dots = "Dear Abebe, your account 1*****57 was credited with ETB 10.00 by Shewan Bog..."
        assertNull(BoaSms.read(dots, max)?.payerName)
        val ellipsis = "Dear Abebe, your account 1*****57 was credited with ETB 10.00 by Shewan Bog…"
        assertNull(BoaSms.read(ellipsis, max))
        val cutBeforeBy = "Dear Abebe, your account 1*****57 was credited with ETB 10.0"
        assertNull(BoaSms.read(cutBeforeBy, max))
    }

    @Test fun twoCreditSmsInOneTextAreCountedAsTwo() {
        assertEquals(1, BoaSms.incomingCount(sample1))
        assertEquals(2, BoaSms.incomingCount(sample1 + "\n" + sample2))
        assertEquals(0, BoaSms.incomingCount(listOf(receipt1, feedback1, help).joinToString("\n")))
    }

    // BOA prints no payer account/phone → the employee's code is the last 2 characters of
    // the receipt number (existing REFERENCE fallback; owner 2026-11-20: 2 for now).
    @Test fun theCheckCodeIsTheLastTwoOfTheReceiptNumber() {
        val one = PaymentMatcher.verificationCode(null, BoaSms.read(sample1, max)!!.receiptId)!!
        assertEquals(PaymentMatcher.CodeKind.REFERENCE, one.kind)
        assertEquals("71", one.value)
        val two = PaymentMatcher.verificationCode(null, BoaSms.read(sample2, max)!!.receiptId)!!
        assertEquals("72", two.value)
        assertEquals(true, PaymentMatcher.entryMatches("71", one))
        assertEquals(false, PaymentMatcher.entryMatches("72", one))
    }

    @Test fun theReceiptNumberIsAcceptedForTheEmployeeReceiptAndTheBankId() {
        assertEquals("FT26318HJONN05171", OfferPlanner.receiptReference(BoaSms.read(sample1, max)!!.receiptId))
        assertEquals("boa", PaymentMatcher.bankForProvider("boa"))
        assertEquals("boa", PaymentMatcher.bankForProvider("abyssinia"))
        // O95: Dashen was dropped from the plan (owner 2026-11-03).
        assertNull(PaymentMatcher.bankForProvider("dashen"))
        assertEquals(false, BankEventTime.bankPrintsTime("boa"))
    }
}
