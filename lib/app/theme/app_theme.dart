import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// ThemeData pair. Most widgets read [AppColors] tokens directly (they swap at
/// runtime), so ThemeData mainly covers framework-owned chrome: scaffolds,
/// text selection, bottom sheets.
class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme => _build(
    brightness: Brightness.dark,
    background: const Color(0xFF0A0A0C),
    surface: const Color(0xFF141418),
    accent: const Color(0xFFF4F3EF),
    onAccent: const Color(0xFF0A0A0C),
    ink: const Color(0xFFF4F3EF),
  );

  static ThemeData get lightTheme => _build(
    brightness: Brightness.light,
    background: const Color(0xFFF7F6F2),
    surface: const Color(0xFFFFFFFF),
    accent: const Color(0xFF14141A),
    onAccent: const Color(0xFFF7F6F2),
    ink: const Color(0xFF14141A),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color surface,
    required Color accent,
    required Color onAccent,
    required Color ink,
  }) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: accent,
            brightness: brightness,
          ).copyWith(
            surface: surface,
            primary: accent,
            onPrimary: onAccent,
            onSurface: ink,
          ),
      textTheme: GoogleFonts.instrumentSansTextTheme(
        base.textTheme,
      ).apply(bodyColor: ink, displayColor: ink),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.25),
        selectionHandleColor: accent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
    );
  }
}
