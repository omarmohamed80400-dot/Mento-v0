import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../l10n/app_strings.dart';
import '../services/calculus_emergency_exit.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Opens the Calculus Emergency Exit. Resolves to true when the user solved
/// the equation and the session was ended early.
Future<bool?> showEmergencyExitSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const EmergencyExitSheet(),
  );
}

class EmergencyExitSheet extends StatefulWidget {
  const EmergencyExitSheet({super.key});

  @override
  State<EmergencyExitSheet> createState() => _EmergencyExitSheetState();
}

class _EmergencyExitSheetState extends State<EmergencyExitSheet> {
  String? _selected;
  bool _submitting = false;
  EmergencyResult? _lastWrong;
  Timer? _ticker;
  int _lastCooldownSecond = -1;

  @override
  void initState() {
    super.initState();
    // The controller has no timer while cooling down, so this sheet ticks to
    // refresh the countdown and re-enable the options when it expires.
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final focus = context.read<FocusController>();
      final remainingMs = focus.cooldownRemaining.inMilliseconds;
      if (remainingMs <= 0 && _lastWrong != null && _selected == null) {
        // Cooldown just finished: the controller already generated the next,
        // harder question, so clear the feedback panel.
        setState(() => _lastWrong = null);
      }
      if (remainingMs != _lastCooldownSecond) {
        _lastCooldownSecond = remainingMs;
        if (_lastWrong != null) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final s = context.strings;
    final focus = context.read<FocusController>();
    if (focus.isEmergencyLocked) return;
    final answer = _selected;
    if (answer == null) {
      showMentoSnack(context, s.t('emergency.answerFirst'));
      return;
    }
    setState(() => _submitting = true);
    final result = await focus.submitEmergencyAnswer(answer);
    if (!mounted) return;
    switch (result.outcome) {
      case EmergencyOutcome.correct:
        Navigator.of(context).pop(true);
      case EmergencyOutcome.wrong:
        setState(() {
          _submitting = false;
          _lastWrong = result;
          _selected = null;
          _lastCooldownSecond = -1;
        });
      case EmergencyOutcome.cooldown:
        setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final focus = context.watch<FocusController>();
    final question = focus.emergencyQuestion;
    final locked = focus.isEmergencyLocked;
    // Round up so the countdown starts at the full penalty (15s, not 14s).
    final cooldownSeconds = (focus.cooldownRemaining.inMilliseconds / 1000).ceil();
    final wrong = _lastWrong;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                MentoIconBadge(
                  icon: Icons.functions_rounded,
                  color: p.amber,
                  size: 42,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        s.t('emergency.title'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.t('emergency.warning'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.amber,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              s.t('emergency.subtitle'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: p.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            // ---- Equation card -------------------------------------------
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: p.isDark ? const Color(0xFF101A30) : p.cardHigh,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: p.cyan.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        s.t('emergency.prompt').toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: p.cyan,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _DifficultyDots(level: question.level, color: p.amber),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      question.prompt,
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 30,
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.t('emergency.chooseAnswer'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: p.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            // ---- Options -------------------------------------------------
            LayoutBuilder(
              builder: (context, constraints) {
                final twoColumns = constraints.maxWidth >= 300;
                final width = twoColumns
                    ? (constraints.maxWidth - 10) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    for (final option in question.options)
                      SizedBox(
                        width: width,
                        child: _OptionButton(
                          label: option,
                          selected: _selected == option,
                          enabled: !locked && !_submitting,
                          showWrong:
                              wrong != null && wrong.correctAnswer == option,
                          showCorrect: wrong != null &&
                              wrong.correctAnswer == option,
                          onTap: () => setState(() => _selected = option),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (wrong != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.dangerSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: p.crimson.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.error_outline_rounded,
                            size: 18, color: p.crimson),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            locked
                                ? s.t(
                                    'emergency.cooldownBody',
                                    args: <String, Object>{
                                      'seconds': cooldownSeconds.clamp(1, 999),
                                    },
                                  )
                                : wrong.cooldownSeconds > 0
                                    ? s.t(
                                        'emergency.wrong',
                                        args: <String, Object>{
                                          'penalty': EmergencyExitPolicy
                                              .cooldownSecondsFor(
                                                  focus.wrongAnswers),
                                        },
                                      )
                                    : s.t('emergency.wrongMax'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (wrong.explanation != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        '${s.t('emergency.explanation')}: ${wrong.explanation}',
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (focus.wrongAnswers > 0) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                s.t(
                  'emergency.attempts',
                  args: <String, Object>{'count': focus.wrongAnswers},
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.textMuted,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: locked || _submitting ? null : _submit,
              icon: locked
                  ? const Icon(Icons.timer_outlined, size: 19)
                  : const Icon(Icons.lock_open_rounded, size: 19),
              label: Text(
                locked
                    ? s.t(
                        'emergency.locked',
                        args: <String, Object>{
                          'seconds': cooldownSeconds.clamp(1, 999),
                        },
                      )
                    : s.t('emergency.continue'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DifficultyDots extends StatelessWidget {
  const _DifficultyDots({required this.level, required this.color});

  final int level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i <= EmergencyExitPolicy.maxLevel; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 3),
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= level ? color : p.borderStrong,
              ),
            ),
          ),
      ],
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.showWrong,
    required this.showCorrect,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final bool showWrong;
  final bool showCorrect;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final Color border;
    final Color fill;
    final Color text;
    if (showWrong) {
      border = p.emerald;
      fill = p.successSoft;
      text = p.emerald;
    } else if (selected) {
      border = p.cyan;
      fill = p.primarySoft;
      text = p.textPrimary;
    } else {
      border = p.border;
      fill = p.cardHigh;
      text = p.textPrimary;
    }

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled || showWrong ? 1 : 0.55,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border, width: selected || showWrong ? 1.6 : 1),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    label,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 19,
                      color: text,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  if (showWrong) ...<Widget>[
                    const SizedBox(width: 6),
                    Icon(Icons.check_circle_rounded, size: 17, color: p.emerald),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
