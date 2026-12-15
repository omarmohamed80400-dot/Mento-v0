import 'package:intl/intl.dart';

/// Locale-aware short date such as `Mon, Dec 15` / `إثن، 15 ديسمبر`.
///
/// Falls back to a plain English pattern if date symbols for the locale have
/// not been initialised (for example in a unit test that never called
/// `initializeDateFormatting`).
String formatShortDate(DateTime date, {required bool arabic}) {
  final pattern = arabic ? 'EEE، d MMM' : 'EEE, MMM d';
  if (arabic) {
    try {
      return DateFormat(pattern, 'ar').format(date);
    } catch (_) {
      // Fall through to the locale-independent pattern.
    }
  }
  try {
    return DateFormat(pattern, arabic ? 'en' : null).format(date);
  } catch (_) {
    return DateFormat('MMM d').format(date);
  }
}

/// 24-hour wall clock time such as `14:05`, independent of locale digits.
String formatClock(DateTime d) {
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// When a session ends: just the time if it ends today, otherwise the short
/// date plus the time.
String formatEndMoment(
  DateTime end, {
  required bool arabic,
  required DateTime now,
}) {
  final sameDay =
      end.year == now.year && end.month == now.month && end.day == now.day;
  if (sameDay) return formatClock(end);
  return '${formatShortDate(end, arabic: arabic)} · ${formatClock(end)}';
}

/// Day key helper mirroring `TasksController.dayKey` without importing it.
String dayKeyFor(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}
