/// User preferences persisted locally and mirrored to the cloud.
class AppSettings {
  const AppSettings({
    this.languageCode = 'en',
    this.themeMode = 'dark',
    this.defaultFocusMinutes = 25,
    this.defaultBreakMinutes = 5,
    this.focusLockEnabled = true,
    this.minimizeToPill = false,
  });

  /// 'en' (LTR) or 'ar' (RTL).
  final String languageCode;

  /// 'dark', 'light', or 'system'.
  final String themeMode;

  final int defaultFocusMinutes;
  final int defaultBreakMinutes;
  final bool focusLockEnabled;

  /// When true, the timer shrinks into a floating pill after starting so the
  /// task list stays usable while focusing.
  final bool minimizeToPill;

  bool get isArabic => languageCode == 'ar';

  AppSettings copyWith({
    String? languageCode,
    String? themeMode,
    int? defaultFocusMinutes,
    int? defaultBreakMinutes,
    bool? focusLockEnabled,
    bool? minimizeToPill,
  }) {
    return AppSettings(
      languageCode: languageCode ?? this.languageCode,
      themeMode: themeMode ?? this.themeMode,
      defaultFocusMinutes: defaultFocusMinutes ?? this.defaultFocusMinutes,
      defaultBreakMinutes: defaultBreakMinutes ?? this.defaultBreakMinutes,
      focusLockEnabled: focusLockEnabled ?? this.focusLockEnabled,
      minimizeToPill: minimizeToPill ?? this.minimizeToPill,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'languageCode': languageCode,
      'themeMode': themeMode,
      'defaultFocusMinutes': defaultFocusMinutes,
      'defaultBreakMinutes': defaultBreakMinutes,
      'focusLockEnabled': focusLockEnabled,
      'minimizeToPill': minimizeToPill,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final lang = json['languageCode'] as String?;
    final theme = json['themeMode'] as String?;
    return AppSettings(
      languageCode: lang == 'ar' ? 'ar' : 'en',
      themeMode: (theme == 'light' || theme == 'system') ? theme! : 'dark',
      defaultFocusMinutes:
          ((json['defaultFocusMinutes'] as num?)?.toInt() ?? 25)
              .clamp(1, 43200),
      defaultBreakMinutes: ((json['defaultBreakMinutes'] as num?)?.toInt() ?? 5)
          .clamp(1, 120),
      focusLockEnabled: (json['focusLockEnabled'] as bool?) ?? true,
      minimizeToPill: (json['minimizeToPill'] as bool?) ?? false,
    );
  }
}
