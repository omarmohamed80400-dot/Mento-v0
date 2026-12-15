package com.omar.mento.detox

import android.app.AppOpsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.text.TextUtils
import android.util.Base64
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import java.io.ByteArrayOutputStream

/**
 * Android-side helpers used by [com.omar.mento.MainActivity].
 * Kept separate so the activity only handles channel plumbing.
 */
internal object DetoxChannel {
    private const val TAG = "MentoDetoxChannel"

    fun hasUsageAccess(context: Context): Boolean {
        return try {
            val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= 29) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    context.packageName
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    context.packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (t: Throwable) {
            Log.w(TAG, "Usage access check failed", t)
            false
        }
    }

    fun hasOverlayAccess(context: Context): Boolean {
        return try {
            Settings.canDrawOverlays(context)
        } catch (_: Throwable) {
            false
        }
    }

    fun areNotificationsEnabled(context: Context): Boolean {
        return NotificationManagerCompat.from(context).areNotificationsEnabled()
    }

    fun isAccessibilityServiceEnabled(context: Context): Boolean {
        return try {
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            ) ?: return false
            val expected = ComponentName(context, MentoAccessibilityService::class.java)
            val splitter = TextUtils.SimpleStringSplitter(':')
            splitter.setString(enabled)
            while (splitter.hasNext()) {
                val component = ComponentName.unflattenFromString(splitter.next())
                if (component == expected) return true
            }
            false
        } catch (_: Throwable) {
            false
        }
    }

    fun permissionStatus(context: Context): Map<String, Any> = mapOf(
        "usageStats" to hasUsageAccess(context),
        "overlay" to hasOverlayAccess(context),
        "notifications" to areNotificationsEnabled(context),
        "accessibility" to isAccessibilityServiceEnabled(context),
        "isAndroid" to true
    )

    fun openPermissionSettings(context: Context, type: String): Boolean {
        val packageUri = Uri.parse("package:${context.packageName}")
        val candidates: List<Intent> = when (type) {
            "usage" -> listOf(
                Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS),
                Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, packageUri),
                Intent(Settings.ACTION_SETTINGS)
            )
            "overlay" -> listOf(
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, packageUri),
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
                Intent(Settings.ACTION_SETTINGS)
            )
            "notifications" -> listOf(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri),
                Intent(Settings.ACTION_SETTINGS)
            )
            "accessibility" -> listOf(
                Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS),
                Intent(Settings.ACTION_SETTINGS)
            )
            else -> emptyList()
        }
        for (intent in candidates) {
            try {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Throwable) {
                // Try the next, more generic settings screen.
            }
        }
        return false
    }

    fun drawableToPngBase64(drawable: Drawable, sizePx: Int = 96): String? {
        return try {
            val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, sizePx, sizePx)
            drawable.draw(canvas)
            val output = ByteArrayOutputStream()
            if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) return null
            val encoded = Base64.encodeToString(output.toByteArray(), Base64.NO_WRAP)
            bitmap.recycle()
            encoded
        } catch (t: Throwable) {
            Log.w(TAG, "Could not encode app icon", t)
            null
        }
    }
}
