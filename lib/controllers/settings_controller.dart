import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../services/cloud_context.dart';
import '../services/local_store.dart';

/// Holds language, theme, and default focus/break preferences.
class SettingsController extends ChangeNotifier {
  SettingsController({required LocalStore store, required CloudContext cloud})
      : _store = store,
        _cloud = cloud;

  final LocalStore _store;
  final CloudContext _cloud;

  AppSettings _settings = const AppSettings();

  AppSettings get settings => _settings;
  String get languageCode => _settings.languageCode;
  bool get isArabic => _settings.isArabic;
  int get defaultFocusMinutes => _settings.defaultFocusMinutes;
  int get defaultBreakMinutes => _settings.defaultBreakMinutes;
  bool get focusLockEnabled => _settings.focusLockEnabled;
  bool get minimizeToPill => _settings.minimizeToPill;

  ThemeMode get themeMode {
    switch (_settings.themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  Locale get locale => Locale(_settings.languageCode);

  /// Reads local preferences. Never throws; corrupt JSON falls back to defaults.
  void load() {
    final raw = _store.readMap(LocalStore.settingsKey);
    _settings = raw == null ? const AppSettings() : AppSettings.fromJson(raw);
    notifyListeners();
  }

  /// Applies settings from a cloud snapshot, or marks them for upload when the
  /// cloud has none yet.
  void applyCloud(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) {
      _cloud.markSettingsDirty();
      return;
    }
    final next = AppSettings.fromJson(json);
    if (_same(next, _settings)) return;
    _settings = next;
    _persistLocal();
    notifyListeners();
  }

  bool _same(AppSettings a, AppSettings b) {
    return a.languageCode == b.languageCode &&
        a.themeMode == b.themeMode &&
        a.defaultFocusMinutes == b.defaultFocusMinutes &&
        a.defaultBreakMinutes == b.defaultBreakMinutes &&
        a.focusLockEnabled == b.focusLockEnabled &&
        a.minimizeToPill == b.minimizeToPill;
  }

  Future<void> _update(AppSettings next, {bool markCloud = true}) async {
    if (_same(next, _settings)) return;
    _settings = next;
    await _persistLocal();
    notifyListeners();
    if (markCloud) _cloud.markSettingsDirty();
  }

  Future<void> _persistLocal() {
    return _store.writeJson(LocalStore.settingsKey, _settings.toJson());
  }

  Future<void> setLanguage(String code) {
    final normalized = code == 'ar' ? 'ar' : 'en';
    return _update(_settings.copyWith(languageCode: normalized));
  }

  Future<void> setThemeMode(String mode) {
    final normalized =
        (mode == 'light' || mode == 'system') ? mode : 'dark';
    return _update(_settings.copyWith(themeMode: normalized));
  }

  Future<void> setDefaultFocusMinutes(int minutes) {
    final safe = minutes.clamp(1, 43200);
    return _update(_settings.copyWith(defaultFocusMinutes: safe));
  }

  Future<void> setDefaultBreakMinutes(int minutes) {
    final safe = minutes.clamp(1, 120);
    return _update(_settings.copyWith(defaultBreakMinutes: safe));
  }

  Future<void> setFocusLockEnabled(bool enabled) {
    return _update(_settings.copyWith(focusLockEnabled: enabled));
  }

  Future<void> setMinimizeToPill(bool enabled) {
    return _update(_settings.copyWith(minimizeToPill: enabled));
  }
}
