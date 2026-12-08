import 'package:material_ui/material_ui.dart';

/// Brand palette (REQUIREMENTS 8, TECH_STACK 8).
abstract final class AppColors {
  static const ink = Color(0xFF141414);
  static const paper = Color(0xFFF3F2EE);
  static const accent = Color(0xFFFF4D2E);

  static const lightBackground = Color(0xFFFAFAF8);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightMuted = Color(0xFF6B6862);
  static const lightLine = Color(0xFFE7E5E0);

  // Dark theme "Dim": warm charcoal, not near-black (spec 011).
  static const darkBackground = Color(0xFF1C1B19);
  static const darkSurface = Color(0xFF262522);
  static const darkRaised = Color(0xFF302E2B);
  static const darkText = Color(0xFFF0EDE7);
  static const darkMuted = Color(0xFFABA69D);
  static const darkLine = Color(0xFF3A3835);

  /// Diary paper; stays light in both themes.
  static const pagePaper = Color(0xFFFCFBF8);

  /// Background around the diary paper.
  static const lightDesk = Color(0xFFEEECE7);
}

const displayFont = 'SpaceGrotesk';

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark
      ? AppColors.darkBackground
      : AppColors.lightBackground;
  final surface = dark ? AppColors.darkSurface : AppColors.lightSurface;
  final text = dark ? AppColors.darkText : AppColors.ink;
  final muted = dark ? AppColors.darkMuted : AppColors.lightMuted;
  final line = dark ? AppColors.darkLine : AppColors.lightLine;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: text,
    onPrimary: background,
    secondary: AppColors.accent,
    onSecondary: Colors.white,
    error: const Color(0xFFC62828),
    onError: Colors.white,
    surface: background,
    onSurface: text,
    onSurfaceVariant: muted,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: dark ? AppColors.darkRaised : surface,
    outline: line,
    outlineVariant: line,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    splashFactory: InkSparkle.splashFactory,
  );

  TextStyle? display(TextStyle? s, {FontWeight weight = FontWeight.w600}) =>
      s?.copyWith(
        fontFamily: displayFont,
        fontWeight: weight,
        letterSpacing: -0.3,
      );

  final t = base.textTheme;
  return base.copyWith(
    textTheme: t
        .copyWith(
          displaySmall: display(t.displaySmall),
          headlineLarge: display(t.headlineLarge),
          headlineMedium: display(t.headlineMedium),
          headlineSmall: display(t.headlineSmall),
          titleLarge: display(t.titleLarge),
          titleMedium: display(t.titleMedium, weight: FontWeight.w500),
        )
        .apply(bodyColor: text, displayColor: text),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: t.titleLarge?.copyWith(
        fontFamily: displayFont,
        fontWeight: FontWeight.w600,
        color: text,
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      side: BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      labelStyle: TextStyle(color: text, fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: text,
        foregroundColor: background,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: text, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: text,
      contentTextStyle: TextStyle(color: background),
    ),
  );
}
