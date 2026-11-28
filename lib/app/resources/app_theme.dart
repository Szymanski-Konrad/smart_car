import 'package:flutter/material.dart';

/// App theme built from three semantic base colors:
///   primary   – icy blue  (normal/interactive)
///   secondary – amber     (warning)
///   error     – red       (danger)
abstract class AppTheme {
  AppTheme._();

  // ── 3 base colors ────────────────────────────────────────────────────────
  static const primary   = Color(0xFF4A9CC7); // icy blue
  static const secondary = Color(0xFFEF8354); // amber-orange (warning)
  static const error     = Color(0xFFDF3B57); // red (danger)

  // ── Surface layers derived from primary ──────────────────────────────────
  static const _bg        = Color(0xFF0E1117);
  static const _surface   = Color(0xFF161B27);
  static const _surface2  = Color(0xFF1D2333);
  static const _surface3  = Color(0xFF242C40);
  static const _surface4  = Color(0xFF2C3650);

  // ── Text / icon tones ────────────────────────────────────────────────────
  static const _onSurface        = Color(0xFFE2E8F0);
  static const _onSurfaceVariant = Color(0xFF94A3B8);
  static const _outline          = Color(0xFF3D4E6A);
  static const _outlineVariant   = Color(0xFF2A3650);

  // ── Full theme ───────────────────────────────────────────────────────────
  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,

      // Primary (blue)
      primary: primary,
      onPrimary: Color(0xFF003349),
      primaryContainer: Color(0xFF00507A),
      onPrimaryContainer: Color(0xFFCBE6FF),

      // Secondary (orange / warning)
      secondary: secondary,
      onSecondary: Color(0xFF4A1800),
      secondaryContainer: Color(0xFF6B2D00),
      onSecondaryContainer: Color(0xFFFFDBC8),

      // Tertiary (green / ok state)
      tertiary: Color(0xFF4ADE80),
      onTertiary: Color(0xFF003620),
      tertiaryContainer: Color(0xFF005230),
      onTertiaryContainer: Color(0xFF9DF0BB),

      // Error (red / danger)
      error: error,
      onError: Color(0xFF690022),
      errorContainer: Color(0xFF930032),
      onErrorContainer: Color(0xFFFFB3BF),

      // Surfaces
      surface: _surface,
      onSurface: _onSurface,
      surfaceContainerLowest: _bg,
      surfaceContainerLow: _surface,
      surfaceContainer: _surface2,
      surfaceContainerHigh: _surface3,
      surfaceContainerHighest: _surface4,
      onSurfaceVariant: _onSurfaceVariant,

      // Outlines / dividers
      outline: _outline,
      outlineVariant: _outlineVariant,

      // Misc
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: _onSurface,
      onInverseSurface: _bg,
      inversePrimary: Color(0xFF1A5E8A),
    ),

    scaffoldBackgroundColor: _bg,

    // ── AppBar ───────────────────────────────────────────────────────────
    appBarTheme: const AppBarTheme(
      backgroundColor: _bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyle(
        color: _onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.1,
      ),
      iconTheme: IconThemeData(color: _onSurfaceVariant),
    ),

    // ── Cards ────────────────────────────────────────────────────────────
    cardTheme: CardThemeData(
      elevation: 0,
      color: _surface2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        side: BorderSide(color: _outlineVariant, width: 1),
      ),
    ),

    // ── Buttons ──────────────────────────────────────────────────────────
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Color(0xFF003349),
        minimumSize: Size.fromHeight(44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        textStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),

    // ── ListTile ─────────────────────────────────────────────────────────
    listTileTheme: const ListTileThemeData(
      iconColor: _onSurfaceVariant,
      tileColor: Colors.transparent,
    ),

    // ── Divider ──────────────────────────────────────────────────────────
    dividerTheme: const DividerThemeData(
      color: _outlineVariant,
      thickness: 1,
      space: 1,
    ),

    // ── Switch ───────────────────────────────────────────────────────────
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? primary : _onSurfaceVariant,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Color(0xFF00507A)
            : _surface3,
      ),
    ),

    // ── Progress indicator ───────────────────────────────────────────────
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: _outlineVariant,
    ),

    // ── SnackBar ─────────────────────────────────────────────────────────
    snackBarTheme: SnackBarThemeData(
      backgroundColor: _surface4,
      contentTextStyle: const TextStyle(color: _onSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      behavior: SnackBarBehavior.floating,
    ),

    // ── Text ─────────────────────────────────────────────────────────────
    textTheme: const TextTheme(
      displayLarge:  TextStyle(color: _onSurface),
      displayMedium: TextStyle(color: _onSurface),
      displaySmall:  TextStyle(color: _onSurface),
      headlineLarge:  TextStyle(color: _onSurface, fontWeight: FontWeight.w700),
      headlineMedium: TextStyle(color: _onSurface, fontWeight: FontWeight.w700),
      headlineSmall:  TextStyle(color: _onSurface, fontWeight: FontWeight.w700),
      titleLarge:  TextStyle(color: _onSurface,  fontWeight: FontWeight.w700, fontSize: 20),
      titleMedium: TextStyle(color: _onSurface,  fontWeight: FontWeight.w600, fontSize: 16),
      titleSmall:  TextStyle(color: _onSurface,  fontWeight: FontWeight.w600, fontSize: 13, letterSpacing: 0.4),
      bodyLarge:   TextStyle(color: Color(0xFFCBD5E1), fontSize: 16),
      bodyMedium:  TextStyle(color: Color(0xFFCBD5E1), fontSize: 14),
      bodySmall:   TextStyle(color: _onSurfaceVariant, fontSize: 12),
      labelLarge:  TextStyle(color: _onSurface,  fontWeight: FontWeight.w600, fontSize: 14),
      labelMedium: TextStyle(color: _onSurfaceVariant, fontSize: 12),
      labelSmall:  TextStyle(color: _onSurfaceVariant, fontSize: 10),
    ),
  );
}
