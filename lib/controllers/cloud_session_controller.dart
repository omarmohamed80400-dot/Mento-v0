import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';
import '../services/cloud_context.dart';
import '../services/cloud_sync_service.dart';
import '../services/local_store.dart';
import 'focus_controller.dart';
import 'settings_controller.dart';
import 'shield_controller.dart';
import 'tasks_controller.dart';

/// Bridges Firebase Auth to the cloud sync queue.
///
/// Only *verified Firebase* users sync; "Continue offline" profiles and
/// unverified accounts stay local-only. On the first verified sign-in for a
/// uid, the Firestore profile is pulled; when the cloud is empty the local
/// profile is uploaded. When a *different* account signs in on this device and
/// has no cloud data, the previous owner's local tasks/stats are wiped instead
/// of being uploaded to the new account.
class CloudSessionController extends ChangeNotifier {
  CloudSessionController({
    required AuthService auth,
    required CloudContext cloud,
    required LocalStore store,
    required TasksController tasks,
    required SettingsController settings,
    required ShieldController shield,
    required FocusController focus,
  })  : _auth = auth,
        _cloud = cloud,
        _store = store,
        _tasks = tasks,
        _settings = settings,
        _shield = shield,
        _focus = focus {
    _lastStatus = _auth.status;
    _lastUid = _auth.user?.uid;
    _auth.addListener(_onAuthChanged);
    // A cached session restored during bootstrap is already "verified" before
    // this controller exists, so adopt it right away instead of waiting for
    // the next auth change.
    final uid = _lastUid;
    if (_lastStatus == AuthStatus.verified &&
        uid != null &&
        uid.isNotEmpty &&
        !_auth.isOffline) {
      unawaited(_adoptUser(uid));
    }
  }

  final AuthService _auth;
  final CloudContext _cloud;
  final LocalStore _store;
  final TasksController _tasks;
  final SettingsController _settings;
  final ShieldController _shield;
  final FocusController _focus;

  static const String lastOwnerKey = 'mento_last_owner_v1';

  AuthStatus _lastStatus = AuthStatus.loading;
  String? _lastUid;
  String? _activeUid;
  bool _adopting = false;
  bool _disposed = false;

  /// The uid whose data is currently loaded, or null when local-only.
  String? get activeUid => _activeUid;
  bool get isAdopting => _adopting;

  void _onAuthChanged() {
    if (_disposed) return;
    final status = _auth.status;
    final uid = _auth.user?.uid;
    final statusChanged = status != _lastStatus;
    final uidChanged = uid != _lastUid;
    _lastStatus = status;
    _lastUid = uid;
    if (!statusChanged && !uidChanged) return;

    if (status == AuthStatus.verified &&
        uid != null &&
        uid.isNotEmpty &&
        !_auth.isOffline) {
      if (_activeUid != uid && !_adopting) {
        unawaited(_adoptUser(uid));
      }
      return;
    }
    // Signed out, unverified, or in offline mode: stop syncing. Local data
    // stays on the device.
    if (_activeUid != null) {
      _activeUid = null;
      _cloud.clearPendingUploads();
      _cloud.setUid(null);
    }
  }

  Future<void> _adoptUser(String uid) async {
    // Offline profiles have no Firestore document to pull from or push to.
    if (_auth.isOffline) return;
    _adopting = true;
    _notify();
    final previousOwner = _store.readString(lastOwnerKey);
    final switchedOwner = previousOwner != null && previousOwner != uid;

    _cloud.clearPendingUploads();
    _cloud.setUid(uid);

    CloudSnapshotResult result;
    try {
      final snapshot = await _cloud.service.pull(uid);
      result = CloudSnapshotResult.ok(snapshot);
    } catch (error) {
      result = CloudSnapshotResult.failed(error);
    }
    if (_disposed || _auth.user?.uid != uid) {
      _adopting = false;
      _notify();
      return;
    }

    if (result.failed != null) {
      // Offline or rules misconfigured: keep local data, upload it when the
      // network allows so nothing is lost.
      await _store.writeString(lastOwnerKey, uid);
      _activeUid = uid;
      _cloud.markAllDirty();
      _adopting = false;
      _notify();
      return;
    }

    final snap = result.snapshot;
    final hasRemote = snap != null &&
        (snap.tasks.isNotEmpty ||
            (snap.stats != null && snap.stats!.isNotEmpty) ||
            (snap.settings != null && snap.settings!.isNotEmpty) ||
            (snap.allowedPackages?.isNotEmpty ?? false));

    if (hasRemote) {
      _tasks.applyCloud(
        snap.tasks,
        snap.stats,
        preserveLocalIfCloudEmpty: true,
      );
      _settings.applyCloud(snap.settings);
      if (snap.allowedPackages != null) {
        await _shield.applyCloud(snap.allowedPackages);
      } else {
        _cloud.markAllowedDirty();
      }
      _focus.applyDefaults(
        focusMinutes: _settings.defaultFocusMinutes,
        breakMinutes: _settings.defaultBreakMinutes,
        focusLockEnabled: _settings.focusLockEnabled,
      );
    } else if (switchedOwner) {
      // A different person signed in and has no cloud data yet: do not leak
      // the previous user's tasks into their account.
      _tasks.resetForNewOwner();
      _cloud.markAllDirty();
    } else {
      // First sign-in on this device (or same account with empty cloud, e.g.
      // the first sync after registering): upload the local profile.
      _cloud.markAllDirty();
    }

    await _store.writeString(lastOwnerKey, uid);
    _activeUid = uid;
    _adopting = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}

/// Tiny result wrapper so `_adoptUser` can distinguish "no profile yet" from
/// "pull failed".
class CloudSnapshotResult {
  const CloudSnapshotResult._({this.snapshot, this.failed});

  factory CloudSnapshotResult.ok(CloudSnapshot? snapshot) =>
      CloudSnapshotResult._(snapshot: snapshot);

  factory CloudSnapshotResult.failed(Object error) =>
      CloudSnapshotResult._(failed: error);

  final CloudSnapshot? snapshot;
  final Object? failed;
}
