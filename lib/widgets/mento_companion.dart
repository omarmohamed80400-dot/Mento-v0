import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/companion_state.dart';
import '../theme/app_colors.dart';
import 'hourglass_shield_logo.dart';

/// Mento's single companion mascot: a young man with dark brown hair, warm
/// skin, a charcoal overshirt and a royal-blue tee.
///
/// Moods (see [CompanionMood]):
/// - idle: slow breathing and periodic blinking, with a calm smile.
/// - celebrate: ~1.6s elastic jump with a burst of stars, check marks and
///   sparkles (triggered whenever [celebrationSerial] changes).
/// - overdue: worried eyebrows, gentle sway, a sweat drop, a pulsing ring and
///   a pending-count badge.
/// - focus: calm half-smile, a floating Hourglass Shield emblem and a radar
///   pulse.
///
/// Set [animate] to false (or enable the platform's reduce-motion setting) to
/// render a static pose, e.g. in screenshots and tests.
class MentoCompanion extends StatefulWidget {
  const MentoCompanion({
    super.key,
    required this.mood,
    this.size = 120,
    this.overdueCount = 0,
    this.celebrationSerial = 0,
    this.animate = true,
    this.semanticLabel,
  });

  final CompanionMood mood;
  final double size;

  /// Number shown in the overdue badge (hidden when 0).
  final int overdueCount;

  /// Change this value to replay the celebration burst.
  final int celebrationSerial;

  final bool animate;
  final String? semanticLabel;

  static const Duration celebrationDuration = Duration(milliseconds: 1600);

  @override
  State<MentoCompanion> createState() => _MentoCompanionState();
}

class _MentoCompanionState extends State<MentoCompanion>
    with TickerProviderStateMixin {
  late final AnimationController _breath;
  late final AnimationController _blink;
  late final AnimationController _motion;
  late final AnimationController _celebration;

  bool _loopsRunning = false;

  /// Platform "reduce motion" flag, refreshed from [MediaQuery] in
  /// [didChangeDependencies]. It is cached because [initState] must not depend
  /// on inherited widgets.
  bool _reduceMotion = false;

  bool get _canAnimate => widget.animate && !_reduceMotion;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _blink = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4600),
    );
    _motion = AnimationController(
      vsync: this,
      duration: _motionDurationFor(widget.mood),
    );
    _celebration = AnimationController(
      vsync: this,
      duration: MentoCompanion.celebrationDuration,
    );
    if (widget.mood == CompanionMood.celebrate) {
      _celebration.value = 0.34;
    }
  }

  static Duration _motionDurationFor(CompanionMood mood) {
    switch (mood) {
      case CompanionMood.overdue:
        return const Duration(milliseconds: 3000);
      case CompanionMood.focus:
        return const Duration(milliseconds: 2600);
      case CompanionMood.celebrate:
      case CompanionMood.idle:
        return const Duration(milliseconds: 2400);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Safe place to read inherited widgets: runs after initState and again
    // whenever MediaQuery (e.g. disableAnimations) changes.
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    _syncLoops();
  }

  @override
  void didUpdateWidget(covariant MentoCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) {
      _motion.duration = _motionDurationFor(widget.mood);
      if (_canAnimate) _motion.repeat();
    }
    _syncLoops();

    final serialChanged = widget.celebrationSerial != oldWidget.celebrationSerial;
    final becameCelebrate = widget.mood == CompanionMood.celebrate &&
        oldWidget.mood != CompanionMood.celebrate;
    if (serialChanged || becameCelebrate) {
      _playCelebration();
    }
  }

  void _playCelebration() {
    if (!_canAnimate) {
      _celebration.value = 0.34;
      return;
    }
    _celebration.forward(from: 0);
  }

  void _syncLoops() {
    final shouldRun = _canAnimate;
    if (shouldRun == _loopsRunning) return;
    _loopsRunning = shouldRun;
    if (shouldRun) {
      _breath.repeat(reverse: true);
      _blink.repeat();
      _motion.repeat();
    } else {
      _breath.stop();
      _breath.value = 0.5;
      _blink.stop();
      _blink.value = 0;
      _motion.stop();
      _motion.value = 0;
      if (_celebration.status != AnimationStatus.forward) {
        _celebration.stop();
        _celebration.value = widget.mood == CompanionMood.celebrate ? 0.34 : 0;
      }
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    _blink.dispose();
    _motion.dispose();
    _celebration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painter = MentoCompanionPainter(
      mood: widget.mood,
      overdueCount: widget.overdueCount,
    );
    final content = RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[
          _breath,
          _blink,
          _motion,
          _celebration,
        ]),
        builder: (context, _) {
          // A quick blink once per cycle: eyes close and reopen within the
          // first ~140ms of the 4.6s loop.
          final blink = _blink.value < 0.03
              ? math.sin(math.pi * _blink.value / 0.03).clamp(0.0, 1.0)
              : 0.0;
          return CustomPaint(
            size: Size.square(widget.size),
            painter: painter.copyWith(
              breath: _breath.value,
              blink: blink,
              motion: _motion.value,
              celebration: _celebration.value,
              animate: _canAnimate,
            ),
            isComplex: true,
            willChange: _canAnimate,
          );
        },
      ),
    );

    final sized = SizedBox(width: widget.size, height: widget.size, child: content);
    if (widget.semanticLabel == null) return ExcludeSemantics(child: sized);
    return Semantics(label: widget.semanticLabel, image: true, child: sized);
  }
}

