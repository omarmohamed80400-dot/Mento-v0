import 'package:material_ui/material_ui.dart';

/// Pure helpers for focus durations and timer formatting.
///
/// Kept free of Flutter state so they are trivial to unit-test.
class FocusMath {
  FocusMath._();

  /// Maximum focus duration: 6 months (26 weeks).
  static const Duration maxDuration = Duration(days: 182);
  static const int maxMinutes = 182 * 24 * 60; // 262,080

  static const List<int> presetMinutes = <int>[
    1,
    15,
    25,
    45,
    60,
    90,
    120,
    480, // 8h
    4320, // 3 days
    43200, // 1 month
    262080, // 6 months
  ];

  static int clampMinutes(int minutes) => minutes.clamp(1, maxMinutes);

  static Duration fromMinutes(int minutes) =>
      Duration(minutes: clampMinutes(minutes));

  static int toMinutes(Duration duration) {
    final minutes = (duration.inSeconds / 60).ceil();
    return clampMinutes(minutes < 1 ? 1 : minutes);
  }

  /// Human-friendly duration such as `25m`, `8h`, `3d`, `1mo`, `6mo`.
  static String shortLabel(int minutes) {
    if (minutes < 60) return '${minutes}m';
    if (minutes < 1440) {
      final hours = minutes ~/ 60;
      final rest = minutes % 60;
      return rest == 0 ? '${hours}h' : '${hours}h ${rest}m';
    }
    if (minutes < 43200) {
      final days = minutes ~/ 1440;
      final restHours = (minutes % 1440) ~/ 60;
      return restHours == 0 ? '${days}d' : '${days}d ${restHours}h';
    }
    final months = (minutes / 43200).floor();
    final restDays = ((minutes % 43200) / 1440).round();
    if (restDays == 0) return '${months}mo';
    return '${months}mo ${restDays}d';
  }

  /// Splits a large duration into ordered components for the duration editor.
  static DurationParts split(int totalMinutes) {
    final clamped = clampMinutes(totalMinutes);
    final months = clamped ~/ 43200;
    final days = (clamped % 43200) ~/ 1440;
    final hours = (clamped % 1440) ~/ 60;
    final minutes = clamped % 60;
    return DurationParts(
      months: months,
      days: days,
      hours: hours,
      minutes: minutes,
    );
  }

  static int combine(DurationParts parts) {
    final total = parts.months * 43200 +
        parts.days * 1440 +
        parts.hours * 60 +
        parts.minutes;
    return clampMinutes(total <= 0 ? 1 : total);
  }

  /// Countdown text. Months never show here: the longest countdown is rendered
  /// as days so it remains readable at a glance.
  static String countdown(Duration remaining) {
    final safe = remaining.isNegative ? Duration.zero : remaining;
    final days = safe.inDays;
    final hours = safe.inHours % 24;
    final minutes = safe.inMinutes % 60;
    final seconds = safe.inSeconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    if (days > 0) return '${days}d ${two(hours)}:${two(minutes)}:${two(seconds)}';
    if (safe.inHours > 0) return '${two(safe.inHours)}:${two(minutes)}:${two(seconds)}';
    return '${two(minutes)}:${two(seconds)}';
  }

  /// Compact label for the floating pill, e.g. `2d 4h`, `4h 05m`, `24:10`.
  static String compact(Duration remaining) {
    final safe = remaining.isNegative ? Duration.zero : remaining;
    if (safe.inDays > 0) {
      final hours = safe.inHours % 24;
      return '${safe.inDays}d ${hours}h';
    }
    if (safe.inHours > 0) {
      final minutes = safe.inMinutes % 60;
      return '${safe.inHours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return countdown(safe);
  }

  /// Parses flexible user input like `45`, `45m`, `2h`, `3d`, `1mo`, `1mo 2d`.
  static int? parseDuration(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.isEmpty) return null;
    final bare = int.tryParse(text);
    if (bare != null) return bare > 0 ? clampMinutes(bare) : null;
    // Longest unit spellings first, and no partial-unit matches (`mins` must
    // not be read as `m` followed by leftover `ins`).
    final pattern = RegExp(
      r'(\d+)\s*(months?|mo|days?|d|hours?|h|minutes?|mins?|min|m)(?![a-z])',
    );
    final matches = pattern.allMatches(text).toList();
    if (matches.isEmpty) return null;
    // Reject strings with unparsed numbers or units like `2x` or `5 minutes foo`.
    final leftover = text.replaceAll(pattern, '').replaceAll(',', ' ').trim();
    if (RegExp(r'[0-9a-z]').hasMatch(leftover)) return null;

    int total = 0;
    for (final m in matches) {
      final amount = int.tryParse(m.group(1) ?? '');
      final unit = m.group(2) ?? '';
      if (amount == null) return null;
      if (unit.startsWith('mo')) {
        total += amount * 43200;
      } else if (unit.startsWith('d')) {
        total += amount * 1440;
      } else if (unit.startsWith('h')) {
        total += amount * 60;
      } else {
        total += amount;
      }
    }
    return total > 0 ? clampMinutes(total) : null;
  }
}

/// Broken-down duration used by the custom duration editor.
@immutable
class DurationParts {
  const DurationParts({
    this.months = 0,
    this.days = 0,
    this.hours = 0,
    this.minutes = 25,
  });

  final int months;
  final int days;
  final int hours;
  final int minutes;

  DurationParts copyWith({int? months, int? days, int? hours, int? minutes}) {
    return DurationParts(
      months: months ?? this.months,
      days: days ?? this.days,
      hours: hours ?? this.hours,
      minutes: minutes ?? this.minutes,
    );
  }
}
