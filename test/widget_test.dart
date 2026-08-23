import 'package:all_video_downloader/app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accent inverts with the theme', () {
    AppColors.applyTheme(isDark: true);
    final darkAccent = AppColors.accent;
    final darkOnAccent = AppColors.onAccent;

    AppColors.applyTheme(isDark: false);

    expect(AppColors.accent, isNot(darkAccent));
    expect(AppColors.onAccent, isNot(darkOnAccent));
  });

  test('off-white source badges flip to ink on light', () {
    const offWhite = Color(0xFFF4F3EF);
    const pink = Color(0xFFF0A5C0);

    AppColors.applyTheme(isDark: true);
    expect(AppColors.swatch(offWhite), offWhite);

    AppColors.applyTheme(isDark: false);
    expect(AppColors.swatch(offWhite), isNot(offWhite));
    // Colour badges are legible on both chassis and stay as authored.
    expect(AppColors.swatch(pink), pink);
  });
}
