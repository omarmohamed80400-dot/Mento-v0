package com.omar.mento

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.omar.mento.detox.DetoxBlockerService
import com.omar.mento.detox.DetoxChannel
import com.omar.mento.detox.DetoxPrefs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null
    private var pendingBlockedPackage: String? = null
    private val ioExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        consumeLockIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApps" -> getInstalledApps(result)
                "setAllowedApps" -> setAllowedApps(call.arguments, result)
                "getAllowedPackages" -> result.success(DetoxPrefs.readAllowedPackages(this))
                "launchApp" -> launchApp(call.arguments, result)
                "getPermissionStatus" -> result.success(DetoxChannel.permissionStatus(this))
                "openPermissionSettings" -> {
                    val type = argumentString(call.arguments, "type") ?: call.arguments as? String
                    if (type.isNullOrBlank()) {
                        result.error("BAD_ARGS", "Missing permission type", null)
                    } else {
                        result.success(DetoxChannel.openPermissionSettings(this, type))
                    }
                }
                "requestNotificationPermission" -> requestNotificationPermission(result)
                "startDetox" -> startDetox(call.arguments, result)
                "stopDetox" -> stopDetox(result)
                "rescheduleDetox" -> rescheduleDetox(call.arguments, result)
                "setBreak" -> setBreak(call.arguments, result)
                "getDetoxState" -> result.success(detoxState())
                else -> result.notImplemented()
            }
        }
        deliverPendingLock()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeLockIntent(intent)
        deliverPendingLock()
    }

    private fun consumeLockIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_FOCUS_LOCK, false) != true) return
        pendingBlockedPackage = intent.getStringExtra(EXTRA_BLOCKED_PACKAGE).orEmpty()
        // Do not replay a stale block event if the Activity is recreated.
        intent.removeExtra(EXTRA_FOCUS_LOCK)
        intent.removeExtra(EXTRA_BLOCKED_PACKAGE)
    }

    private fun deliverPendingLock() {
        val blockedPackage = pendingBlockedPackage ?: return
        val activeChannel = channel ?: return
        pendingBlockedPackage = null
        activeChannel.invokeMethod(
            "onFocusLock",
            mapOf("packageName" to blockedPackage)
        )
    }

    // ---------------------------------------------------------------------
    // Installed apps
    // ---------------------------------------------------------------------

    @Suppress("DEPRECATION")
    private fun queryLauncherActivities(): List<ResolveInfo> {
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return if (Build.VERSION.SDK_INT >= 33) {
            packageManager.queryIntentActivities(
                launcherIntent,
                PackageManager.ResolveInfoFlags.of(0L)
            )
        } else {
            packageManager.queryIntentActivities(launcherIntent, 0)
        }
    }

    private fun getInstalledApps(result: MethodChannel.Result) {
        ioExecutor.execute {
            val apps = ArrayList<Map<String, String>>()
            try {
                val seen = HashSet<String>()
                val ownPackage = packageName
                for (resolveInfo in queryLauncherActivities()) {
                    val activityInfo = resolveInfo.activityInfo ?: continue
                    val packageName = activityInfo.packageName
                    if (packageName == ownPackage || !seen.add(packageName)) continue

                    val label = runCatching {
                        resolveInfo.loadLabel(packageManager)?.toString()?.trim()
                    }.getOrNull().orEmpty().ifEmpty { packageName }
                    val iconDrawable = runCatching {
                        resolveInfo.loadIcon(packageManager)
                    }.getOrNull()
                    val iconBase64 = iconDrawable?.let {
                        DetoxChannel.drawableToPngBase64(it)
                    }
                    val app = HashMap<String, String>()
                    app["name"] = label
                    app["packageName"] = packageName
                    if (iconBase64 != null) app["icon"] = iconBase64
                    apps.add(app)
                }
                apps.sortWith(
                    compareBy(String.CASE_INSENSITIVE_ORDER) { it["name"].orEmpty() }
                )
            } catch (t: Throwable) {
                runOnUiThread {
                    if (!isFinishing && !isDestroyed) {
                        result.error("QUERY_FAILED", t.message ?: "Could not list apps", null)
                    }
                }
                return@execute
            }
            runOnUiThread {
                if (!isFinishing && !isDestroyed) {
                    result.success(apps)
                }
            }
        }
    }

    // ---------------------------------------------------------------------
    // Whitelist + launching
    // ---------------------------------------------------------------------

    private fun setAllowedApps(arguments: Any?, result: MethodChannel.Result) {
        // The whitelist is frozen for the duration of a focus session: it can
        // only be chosen before locking, never while the shield is up.
        if (DetoxPrefs.getEndAtMs(this) > System.currentTimeMillis()) {
            result.error(
                "SESSION_ACTIVE",
                "Allowed apps cannot be changed during a focus session",
                null
            )
            return
        }
        val packages = mutableListOf<String>()
        when (arguments) {
            is List<*> -> packages.addAll(arguments.mapNotNull { it as? String })
            is Map<*, *> -> {
                val raw = arguments["packages"]
                if (raw is List<*>) packages.addAll(raw.mapNotNull { it as? String })
            }
        }
        val clean = packages
            .map { it.trim() }
            .filter { it.isNotEmpty() && it != packageName }
            .distinct()

        // Persist first, then hot-swap the volatile set. The next 350 ms poll
        // sees the new whitelist without waiting for a service restart.
        val persisted = DetoxPrefs.writeAllowedPackages(this, clean)
        DetoxBlockerService.updateAllowedPackages(clean)
        if (!persisted) {
            result.error("PERSIST_FAILED", "Could not persist allowed packages", null)
            return
        }
        result.success(clean.sorted())
    }

    private fun launchApp(arguments: Any?, result: MethodChannel.Result) {
        val targetPackage = argumentString(arguments, "packageName") ?: (arguments as? String)
        if (targetPackage.isNullOrBlank()) {
            result.error("BAD_ARGS", "Missing packageName", null)
            return
        }
        val allowed = DetoxPrefs.readAllowedPackages(this).contains(targetPackage)
        val onBreak = DetoxBlockerService.isOnBreakNow(this)
        if (!allowed && !onBreak) {
            result.error("APP_NOT_ALLOWED", "Package is not on the Detox whitelist", targetPackage)
            return
        }
        val launchIntent = packageManager.getLaunchIntentForPackage(targetPackage)
        if (launchIntent == null) {
            result.error("NO_LAUNCH_INTENT", "App cannot be launched", targetPackage)
            return
        }
        // Record BEFORE starting the activity so the blocker's transition
        // grace window is already active when the target comes to foreground.
        DetoxBlockerService.recordAllowedLaunch()
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        try {
            startActivity(launchIntent)
            result.success(true)
        } catch (t: Throwable) {
            result.error("LAUNCH_FAILED", t.message ?: "Could not launch app", targetPackage)
        }
    }

    // ---------------------------------------------------------------------
    // Permissions + session controls
    // ---------------------------------------------------------------------

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_NOTIFICATIONS
            )
            result.success(true)
        } else {
            result.success(false)
        }
    }

    private fun startDetox(arguments: Any?, result: MethodChannel.Result) {
        val endAtMs = argumentLong(arguments, "endAtMs")
        if (endAtMs == null || endAtMs <= System.currentTimeMillis()) {
            result.error("BAD_ARGS", "endAtMs must be in the future", null)
            return
        }
        if (!DetoxPrefs.startSession(this, endAtMs)) {
            result.error("PERSIST_FAILED", "Could not persist the focus session", null)
            return
        }
        DetoxBlockerService.updateAllowedPackages(DetoxPrefs.readAllowedPackages(this))
        val serviceIntent = Intent(this, DetoxBlockerService::class.java).apply {
            action = DetoxBlockerService.ACTION_START
            putExtra("endAtMs", endAtMs)
        }
        try {
            ContextCompat.startForegroundService(this, serviceIntent)
            result.success(true)
        } catch (t: Throwable) {
            DetoxPrefs.stopSession(this)
            result.error("SERVICE_START_FAILED", t.message ?: "Could not start Detox", null)
        }
    }

    private fun stopDetox(result: MethodChannel.Result) {
        DetoxPrefs.stopSession(this)
        try {
            stopService(Intent(this, DetoxBlockerService::class.java))
        } catch (_: Throwable) {
            // Service was not running.
        }
        result.success(true)
    }

    private fun rescheduleDetox(arguments: Any?, result: MethodChannel.Result) {
        val endAtMs = argumentLong(arguments, "endAtMs")
        val now = System.currentTimeMillis()
        if (endAtMs == null || endAtMs <= now) {
            result.error("BAD_ARGS", "endAtMs must be in the future", null)
            return
        }
        val currentEnd = DetoxPrefs.getEndAtMs(this)
        if (currentEnd <= now) {
            result.error("NO_ACTIVE_SESSION", "No focus session is running", null)
            return
        }
        if (!DetoxPrefs.rescheduleSession(this, endAtMs)) {
            result.error("PERSIST_FAILED", "Could not update the focus session", null)
            return
        }
        // The poller re-reads the end time from prefs on every tick; nudging the
        // service refreshes the foreground notification right away.
        try {
            val serviceIntent = Intent(this, DetoxBlockerService::class.java).apply {
                action = DetoxBlockerService.ACTION_START
            }
            ContextCompat.startForegroundService(this, serviceIntent)
        } catch (_: Throwable) {
            // The stored end time is authoritative even if the nudge is ignored.
        }
        result.success(true)
    }

    private fun setBreak(arguments: Any?, result: MethodChannel.Result) {
        val enabled: Boolean
        val untilMs: Long
        when (arguments) {
            is Boolean -> {
                enabled = arguments
                untilMs = if (enabled) System.currentTimeMillis() + DEFAULT_BREAK_MS else 0L
            }
            is Map<*, *> -> {
                val flag = arguments["enabled"] as? Boolean ?: false
                enabled = flag
                untilMs = if (enabled) {
                    (arguments["untilMs"] as? Number)?.toLong()
                        ?: (System.currentTimeMillis() + DEFAULT_BREAK_MS)
                } else {
                    0L
                }
            }
            else -> {
                enabled = false
                untilMs = 0L
            }
        }
        DetoxPrefs.setBreakUntil(this, if (enabled) untilMs else 0L)
        result.success(enabled)
    }

    private fun detoxState(): Map<String, Any> {
        val now = System.currentTimeMillis()
        val endAt = DetoxPrefs.getEndAtMs(this)
        val breakUntil = DetoxPrefs.getBreakUntilMs(this)
        return mapOf(
            "supported" to true,
            "active" to (endAt > now),
            "endAtMs" to endAt,
            "breakUntilMs" to breakUntil,
            "onBreak" to (breakUntil > now),
            "blockedCount" to DetoxPrefs.getBlockedCount(this),
            "allowedPackages" to DetoxPrefs.readAllowedPackages(this)
        )
    }

    // ---------------------------------------------------------------------
    // Argument helpers
    // ---------------------------------------------------------------------

    private fun argumentString(arguments: Any?, key: String): String? {
        return (arguments as? Map<*, *>)?.get(key) as? String
    }

    private fun argumentLong(arguments: Any?, key: String): Long? {
        return (arguments as? Map<*, *>)?.get(key)?.let { (it as? Number)?.toLong() }
    }

    override fun onDestroy() {
        channel = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        const val CHANNEL = "com.omar.mento/detox"
        const val EXTRA_FOCUS_LOCK = "com.omar.mento.extra.FOCUS_LOCK"
        const val EXTRA_BLOCKED_PACKAGE = "com.omar.mento.extra.BLOCKED_PACKAGE"
        private const val REQUEST_NOTIFICATIONS = 4101
        private const val DEFAULT_BREAK_MS = 5 * 60 * 1000L
    }
}
