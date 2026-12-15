package com.omar.mento.detox

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray

/**
 * Single source of truth for the native detox keys.
 *
 * The file name and the `flutter.` prefixes are intentional: Flutter's legacy
 * SharedPreferences plugin reads the same file, so both layers observe the same
 * whitelist and session window without a second database.
 */
object DetoxPrefs {
    const val FLUTTER_PREFS = "FlutterSharedPreferences"

    private const val FLUTTER_PREFIX = "flutter."
    const val KEY_END_MS = "${FLUTTER_PREFIX}detox_end_ms"
    const val KEY_BREAK_MS = "${FLUTTER_PREFIX}break_end_ms"
    const val KEY_BLOCKED_COUNT = "${FLUTTER_PREFIX}detox_blocked_count"
    const val KEY_ALLOWED_FLUTTER = "${FLUTTER_PREFIX}allowed_packages"
    const val KEY_ALLOWED_NATIVE = "detox_allowed_packages"

    /**
     * How the `shared_preferences` plugin stores a Dart `List<String>` in
     * SharedPreferences: a sentinel prefix followed by the JSON array. Writing
     * the same shape keeps Dart's `getStringList` and the native engine in sync.
     */
    private const val JSON_LIST_PREFIX = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!"

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)

    private fun readLong(prefs: SharedPreferences, key: String): Long {
        return try {
            prefs.getLong(key, 0L)
        } catch (_: ClassCastException) {
            (prefs.all[key] as? Number)?.toLong() ?: 0L
        }
    }

    fun getEndAtMs(context: Context): Long = readLong(prefs(context), KEY_END_MS)

    fun getBreakUntilMs(context: Context): Long = readLong(prefs(context), KEY_BREAK_MS)

    fun getBlockedCount(context: Context): Long = readLong(prefs(context), KEY_BLOCKED_COUNT)

    /**
     * Reads the Flutter-written list first. The native string-set key is a
     * fallback for processes restored before Dart has written anything.
     */
    fun readAllowedPackages(context: Context): List<String> {
        val prefs = prefs(context)
        val raw = prefs.all[KEY_ALLOWED_FLUTTER]
        val packages: List<String> = when (raw) {
            is Collection<*> -> raw.mapNotNull { it as? String }
            is String -> decodeStringList(raw)
                ?: prefs.getStringSet(KEY_ALLOWED_NATIVE, emptySet())?.toList().orEmpty()
            else -> prefs.getStringSet(KEY_ALLOWED_NATIVE, emptySet())?.toList().orEmpty()
        }
        return cleanPackages(context, packages)
    }

    /** Uses commit(), not apply(), so a process death cannot lose a whitelist edit. */
    fun writeAllowedPackages(context: Context, packages: List<String>): Boolean {
        val clean = cleanPackages(context, packages)
        return prefs(context).edit()
            .putString(KEY_ALLOWED_FLUTTER, encodeStringList(clean))
            .putStringSet(KEY_ALLOWED_NATIVE, HashSet(clean))
            .commit()
    }

    private fun cleanPackages(context: Context, packages: List<String>): List<String> {
        return packages
            .asSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() && it != context.packageName }
            .distinct()
            .sorted()
            .toList()
    }

    /** Mirrors `shared_preferences_android`'s JSON list encoding. */
    internal fun encodeStringList(packages: List<String>): String {
        return JSON_LIST_PREFIX + JSONArray(packages).toString()
    }

    /** Reads the JSON list encoding; returns null for unknown/corrupt payloads. */
    internal fun decodeStringList(raw: String): List<String>? {
        if (!raw.startsWith(JSON_LIST_PREFIX)) return null
        return try {
            val array = JSONArray(raw.substring(JSON_LIST_PREFIX.length))
            val out = ArrayList<String>(array.length())
            for (i in 0 until array.length()) {
                val item = array.opt(i)
                if (item is String) out.add(item)
            }
            out
        } catch (_: Throwable) {
            null
        }
    }

    fun startSession(context: Context, endAtMs: Long): Boolean {
        return prefs(context).edit()
            .putLong(KEY_END_MS, endAtMs)
            .putLong(KEY_BREAK_MS, 0L)
            .putLong(KEY_BLOCKED_COUNT, 0L)
            .commit()
    }

    fun stopSession(context: Context) {
        prefs(context).edit()
            .putLong(KEY_END_MS, 0L)
            .putLong(KEY_BREAK_MS, 0L)
            .commit()
    }

    /** Natural expiry: keeps the blocked count so Flutter can show the session summary. */
    fun expireSession(context: Context) {
        prefs(context).edit()
            .putLong(KEY_END_MS, 0L)
            .putLong(KEY_BREAK_MS, 0L)
            .commit()
    }

    /** Moves the end of the running session (e.g. a break pause extends it). */
    fun rescheduleSession(context: Context, endAtMs: Long): Boolean {
        return prefs(context).edit()
            .putLong(KEY_END_MS, endAtMs)
            .commit()
    }

    fun setBreakUntil(context: Context, untilMs: Long) {
        prefs(context).edit().putLong(KEY_BREAK_MS, untilMs.coerceAtLeast(0L)).commit()
    }

    fun incrementBlockedCount(context: Context): Long {
        val prefs = prefs(context)
        val next = readLong(prefs, KEY_BLOCKED_COUNT) + 1L
        prefs.edit().putLong(KEY_BLOCKED_COUNT, next).commit()
        return next
    }
}
