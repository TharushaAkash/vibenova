import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Responsive width breakpoint separating Mobile (`< 840`) and Desktop (`>= 840`).
const double kDesktopBreakpoint = 840.0;

/// Core OLED palette constants matching the Liquid Glass dark aesthetic (`ss/`).
class VibeColors {
  static const Color background = Color(0xFF000000);
  static const Color surface = Color(0xFF141416);
  static const Color surfaceElevated = Color(0xFF1C1C20);
  static const Color glassFill = Color(0x991C1C20);
  static const Color liteChromeFill = Color(0xFF18181C);
  static const Color borderSubtle = Color(0x18FFFFFF);
  static const Color glassRim = Color(0x2BFFFFFF);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF71717A);
}

/// Builds the VibeNova OLED dark [ThemeData] parameterized by the user's chosen
/// accent colour swatch, using `Unbounded` for bold display headers and
/// `Figtree` for crisp UI typography (SIL OFL 1.1, matching `ss/`).
ThemeData buildVibeNovaTheme(Color accent) {
  final scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: Colors.black,
    secondary: accent,
    onSecondary: Colors.black,
    surface: VibeColors.surface,
    onSurface: VibeColors.textPrimary,
    outline: VibeColors.borderSubtle,
  );

  final figtreeFamily = GoogleFonts.figtree().fontFamily;
  final baseText = ThemeData.dark().textTheme.apply(
        fontFamily: figtreeFamily,
        bodyColor: VibeColors.textPrimary,
        displayColor: VibeColors.textPrimary,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: VibeColors.background,
    colorScheme: scheme,
    canvasColor: VibeColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: VibeColors.textPrimary,
    ),
    cardTheme: CardThemeData(
      color: VibeColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: VibeColors.borderSubtle),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: VibeColors.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      inactiveTrackColor: Colors.white.withValues(alpha: 0.16),
      thumbColor: Colors.white,
      trackHeight: 3.5,
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return accent;
        return Colors.white.withValues(alpha: 0.18);
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return Colors.white.withValues(alpha: 0.12);
          }
          if (states.contains(WidgetState.pressed)) {
            return accent.withValues(alpha: 0.85);
          }
          return accent;
        }),
        foregroundColor: WidgetStateProperty.all(Colors.black),
        overlayColor: WidgetStateProperty.all(
          Colors.black.withValues(alpha: 0.12),
        ),
        textStyle: WidgetStateProperty.all(
          const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return VibeColors.surfaceElevated;
          }
          return VibeColors.surface;
        }),
        foregroundColor: WidgetStateProperty.all(Colors.white),
        overlayColor: WidgetStateProperty.all(
          Colors.white.withValues(alpha: 0.10),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(Colors.white),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return Colors.white.withValues(alpha: 0.12);
          }
          return Colors.transparent;
        }),
        side: WidgetStateProperty.all(
          BorderSide(color: Colors.white.withValues(alpha: 0.24)),
        ),
        overlayColor: WidgetStateProperty.all(
          Colors.white.withValues(alpha: 0.10),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(Colors.white),
        overlayColor: WidgetStateProperty.all(
          Colors.white.withValues(alpha: 0.10),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white.withValues(alpha: 0.18);
          }
          return VibeColors.surface;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return VibeColors.textSecondary;
        }),
        side: WidgetStateProperty.all(
          BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        overlayColor: WidgetStateProperty.all(
          Colors.white.withValues(alpha: 0.08),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: VibeColors.surface,
      selectedColor: Colors.white,
      labelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.black,
        fontWeight: FontWeight.w700,
      ),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
      shape: const StadiumBorder(),
    ),
    textTheme: baseText.copyWith(
      headlineLarge: GoogleFonts.unbounded(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: VibeColors.textPrimary,
      ),
      headlineMedium: GoogleFonts.unbounded(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: VibeColors.textPrimary,
      ),
      titleLarge: GoogleFonts.figtree(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: VibeColors.textPrimary,
      ),
      titleMedium: GoogleFonts.figtree(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: VibeColors.textPrimary,
      ),
      bodyMedium: GoogleFonts.figtree(
        fontSize: 14,
        color: VibeColors.textPrimary,
      ),
      bodySmall: GoogleFonts.figtree(
        fontSize: 12,
        color: VibeColors.textSecondary,
      ),
    ),
  );
}
