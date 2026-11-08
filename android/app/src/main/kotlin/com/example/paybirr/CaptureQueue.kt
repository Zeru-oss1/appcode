package com.example.paybirr

import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.atomic.AtomicLong

/**
 * O8: one background worker for notification capture (plain JVM, unit-tested directly).
 *
 * - [offer] never blocks the caller (the main thread). `false` = full: the caller must log it
 *   and ask for a recovery scan — work is never dropped silently and never run on the caller.
 * - Exactly one consumer thread: items run one at a time, in arrival order.
 * - Never shut down or cleared: queued work outlives a destroyed service instance. A failing
 *   item (Exception) is logged and the next one runs. An Error still ends the worker; on
 *   Android that ends the process, as before O8 — in plain JVM the next [offer] starts a new
 *   worker and the queued items are kept.
 * - [onIdle] runs on the worker each time the queue becomes empty.
 */
class CaptureQueue<T : Any>(
    capacity: Int,
    private val threadName: String,
    private val handler: (T) -> Unit,
    private val onIdle: () -> Unit,
    private val onFailure: (String) -> Unit,
) {
    private val queue = ArrayBlockingQueue<T>(capacity)
    private val lock = Any()
    private var worker: Thread? = null

    fun offer(item: T): Boolean {
        val accepted = queue.offer(item)
        ensureWorker()
        return accepted
    }

    fun depth(): Int = queue.size

    internal fun workerAliveForTest(): Boolean = synchronized(lock) { worker?.isAlive == true }

    private fun ensureWorker() {
        synchronized(lock) {
            if (worker?.isAlive == true) return
            worker = Thread({ runLoop() }, threadName).apply {
                isDaemon = true
                start()
            }
        }
    }

    private fun runLoop() {
        while (true) {
            val item = try {
                queue.take()
            } catch (e: InterruptedException) {
                continue
            }
            try {
                handler(item)
            } catch (e: Exception) {
                onFailure("CAPTURE_TASK_FAILED error=${e.javaClass.simpleName}")
            }
            if (queue.isEmpty()) {
                try {
                    onIdle()
                } catch (e: Exception) {
                    onFailure("CAPTURE_IDLE_FAILED error=${e.javaClass.simpleName}")
                }
            }
        }
    }
}

/**
 * O8: per-thread callback id for capture diagnostics. The main thread and the worker each
 * see only the id of the notification they are handling, so every log line of one callback
 * carries the same number even while another callback is being processed.
 */
internal object CaptureCallbackId {
    private val next = AtomicLong(0L)
    private val threadId = ThreadLocal<Long?>()

    fun allocate(): Long = next.incrementAndGet()

    fun current(): Long = threadId.get() ?: 0L

    inline fun <R> bind(id: Long, block: () -> R): R {
        val previous = swap(id)
        try {
            return block()
        } finally {
            swap(previous)
        }
    }

    @PublishedApi
    internal fun swap(id: Long?): Long? {
        val previous = threadId.get()
        if (id == null) threadId.remove() else threadId.set(id)
        return previous
    }
}

internal enum class QueuedScopeDecision { STORE, DROP_SCOPE_MISSING, DROP_ACCOUNT_CHANGED, DROP_BEFORE_SCOPE }

/**
 * O8 / G1: may a waiting notification be stored under the scope that is current NOW?
 *
 * @param boundUid the signed-in uid read when the notification arrived. Null only for a
 *   recovered notification: no arrival-time binding exists, so replay protection alone applies
 *   (the same protection the live path had before O8).
 *
 * The account check runs before the time check, so A→B is refused even if the phone clock
 * was moved back.
 */
internal fun queuedScopeDecision(
    boundUid: String?,
    postTimeMs: Long,
    scopeOwnerUid: String?,
    scopeEstablishedAtMs: Long?,
): QueuedScopeDecision {
    if (scopeOwnerUid.isNullOrBlank() || scopeEstablishedAtMs == null) {
        return QueuedScopeDecision.DROP_SCOPE_MISSING
    }
    if (boundUid != null && boundUid != scopeOwnerUid) return QueuedScopeDecision.DROP_ACCOUNT_CHANGED
    if (postTimeMs < scopeEstablishedAtMs) return QueuedScopeDecision.DROP_BEFORE_SCOPE
    return QueuedScopeDecision.STORE
}
