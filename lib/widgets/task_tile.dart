import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../models/focus_math.dart';
import '../models/task.dart';
import '../theme/app_theme.dart';
import 'common.dart';

enum _TaskAction { edit, delete }

/// A Smart Task card: check circle, title, amber focus-length pill, optional
/// deadline chip, and an overflow menu with Edit / Delete.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final MentoTask task;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String _durationLabel(AppStrings s) {
    final mins = task.durationMinutes;
    if (mins < 60) return '$mins${s.t('common.minutesShort')}';
    if (mins < 1440) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0
          ? '$h${s.t('common.hoursShort')}'
          : '$h${s.t('common.hoursShort')} $m${s.t('common.minutesShort')}';
    }
    return FocusMath.shortLabel(mins);
  }

  String? _dueLabel(BuildContext context, AppStrings s) {
    final due = task.dueAt;
    if (due == null) return null;
    if (task.isCompleted) {
      return formatShortDate(due, arabic: s.isArabic);
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    final diff = dueDay.difference(today).inDays;
    if (diff < 0) return s.t('tasks.overdue');
    if (diff == 0) return s.t('tasks.dueToday');
    if (diff == 1) return s.t('tasks.dueTomorrow');
    return formatShortDate(due, arabic: s.isArabic);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final s = context.strings;
    final due = _dueLabel(context, s);
    final overdue = task.isOverdue;
    final dueColor = overdue
        ? p.crimson
        : (due == s.t('tasks.dueToday') ? p.amber : p.textMuted);

    return MentoCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      radius: 20,
      highlight: overdue,
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Semantics(
            button: true,
            checked: task.isCompleted,
            label: task.isCompleted
                ? s.t('tasks.markUndone')
                : s.t('tasks.markDone'),
            child: InkResponse(
              onTap: onToggle,
              radius: 24,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: task.isCompleted
                        ? p.emerald
                        : Colors.transparent,
                    border: Border.all(
                      color: task.isCompleted
                          ? p.emerald
                          : (overdue
                              ? p.crimson.withValues(alpha: 0.75)
                              : p.borderStrong),
                      width: 2,
                    ),
                    boxShadow: task.isCompleted
                        ? <BoxShadow>[
                            BoxShadow(
                              color: p.emerald.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 200),
                    scale: task.isCompleted ? 1 : 0.2,
                    child: Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: task.isCompleted
                          ? Colors.white
                          : Colors.transparent,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: task.isCompleted ? p.textMuted : p.textPrimary,
                    decoration: task.isCompleted
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    decorationColor: p.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    MentoPill(
                      label: _durationLabel(s),
                      icon: Icons.schedule_rounded,
                      color: p.amber,
                      dense: true,
                    ),
                    if (due != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            overdue
                                ? Icons.warning_amber_rounded
                                : Icons.event_rounded,
                            size: 14,
                            color: dueColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            due,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: dueColor,
                              fontWeight: overdue
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<_TaskAction>(
            tooltip: s.t('common.more'),
            padding: const EdgeInsets.all(4),
            color: p.cardHigh,
            icon: Icon(Icons.more_vert_rounded, color: p.textMuted, size: 22),
            onSelected: (action) {
              switch (action) {
                case _TaskAction.edit:
                  onEdit();
                case _TaskAction.delete:
                  onDelete();
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<_TaskAction>>[
              PopupMenuItem<_TaskAction>(
                value: _TaskAction.edit,
                child: Row(
                  children: <Widget>[
                    Icon(Icons.edit_outlined, size: 18, color: p.cyan),
                    const SizedBox(width: 10),
                    Text(s.t('common.edit')),
                  ],
                ),
              ),
              PopupMenuItem<_TaskAction>(
                value: _TaskAction.delete,
                child: Row(
                  children: <Widget>[
                    Icon(Icons.delete_outline_rounded,
                        size: 18, color: p.crimson),
                    const SizedBox(width: 10),
                    Text(
                      s.t('common.delete'),
                      style: TextStyle(color: p.crimson),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
