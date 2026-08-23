import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Siphon Studio type: Instrument Sans for everything that reads as language,
/// JetBrains Mono for anything that reads as a measurement — sizes, counts,
/// timecodes, quality labels, source tags.
class AppTextStyles {
  AppTextStyles._();

  static TextStyle sans({
    double size = 13,
    FontWeight weight = FontWeight.w400,
    double? letterSpacing,
    double? height,
    Color? color,
  }) => GoogleFonts.instrumentSans(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: height,
    color: color ?? AppColors.textPrimary,
  );

  static TextStyle mono({
    double size = 10,
    FontWeight weight = FontWeight.w500,
    double? letterSpacing,
    double? height,
    Color? color,
  }) => GoogleFonts.jetBrainsMono(
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: height,
    color: color ?? AppColors.textPrimary,
  );

  // ---- Chrome ----
  static TextStyle get wordmark =>
      sans(size: 19, weight: FontWeight.w700, letterSpacing: -0.4);

  static TextStyle get wordmarkTag => mono(
    size: 9,
    weight: FontWeight.w500,
    letterSpacing: 1.2,
    color: AppColors.textPrimary.withValues(alpha: 0.4),
  );

  // ---- Headings ----
  /// Intake hero — "Paste a link."
  static TextStyle get hero =>
      sans(size: 30, weight: FontWeight.w600, letterSpacing: -1.1, height: 1.1);

  /// Tab titles — "Queue", "Library".
  static TextStyle get screenTitle =>
      sans(size: 26, weight: FontWeight.w600, letterSpacing: -0.8);

  /// Sheet title — "Export".
  static TextStyle get sheetTitle =>
      sans(size: 20, weight: FontWeight.w600, letterSpacing: -0.5);

  /// Section rule — "SOURCES".
  static TextStyle get sectionLabel => mono(
    size: 10,
    weight: FontWeight.w600,
    letterSpacing: 1.3,
    color: AppColors.textGhost,
  );

  // ---- Body ----
  static TextStyle get cardTitle => sans(size: 12.5, weight: FontWeight.w600);
  static TextStyle get itemTitle =>
      sans(size: 13, weight: FontWeight.w600, height: 1.3);
  static TextStyle get tileTitle => sans(size: 11.5, weight: FontWeight.w600);
  static TextStyle get bodyDim =>
      sans(size: 11, height: 1.35, color: AppColors.textFaint);

  // ---- Actions ----
  static TextStyle get buttonLarge => sans(size: 14, weight: FontWeight.w700);
  static TextStyle get buttonPrimary => sans(size: 13, weight: FontWeight.w700);
  static TextStyle get buttonQuiet => sans(size: 13, weight: FontWeight.w600);
  static TextStyle get chip => sans(size: 11, weight: FontWeight.w600);
  static TextStyle get filterChip => sans(size: 11.5, weight: FontWeight.w600);
  static TextStyle get navLabel => sans(size: 10, weight: FontWeight.w600);
  static TextStyle get toolLabel => sans(size: 9, weight: FontWeight.w600);

  // ---- Numerics ----
  static TextStyle get urlField =>
      mono(size: 14, weight: FontWeight.w500, color: AppColors.textPrimary);
  static TextStyle get meta =>
      mono(size: 11, weight: FontWeight.w500, color: AppColors.textFaint);
  static TextStyle get metaSmall =>
      mono(size: 10.5, weight: FontWeight.w500, color: AppColors.textFaint);
  static TextStyle get metaTiny =>
      mono(size: 10, weight: FontWeight.w500, color: AppColors.textGhost);
  static TextStyle get qualityChip => mono(size: 10, weight: FontWeight.w600);
  static TextStyle get badge => mono(size: 9, weight: FontWeight.w700);
  static TextStyle get progress => mono(size: 11, weight: FontWeight.w700);
  static TextStyle get sourceMono => mono(size: 11, weight: FontWeight.w700);
  static TextStyle get shareMono => mono(size: 13, weight: FontWeight.w700);
  static TextStyle get editorEyebrow => mono(
    size: 10,
    weight: FontWeight.w600,
    letterSpacing: 1.1,
    color: AppColors.textPrimary.withValues(alpha: 0.4),
  );
  static TextStyle get timecode => mono(
    size: 9,
    weight: FontWeight.w600,
    color: AppColors.mediaChipText.withValues(alpha: 0.8),
  );
  static TextStyle get clipLabel => mono(
    size: 8,
    weight: FontWeight.w600,
    color: Colors.white.withValues(alpha: 0.75),
  );
  static TextStyle get trackLabel => mono(size: 7.5, weight: FontWeight.w600);
}
