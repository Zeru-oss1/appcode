package com.example.paybirr

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Collections
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference

/** O8: capture queue, account binding of waiting work, per-thread callback ids. Plain JVM. */
class CaptureQueueTest {

    private class Recorder<T : Any>(capacity: Int, private val onItem: (T) -> Unit = {}) {
        val handled: MutableList<T> = Collections.synchronizedList(mutableListOf())
        val threads: MutableSet<String> = Collections.synchronizedSet(mutableSetOf())
        val failures: MutableList<String> = Collections.synchronizedList(mutableListOf())
        val idleCount = AtomicInteger(0)
        val maxRunning = AtomicInteger(0)
        private val running = AtomicInteger(0)

        val queue = CaptureQueue<T>(
            capacity = capacity,
            threadName = "test-capture",
            handler = { item ->
                maxRunning.accumulateAndGet(running.incrementAndGet()) { a, b -> maxOf(a, b) }
                try {
                    threads.add(Thread.currentThread().name)
                    onItem(item)
                    handled.add(item)
                } finally {
                    running.decrementAndGet()
                }
            },
            onIdle = { idleCount.incrementAndGet() },
            onFailure = { failures.add(it) },
        )
    }

    private class WorkerKilled : Error()

    private fun waitUntil(timeoutMs: Long = 3_000, condition: () -> Boolean) {
        val deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeoutMs)
        while (!condition()) {
            if (System.nanoTime() > deadline) throw AssertionError("timed out")
            Thread.sleep(5)
        }
    }

    // ── Queue ────────────────────────────────────────────────────────────────

    @Test(timeout = 10_000)
    fun runsInArrivalOrderOnOneWorkerThreadNeverTheCaller() {
        val r = Recorder<Int>(capacity = 64)
        for (i in 1..50) assertTrue(r.queue.offer(i))

        waitUntil { r.handled.size == 50 }
        assertEquals((1..50).toList(), r.handled.toList())
        assertEquals(setOf("test-capture"), r.threads.toSet())
        assertEquals(1, r.maxRunning.get())
        waitUntil { r.idleCount.get() >= 1 }
    }

    @Test(timeout = 10_000)
    fun manyProducersNeverRunInParallelAndKeepEachProducersOrder() {
        val r = Recorder<Int>(capacity = 128) { Thread.sleep(1) }
        val producers = (0 until 4).map { p ->
            Thread { for (i in 0 until 25) assertTrue(r.queue.offer(p * 100 + i)) }
        }
        producers.forEach { it.start() }
        producers.forEach { it.join() }

        waitUntil { r.handled.size == 100 }
        assertEquals(1, r.maxRunning.get())
        assertEquals(100, r.handled.toSet().size)
        for (p in 0 until 4) {
            val mine = r.handled.filter { it / 100 == p }
            assertEquals((0 until 25).map { p * 100 + it }, mine)
        }
    }

    @Test(timeout = 10_000)
    fun fullQueueNeverBlocksTheCallerAndReportsTheRefusal() {
        val gate = CountDownLatch(1)
        val started = CountDownLatch(1)
        val r = Recorder<Int>(capacity = 4) { item ->
            if (item == 0) {
                started.countDown()
                gate.await(5, TimeUnit.SECONDS)
            }
        }
        assertTrue(r.queue.offer(0))
        assertTrue(started.await(2, TimeUnit.SECONDS)) // worker is now held on item 0
        for (i in 1..4) assertTrue(r.queue.offer(i))

        val t0 = System.nanoTime()
        val accepted = r.queue.offer(5)
        val callerWaitedMs = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - t0)

        // Refused, immediately, and the caller is told (it logs and asks for a recovery scan).
        assertFalse(accepted)
        assertTrue("caller waited ${callerWaitedMs}ms", callerWaitedMs < 200)
        assertEquals(4, r.queue.depth())

        gate.countDown()
        waitUntil { r.handled.size == 5 }
        assertEquals(listOf(0, 1, 2, 3, 4), r.handled.toList()) // nothing accepted was lost
        assertEquals(1, r.maxRunning.get())
        waitUntil { r.idleCount.get() >= 1 } // drain → idle hook, where recovery runs
    }

    @Test(timeout = 10_000)
    fun failingItemIsLoggedAndTheQueueKeepsGoing() {
        val r = Recorder<Int>(capacity = 8) { if (it == 2) throw IllegalStateException("x") }
        listOf(1, 2, 3).forEach { assertTrue(r.queue.offer(it)) }

        waitUntil { r.handled.size == 2 }
        assertEquals(listOf(1, 3), r.handled.toList())
        assertEquals(listOf("CAPTURE_TASK_FAILED error=IllegalStateException"), r.failures.toList())
    }

    @Test(timeout = 10_000)
    fun serviceRecreationKeepsWaitingWorkAndOrder() {
        val gate = CountDownLatch(1)
        val started = CountDownLatch(1)
        val r = Recorder<String>(capacity = 8) { item ->
            if (item == "a1") {
                started.countDown()
                gate.await(5, TimeUnit.SECONDS)
            }
        }
        // Service instance A posts, then is destroyed: the queue has no clear/shutdown call.
        assertTrue(r.queue.offer("a1"))
        assertTrue(started.await(2, TimeUnit.SECONDS))
        assertTrue(r.queue.offer("a2"))
        // Recreated instance B posts to the same process-wide queue.
        assertTrue(r.queue.offer("b1"))

        gate.countDown()
        waitUntil { r.handled.size == 3 }
        assertEquals(listOf("a1", "a2", "b1"), r.handled.toList())
        assertEquals(1, r.maxRunning.get())
        assertEquals(setOf("test-capture"), r.threads.toSet())
    }

    @Test(timeout = 10_000)
    fun deadWorkerIsReplacedAndQueuedItemsAreKept() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            if (e !is WorkerKilled) previous?.uncaughtException(t, e)
        }
        try {
            val gate = CountDownLatch(1)
            val started = CountDownLatch(1)
            val r = Recorder<String>(capacity = 8) { item ->
                if (item == "kill") {
                    started.countDown()
                    gate.await(5, TimeUnit.SECONDS)
                    throw WorkerKilled()
                }
            }
            assertTrue(r.queue.offer("kill"))
            assertTrue(started.await(2, TimeUnit.SECONDS))
            assertTrue(r.queue.offer("a"))
            assertTrue(r.queue.offer("b"))

            gate.countDown()
            waitUntil { !r.queue.workerAliveForTest() }
            assertEquals(2, r.queue.depth()) // waiting items survived the dead worker

            assertTrue(r.queue.offer("c")) // next offer starts a new worker
            waitUntil { r.handled.size == 3 }
            assertEquals(listOf("a", "b", "c"), r.handled.toList())
        } finally {
            Thread.setDefaultUncaughtExceptionHandler(previous)
        }
    }

    // ── Account binding (G1) ───────────────────────────────────────────────────

    @Test fun sameAccountStores() {
        assertEquals(QueuedScopeDecision.STORE, queuedScopeDecision("A", 2_000, "A", 1_000))
    }

    @Test fun logoutWhileWaitingDrops() {
        assertEquals(QueuedScopeDecision.DROP_SCOPE_MISSING, queuedScopeDecision("A", 2_000, null, null))
        assertEquals(QueuedScopeDecision.DROP_SCOPE_MISSING, queuedScopeDecision("A", 2_000, "", 1_000))
    }

    @Test fun switchAToBNeverWritesToB() {
        assertEquals(QueuedScopeDecision.DROP_ACCOUNT_CHANGED, queuedScopeDecision("A", 2_000, "B", 3_000))
        // Even if the phone clock was moved back so B's scope looks older than the SMS.
        assertEquals(QueuedScopeDecision.DROP_ACCOUNT_CHANGED, queuedScopeDecision("A", 2_000, "B", 1_500))
    }

    @Test fun aSignsOutAndBackInOldNotificationIsNotReassigned() {
        assertEquals(QueuedScopeDecision.DROP_BEFORE_SCOPE, queuedScopeDecision("A", 2_000, "A", 3_000))
        // A notification that arrives after the new login belongs to the new session.
        assertEquals(QueuedScopeDecision.STORE, queuedScopeDecision("A", 3_500, "A", 3_000))
    }

    @Test fun recoveredNotificationUsesReplayProtection() {
        assertEquals(QueuedScopeDecision.DROP_BEFORE_SCOPE, queuedScopeDecision(null, 2_000, "A", 3_000))
        assertEquals(QueuedScopeDecision.STORE, queuedScopeDecision(null, 3_500, "A", 3_000))
        assertEquals(QueuedScopeDecision.DROP_SCOPE_MISSING, queuedScopeDecision(null, 3_500, null, null))
    }

    @Test(timeout = 10_000)
    fun accountSwitchWhileWaitingNeverReachesTheNewAccount() {
        class Item(val name: String, val uidAtPost: String, val postTime: Long)

        val scopeOwner = AtomicReference<String?>("A")
        val scopeSince = AtomicLong(1_000)
        val decisions = Collections.synchronizedMap(mutableMapOf<String, QueuedScopeDecision>())
        val gate = CountDownLatch(1)
        val started = CountDownLatch(1)
        val r = Recorder<Item>(capacity = 8) { item ->
            if (item.name == "hold") {
                started.countDown()
                gate.await(5, TimeUnit.SECONDS)
            } else {
                decisions[item.name] =
                    queuedScopeDecision(item.uidAtPost, item.postTime, scopeOwner.get(), scopeSince.get())
            }
        }
        assertTrue(r.queue.offer(Item("hold", "A", 1_500)))
        assertTrue(started.await(2, TimeUnit.SECONDS))
        assertTrue(r.queue.offer(Item("paidWhileA", "A", 2_000)))

        // While it waits: A signs out, B signs in.
        scopeOwner.set(null)
        scopeSince.set(3_000)
        scopeOwner.set("B")
        assertTrue(r.queue.offer(Item("paidWhileB", "B", 3_500)))

        gate.countDown()
        waitUntil { r.handled.size == 3 }
        assertEquals(QueuedScopeDecision.DROP_ACCOUNT_CHANGED, decisions["paidWhileA"])
        assertEquals(QueuedScopeDecision.STORE, decisions["paidWhileB"])
    }

    // ── Callback ids ─────────────────────────────────────────────────────────

    @Test(timeout = 10_000)
    fun eachThreadSeesOnlyItsOwnCallbackId() {
        val mainId = CaptureCallbackId.allocate()
        val workerId = CaptureCallbackId.allocate()
        val workerSaw = Collections.synchronizedList(mutableListOf<Long>())
        val inWorker = CountDownLatch(1)
        val mainDone = CountDownLatch(1)

        val worker = Thread {
            CaptureCallbackId.bind(workerId) {
                workerSaw.add(CaptureCallbackId.current())
                inWorker.countDown()
                mainDone.await(2, TimeUnit.SECONDS)
                workerSaw.add(CaptureCallbackId.current())
            }
            workerSaw.add(CaptureCallbackId.current())
        }
        worker.start()
        CaptureCallbackId.bind(mainId) {
            assertTrue(inWorker.await(2, TimeUnit.SECONDS))
            assertEquals(mainId, CaptureCallbackId.current())
            mainDone.countDown()
        }
        worker.join(2_000)

        assertEquals(listOf(workerId, workerId, 0L), workerSaw.toList())
        assertEquals(0L, CaptureCallbackId.current())
    }

    @Test fun nestedBindRestoresTheOuterId() {
        CaptureCallbackId.bind(11L) {
            CaptureCallbackId.bind(12L) { assertEquals(12L, CaptureCallbackId.current()) }
            assertEquals(11L, CaptureCallbackId.current())
        }
        assertEquals(0L, CaptureCallbackId.current())
    }

    @Test(timeout = 10_000)
    fun allocatedIdsAreUniqueAcrossThreads() {
        val ids = Collections.synchronizedSet(mutableSetOf<Long>())
        val threads = (0 until 4).map { Thread { repeat(1_000) { ids.add(CaptureCallbackId.allocate()) } } }
        threads.forEach { it.start() }
        threads.forEach { it.join() }
        assertEquals(4_000, ids.size)
    }
}
