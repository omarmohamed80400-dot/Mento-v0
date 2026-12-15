import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/task.dart';
import '../services/cloud_context.dart';
import '../services/local_store.dart';

enum TaskFilter { all, active, done, today }

/// Tasks, daily streak, and completion/focus statistics.
///
/// Streak is derived from per-day activity maps rather than a fragile counter,
/// so undoing a completion can never leave the streak inconsistent.
class TasksController extends ChangeNotifier {
  TasksController({
    required LocalStore store,
    required CloudContext cloud,
    DateTime Function()? clock,
    this.seedDemoData = false,
  })  : _store = store,
        _cloud = cloud,
        _clock = clock ?? DateTime.now,
        _random = Random();

  final LocalStore _store;
  final CloudContext _cloud;
  final DateTime Function() _clock;
  final Random _random;

  /// When true and no data exists yet, seeds showcase tasks/stats for previews.
  final bool seedDemoData;

  static const String demoSeededKey = 'mento_demo_seeded_v1';

  final List<MentoTask> _tasks = <MentoTask>[];
  final Map<String, int> _dailyCompleted = <String, int>{};
  final Map<String, int> _dailyFocusSeconds = <String, int>{};
  final Map<String, int> _dailyFocusSessions = <String, int>{};

  /// Fired after a task transitions to completed (drives the companion).
  VoidCallback? onTaskCompleted;

  // ---- Getters ------------------------------------------------------------

  List<MentoTask> get tasks => List<MentoTask>.unmodifiable(_tasks);

  int get totalCount => _tasks.length;
  int get completedCount => _tasks.where((t) => t.isCompleted).length;
  int get pendingCount => _tasks.where((t) => !t.isCompleted).length;
  int get overdueCount => _tasks.where((t) => t.isOverdue).length;

  /// True when at least one pending task is due today or already overdue.
  bool get hasUrgentDeadline =>
      _tasks.any((t) => !t.isCompleted && t.hasDeadlineTodayOrPast);

  bool get allDone => _tasks.isNotEmpty && pendingCount == 0;

  List<MentoTask> filtered(TaskFilter filter) {
    switch (filter) {
      case TaskFilter.all:
        return tasks;
      case TaskFilter.active:
        return _tasks.where((t) => !t.isCompleted).toList(growable: false);
      case TaskFilter.done:
        return _tasks.where((t) => t.isCompleted).toList(growable: false);
      case TaskFilter.today:
        final now = _clock();
        return _tasks
            .where((t) => !t.isCompleted && t.isDueOn(now))
            .toList(growable: false);
    }
  }

  // ---- Time helpers -------------------------------------------------------

  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addDays(DateTime d, int delta) =>
      DateTime(d.year, d.month, d.day + delta);

