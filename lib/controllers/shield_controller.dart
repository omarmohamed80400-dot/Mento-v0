import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/installed_app.dart';
import '../services/cloud_context.dart';
import '../services/detox_platform.dart';
import '../services/local_store.dart';

enum LaunchOutcome { launched, failed, unsupported, notAllowed }

/// Thrown when something tries to change the allowed-apps whitelist while a
/// focus session is locked. The whitelist may only be chosen before locking.
class AllowedAppsLockedException implements Exception {
  const AllowedAppsLockedException();

  @override
  String toString() =>
      'AllowedAppsLockedException: allowed apps can only be changed before locking';
}

/// Owns Android permission state, the installed-app catalogue, and the
/// whitelist of apps allowed during Detox sessions.
class ShieldController extends ChangeNotifier {
  ShieldController({
    required DetoxPlatform platform,
    required LocalStore store,
    required CloudContext cloud,
  })  : _platform = platform,
        _store = store,
        _cloud = cloud;

  final DetoxPlatform _platform;
  final LocalStore _store;
  final CloudContext _cloud;

  PermissionStatus _permissions = PermissionStatus.unsupported;
  List<String> _allowedPackages = const <String>[];
  List<InstalledApp> _installedApps = const <InstalledApp>[];
  bool _appsLoading = false;
  bool _appsUnavailable = false;
  bool _sessionLocked = false;
  List<String>? _pendingCloudAllowed;

  /// True while a focus session is active. The whitelist is frozen for the
  /// whole session so it can only be edited before locking.
  bool get sessionLocked => _sessionLocked;

  PermissionStatus get permissions => _permissions;
  bool get isAndroid => _permissions.isAndroid;
  List<String> get allowedPackages => _allowedPackages;
  List<InstalledApp> get installedApps => _installedApps;
  bool get appsLoading => _appsLoading;
  bool get appsUnavailable => _appsUnavailable;
  bool get coreGranted => _permissions.coreGranted;

  /// Reads the persisted whitelist and permission snapshot.
  Future<void> load() async {
    _permissions = await _platform.getPermissionStatus();
    if (_permissions.isAndroid) {
      try {
        _allowedPackages = await _platform.getAllowedPackages();
      } on DetoxPlatformException {
        _allowedPackages = _store.readFallbackAllowedApps();
      }
    } else {
      _allowedPackages = _store.readFallbackAllowedApps();
    }
    notifyListeners();
  }

  Future<void> refreshPermissions() async {
    final next = await _platform.getPermissionStatus();
    if (next.isAndroid != _permissions.isAndroid ||
        next.usageStats != _permissions.usageStats ||
        next.overlay != _permissions.overlay ||
        next.notifications != _permissions.notifications ||
        next.accessibility != _permissions.accessibility) {
      _permissions = next;
    } else {
      _permissions = next;
    }
    notifyListeners();
  }

  Future<List<InstalledApp>> loadInstalledApps({bool force = false}) async {
    if (!_permissions.isAndroid) {
      _appsUnavailable = true;
      _installedApps = const <InstalledApp>[];
      notifyListeners();
      return _installedApps;
    }
    if (_appsLoading) return _installedApps;
    if (!force && _installedApps.isNotEmpty) return _installedApps;
    _appsLoading = true;
    _appsUnavailable = false;
    notifyListeners();
    try {
      final apps = await _platform.getInstalledApps();
      apps.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      _installedApps = apps;
      _appsUnavailable = false;
    } on DetoxPlatformException {
      _appsUnavailable = _installedApps.isEmpty;
    } catch (_) {
      _appsUnavailable = _installedApps.isEmpty;
    } finally {
      _appsLoading = false;
      notifyListeners();
    }
    return _installedApps;
  }

  /// Freezes or releases the whitelist as focus sessions start and end.
  /// A cloud snapshot that arrived mid-session is applied once the lock lifts.
  void setSessionLocked(bool locked) {
    if (_sessionLocked == locked) return;
    _sessionLocked = locked;
    if (!locked) {
      final pending = _pendingCloudAllowed;
      _pendingCloudAllowed = null;
      if (pending != null) unawaited(applyCloud(pending));
    }
    notifyListeners();
  }

  /// Persists the whitelist locally (native prefs on Android) and syncs it.
  /// Returns the cleaned list actually stored.
  ///
  /// Throws [AllowedAppsLockedException] while a focus session is active:
  /// allowed apps can only be chosen before locking.
  Future<List<String>> saveAllowedPackages(
    List<String> packages, {
    bool markCloud = true,
  }) async {
    if (_sessionLocked) throw const AllowedAppsLockedException();

    final clean = packages
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    if (_permissions.isAndroid) {
      try {
        final stored = await _platform.setAllowedApps(clean);
        _allowedPackages = List<String>.unmodifiable(stored);
      } on DetoxPlatformException catch (error) {
        // The native engine also rejects whitelist edits during a session.
        if (error.code == 'SESSION_ACTIVE') {
          _sessionLocked = true;
          notifyListeners();
          throw const AllowedAppsLockedException();
        }
        await _store.writeFallbackAllowedApps(clean);
        _allowedPackages = List<String>.unmodifiable(clean);
      }
    } else {
      await _store.writeFallbackAllowedApps(clean);
      _allowedPackages = List<String>.unmodifiable(clean);
    }
    notifyListeners();
    if (markCloud) _cloud.markAllowedDirty();
    return _allowedPackages;
  }

  bool isAllowed(String packageName) => _allowedPackages.contains(packageName);

  /// Applies the whitelist from a cloud snapshot, or queues an upload when the
  /// cloud profile does not have one yet.
  Future<void> applyCloud(List<String>? packages) async {
    if (packages == null) {
      _cloud.markAllowedDirty();
      return;
    }
    // Never rewrite the live whitelist mid-session; apply it when the lock
    // lifts instead.
    if (_sessionLocked) {
      _pendingCloudAllowed = List<String>.of(packages);
      return;
    }
    // Applying remote data must not mark it dirty again (that would trigger a
    // pointless upload right after every pull).
    await saveAllowedPackages(packages, markCloud: false);
  }

  Future<LaunchOutcome> launchApp(String packageName) async {
    if (!_permissions.isAndroid) return LaunchOutcome.unsupported;
    if (!_allowedPackages.contains(packageName)) {
      return LaunchOutcome.notAllowed;
    }
    try {
      final ok = await _platform.launchApp(packageName);
      return ok ? LaunchOutcome.launched : LaunchOutcome.failed;
    } on DetoxPlatformException catch (e) {
      if (e.code == 'APP_NOT_ALLOWED') return LaunchOutcome.notAllowed;
      return LaunchOutcome.failed;
    } catch (_) {
      return LaunchOutcome.failed;
    }
  }

  Future<bool> openPermissionSettings(String type) =>
      _platform.openPermissionSettings(type);

  Future<bool> requestNotificationPermission() =>
      _platform.requestNotificationPermission();
}