/// Painter behind [MentoCompanion]. Public so it can be golden-tested or
/// reused in illustrations with fixed phase values.
class MentoCompanionPainter extends CustomPainter {
  const MentoCompanionPainter({
    required this.mood,
    this.overdueCount = 0,
    this.breath = 0.5,
    this.blink = 0,
    this.motion = 0,
    this.celebration = 0,
    this.animate = true,
  });

  final CompanionMood mood;
  final int overdueCount;

  /// 0..1 breathing phase (0 = exhaled, 1 = inhaled).
  final double breath;

  /// 0 = eyes open, 1 = eyes closed.
  final double blink;

  /// 0..1 looping phase for sway / radar / floating emblem.
  final double motion;

  /// 0..1 progress of the 1.6s celebration burst.
  final double celebration;

  final bool animate;

  MentoCompanionPainter copyWith({
    CompanionMood? mood,
    int? overdueCount,
    double? breath,
    double? blink,
    double? motion,
    double? celebration,
    bool? animate,
  }) {
    return MentoCompanionPainter(
      mood: mood ?? this.mood,
      overdueCount: overdueCount ?? this.overdueCount,
      breath: breath ?? this.breath,
      blink: blink ?? this.blink,
      motion: motion ?? this.motion,
      celebration: celebration ?? this.celebration,
      animate: animate ?? this.animate,
    );
  }

  // ---- Palette ------------------------------------------------------------

  static const Color _skinLight = Color(0xFFF7C99F);
  static const Color _skin = Color(0xFFEFB487);
  static const Color _skinShade = Color(0xFFE09E70);
  static const Color _skinLine = Color(0xFFD08F63);
  static const Color _hairLight = Color(0xFF4B3122);
  static const Color _hairDark = Color(0xFF2C1C13);
  static const Color _overshirt = Color(0xFF3B475A);
  static const Color _overshirtDark = Color(0xFF242E3E);
  static const Color _overshirtLight = Color(0xFF4D5B72);
  static const Color _tee = AppColors.royalBlue;
  static const Color _teeLight = AppColors.royalBlueBright;
  static const Color _mouth = Color(0xFF8A4034);
  static const Color _eye = Color(0xFF231812);
  static const Color _sweat = Color(0xFF7DD3FC);

  static double _easeOutCubic(double t) {
    final u = (1 - t).clamp(0.0, 1.0);
    return 1 - u * u * u;
  }

