import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Mento's brand mark: a slate shield with a cyanâ†’royal gradient rim and a
/// glowing hourglass (cyan sand above, amber sand below).
///
/// Painted as a vector so it stays crisp from the 24px app-bar badge to the
/// large shield emblem on the Focus Shield screen.
class HourglassShieldLogo extends StatelessWidget {
  const HourglassShieldLogo({
    super.key,
    this.size = 44,
    this.showGlow = true,
    this.semanticLabel,
  });

  final double size;
  final bool showGlow;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final logo = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: HourglassShieldPainter(showGlow: showGlow),
        isComplex: true,
        willChange: false,
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: logo);
    return Semantics(label: semanticLabel, image: true, child: logo);
  }
}

/// Reusable painter so other widgets (e.g. the companion's mini emblem) can
/// draw the same mark at any scale, including as a [Picture].
class HourglassShieldPainter extends CustomPainter {
  const HourglassShieldPainter({this.showGlow = true, this.sandDrain = 0});

  final bool showGlow;

  /// 0 = full upper bulb, 1 = fully drained into the lower bulb.
  final double sandDrain;

  static const Color _shieldFill = Color(0xFF1E293B);
  static const Color _shieldFillTop = Color(0xFF293548);
  static const Color _cyan = AppColors.electricCyan;
  static const Color _blue = AppColors.royalBlue;
  static const Color _amber = Color(0xFFFACC15);
  static const Color _amberDeep = AppColors.amber;

  static Path _shieldPath() {
    return Path()
      ..moveTo(50, 6)
      ..cubicTo(61, 14, 73, 17, 88, 17)
      ..lineTo(88, 45)
      ..cubicTo(88, 67, 72, 84, 50, 94)
      ..cubicTo(28, 84, 12, 67, 12, 45)
      ..lineTo(12, 17)
      ..cubicTo(27, 17, 39, 14, 50, 6)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100.0, size.height / 100.0);

    final shield = _shieldPath();
    final shieldBounds = const Rect.fromLTWH(12, 8, 76, 86);

    // Soft halo behind the shield.
    if (showGlow) {
      final halo = Paint()
        ..shader = ui.Gradient.radial(
          const Offset(50, 48),
          54,
          <Color>[
            _cyan.withValues(alpha: 0.22),
            _blue.withValues(alpha: 0.10),
            _blue.withValues(alpha: 0.0),
          ],
          <double>[0.0, 0.55, 1.0],
        );
      canvas.drawCircle(const Offset(50, 48), 56, halo);
    }

