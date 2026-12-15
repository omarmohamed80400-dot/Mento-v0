import 'package:material_ui/material_ui.dart';

/// Raw brand palette. Screens should normally read semantic colours through
/// [MentoPalette] so the light theme stays readable.
class AppColors {
  AppColors._();

  // Obsidian dark surfaces
  static const Color obsidian = Color(0xFF0B1120);
  static const Color obsidianDeep = Color(0xFF070C17);
  static const Color cardDark = Color(0xFF151D30);
  static const Color cardDarkHigh = Color(0xFF1B253C);
  static const Color borderDark = Color(0xFF24304A);
  static const Color borderDarkStrong = Color(0xFF334155);

  // Light surfaces
  static const Color cloud = Color(0xFFF8FAFC);
  static const Color cloudDeep = Color(0xFFF1F5F9);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardLightHigh = Color(0xFFF8FAFC);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color borderLightStrong = Color(0xFFCBD5E1);

  // Brand accents
  static const Color royalBlue = Color(0xFF2563EB);
  static const Color royalBlueBright = Color(0xFF3B82F6);
  static const Color electricCyan = Color(0xFF38BDF8);
  static const Color cyanDeep = Color(0xFF0284C7);
  static const Color emerald = Color(0xFF10B981);
  static const Color emeraldDeep = Color(0xFF059669);
  static const Color amber = Color(0xFFF59E0B);
  static const Color amberDeep = Color(0xFFD97706);
  static const Color crimson = Color(0xFFEF4444);
  static const Color crimsonDeep = Color(0xFFDC2626);

  // Ink
  static const Color inkDark = Color(0xFFF8FAFC);
  static const Color inkDarkSecondary = Color(0xFFA7B4C8);
  static const Color inkDarkMuted = Color(0xFF6F7F99);
  static const Color inkLight = Color(0xFF0F172A);
  static const Color inkLightSecondary = Color(0xFF475569);
  static const Color inkLightMuted = Color(0xFF8492A6);

  static const Color white = Color(0xFFFFFFFF);
}

/// Semantic, brightness-aware colours exposed as a [ThemeExtension].
@immutable
class MentoPalette extends ThemeExtension<MentoPalette> {
  const MentoPalette({
    required this.background,
    required this.backgroundAlt,
    required this.card,
    required this.cardHigh,
    required this.inputFill,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.primaryBright,
    required this.cyan,
    required this.emerald,
    required this.amber,
    required this.crimson,
    required this.navBackground,
    required this.successSoft,
    required this.warningSoft,
    required this.dangerSoft,
    required this.infoSoft,
    required this.primarySoft,
    required this.glowBlue,
    required this.overlayScrim,
    required this.isDark,
  });

  final Color background;
  final Color backgroundAlt;
  final Color card;
  final Color cardHigh;
  final Color inputFill;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primaryBright;
  final Color cyan;
  final Color emerald;
  final Color amber;
  final Color crimson;
  final Color navBackground;
  final Color successSoft;
  final Color warningSoft;
  final Color dangerSoft;
  final Color infoSoft;
  final Color primarySoft;
  final Color glowBlue;
  final Color overlayScrim;
  final bool isDark;

  static const MentoPalette dark = MentoPalette(
    background: AppColors.obsidian,
    backgroundAlt: AppColors.obsidianDeep,
    card: AppColors.cardDark,
    cardHigh: AppColors.cardDarkHigh,
    inputFill: Color(0xFF10182A),
    border: AppColors.borderDark,
    borderStrong: AppColors.borderDarkStrong,
    textPrimary: AppColors.inkDark,
    textSecondary: AppColors.inkDarkSecondary,
    textMuted: AppColors.inkDarkMuted,
    primary: AppColors.royalBlue,
    primaryBright: AppColors.royalBlueBright,
    cyan: AppColors.electricCyan,
    emerald: AppColors.emerald,
    amber: AppColors.amber,
    crimson: AppColors.crimson,
    navBackground: Color(0xFF0E1628),
    successSoft: Color(0x2610B981),
    warningSoft: Color(0x26F59E0B),
    dangerSoft: Color(0x26EF4444),
    infoSoft: Color(0x2638BDF8),
    primarySoft: Color(0x292563EB),
    glowBlue: Color(0x382563EB),
    overlayScrim: Color(0xB3070C17),
    isDark: true,
  );

