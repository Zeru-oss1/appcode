package com.example.paybirr

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Source
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeout

/**
 * PR 1 — Single Active Owner Device (background OfferPublisher safeguard).
 *
 * Never signs out blindly on PERMISSION_DENIED (which also happens on the 20/50
 * daily offer limit or Q3). Instead, confirms against `_system/internal/owners/{uid}`
 * that a newer OTP session (`activeOwnerAuthTime > myTokenAuthTime`) took over.
 * Only when confirmed: stops native capture + WorkManager retries (saving Spark
 * quota), preserves local SQLite rows (G1), signs out Firebase, and posts a
 * high-importance Amharic security notification.
 */
object OwnerDeviceDisplacement {
    private const val TAG = "PaybirrDeviceGuard"
    private const val CHANNEL_ID = "paybirr_security_channel"
    private const val DISPLACEMENT_NOTICE_ID = 4721
    private const val CHECK_TIMEOUT_MS = 8_000L
    private const val NOT_DISPLACED_CACHE_MS = 15_000L
    private const val MAX_LABEL_LEN = 60
    internal const val DEFAULT_AMHARIC_DEVICE = "ሌላ ስልክ"
    internal const val DEFAULT_ENGLISH_MODEL = "Android Phone"

    private val cacheLock = Any()
    private var lastCheckedUid: String? = null
    private var lastNotDisplacedAtElapsedMs: Long = 0L

    enum class DenialStatus {
        /** Confirmed `myAuthTimeSec < serverAuthTimeSec`: capture stopped & signed out. */
        DISPLACED,
        /** Same-phone OTP refreshed `myAuthTimeSec > serverAuthTimeSec` before claim completed (e.g. Forgot PIN): transient retry, NOT `OFFER_DENIED`. */
        PENDING_ACTIVATION,
        /** Active session matches server (e.g. 20/50 daily limit or Q3): normal denial handling. */
        NOT_DISPLACED,
    }

    /** True only when the server's activeOwnerAuthTime is strictly newer than this token's auth_time. */
    internal fun isDisplacedByAuthTime(myAuthTimeSec: Long?, serverAuthTimeSec: Long?): Boolean {
        if (myAuthTimeSec == null || myAuthTimeSec <= 0L) return false
        if (serverAuthTimeSec == null || serverAuthTimeSec <= 0L) return false
        return myAuthTimeSec < serverAuthTimeSec
    }

    internal fun classifyAuthTimeVsServer(myAuthTimeSec: Long?, serverAuthTimeSec: Long?): DenialStatus {
        if (myAuthTimeSec == null || myAuthTimeSec <= 0L) return DenialStatus.NOT_DISPLACED
        if (serverAuthTimeSec == null || serverAuthTimeSec <= 0L) return DenialStatus.NOT_DISPLACED
        return when {
            myAuthTimeSec < serverAuthTimeSec -> DenialStatus.DISPLACED
            myAuthTimeSec > serverAuthTimeSec -> DenialStatus.PENDING_ACTIVATION
            else -> DenialStatus.NOT_DISPLACED
        }
    }

    internal fun formatDeviceLabel(manufacturerRaw: String?, modelRaw: String?): String {
        val manufacturer = cleanText(manufacturerRaw)
        val model = cleanText(modelRaw)
        val combined = when {
            manufacturer.isEmpty() && model.isEmpty() -> DEFAULT_ENGLISH_MODEL
            manufacturer.isEmpty() -> model
            model.isEmpty() -> manufacturer.replaceFirstChar { it.uppercaseChar() }
            model.startsWith(manufacturer, ignoreCase = true) ->
                model.replaceFirstChar { it.uppercaseChar() }
            else -> "${manufacturer.replaceFirstChar { it.uppercaseChar() }} $model"
        }
        return combined.take(MAX_LABEL_LEN).trim().ifEmpty { DEFAULT_ENGLISH_MODEL }
    }

