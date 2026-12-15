import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/companion_state.dart';

/// Derives the companion's mood from tasks and focus state, and exposes a
/// short-lived celebration override triggered by task/session completion.
///
/// Mood priority: celebrate > focus > overdue > idle.
class CompanionController extends ChangeNotifier {
  CompanionController({this.celebrationDuration = const Duration(milliseconds: 1600)});

  final Duration celebrationDuration;

  int _pendingCount = 0;
  int _overdueCount = 0;
  bool _hasUrgentDeadline = false;
  bool _focusActive = false;
  bool _celebrating = false;
  CelebrationKind _celebrationKind = CelebrationKind.task;
  int _celebrationSerial = 0;
  Timer? _timer;
  CompanionState _state = const CompanionState();
  bool _disposed = false;

  CompanionState get state => _state;
  CompanionMood get mood => _state.mood;
  bool get isCelebrating => _celebrating;

  /// Called by the tasks wiring whenever task state changes.
  void updateFromTasks({
    required int pendingCount,
    required int overdueCount,
    required bool hasUrgentDeadline,
  }) {
    if (_pendingCount == pendingCount &&
        _overdueCount == overdueCount &&
        _hasUrgentDeadline == hasUrgentDeadline) {
      return;
    }
    _pendingCount = pendingCount;
    _overdueCount = overdueCount;
    _hasUrgentDeadline = hasUrgentDeadline;
    _recompute();
  }

  /// Called by the focus wiring whenever the session phase or lock changes.
  void updateFocusActive({required bool active}) {
    if (_focusActive == active) return;
    _focusActive = active;
    _recompute();
  }

  /// Plays a roughly 1.6s celebration burst.
  void celebrate(CelebrationKind kind) {
    _celebrating = true;
    _celebrationKind = kind;
    _celebrationSerial++;
    _timer?.cancel();
    _timer = Timer(celebrationDuration, () {
      _celebrating = false;
      _recompute();
    });
    _recompute();
  }

  CompanionMood _deriveMood() {
    if (_celebrating) return CompanionMood.celebrate;
    if (_focusActive) return CompanionMood.focus;
    if (_overdueCount > 0 || _pendingCount > 0) return CompanionMood.overdue;
    return CompanionMood.idle;
  }

  void _recompute() {
    final nextMood = _deriveMood();
    final next = CompanionState(
      mood: nextMood,
      pendingCount: _pendingCount,
      overdueCount: _overdueCount,
      hasUrgentDeadline: _hasUrgentDeadline,
      celebration: _celebrationKind,
      celebrationSerial: _celebrationSerial,
    );
    if (next.mood == _state.mood &&
        next.pendingCount == _state.pendingCount &&
        next.overdueCount == _state.overdueCount &&
        next.hasUrgentDeadline == _state.hasUrgentDeadline &&
        next.celebration == _state.celebration &&
        next.celebrationSerial == _state.celebrationSerial) {
      return;
    }
    _state = next;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
