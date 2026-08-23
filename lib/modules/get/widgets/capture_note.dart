import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/dashed_border.dart';

/// Ambient capture. The clipboard half is live — Siphon checks every time it
/// comes forward. The share-sheet half needs a native share target, which is
/// a platform build step rather than something the Dart side can switch on.
class CaptureNote extends StatelessWidget {
  const CaptureNote({super.key});

  @override
  Widget build(BuildContext context) => DashedBorder(
    color: AppColors.textPrimary.withValues(alpha: 0.14),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.content_paste_search,
            size: 17,
            color: AppColors.textPrimary,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Clipboard watch is on', style: AppTextStyles.cardTitle),
                const SizedBox(height: 2),
                Text(
                  'Copy a link anywhere, come back, and Siphon offers it.',
                  style: AppTextStyles.bodyDim,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
