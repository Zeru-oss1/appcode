package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** O94: CBE credit SMS fields. Plain JVM; samples from .kiro/bank_message_sample.md (CBE). */
class CbeSmsTest {
    private val max = 300_000L // owner D5 (2026-11-10): same cap NativePaymentParser passes

    private val sample1 = "Dear Kebede Abebe Mengesha You have received ETB 600.00 from account 1********6737 " +
        "(Zerihun Walelgn Mengesha) to your account 1********5758. Your current balance is ETB611.49. " +
        "Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxHzTMpzP2KVUJZYQ  " +
        "for feedback: https://forms.gle/kGNGQpG3mQCCk3iD6"
    private val sample2 = "Dear Abebaw Kebede Mekonnen You have received ETB 3,000.00 from account 1**6547 " +
        "(Wasihun H/mariam W/tinsae) to your account 1**5758. Your current balance is ETB3,000.12. " +
        "Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxNI2vwCZFzjYNnaM  " +
        "for feedback: https://forms.gle/kGNGQpG3mQCCk3iD6"
    private val sample3 = "Dear Abebaw Kebede Mekonnen You have received ETB 1,500.00 from account 1**5004 " +
        "(Walelgn Zerihun Endalew) to your account 1**5758. Your current balance is ETB1,503.49. " +
        "Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-hfHCxHA0yqVvdKVzovoP  " +
        "for feedback: https://forms.gle/kGNGQpG3mQCCk3iD6."

    @Test fun sample1() {
        val f = CbeSms.read(sample1, max)!!
        assertEquals(60_000L, f.amountMinor)
        assertEquals("1********6737", f.payerAccount)
        assertEquals("Zerihun Walelgn Mengesha", f.payerName)
        assertEquals("hfHCxHzTMpzP2KVUJZYQ", f.receiptId)
        assertEquals(61_149L, f.balanceMinor)
    }

    @Test fun sample2ShortMaskAndSlashName() {
        val f = CbeSms.read(sample2, max)!!
        assertEquals(300_000L, f.amountMinor)
        assertEquals("1**6547", f.payerAccount)
        assertEquals("Wasihun H/mariam W/tinsae", f.payerName)
        assertEquals("hfHCxNI2vwCZFzjYNnaM", f.receiptId)
        assertEquals(300_012L, f.balanceMinor)
    }

    @Test fun sample3() {
        val f = CbeSms.read(sample3, max)!!
        assertEquals(150_000L, f.amountMinor)
        assertEquals("1**5004", f.payerAccount)
        assertEquals("Walelgn Zerihun Endalew", f.payerName)
        assertEquals("hfHCxHA0yqVvdKVzovoP", f.receiptId)
        assertEquals(150_349L, f.balanceMinor)
    }

    @Test fun theOwnerIsNeverThePayer() {
        val f = CbeSms.read(sample2, max)!!
        assertEquals(false, f.payerName!!.contains("Abebaw"))
        assertEquals(false, f.payerAccount!!.endsWith("5758"))
    }

    @Test fun noReceiptLinkMeansNoReference() {
        val f = CbeSms.read(sample2.substringBefore(" https://"), max)!!
        assertNotNull(f.amountMinor)
        assertNull(f.receiptId)
    }

    @Test fun aCutReceiptLinkIsNeverAReference() {
        // 15 characters survive the cut: long enough for an id, so only the guard rejects it.
        val cut = sample2.substringBefore("YNnaM")
        assertNull(CbeSms.read("$cut\u2026", max)!!.receiptId)
        assertNull(CbeSms.read("$cut...", max)!!.receiptId)
        // Cut with no ellipsis at all: still never a shorter (different) reference.
        assertNull(CbeSms.read(cut, max)!!.receiptId)
    }

    @Test fun aCutPreviewIsNotIncome() {
        assertNull(CbeSms.read("Dear Abebaw Kebede Mekonnen You have received ETB 3,0\u2026", max))
        assertNull(CbeSms.read("Dear Abebaw Kebede Mekonnen You have received ETB 3,000.00 from account 1**65\u2026", max))
    }

    @Test fun otherCbeTextsAreNotIncome() {
        assertNull(CbeSms.read("Dear Abebaw You have transfered ETB 500.00 to Abebe on 10/11/2026. Thanks for Banking with CBE.", max))
        assertNull(CbeSms.read("Your current balance is ETB3,000.12. Thanks for Banking with CBE.", max))
    }

    @Test fun aBigReceivedPaymentIsKeptOnlyAboveTheCapIsNot() {
        // D5: 60,000 ETB is recorded (PaymentMatcher keeps it out of matching); above 300,000 is not.
        assertEquals(6_000_000L, CbeSms.read(sample2.replace("ETB 3,000.00", "ETB 60,000.00"), max)!!.amountMinor)
        assertNull(CbeSms.read(sample2.replace("ETB 3,000.00", "ETB 300,000.01"), max)!!.amountMinor)
    }

    @Test fun moneyUsesTheSharedExactConversion() {
        // Details are in MoneyTextTest (O121); here: CBE's own amount/balance shapes.
        val f = CbeSms.read(sample2.replace("ETB 3,000.00", "ETB 4.35"), max)!!
        assertEquals(435L, f.amountMinor)
        assertEquals(300_012L, f.balanceMinor)
    }

    @Test fun incomingCountSeesEverySmsInAJoinedTextAndNoneInALabel() {
        // O120/D4: `when` is trusted only for ONE SMS; a BigText body can join several.
        assertEquals(1, CbeSms.incomingCount(sample2))
        assertEquals(2, CbeSms.incomingCount(sample1 + "\n" + sample3))
        assertEquals(0, CbeSms.incomingCount("SIM1"))
    }

    @Test fun aOneLetterNameIsNotAPayer() {
        val f = CbeSms.read(sample2.replace("(Wasihun H/mariam W/tinsae)", "(A)"), max)!!
        assertNull(f.payerName)
    }
}
