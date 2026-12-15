import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../controllers/settings_controller.dart';
import '../controllers/shield_controller.dart';
import '../controllers/tasks_controller.dart';
import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/allowed_apps_sheet.dart';
import '../widgets/common.dart';
import '../widgets/hourglass_shield_logo.dart';
import '../widgets/setting_tiles.dart';
import 'settings_screen.dart';

/// Shield tab: live enforcement status, weekly focus chart, permission
/// checklist, allowed apps and the two focus-tool switches.
class ShieldScreen extends StatefulWidget {
  const ShieldScreen({super.key, this.animate = true});

  /// Disables the pulsing ring for screenshots/tests.
  final bool animate;

  @override
  State<ShieldScreen> createState() => _ShieldScreenState();
}

class _ShieldScreenState extends State<ShieldScreen>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulse;
  String? _busyPermission;
  bool _refreshing = false;
  bool _didInitialRefresh = false;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2800),
      )..repeat();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_didInitialRefresh) {
        _didInitialRefresh = true;
        unawaitedRefresh();
      }
    });
  }

  Future<void> unawaitedRefresh() async {
    final shield = context.read<ShieldController>();
    await shield.refreshPermissions();
    if (!mounted) return;
    await shield.loadInstalledApps();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await unawaitedRefresh();
    if (!mounted) return;
    setState(() => _refreshing = false);
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  Future<void> _openPermission(String type) async {
    if (_busyPermission != null) return;
    setState(() => _busyPermission = type);
    final shield = context.read<ShieldController>();
    await shield.openPermissionSettings(type);
    if (!mounted) return;
    setState(() => _busyPermission = null);
  }

  Future<void> _requestNotifications() async {
    if (_busyPermission != null) return;
    setState(() => _busyPermission = 'notifications');
    final shield = context.read<ShieldController>();
    await shield.requestNotificationPermission();
    await shield.refreshPermissions();
    if (!mounted) return;
    setState(() => _busyPermission = null);
  }

  static String _friendlyPackage(String packageName) {
    final parts = packageName.split('.');
    final tail = parts.isEmpty ? '' : parts.last;
    if (tail.isEmpty) return packageName;
    return tail[0].toUpperCase() + tail.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final focus = context.watch<FocusController>();
    final tasks = context.watch<TasksController>();
    final shield = context.watch<ShieldController>();
    final settings = context.watch<SettingsController>();

    final onBreak = focus.isOnBreak;
    final sessionLive = focus.isSessionActive;
    final blocked = focus.blockedCount;

    final String statusTitle;
    final String statusSubtitle;
    final Color statusColor;
    if (onBreak) {
      statusTitle = s.t('shield.onBreak');
      statusSubtitle = s.t('shield.breakSubtitle');
      statusColor = p.amber;
    } else if (sessionLive) {
      statusTitle = s.t('shield.active');
      statusSubtitle = blocked == 0
          ? s.t('shield.activeSubtitleNone')
          : blocked == 1
              ? s.t('shield.activeSubtitleOne')
              : s.t('shield.activeSubtitle', args: <String, Object>{'count': blocked});
      statusColor = focus.lockActive ? p.emerald : p.amber;
    } else {
      statusTitle = s.t('shield.inactive');
      statusSubtitle = s.t('shield.inactiveSubtitle');
      statusColor = p.textSecondary;
    }
    // When a session is live but the timer runs without Focus Lock, be honest
    // that nothing is being blocked yet.
    final enforcementOn = sessionLive && focus.lockActive && !onBreak;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      child: ContentWidth(
        maxWidth: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // ---- Header ------------------------------------------------
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    s.t('shield.title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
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
            const SizedBox(height: 6),
            // ---- Big emblem + status -----------------------------------
            MentoCard(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
              radius: 26,
              highlight: enforcementOn,
              child: Column(
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _pulse ?? kAlwaysCompleteAnimation,
                    builder: (context, child) {
                      return SizedBox(
                        width: 204,
                        height: 204,
                        child: CustomPaint(
                          painter: ShieldRingPainter(
                            progress: sessionLive ? focus.progress : null,
                            active: enforcementOn,
                            onBreak: onBreak,
                            palette: p,
                            pulse: _pulse?.value ?? 0.0,
                          ),
                          child: Center(child: child),
                        ),
                      );
                    },
                    child: const HourglassShieldLogo(size: 122),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    statusTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    statusSubtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                  if (sessionLive && focus.endAt != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      '${s.t(onBreak ? 'focus.breakEndsIn' : 'focus.focusEndsIn')}: '
                      '${FocusMathCompact.label(onBreak ? focus.breakRemaining : focus.remaining)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: focus.progress.clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: p.border,
                          color: onBreak ? p.amber : AppColors.electricCyan,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.t(
                        'focus.endsInLabel',
                        args: <String, Object>{
                          'time': formatEndMoment(
                            focus.endAt!,
                            arabic: s.isArabic,
                            now: DateTime.now(),
                          ),
                        },
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: p.textMuted,
                      ),
                    ),
                  ],
                  if (focus.lastBlockedPackage != null &&
                      enforcementOn) ...<Widget>[
                    const SizedBox(height: 10),
                    MentoPill(
                      label:
                          '${s.t('shield.recentBlocks')}: ${_friendlyPackage(focus.lastBlockedPackage!)}',
                      icon: Icons.block_rounded,
                      color: p.crimson,
                      dense: true,
                    ),
                  ],
                  if (!shield.isAndroid) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      s.t('shield.androidOnly'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // ---- Weekly focus chart -----------------------------------
            MentoCard(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.bar_chart_rounded, size: 20, color: p.cyan),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t('shield.weeklyFocus'),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        tasks.weekFocusSeconds <= 0
                            ? s.t('shield.weeklyNone')
                            : s.t(
                                'shield.weeklyHours',
                                args: <String, Object>{
                                  'hours': tasks.formattedWeeklyHours,
                                },
                              ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: p.amber,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  WeeklyFocusBars(
                    values: tasks.weekFocusSecondsByDay,
                    labels: <String>[
                      s.t('shield.dayMon'),
                      s.t('shield.dayTue'),
                      s.t('shield.dayWed'),
                      s.t('shield.dayThu'),
                      s.t('shield.dayFri'),
                      s.t('shield.daySat'),
                      s.t('shield.daySun'),
                    ],
                    todayIndex: DateTime.now().weekday - 1,
                  ),
                  if (tasks.weekFocusSeconds <= 0) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      s.t('shield.noStatsYet'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // ---- Setup checklist / permissions -------------------------
            MentoCard(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SectionHeader(
                    icon: Icons.fact_check_outlined,
                    title: s.t('shield.setupTitle'),
                    subtitle: shield.isAndroid
                        ? (shield.coreGranted
                            ? s.t('shield.setupReady')
                            : s.t('shield.setupNeedCore'))
                        : s.t('shield.androidOnly'),
                    trailing: IconButton(
                      tooltip: s.t('shield.refresh'),
                      onPressed: _refreshing ? null : _refresh,
                      icon: _refreshing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.refresh_rounded, color: p.textSecondary),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (!shield.isAndroid)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        s.t('shield.enforcementOff'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.textMuted,
                        ),
                      ),
                    )
                  else ...<Widget>[
                    PermissionTile(
                      icon: Icons.query_stats_rounded,
                      title: s.t('shield.usageAccess'),
                      description: s.t('shield.usageAccessDesc'),
                      granted: shield.permissions.usageStats,
                      grantedLabel: s.t('shield.granted'),
                      notGrantedLabel: s.t('shield.notGranted'),
                      actionLabel: s.t('shield.openSettings'),
                      busy: _busyPermission == 'usage',
                      onAction: () => _openPermission('usage'),
                    ),
                    PermissionTile(
                      icon: Icons.layers_outlined,
                      title: s.t('shield.overlay'),
                      description: s.t('shield.overlayDesc'),
                      granted: shield.permissions.overlay,
                      grantedLabel: s.t('shield.granted'),
                      notGrantedLabel: s.t('shield.notGranted'),
                      actionLabel: s.t('shield.openSettings'),
                      busy: _busyPermission == 'overlay',
                      onAction: () => _openPermission('overlay'),
                    ),
                    PermissionTile(
                      icon: Icons.notifications_active_outlined,
                      title: s.t('shield.notifications'),
                      description: s.t('shield.notificationsDesc'),
                      granted: shield.permissions.notifications,
                      grantedLabel: s.t('shield.granted'),
                      notGrantedLabel: s.t('shield.notGranted'),
                      actionLabel: s.t('shield.allowNotifications'),
                      busy: _busyPermission == 'notifications',
                      onAction: _requestNotifications,
                    ),
                    PermissionTile(
                      icon: Icons.bolt_rounded,
                      title: s.t('shield.accessibility'),
                      description: s.t('shield.accessibilityDesc'),
                      granted: shield.permissions.accessibility,
                      grantedLabel: s.t('shield.granted'),
                      notGrantedLabel: s.t('shield.notGranted'),
                      optional: true,
                      optionalLabel: s.t('shield.optional'),
                      actionLabel: s.t('shield.openSettings'),
                      busy: _busyPermission == 'accessibility',
                      onAction: () => _openPermission('accessibility'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // ---- Allowed apps -----------------------------------------
            // Only editable before locking; frozen while a session runs.
            MentoCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: AllowedAppsLauncher(canEdit: !sessionLive),
            ),
            const SizedBox(height: 14),
            // ---- Focus tools: two switch rows --------------------------
            MentoCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 6, bottom: 2),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.tune_rounded, size: 19, color: p.cyan),
                        const SizedBox(width: 8),
                        Text(
                          s.t('shield.toolsTitle'),
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  SwitchSettingTile(
                    icon: Icons.shield_rounded,
                    title: s.t('shield.focusLockToggle'),
                    subtitle: s.t('shield.focusLockToggleDesc'),
                    value: settings.focusLockEnabled,
                    onChanged: (value) async {
                      await settings.setFocusLockEnabled(value);
                      if (!context.mounted) return;
                      final ctrl = context.read<FocusController>();
                      if (ctrl.isIdle) {
                        ctrl.applyDefaults(
                          focusMinutes: settings.defaultFocusMinutes,
                          breakMinutes: settings.defaultBreakMinutes,
                          focusLockEnabled: value,
                          updateSelected: false,
                        );
                      }
                    },
                  ),
                  Divider(height: 12, color: p.border),
                  SwitchSettingTile(
                    icon: Icons.picture_in_picture_alt_rounded,
                    title: s.t('shield.pillToggle'),
                    subtitle: s.t('shield.pillToggleDesc'),
                    value: settings.minimizeToPill,
                    iconColor: p.amber,
                    onChanged: settings.setMinimizeToPill,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact duration label for the shield card.
class FocusMathCompact {
  FocusMathCompact._();

  static String label(Duration remaining) {
    final safe = remaining.isNegative ? Duration.zero : remaining;
    if (safe.inDays > 0) {
      final hours = safe.inHours % 24;
      return '${safe.inDays}d ${hours}h';
    }
    final h = safe.inHours;
    final m = safe.inMinutes % 60;
    final sec = safe.inSeconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    if (h > 0) return '${two(h)}:${two(m)}:${two(sec)}';
    return '${two(m)}:${two(sec)}';
  }
}

/// Seven-column bar chart for the weekly focus minutes (Monday → Sunday).
class WeeklyFocusBars extends StatelessWidget {
  const WeeklyFocusBars({
    super.key,
    required this.values,
    required this.labels,
    required this.todayIndex,
    this.maxBarHeight = 104,
  });

  /// Focus seconds per day, Monday first.
  final List<int> values;
  final List<String> labels;
  final int todayIndex;
  final double maxBarHeight;

  static String valueLabel(int seconds) {
    final minutes = (seconds / 60).round();
    if (minutes <= 0) return '';
    if (minutes < 60) return '${minutes}m';
    final hours = minutes / 60;
    final text = hours >= 10 ? hours.toStringAsFixed(0) : hours.toStringAsFixed(1);
    return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}h';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final count = math.max(values.length, labels.length);
    var maxSeconds = 0;
    for (final v in values) {
      if (v > maxSeconds) maxSeconds = v;
    }
    var peakIndex = -1;
    if (maxSeconds > 0) {
      peakIndex = values.indexOf(maxSeconds);
    }

    return SizedBox(
      // Room for the value label (16), gaps (12) and the weekday label with a
      // little slack for taller line metrics / translated labels.
      height: maxBarHeight + 46,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (var i = 0; i < count; i++)
            Expanded(
              child: _BarColumn(
                value: i < values.length ? values[i] : 0,
                label: i < labels.length ? labels[i] : '',
                maxSeconds: maxSeconds,
                isPeak: i == peakIndex,
                isToday: i == todayIndex,
                maxBarHeight: maxBarHeight,
                palette: p,
                labelStyle: theme.textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _BarColumn extends StatelessWidget {
  const _BarColumn({
    required this.value,
    required this.label,
    required this.maxSeconds,
    required this.isPeak,
    required this.isToday,
    required this.maxBarHeight,
    required this.palette,
    required this.labelStyle,
  });

  final int value;
  final String label;
  final int maxSeconds;
  final bool isPeak;
  final bool isToday;
  final double maxBarHeight;
  final MentoPalette palette;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final hasValue = value > 0 && maxSeconds > 0;
    return Semantics(
      label: '$label ${WeeklyFocusBars.valueLabel(value)}'.trim(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: 16,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hasValue ? WeeklyFocusBars.valueLabel(value) : '',
                textDirection: TextDirection.ltr,
                style: labelStyle?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isPeak ? p.amber : p.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // Flexible lets the bar area absorb any leftover height difference
          // (e.g. larger text scale) instead of overflowing the column.
          Flexible(
            child: LayoutBuilder(
            builder: (context, constraints) {
              final ratio = hasValue ? value / maxSeconds : 0.0;
              final ceiling = math.min(maxBarHeight, constraints.maxHeight);
              final height = !hasValue
                  ? 6.0
                  : (10 + (maxBarHeight - 10) * ratio).clamp(10.0, ceiling);
              return Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  width: 15,
                  height: height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: hasValue ? null : p.border.withValues(alpha: p.isDark ? 0.85 : 1),
                    gradient: hasValue
                        ? LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: isPeak
                                ? const <Color>[
                                    AppColors.amberDeep,
                                    AppColors.amber,
                                    Color(0xFFFDE047),
                                  ]
                                : <Color>[
                                    p.primary,
                                    p.primaryBright,
                                    p.cyan,
                                  ],
                          )
                        : null,
                    boxShadow: hasValue
                        ? <BoxShadow>[
                            BoxShadow(
                              color: (isPeak ? AppColors.amber : AppColors.royalBlueBright)
                                  .withValues(alpha: p.isDark ? 0.32 : 0.18),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                ),
              );
            },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            textDirection: TextDirection.ltr,
            style: labelStyle?.copyWith(
              fontSize: 11.5,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
              color: isToday ? p.cyan : p.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints the decorative ring around the Hourglass Shield emblem: a dotted
/// outer orbit, a gradient progress arc, and pulse ripples while the shield
/// is actively enforcing.
class ShieldRingPainter extends CustomPainter {
  const ShieldRingPainter({
    required this.progress,
    required this.active,
    required this.onBreak,
    required this.palette,
    this.pulse = 0,
  });

  /// 0..1 session progress, or null when idle.
  final double? progress;
  final bool active;
  final bool onBreak;
  final MentoPalette palette;

  /// 0..1 animation phase driving the ripple rings.
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 100.0, side / 100.0);

    const center = Offset(50, 50);
    final p = palette;
    final ringRect = Rect.fromCircle(center: center, radius: 43.5);
    final accent = onBreak ? AppColors.amber : (active ? AppColors.electricCyan : AppColors.royalBlueBright);

    // ---- Soft outer glow ------------------------------------------------
    canvas.drawCircle(
      center,
      44,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            accent.withValues(alpha: 0.0),
            accent.withValues(alpha: active ? 0.26 : 0.14),
            accent.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.62, 0.84, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: 50)),
    );

    // ---- Pulse ripples while enforcing ----------------------------------
    if (active && pulse > 0) {
      for (var i = 0; i < 2; i++) {
        final phase = (pulse + i * 0.5) % 1.0;
        final radius = 43.5 + phase * 7.5;
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 - phase * 0.9
            ..color = accent.withValues(alpha: (1 - phase) * 0.5),
        );
      }
    }

    // ---- Dotted outer orbit ---------------------------------------------
    const dotCount = 48;
    for (var i = 0; i < dotCount; i++) {
      final a = (i / dotCount) * math.pi * 2 - math.pi / 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final isCardinal = i % 12 == 0;
      canvas.drawCircle(
        center + dir * 49.2,
        isCardinal ? 0.85 : 0.45,
        Paint()
          ..color = (isCardinal ? accent : p.borderStrong)
              .withValues(alpha: isCardinal ? 0.9 : 0.7),
      );
    }

    // ---- Track ----------------------------------------------------------
    canvas.drawCircle(
      center,
      43.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = p.isDark ? const Color(0xFF182238) : const Color(0xFFE2E8F0),
    );

    // ---- Gradient arc ---------------------------------------------------
    const cyan = AppColors.electricCyan;
    const blue = AppColors.royalBlue;
    const blueBright = AppColors.royalBlueBright;
    const amber = AppColors.amber;
    const yellow = Color(0xFFFDE047);

    if (progress == null || progress! <= 0.001) {
      // Idle / fresh session: show the full brand ring softly.
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: <Color>[cyan, blueBright, blue, amber, yellow, cyan],
          stops: <double>[0.0, 0.28, 0.52, 0.72, 0.86, 1.0],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(ringRect);
      canvas.drawArc(ringRect, 0, math.pi * 2, false, paint);
    } else {
      final sweep = progress!.clamp(0.0, 1.0) * math.pi * 2;
      final colors = onBreak
          ? const <Color>[yellow, amber, AppColors.amberDeep, amber]
          : const <Color>[cyan, blueBright, blue, amber, yellow];
      final head = math.max(sweep / (math.pi * 2), 0.02);
      final stops = <double>[0.0, head * 0.3, head * 0.6, head * 0.85, head];
      if (head < 1.0) {
        stops.add(1.0);
        colors.add(onBreak ? AppColors.amberDeep : amber);
      }
      if (active) {
        canvas.drawArc(
          ringRect,
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.4
            ..strokeCap = StrokeCap.round
            ..color = accent.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
        );
      }
      canvas.drawArc(
        ringRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: math.pi * 2,
            colors: colors,
            stops: stops,
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(ringRect),
      );
      if (active) {
        final headAngle = -math.pi / 2 + sweep;
        final dot = center + Offset(math.cos(headAngle), math.sin(headAngle)) * 43.5;
        canvas.drawCircle(dot, 4.0, Paint()..color = yellow.withValues(alpha: 0.4));
        canvas.drawCircle(dot, 1.9, Paint()..color = yellow);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ShieldRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.active != active ||
        oldDelegate.onBreak != onBreak ||
        oldDelegate.pulse != pulse ||
        oldDelegate.palette != palette;
  }
}