  static String dayKey(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  static DateTime? _parseDayKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  // ---- Streak & stats -----------------------------------------------------

  Set<String> _activeDays() {
    final days = <String>{};
    _dailyCompleted.forEach((day, count) {
      if (count > 0) days.add(day);
    });
    _dailyFocusSessions.forEach((day, count) {
      if (count > 0) days.add(day);
    });
    return days;
  }

  int get currentStreak {
    final days = _activeDays();
    if (days.isEmpty) return 0;
    final today = _dayStart(_clock());
    var cursor = days.contains(dayKey(today)) ? today : _addDays(today, -1);
    var streak = 0;
    while (days.contains(dayKey(cursor))) {
      streak++;
      cursor = _addDays(cursor, -1);
    }
    return streak;
  }

  int get longestStreak {
    final dates = _activeDays()
        .map(_parseDayKey)
        .whereType<DateTime>()
        .toList()
      ..sort();
    var best = 0;
    var run = 0;
    DateTime? previous;
    for (final date in dates) {
      if (previous != null && _addDays(previous, 1) == date) {
        run++;
      } else {
        run = 1;
      }
      if (run > best) best = run;
      previous = date;
    }
    return best;
  }

  int get todayFocusSeconds => _dailyFocusSeconds[dayKey(_clock())] ?? 0;

  int get totalFocusSeconds =>
      _dailyFocusSeconds.values.fold<int>(0, (sum, v) => sum + v);

  int get totalCompletedTasks =>
      _dailyCompleted.values.fold<int>(0, (sum, v) => sum + v);

  /// Monday..Sunday of the week containing [now].
  List<DateTime> _weekDays() {
    final today = _dayStart(_clock());
    final monday = _addDays(today, -(today.weekday - 1));
    return List<DateTime>.generate(7, (i) => _addDays(monday, i));
  }

  List<int> get weekFocusSecondsByDay {
    return _weekDays()
        .map((d) => _dailyFocusSeconds[dayKey(d)] ?? 0)
        .toList(growable: false);
  }

  int get weekFocusSeconds =>
      weekFocusSecondsByDay.fold<int>(0, (sum, v) => sum + v);
  double get weekFocusHours => weekFocusSeconds / 3600.0;

  /// Completed tasks per weekday for the current week (Mon..Sun).
  List<int> get weekCompletedByDay {
    return _weekDays()
        .map((d) => _dailyCompleted[dayKey(d)] ?? 0)
        .toList(growable: false);
  }

  String get formattedWeeklyHours {
    final hours = weekFocusHours;
    if (hours <= 0) return '0';
    if (hours >= 100) return hours.toStringAsFixed(0);
    final fixed = hours.toStringAsFixed(1);
    return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
  }

  // ---- Persistence --------------------------------------------------------

  void load() {
    _tasks
      ..clear()
      ..addAll(_readTasks());
    _dailyCompleted
      ..clear()
      ..addAll(_readCountMap(_statsMap?['dailyCompleted']));
    _dailyFocusSeconds
      ..clear()
      ..addAll(_readCountMap(_statsMap?['dailyFocusSeconds']));
    _dailyFocusSessions
      ..clear()
      ..addAll(_readCountMap(_statsMap?['dailyFocusSessions']));

    if (seedDemoData &&
        _tasks.isEmpty &&
        _store.readString(demoSeededKey) == null) {
      _seedDemo();
    }
    _sortTasks();
    notifyListeners();
  }

  Map<String, dynamic>? get _statsMap => _store.readMap(LocalStore.statsKey);

  List<MentoTask> _readTasks() {
    final raw = _store.readMapList(LocalStore.tasksKey);
    final parsed = raw
        .map(MentoTask.fromLocalJson)
        .where((t) => t.id.isNotEmpty && t.title.isNotEmpty)
        .toList();
    return parsed;
  }

  Map<String, int> _readCountMap(dynamic raw) {
    final result = <String, int>{};
    if (raw is Map) {
      raw.forEach((key, value) {
        if (key is String && value is num && value > 0) {
          result[key] = value.toInt();
        }
      });
    }
    return result;
  }

  Future<void> _persistTasks() {
    return _store.writeJson(
      LocalStore.tasksKey,
      _tasks.map((t) => t.toLocalJson()).toList(growable: false),
    );
  }

  Future<void> _persistStats() {
    return _store.writeJson(LocalStore.statsKey, exportStats());
  }

  Map<String, dynamic> exportStats() {
    return <String, dynamic>{
      'dailyCompleted': Map<String, int>.from(_dailyCompleted),
      'dailyFocusSeconds': Map<String, int>.from(_dailyFocusSeconds),
      'dailyFocusSessions': Map<String, int>.from(_dailyFocusSessions),
    };
  }

  void applyCloud(
    List<MentoTask> cloudTasks,
    Map<String, dynamic>? cloudStats, {
    required bool preserveLocalIfCloudEmpty,
  }) {
    if (!(cloudTasks.isEmpty && preserveLocalIfCloudEmpty && _tasks.isNotEmpty)) {
      _tasks
        ..clear()
        ..addAll(cloudTasks);
      _sortTasks();
    }

    if (cloudStats != null) {
      _dailyCompleted
        ..clear()
        ..addAll(_readCountMap(cloudStats['dailyCompleted']));
      _dailyFocusSeconds
        ..clear()
        ..addAll(_readCountMap(cloudStats['dailyFocusSeconds']));
      _dailyFocusSessions
        ..clear()
        ..addAll(_readCountMap(cloudStats['dailyFocusSessions']));
    }

    _persistTasks();
    _persistStats();
    notifyListeners();
  }

  /// Wipes local tasks and stats, e.g. when a different account signs in and
  /// the cloud profile is empty or unreachable.
  void resetForNewOwner() {
    _tasks.clear();
    _dailyCompleted.clear();
    _dailyFocusSeconds.clear();
    _dailyFocusSessions.clear();
    _persistTasks();
    _persistStats();
    notifyListeners();
  }

  // ---- Mutations ----------------------------------------------------------

  void _sortTasks() {
    _tasks.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      if (!a.isCompleted) {
        final aCreated = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final bCreated = b.createdAt?.millisecondsSinceEpoch ?? 0;
        return bCreated.compareTo(aCreated);
      }
      final aDone = a.completedAt?.millisecondsSinceEpoch ?? 0;
      final bDone = b.completedAt?.millisecondsSinceEpoch ?? 0;
      return bDone.compareTo(aDone);
    });
  }

  String _newId() {
    final now = _clock().microsecondsSinceEpoch.toRadixString(36);
    final salt = _random.nextInt(1 << 30).toRadixString(36);
    return 't_${now}_$salt';
  }

  MentoTask? addTask({
    required String title,
    required int durationMinutes,
    DateTime? dueAt,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return null;
    final safeMinutes = durationMinutes.clamp(1, 600);
    final task = MentoTask(
      id: _newId(),
      title: cleanTitle.length > 140 ? cleanTitle.substring(0, 140) : cleanTitle,
      durationMinutes: safeMinutes,
      createdAt: _clock(),
      dueAt: dueAt,
    );
    _tasks.add(task);
    _sortTasks();
    _persistTasks();
    _cloud.markTasksDirty();
    notifyListeners();
    return task;
  }

  void updateTask(
    String id, {
    String? title,
    int? durationMinutes,
    DateTime? dueAt,
    bool clearDueDate = false,
  }) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index < 0) return;
    final current = _tasks[index];
    final cleanTitle = title?.trim();
    _tasks[index] = current.copyWith(
      title: (cleanTitle == null || cleanTitle.isEmpty)
          ? current.title
          : (cleanTitle.length > 140 ? cleanTitle.substring(0, 140) : cleanTitle),
      durationMinutes: durationMinutes?.clamp(1, 600),
      dueAt: clearDueDate ? null : dueAt,
      clearDueAt: clearDueDate,
    );
    _sortTasks();
    _persistTasks();
    _cloud.markTasksDirty();
    notifyListeners();
  }

  void deleteTask(String id) {
    final before = _tasks.length;
    _tasks.removeWhere((t) => t.id == id);
    if (_tasks.length == before) return;
    _persistTasks();
    _cloud.markTasksDirty();
    notifyListeners();
  }

  /// Toggles completion and updates the per-day completion counts.
  /// Returns the new completion state, or null if the task was not found.
  bool? toggleComplete(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index < 0) return null;
    final current = _tasks[index];
    final now = _clock();
    final today = dayKey(now);
    final nextCompleted = !current.isCompleted;

    _tasks[index] = nextCompleted
        ? current.copyWith(isCompleted: true, completedAt: now)
        : current.copyWith(
            isCompleted: false,
            completedAt: null,
            clearCompletedAt: true,
          );

    final todayCount = _dailyCompleted[today] ?? 0;
    final updatedCount =
        nextCompleted ? todayCount + 1 : (todayCount - 1).clamp(0, 1 << 31);
    if (updatedCount <= 0) {
      _dailyCompleted.remove(today);
    } else {
      _dailyCompleted[today] = updatedCount;
    }

    _sortTasks();
    _persistTasks();
    _persistStats();
    _cloud.markTasksDirty();
    _cloud.markStatsDirty();
    notifyListeners();

    if (nextCompleted) {
      onTaskCompleted?.call();
    }
    return nextCompleted;
  }

  /// Adds focused seconds to today's stats; completed sessions also count as
  /// daily activity for the streak.
  void recordFocusSession(int focusedSeconds, {required bool completed}) {
    if (focusedSeconds <= 0 && !completed) return;
    final today = dayKey(_clock());
    if (focusedSeconds > 0) {
      _dailyFocusSeconds[today] =
          (_dailyFocusSeconds[today] ?? 0) + focusedSeconds;
    }
    if (completed) {
      _dailyFocusSessions[today] = (_dailyFocusSessions[today] ?? 0) + 1;
    }
    _persistStats();
    _cloud.markStatsDirty();
    notifyListeners();
  }

  // ---- Demo seed (only when explicitly enabled by dart-define) ------------

  void _seedDemo() {
    final now = _clock();
    final today = _dayStart(now);
    final yesterday = _addDays(today, -1);

    MentoTask demo(
      String id,
      String title,
      int minutes, {
      required bool done,
      int createdDaysAgo = 0,
      DateTime? dueAt,
    }) {
      final created = _addDays(today, -createdDaysAgo).add(const Duration(hours: 9));
      return MentoTask(
        id: id,
        title: title,
        durationMinutes: minutes,
        isCompleted: done,
        createdAt: created,
        completedAt: done ? created.add(Duration(minutes: minutes)) : null,
        dueAt: dueAt,
      );
    }

    _tasks.addAll(<MentoTask>[
      demo('demo_1', 'UI Architecture Redesign', 50, done: true, dueAt: today),
      demo('demo_2', 'Algorithm Study Block', 45, done: false, dueAt: today),
      demo('demo_3', 'Database Schema Review', 25, done: false, dueAt: today),
      demo('demo_4', 'Read Chapter 4: Graph Theory', 30, done: true, createdDaysAgo: 1),
      demo('demo_5', 'Write Weekly Retro Notes', 20, done: true, createdDaysAgo: 1),
    ]);

    // Seven-day activity so the streak badge shows 7 days in previews.
    _dailyCompleted.clear();
    final completedPerDay = <int>[2, 1, 3, 2, 1, 2, 3];
    for (var i = 0; i < completedPerDay.length; i++) {
      _dailyCompleted[dayKey(_addDays(yesterday, -i))] = completedPerDay[i];
    }
    _dailyFocusSeconds.clear();
    final focusMinutes = <int>[38, 30, 35, 42, 32, 50, 36];
    for (var i = 0; i < focusMinutes.length; i++) {
      _dailyFocusSeconds[dayKey(_addDays(yesterday, -i))] = focusMinutes[i] * 60;
    }
    _dailyFocusSessions.clear();
    for (var i = 0; i < 4; i++) {
      _dailyFocusSessions[dayKey(_addDays(yesterday, -i))] = 1;
    }
    _store.writeString(demoSeededKey, '1');
    _persistTasks();
    _persistStats();
  }
}
