import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/controllers/session_controller.dart';
import '../../../app/controllers/theme_controller.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// Wordmark on the left, Pro pill on the right.
///
/// The theme switch is an addition to the artboard: 2a renders dark and light
/// as a pair, so the design never had to show the control that flips them.
class ShellHeader extends StatelessWidget {
  const ShellHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final session = Get.find<SessionController>();
    final theme = Get.find<ThemeController>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('Siphon', style: AppTextStyles.wordmark),
              const SizedBox(width: 8),
              Text('STUDIO', style: AppTextStyles.wordmarkTag),
            ],
          ),
          const Spacer(),
          Tappable(
            onTap: theme.toggleTheme,
            child: Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.line),
              ),
              child: Icon(
                theme.isDarkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 14,
                color: AppColors.textDim3,
              ),
            ),
          ),
          Obx(
            () => Tappable(
              onTap: session.togglePro,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.textPrimary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      session.proLabel,
                      style: AppTextStyles.mono(
                        size: 10,
                        weight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
