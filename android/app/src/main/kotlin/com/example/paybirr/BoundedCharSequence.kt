package com.example.paybirr

import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Task 9 (PREMIUM_SPEC §4.6.1): Runtime ReDoS guard for remote-supplied regexes.
 *
 * Layered protection:
 * 1. [RegexExecutionGuard]: runs remote regex work on a dedicated single daemon thread with a
 *    hard wall-clock timeout ([DEFAULT_MAX_DURATION_MS] = 150 ms). This is essential on Android
 *    devices because AOSP's ICU `Matcher` calls `input.toString()` once and passes the String to
 *    native C++ ICU, bypassing `CharSequence.charAt()` completely.
 *    If a native ICU match ever stalls past the deadline, the guard trips a process-wide circuit
 *    breaker ([isRemoteDisabledForProcess]) so no second hung thread is ever spawned and the
 *    caller immediately rolls back and re-parses with the built-in hardcoded patterns on the
 *    capture worker (Rule 6 — no payment is ever lost, and Remote Config never freezes).
 * 2. [BoundedCharSequence]: additionally enforces a character-read step cap ([DEFAULT_MAX_OPS])
 *    and wall-time deadline on JVM regex engines (OpenJDK / JUnit unit tests).
 */
class RegexExecutionLimitException(message: String) : RuntimeException(message)

object RegexExecutionGuard {
    const val DEFAULT_TIMEOUT_MS = BoundedCharSequence.DEFAULT_MAX_DURATION_MS

    private val lock = Any()
    private val remoteDisabledForProcess = AtomicBoolean(false)
    private var worker: ExecutorService? = null

    fun isRemoteDisabledForProcess(): Boolean = remoteDisabledForProcess.get()

    /**
     * Executes [block] on a dedicated single daemon thread with a hard [timeoutMs] deadline.
     * Throws [RegexExecutionLimitException] if the deadline is exceeded or if a prior remote regex
     * timed out in this process (circuit breaker).
     */
    fun <T> runWithTimeout(
        timeoutMs: Long = DEFAULT_TIMEOUT_MS,
        block: () -> T,
    ): T {
        if (remoteDisabledForProcess.get()) {
            throw RegexExecutionLimitException("REMOTE_REGEX_CIRCUIT_OPEN")
        }
        val exec = getOrCreateWorker()
        val future = exec.submit(Callable { block() })
        return try {
            future.get(timeoutMs.coerceAtLeast(1L), TimeUnit.MILLISECONDS)
        } catch (e: TimeoutException) {
            // Native ICU on Android cannot be interrupted; trip circuit breaker so at most one
            // daemon thread can ever remain stuck for the lifetime of this process.
            future.cancel(true)
            remoteDisabledForProcess.set(true)
            throw RegexExecutionLimitException("REGEX_WALL_TIMEOUT")
        } catch (e: ExecutionException) {
            val cause = e.cause
            when (cause) {
                is RegexExecutionLimitException -> throw cause
                is RuntimeException -> throw cause
                is Error -> throw cause
                else -> throw RuntimeException("REGEX_EXECUTION_FAILED", cause)
            }
        } catch (e: InterruptedException) {
            Thread.currentThread().interrupt()
            future.cancel(true)
            throw RegexExecutionLimitException("REGEX_INTERRUPTED")
        }
    }

    /** Test-only helper to reset the process circuit breaker between independent JUnit cases. */
    internal fun resetForTesting() {
        synchronized(lock) {
            remoteDisabledForProcess.set(false)
            worker?.shutdownNow()
            worker = null
        }
    }

    private fun getOrCreateWorker(): ExecutorService {
        synchronized(lock) {
            val existing = worker
            if (existing != null && !existing.isShutdown) return existing
            val created = Executors.newSingleThreadExecutor { r ->
                Thread(r, "paybirr-regex-guard").apply { isDaemon = true }
            }
            worker = created
            return created
        }
    }
}

class BoundedCharSequence private constructor(
    private val delegate: CharSequence,
    private val budget: Budget,
) : CharSequence {

    private class Budget(
        val maxOps: Int,
        val deadlineNanos: Long,
        val nanoTime: () -> Long,
    ) {
        var ops: Int = 0

        fun consume() {
            ops++
            if (ops > maxOps) {
                throw RegexExecutionLimitException("REGEX_STEP_LIMIT")
            }
            if ((ops and 0x3FF) == 0 && nanoTime() > deadlineNanos) {
                throw RegexExecutionLimitException("REGEX_TIME_LIMIT")
            }
        }
    }

    constructor(
        delegate: CharSequence,
        maxOps: Int = DEFAULT_MAX_OPS,
        maxDurationMs: Long = DEFAULT_MAX_DURATION_MS,
        nanoTime: () -> Long = System::nanoTime,
    ) : this(
        delegate = delegate,
        budget = Budget(
            maxOps = maxOps.coerceAtLeast(1),
            deadlineNanos = nanoTime() + maxDurationMs.coerceAtLeast(1L) * 1_000_000L,
            nanoTime = nanoTime,
        ),
    )

    override val length: Int
        get() = delegate.length

    override fun get(index: Int): Char {
        budget.consume()
        return delegate[index]
    }

    override fun subSequence(startIndex: Int, endIndex: Int): CharSequence {
        budget.consume()
        return BoundedCharSequence(delegate.subSequence(startIndex, endIndex), budget)
    }

    override fun toString(): String {
        budget.consume()
        return delegate.toString()
    }

    companion object {
        const val DEFAULT_MAX_OPS = 200_000
        const val DEFAULT_MAX_DURATION_MS = 150L
    }
}
