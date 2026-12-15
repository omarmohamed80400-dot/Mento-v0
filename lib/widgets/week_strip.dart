import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Monday–Sunday strip shown above the task list. The selected day is filled
/// in royal blue; today gets a cyan ring when it is not selected; days passed
/// in [markedDays] show a small amber dot for pending tasks.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.today,
    required this.selected,
    required this.dayLabels,
    required this.onSelect,
    this.markedDays = const <String>{},
  });

  final DateTime today;
  final DateTime selected;

  /// Seven short weekday labels, Monday first.
  final List<String> dayLabels;

  final ValueChanged<DateTime> onSelect;

  /// Day keys (`yyyy-MM-dd`, see `TasksController.dayKey`) that should show a
  /// dot.
  final Set<String> markedDays;

  static DateTime mondayOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  static String keyFor(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final monday = mondayOf(today);
    final days = List<DateTime>.generate(
      7,
      (i) => DateTime(monday.year, monday.month, monday.day + i),
    );
    final todayKey = keyFor(today);
    final selectedKey = keyFor(selected);

    return Row(
      children: <Widget>[
        for (var i = 0; i < days.length; i++)
          Expanded(
            child: _DayCell(
              date: days[i],
              label: i < dayLabels.length ? dayLabels[i] : '',
              isToday: keyFor(days[i]) == todayKey,
              isSelected: keyFor(days[i]) == selectedKey,
              hasMarker: markedDays.contains(keyFor(days[i])),
              palette: p,
              onTap: () => onSelect(days[i]),
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.label,
    required this.isToday,
    required this.isSelected,
    required this.hasMarker,
    required this.palette,
    required this.onTap,
  });

  final DateTime date;
  final String label;
  final bool isToday;
  final bool isSelected;
  final bool hasMarker;
  final MentoPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final theme = Theme.of(context);
    final selectedText = Colors.white;
    final textColor = isSelected
        ? selectedText
        : (isToday ? p.cyan : p.textSecondary);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '$label ${date.day}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? p.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected
                      ? p.primaryBright
                      : (isToday
                          ? p.cyan.withValues(alpha: 0.65)
                          : p.border.withValues(alpha: p.isDark ? 0.85 : 1.0)),
                ),
                boxShadow: isSelected
                    ? <BoxShadow>[
                        BoxShadow(
                          color: p.primary.withValues(alpha: 0.35),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: textColor.withValues(alpha: isSelected ? 0.9 : 1),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${date.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isSelected ? selectedText : p.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: hasMarker ? 5 : 4,
                    height: hasMarker ? 5 : 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasMarker
                          ? (isSelected
                              ? Colors.white
                              : p.amber)
                          : Colors.transparent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
