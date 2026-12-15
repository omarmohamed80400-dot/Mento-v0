import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Thin typed wrapper around [SharedPreferences].
///
/// App-owned keys are prefixed with `mento_`. The allowed-apps key deliberately
/// stays `allowed_packages`: SharedPreferences maps that to
/// `flutter.allowed_packages`, the exact key read by the native Detox service.
class LocalStore {
  LocalStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<LocalStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    return LocalStore(prefs);
  }

  static const String tasksKey = 'mento_tasks_v1';
  static const String settingsKey = 'mento_settings_v1';
  static const String statsKey = 'mento_stats_v1';
  static const String allowedAppsFallbackKey = 'mento_allowed_fallback_v1';
  static const String emergencyWrongKey = 'mento_emergency_wrong_v1';
  static const String emergencyCooldownKey = 'mento_emergency_cooldown_v1';
  static const String sessionSummaryKey = 'mento_last_session_v1';

  /// Set to `'true'` while the user is in "Continue offline" (local-only) mode.
  static const String offlineModeKey = 'mento_offline_mode_v1';

  // ---- JSON helpers -------------------------------------------------------

  Map<String, dynamic>? readMap(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Corrupt payload: treat as absent; callers fall back to defaults.
    }
    return null;
  }

  List<Map<String, dynamic>> readMapList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return const <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {
      // Ignore corrupt payload.
    }
    return const <Map<String, dynamic>>[];
  }

  Future<void> writeJson(String key, Object? value) async {
    await _prefs.setString(key, jsonEncode(value));
  }

  // ---- Primitive helpers --------------------------------------------------

  int readInt(String key, {int fallback = 0}) => _prefs.getInt(key) ?? fallback;

  Future<void> writeInt(String key, int value) async {
    await _prefs.setInt(key, value);
  }

  String? readString(String key) => _prefs.getString(key);

  Future<void> writeString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  Future<void> writeDouble(String key, double value) async {
    await _prefs.setDouble(key, value);
  }

  double readDouble(String key, {double fallback = 0}) =>
      _prefs.getDouble(key) ?? fallback;

  // ---- Allowed apps fallback (non-Android platforms) ----------------------

  List<String> readFallbackAllowedApps() =>
      _prefs.getStringList(allowedAppsFallbackKey) ?? const <String>[];

  Future<void> writeFallbackAllowedApps(List<String> packages) async {
    await _prefs.setStringList(allowedAppsFallbackKey, packages);
  }
}
