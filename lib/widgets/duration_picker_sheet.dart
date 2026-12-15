import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/focus_math.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Opens the focus-duration picker (1 minute → 6 months). Resolves to the
/// chosen duration in minutes, or null when dismissed.
Future<int?> showFocusDurationSheet(
  BuildContext context, {
  required int initialMinutes,
  String? title,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FocusDurationPickerSheet(
      initialMinutes: initialMinutes,
      title: title,
    ),
  );
}

class FocusDurationPickerSheet extends StatefulWidget {
  const FocusDurationPickerSheet({
    super.key,
    required this.initialMinutes,
    this.title,
  });

  final int initialMinutes;
  final String? title;

  @override
  State<FocusDurationPickerSheet> createState() =>
      _FocusDurationPickerSheetState();
}

class _FocusDurationPickerSheetState extends State<FocusDurationPickerSheet> {
  late int _total;

  @override
  void initState() {
    super.initState();
    _total = FocusMath.clampMinutes(widget.initialMinutes);
  }

  bool get _atMax => _total >= FocusMath.maxMinutes;

  void _add(int minutes) {
    setState(() {
      final next = _total + minutes;
      _total = next > FocusMath.maxMinutes ? FocusMath.maxMinutes : next;
    });
  }

  void _subtract(int minutes) {
    setState(() {
      final next = _total - minutes;
      _total = next < 1 ? 1 : next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final parts = FocusMath.split(_total);
    final maxed = _atMax;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.title ?? s.t('focus.durationTitle'),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            s.t('focus.durationSubtitle'),
            style: theme.textTheme.bodySmall?.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 16),
          // ---- Selected duration summary -------------------------------
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: p.isDark ? const Color(0xFF101A30) : p.cardHigh,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: p.cyan.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  FocusMath.shortLabel(_total),
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: p.cyan,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('focus.maxDuration'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // ---- Steppers --------------------------------------------------
          _StepperRow(
            label: s.t('focus.months'),
            value: parts.months,
            canIncrease: !maxed,
            canDecrease: parts.months > 0,
            onIncrease: () => _add(43200),
            onDecrease: () => _subtract(43200),
          ),
          _StepperRow(
            label: s.t('focus.days'),
            value: parts.days,
            canIncrease: !maxed,
            canDecrease: parts.days > 0,
            onIncrease: () => _add(1440),
            onDecrease: () => _subtract(1440),
          ),
          _StepperRow(
            label: s.t('focus.hours'),
            value: parts.hours,
            canIncrease: !maxed,
            canDecrease: parts.hours > 0,
            onIncrease: () => _add(60),
            onDecrease: () => _subtract(60),
          ),
          _StepperRow(
            label: s.t('focus.minutes'),
            value: parts.minutes,
            canIncrease: !maxed,
            canDecrease: _total > 1,
            onIncrease: () => _add(1),
            onDecrease: () => _subtract(1),
          ),
          const SizedBox(height: 14),
          Text(
            s.t('focus.quickPresets'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: p.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final minutes in FocusMath.presetMinutes)
                MentoChoiceChip(
                  label: FocusMath.shortLabel(minutes),
                  selected: _total == minutes,
                  onTap: () => setState(() => _total = minutes),
                ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_total),
            icon: const Icon(Icons.check_rounded, size: 20),
            label: Text(s.t('focus.setDuration')),
          ),
        ],
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.canIncrease,
    required this.canDecrease,
    required this.onIncrease,
    required this.onDecrease,
  });

  final String label;
  final int value;
  final bool canIncrease;
  final bool canDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _RoundStepButton(
            icon: Icons.remove_rounded,
            tooltip: '-$label',
            enabled: canDecrease,
            onTap: onDecrease,
            color: p.cardHigh,
            foreground: p.textPrimary,
            border: p.border,
          ),
          SizedBox(
            width: 56,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
          _RoundStepButton(
            icon: Icons.add_rounded,
            tooltip: '+$label',
            enabled: canIncrease,
            onTap: onIncrease,
            color: p.primarySoft,
            foreground: p.cyan,
            border: p.cyan.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }
}

class _RoundStepButton extends StatelessWidget {
  const _RoundStepButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    required this.color,
    required this.foreground,
    required this.border,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final Color color;
  final Color foreground;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Material(
          color: color,
          shape: CircleBorder(side: BorderSide(color: border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: 42,
              height: 42,
              child: Icon(icon, size: 22, color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
