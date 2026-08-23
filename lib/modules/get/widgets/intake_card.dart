import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// The single hero field: link in, clipboard or fetch out.
class IntakeCard extends StatelessWidget {
  const IntakeCard({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.isResolving,
    required this.onPaste,
    required this.onFetch,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;

  /// While true the Fetch button becomes a spinner and both actions are inert.
  final bool isResolving;

  final VoidCallback onPaste;
  final VoidCallback onFetch;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.08)),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Icon(Icons.link, size: 15, color: AppColors.textGhost),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: AppTextStyles.urlField,
                cursorColor: AppColors.accent,
                cursorWidth: 1.5,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => onFetch(),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: hint,
                  hintStyle: AppTextStyles.urlField.copyWith(
                    color: AppColors.textGhost,
                  ),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              Tappable(
                onTap: () => controller.clear(),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.close,
                    size: 15,
                    color: AppColors.textGhost,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Tappable(
                onTap: isResolving ? null : onPaste,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    'Paste clipboard',
                    style: AppTextStyles.buttonQuiet.copyWith(
                      color: isResolving
                          ? AppColors.textDim
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tappable(
                onTap: isResolving ? null : onFetch,
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: isResolving
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: AppColors.onAccent,
                          ),
                        )
                      : Text(
                          'Fetch',
                          style: AppTextStyles.buttonPrimary.copyWith(
                            color: AppColors.onAccent,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
