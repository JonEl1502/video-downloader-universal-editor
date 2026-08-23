import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'tappable.dart';

/// What a tab says when it has nothing yet. Every list in the app has one —
/// an empty screen with no explanation reads as a failure.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 48),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyles.sans(
            size: 15,
            weight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          style: AppTextStyles.sans(
            size: 12.5,
            height: 1.5,
            color: AppColors.textDim,
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          Tappable(
            onTap: onAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                actionLabel!,
                style: AppTextStyles.buttonQuiet.copyWith(
                  color: AppColors.onAccent,
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
