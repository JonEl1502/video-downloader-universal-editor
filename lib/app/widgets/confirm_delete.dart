import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'tappable.dart';

/// Ask before removing something for good.
///
/// Every delete in the app goes through here — a file off the device, a clip
/// off the track, a layer off the stack. The wording changes; the pause before
/// something disappears does not.
class ConfirmDelete {
  ConfirmDelete._();

  static Future<void> show({
    required String title,
    required Future<void> Function() onConfirm,
    String heading = 'Delete this file?',
    String? body,
    String confirmLabel = 'Delete',
  }) => Get.dialog<void>(
    Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              heading,
              style: AppTextStyles.sans(
                size: 16,
                weight: FontWeight.w600,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body ??
                  '$title will be removed from this device. This cannot be '
                      'undone.',
              style: AppTextStyles.sans(
                size: 12.5,
                height: 1.45,
                color: AppColors.textDim,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Tappable(
                  onTap: () => Get.back<void>(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      'Keep',
                      style: AppTextStyles.buttonQuiet.copyWith(
                        color: AppColors.textDim3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tappable(
                  onTap: () async {
                    Get.back<void>();
                    await onConfirm();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      confirmLabel,
                      style: AppTextStyles.buttonQuiet.copyWith(
                        color: AppColors.onAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
