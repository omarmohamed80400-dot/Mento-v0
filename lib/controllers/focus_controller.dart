import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/focus_math.dart';
import '../services/calculus_emergency_exit.dart';
import '../services/detox_platform.dart';
import '../services/local_store.dart';

enum FocusPhase { idle, focusing, onBreak }

/// Outcome of asking the native engine to start (or re-arm) a session.
class FocusStartResult {
  const FocusStartResult({
    required this.started,
    required this.lockActive,
    this.errorCode,
    this.alreadyRunning = false,
  });

  final bool started;
  final bool lockActive;
  final String? errorCode;
  final bool alreadyRunning;
}

enum EmergencyOutcome { correct, wrong, cooldown }

class EmergencyResult {
  const EmergencyResult({
    required this.outcome,
    this.cooldownSeconds = 0,
    this.correctAnswer,
    this.explanation,
  });

  final EmergencyOutcome outcome;
  final int cooldownSeconds;
  final String? correctAnswer;
  final String? explanation;
}

/// Emitted whenever a session ends (naturally or via emergency exit) so the
/// shell can show a summary and the companion can celebrate a completion.
class CompletionSummary {
  const CompletionSummary({
    required this.serial,
    required this.focused,
    required this.blockedCount,
    required this.completed,
    this.emergency = false,
    this.lastBlockedPackage,
  });

  final int serial;
  final Duration focused;
  final int blockedCount;
  final bool completed;
  final bool emergency;
  final String? lastBlockedPackage;
}

/// Focus timer with wall-clock countdown, mid-session breaks, native Detox
/// coordination, and the Calculus Emergency Exit.
///
/// The persisted session uses absolute epoch milliseconds, so the countdown is
/// accurate across backgrounding, process death, and reboot.
class FocusController extends ChangeNotifier {
  FocusController({
    required DetoxPlatform platform,
    required LocalStore store,
    DateTime Function()? clock,
    CalculusQuestionGenerator? questionGenerator,
  })  : _platform = platform,
        _store = store,
        _clock = clock ?? DateTime.now,
        _generator = questionGenerator ?? CalculusQuestionGenerator();

  static const String sessionKey = 'mento_session_v1';

  final DetoxPlatform _platform;
  final LocalStore _store;
  final DateTime Function() _clock;
  final CalculusQuestionGenerator _generator;

  /// Wired in `main.dart` to TasksController.recordFocusSession.
  void Function(int focusedSeconds, {required bool completed})? onFocusRecorded;

  /// Wired in `main.dart` to the companion celebration.
  VoidCallback? onSessionCompleted;

  FocusPhase _phase = FocusPhase.idle;
  int _selectedMinutes = 25;
  int _breakMinutes = 5;
  bool _lockEnabled = true;
  bool _lockActive = false;
  bool _lockRequested = false;
  bool _starting = false;
  bool _completing = false;
  Duration _focusTotal = const Duration(minutes: 25);
  DateTime? _endAt;
  DateTime? _breakUntil;
  DateTime? _startedAt;
  int _blockedCount = 0;
  String? _lastBlockedPackage;
  Timer? _ticker;
  int _lastNotifiedSecond = -1;
  int _summarySerial = 0;
  int _blockEventSerial = 0;
  int _sessionSerial = 0;
  CompletionSummary? _summary;
  bool _disposed = false;

  // Emergency exit state
  int _wrongAnswers = 0;
  DateTime? _cooldownUntil;
  CalculusQuestion? _question;

  // ---- Getters ------------------------------------------------------------

  FocusPhase get phase => _phase;
  bool get isIdle => _phase == FocusPhase.idle;
  bool get isFocusing => _phase == FocusPhase.focusing;
  bool get isOnBreak => _phase == FocusPhase.onBreak;
  bool get isSessionActive => _phase != FocusPhase.idle;
  int get selectedMinutes => _selectedMinutes;
  int get breakMinutes => _breakMinutes;

  /// Whether the user wants app blocking for the next session.
  bool get lockEnabled => _lockEnabled;

  /// Whether the native Detox engine is currently enforcing this session.
  bool get lockActive => _lockActive;
  bool get isStarting => _starting;
  DateTime? get endAt => _endAt;
  DateTime? get breakUntil => _breakUntil;
  int get blockedCount => _blockedCount;
  String? get lastBlockedPackage => _lastBlockedPackage;
  CompletionSummary? get summary => _summary;

