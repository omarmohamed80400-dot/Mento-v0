import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../controllers/settings_controller.dart';
import '../l10n/app_strings.dart';
import '../models/companion_state.dart';
import '../models/focus_math.dart';
import '../services/cloud_context.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/mento_companion.dart';
import '../widgets/mini_timer_pill.dart';
import 'focus_lock_screen.dart';
import 'focus_screen.dart';
import 'shield_screen.dart';
import 'tasks_screen.dart';

/// The signed-in app frame: Focus / Tasks / Shield tabs, the floating mini
/// timer pill, the Focus Lock presentation on native block events, and the
/// session-complete summary.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.initialIndex = 0,
    this.animate = true,
  });

  final int initialIndex;

  /// Set to false by static previews/screenshots to freeze animations.
  final bool animate;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _index;
  bool _lockRouteOpen = false;
  int _lastBlockSerial = -1;
  int _lastSummarySerial = -1;
  int _lastFailureSerial = -1;
  bool _summaryDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, 2);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Remember the current serials so pre-existing state (e.g. a restored
      // session) does not immediately open the lock screen or summary.
      final focus = context.read<FocusController>();
      _lastBlockSerial = focus.blockEventSerial;
      _lastSummarySerial = focus.summary?.serial ?? 0;
      _lastFailureSerial = context.read<CloudContext>().failureSerial;
    });
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
    final focus = context.read<FocusController>();
    // A block event that arrived while the lock was already showing should
    // re-present the lock screen.
    if (_index != 0 && focus.blockEventSerial != _lastBlockSerial) {
      _lastBlockSerial = focus.blockEventSerial;
    }
  }

  Future<void> _presentLock(String? packageName) async {
    if (_lockRouteOpen || !mounted) return;
    final focus = context.read<FocusController>();
    if (!focus.isSessionActive) return;
    _lockRouteOpen = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FocusLockScreen(
          packageName: packageName,
          animate: widget.animate,
        ),
      ),
    );
    _lockRouteOpen = false;
  }

  Future<void> _presentSummary(CompletionSummary summary) async {
    if (_summaryDialogOpen || !mounted) return;
    _summaryDialogOpen = true;
    final s = context.strings;
    // The celebration burst itself is triggered by FocusController's
    // onSessionCompleted hook wired in main.dart.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final p = dialogContext.palette;
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          iconPadding: EdgeInsets.zero,
          titlePadding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          icon: MentoCompanion(
            mood: CompanionMood.celebrate,
            size: 120,
            celebrationSerial: 1,
            animate: widget.animate,
          ),
          title: Text(
            summary.completed
                ? s.t('focus.sessionCompleteTitle')
                : s.t('focus.sessionEndedTitle'),
            textAlign: TextAlign.center,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                summary.completed
                    ? s.t('focus.sessionCompleteBody')
                    : s.t('focus.sessionEndedBody'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: p.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              WirePillRow(
                pills: <Widget>[
                  MentoPill(
                    label: s.t(
                      'focus.focusedFor',
                      args: <String, Object>{
                        'duration': FocusMath.compact(summary.focused),
                      },
                    ),
                    icon: Icons.hourglass_bottom_rounded,
                    color: p.cyan,
                    dense: true,
                  ),
                  if (summary.blockedCount > 0)
                    MentoPill(
                      label: s.t(
                        'focus.blocksDuringSession',
                        args: <String, Object>{'count': summary.blockedCount},
                      ),
                      icon: Icons.block_rounded,
                      color: p.crimson,
                      dense: true,
                    ),
                ],
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size(180, 46),
              ),
              child: Text(s.t('common.done')),
            ),
          ],
        );
      },
    );
    _summaryDialogOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final settings = context.watch<SettingsController>();
    final focus = context.watch<FocusController>();

    // ---- React to native block events and session completions -----------
    final blockSerial = focus.blockEventSerial;
    if (_lastBlockSerial >= 0 && blockSerial != _lastBlockSerial) {
      _lastBlockSerial = blockSerial;
      final packageName = focus.lastBlockedPackage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _presentLock(packageName);
      });
    }

    final summarySerial = focus.summary?.serial ?? 0;
    if (_lastSummarySerial >= 0 && summarySerial != _lastSummarySerial) {
      _lastSummarySerial = summarySerial;
      final summary = focus.summary;
      if (summary != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _presentSummary(summary);
        });
      }
    }

    // One-time notice when a background cloud upload fails; local data is
    // kept and the queue retries automatically.
    final failureSerial = context.select<CloudContext, int>((c) => c.failureSerial);
    if (_lastFailureSerial >= 0 && failureSerial != _lastFailureSerial) {
      _lastFailureSerial = failureSerial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showMentoSnack(context, context.strings.t('settings.syncError'), error: true);
      });
    }

    final showPill = _index != 0 && focus.isSessionActive && settings.minimizeToPill;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: IndexedStack(
                index: _index,
                children: <Widget>[
                  FocusScreen(
                    onOpenShield: () => _select(2),
                    onSessionStarted: () {
                      if (context.read<SettingsController>().minimizeToPill) {
                        _select(1);
                      }
                    },
                  ),
                  TasksScreen(animateCompanion: widget.animate),
                  ShieldScreen(animate: widget.animate),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              ),
              child: showPill
                  ? Padding(
                      key: ValueKey<int>(_index),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: MiniTimerPill(onOpenFocus: () => _select(0)),
                    )
                  : const SizedBox(
                      key: ValueKey<String>('no-pill'),
                      width: double.infinity,
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _MentoNavBar(
        index: _index,
        onSelect: _select,
        labels: <String>[
          s.t('navFocus'),
          s.t('navTasks'),
          s.t('navShield'),
        ],
        palette: p,
      ),
    );
  }
}

/// Wrapping row used for summary pills inside dialogs.
class WirePillRow extends StatelessWidget {
  const WirePillRow({super.key, required this.pills});

  final List<Widget> pills;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: pills,
    );
  }
}

class _MentoNavBar extends StatelessWidget {
  const _MentoNavBar({
    required this.index,
    required this.onSelect,
    required this.labels,
    required this.palette,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final List<String> labels;
  final MentoPalette palette;

  static const List<IconData> _activeIcons = <IconData>[
    Icons.hourglass_bottom_rounded,
    Icons.task_alt_rounded,
    Icons.shield_rounded,
  ];

  static const List<IconData> _icons = <IconData>[
    Icons.hourglass_bottom_outlined,
    Icons.checklist_rounded,
    Icons.shield_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.navBackground,
        border: Border(top: BorderSide(color: p.border)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.35 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: <Widget>[
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: _NavItem(
                    label: labels[i],
                    icon: _activeIcons[i],
                    inactiveIcon: _icons[i],
                    selected: index == i,
                    palette: p,
                    labelStyle: theme.textTheme.labelSmall,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.inactiveIcon,
    required this.selected,
    required this.palette,
    required this.labelStyle,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData inactiveIcon;
  final bool selected;
  final MentoPalette palette;
  final TextStyle? labelStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final fg = selected ? p.primaryBright : p.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: p.primary.withValues(alpha: 0.12),
          highlightColor: p.primary.withValues(alpha: 0.06),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                width: 46,
                height: 30,
                decoration: BoxDecoration(
                  color: selected
                      ? p.primary.withValues(alpha: p.isDark ? 0.26 : 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(
                  selected ? icon : inactiveIcon,
                  size: 21,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle?.copyWith(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
