import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../controllers/shield_controller.dart';
import '../controllers/tasks_controller.dart';
import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../models/focus_math.dart';
import '../theme/app_theme.dart';
import '../widgets/allowed_apps_sheet.dart';
import '../widgets/common.dart';
import '../widgets/duration_picker_sheet.dart';
import '../widgets/emergency_exit_sheet.dart';
import '../widgets/focus_dial.dart';
import '../widgets/hourglass_shield_logo.dart';
import '../widgets/setting_tiles.dart';
import 'settings_screen.dart';

/// Focus tab: brand header, the big circular timer, Focus Lock toggle, the
/// allowed-apps launcher, break mode and the Calculus Emergency Exit.
class FocusScreen extends StatelessWidget {
  const FocusScreen({
    super.key,
    this.onOpenShield,
    this.onSessionStarted,
  });

  /// Switches the bottom navigation to the Shield tab.
  final VoidCallback? onOpenShield;

  /// Called after a session starts successfully; the shell minimizes to the
  /// Tasks tab when the mini-pill preference is on.
  final VoidCallback? onSessionStarted;

  Future<void> _changeDuration(BuildContext context) async {
    final focus = context.read<FocusController>();
    final s = context.strings;
    final picked = await showFocusDurationSheet(
      context,
      initialMinutes: focus.selectedMinutes,
    );
    if (picked == null || !context.mounted) return;
    focus.setSelectedMinutes(picked);
    showMentoSnack(
      context,
      s.t(
        'focus.durationUpdated',
        args: <String, Object>{'duration': FocusMath.shortLabel(picked)},
      ),
      success: true,
    );
  }

