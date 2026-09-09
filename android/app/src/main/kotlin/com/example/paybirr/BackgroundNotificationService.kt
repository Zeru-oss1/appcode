package com.example.paybirr

import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * BackgroundNotificationService — DEPRECATED / NO-OP
 *
 * This class is intentionally emptied as part of the FINAL ARCHITECTURE migration.
 *
 * OLD ROLE: Spawned a headless Flutter engine in the background to parse
 *           notifications and sync to Firestore.
 *
 * WHY REMOVED:
 *   - Required PARTIAL_WAKE_LOCK (battery drain)
 *   - Needed MethodChannel bridge for simple data passing
 *   - Flutter engine startup adds ~800ms latency
 *   - Fragile in killed-app state on Samsung OneUI Doze
 *
 * NEW ROLE OF EACH COMPONENT:
 *   ┌─────────────────────────────────────────────────────────────────┐
 *   │ NotificationListenerService → NativePaymentParser              │
 *   │   → NativePaymentDatabase (SQLite, WAL, dedup)                 │
 *   │   → FirestoreSyncWorker (WorkManager, no wake lock needed)     │
 *   └─────────────────────────────────────────────────────────────────┘
 *
 * This file is kept to avoid AndroidManifest.xml changes. The service is
 * never started.
 */
object BackgroundNotificationService {

    private const val TAG = "PaybirrBgSvc"

    fun start(context: Context) {
        Log.w(TAG, "⚠️ BackgroundNotificationService.start() called but service is deprecated — ignoring")
    }
}
