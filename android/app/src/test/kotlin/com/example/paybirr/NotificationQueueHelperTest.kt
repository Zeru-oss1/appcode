package com.example.paybirr

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.assertFalse

/**
 * FIX #1: Robolectric tests for NotificationQueueHelper
 *
 * NO REAL DEVICE NEEDED!
 * Robolectric provides Android framework mocks
 *
 * Tests:
 * - UUID-based insertion (FIX #3)
 * - UUID-based deletion (FIX #3)
 * - List deletion (FIX #3)
 * - FIFO ordering
 * - Concurrent processing safety
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28])  // Android 9 (Pie)
class NotificationQueueHelperTest {

    private lateinit var context: Context
    private lateinit var queueHelper: NotificationQueueHelper

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        queueHelper = NotificationQueueHelper(context)
        queueHelper.clear()  // Start with clean slate
    }

    @After
    fun tearDown() {
        queueHelper.clear()
        queueHelper.close()
    }

    @Test
    fun `test insert with UUID creates record`() {
        // Arrange
        val uuid = "test-uuid-123"
        val providerHint = "telebirr_127"
        val text = "You have received ETB 500"

        // Act
        val result = queueHelper.insert(
            uuid = uuid,
            providerHint = providerHint,
            packageName = "com.test",
            senderId = "127",
            text = text,
            timestamp = System.currentTimeMillis()
        )

        // Assert
        assertTrue(result, "Insert should succeed")
        assertEquals(1, queueHelper.getCount())
    }

    @Test
    fun `test FIX#3 - UUID-based deletion prevents race conditions`() {
        // Arrange: Insert 3 events
        val uuid1 = "uuid-1"
        val uuid2 = "uuid-2"
        val uuid3 = "uuid-3"

        queueHelper.insert(uuid1, "telebirr_127", "pkg", "127", "Text 1", 1000L)
        queueHelper.insert(uuid2, "cbe_sms", "pkg", "CBE", "Text 2", 2000L)
        queueHelper.insert(uuid3, "telebirr_127", "pkg", "127", "Text 3", 3000L)

        assertEquals(3, queueHelper.getCount())

        // Act: Delete only uuid2 (middle event)
        val deleted = queueHelper.deleteByUuid(uuid2)

        // Assert: Only 1 deleted, others remain
        assertEquals(1, deleted)
        assertEquals(2, queueHelper.getCount())

        // Verify uuid1 and uuid3 still exist
        val remaining = queueHelper.getAll()
        val uuids = remaining.map { it.uuid }
        assertTrue(uuid1 in uuids, "UUID1 should remain")
        assertFalse(uuid2 in uuids, "UUID2 should be deleted")
        assertTrue(uuid3 in uuids, "UUID3 should remain")
    }

    @Test
    fun `test FIX#3 - delete by UUID list for batch processing`() {
        // Arrange: Insert 5 events
        val uuids = (1..5).map { "uuid-$it" }
        uuids.forEach { uuid ->
            queueHelper.insert(uuid, "telebirr_127", "pkg", "127", "Text $uuid", 1000L)
        }

        assertEquals(5, queueHelper.getCount())

        // Act: Delete 3 specific UUIDs
        val toDelete = listOf("uuid-2", "uuid-3", "uuid-4")
        val deleted = queueHelper.deleteByUuids(toDelete)

        // Assert
        assertEquals(3, deleted)
        assertEquals(2, queueHelper.getCount())

        // Verify correct ones remain
        val remaining = queueHelper.getAll().map { it.uuid }
        assertTrue("uuid-1" in remaining)
        assertTrue("uuid-5" in remaining)
        assertFalse("uuid-2" in remaining)
    }

    @Test
    fun `test FIFO ordering by queued_at timestamp`() {
        // Arrange: Insert 3 events with delays
        val uuid1 = "uuid-1"
        val uuid2 = "uuid-2"
        val uuid3 = "uuid-3"

        queueHelper.insert(uuid1, "telebirr_127", "pkg", "127", "Text 1", 1000L)
        Thread.sleep(10)  // Small delay to ensure different queued_at
        queueHelper.insert(uuid2, "cbe_sms", "pkg", "CBE", "Text 2", 2000L)
        Thread.sleep(10)
        queueHelper.insert(uuid3, "telebirr_127", "pkg", "127", "Text 3", 3000L)

        // Act
        val all = queueHelper.getAll()

        // Assert: FIFO order
        assertEquals(3, all.size)
        assertEquals(uuid1, all[0].uuid, "First inserted should be first")
        assertEquals(uuid2, all[1].uuid, "Second inserted should be second")
        assertEquals(uuid3, all[2].uuid, "Third inserted should be third")
    }

    @Test
    fun `test concurrent processing simulation - no data loss`() {
        // Arrange: Insert 10 events
        val uuids = (1..10).map { "uuid-$it" }
        uuids.forEach { uuid ->
            queueHelper.insert(uuid, "telebirr_127", "pkg", "127", "Text $uuid", 1000L)
        }

        // Act: Simulate concurrent processing
        // Thread 1: Process events 1-5
        val batch1 = listOf("uuid-1", "uuid-2", "uuid-3", "uuid-4", "uuid-5")
        queueHelper.deleteByUuids(batch1)

        // Thread 2: Process events 6-7 (while 1-5 being deleted)
        val batch2 = listOf("uuid-6", "uuid-7")
        queueHelper.deleteByUuids(batch2)

        // Assert: Correct count remains
        assertEquals(3, queueHelper.getCount())

        // Verify correct ones remain (8, 9, 10)
        val remaining = queueHelper.getAll().map { it.uuid }
        assertTrue("uuid-8" in remaining)
        assertTrue("uuid-9" in remaining)
        assertTrue("uuid-10" in remaining)
    }

    @Test
    fun `test duplicate UUID insertion is rejected`() {
        // Arrange
        val uuid = "duplicate-uuid"
        queueHelper.insert(uuid, "telebirr_127", "pkg", "127", "Text 1", 1000L)

        // Act: Try to insert same UUID again
        val result = queueHelper.insert(uuid, "cbe_sms", "pkg", "CBE", "Text 2", 2000L)

        // Assert: Second insert fails (PRIMARY KEY constraint)
        assertFalse(result, "Duplicate UUID should be rejected")
        assertEquals(1, queueHelper.getCount())
    }

    @Test
    fun `test getAll returns all fields correctly`() {
        // Arrange
        val uuid = "test-uuid"
        val providerHint = "telebirr_127"
        val packageName = "com.test.app"
        val senderId = "127"
        val text = "Payment notification text"
        val timestamp = 1625264000000L

        queueHelper.insert(uuid, providerHint, packageName, senderId, text, timestamp)

        // Act
        val all = queueHelper.getAll()

        // Assert
        assertEquals(1, all.size)
        val event = all[0]
        assertEquals(uuid, event.uuid)
        assertEquals(providerHint, event.providerHint)
        assertEquals(packageName, event.packageName)
        assertEquals(senderId, event.senderId)
        assertEquals(text, event.text)
        assertEquals(timestamp, event.timestamp)
        assertTrue(event.queuedAt > 0, "queuedAt should be set")
    }

    @Test
    fun `test clear removes all events`() {
        // Arrange: Insert multiple events
        (1..5).forEach { i ->
            queueHelper.insert("uuid-$i", "telebirr_127", "pkg", "127", "Text $i", 1000L)
        }
        assertEquals(5, queueHelper.getCount())

        // Act
        val deleted = queueHelper.clear()

        // Assert
        assertEquals(5, deleted)
        assertEquals(0, queueHelper.getCount())
        assertTrue(queueHelper.getAll().isEmpty())
    }

    @Test
    fun `test deleteByUuid with non-existent UUID returns 0`() {
        // Arrange
        queueHelper.insert("uuid-1", "telebirr_127", "pkg", "127", "Text", 1000L)

        // Act
        val deleted = queueHelper.deleteByUuid("non-existent-uuid")

        // Assert
        assertEquals(0, deleted, "Deleting non-existent UUID should return 0")
        assertEquals(1, queueHelper.getCount(), "Original event should remain")
    }

    @Test
    fun `test deleteByUuids with empty list returns 0`() {
        // Arrange
        queueHelper.insert("uuid-1", "telebirr_127", "pkg", "127", "Text", 1000L)

        // Act
        val deleted = queueHelper.deleteByUuids(emptyList())

        // Assert
        assertEquals(0, deleted)
        assertEquals(1, queueHelper.getCount())
    }

    @Test
    fun `test toMap conversion for MethodChannel`() {
        // Arrange
        val uuid = "test-uuid"
        queueHelper.insert(uuid, "telebirr_127", "pkg", "127", "Text", 1000L)
        val event = queueHelper.getAll()[0]

        // Act
        val map = event.toMap()

        // Assert
        assertEquals(uuid, map["uuid"])
        assertEquals("telebirr_127", map["provider_hint"])
        assertEquals("pkg", map["package_name"])
        assertEquals("127", map["sender_id"])
        assertEquals("Text", map["text"])
        assertEquals(1000L, map["timestamp"])
        assertTrue(map.containsKey("queued_at"))
    }
}
