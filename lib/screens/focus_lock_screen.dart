import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/companion_controller.dart';
import '../controllers/focus_controller.dart';
import '../l10n/app_strings.dart';
import '../l10n/date_format.dart';
import '../models/focus_math.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/allowed_apps_sheet.dart';
import '../widgets/common.dart';
import '../widgets/emergency_exit_sheet.dart';
import '../widgets/mento_companion.dart';

/// Full-screen Focus Lock presented when the native engine intercepts a
/// distracting app. Shows which app was blocked, the time left, the Mento
/// companion, whitelisted apps, and the Calculus Emergency Exit.
class FocusLockScreen extends StatefulWidget {
  const FocusLockScreen({
    super.key,
    this.packageName,
    this.animate = true,
  });

  /// Package that triggered the lock, when known.
  final String? packageName;
  final bool animate;

  @override
  State<FocusLockScreen> createState() => _FocusLockScreenState();
}

class _FocusLockScreenState extends State<FocusLockScreen>
    with SingleTickerProviderStateMixin {
  AnimationController? _pulse;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _pulse = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2400),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _pulse?.dispose();
    super.dispose();
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).maybePop();
  }

  Future<void> _emergencyExit() async {
    final s = context.strings;
    final exited = await showEmergencyExitSheet(context);
    if (!mounted) return;
    if (exited == true) {
      showMentoSnack(context, s.t('emergency.exitSuccess'), success: true);
      _close();
    }
  }

  static String friendlyAppName(String? packageName) {
    if (packageName == null || packageName.isEmpty) return '';
    final parts = packageName.split('.');
    final tail = parts.last;
    if (tail.isEmpty) return packageName;
    return tail[0].toUpperCase() + tail.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final focus = context.watch<FocusController>();
    final companion = context.watch<CompanionController>();
    final onBreak = focus.isOnBreak;
    final active = focus.isSessionActive && !onBreak;
    final blocked = widget.packageName ?? focus.lastBlockedPackage;
    final appName = friendlyAppName(blocked);
    final remaining = onBreak ? focus.breakRemaining : focus.remaining;
    final mood = companion.state.mood;

    // Session ended (completed natively or exited): leave the lock screen.
    if (focus.isIdle && !_closing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_closing) _close();
      });
    }

    final accent = onBreak ? p.amber : p.crimson;

    return Scaffold(
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: p.isDark
                      ? const <Color>[
                          Color(0xFF1B1226),
                          Color(0xFF0B1120),
                          Color(0xFF080D18),
                        ]
                      : const <Color>[
                          Color(0xFFFEF2F2),
                          Color(0xFFF8FAFC),
                        ],
                ),
              ),
            ),
          ),
          // Warm glow behind the shield mark.
          Positioned(
            top: -110,
            left: -90,
            right: -90,
            child: IgnorePointer(
              child: Container(
                height: 360,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: <Color>[
                      accent.withValues(alpha: p.isDark ? 0.30 : 0.18),
                      accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: ContentWidth(
                maxWidth: 520,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // ---- Status pill ------------------------------------
                    Center(
                      child: MentoPill(
                        label: s.t('appName').toUpperCase(),
                        icon: Icons.shield_rounded,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // ---- Pulsing blocked emblem -------------------------
                    Center(
                      child: SizedBox(
                        width: 196,
                        height: 196,
                        child: AnimatedBuilder(
                          animation: _pulse ?? kAlwaysCompleteAnimation,
                          builder: (context, child) {
                            return CustomPaint(
                              painter: _BlockedHaloPainter(
                                color: accent,
                                pulse: _pulse?.value ?? 0.0,
                                track: p.isDark
                                    ? const Color(0xFF2A1B33)
                                    : const Color(0xFFFEE2E2),
                              ),
                              child: child,
                            );
                          },
                          child: Center(
                            child: Container(
                              width: 112,
                              height: 112,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.isDark
                                    ? const Color(0xFF1C1430)
                                    : Colors.white,
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.65),
                                  width: 1.6,
                                ),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.35),
                                    blurRadius: 26,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: Icon(
                                onBreak
                                    ? Icons.free_breakfast_outlined
                                    : Icons.lock_rounded,
                                size: 52,
                                color: onBreak ? p.amber : p.primaryBright,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      onBreak
                          ? s.t('shield.onBreak')
                          : s.t('lock.title'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: onBreak ? p.amber : p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appName.isEmpty
                          ? s.t('lock.bodyGeneric')
                          : s.t(
                              'lock.body',
                              args: <String, Object>{'app': appName},
                            ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: p.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    // ---- Countdown card --------------------------------
                    MentoCard(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      radius: 24,
                      child: Column(
                        children: <Widget>[
                          Text(
                            onBreak
                                ? s.t('focus.breakEndsIn')
                                : s.t('focus.focusEndsIn'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: p.textMuted,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            FocusMath.compact(remaining),
                            textDirection: TextDirection.ltr,
                            style: theme.textTheme.headlineLarge?.copyWith(
                              fontSize: 40,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                              color: onBreak ? p.amber : p.cyan,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: focus.progress.clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: p.border,
                              color: onBreak
                                  ? p.amber
                                  : AppColors.electricCyan,
                            ),
                          ),
                          if (focus.endAt != null) ...<Widget>[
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
                          if (focus.blockedCount > 0) ...<Widget>[
                            const SizedBox(height: 10),
                            MentoPill(
                              label: s.t(
                                'shield.totalBlocks',
                                args: <String, Object>{
                                  'count': focus.blockedCount,
                                },
                              ),
                              icon: Icons.block_rounded,
                              color: p.crimson,
                              dense: true,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // ---- Companion -------------------------------------
                    MentoCard(
                      padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
                      radius: 24,
                      child: Row(
                        children: <Widget>[
                          MentoCompanion(
                            mood: mood,
                            size: 96,
                            overdueCount: 0,
                            animate: widget.animate,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  s.t('focus.companionFocusLabel').toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: p.cyan,
                                    letterSpacing: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.t(active
                                      ? 'companion.focus'
                                      : 'companion.idle'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 15,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // ---- Allowed apps ----------------------------------
                    // Read-only while locked: whitelisted apps can still be
                    // opened, but the list itself can only be changed before
                    // the session starts.
                    MentoCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: const AllowedAppsLauncher(canEdit: false),
                    ),
                    const SizedBox(height: 18),
                    // ---- Return to Mento ------------------------------
                    FilledButton.icon(
                      onPressed: _close,
                      icon: const Icon(Icons.hourglass_bottom_rounded, size: 20),
                      label: Text(s.t('lock.returnToTasks')),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        onPressed: _emergencyExit,
                        style: TextButton.styleFrom(
                          foregroundColor: p.amber,
                        ),
                        icon: const Icon(Icons.functions_rounded, size: 18),
                        label: Text(s.t('emergency.exitButton')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ring with outward pulse ripples behind the lock glyph.
class _BlockedHaloPainter extends CustomPainter {
  const _BlockedHaloPainter({
    required this.color,
    required this.pulse,
    required this.track,
  });

  final Color color;
  final double pulse;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final base = side * 0.36;

    // Dotted orbit
    const dots = 44;
    for (var i = 0; i < dots; i++) {
      final a = (i / dots) * math.pi * 2;
      final dir = Offset(math.cos(a), math.sin(a));
      final cardinal = i % 11 == 0;
      canvas.drawCircle(
        center + dir * (side * 0.49),
        cardinal ? 1.6 : 0.9,
        Paint()
          ..color = (cardinal ? color : track).withValues(alpha: cardinal ? 0.85 : 1),
      );
    }

    // Track ring
    canvas.drawCircle(
      center,
      base,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.028
        ..color = track,
    );

    // Pulse ripples
    for (var i = 0; i < 2; i++) {
      final phase = (pulse + i * 0.5) % 1.0;
      final radius = base + phase * side * 0.105;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (1 - phase) * side * 0.02
          ..color = color.withValues(alpha: (1 - phase) * 0.55),
      );
    }

    // Solid accent arc on the ring
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: base),
      -math.pi / 2,
      math.pi * 1.35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.028
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: <Color>[
            color,
            AppColors.amber,
            color.withValues(alpha: 0.4),
            color,
          ],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(Rect.fromCircle(center: center, radius: base)),
    );
  }

  @override
  bool shouldRepaint(covariant _BlockedHaloPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.pulse != pulse ||
        oldDelegate.track != track;
  }
}
