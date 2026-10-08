package com.example.paybirr

import android.content.Context
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch

/**
 * DECOUPLED LIFECYCLE & BUSINESS ISOLATION:
 * Application-scoped coroutine consumer.
 * ONLY handles network handoff (Firestore Sync) AFTER data is safely on disk.
 */
object NotificationProcessor {
    private const val TAG = "PaybirrNotifProc"

    data class SyncEvent(
        val insertedId: String,
        val businessId: String
    )

    private val processorScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    val channel = Channel<SyncEvent>(capacity = Channel.UNLIMITED)

    private var isStarted = false

    fun start(context: Context) {
        if (isStarted) return
        isStarted = true
        
        val appContext = context.applicationContext
        processorScope.launch {
            Log.d(TAG, "🚀 NotificationProcessor Coroutine started")
            for (syncEvent in channel) {
                try {
                    // Handoff to immediate Firestore sync with 3-second timeout & offline pre-flight check
                    Log.i("PaybirrCaptureDiag", "SYNC_HANDOFF_STARTED")
                    FirestoreSyncManager.attemptImmediateSync(appContext, syncEvent.insertedId, syncEvent.businessId)
                } catch (e: Exception) {
                    Log.i("PaybirrCaptureDiag", "SYNC_HANDOFF_FAILED error=${e.javaClass.simpleName}")
                }
            }
        }
    }
}
