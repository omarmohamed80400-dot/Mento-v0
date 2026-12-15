import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/task.dart';
import 'cloud_sync_service.dart';

enum SyncPhase { localOnly, synced, syncing, pending }

/// Owns the current cloud user and a debounced, retrying upload queue.
///
/// Controllers register providers for their data and call `markXxxDirty()`
/// after local persistence. Uploads only run while [uid] is non-null
/// (i.e. an authenticated, verified user).
class CloudContext extends ChangeNotifier {
  CloudContext({CloudSyncService? service})
      : service = service ?? const NoopCloudSyncService();

  CloudSyncService service;

  /// Fired after every failed flush so the UI can surface a one-time notice.
  VoidCallback? onFlushFailed;

  String? _uid;
  bool _tasksDirty = false;
  bool _statsDirty = false;
  bool _settingsDirty = false;
  bool _allowedDirty = false;
  bool _flushing = false;
  bool _flushQueued = false;
  bool _disposed = false;
  int _failureSerial = 0;
  SyncPhase _phase = SyncPhase.localOnly;
  Timer? _debounce;

  List<MentoTask> Function()? tasksProvider;
  Map<String, dynamic> Function()? statsProvider;
  Map<String, dynamic> Function()? settingsProvider;
  List<String> Function()? allowedProvider;

  String? get uid => _uid;
  bool get canSync => _uid != null;
  SyncPhase get phase => _phase;

  bool get _anyDirty => _tasksDirty || _statsDirty || _settingsDirty || _allowedDirty;

  /// Increments each time an upload attempt fails, so the UI can show a
  /// one-time notice. Local data is never discarded on failure.
  int get failureSerial => _failureSerial;

  /// Drops queued uploads without touching local data. Used when the signed-in
  /// account changes so one user's pending changes never reach another user.
  void clearPendingUploads() {
    _debounce?.cancel();
    _debounce = null;
    _tasksDirty = false;
    _statsDirty = false;
    _settingsDirty = false;
    _allowedDirty = false;
    if (_uid != null) _phase = SyncPhase.synced;
  }

  void setUid(String? value) {
    if (_uid == value) return;
    _uid = value;
    if (value == null) {
      _debounce?.cancel();
      _phase = SyncPhase.localOnly;
    } else if (_anyDirty) {
      _phase = SyncPhase.pending;
      _scheduleFlush();
    } else {
      _phase = SyncPhase.synced;
    }
    _safeNotify();
  }

  void markTasksDirty() => _markDirty(() => _tasksDirty = true);
  void markStatsDirty() => _markDirty(() => _statsDirty = true);
  void markSettingsDirty() => _markDirty(() => _settingsDirty = true);
  void markAllowedDirty() => _markDirty(() => _allowedDirty = true);

  void markAllDirty() {
    _tasksDirty = true;
    _statsDirty = true;
    _settingsDirty = true;
    _allowedDirty = true;
    _markDirty(() {});
  }

  void _markDirty(VoidCallback apply) {
    apply();
    if (_uid == null) {
      _phase = SyncPhase.localOnly;
      _safeNotify();
      return;
    }
    _phase = SyncPhase.pending;
    _safeNotify();
    _scheduleFlush();
  }

  void _scheduleFlush() {
    _debounce?.cancel();
    if (_uid == null) return;
    _debounce = Timer(const Duration(milliseconds: 800), () {
      unawaited(flush());
    });
  }

  /// Uploads every dirty section. Safe to call repeatedly (e.g. retry timer).
  Future<void> flush() async {
    final currentUid = _uid;
    if (currentUid == null) return;
    if (_flushing) {
      _flushQueued = true;
      return;
    }
    if (!_anyDirty) {
      if (_phase != SyncPhase.synced) {
        _phase = SyncPhase.synced;
        _safeNotify();
      }
      return;
    }
    _flushing = true;
    _phase = SyncPhase.syncing;
    _safeNotify();
    var failed = false;
    try {
      if (_settingsDirty) {
        final settings = settingsProvider?.call();
        if (settings != null) {
          await service.pushSettings(currentUid, settings);
        }
        _settingsDirty = false;
      }
      if (_allowedDirty) {
        final allowed = allowedProvider?.call();
        if (allowed != null) {
          await service.pushAllowedPackages(currentUid, allowed);
        }
        _allowedDirty = false;
      }
      if (_statsDirty) {
        final stats = statsProvider?.call();
        if (stats != null) {
          await service.pushStats(currentUid, stats);
        }
        _statsDirty = false;
      }
      if (_tasksDirty) {
        final tasks = tasksProvider?.call();
        if (tasks != null) {
          await service.pushTasks(currentUid, tasks);
        }
        _tasksDirty = false;
      }
    } catch (_) {
      failed = true;
    } finally {
      _flushing = false;
      if (_uid != null) {
        _phase = (_anyDirty || failed) ? SyncPhase.pending : SyncPhase.synced;
      }
      _safeNotify();
    }
    if (failed) {
      if (!_disposed) {
        _failureSerial++;
        notifyListeners();
      }
      onFlushFailed?.call();
    }
    if (_flushQueued) {
      _flushQueued = false;
      if (_uid != null && _anyDirty) {
        _scheduleFlush();
      }
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
