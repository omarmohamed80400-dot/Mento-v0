import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

// Widgets import this file for theme helpers; re-export the palette extension
// (`context.palette`) so a single import is enough.
export 'app_colors.dart';

/// Mento's visual system: Obsidian dark and Cloud light themes with
/// Changa headings, Rubik body copy, and Arabic-first fallbacks.
class AppTheme {
  AppTheme._();

  static ThemeData get dark => _build(Brightness.dark, MentoPalette.dark);
  static ThemeData get light => _build(Brightness.light, MentoPalette.light);

  static ThemeData _build(Brightness brightness, MentoPalette p) {
    final bool isDark = brightness == Brightness.dark;

    final TextTheme baseText = ThemeData(
      brightness: brightness,
      useMaterial3: true,
    ).textTheme;

    // Rubik carries Latin body copy; Changa is appended as the Arabic fallback
    // because Rubik does not ship Arabic glyphs.
    final TextTheme body = GoogleFonts.rubikTextTheme(baseText).apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
      fontFamilyFallback: const ['Changa'],
    );

    TextStyle heading(double size, {FontWeight weight = FontWeight.w700}) {
      return GoogleFonts.changa(
        fontSize: size,
        fontWeight: weight,
        color: p.textPrimary,
        height: 1.18,
      ).copyWith(fontFamilyFallback: const ['Rubik']);
    }

    final TextTheme textTheme = body.copyWith(
      displayLarge: heading(40),
      displayMedium: heading(36),
      displaySmall: heading(32),
      headlineLarge: heading(30),
      headlineMedium: heading(26),
      headlineSmall: heading(22),
      titleLarge: heading(20),
      titleMedium: heading(17, weight: FontWeight.w600),
      titleSmall: heading(15, weight: FontWeight.w600),
      bodyLarge: body.bodyLarge?.copyWith(fontSize: 16, height: 1.5),
      bodyMedium: body.bodyMedium?.copyWith(fontSize: 14.5, height: 1.45),
      bodySmall: body.bodySmall?.copyWith(fontSize: 12.5, height: 1.4),
      labelLarge: body.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      labelMedium: body.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: body.labelSmall?.copyWith(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
    );

    final ColorScheme scheme = ColorScheme(
      brightness: brightness,
      primary: AppColors.royalBlue,
      onPrimary: Colors.white,
      primaryContainer: p.primarySoft,
      onPrimaryContainer: p.textPrimary,
      secondary: p.cyan,
      onSecondary: isDark ? AppColors.obsidian : Colors.white,
      secondaryContainer: p.infoSoft,
      onSecondaryContainer: p.textPrimary,
      tertiary: p.amber,
      onTertiary: isDark ? AppColors.obsidian : Colors.white,
      tertiaryContainer: p.warningSoft,
      onTertiaryContainer: p.textPrimary,
      error: p.crimson,
      onError: Colors.white,
      errorContainer: p.dangerSoft,
      onErrorContainer: p.textPrimary,
      surface: p.card,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      outline: p.border,
      outlineVariant: p.border,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: p.textPrimary,
      onInverseSurface: p.background,
      inversePrimary: AppColors.electricCyan,
      surfaceTint: Colors.transparent,
    );

    final SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: p.navBackground,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.card,
      fontFamily: 'Rubik',
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[p],
      dividerColor: p.border,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: p.textPrimary,
        centerTitle: false,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: heading(22),
        iconTheme: IconThemeData(color: p.textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.inputFill,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: p.textMuted),
        labelStyle: textTheme.bodyMedium?.copyWith(color: p.textSecondary),
        floatingLabelStyle: textTheme.labelMedium?.copyWith(color: p.cyan),
        prefixIconColor: p.textSecondary,
        suffixIconColor: p.textSecondary,
        errorStyle: textTheme.bodySmall?.copyWith(color: p.crimson),
        errorMaxLines: 2,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.cyan, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.crimson),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.crimson, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.royalBlue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.royalBlue.withValues(alpha: 0.38),
          disabledForegroundColor: Colors.white70,
          minimumSize: const Size.fromHeight(54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            color: Colors.white,
            fontSize: 16,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: p.borderStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.cyan,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
      ),
      iconTheme: IconThemeData(color: p.textSecondary, size: 22),
      chipTheme: ChipThemeData(
        backgroundColor: p.card,
        selectedColor: AppColors.royalBlue,
        disabledColor: p.card,
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        labelStyle: textTheme.labelMedium?.copyWith(color: p.textSecondary),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: Colors.white,
        ),
        checkmarkColor: Colors.white,
        showCheckmark: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: p.border),
        ),
        titleTextStyle: heading(20),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: p.textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        modalBackgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: p.borderStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? p.cardHigh : const Color(0xFF0F172A),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.royalBlue;
          }
          return p.borderStrong.withValues(alpha: isDark ? 0.65 : 0.8);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.cyan,
        linearTrackColor: p.border,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.cardHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border),
        ),
        textStyle: textTheme.bodyMedium,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.textSecondary,
        textColor: p.textPrimary,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: p.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.cyan,
        selectionColor: AppColors.royalBlue.withValues(alpha: 0.35),
        selectionHandleColor: p.cyan,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.cardHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        textStyle: textTheme.bodySmall?.copyWith(color: p.textPrimary),
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: const <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

/// Reusable decoration for the rounded, hairline-bordered cards used across
/// the Focus, Tasks, and Shield screens.
BoxDecoration mentoCardDecoration(
  MentoPalette p, {
  Color? color,
  double radius = 22,
  bool highlight = false,
}) {
  return BoxDecoration(
    color: color ?? p.card,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: highlight ? p.primary.withValues(alpha: 0.65) : p.border,
    ),
    boxShadow: p.isDark
        ? null
        : <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
  );
}
