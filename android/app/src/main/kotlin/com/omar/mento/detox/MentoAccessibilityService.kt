package com.omar.mento.detox

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

/**
 * Optional low-latency supplement to UsageStats polling.
 *
 * It deliberately does not request window-content access: only the package
 * name of a TYPE_WINDOW_STATE_CHANGED event is forwarded to the foreground
 * service. Without this service enabled, the 350 ms poller still enforces.
 */
class MentoAccessibilityService : AccessibilityService() {

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val packageName = event.packageName?.toString()?.takeIf { it.isNotBlank() } ?: return
        DetoxBlockerService.onForegroundPackageFromAccessibility(packageName)
    }

    override fun onInterrupt() = Unit
}
