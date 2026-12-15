import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/companion_controller.dart';
import '../l10n/app_strings.dart';
import '../models/companion_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'mento_companion.dart';

/// Card pairing the Mento companion with a caption that matches its mood.
/// Placed on the Tasks screen and inside Focus Lock.
class CompanionBanner extends StatelessWidget {
  const CompanionBanner({
    super.key,
    this.animate = true,
    this.compact = false,
    this.onTap,
  });

  final bool animate;
  final bool compact;
  final VoidCallback? onTap;

  static String captionFor(AppStrings s, CompanionState state) {
    switch (state.mood) {
      case CompanionMood.idle:
        return s.t('companion.idle');
      case CompanionMood.celebrate:
        return state.celebration == CelebrationKind.focus
            ? s.t('companion.celebrateFocus')
            : s.t('companion.celebrate');
      case CompanionMood.focus:
        return s.t('companion.focus');
      case CompanionMood.overdue:
        if (state.overdueCount > 1) {
          return s.t(
            'companion.overdueUrgent',
            args: <String, Object>{'count': state.overdueCount},
          );
        }
        if (state.overdueCount == 1) return s.t('companion.overdueOne');
        return state.pendingCount == 1
            ? s.t('companion.overdueOne')
            : s.t('companion.overdueMany',
                args: <String, Object>{'count': state.pendingCount});
    }
  }

  static Color accentFor(CompanionMood mood, MentoPalette p) {
    switch (mood) {
      case CompanionMood.idle:
        return p.cyan;
      case CompanionMood.celebrate:
        return p.emerald;
      case CompanionMood.overdue:
        return p.amber;
      case CompanionMood.focus:
        return p.primaryBright;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final s = context.strings;
    final companion = context.watch<CompanionController>();
    final state = companion.state;
    final accent = accentFor(state.mood, p);
    final caption = captionFor(s, state);
    final size = compact ? 92.0 : 112.0;

    return MentoCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
      radius: 24,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          MentoCompanion(
            mood: state.mood,
            size: size,
            overdueCount: state.mood == CompanionMood.overdue
                ? state.overdueCount
                : 0,
            celebrationSerial: state.celebrationSerial,
            animate: animate,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.6),
                            blurRadius: 7,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _moodLabel(s, state),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    caption,
                    key: ValueKey<String>(caption),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: compact ? 14 : 15,
                      height: 1.32,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (!compact && state.pendingCount > 0) ...<Widget>[
                  const SizedBox(height: 8),
                  MentoPill(
                    label: s.t(
                      'tasks.pendingBadge',
                      args: <String, Object>{'count': state.pendingCount},
                    ),
                    icon: Icons.pending_actions_rounded,
                    color: state.mood == CompanionMood.overdue
                        ? p.amber
                        : p.cyan,
                    dense: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _moodLabel(AppStrings s, CompanionState state) {
    switch (state.mood) {
      case CompanionMood.focus:
        return s.t('companion.focus').toUpperCase();
      case CompanionMood.celebrate:
        return state.celebration == CelebrationKind.focus
            ? s.t('focus.sessionCompleteTitle').toUpperCase()
            : s.t('tasks.taskCompleted').toUpperCase();
      case CompanionMood.overdue:
        return s.t('tasks.overdue').toUpperCase();
      case CompanionMood.idle:
        return s.t('appName').toUpperCase();
    }
  }
}
