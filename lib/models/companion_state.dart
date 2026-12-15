/// Emotional state that drives the Mento companion's pose and animation.
enum CompanionMood {
  /// Calm, breathing, blinking. No urgent work.
  idle,

  /// Task completed or focus session finished (short celebratory burst).
  celebrate,

  /// Pending tasks exist, some overdue or due today.
  overdue,

  /// A focus/break session is running; the shield is up.
  focus,
}

/// Why the companion is celebrating, so the caption can match the moment.
enum CelebrationKind { task, focus }

/// Immutable snapshot consumed by the companion widget and caption row.
class CompanionState {
  const CompanionState({
    this.mood = CompanionMood.idle,
    this.pendingCount = 0,
    this.overdueCount = 0,
    this.hasUrgentDeadline = false,
    this.celebration = CelebrationKind.task,
    this.celebrationSerial = 0,
  });

  final CompanionMood mood;
  final int pendingCount;
  final int overdueCount;
  final bool hasUrgentDeadline;
  final CelebrationKind celebration;

  /// Increments on every celebration so the widget can restart its burst even
  /// for two celebrations in a row.
  final int celebrationSerial;

  CompanionState copyWith({
    CompanionMood? mood,
    int? pendingCount,
    int? overdueCount,
    bool? hasUrgentDeadline,
    CelebrationKind? celebration,
    int? celebrationSerial,
  }) {
    return CompanionState(
      mood: mood ?? this.mood,
      pendingCount: pendingCount ?? this.pendingCount,
      overdueCount: overdueCount ?? this.overdueCount,
      hasUrgentDeadline: hasUrgentDeadline ?? this.hasUrgentDeadline,
      celebration: celebration ?? this.celebration,
      celebrationSerial: celebrationSerial ?? this.celebrationSerial,
    );
  }
}