  static const MentoPalette light = MentoPalette(
    background: AppColors.cloud,
    backgroundAlt: AppColors.cloudDeep,
    card: AppColors.cardLight,
    cardHigh: AppColors.cardLightHigh,
    inputFill: Color(0xFFF1F5F9),
    border: AppColors.borderLight,
    borderStrong: AppColors.borderLightStrong,
    textPrimary: AppColors.inkLight,
    textSecondary: AppColors.inkLightSecondary,
    textMuted: AppColors.inkLightMuted,
    primary: AppColors.royalBlue,
    primaryBright: AppColors.royalBlue,
    cyan: AppColors.cyanDeep,
    emerald: AppColors.emeraldDeep,
    amber: AppColors.amberDeep,
    crimson: AppColors.crimsonDeep,
    navBackground: AppColors.cardLight,
    successSoft: Color(0x1F059669),
    warningSoft: Color(0x24D97706),
    dangerSoft: Color(0x1FDC2626),
    infoSoft: Color(0x1F0284C7),
    primarySoft: Color(0x1F2563EB),
    glowBlue: Color(0x1A2563EB),
    overlayScrim: Color(0x990F172A),
    isDark: false,
  );

  @override
  MentoPalette copyWith({
    Color? background,
    Color? backgroundAlt,
    Color? card,
    Color? cardHigh,
    Color? inputFill,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? primary,
    Color? primaryBright,
    Color? cyan,
    Color? emerald,
    Color? amber,
    Color? crimson,
    Color? navBackground,
    Color? successSoft,
    Color? warningSoft,
    Color? dangerSoft,
    Color? infoSoft,
    Color? primarySoft,
    Color? glowBlue,
    Color? overlayScrim,
    bool? isDark,
  }) {
    return MentoPalette(
      background: background ?? this.background,
      backgroundAlt: backgroundAlt ?? this.backgroundAlt,
      card: card ?? this.card,
      cardHigh: cardHigh ?? this.cardHigh,
      inputFill: inputFill ?? this.inputFill,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      primary: primary ?? this.primary,
      primaryBright: primaryBright ?? this.primaryBright,
      cyan: cyan ?? this.cyan,
      emerald: emerald ?? this.emerald,
      amber: amber ?? this.amber,
      crimson: crimson ?? this.crimson,
      navBackground: navBackground ?? this.navBackground,
      successSoft: successSoft ?? this.successSoft,
      warningSoft: warningSoft ?? this.warningSoft,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      infoSoft: infoSoft ?? this.infoSoft,
      primarySoft: primarySoft ?? this.primarySoft,
      glowBlue: glowBlue ?? this.glowBlue,
      overlayScrim: overlayScrim ?? this.overlayScrim,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  MentoPalette lerp(ThemeExtension<MentoPalette>? other, double t) {
    if (other is! MentoPalette) return this;
    return MentoPalette(
      background: Color.lerp(background, other.background, t)!,
      backgroundAlt: Color.lerp(backgroundAlt, other.backgroundAlt, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardHigh: Color.lerp(cardHigh, other.cardHigh, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryBright: Color.lerp(primaryBright, other.primaryBright, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      emerald: Color.lerp(emerald, other.emerald, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      crimson: Color.lerp(crimson, other.crimson, t)!,
      navBackground: Color.lerp(navBackground, other.navBackground, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      glowBlue: Color.lerp(glowBlue, other.glowBlue, t)!,
      overlayScrim: Color.lerp(overlayScrim, other.overlayScrim, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension MentoPaletteContext on BuildContext {
  MentoPalette get palette =>
      Theme.of(this).extension<MentoPalette>() ?? MentoPalette.dark;
}
