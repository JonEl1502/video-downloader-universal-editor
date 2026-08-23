import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// Offers the link that is already on the clipboard. This is the visible half
/// of the clipboard watch — it appears on launch and every time the app comes
/// forward holding something new.
class ClipboardPrompt extends StatelessWidget {
  const ClipboardPrompt({
    super.key,
    required this.link,
    required this.onAccept,
    required this.onDismiss,
  });

  final String link;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(13, 11, 9, 11),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.35)),
    ),
    child: Row(
      children: [
        Icon(Icons.content_paste_rounded, size: 15, color: AppColors.textDim3),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Link on your clipboard',
                style: AppTextStyles.sans(size: 11.5, weight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                link,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.metaTiny,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tappable(
          onTap: onAccept,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Use it',
              style: AppTextStyles.sans(
                size: 11,
                weight: FontWeight.w700,
                color: AppColors.onAccent,
              ),
            ),
          ),
        ),
        Tappable(
          onTap: onDismiss,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Icon(Icons.close, size: 14, color: AppColors.textGhost),
          ),
        ),
      ],
    ),
  );
}
