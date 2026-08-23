import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// One place for the short messages the app talks back with, styled like the
/// rest of the chassis rather than like a stock Material snackbar.
class AppNotice {
  AppNotice._();

  static void show(String message, {String? title, bool isError = false}) {
    if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
    Get.rawSnackbar(
      messageText: Text(
        message,
        style: AppTextStyles.sans(size: 12.5, height: 1.4),
      ),
      titleText: title == null
          ? null
          : Text(
              title,
              style: AppTextStyles.sans(size: 12.5, weight: FontWeight.w700),
            ),
      backgroundColor: AppColors.surface,
      borderColor: isError
          ? AppColors.textPrimary.withValues(alpha: 0.5)
          : AppColors.line,
      borderWidth: 1,
      borderRadius: 14,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      snackPosition: SnackPosition.BOTTOM,
      duration: Duration(seconds: isError ? 5 : 3),
      animationDuration: const Duration(milliseconds: 220),
    );
  }
}
