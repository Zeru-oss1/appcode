package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** O121: the one exact text → minor-units conversion for every bank. Plain JVM. */
class MoneyTextTest {
    private val cap = 300_000L // owner D5 (2026-11-10): parser cap

    @Test fun centsThatADoubleWouldLoseAreExact() {
        assertEquals(29L, MoneyText.toMinor("0.29", cap))
        assertEquals(435L, MoneyText.toMinor("4.35", cap))
        assertEquals(1015L, MoneyText.toMinor("10.15", cap))
        assertEquals(300_012L, MoneyText.toMinor("3,000.12", cap))
    }

    @Test fun telebirrAndCbeFormats() {
        assertEquals(125_000L, MoneyText.toMinor("1,250.00", cap))
        assertEquals(125_000L, MoneyText.toMinor("1250", cap))
        assertEquals(150L, MoneyText.toMinor("1.5", cap))
        assertEquals(5_131L, MoneyText.toMinor(" 51.31 ", cap))
    }

    @Test fun aSentencePeriodIsNotADecimalPoint() {
        assertEquals(125_000L, MoneyText.toMinor("1250.", cap))
        assertEquals(125_000L, MoneyText.toMinor("1250,", cap))
        assertEquals(125_000L, MoneyText.toMinor("1,250.00,", cap))
        assertNull(MoneyText.toMinor("1250..", cap))
        assertNull(MoneyText.toMinor("1250,,", cap))
    }

    @Test fun invalidZeroOrAboveTheCapIsNull() {
        assertNull(MoneyText.toMinor(null, cap))
        assertNull(MoneyText.toMinor("", cap))
        assertNull(MoneyText.toMinor("0.00", cap))
        assertNull(MoneyText.toMinor("1,2", cap))
        assertNull(MoneyText.toMinor("12.345", cap))
        assertNull(MoneyText.toMinor("-5.00", cap))
        assertNull(MoneyText.toMinor("300,000.01", cap))
        assertEquals(30_000_000L, MoneyText.toMinor("300,000.00", cap))
        assertNull(MoneyText.toMinor("99999999999999999999", cap))
    }

    @Test fun aboveTheRequestCapIsStillKept() {
        // D5: 60,000 ETB received is recorded; PaymentMatcher keeps it out of matching.
        assertEquals(6_000_000L, MoneyText.toMinor("60,000.00", cap))
        assertEquals(false, PaymentMatcher.matchableAmount(6_000_000L))
    }
}