  /// Increments every time the native engine intercepts a distracting app, so
  /// the shell can present Focus Lock even for a repeated block.
  int get blockEventSerial => _blockEventSerial;
  Duration get focusTotal => _phase == FocusPhase.idle
      ? Duration(minutes: _selectedMinutes)
      : _focusTotal;

  /// If the app was opened from a native Focus Lock event after the session
  /// already ended, the shell still shows the lock briefly. True while a
  /// session is active.
  bool get shouldHoldLock => isSessionActive;

  Duration get remaining {
    final now = _clock();
    switch (_phase) {
      case FocusPhase.idle:
        return Duration(minutes: _selectedMinutes);
      case FocusPhase.focusing:
        final end = _endAt;
        if (end == null) return Duration.zero;
        final value = end.difference(now);
        return value.isNegative ? Duration.zero : value;
      case FocusPhase.onBreak:
        final end = _endAt;
        final pause = _breakUntil;
        if (end == null || pause == null) return Duration.zero;
        final value = end.difference(pause);
        return value.isNegative ? Duration.zero : value;
    }
  }

  Duration get breakRemaining {
    if (_phase != FocusPhase.onBreak) return Duration.zero;
    final pause = _breakUntil;
    if (pause == null) return Duration.zero;
    final value = pause.difference(_clock());
    return value.isNegative ? Duration.zero : value;
  }

  /// 0.0 at the start of a session, 1.0 when the focus time is used up.
  double get progress {
    final totalMs = focusTotal.inMilliseconds;
    if (totalMs <= 0) return 0;
    final remainingMs = remaining.inMilliseconds;
    return (1 - remainingMs / totalMs).clamp(0.0, 1.0);
  }

  bool get canStart => _phase == FocusPhase.idle && !_starting;
  bool get canTakeBreak => _phase == FocusPhase.focusing;

  // ---- Emergency getters --------------------------------------------------

  int get wrongAnswers => _wrongAnswers;
  DateTime? get cooldownUntil => _cooldownUntil;

  Duration get cooldownRemaining {
    final until = _cooldownUntil;
    if (until == null) return Duration.zero;
    final value = until.difference(_clock());
    return value.isNegative ? Duration.zero : value;
  }

  bool get isEmergencyLocked => cooldownRemaining > Duration.zero;

  int get emergencyDifficulty =>
      EmergencyExitPolicy.difficultyFor(_wrongAnswers);

  /// The current equation, generated on demand so reopening the sheet after a
  /// cooldown always presents a question at the right difficulty.
  CalculusQuestion get emergencyQuestion {
    return _question ??= _generator.generate(
      level: emergencyDifficulty,
    );
  }

  // ---- Configuration ------------------------------------------------------

  /// Applies Settings defaults. [updateSelected] also refreshes the idle
  /// duration picker (used on load and when the user edits defaults).
  void applyDefaults({
    required int focusMinutes,
    required int breakMinutes,
    bool? focusLockEnabled,
    bool updateSelected = true,
  }) {
    _breakMinutes = breakMinutes.clamp(1, 120);
    if (updateSelected) {
      _selectedMinutes = FocusMath.clampMinutes(focusMinutes);
    }
    if (focusLockEnabled != null && _phase == FocusPhase.idle) {
      _lockEnabled = focusLockEnabled;
    }
    _safeNotify();
  }

  void setSelectedMinutes(int minutes) {
    if (_phase != FocusPhase.idle) return;
    final clamped = FocusMath.clampMinutes(minutes);
    if (clamped == _selectedMinutes) return;
    _selectedMinutes = clamped;
    _safeNotify();
  }

  void setLockEnabled(bool enabled) {
    if (_phase != FocusPhase.idle || _lockEnabled == enabled) return;
    _lockEnabled = enabled;
    _safeNotify();
  }

