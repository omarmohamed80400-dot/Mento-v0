package com.omar.mento.detox

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.SystemClock
import android.provider.Settings
import android.telecom.TelecomManager
import android.util.Log
import android.view.inputmethod.InputMethodManager
import androidx.core.app.NotificationCompat
import com.omar.mento.MainActivity
import com.omar.mento.R
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * Foreground enforcement engine for Mento's timed Detox sessions.
 *
 * Polling UsageStats is the primary signal; [MentoAccessibilityService] can
 * additionally push instant window changes, but is optional. Every decision is
 * made from the persisted session window, so the lock survives process death
 * and device reboot.
 */
class DetoxBlockerService : Service() {

    private lateinit var usageStatsManager: UsageStatsManager
    private lateinit var notificationManager: NotificationManager

    private var pollerThread: HandlerThread? = null
    private var pollerHandler: Handler? = null
    private var polling = false
    private var lastNotificationUpdateElapsed = 0L
    private var lastBlockedPackage: String? = null
    private var lastBlockElapsed = 0L

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!polling) return
            try {
                val now = System.currentTimeMillis()
                if (!handleSessionExpiryIfNeeded(now)) {
                    val foreground = queryForegroundPackage(now)
                    if (foreground != null) {
                        handleForeground(foreground, now)
                    }
                    maybeRefreshNotification(now)
                }
            } catch (t: Throwable) {
                Log.w(TAG, "Detox poll failed safely", t)
            } finally {
                if (polling) {
                    pollerHandler?.postDelayed(this, POLL_INTERVAL_MS)
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        allowedPackages = DetoxPrefs.readAllowedPackages(this).toSet()
        activeInstance = this
        pollerThread = HandlerThread("mento-detox-poller").also { it.start() }
        pollerHandler = Handler(pollerThread!!.looper)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            polling = false
            pollerHandler?.removeCallbacks(pollRunnable)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        // A service launched with startForegroundService() must enter the
        // foreground before it does anything else, even if it then stops.
        allowedPackages = DetoxPrefs.readAllowedPackages(this).toSet()
        startForegroundCompat(buildNotification())

        val endAt = DetoxPrefs.getEndAtMs(this)
        if (endAt <= System.currentTimeMillis()) {
            if (endAt > 0L) {
                DetoxPrefs.expireSession(this)
                postCompletionNotification()
            }
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        if (!polling) {
            polling = true
            pollerHandler?.removeCallbacks(pollRunnable)
            pollerHandler?.post(pollRunnable)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        polling = false
        pollerHandler?.removeCallbacksAndMessages(null)
        pollerThread?.quitSafely()
        pollerThread = null
        pollerHandler = null
        if (activeInstance === this) activeInstance = null
        super.onDestroy()
    }

    /**
     * Called when [MentoAccessibilityService] sees TYPE_WINDOW_STATE_CHANGED.
     * Hops onto the poller thread so polling and event-driven checks never race.
     */
    private fun onAccessibilityForeground(packageName: String) {
        if (!polling) return
        pollerHandler?.post {
            if (!polling) return@post
            try {
                val now = System.currentTimeMillis()
                if (!handleSessionExpiryIfNeeded(now)) {
                    handleForeground(packageName, now)
                }
            } catch (t: Throwable) {
                Log.w(TAG, "Accessibility enforcement failed safely", t)
            }
        }
    }

    /** @return true when the session expired and the service stopped itself. */
    private fun handleSessionExpiryIfNeeded(nowMs: Long): Boolean {
        val endAt = DetoxPrefs.getEndAtMs(this)
        if (endAt <= 0L) {
            // Session was stopped from Dart or another component.
            polling = false
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return true
        }
        if (nowMs >= endAt) {
            DetoxPrefs.expireSession(this)
            postCompletionNotification()
            polling = false
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return true
        }
        return false
    }

    /**
     * Applies the whitelist exception rules, in order:
     * a) active session + not on break (already established by caller)
     * b) Mento's own package
     * c) package is in the live [allowedPackages] set
     * d) IME, System UI, or an active call UI
     * e) 2500 ms grace window after an allowed launch from the Flutter launcher grid
     */
    private fun handleForeground(packageName: String, nowMs: Long) {
        if (packageName.isBlank()) return
        if (DetoxPrefs.getBreakUntilMs(this) > nowMs) return
        if (packageName == this.packageName) return
        val currentAllowed = allowedPackages
        if (currentAllowed.contains(packageName)) return
        if (isProtectedSystemUi(packageName)) return
        if (SystemClock.elapsedRealtime() - lastAllowedLaunchTimestamp < TRANSITION_GRACE_MS) return

        val elapsed = SystemClock.elapsedRealtime()
        if (packageName == lastBlockedPackage && elapsed - lastBlockElapsed < BLOCK_COOLDOWN_MS) {
            return
        }

        lastBlockedPackage = packageName
        lastBlockElapsed = elapsed
        val blockedTotal = DetoxPrefs.incrementBlockedCount(this)
        Log.i(TAG, "Blocked distracting app $packageName (total=$blockedTotal)")

        val lockIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra(MainActivity.EXTRA_FOCUS_LOCK, true)
            putExtra(MainActivity.EXTRA_BLOCKED_PACKAGE, packageName)
        }
        try {
            startActivity(lockIntent)
        } catch (t: Throwable) {
            // Background activity starts are gated on Android 10+. The overlay
            // permission (requested in Settings) and/or the accessibility
            // service make this launch reliable on strict OEM builds.
            Log.w(TAG, "Could not bring Focus Lock to front", t)
        }

        notificationManager.notify(NOTIFICATION_ID, buildNotification())
        lastNotificationUpdateElapsed = elapsed
    }

    private fun isProtectedSystemUi(packageName: String): Boolean {
        if (packageName == "com.android.systemui") return true
        if (packageName == "com.android.incallui") return true
        if (packageName.contains("telecom", ignoreCase = true)) return true
        if (packageName.contains("incallui", ignoreCase = true)) return true

        // Never block the keyboard that is typing into an allowed app.
        val defaultIme = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.DEFAULT_INPUT_METHOD
        )?.substringBefore('/')
        if (!defaultIme.isNullOrBlank() && packageName == defaultIme) return true
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        imm?.enabledInputMethodList?.any { it.packageName == packageName }?.let { if (it) return true }

        // While a call is connected, the default dialer is part of the call UI.
        if (isInCall()) {
            val telecom = getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
            if (telecom?.defaultDialerPackage == packageName) return true
        }
        return false
    }

    @Suppress("DEPRECATION")
    private fun isInCall(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= 31) {
                val telecom = getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
                telecom?.isInCall == true
            } else {
                val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                audio?.mode == AudioManager.MODE_IN_CALL || audio?.mode == AudioManager.MODE_IN_COMMUNICATION
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun queryForegroundPackage(nowMs: Long): String? {
        val events: UsageEvents = try {
            usageStatsManager.queryEvents(nowMs - LOOKBACK_MS, nowMs)
        } catch (_: Throwable) {
            return null
        }
        var latest: String? = null
        val event = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val resumed = event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                (Build.VERSION.SDK_INT < 29 && event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND)
            if (resumed && !event.packageName.isNullOrBlank()) {
                latest = event.packageName
            }
        }
        return latest
    }

    private fun maybeRefreshNotification(nowMs: Long) {
        val elapsed = SystemClock.elapsedRealtime()
        if (elapsed - lastNotificationUpdateElapsed >= NOTIFICATION_REFRESH_MS) {
            notificationManager.notify(NOTIFICATION_ID, buildNotification(nowMs))
            lastNotificationUpdateElapsed = elapsed
        }
    }

    private fun startForegroundCompat(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (t: Throwable) {
            // Android 12+ can reject a foreground start from a restricted
            // background state; stop cleanly instead of crashing the process.
            Log.e(TAG, "Unable to enter foreground", t)
            stopSelf()
        }
    }

    private fun ensureChannel(): NotificationChannel {
        val existing = notificationManager.getNotificationChannel(CHANNEL_ID)
        if (existing != null) return existing
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.detox_channel_name),
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = getString(R.string.detox_channel_description)
            setShowBadge(false)
            enableVibration(false)
            setSound(null, null)
        }
        notificationManager.createNotificationChannel(channel)
        return channel
    }

    private fun buildNotification(nowMs: Long = System.currentTimeMillis()): Notification {
        ensureChannel()
        val endAt = DetoxPrefs.getEndAtMs(this)
        val breakUntil = DetoxPrefs.getBreakUntilMs(this)
        val remaining = (endAt - nowMs).coerceAtLeast(0L)
        val contentText = when {
            breakUntil > nowMs -> {
                val breakRemaining = breakUntil - nowMs
                "Break mode · shield resumes in ${formatDuration(breakRemaining)}"
            }
            remaining > 0L -> "Focus Lock active · ${formatDuration(remaining)} remaining"
            else -> "Focus session ending"
        }
        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = PendingIntent.getActivity(
            this,
            NOTIFICATION_ID,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_shield)
            .setContentTitle("Mento Focus Shield")
            .setContentText(contentText)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun postCompletionNotification() {
        ensureChannel()
        val openIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentIntent = PendingIntent.getActivity(
            this,
            COMPLETION_NOTIFICATION_ID,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_shield)
            .setContentTitle("Focus session complete")
            .setContentText("Great work. Your Detox Shield has been lowered.")
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        try {
            notificationManager.notify(COMPLETION_NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted: the in-app completion still fires.
        }
    }

    private fun formatDuration(millis: Long): String {
        val totalSeconds = TimeUnit.MILLISECONDS.toSeconds(millis).coerceAtLeast(0L)
        val days = totalSeconds / 86_400L
        val hours = (totalSeconds % 86_400L) / 3_600L
        val minutes = (totalSeconds % 3_600L) / 60L
        val seconds = totalSeconds % 60L
        return when {
            days > 0L -> String.format(Locale.US, "%dd %02dh", days, hours)
            hours > 0L -> String.format(Locale.US, "%dh %02dm", hours, minutes)
            else -> String.format(Locale.US, "%02d:%02d", minutes, seconds)
        }
    }

    companion object {
        private const val TAG = "MentoDetox"
        private const val CHANNEL_ID = "mento_detox_shield"
        private const val NOTIFICATION_ID = 4101
        private const val COMPLETION_NOTIFICATION_ID = 4102

        const val ACTION_START = "com.omar.mento.detox.action.START"
        const val ACTION_STOP = "com.omar.mento.detox.action.STOP"
        const val POLL_INTERVAL_MS = 350L
        const val TRANSITION_GRACE_MS = 2500L

        private const val LOOKBACK_MS = 15_000L
        private const val NOTIFICATION_REFRESH_MS = 5_000L
        private const val BLOCK_COOLDOWN_MS = 1_200L

        /**
         * Live whitelist shared with MainActivity. Marked @Volatile so a
         * MethodChannel edit is observed by the very next poller tick.
         */
        @Volatile
        var allowedPackages: Set<String> = emptySet()
            private set

        /** Last elapsedRealtime() at which Flutter launched a whitelisted app. */
        @Volatile
        var lastAllowedLaunchTimestamp: Long = 0L
            private set

        @Volatile
        private var activeInstance: DetoxBlockerService? = null

        fun updateAllowedPackages(packages: List<String>) {
            allowedPackages = packages.toSet()
        }

        fun recordAllowedLaunch() {
            lastAllowedLaunchTimestamp = SystemClock.elapsedRealtime()
        }

        fun activeSessionEndMs(context: Context): Long = DetoxPrefs.getEndAtMs(context)

        fun isOnBreakNow(context: Context): Boolean {
            return DetoxPrefs.getBreakUntilMs(context) > System.currentTimeMillis()
        }

        fun isDetoxActive(context: Context): Boolean {
            return DetoxPrefs.getEndAtMs(context) > System.currentTimeMillis()
        }

        fun onForegroundPackageFromAccessibility(packageName: String) {
            activeInstance?.onAccessibilityForeground(packageName)
        }
    }
}
