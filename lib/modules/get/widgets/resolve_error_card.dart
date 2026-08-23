import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// Why a link did not resolve. Two shapes: a link that simply did not work,
/// and a page we would need an extractor service for — the second is a
/// configuration gap, not the user's mistake, so it says so.
class ResolveErrorCard extends StatelessWidget {
  const ResolveErrorCard({
    super.key,
    required this.message,
    required this.isExtractorGap,
    required this.onDismiss,
  });

  final String message;
  final bool isExtractorGap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(13, 12, 9, 12),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.line),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isExtractorGap
              ? Icons.extension_outlined
              : Icons.error_outline_rounded,
          size: 16,
          color: AppColors.textDim3,
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isExtractorGap ? 'Needs an extractor' : 'Could not fetch',
                style: AppTextStyles.sans(size: 12, weight: FontWeight.w700),
              ),
              const SizedBox(height: 3),
              Text(message, style: AppTextStyles.bodyDim),
            ],
          ),
        ),
        Tappable(
          onTap: onDismiss,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Icon(Icons.close, size: 14, color: AppColors.textGhost),
          ),
        ),
      ],
    ),
  );
}