  static double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    final u = t.clamp(0.0, 1.0) - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }

  static double _sin01(double phase) => math.sin(phase * math.pi * 2);

  /// Deterministic pseudo-random in [0, 1) so particle bursts look organic
  /// without allocating a Random on every paint.
  static double _noise(int i, int salt) {
    final v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  Color get _glowColor {
    switch (mood) {
      case CompanionMood.idle:
        return AppColors.electricCyan;
      case CompanionMood.celebrate:
        return AppColors.emerald;
      case CompanionMood.overdue:
        return AppColors.amber;
      case CompanionMood.focus:
        return AppColors.royalBlueBright;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 100.0, side / 100.0);

    _paintBackdrop(canvas);

    // ---- Figure transform: breathing, sway, and the celebration jump ----
    canvas.save();
    // Pivot around the bottom centre of the torso.
    canvas.translate(50, 100);
    if (mood == CompanionMood.overdue) {
      final sway = _sin01(motion) * 0.038;
      canvas.rotate(sway);
    } else if (mood == CompanionMood.focus) {
      canvas.rotate(_sin01(motion) * 0.008);
    }

    var jump = 0.0;
    var squash = 0.0;
    if (celebration > 0 && celebration < 1) {
      final t = celebration;
      if (t < 0.5) {
        final p = t / 0.5;
        jump = 13.5 * math.sin(math.pi * p);
        squash = 0.9 * math.sin(math.pi * p);
      } else {
        final p = (t - 0.5) / 0.5;
        jump = 6.0 * math.sin(math.pi * p) * (1 - p * 0.4);
        squash = 0.45 * math.sin(math.pi * p);
      }
    }
    final breathe = animate ? (breath - 0.5) : 0.0;
    final sy = 1 + breathe * 0.022 * 2 + squash * 0.07;
    final sx = 1 - breathe * 0.012 * 2 - squash * 0.05;
    canvas.scale(sx, sy);
    canvas.translate(0, -jump);
    canvas.translate(-50, -100);

    _paintFigure(
      canvas,
      armLift: celebration > 0 && celebration < 1
          ? math.sin(math.pi * (celebration / 0.9).clamp(0.0, 1.0))
          : 0.0,
    );
    canvas.restore();

    // ---- Foreground overlays ------------------------------------------
    if (celebration > 0 && celebration < 1) {
      _paintCelebrationBurst(canvas, celebration);
    }
    if (mood == CompanionMood.focus) {
      _paintMiniEmblem(canvas);
    }
    if (mood == CompanionMood.overdue && overdueCount > 0) {
      _paintBadge(canvas, overdueCount);
    }

    canvas.restore();
  }

  // ---- Backdrop: glow, pulse ring, radar --------------------------------

  void _paintBackdrop(Canvas canvas) {
    final glow = _glowColor;
    final pulse = animate ? (breath - 0.5) * 2 : 0.4;

    // Soft halo behind the character.
    final haloRadius = 46 + pulse * 1.5;
    canvas.drawCircle(
      const Offset(50, 52),
      haloRadius,
      Paint()
        ..shader = _radialShader(
          center: const Offset(50, 52),
          radius: haloRadius,
          colors: <Color>[
            glow.withValues(alpha: mood == CompanionMood.overdue ? 0.20 : 0.24),
            glow.withValues(alpha: 0.08),
            glow.withValues(alpha: 0.0),
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ),
    );

    if (mood == CompanionMood.overdue) {
      // Pulsing ring(s): two staggered ripples in amber/crimson.
      for (var i = 0; i < 2; i++) {
        final phase = ((animate ? motion : 0.2) + i * 0.5) % 1.0;
        final radius = 30 + 15 * _easeOutCubic(phase);
        final alpha = (1 - phase) * 0.55;
        canvas.drawCircle(
          const Offset(50, 50),
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4 - phase * 1.1
            ..color = (i == 0 ? AppColors.amber : AppColors.crimson)
                .withValues(alpha: alpha),
        );
      }
    } else if (mood == CompanionMood.focus) {
      // Radar pulse: expanding cyan rings plus a rotating sweep arc.
      final base = animate ? motion : 0.25;
      for (var i = 0; i < 2; i++) {
        final phase = (base + i * 0.5) % 1.0;
        final radius = 28 + 18 * _easeOutCubic(phase);
        canvas.drawCircle(
          const Offset(50, 50),
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = AppColors.electricCyan.withValues(alpha: (1 - phase) * 0.5),
        );
      }
      final sweepStart = base * math.pi * 2 - math.pi / 2;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(50, 50), radius: 34),
        sweepStart,
        math.pi * 0.42,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..color = AppColors.electricCyan.withValues(alpha: 0.85),
      );
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(50, 50), radius: 34),
        sweepStart - math.pi * 0.3,
        math.pi * 0.22,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..color = AppColors.electricCyan.withValues(alpha: 0.35),
      );
    } else if (mood == CompanionMood.celebrate) {
      // A warm spotlight while celebrating.
      canvas.drawCircle(
        const Offset(50, 50),
        34,
        Paint()
          ..color = AppColors.amber.withValues(alpha: 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
  }

  // ---- Character --------------------------------------------------------

  void _paintFigure(Canvas canvas, {required double armLift}) {
    final celebrating =
        celebration > 0 && celebration < 1 && mood == CompanionMood.celebrate;
    final happyEyes = celebrating || (mood == CompanionMood.celebrate && !animate);

    _paintTorso(canvas);
    _paintArms(canvas, lift: armLift);
    _paintNeck(canvas);
    _paintHead(canvas, happyEyes: happyEyes);
  }

  void _paintTorso(Canvas canvas) {
    // Overshirt body.
    final body = Path()
      ..moveTo(25, 101)
      ..lineTo(26.5, 84)
      ..cubicTo(27.5, 74, 33, 68, 42, 64.5)
      ..lineTo(58, 64.5)
      ..cubicTo(67, 68, 72.5, 74, 73.5, 84)
      ..lineTo(75, 101)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_overshirt, _overshirtDark],
        ).createShader(const Rect.fromLTWH(25, 64, 50, 38)),
    );

    // Royal-blue tee visible under the open overshirt.
    final tee = Path()
      ..moveTo(40.5, 64)
      ..lineTo(50, 86)
      ..lineTo(59.5, 64)
      ..quadraticBezierTo(50, 68.5, 40.5, 64)
      ..close();
    canvas.drawPath(
      tee,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_teeLight, _tee],
        ).createShader(const Rect.fromLTWH(40, 64, 20, 22)),
    );
    // Tee highlight.
    canvas.drawLine(
      const Offset(44, 68),
      const Offset(48.5, 79),
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.22),
    );

    // Overshirt lapels / collar framing the tee.
    Path lapel(bool left) {
      final s = left ? 1.0 : -1.0;
      double x(double dx) => 50 + s * dx;
      return Path()
        ..moveTo(x(10.5), 63.5)
        ..lineTo(x(8.5), 80)
        ..lineTo(x(1.2), 70)
        ..lineTo(x(4.5), 63)
        ..close();
    }

    final lapelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[_overshirtLight, _overshirt],
      ).createShader(const Rect.fromLTWH(34, 63, 32, 18));
    canvas.drawPath(lapel(true), lapelPaint);
    canvas.drawPath(lapel(false), lapelPaint);

    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.22);
    canvas.drawPath(lapel(true), seam);
    canvas.drawPath(lapel(false), seam);

    // Center button placket.
    canvas.drawLine(
      const Offset(50, 87),
      const Offset(50, 100),
      Paint()
        ..strokeWidth = 1.3
        ..color = Colors.black.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      const Offset(52.2, 91),
      1.1,
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.drawCircle(
      const Offset(52.2, 96.5),
      1.1,
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
  }

  void _paintArms(Canvas canvas, {required double lift}) {
    for (final side in <double>[1, -1]) {
      double x(double fromCenter) => 50 + side * fromCenter;
      // Shoulder â†’ hand positions, interpolated by lift (0 = resting,
      // 1 = raised in celebration).
      final shoulder = Offset(x(22.5), 77);
      final control = Offset.lerp(
        Offset(x(28.5), 88),
        Offset(x(30), 67),
        lift,
      )!;
      final hand = Offset.lerp(
        Offset(x(22.5), 95.5),
        Offset(x(31.5), 55),
        lift,
      )!;

      final sleeve = Path()
        ..moveTo(shoulder.dx, shoulder.dy)
        ..quadraticBezierTo(control.dx, control.dy, hand.dx, hand.dy);
      canvas.drawPath(
        sleeve,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9.6
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const <Color>[_overshirt, _overshirtDark],
          ).createShader(Rect.fromPoints(shoulder, hand)),
      );
      // Cuff line.
      final cuff = Offset.lerp(hand, control, 0.16)!;
      canvas.drawLine(
        cuff + Offset(side * -3.4, 0),
        cuff + Offset(side * 3.4, 0),
        Paint()
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withValues(alpha: 0.22),
      );
      // Hand.
      canvas.drawCircle(hand, 4.3, Paint()..color = _skin);
      canvas.drawCircle(
        hand.translate(-0.8, -0.8),
        1.6,
        Paint()..color = Colors.white.withValues(alpha: 0.16),
      );
      canvas.drawCircle(
        hand,
        4.3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = _skinLine.withValues(alpha: 0.6),
      );
    }
  }

  void _paintNeck(Canvas canvas) {
    final neck = RRect.fromRectAndRadius(
      const Rect.fromLTWH(43.8, 53, 12.4, 13),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      neck,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_skinShade, _skin],
        ).createShader(const Rect.fromLTWH(43, 53, 14, 13)),
    );
    // Shadow cast by the chin.
    canvas.drawArc(
      const Rect.fromLTWH(44.5, 52.5, 11, 6),
      0,
      math.pi,
      true,
      Paint()..color = Colors.black.withValues(alpha: 0.10),
    );
  }

  void _paintHead(Canvas canvas, {required bool happyEyes}) {
    // Ears.
    for (final center in const <Offset>[Offset(32.6, 43), Offset(67.4, 43)]) {
      canvas.drawCircle(center, 3.4, Paint()..color = _skinShade);
      canvas.drawCircle(
        center,
        1.6,
        Paint()..color = _skinLine.withValues(alpha: 0.55),
      );
    }

    // Face.
    final faceRect = Rect.fromCenter(
      center: const Offset(50, 40.5),
      width: 35,
      height: 37,
    );
    canvas.drawOval(
      faceRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_skinLight, _skin, _skinShade],
          stops: <double>[0.0, 0.62, 1.0],
        ).createShader(faceRect),
    );

    // Cheek blush (stronger while celebrating).
    final blushAlpha = happyEyes ? 0.34 : 0.18;
    final blushPaint = Paint()..color = const Color(0xFFF08A7A).withValues(alpha: blushAlpha);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(38.2, 49.2), width: 6.4, height: 3.2),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(61.8, 49.2), width: 6.4, height: 3.2),
      blushPaint,
    );

    _paintHair(canvas);
    _paintEyes(canvas, happyEyes: happyEyes);
    _paintBrows(canvas);
    _paintNose(canvas);
    _paintMouth(canvas);

    if (mood == CompanionMood.overdue) _paintSweatDrop(canvas);
  }

  void _paintHair(Canvas canvas) {
    // Main hair mass with a side-swept fringe.
    final hair = Path()
      ..moveTo(32.2, 43)
      ..cubicTo(30.2, 34, 33.5, 25.5, 41, 22.6)
      ..cubicTo(46.5, 20.2, 55, 19.8, 60.5, 22.4)
      ..cubicTo(67, 24.6, 70.2, 31, 67.8, 43)
      ..cubicTo(67.2, 39, 65.6, 36, 63.4, 33.8)
      ..cubicTo(61.4, 31.8, 58.2, 31.6, 55.2, 32.6)
      ..cubicTo(51, 34.2, 46.5, 36.2, 42.6, 36.4)
      ..cubicTo(39.4, 36.6, 36.6, 35.8, 35, 33.6)
      ..cubicTo(33.8, 35.8, 32.8, 39, 32.2, 43)
      ..close();
    final hairBounds = const Rect.fromLTWH(31, 20, 39, 25);
    canvas.drawPath(
      hair,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[_hairLight, _hairDark],
        ).createShader(hairBounds),
    );

    // A soft tuft on top for a friendly silhouette.
    final tuft = Path()
      ..moveTo(41, 23.2)
      ..quadraticBezierTo(43.5, 18.6, 48.2, 20.4)
      ..quadraticBezierTo(52.5, 18.2, 55.2, 21.6)
      ..quadraticBezierTo(50, 20.4, 46.5, 22.4)
      ..quadraticBezierTo(43.6, 22.2, 41, 23.2)
      ..close();
    canvas.drawPath(tuft, Paint()..color = _hairLight);

    // Sheen highlight along the upper-left sweep.
    final sheen = Path()
      ..moveTo(38.6, 29.5)
      ..quadraticBezierTo(43, 24.2, 52, 23.2);
    canvas.drawPath(
      sheen,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF8A6346).withValues(alpha: 0.55),
    );
    final sheen2 = Path()
      ..moveTo(58.5, 25.2)
      ..quadraticBezierTo(62.6, 26.8, 64.2, 30.2);
    canvas.drawPath(
      sheen2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF8A6346).withValues(alpha: 0.38),
    );

    // Sideburns.
    final sideburnPaint = Paint()..color = _hairDark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(32.1, 37.5, 2.6, 6.2),
        const Radius.circular(1.4),
      ),
      sideburnPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(65.3, 37.5, 2.6, 6.2),
        const Radius.circular(1.4),
      ),
      sideburnPaint,
    );
  }

  void _paintEyes(Canvas canvas, {required bool happyEyes}) {
    const left = Offset(43.1, 44.3);
    const right = Offset(56.9, 44.3);
    final eyePaint = Paint()..color = _eye;

    if (happyEyes) {
      // Joyful closed-arc eyes (âˆ© shape).
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round
        ..color = _eye;
      for (final c in const <Offset>[left, right]) {
        final path = Path()
          ..moveTo(c.dx - 3.1, c.dy + 1.3)
          ..quadraticBezierTo(c.dx, c.dy - 3.4, c.dx + 3.1, c.dy + 1.3);
        canvas.drawPath(path, arcPaint);
      }
      return;
    }

    final openness = (1 - blink.clamp(0.0, 1.0));
    if (openness < 0.16) {
      // Blinking: thin curved lid line.
      final lidPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..color = _eye;
      for (final c in const <Offset>[left, right]) {
        final path = Path()
          ..moveTo(c.dx - 2.8, c.dy + 0.4)
          ..quadraticBezierTo(c.dx, c.dy + 2.2, c.dx + 2.8, c.dy + 0.4);
        canvas.drawPath(path, lidPaint);
      }
      return;
    }

    final focused = mood == CompanionMood.focus;
    final ry = (focused ? 2.5 : 2.95) * openness;
    final rx = focused ? 2.6 : 2.2;
    for (final c in const <Offset>[left, right]) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: rx * 2, height: ry * 2),
        eyePaint,
      );
      // Glint.
      canvas.drawCircle(
        Offset(c.dx - rx * 0.34, c.dy - ry * 0.36),
        focused ? 0.72 : 0.64,
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }
    if (focused) {
      // Slightly lowered upper lids give a calm, concentrated look.
      final lidPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..color = _eye.withValues(alpha: 0.85);
      for (final c in const <Offset>[left, right]) {
        canvas.drawLine(
          Offset(c.dx - 3.1, c.dy - 1.35),
          Offset(c.dx + 3.1, c.dy - 1.35),
          lidPaint,
        );
      }
    }
  }

  void _paintBrows(Canvas canvas) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = _hairDark;
    switch (mood) {
      case CompanionMood.overdue:
        // Inner ends raised: worried.
        canvas.drawLine(const Offset(39.6, 41.4), const Offset(47.0, 38.4), paint);
        canvas.drawLine(const Offset(60.4, 41.4), const Offset(53.0, 38.4), paint);
      case CompanionMood.celebrate:
        // Raised and arched with joy.
        final arc = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round
          ..color = _hairDark;
        canvas.drawPath(
          Path()
            ..moveTo(39.6, 38.2)
            ..quadraticBezierTo(43.6, 35.4, 47.2, 37.2),
          arc,
        );
        canvas.drawPath(
          Path()
            ..moveTo(60.4, 38.2)
            ..quadraticBezierTo(56.4, 35.4, 52.8, 37.2),
          arc,
        );
      case CompanionMood.focus:
        // Level, slightly drawn-in brows.
        canvas.drawLine(const Offset(39.8, 38.8), const Offset(47.0, 39.8), paint);
        canvas.drawLine(const Offset(60.2, 38.8), const Offset(53.0, 39.8), paint);
      case CompanionMood.idle:
        canvas.drawPath(
          Path()
            ..moveTo(40, 39.9)
            ..quadraticBezierTo(43.6, 38.2, 47.0, 39.6),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(60, 39.9)
            ..quadraticBezierTo(56.4, 38.2, 53.0, 39.6),
          paint,
        );
    }
  }

  void _paintNose(Canvas canvas) {
    final nose = Path()
      ..moveTo(50.3, 45.6)
      ..quadraticBezierTo(51.6, 49.2, 49.2, 50.2);
    canvas.drawPath(
      nose,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..color = _skinLine,
    );
  }

  void _paintMouth(Canvas canvas) {
    switch (mood) {
      case CompanionMood.celebrate:
        // Open, happy smile with a hint of teeth.
        final mouth = Path()
          ..moveTo(45.4, 52.4)
          ..quadraticBezierTo(50, 53.8, 54.6, 52.4)
          ..quadraticBezierTo(53.4, 59.2, 50, 59.4)
          ..quadraticBezierTo(46.6, 59.2, 45.4, 52.4)
          ..close();
        canvas.drawPath(
          mouth,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFF6E2C2A), _mouth],
            ).createShader(const Rect.fromLTWH(45, 52, 10, 8)),
        );
        // Teeth highlight.
        canvas.drawPath(
          Path()
            ..moveTo(46.9, 53.2)
            ..quadraticBezierTo(50, 54.2, 53.1, 53.2)
            ..quadraticBezierTo(52.6, 55.1, 50, 55.2)
            ..quadraticBezierTo(47.4, 55.1, 46.9, 53.2)
            ..close(),
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
        // Deepen the smile corners.
        canvas.drawArc(
          const Rect.fromLTWH(44.2, 50.8, 11.6, 7.4),
          0.15,
          math.pi - 0.3,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round
            ..color = _mouth.withValues(alpha: 0.9),
        );
      case CompanionMood.overdue:
        // Small wobbly frown.
        final wobble = animate ? _sin01(motion) * 0.5 : 0.25;
        canvas.drawPath(
          Path()
            ..moveTo(46.0, 54.6 + wobble * 0.3)
            ..cubicTo(47.6, 53.0, 49.4, 55.4 + wobble, 50.4, 54.0)
            ..cubicTo(51.4, 53.0, 52.8, 53.8, 54.2, 54.6 + wobble * 0.3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9
            ..strokeCap = StrokeCap.round
            ..color = _mouth,
        );
      case CompanionMood.focus:
        // Calm, composed half-smile.
        canvas.drawPath(
          Path()
            ..moveTo(46.8, 52.9)
            ..quadraticBezierTo(50, 55.6, 53.2, 52.9),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9
            ..strokeCap = StrokeCap.round
            ..color = _mouth,
        );
      case CompanionMood.idle:
        canvas.drawPath(
          Path()
            ..moveTo(46.0, 52.4)
            ..quadraticBezierTo(50, 56.6, 54.0, 52.4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.9
            ..strokeCap = StrokeCap.round
            ..color = _mouth,
        );
    }
  }

  void _paintSweatDrop(Canvas canvas) {
    final phase = animate ? motion : 0.3;
    // The drop slides from the temple down toward the jaw over ~60% of the
    // cycle, then fades out.
    final travel = (phase * 1.6) % 1.0;
    final y = 27.5 + travel * 9.5;
    final alpha = travel < 0.72
        ? (1.0 - (travel / 0.72) * 0.35)
        : (1 - (travel - 0.72) / 0.28) * 0.65;
    final cx = 70.2 + travel * 1.4;
    final drop = Path()
      ..moveTo(cx, y - 4.6)
      ..cubicTo(cx + 3.4, y - 0.4, cx + 3.2, y + 3.6, cx, y + 3.6)
      ..cubicTo(cx - 3.2, y + 3.6, cx - 3.4, y - 0.4, cx, y - 4.6)
      ..close();
    canvas.drawPath(
      drop,
      Paint()..color = _sweat.withValues(alpha: alpha.clamp(0.0, 1.0)),
    );
    canvas.drawCircle(
      Offset(cx - 1.0, y + 0.9),
      0.95,
      Paint()..color = Colors.white.withValues(alpha: (alpha * 0.75).clamp(0.0, 1.0)),
    );
  }

  // ---- Celebrate burst ---------------------------------------------------

  void _paintCelebrationBurst(Canvas canvas, double t) {
    const center = Offset(50, 44);
    const count = 14;
    final travel = _easeOutCubic((t / 0.9).clamp(0.0, 1.0));
    final fade = t < 0.12
        ? t / 0.12
        : (t > 0.62 ? (1 - (t - 0.62) / 0.38).clamp(0.0, 1.0) : 1.0);
    final pop = _easeOutBack((t / 0.28).clamp(0.0, 1.0));
    if (fade <= 0.01) return;

    const palette = <Color>[
      Color(0xFFFACC15),
      AppColors.electricCyan,
      Color(0xFF34D399),
      AppColors.amber,
      Color(0xFF93C5FD),
    ];

    for (var i = 0; i < count; i++) {
      final jitterAngle = (_noise(i, 1) - 0.5) * 0.35;
      final angle = (i / count) * math.pi * 2 - math.pi / 2 + jitterAngle;
      final distance = 16 + 20 * _noise(i, 2) + (i.isEven ? 3.0 : 0.0);
      final radius = 9 + distance * travel;
      final pos = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      final color = palette[i % palette.length].withValues(alpha: fade);
      final baseSize = (3.2 + _noise(i, 3) * 2.2) * pop;
      if (baseSize <= 0.1) continue;

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle * 0.6 + t * 1.4 * (i.isEven ? 1 : -1));
      final paint = Paint()
        ..color = color
        ..style = i % 3 == 2 ? PaintingStyle.stroke : PaintingStyle.fill
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      switch (i % 3) {
        case 0:
          _drawStar(canvas, baseSize, paint);
        case 1:
          _drawCheck(canvas, baseSize, paint);
        default:
          _drawSparkle(canvas, baseSize * 1.25, paint);
      }
      canvas.restore();
    }
  }

  void _drawStar(Canvas canvas, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.46;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(math.cos(a) * rad, math.sin(a) * rad);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawCheck(Canvas canvas, double r, Paint paint) {
    final path = Path()
      ..moveTo(-r * 0.85, 0.05 * r)
      ..lineTo(-r * 0.2, r * 0.68)
      ..lineTo(r * 0.92, -r * 0.62);
    canvas.drawPath(path, paint);
  }

  void _drawSparkle(Canvas canvas, double r, Paint paint) {
    // Four-point sparkle with concave sides.
    final path = Path()..moveTo(0, -r);
    path.quadraticBezierTo(r * 0.16, -r * 0.16, r, 0);
    path.quadraticBezierTo(r * 0.16, r * 0.16, 0, r);
    path.quadraticBezierTo(-r * 0.16, r * 0.16, -r, 0);
    path.quadraticBezierTo(-r * 0.16, -r * 0.16, 0, -r);
    path.close();
    canvas.drawPath(path, paint);
  }

  // ---- Focus emblem + overdue badge -------------------------------------

  void _paintMiniEmblem(Canvas canvas) {
    final phase = animate ? motion : 0.2;
    final float = _sin01(phase) * 1.8;
    final badgeCenter = Offset(82.5, 22 + float);
    canvas.drawCircle(
      badgeCenter,
      13.5,
      Paint()
        ..color = AppColors.royalBlue.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.save();
    canvas.translate(69.5, 7.5 + float);
    canvas.scale(0.26);
    const HourglassShieldPainter(showGlow: false)
        .paint(canvas, const Size(100, 100));
    canvas.restore();
  }

  void _paintBadge(Canvas canvas, int count) {
    final pulse = animate ? (0.5 + 0.5 * math.sin(motion * math.pi * 4)) : 0.5;
    const center = Offset(80, 20);
    canvas.drawCircle(
      center,
      12 + pulse * 2.2,
      Paint()..color = AppColors.crimson.withValues(alpha: 0.30 - pulse * 0.14),
    );
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFF87171), AppColors.crimson, AppColors.crimsonDeep],
        ).createShader(Rect.fromCircle(center: center, radius: 11)),
    );
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(alpha: 0.85),
    );
    final label = count > 99 ? '99+' : '$count';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(minWidth: 0, maxWidth: 21);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant MentoCompanionPainter oldDelegate) {
    return oldDelegate.mood != mood ||
        oldDelegate.overdueCount != overdueCount ||
        oldDelegate.breath != breath ||
        oldDelegate.blink != blink ||
        oldDelegate.motion != motion ||
        oldDelegate.celebration != celebration ||
        oldDelegate.animate != animate;
  }
}

/// Local radial gradient helper mirroring `ui.Gradient.radial` without
/// importing dart:ui under a prefixed alias.
Shader _radialShader({
  required Offset center,
  required double radius,
  required List<Color> colors,
  List<double>? stops,
}) {
  return RadialGradient(colors: colors, stops: stops).createShader(
    Rect.fromCircle(center: center, radius: radius),
  );
}
