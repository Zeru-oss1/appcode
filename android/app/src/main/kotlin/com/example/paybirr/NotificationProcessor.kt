package com.example.paybirr

import android.content.Context
import android.util.Log

/**
 * Formerly the coroutine that handed every saved payment to an immediate paymentEvents upload.
 *
 * Task 6 part C (owner D1, 2026-11-03): that upload is gone, so there is nothing to hand off
 * and no coroutine is started (no wake-up per payment). [start] is kept because the listener
 * service calls it on connect; it only logs once.
 */
object NotificationProcessor {
    private const val TAG = "PaybirrNotifProc"

    @Volatile private var isStarted = false

    fun start(context: Context) {
        if (isStarted) return
        isStarted = true
        Log.d(TAG, "NotificationProcessor idle (part C: no upload handoff)")
    }
}
