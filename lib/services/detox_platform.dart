import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/installed_app.dart';

/// Snapshot of the native Detox engine, read from SharedPreferences through
/// the MethodChannel. `supported` is false on web/desktop and in tests without
/// a native handler.
class DetoxState {
  const DetoxState({
    required this.supported,
    required this.active,
    this.endAt,
    this.breakUntil,
    this.blockedCount = 0,
    this.allowedPackages = const <String>[],
  });

  final bool supported;
  final bool active;
  final DateTime? endAt;
  final DateTime? breakUntil;
  final int blockedCount;
  final List<String> allowedPackages;

  bool isOnBreakAt(DateTime now) {
    final until = breakUntil;
    return until != null && until.isAfter(now);
  }

  static const DetoxState unsupported = DetoxState(
    supported: false,
    active: false,
  );

  factory DetoxState.fromMap(Map<dynamic, dynamic> map) {
    DateTime? date(dynamic value) {
      final ms = (value as num?)?.toInt() ?? 0;
      if (ms <= 0) return null;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }

    return DetoxState(
      supported: (map['supported'] as bool?) ?? false,
      active: (map['active'] as bool?) ?? false,
      endAt: date(map['endAtMs']),
      breakUntil: date(map['breakUntilMs']),
      blockedCount: (map['blockedCount'] as num?)?.toInt() ?? 0,
      allowedPackages: ((map['allowedPackages'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

/// Android permission state relevant to the Detox Shield.
class PermissionStatus {
  const PermissionStatus({
    this.isAndroid = false,
    this.usageStats = false,
    this.overlay = false,
    this.notifications = false,
    this.accessibility = false,
  });

  final bool isAndroid;
  final bool usageStats;
  final bool overlay;
  final bool notifications;
  final bool accessibility;

  bool get coreGranted => isAndroid && usageStats && overlay && notifications;

  factory PermissionStatus.fromMap(Map<dynamic, dynamic> map) {
    return PermissionStatus(
      isAndroid: (map['isAndroid'] as bool?) ?? false,
      usageStats: (map['usageStats'] as bool?) ?? false,
      overlay: (map['overlay'] as bool?) ?? false,
      notifications: (map['notifications'] as bool?) ?? false,
      accessibility: (map['accessibility'] as bool?) ?? false,
    );
  }

  static const PermissionStatus unsupported = PermissionStatus();
}

/// Exception raised when a native detox call fails and the UI should show a
/// translated, user-facing message.
class DetoxPlatformException implements Exception {
  const DetoxPlatformException(this.code, [this.message]);

  final String code;
  final String? message;

  @override
  String toString() => 'DetoxPlatformException($code${message == null ? '' : ': $message'})';
}

/// Contract between Flutter and the native enforcement engine.
abstract class DetoxPlatform {
  Future<List<InstalledApp>> getInstalledApps();
  Future<List<String>> setAllowedApps(List<String> packages);
  Future<List<String>> getAllowedPackages();
  Future<bool> launchApp(String packageName);
  Future<PermissionStatus> getPermissionStatus();
  Future<bool> openPermissionSettings(String type);
  Future<bool> requestNotificationPermission();
  Future<bool> startDetox(DateTime endAt);
  Future<bool> stopDetox();

  /// Moves the end of an already-running native session (used when a break
  /// pauses focus and extends the session end).
  Future<bool> rescheduleDetox(DateTime endAt);
  Future<bool> setBreak({required bool enabled, DateTime? until});
  Future<DetoxState> getDetoxState();

  /// Native pushes `onFocusLock` when a distracting app is intercepted.
  set onBlockedCallback(void Function(String packageName)? callback);
}

/// MethodChannel implementation talking to `com.omar.mento/detox`.
class MethodChannelDetoxPlatform implements DetoxPlatform {
  MethodChannelDetoxPlatform({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const String channelName = 'com.omar.mento/detox';

  final MethodChannel _channel;
  void Function(String packageName)? _onBlocked;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _invoke<T>(String method, [dynamic arguments]) async {
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw DetoxPlatformException(e.code, e.message);
    } on MissingPluginException {
      return null;
    }
  }

  String? _pendingBlockedPackage;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onFocusLock') {
      final args = call.arguments;
      final packageName =
          args is Map ? (args['packageName'] as String? ?? '') : '';
      final callback = _onBlocked;
      if (callback == null) {
        // The native side can deliver the lock intent before the Dart
        // controllers finish booting; replay it as soon as a listener arrives.
        _pendingBlockedPackage = packageName;
      } else {
        callback(packageName);
      }
    }
    return null;
  }

  @override
  set onBlockedCallback(void Function(String packageName)? callback) {
    _onBlocked = callback;
    final pending = _pendingBlockedPackage;
    if (callback != null && pending != null) {
      _pendingBlockedPackage = null;
      scheduleMicrotask(() => callback(pending));
    }
  }

  @override
  Future<List<InstalledApp>> getInstalledApps() async {
    final raw = await _invoke<List<dynamic>>('getInstalledApps');
    if (raw == null) return const <InstalledApp>[];
    final apps = <InstalledApp>[];
    for (final entry in raw) {
      if (entry is Map) {
        final app = InstalledApp.fromMap(entry);
        if (app.packageName.isNotEmpty) apps.add(app);
      }
    }
    return apps;
  }

  @override
  Future<List<String>> setAllowedApps(List<String> packages) async {
    final raw = await _invoke<List<dynamic>>(
      'setAllowedApps',
      <String, dynamic>{'packages': packages},
    );
    if (raw == null) return List<String>.unmodifiable(packages);
    return raw.whereType<String>().toList(growable: false);
  }

  @override
  Future<List<String>> getAllowedPackages() async {
    final raw = await _invoke<List<dynamic>>('getAllowedPackages');
    if (raw == null) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }

  @override
  Future<bool> launchApp(String packageName) async {
    final ok = await _invoke<bool>(
      'launchApp',
      <String, dynamic>{'packageName': packageName},
    );
    return ok ?? false;
  }

  @override
  Future<PermissionStatus> getPermissionStatus() async {
    try {
      final raw = await _invoke<Map<dynamic, dynamic>>('getPermissionStatus');
      if (raw == null) return PermissionStatus.unsupported;
      return PermissionStatus.fromMap(raw);
    } on DetoxPlatformException {
      return PermissionStatus.unsupported;
    }
  }

  @override
  Future<bool> openPermissionSettings(String type) async {
    try {
      final ok = await _invoke<bool>(
        'openPermissionSettings',
        <String, dynamic>{'type': type},
      );
      return ok ?? false;
    } on DetoxPlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    try {
      return await _invoke<bool>('requestNotificationPermission') ?? false;
    } on DetoxPlatformException {
      return false;
    }
  }

  @override
  Future<bool> startDetox(DateTime endAt) async {
    final ok = await _invoke<bool>(
      'startDetox',
      <String, dynamic>{'endAtMs': endAt.millisecondsSinceEpoch},
    );
    return ok ?? false;
  }

  @override
  Future<bool> stopDetox() async {
    final ok = await _invoke<bool>('stopDetox');
    return ok ?? false;
  }

  @override
  Future<bool> rescheduleDetox(DateTime endAt) async {
    final ok = await _invoke<bool>(
      'rescheduleDetox',
      <String, dynamic>{'endAtMs': endAt.millisecondsSinceEpoch},
    );
    return ok ?? false;
  }

  @override
  Future<bool> setBreak({required bool enabled, DateTime? until}) async {
    final ok = await _invoke<bool>(
      'setBreak',
      <String, dynamic>{
        'enabled': enabled,
        'untilMs': enabled
            ? (until ?? DateTime.now().add(const Duration(minutes: 5)))
                .millisecondsSinceEpoch
            : 0,
      },
    );
    return ok ?? false;
  }

  @override
  Future<DetoxState> getDetoxState() async {
    final raw = await _invoke<Map<dynamic, dynamic>>('getDetoxState');
    if (raw == null) return DetoxState.unsupported;
    return DetoxState.fromMap(raw);
  }
}
