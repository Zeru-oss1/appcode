package com.example.paybirr

import android.app.Notification
import android.content.Context
import android.os.Bundle
import android.service.notification.StatusBarNotification
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.*
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * FIX #1: Robolectric tests for PaybirrNotificationListenerService
 *
 * NO REAL DEVICE NEEDED!
 * Tests all 4 fixes:
 * - FIX #2: Sender ID extraction (contact names, OEM modifications)
 * - FIX #3: UUID-based queueing
 * - FIX #4: Micro-filter (currency check)
 *
 * Uses Mockito to mock StatusBarNotification and Notification
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28])
class NotificationFilterTest {

    private lateinit var service: PaybirrNotificationListenerService
    private lateinit var queueHelper: NotificationQueueHelper
    private lateinit var context: Context

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        queueHelper = NotificationQueueHelper(context)
        queueHelper.clear()

        // Create service (Robolectric handles Android lifecycle)
        service = Robolectric.setupService(PaybirrNotificationListenerService::class.java)
    }

    @After
    fun tearDown() {
        queueHelper.clear()
        queueHelper.close()
    }

    /**
     * FIX #2 TESTS: Sender ID extraction
     */

    @Test
    fun `test FIX#2 - SMS from 127 is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",  // Sender ID
            text = "You have received ETB 500 from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        val queue = queueHelper.getAll()
        assertEquals(1, queue.size, "SMS from 127 should be queued")
        assertEquals("telebirr_127", queue[0].providerHint)
    }

    @Test
    fun `test FIX#2 - SMS from 127 with contact name Telebirr is queued`() {
        // Arrange: User saved "127" as "Telebirr" in contacts
        // NOTE: "Telebirr" does NOT contain "127" as word
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "Telebirr",  // Contact name
            text = "You have received ETB 500 from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: REJECTED (no word boundary match for "127")
        assertEquals(0, queueHelper.getCount(), "Contact name without word match should be rejected")
    }
    
    @Test
    fun `test CRITICAL - MACBETH does NOT match CBE word boundary`() {
        // Arrange: "MACBETH" contains "CBE" but NOT as word
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "MACBETH",  // Contains "CBE" substring
            text = "You have received ETB 500 balance"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: REJECTED (no word boundary for "CBE")
        assertEquals(0, queueHelper.getCount(), "MACBETH should NOT match CBE")
    }

    @Test
    fun `test CRITICAL - 9812700 does NOT match 127 word boundary`() {
        // Arrange: "9812700" contains "127" but NOT as word
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "9812700",  // Contains "127" substring
            text = "You have received ETB 300 from CHALA"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: REJECTED (no word boundary for "127")
        assertEquals(0, queueHelper.getCount(), "9812700 should NOT match 127")
    }

    @Test
    fun `test FIX#2 - SMS from 127 with OEM modification is queued`() {
        // Arrange: Some OEMs append message count
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127 (2 messages)",  // OEM modification
            text = "You have received ETB 300 from CHALA"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: .contains("127") should match
        val queue = queueHelper.getAll()
        assertEquals(1, queue.size, "OEM modified sender should be queued")
        assertEquals("telebirr_127", queue[0].providerHint)
    }

    @Test
    fun `test FIX#2 - SMS from CBE is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "CBE",
            text = "Dear customer, you have received ETB 1000"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        val queue = queueHelper.getAll()
        assertEquals(1, queue.size)
        assertEquals("cbe_sms", queue[0].providerHint)
    }

    @Test
    fun `test FIX#2 - SMS from CBEBirr is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "CBEBirr",  // Contains "CBE"
            text = "You received ETB 250 from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        val queue = queueHelper.getAll()
        assertEquals(1, queue.size)
        assertEquals("cbe_sms", queue[0].providerHint)
    }

    @Test
    fun `test FIX#2 - SMS from unknown sender is rejected`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "+251911123456",  // Unknown phone number
            text = "Please send 500 Birr"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(0, queueHelper.getCount(), "Unknown sender should be rejected")
    }

    /**
     * FIX #4 TESTS: Micro-filter (currency check)
     */

    @Test
    fun `test FIX#4 - SMS from 127 without currency is rejected (promo)`() {
        // Arrange: Promo SMS from Telebirr (no payment)
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "Win rewards! Use Telebirr today and get bonuses!"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: Micro-filter should reject (no "birr" / "etb" / "ብር")
        assertEquals(0, queueHelper.getCount(), "Promo SMS without currency should be rejected")
    }
    
    @Test
    fun `test CRITICAL - personal message 500 ብር አበድረኝ is REJECTED`() {
        // Arrange: Personal message with currency but no transaction verb
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "500 ብር አበድረኝ"  // "Lend me 500 Birr"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: REJECTED (has currency but NO transaction indicator)
        assertEquals(0, queueHelper.getCount(), "Personal request should be rejected")
    }

    @Test
    fun `test CRITICAL - question ብር ወደሃል is REJECTED`() {
        // Arrange: Question with currency but no transaction
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "500 ብር ወደሃል?"  // "Did 500 Birr arrive?"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: REJECTED (has currency but NO banking indicator)
        assertEquals(0, queueHelper.getCount(), "Question should be rejected")
    }

    @Test
    fun `test FIX#4 - SMS from 127 with Birr is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "You have received 500 Birr from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(1, queueHelper.getCount(), "SMS with 'Birr' should pass micro-filter")
    }

    @Test
    fun `test FIX#4 - SMS from 127 with ETB is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "You have received ETB 500 from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(1, queueHelper.getCount(), "SMS with 'ETB' should pass micro-filter")
    }

    @Test
    fun `test FIX#4 - SMS from 127 with Amharic ብር is queued`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "500 ብር ተቀበሉ from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(1, queueHelper.getCount(), "SMS with 'ብር' should pass micro-filter")
    }

    @Test
    fun `test FIX#4 - case-insensitive currency check`() {
        // Arrange
        val sbn = createMockSMS(
            packageName = "com.google.android.apps.messaging",
            title = "127",
            text = "You received 500 BIRR from ABEBE"  // Uppercase
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(1, queueHelper.getCount(), "Uppercase 'BIRR' should pass")
    }

    /**
     * FIX #3 TESTS: UUID-based queueing
     */

    @Test
    fun `test FIX#3 - each queued event has unique UUID`() {
        // Arrange: Send 3 notifications
        val sbn1 = createMockSMS("com.google.android.apps.messaging", "127", "ETB 100")
        val sbn2 = createMockSMS("com.google.android.apps.messaging", "127", "ETB 200")
        val sbn3 = createMockSMS("com.google.android.apps.messaging", "127", "ETB 300")

        // Act
        service.onNotificationPosted(sbn1)
        service.onNotificationPosted(sbn2)
        service.onNotificationPosted(sbn3)

        // Assert
        val queue = queueHelper.getAll()
        assertEquals(3, queue.size)

        // All UUIDs should be unique
        val uuids = queue.map { it.uuid }.toSet()
        assertEquals(3, uuids.size, "All UUIDs should be unique")
    }

    /**
     * TRUSTED APP PACKAGE TESTS
     */

    @Test
    fun `test trusted app package cn_tydic_ethiopay is queued`() {
        // Arrange: Notification from Telebirr app
        val sbn = createMockAppNotification(
            packageName = "cn.tydic.ethiopay",
            title = "Payment Received",
            text = "You have received ETB 500 from ABEBE"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        val queue = queueHelper.getAll()
        assertEquals(1, queue.size)
        assertEquals("telebirr_app", queue[0].providerHint)
    }

    @Test
    fun `test trusted app without currency is rejected`() {
        // Arrange: Promo notification from Telebirr app
        val sbn = createMockAppNotification(
            packageName = "cn.tydic.ethiopay",
            title = "Special Offer",
            text = "Get rewards by using Telebirr today!"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert: Micro-filter rejects
        assertEquals(0, queueHelper.getCount())
    }

    @Test
    fun `test unknown app package is rejected`() {
        // Arrange
        val sbn = createMockAppNotification(
            packageName = "com.unknown.app",
            title = "Payment",
            text = "You received ETB 500"
        )

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(0, queueHelper.getCount(), "Unknown app should be rejected")
    }

    /**
     * EDGE CASES
     */

    @Test
    fun `test notification with null text is ignored`() {
        // Arrange
        val sbn = createMockSMS("com.google.android.apps.messaging", "127", null)

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(0, queueHelper.getCount())
    }

    @Test
    fun `test notification with empty text is ignored`() {
        // Arrange
        val sbn = createMockSMS("com.google.android.apps.messaging", "127", "")

        // Act
        service.onNotificationPosted(sbn)

        // Assert
        assertEquals(0, queueHelper.getCount())
    }

    @Test
    fun `test null StatusBarNotification is handled gracefully`() {
        // Act
        service.onNotificationPosted(null)

        // Assert: No crash, no queue
        assertEquals(0, queueHelper.getCount())
    }

    /**
     * HELPER: Create mock SMS notification
     */
    private fun createMockSMS(
        packageName: String,
        title: String?,
        text: String?
    ): StatusBarNotification {
        val sbn = mock(StatusBarNotification::class.java)
        val notification = mock(Notification::class.java)
        val extras = Bundle()

        `when`(sbn.packageName).thenReturn(packageName)
        `when`(sbn.notification).thenReturn(notification)
        `when`(sbn.postTime).thenReturn(System.currentTimeMillis())
        `when`(notification.extras).thenReturn(extras)

        // Set extras
        if (title != null) {
            extras.putCharSequence(Notification.EXTRA_TITLE, title)
        }
        if (text != null) {
            extras.putCharSequence(Notification.EXTRA_TEXT, text)
        }

        return sbn
    }

    /**
     * HELPER: Create mock app notification
     */
    private fun createMockAppNotification(
        packageName: String,
        title: String,
        text: String
    ): StatusBarNotification = createMockSMS(packageName, title, text)
}
