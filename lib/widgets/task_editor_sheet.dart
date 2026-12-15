import 'package:material_ui/material_ui.dart';

import '../controllers/tasks_controller.dart';
import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../models/task.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Opens the add/edit task bottom sheet. Returns true when the task was saved.
Future<bool?> showTaskEditorSheet(
  BuildContext context, {
  required TasksController controller,
  MentoTask? task,
  DateTime? initialDueDate,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _TaskEditorSheet(
      controller: controller,
      task: task,
      initialDueDate: initialDueDate,
    ),
  );
}

class _TaskEditorSheet extends StatefulWidget {
  const _TaskEditorSheet({
    required this.controller,
    this.task,
    this.initialDueDate,
  });

  final TasksController controller;
  final MentoTask? task;
  final DateTime? initialDueDate;

  @override
  State<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<_TaskEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _duration;
  DateTime? _dueAt;
  String? _titleError;
  String? _durationError;
  bool _saving = false;

  bool get _isEditing => widget.task != null;

  static const List<int> _quickDurations = <int>[15, 25, 45, 60];

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.task?.title ?? '');
    _duration = TextEditingController(
      text: '${widget.task?.durationMinutes ?? 25}',
    );
    final initial = widget.initialDueDate;
    _dueAt = widget.task?.dueAt ??
        (initial == null
            ? null
            : DateTime(initial.year, initial.month, initial.day, 23, 59));
  }

  @override
  void dispose() {
    _title.dispose();
    _duration.dispose();
    super.dispose();
  }

  static DateTime _endOfDay(DateTime day) =>
      DateTime(day.year, day.month, day.day, 23, 59);

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool get _isDueToday {
    final due = _dueAt;
    if (due == null) return false;
    final t = _today;
    return due.year == t.year && due.month == t.month && due.day == t.day;
  }

  Future<void> _pickDate() async {
    final now = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (!mounted || picked == null) return;
    setState(() => _dueAt = _endOfDay(picked));
  }

  void _save() {
    if (_saving) return;
    final s = context.strings;
    final title = _title.text.trim();
    final minutes = int.tryParse(_duration.text.trim());
    setState(() {
      _titleError = title.isEmpty ? s.t('tasks.taskTitleRequired') : null;
      _durationError = (minutes == null || minutes < 1 || minutes > 600)
          ? s.t('tasks.durationInvalid')
          : null;
    });
    if (_titleError != null || _durationError != null) return;

    _saving = true;
    final task = widget.task;
    if (task == null) {
      widget.controller.addTask(
        title: title,
        durationMinutes: minutes!,
        dueAt: _dueAt,
      );
    } else {
      widget.controller.updateTask(
        task.id,
        title: title,
        durationMinutes: minutes,
        dueAt: _dueAt,
        clearDueDate: _dueAt == null,
      );
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final today = _today;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              _isEditing ? s.t('tasks.editTask') : s.t('tasks.newTask'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: !_isEditing,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 140,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
              decoration: InputDecoration(
                labelText: s.t('tasks.taskTitle'),
                hintText: s.t('tasks.taskTitleHint'),
                errorText: _titleError,
                counterText: '',
                prefixIcon: const Icon(Icons.task_alt_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _duration,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                if (_durationError != null) {
                  setState(() => _durationError = null);
                }
              },
              decoration: InputDecoration(
                labelText: s.t('tasks.duration'),
                hintText: s.t('tasks.durationHint'),
                errorText: _durationError,
                prefixIcon: const Icon(Icons.timer_outlined),
                suffixText: s.t('common.minutesShort'),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final minutes in _quickDurations)
                  MentoChoiceChip(
                    label: '${minutes}m',
                    selected: _duration.text.trim() == '$minutes',
                    onTap: () {
                      setState(() {
                        _duration.text = '$minutes';
                        _durationError = null;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Icon(Icons.event_outlined, size: 18, color: p.textSecondary),
                const SizedBox(width: 8),
                Text(s.t('tasks.dueDate'), style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                MentoChoiceChip(
                  label: s.t('tasks.noDueDate'),
                  selected: _dueAt == null,
                  onTap: () => setState(() => _dueAt = null),
                ),
                MentoChoiceChip(
                  label: s.t('common.today'),
                  selected: _isDueToday,
                  onTap: () => setState(() => _dueAt = _endOfDay(today)),
                ),
                MentoChoiceChip(
                  label: s.t('common.tomorrow'),
                  selected: _dueAt != null &&
                      _dueAt!.year == tomorrow.year &&
                      _dueAt!.month == tomorrow.month &&
                      _dueAt!.day == tomorrow.day,
                  onTap: () => setState(() => _dueAt = _endOfDay(tomorrow)),
                ),
                MentoChoiceChip(
                  label: _dueAt != null &&
                          !_isDueToday &&
                          !(_dueAt!.year == tomorrow.year &&
                              _dueAt!.month == tomorrow.month &&
                              _dueAt!.day == tomorrow.day)
                      ? formatShortDate(_dueAt!, arabic: s.isArabic)
                      : s.t('tasks.setDueDate'),
                  icon: Icons.calendar_month_rounded,
                  selected: _dueAt != null &&
                      !_isDueToday &&
                      !(_dueAt!.year == tomorrow.year &&
                          _dueAt!.month == tomorrow.month &&
                          _dueAt!.day == tomorrow.day),
                  onTap: _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(s.t('common.cancel')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(s.t('common.save')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

