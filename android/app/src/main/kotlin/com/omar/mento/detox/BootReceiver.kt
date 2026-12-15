package com.omar.mento.detox

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.content.ContextCompat

/**
 * Re-arms the Detox Shield after a reboot.
 *
 * The timed window is stored as an absolute epoch timestamp, so the session
 * resumes with exactly the time that was left before shutdown.
 */
class BootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        val endAt = DetoxPrefs.getEndAtMs(context)
        if (endAt <= System.currentTimeMillis()) return

        // Warm the in-memory whitelist before the service starts polling.
        DetoxBlockerService.updateAllowedPackages(DetoxPrefs.readAllowedPackages(context))
        val serviceIntent = Intent(context, DetoxBlockerService::class.java).apply {
            action = DetoxBlockerService.ACTION_START
        }
        try {
            ContextCompat.startForegroundService(context, serviceIntent)
            Log.i("MentoBoot", "Restored active Detox session after reboot")
        } catch (t: Throwable) {
            // Some OEMs restrict foreground-service starts from BOOT_COMPLETED.
            // The timestamp remains persisted and the lock re-arms when Mento opens.
            Log.w("MentoBoot", "Could not restore Detox service at boot", t)
        }
    }
}
