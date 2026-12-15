import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../l10n/app_strings.dart';
import '../models/focus_math.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Floating mini timer shown above the bottom navigation when a session is
/// running and the user is browsing Tasks or Shield. Tapping it jumps back to
/// the Focus tab.
class MiniTimerPill extends StatelessWidget {
  const MiniTimerPill({super.key, required this.onOpenFocus});

  final VoidCallback onOpenFocus;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final s = context.strings;
    final focus = context.watch<FocusController>();
    if (!focus.isSessionActive) return const SizedBox.shrink();

    final onBreak = focus.isOnBreak;
    final accent = onBreak ? p.amber : p.cyan;
    final timeText = FocusMath.compact(
      onBreak ? focus.breakRemaining : focus.remaining,
    );
    final label = onBreak ? s.t('focus.breakActive') : s.t('focus.deepFocus');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Center(
        child: Semantics(
          button: true,
          label: '$label $timeText',
          child: Material(
            color: p.isDark ? const Color(0xFF18233C) : p.card,
            elevation: 10,
            shadowColor: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onOpenFocus,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        onBreak
                            ? Icons.local_cafe_outlined
                            : Icons.hourglass_bottom_rounded,
                        size: 16,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: accent,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        Text(
                          timeText,
                          textDirection: TextDirection.ltr,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiny horizontal progress bar used inside banners ("Shield active").
class ThinProgressBar extends StatelessWidget {
  const ThinProgressBar({
    super.key,
    required this.value,
    this.color,
    this.height = 6,
    this.trackColor,
  });

  final double value;
  final Color? color;
  final double height;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        backgroundColor: trackColor ?? p.border,
        color: color ?? AppColors.electricCyan,
      ),
    );
  }
}