    internal fun sanitizeDeviceLabel(raw: String?): String {
        val cleaned = cleanText(raw).take(MAX_LABEL_LEN).trim()
        return cleaned.ifEmpty { DEFAULT_AMHARIC_DEVICE }
    }

    private fun cleanText(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        return raw
            .replace(Regex("[\\p{Cntrl}]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
    }

    /**
     * Called when OfferPublisher receives PERMISSION_DENIED.
     * Distinguishes true takeover (`DISPLACED`), mid-login OTP refresh on the
     * same phone (`PENDING_ACTIVATION`), and ordinary rules refusals such as
     * the 20/50 daily limit (`NOT_DISPLACED`).
     */
    suspend fun classifyDenialAndHandleIfDisplaced(
        context: Context,
        firestore: FirebaseFirestore,
        authUid: String,
    ): DenialStatus {
        val app = context.applicationContext
        if (authUid.isBlank()) return DenialStatus.DISPLACED
        if (EncryptedPrefsManager.getValidScope(app, authUid) == null) return DenialStatus.DISPLACED

        val nowElapsed = SystemClock.elapsedRealtime()
        synchronized(cacheLock) {
            if (lastCheckedUid == authUid &&
                lastNotDisplacedAtElapsedMs > 0L &&
                nowElapsed - lastNotDisplacedAtElapsedMs < NOT_DISPLACED_CACHE_MS
            ) {
                return DenialStatus.NOT_DISPLACED
            }
        }

        return try {
            val user = FirebaseAuth.getInstance().currentUser
            if (user == null || user.uid != authUid) return DenialStatus.DISPLACED

            val tokenResult = withTimeout(CHECK_TIMEOUT_MS) {
                user.getIdToken(false).await()
            }
            val myAuthTimeSec = (tokenResult.claims["auth_time"] as? Number)?.toLong()
                ?: tokenResult.authTimestamp.takeIf { it > 0L }
            if (myAuthTimeSec == null || myAuthTimeSec <= 0L) return DenialStatus.NOT_DISPLACED

            val snap = withTimeout(CHECK_TIMEOUT_MS) {
                firestore.collection("_system")
                    .document("internal")
                    .collection("owners")
                    .document(authUid)
                    .get(Source.SERVER)
                    .await()
            }
            val serverAuthTimeSec = snap.getLong("activeOwnerAuthTime")
            when (classifyAuthTimeVsServer(myAuthTimeSec, serverAuthTimeSec)) {
                DenialStatus.DISPLACED -> {
                    // Re-verify the exact same OTP session is still current before
                    // tearing down scope or signing out Firebase (prevents a slow
                    // read from killing a fresh OTP login completed meanwhile).
                    val currentUserNow = FirebaseAuth.getInstance().currentUser
                    if (currentUserNow == null || currentUserNow.uid != authUid) {
                        return DenialStatus.DISPLACED
                    }
                    val latestToken = withTimeout(CHECK_TIMEOUT_MS) {
                        currentUserNow.getIdToken(false).await()
                    }
                    val latestAuthTimeSec = (latestToken.claims["auth_time"] as? Number)?.toLong()
                        ?: latestToken.authTimestamp.takeIf { it > 0L }
                    val recheck = classifyAuthTimeVsServer(latestAuthTimeSec, serverAuthTimeSec)
                    if (recheck != DenialStatus.DISPLACED) {
                        return recheck
                    }
                    val label = sanitizeDeviceLabel(snap.getString("activeOwnerDeviceLabel"))
                    Log.w(TAG, "OWNER_DISPLACED_CONFIRMED action=STOP_CAPTURE_AND_NOTIFY")
                    handleBackgroundDisplacement(app, authUid, label)
                    DenialStatus.DISPLACED
                }
                DenialStatus.PENDING_ACTIVATION -> {
                    Log.i(TAG, "OWNER_SESSION_AWAITING_CLAIM action=TRANSIENT_RETRY")
                    DenialStatus.PENDING_ACTIVATION
                }
                DenialStatus.NOT_DISPLACED -> {
                    synchronized(cacheLock) {
                        lastCheckedUid = authUid
                        lastNotDisplacedAtElapsedMs = SystemClock.elapsedRealtime()
                    }
                    DenialStatus.NOT_DISPLACED
                }
            }
        } catch (e: CancellationException) {
            if (e !is kotlinx.coroutines.TimeoutCancellationException) throw e
            Log.w(TAG, "DISPLACEMENT_CHECK_TIMEOUT action=KEEP_ACTIVE")
            DenialStatus.NOT_DISPLACED
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_CHECK_FAILED error=${e.javaClass.simpleName} action=KEEP_ACTIVE")
            DenialStatus.NOT_DISPLACED
        }
    }

    fun handleBackgroundDisplacement(context: Context, authUid: String, rawDeviceLabel: String) {
        val app = context.applicationContext
        val safeLabel = sanitizeDeviceLabel(rawDeviceLabel)
        synchronized(cacheLock) {
            lastCheckedUid = null
            lastNotDisplacedAtElapsedMs = 0L
        }
        // 1. Immediately close native capture gate (even if Keystore is unavailable).
        try {
            EncryptedPrefsManager.pauseCapture(app, authUid)
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_PAUSE_FAILED error=${e.javaClass.simpleName}")
        }
        // 2. Cancel queued background workers so Spark quota is never wasted.
        try {
            FirestoreSyncWorker.cancel(app)
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_WORK_CANCEL_FAILED error=${e.javaClass.simpleName}")
        }
        // 3. Clear persistent scope (SQLite rows remain untouched per G1).
        try {
            val cleared = EncryptedPrefsManager.clearBusinessScope(app)
            if (cleared) {
                EncryptedPrefsManager.clearCaptureControlsOnFullSignOut(app)
            }
            RemotePatternSync.resetAllowedBanksOnSignOut(app)
            DisabledBanksStore.reset(app)
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_SCOPE_CLEAR_FAILED error=${e.javaClass.simpleName}")
        }
        // 4. Stop in-process listeners / wait notice.
        try {
            MatchKick.stopAll(app)
            OfferStatusWatch.onPause()
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_WATCH_STOP_FAILED error=${e.javaClass.simpleName}")
        }
        // 5. Persist pending notice for Flutter LoginPage guidance & sign out Firebase.
        EncryptedPrefsManager.recordDisplacementNotice(app, safeLabel)
        try {
            FirebaseAuth.getInstance().signOut()
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_FIREBASE_SIGNOUT_FAILED error=${e.javaClass.simpleName}")
        }
        // 6. Post high-importance local notification with emergency guidance link.
        postTakeoverNotification(app, safeLabel)
    }

    fun dismissNotification(context: Context) {
        try {
            val nm = context.applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(DISPLACEMENT_NOTICE_ID)
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_NOTICE_CANCEL_FAILED error=${e.javaClass.simpleName}")
        }
    }

    private fun postTakeoverNotification(context: Context, safeLabel: String) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            if (!nm.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "PayBirr · የመለያ ደህንነት",
                    NotificationManager.IMPORTANCE_HIGH,
                )
                nm.createNotificationChannel(channel)
                val created = nm.getNotificationChannel(CHANNEL_ID)
                if (created != null && created.importance == NotificationManager.IMPORTANCE_NONE) return
            }
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = launch?.let {
                PendingIntent.getActivity(
                    context,
                    21,
                    it,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
            val title = "የPayBirr መለያ በሌላ ስልክ ተከፍቷል"
            val text = "መለያዎ በአዲስ ስልክ ($safeLabel) ላይ ተከፍቷል። እርስዎ ካልሆኑ ይህን ይንኩ"
            val builder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.mipmap.launcher_icon)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setAutoCancel(true)
            if (openPending != null) builder.setContentIntent(openPending)
            nm.notify(DISPLACEMENT_NOTICE_ID, builder.build())
        } catch (e: Exception) {
            Log.w(TAG, "DISPLACEMENT_NOTICE_POST_FAILED error=${e.javaClass.simpleName}")
        }
    }
}
