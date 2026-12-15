import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/tasks_controller.dart';
import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../models/task.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/companion_banner.dart';
import '../widgets/task_editor_sheet.dart';
import '../widgets/task_tile.dart';
import '../widgets/week_strip.dart';

/// Tasks tab: Smart Tasks header, companion, week strip, filters and the
/// task list with a blue add FAB.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.animateCompanion = true});

  final bool animateCompanion;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  TaskFilter _filter = TaskFilter.all;
  DateTime _selectedDay = _today();

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get _showingToday {
    final today = _today();
    return _selectedDay.year == today.year &&
        _selectedDay.month == today.month &&
        _selectedDay.day == today.day;
  }

  Future<void> _addTask() async {
    final controller = context.read<TasksController>();
    final s = context.strings;
    final saved = await showTaskEditorSheet(
      context,
      controller: controller,
      initialDueDate: _showingToday ? null : _selectedDay,
    );
    if (saved == true && mounted) {
      showMentoSnack(context, s.t('tasks.created'), success: true);
    }
  }

  Future<void> _editTask(MentoTask task) async {
    final controller = context.read<TasksController>();
    final s = context.strings;
    final saved = await showTaskEditorSheet(context, controller: controller, task: task);
    if (saved == true && mounted) {
      showMentoSnack(context, s.t('tasks.updated'), success: true);
    }
  }

  Future<void> _deleteTask(MentoTask task) async {
    final controller = context.read<TasksController>();
    final s = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final p = dialogContext.palette;
        return AlertDialog(
          icon: Icon(Icons.delete_outline_rounded, color: p.crimson, size: 30),
          title: Text(s.t('tasks.deleteTitle')),
          content: Text(s.t('tasks.deleteBody', args: <String, Object>{'title': task.title})),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.t('common.cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.crimson),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.t('common.delete')),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    controller.deleteTask(task.id);
    if (mounted) showMentoSnack(context, s.t('tasks.deleted'));
  }

  void _toggleTask(MentoTask task) {
    final controller = context.read<TasksController>();
    final s = context.strings;
    final nowDone = controller.toggleComplete(task.id);
    if (nowDone == null || !mounted) return;
    showMentoSnack(
      context,
      nowDone ? s.t('tasks.completedToast') : s.t('tasks.reopenedToast'),
      success: nowDone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final controller = context.watch<TasksController>();

    final today = _today();
    final selectedKey = dayKeyFor(_selectedDay);
    final markedDays = <String>{
      for (final task in controller.tasks)
        if (!task.isCompleted && task.dueAt != null) dayKeyFor(task.dueAt!),
    };

    final List<MentoTask> visible;
    if (_showingToday) {
      visible = controller.filtered(_filter);
    } else {
      visible = controller.tasks
          .where((t) => t.dueAt != null && dayKeyFor(t.dueAt!) == selectedKey)
          .toList(growable: false);
    }

    final dayLabels = <String>[
      s.t('shield.dayMon'),
      s.t('shield.dayTue'),
      s.t('shield.dayWed'),
      s.t('shield.dayThu'),
      s.t('shield.dayFri'),
      s.t('shield.daySat'),
      s.t('shield.daySun'),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: _addTask,
        tooltip: s.t('tasks.addTask'),
        backgroundColor: p.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: const CircleBorder(),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 150),
        child: ContentWidth(
          maxWidth: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- Header: Smart Tasks + "3 / 5 Done" pill ------------
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      s.t('tasks.title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MentoPill(
                    label: s.t(
                      'tasks.doneCount',
                      args: <String, Object>{
                        'done': controller.completedCount,
                        'total': controller.totalCount,
                      },
                    ),
                    icon: controller.allDone
                        ? Icons.verified_rounded
                        : Icons.donut_large_rounded,
                    color: controller.allDone ? p.emerald : p.cyan,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // ---- Companion ------------------------------------------
              CompanionBanner(animate: widget.animateCompanion),
              const SizedBox(height: 14),
              // ---- Week strip -----------------------------------------
              MentoCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                radius: 22,
                child: WeekStrip(
                  today: today,
                  selected: _selectedDay,
                  dayLabels: dayLabels,
                  markedDays: markedDays,
                  onSelect: (day) => setState(() {
                    _selectedDay = day;
                  }),
                ),
              ),
              const SizedBox(height: 14),
              // ---- Filter chips (or selected-day caption) -------------
              if (_showingToday)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final entry in <(TaskFilter, String)>[
                      (TaskFilter.all, s.t('tasks.filterAll')),
                      (TaskFilter.active, s.t('tasks.filterActive')),
                      (TaskFilter.today, s.t('tasks.filterToday')),
                      (TaskFilter.done, s.t('tasks.filterDone')),
                    ])
                      MentoChoiceChip(
                        label: entry.$2,
                        selected: _filter == entry.$1,
                        onTap: () => setState(() => _filter = entry.$1),
                      ),
                  ],
                )
              else
                Row(
                  children: <Widget>[
                    Icon(Icons.event_available_rounded, size: 17, color: p.cyan),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        formatShortDate(_selectedDay, arabic: s.isArabic),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: p.cyan,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _selectedDay = today;
                      }),
                      child: Text(s.t('common.today')),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              // ---- Task list ------------------------------------------
              if (visible.isEmpty)
                _buildEmpty(context, controller)
              else
                for (final task in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TaskTile(
                      key: ValueKey<String>(task.id),
                      task: task,
                      onToggle: () => _toggleTask(task),
                      onEdit: () => _editTask(task),
                      onDelete: () => _deleteTask(task),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, TasksController controller) {
    final s = context.strings;
    final hasAnyTasks = controller.totalCount > 0;
    final filteredByDay = !_showingToday;
    if (!hasAnyTasks) {
      return MentoEmptyState(
        icon: Icons.playlist_add_check_circle_outlined,
        title: s.t('tasks.emptyTitle'),
        body: s.t('tasks.emptyBody'),
        action: FilledButton.icon(
          onPressed: _addTask,
          style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: Text(s.t('tasks.addTask')),
        ),
      );
    }
    return MentoEmptyState(
      icon: filteredByDay
          ? Icons.event_available_outlined
          : Icons.check_circle_outline_rounded,
      title: controller.allDone && _showingToday
          ? s.t('tasks.noPendingTitle')
          : s.t('tasks.allDone'),
      body: s.t('tasks.emptyFiltered'),
      action: filteredByDay
          ? TextButton(
              onPressed: () => setState(() {
                _selectedDay = _today();
              }),
              child: Text(s.t('common.today')),
            )
          : null,
    );
  }
}