  Future<void> _start(BuildContext context) async {
    final focus = context.read<FocusController>();
    final shield = context.read<ShieldController>();
    final s = context.strings;

    if (focus.lockEnabled && shield.isAndroid && !shield.coreGranted) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final p = dialogContext.palette;
          return AlertDialog(
            icon: Icon(Icons.shield_outlined, color: p.amber, size: 30),
            title: Text(s.t('focus.permissionsNeededTitle')),
            content: Text(s.t('focus.permissionsNeededBody')),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(s.t('focus.startAnyway')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(s.t('focus.grantPermissions')),
              ),
            ],
          );
        },
      );
      if (choice == null) return;
      if (choice) {
        onOpenShield?.call();
        return;
      }
    }

    final result = await focus.start();
    if (!context.mounted) return;
    if (!result.started) return;
    onSessionStarted?.call();
    if (focus.lockEnabled && !result.lockActive) {
      showMentoSnack(context, s.t('focus.lockUnavailable'), error: true);
    }
  }

  Future<void> _openEmergencyExit(BuildContext context) async {
    final s = context.strings;
    final exited = await showEmergencyExitSheet(context);
    if (exited == true && context.mounted) {
      showMentoSnack(context, s.t('emergency.exitSuccess'), success: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final focus = context.watch<FocusController>();
    final tasks = context.watch<TasksController>();
    final shield = context.watch<ShieldController>();

    final idle = focus.isIdle;
    final onBreak = focus.isOnBreak;
    final timeText = idle
        ? FocusMath.countdown(Duration(minutes: focus.selectedMinutes))
        : FocusMath.countdown(onBreak ? focus.breakRemaining : focus.remaining);
    final label = onBreak ? s.t('focus.shortBreak') : s.t('focus.deepFocus');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      child: ContentWidth(
        maxWidth: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // ---- Header: logo + wordmark + streak + settings -----------
            Row(
              children: <Widget>[
                const HourglassShieldLogo(size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.t('appName'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                MentoPill(
                  label: s.t(
                    'focus.streakDays',
                    args: <String, Object>{'days': tasks.currentStreak},
                  ),
                  icon: Icons.local_fire_department_rounded,
                  color: p.amber,
                  filled: true,
                ),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: s.t('settings.title'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                  icon: Icon(Icons.settings_outlined, color: p.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // ---- Timer dial -------------------------------------------
            LayoutBuilder(
              builder: (context, constraints) {
                final diameter = math.min(constraints.maxWidth, 310.0);
                return Center(
                  child: GestureDetector(
                    onTap: idle ? () => _changeDuration(context) : null,
                    behavior: HitTestBehavior.opaque,
                    child: FocusDial(
                      timeText: timeText,
                      label: label,
                      progress: idle ? 0 : focus.progress,
                      active: !idle,
                      onBreak: onBreak,
                      diameter: diameter,
                      semanticLabel: '$label $timeText',
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            // ---- Duration / status row --------------------------------
            if (idle)
              Center(
                child: TextButton.icon(
                  onPressed: () => _changeDuration(context),
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: Text(
                    FocusMath.shortLabel(focus.selectedMinutes),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              )
            else
              _SessionStatus(focus: focus),
            const SizedBox(height: 8),
            // ---- Focus Lock card ---------------------------------------
            MentoCard(
              padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
              child: SwitchSettingTile(
                icon: focus.lockEnabled
                    ? Icons.shield_rounded
                    : Icons.shield_outlined,
                iconColor: focus.lockEnabled ? p.cyan : p.textMuted,
                title: s.t('focus.focusLock'),
                subtitle: focus.lockEnabled
                    ? s.t('focus.focusLockDesc')
                    : s.t('focus.focusLockOffHint'),
                value: focus.lockEnabled,
                enabled: idle,
                onChanged: focus.setLockEnabled,
              ),
            ),
            if (idle &&
                focus.lockEnabled &&
                shield.isAndroid &&
                !shield.coreGranted) ...<Widget>[
              const SizedBox(height: 10),
              _PermissionHint(onOpenShield: onOpenShield),
            ],
            const SizedBox(height: 14),
            // ---- Primary action ----------------------------------------
            if (idle)
              FilledButton.icon(
                onPressed: focus.isStarting ? null : () => _start(context),
                icon: focus.isStarting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 24),
                label: Text(s.t('focus.startFocus')),
              )
            else if (onBreak) ...<Widget>[
              FilledButton.icon(
                onPressed: () => focus.resumeFromBreak(),
                icon: const Icon(Icons.play_arrow_rounded, size: 24),
                label: Text(s.t('focus.resumeFocus')),
              ),
            ] else ...<Widget>[
              OutlinedButton.icon(
                onPressed: focus.canTakeBreak ? () => focus.startBreak() : null,
                icon: const Icon(Icons.local_cafe_outlined, size: 20),
                label: Text(
                  '${s.t('focus.takeBreak')} · ${focus.breakMinutes}${s.t('common.minutesShort')}',
                ),
              ),
            ],
            if (!idle) ...<Widget>[
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: () => _openEmergencyExit(context),
                  style: TextButton.styleFrom(foregroundColor: p.amber),
                  icon: const Icon(Icons.functions_rounded, size: 18),
                  label: Text(s.t('emergency.exitButton')),
                ),
              ),
            ],
            const SizedBox(height: 16),
            // ---- Allowed apps ------------------------------------------
            // Editable only before locking; during a session the tiles stay
            // available to open whitelisted apps but the list is frozen.
            MentoCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: AllowedAppsLauncher(canEdit: idle),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live shield status under the dial: whether blocking is active, when the
/// session ends, and who is allowed through.
class _SessionStatus extends StatelessWidget {
  const _SessionStatus({required this.focus});

  final FocusController focus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final onBreak = focus.isOnBreak;
    final shieldOn = focus.lockActive && !onBreak;
    final pillColor = onBreak
        ? p.amber
        : (shieldOn ? p.emerald : p.textSecondary);
    final pillLabel = onBreak
        ? s.t('focus.breakActive')
        : (shieldOn ? s.t('focus.shieldOn') : s.t('focus.timerOnly'));

    var endsLine = '';
    if (onBreak && focus.breakUntil != null) {
      endsLine = s.t(
        'focus.breakEndsIn',
        args: <String, Object>{
          'time': formatClock(focus.breakUntil!),
        },
      );
    } else if (focus.endAt != null) {
      endsLine = s.t(
        'focus.endsInLabel',
        args: <String, Object>{
          'time': formatEndMoment(
            focus.endAt!,
            arabic: s.isArabic,
            now: DateTime.now(),
          ),
        },
      );
    }

    return Column(
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: <Widget>[
            MentoPill(
              label: pillLabel,
              icon: onBreak
                  ? Icons.free_breakfast_outlined
                  : (shieldOn
                      ? Icons.verified_user_rounded
                      : Icons.timer_outlined),
              color: pillColor,
              dense: true,
            ),
            if (endsLine.isNotEmpty)
              Text(
                endsLine,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p.textSecondary,
                  fontSize: 12,
                ),
              ),
            if (focus.blockedCount > 0)
              MentoPill(
                label: s.t(
                  'shield.totalBlocks',
                  args: <String, Object>{'count': focus.blockedCount},
                ),
                icon: Icons.block_rounded,
                color: p.crimson,
                dense: true,
              ),
          ],
        ),
        if (onBreak) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            s.t('focus.breakShieldPaused'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: p.amber),
          ),
        ],
      ],
    );
  }
}

class _PermissionHint extends StatelessWidget {
  const _PermissionHint({this.onOpenShield});

  final VoidCallback? onOpenShield;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: p.warningSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.amber.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.warning_amber_rounded, size: 19, color: p.amber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.t('shield.setupNeedCore'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: p.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: onOpenShield,
            child: Text(s.t('focus.grantPermissions')),
          ),
        ],
      ),
    );
  }
}