  // ---- Ticker -------------------------------------------------------------

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _lastNotifiedSecond = -1;
  }

  void _onTick() {
    if (_phase == FocusPhase.idle) {
      _stopTicker();
      return;
    }
    final now = _clock();
    if (_phase == FocusPhase.focusing) {
      final end = _endAt;
      if (end == null) return;
      if (!end.isAfter(now)) {
        unawaited(_completeSession());
        return;
      }
      final second = max(0, end.difference(now).inSeconds);
      if (second != _lastNotifiedSecond) {
        _lastNotifiedSecond = second;
        _safeNotify();
      }
    } else if (_phase == FocusPhase.onBreak) {
      final pause = _breakUntil;
      if (pause == null) return;
      if (!pause.isAfter(now)) {
        unawaited(_finishBreak());
        return;
      }
      final second = max(0, pause.difference(now).inSeconds);
      if (second != _lastNotifiedSecond) {
        _lastNotifiedSecond = second;
        _safeNotify();
      }
    }
  }

  // ---- Platform helpers ---------------------------------------------------

  Future<bool> _safeStartDetox(DateTime endAt) async {
    try {
      return await _platform.startDetox(endAt);
    } on DetoxPlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _safeStopDetox() async {
    try {
      await _platform.stopDetox();
    } catch (_) {
      // Stopping is best-effort; the persisted end time also expires natively.
    }
  }

  Future<void> _safeSetBreak({required bool enabled, DateTime? until}) async {
    try {
      await _platform.setBreak(enabled: enabled, until: until);
    } catch (_) {
      // Non-fatal: focus timing in Dart remains correct.
    }
  }

  Future<void> _safeReschedule(DateTime endAt) async {
    try {
      await _platform.rescheduleDetox(endAt);
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<DetoxState> _readPlatformState() async {
    try {
      return await _platform.getDetoxState();
    } catch (_) {
      return DetoxState.unsupported;
    }
  }

  // ---- Persistence --------------------------------------------------------

  Future<void> _persistSession() async {
    if (_phase == FocusPhase.idle || _endAt == null) return;
    await _store.writeJson(sessionKey, <String, dynamic>{
      'serial': _sessionSerial,
      'phase': _phase == FocusPhase.onBreak ? 'break' : 'focus',
      'totalMs': _focusTotal.inMilliseconds,
      'endAtMs': _endAt!.millisecondsSinceEpoch,
      'breakUntilMs': _breakUntil?.millisecondsSinceEpoch,
      'lockRequested': _lockRequested,
      'startedAtMs': _startedAt?.millisecondsSinceEpoch,
      'sessionEndAtMs': _endAt!.millisecondsSinceEpoch,
    });
  }

  Future<void> _clearSession() => _store.remove(sessionKey);

  Future<void> _persistEmergency() async {
    await _store.writeInt(LocalStore.emergencyWrongKey, _wrongAnswers);
    await _store.writeInt(
      LocalStore.emergencyCooldownKey,
      _cooldownUntil?.millisecondsSinceEpoch ?? 0,
    );
  }

  Future<void> _resetEmergency({bool persist = true}) async {
    _wrongAnswers = 0;
    _cooldownUntil = null;
    _question = null;
    if (persist) await _persistEmergency();
  }

  // ---- Restore after app start --------------------------------------------

  Future<void> restore() async {
    final now = _clock();
    final meta = _store.readMap(sessionKey);
    final nativeState = await _readPlatformState();

    // Restore emergency-exit penalties so relaunching cannot bypass them.
    _wrongAnswers = max(0, _store.readInt(LocalStore.emergencyWrongKey));
    final cooldownMs = _store.readInt(LocalStore.emergencyCooldownKey);
    if (cooldownMs > now.millisecondsSinceEpoch) {
      _cooldownUntil = DateTime.fromMillisecondsSinceEpoch(cooldownMs);
    } else {
      _cooldownUntil = null;
      if (cooldownMs != 0) await _store.writeInt(LocalStore.emergencyCooldownKey, 0);
    }
    _question = null;

    final nativeActive =
        nativeState.supported && nativeState.active && nativeState.endAt != null;

    if (meta == null) {
      if (nativeActive) {
        // A native session exists without Dart metadata (storage cleared).
        final endAt = nativeState.endAt!;
        _focusTotal = endAt.difference(now);
        _endAt = endAt;
        _phase = FocusPhase.focusing;
        _lockActive = true;
        _lockRequested = true;
        _blockedCount = nativeState.blockedCount;
        _startedAt = now;
        _sessionSerial++;
        _ensureTicker();
        await _persistSession();
      }
      _safeNotify();
      return;
    }

    final totalMs = (meta['totalMs'] as num?)?.toInt() ?? 0;
    final metaEndMs = (meta['endAtMs'] as num?)?.toInt() ?? 0;
    final metaEnd = metaEndMs > 0 ? DateTime.fromMillisecondsSinceEpoch(metaEndMs) : null;
    final wasBreak = meta['phase'] == 'break';
    final lockRequested = (meta['lockRequested'] as bool?) ?? false;
    _sessionSerial = (meta['serial'] as num?)?.toInt() ?? _sessionSerial;

    // Native end time is authoritative while the shield is running because
    // starting/resuming a break reschedules it.
    final endAt = nativeActive ? nativeState.endAt! : metaEnd;

    if (endAt != null && endAt.isAfter(now)) {
      _phase = FocusPhase.focusing;
      _focusTotal = Duration(milliseconds: totalMs > 0 ? totalMs : endAt.difference(now).inMilliseconds);
      _endAt = endAt;
      _lockRequested = lockRequested;
      _lockActive = nativeActive;
      _blockedCount = nativeState.supported ? nativeState.blockedCount : 0;
      _startedAt = (meta['startedAtMs'] as num?) != null
          ? DateTime.fromMillisecondsSinceEpoch((meta['startedAtMs'] as num).toInt())
          : now;

      if (wasBreak) {
        final breakMs = (meta['breakUntilMs'] as num?)?.toInt() ?? 0;
        final pause = breakMs > 0 ? DateTime.fromMillisecondsSinceEpoch(breakMs) : null;
        if (pause != null && pause.isAfter(now) && pause.isBefore(endAt)) {
          _phase = FocusPhase.onBreak;
          _breakUntil = pause;
        } else {
          _breakUntil = null;
          if (_lockActive) unawaited(_safeSetBreak(enabled: false));
        }
      }

      // Re-arm the native shield if it was expected but is no longer running
      // (for example after an OEM task-killer stopped the service).
      if (lockRequested && !nativeActive && _phase == FocusPhase.focusing) {
        final rearmed = await _safeStartDetox(endAt);
        _lockActive = rearmed;
      }
      _ensureTicker();
      await _persistSession();
    } else {
      // The session ended while Mento was not running: finalize as completed.
      _phase = FocusPhase.idle;
      _focusTotal = Duration(milliseconds: max(0, totalMs));
      if (nativeActive) await _safeStopDetox();
      final blocked = nativeState.supported ? nativeState.blockedCount : 0;
      _endAt = null;
      _breakUntil = null;
      _lockActive = false;
      _lockRequested = false;
      _blockedCount = 0;
      _startedAt = null;
      await _clearSession();
      await _resetEmergency();
      if (_focusTotal.inSeconds > 0) {
        onFocusRecorded?.call(_focusTotal.inSeconds, completed: true);
      }
      _summary = CompletionSummary(
        serial: ++_summarySerial,
        focused: _focusTotal,
        blockedCount: blocked,
        completed: true,
      );
      onSessionCompleted?.call();
    }
    _safeNotify();
  }

  // ---- Start / break / complete -------------------------------------------

  Future<FocusStartResult> start() async {
    if (_phase != FocusPhase.idle) {
      return const FocusStartResult(
        started: false,
        lockActive: false,
        alreadyRunning: true,
      );
    }
    if (_starting) {
      return const FocusStartResult(started: false, lockActive: false);
    }
    _starting = true;
    _safeNotify();

    final now = _clock();
    final total = Duration(minutes: _selectedMinutes);
    final endAt = now.add(total);
    final wantLock = _lockEnabled;
    var lockOn = false;
    String? errorCode;
    if (wantLock) {
      try {
        lockOn = await _platform.startDetox(endAt);
        if (!lockOn) errorCode = 'lockUnavailable';
      } on DetoxPlatformException catch (e) {
        errorCode = e.code;
      } catch (_) {
        errorCode = 'lockFailed';
      }
    }

    _focusTotal = total;
    _endAt = endAt;
    _startedAt = now;
    _phase = FocusPhase.focusing;
    _lockRequested = wantLock;
    _lockActive = lockOn;
    _blockedCount = 0;
    _lastBlockedPackage = null;
    _breakUntil = null;
    _sessionSerial++;
    await _resetEmergency();
    await _persistSession();
    _ensureTicker();
    _starting = false;
    _safeNotify();
    return FocusStartResult(
      started: true,
      lockActive: lockOn,
      errorCode: errorCode,
    );
  }

  /// Pauses focus (and the native shield) for the configured break length.
  /// Break time is added to the session end so no focus time is lost.
  Future<bool> startBreak() async {
    if (_phase != FocusPhase.focusing) return false;
    final now = _clock();
    final end = _endAt;
    if (end == null) return false;
    final remainingFocus = end.difference(now);
    if (remainingFocus.inSeconds < 2) return false;
    var breakLength = Duration(minutes: _breakMinutes);
    if (breakLength > remainingFocus) breakLength = remainingFocus;
    if (breakLength.inSeconds < 1) return false;

    _endAt = end.add(breakLength);
    _breakUntil = now.add(breakLength);
    _phase = FocusPhase.onBreak;
    _lastNotifiedSecond = -1;

    if (_lockRequested) {
      await _safeReschedule(_endAt!);
      await _safeSetBreak(enabled: true, until: _breakUntil);
      _lockActive = true;
    }
    await _persistSession();
    _safeNotify();
    return true;
  }

  /// Ends a break early and returns to focus with the time that was left.
  Future<void> resumeFromBreak() async {
    if (_phase != FocusPhase.onBreak) return;
    final now = _clock();
    final end = _endAt;
    final pause = _breakUntil;
    if (end == null || pause == null) {
      await _finishBreak();
      return;
    }
    final remainingFocus = end.difference(pause);
    if (remainingFocus.inSeconds < 1) {
      await _finishBreak();
      return;
    }
    _endAt = now.add(remainingFocus);
    _breakUntil = null;
    _phase = FocusPhase.focusing;
    _lastNotifiedSecond = -1;
    if (_lockRequested) {
      await _safeSetBreak(enabled: false);
      await _safeReschedule(_endAt!);
    }
    await _persistSession();
    _safeNotify();
  }

  Future<void> _finishBreak() async {
    if (_phase != FocusPhase.onBreak) return;
    final now = _clock();
    final end = _endAt;
    _breakUntil = null;
    if (_lockActive) await _safeSetBreak(enabled: false);
    if (end == null || !end.isAfter(now)) {
      await _completeSession();
      return;
    }
    _phase = FocusPhase.focusing;
    _lastNotifiedSecond = -1;
    await _persistSession();
    _safeNotify();
  }

  Future<void> _completeSession() async {
    if (_completing || _phase == FocusPhase.idle) return;
    _completing = true;
    final wasLockActive = _lockActive;
    var blocked = _blockedCount;
    final lastBlocked = _lastBlockedPackage;
    final total = _focusTotal;

    if (wasLockActive) {
      final state = await _readPlatformState();
      if (state.supported) {
        blocked = max(blocked, state.blockedCount);
        if (state.active) await _safeStopDetox();
      }
    }

    _phase = FocusPhase.idle;
    _endAt = null;
    _breakUntil = null;
    _lockActive = false;
    _lockRequested = false;
    _blockedCount = 0;
    _lastBlockedPackage = null;
    _startedAt = null;
    _stopTicker();
    await _clearSession();
    await _resetEmergency();

    if (total.inSeconds > 0) {
      onFocusRecorded?.call(total.inSeconds, completed: true);
    }
    _summary = CompletionSummary(
      serial: ++_summarySerial,
      focused: total,
      blockedCount: blocked,
      completed: true,
      lastBlockedPackage: lastBlocked,
    );
    onSessionCompleted?.call();
    _completing = false;
    _safeNotify();
  }

  // ---- Calculus Emergency Exit --------------------------------------------

  /// Focus time actually spent so far, excluding the current break.
  Duration _focusedSoFar(DateTime now) {
    switch (_phase) {
      case FocusPhase.idle:
        return Duration.zero;
      case FocusPhase.focusing:
        final end = _endAt;
        if (end == null) return Duration.zero;
        final left = end.difference(now);
        final spent = _focusTotal - (left.isNegative ? Duration.zero : left);
        return spent.isNegative ? Duration.zero : spent;
      case FocusPhase.onBreak:
        final end = _endAt;
        final pause = _breakUntil;
        if (end == null || pause == null) return Duration.zero;
        final left = end.difference(pause);
        final spent = _focusTotal - (left.isNegative ? Duration.zero : left);
        return spent.isNegative ? Duration.zero : spent;
    }
  }

  /// Grades an answer to the current equation.
  ///
  /// A correct answer ends the session immediately (the emergency exit).
  /// A wrong answer starts a progressive cooldown and raises the difficulty
  /// for the next equation. While cooling down, submissions are rejected.
  Future<EmergencyResult> submitEmergencyAnswer(String answer) async {
    final now = _clock();
    if (cooldownRemaining > Duration.zero) {
      return EmergencyResult(
        outcome: EmergencyOutcome.cooldown,
        cooldownSeconds: max(
          1,
          (cooldownRemaining.inMilliseconds / 1000).ceil(),
        ),
      );
    }
    final question = emergencyQuestion;
    final trimmed = answer.trim();
    if (trimmed == question.answer.toString()) {
      await endSessionEarly();
      await _resetEmergency();
      _safeNotify();
      return EmergencyResult(
        outcome: EmergencyOutcome.correct,
        correctAnswer: question.answer.toString(),
        explanation: question.explanation,
      );
    }

    _wrongAnswers += 1;
    final seconds = EmergencyExitPolicy.cooldownSecondsFor(_wrongAnswers);
    _cooldownUntil = now.add(Duration(seconds: seconds));
    _question = _generator.generate(
      level: EmergencyExitPolicy.difficultyFor(_wrongAnswers),
    );
    await _persistEmergency();
    _safeNotify();
    return EmergencyResult(
      outcome: EmergencyOutcome.wrong,
      cooldownSeconds: seconds,
      correctAnswer: question.answer.toString(),
      explanation: question.explanation,
    );
  }

  /// Ends the active session without completing it (Calculus Emergency Exit).
  Future<void> endSessionEarly() async {
    if (_phase == FocusPhase.idle) return;
    final now = _clock();
    final spentSeconds = max(0, _focusedSoFar(now).inSeconds);
    final wasLockActive = _lockActive;
    var blocked = _blockedCount;
    final lastBlocked = _lastBlockedPackage;

    if (wasLockActive) {
      final state = await _readPlatformState();
      if (state.supported) blocked = max(blocked, state.blockedCount);
    }
    await _safeStopDetox();

    _phase = FocusPhase.idle;
    _endAt = null;
    _breakUntil = null;
    _lockActive = false;
    _lockRequested = false;
    _blockedCount = 0;
    _lastBlockedPackage = null;
    _startedAt = null;
    _stopTicker();
    await _clearSession();
    await _resetEmergency();

    onFocusRecorded?.call(spentSeconds, completed: false);
    _summary = CompletionSummary(
      serial: ++_summarySerial,
      focused: Duration(seconds: spentSeconds),
      blockedCount: blocked,
      completed: false,
      emergency: true,
      lastBlockedPackage: lastBlocked,
    );
    _safeNotify();
  }

  // ---- Native event + lifecycle hooks -------------------------------------

  /// Called when the native engine intercepts a distracting app.
  Future<void> handleBlockedEvent(String packageName) async {
    _lastBlockedPackage = packageName.isEmpty ? null : packageName;
    _blockEventSerial++;
    _safeNotify();
    final state = await _readPlatformState();
    if (state.supported) _blockedCount = state.blockedCount;
    _safeNotify();
  }

  /// Reconciles Dart state with the native engine after the app resumes.
  Future<void> syncWithPlatform() async {
    if (_phase == FocusPhase.idle) return;
    final now = _clock();
    final state = await _readPlatformState();
    if (!state.supported) return;
    if (state.active) {
      _blockedCount = state.blockedCount;
      _lockActive = true;
      if (state.endAt != null && _phase == FocusPhase.focusing) {
        _endAt = state.endAt;
      }
    } else if (_phase == FocusPhase.focusing &&
        _endAt != null &&
        _lockRequested) {
      if (_endAt!.isAfter(now)) {
        // The service was stopped by the system; re-arm it for the time left.
        _lockActive = await _safeStartDetox(_endAt!);
      }
    }
    _safeNotify();
  }

  void clearSummary() {
    if (_summary == null) return;
    _summary = null;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }
}
