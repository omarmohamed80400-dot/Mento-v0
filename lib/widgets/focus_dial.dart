import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// The large circular focus timer: 60 tick marks, a glowing blue→amber
/// progress ring, and the countdown in Changa.
class FocusDial extends StatelessWidget {
  const FocusDial({
    super.key,
    required this.timeText,
    required this.label,
    this.progress = 0,
    this.active = false,
    this.onBreak = false,
    this.diameter = 300,
    this.labelColor,
    this.semanticLabel,
  });

  final String timeText;
  final String label;

  /// 0..1 elapsed fraction of the focus session.
  final double progress;

  /// True while a session is running (enables the glow, head dot and ticks).
  final bool active;

  /// True while on a break (amber ring and label).
  final bool onBreak;

  final double diameter;
  final Color? labelColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final stats = Theme.of(context).textTheme.labelSmall;
    final accentLabel = labelColor ??
        (onBreak ? p.amber : (active ? p.cyan : p.textSecondary));
    final textScaler = MediaQuery.textScalerOf(context);
    final timeStyle = GoogleFontsChanga.dialNumber(context, p.textPrimary);

    final dial = SizedBox(
      width: diameter,
      height: diameter,
      child: CustomPaint(
        painter: FocusDialPainter(
          progress: progress.clamp(0.0, 1.0),
          active: active,
          onBreak: onBreak,
          palette: p,
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(diameter * 0.21),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    timeText,
                    maxLines: 1,
                    textScaler: textScaler.clamp(maxScaleFactor: 1.2),
                    style: timeStyle.copyWith(
                      fontSize: diameter * 0.19,
                      color: active
                          ? (onBreak ? p.amber : p.textPrimary)
                          : p.textPrimary,
                    ),
                  ),
                  SizedBox(height: diameter * 0.018),
                  Text(
                    label,
                    maxLines: 1,
                    style: stats?.copyWith(
                      color: accentLabel,
                      fontSize: math.max(11.5, diameter * 0.042),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (semanticLabel == null) return dial;
    return Semantics(label: semanticLabel, child: dial);
  }
}

/// Changa helper shared by the dial (kept here so the dial file owns its
/// number style).
class GoogleFontsChanga {
  GoogleFontsChanga._();

  static TextStyle dialNumber(BuildContext context, Color color) {
    final base = Theme.of(context).textTheme.displayLarge ?? const TextStyle();
    return base.copyWith(
      color: color,
      fontWeight: FontWeight.w700,
      height: 1.0,
      letterSpacing: -0.5,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }
}

/// Paints the tick ring, track, progress arc, glow and head dot.
class FocusDialPainter extends CustomPainter {
  const FocusDialPainter({
    required this.progress,
    required this.active,
    required this.onBreak,
    required this.palette,
  });

  final double progress;
  final bool active;
  final bool onBreak;
  final MentoPalette palette;

  static const int tickCount = 60;
  static const double _ringRadius = 36.4;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 100.0, side / 100.0);

    const center = Offset(50, 50);
    final p = palette;
    final primary = onBreak ? p.amber : p.primary;
    final accent = onBreak ? p.amber : p.cyan;
    final colorSet = onBreak
        ? const <Color>[Color(0xFFFDE047), AppColors.amber, AppColors.amberDeep]
        : const <Color>[
            AppColors.electricCyan,
            AppColors.royalBlueBright,
            AppColors.royalBlue,
          ];

    // ---- Inner disc -----------------------------------------------------
    final discRadius = 29.6;
    final discRect = Rect.fromCircle(center: center, radius: discRadius);
    canvas.drawCircle(
      center,
      discRadius + 0.5,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            p.isDark ? const Color(0xFF19243D) : Colors.white,
            p.isDark ? const Color(0xFF111A2E) : const Color(0xFFF8FAFC),
          ],
          stops: const <double>[0.0, 1.0],
        ).createShader(discRect),
    );
    if (active) {
      canvas.drawCircle(
        center,
        discRadius,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              primary.withValues(alpha: p.isDark ? 0.30 : 0.18),
              primary.withValues(alpha: 0.0),
            ],
            stops: const <double>[0.0, 1.0],
          ).createShader(discRect),
      );
    }
    canvas.drawCircle(
      center,
      discRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.45
        ..color = p.border.withValues(alpha: p.isDark ? 0.9 : 1.0),
    );

    // ---- Tick marks -----------------------------------------------------
    final brightTicks = progress;
    for (var i = 0; i < tickCount; i++) {
      final isMajor = i % 5 == 0;
      final fraction = i / tickCount;
      final angle = -math.pi / 2 + fraction * math.pi * 2;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final outer = center + dir * 47.4;
      final inner = center + dir * (isMajor ? 43.2 : 44.8);

      Color tickColor;
      if (active && fraction <= brightTicks + 0.001) {
        tickColor = accent.withValues(alpha: 0.95);
      } else if (isMajor) {
        tickColor = active
            ? accent.withValues(alpha: 0.55)
            : p.cyan.withValues(alpha: p.isDark ? 0.55 : 0.7);
      } else {
        tickColor = p.borderStrong.withValues(alpha: p.isDark ? 0.85 : 0.9);
      }

      canvas.drawLine(
        inner,
        outer,
        Paint()
          ..strokeWidth = isMajor ? 1.25 : 0.8
          ..strokeCap = StrokeCap.round
          ..color = tickColor,
      );
    }

    // ---- Track ----------------------------------------------------------
    final ringRect = Rect.fromCircle(center: center, radius: _ringRadius);
    canvas.drawCircle(
      center,
      _ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.4
        ..color = p.isDark ? const Color(0xFF182238) : const Color(0xFFE2E8F0),
    );
    // Thin hairline just inside the track adds depth.
    canvas.drawCircle(
      center,
      _ringRadius - 3.1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.4
        ..color = p.border.withValues(alpha: 0.75),
    );

    // ---- Progress arc ---------------------------------------------------
    final sweep = progress * math.pi * 2;
    if (active || progress > 0) {
      // Soft glow beneath the arc.
      if (active && progress > 0.003) {
        canvas.drawArc(
          ringRect,
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7.0
            ..strokeCap = StrokeCap.round
            ..color = primary.withValues(alpha: p.isDark ? 0.42 : 0.28)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.4),
        );
      }

      if (progress > 0.002) {
        // Gradient spans the elapsed fraction so every arc starts cyan/amber
        // and warms toward its head.
        final end = math.max(progress, 0.02);
        final stops = <double>[
          0.0,
          end * 0.55,
          end * 0.93,
          end,
          1.0,
        ];
        final colors = <Color>[
          colorSet[0],
          colorSet[1],
          colorSet[2],
          colorSet[2],
          colorSet[2],
        ];
        final arcPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.4
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: math.pi * 2,
            colors: colors,
            stops: stops,
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(ringRect);
        canvas.drawArc(ringRect, -math.pi / 2, sweep, false, arcPaint);
      }

      // ---- Amber/cyan head dot ------------------------------------------
      if (active) {
        final headAngle = -math.pi / 2 + sweep;
        final head = center +
            Offset(math.cos(headAngle), math.sin(headAngle)) * _ringRadius;
        final dotColor = onBreak ? p.cyan : AppColors.amber;
        canvas.drawCircle(
          head,
          4.6,
          Paint()
            ..color = dotColor.withValues(alpha: 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
        );
        canvas.drawCircle(head, 2.05, Paint()..color = dotColor);
        canvas.drawCircle(
          head,
          2.05,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.5
            ..color = Colors.white.withValues(alpha: 0.75),
        );
        canvas.drawCircle(
          head,
          0.8,
          Paint()..color = Colors.white.withValues(alpha: 0.95),
        );
      }
    }

    // ---- Idle start marker: a small amber notch at 12 o'clock -----------
    if (!active && progress <= 0.002) {
      const top = Offset(50, 50 - _ringRadius);
      canvas.drawCircle(top, 2.0, Paint()..color = AppColors.amber);
      canvas.drawCircle(
        top,
        4.2,
        Paint()
          ..color = AppColors.amber.withValues(alpha: 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FocusDialPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.active != active ||
        oldDelegate.onBreak != onBreak ||
        oldDelegate.palette != palette;
  }
}
