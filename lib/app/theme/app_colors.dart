import 'package:flutter/material.dart';

/// Siphon Studio palette.
///
/// The design pairs every screen: near-black chassis on dark, paper-white on
/// light, with the accent inverting between them (off-white fill on dark, ink
/// fill on light). Tokens below that depend on the active theme are NOT const
/// — [applyTheme] swaps them and [ThemeController] forces a rebuild.
///
/// Media surfaces are the deliberate exception: thumbnails and the chips that
/// sit on top of them stay dark in both themes, because footage doesn't invert.
class AppColors {
  AppColors._();

  // ========== DARK TOKEN VALUES ==========
  static const Color _darkBackground = Color(0xFF0A0A0C);
  static const Color _darkEditorBackground = Color(0xFF08080A);
  static const Color _darkSurface = Color(0xFF141418);
  static const Color _darkSurfaceAlt = Color(0xFF121216);
  static const Color _darkAccent = Color(0xFFF4F3EF);
  static const Color _darkOnAccent = Color(0xFF0A0A0C);
  static const Color _darkTextPrimary = Color(0xFFF4F3EF);

  // ========== LIGHT TOKEN VALUES ==========
  static const Color _lightBackground = Color(0xFFF7F6F2);
  static const Color _lightEditorBackground = Color(0xFFF0EFEA);
  static const Color _lightSurface = Color(0xFFFFFFFF);
  static const Color _lightSurfaceAlt = Color(0xFFFBFAF7);
  static const Color _lightAccent = Color(0xFF14141A);
  static const Color _lightOnAccent = Color(0xFFF7F6F2);
  static const Color _lightTextPrimary = Color(0xFF14141A);

  // ========== THEME-REACTIVE TOKENS ==========
  static Color background = _darkBackground;
  static Color editorBackground = _darkEditorBackground;
  static Color surface = _darkSurface;
  static Color surfaceAlt = _darkSurfaceAlt;
  static Color accent = _darkAccent;
  static Color onAccent = _darkOnAccent;
  static Color textPrimary = _darkTextPrimary;

  /// Muted text ramp (design: rgba(ink,.55) / .6 / .7).
  static Color textDim = _darkTextPrimary.withValues(alpha: 0.55);
  static Color textDim2 = _darkTextPrimary.withValues(alpha: 0.6);
  static Color textDim3 = _darkTextPrimary.withValues(alpha: 0.7);
  static Color textFaint = _darkTextPrimary.withValues(alpha: 0.42);
  static Color textGhost = _darkTextPrimary.withValues(alpha: 0.35);

  /// Fills and hairlines.
  static Color soft = Colors.white.withValues(alpha: 0.05);
  static Color soft2 = Colors.white.withValues(alpha: 0.04);
  static Color fill = Colors.white.withValues(alpha: 0.06);
  static Color line = Colors.white.withValues(alpha: 0.12);
  static Color hairline = Colors.white.withValues(alpha: 0.07);
  static Color tint = Colors.white.withValues(alpha: 0.1);

  /// Timeline tokens.
  static Color track = Colors.white.withValues(alpha: 0.1);
  static Color trackDim = Colors.white.withValues(alpha: 0.07);
  static Color trackLine = Colors.white.withValues(alpha: 0.5);
  static Color trackLineDim = Colors.white.withValues(alpha: 0.22);

  /// Whatever you are holding — a clip on the track, a layer over it, the
  /// stretch a cut is about to take out.
  ///
  /// Deliberately not the accent. The accent inverts with the theme and is
  /// already spoken for by Export, the chips and the sliders, so on a timeline
  /// full of accent-coloured chrome the selected clip read as one more control
  /// rather than as the thing in your hand. One colour, both themes, used for
  /// nothing else.
  static const Color selection = Color(0xFFF2600C);

  /// Type and marks laid on top of [selection].
  static const Color onSelection = Color(0xFFFFFFFF);

  /// A wash of [selection], for filling a selected region rather than
  /// outlining it.
  static Color selectionTint = selection.withValues(alpha: 0.18);

  /// Chrome that sits over media — constant across themes.
  static const Color mediaScrim = Color(0x990A0A0C);
  static const Color mediaChipText = Color(0xFFF4F3EF);
  static const Color sheetScrim = Color(0xB8060608);

  static bool _isDark = true;
  static bool get isDark => _isDark;

  /// Swap every reactive token for [isDark]. Call before the first build and
  /// on every theme toggle.
  static void applyTheme({required bool isDark}) {
    _isDark = isDark;
    final Color ink = isDark ? _darkTextPrimary : _lightTextPrimary;
    // On dark the veils are white-on-black; on light they are ink-on-paper.
    final Color veil = isDark ? Colors.white : _lightTextPrimary;

    background = isDark ? _darkBackground : _lightBackground;
    editorBackground = isDark ? _darkEditorBackground : _lightEditorBackground;
    surface = isDark ? _darkSurface : _lightSurface;
    surfaceAlt = isDark ? _darkSurfaceAlt : _lightSurfaceAlt;
    accent = isDark ? _darkAccent : _lightAccent;
    onAccent = isDark ? _darkOnAccent : _lightOnAccent;
    textPrimary = ink;

    textDim = ink.withValues(alpha: 0.55);
    textDim2 = ink.withValues(alpha: 0.6);
    textDim3 = ink.withValues(alpha: 0.7);
    textFaint = ink.withValues(alpha: isDark ? 0.42 : 0.5);
    textGhost = ink.withValues(alpha: isDark ? 0.35 : 0.45);

    soft = veil.withValues(alpha: 0.05);
    soft2 = veil.withValues(alpha: 0.04);
    fill = veil.withValues(alpha: 0.06);
    line = veil.withValues(alpha: isDark ? 0.12 : 0.14);
    hairline = veil.withValues(alpha: 0.07);
    tint = veil.withValues(alpha: isDark ? 0.1 : 0.07);

    track = veil.withValues(alpha: isDark ? 0.1 : 0.09);
    trackDim = veil.withValues(alpha: isDark ? 0.07 : 0.05);
    trackLine = veil.withValues(alpha: isDark ? 0.5 : 0.45);
    trackLineDim = veil.withValues(alpha: isDark ? 0.22 : 0.2);
  }

  /// Source badge fills are authored for the dark chassis; on light the
  /// off-white ones would vanish, so they flip to ink (design's `T.sw`).
  static Color swatch(Color authored) =>
      (!_isDark && authored == _darkAccent) ? _lightAccent : authored;

  static Color onSwatch(Color authored) =>
      (!_isDark && authored == _darkAccent) ? _lightOnAccent : _darkOnAccent;
}