    // Shield body.
    canvas.drawPath(
      shield,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_shieldFillTop, _shieldFill],
        ).createShader(shieldBounds),
    );

    // Inner top highlight for depth.
    canvas.save();
    canvas.clipPath(shield);
    final innerShade = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(50, 8),
        const Offset(50, 96),
        <Color>[
          Colors.white.withValues(alpha: 0.07),
          Colors.transparent,
          Colors.black.withValues(alpha: 0.22),
        ],
        <double>[0.0, 0.45, 1.0],
      );
    canvas.drawRect(shieldBounds, innerShade);
    canvas.restore();

    // Gradient rim: cyan at top-right to royal blue at bottom.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[_cyan, Color(0xFF3B82F6), _blue],
        stops: <double>[0.0, 0.5, 1.0],
      ).createShader(shieldBounds);
    if (showGlow) {
      final glowPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.5
        ..strokeJoin = StrokeJoin.round
        ..color = _cyan.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
      canvas.drawPath(shield, glowPaint);
    }
    canvas.drawPath(shield, rimPaint);

    _paintHourglass(canvas, sandDrain.clamp(0.0, 1.0));
    canvas.restore();
  }

  void _paintHourglass(Canvas canvas, double drain) {
    // Glass silhouette.
    final glass = Path()
      ..moveTo(37.5, 32)
      ..lineTo(62.5, 32)
      ..cubicTo(62.5, 39.5, 54, 44.5, 50, 48.5)
      ..cubicTo(54, 52.5, 62.5, 57.5, 62.5, 65)
      ..lineTo(37.5, 65)
      ..cubicTo(37.5, 57.5, 46, 52.5, 50, 48.5)
      ..cubicTo(46, 44.5, 37.5, 39.5, 37.5, 32)
      ..close();

    canvas.drawPath(
      glass,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(50, 32),
          const Offset(50, 65),
          <Color>[
            _cyan.withValues(alpha: 0.24),
            _cyan.withValues(alpha: 0.06),
            _amber.withValues(alpha: 0.16),
          ],
          <double>[0.0, 0.5, 1.0],
        ),
    );

    // Glow behind the sand.
    if (showGlow) {
      canvas.drawCircle(
        const Offset(50, 41),
        11,
        Paint()
          ..color = _cyan.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawCircle(
        const Offset(50, 60),
        10,
        Paint()
          ..color = _amber.withValues(alpha: 0.32)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }

    // Upper sand: a trapezoid tapering into the neck; shrinks as it drains.
    final upperTop = 34.6;
    final upperBottom = 46.8;
    final upperFullHeight = upperBottom - upperTop;
    final topSurface = upperTop + upperFullHeight * drain * 0.82;
    if (topSurface < upperBottom - 0.6) {
      final halfTop = 10.6 * ((upperBottom - topSurface) / upperFullHeight).clamp(0.12, 1.0);
      final upperSand = Path()
        ..moveTo(50 - halfTop, topSurface)
        ..lineTo(50 + halfTop, topSurface)
        ..quadraticBezierTo(50 + halfTop * 0.45, upperBottom - 3, 50, upperBottom)
        ..quadraticBezierTo(50 - halfTop * 0.45, upperBottom - 3, 50 - halfTop, topSurface)
        ..close();
      canvas.drawPath(
        upperSand,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(50, topSurface),
            Offset(50, upperBottom),
            <Color>[const Color(0xFF7DD3FC), _cyan, const Color(0xFF0EA5E9)],
            <double>[0.0, 0.55, 1.0],
          ),
      );
    }

    // Falling stream.
    final streamLength = 11.0 * (1 - drain * 0.55);
    canvas.drawLine(
      const Offset(50, 47),
      Offset(50, 47 + streamLength),
      Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          const Offset(50, 47),
          const Offset(50, 58),
          <Color>[_cyan, _amber],
        ),
    );

    // Lower sand mound grows as the upper bulb drains.
    final moundHeight = 2.6 + 6.8 * drain;
    final halfBase = 10.4;
    final baseY = 63.2;
    final lowerSand = Path()
      ..moveTo(50 - halfBase, baseY)
      ..quadraticBezierTo(50 - halfBase * 0.55, baseY - moundHeight, 50, baseY - moundHeight)
      ..quadraticBezierTo(50 + halfBase * 0.55, baseY - moundHeight, 50 + halfBase, baseY)
      ..close();
    canvas.drawPath(
      lowerSand,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(50, baseY - moundHeight),
          Offset(50, baseY),
          <Color>[const Color(0xFFFDE047), _amber, _amberDeep],
          <double>[0.0, 0.6, 1.0],
        ),
    );

    // Glass outline.
    canvas.drawPath(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round
        ..shader = ui.Gradient.linear(
          const Offset(38, 32),
          const Offset(62, 65),
          <Color>[
            _cyan.withValues(alpha: 0.95),
            _blue.withValues(alpha: 0.85),
            _amber.withValues(alpha: 0.9),
          ],
          <double>[0.0, 0.55, 1.0],
        ),
    );

    // Glass specular highlight.
    canvas.drawLine(
      const Offset(41.5, 35.5),
      const Offset(45.5, 41),
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.4),
    );

    // Caps: cyan on top, amber on the bottom.
    final capPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        colors: <Color>[Color(0xFF7DD3FC), _cyan],
      ).createShader(const Rect.fromLTWH(36, 30, 28, 4));
    canvas.drawLine(const Offset(35.5, 30.2), const Offset(64.5, 30.2), capPaint);

    final bottomCap = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        colors: <Color>[_amber, _amberDeep],
      ).createShader(const Rect.fromLTWH(36, 65, 28, 4));
    canvas.drawLine(const Offset(35.5, 66.8), const Offset(64.5, 66.8), bottomCap);
  }

  @override
  bool shouldRepaint(covariant HourglassShieldPainter oldDelegate) {
    return oldDelegate.showGlow != showGlow || oldDelegate.sandDrain != sandDrain;
  }
}
