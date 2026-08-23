import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/tappable.dart';

/// Extractor maintenance.
///
/// Sites change their private endpoints constantly, and when one does, the
/// platform simply stops resolving. yt-dlp ships fixes within days, so pulling
/// a newer copy is the single most likely thing to bring a dead source back —
/// without waiting for an app release.
class ExtractorCard extends StatelessWidget {
  const ExtractorCard({
    super.key,
    required this.version,
    required this.isUpdating,
    required this.onUpdate,
  });

  /// Null until it has been checked — checking starts the runtime, so it is
  /// never done on the user's behalf.
  final String? version;
  final bool isUpdating;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hairline),
    ),
    child: Row(
      children: [
        Icon(Icons.extension_outlined, size: 17, color: AppColors.textPrimary),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Extractors', style: AppTextStyles.cardTitle),
              const SizedBox(height: 2),
              Text(
                version == null
                    ? 'If a site stopped working, update and try again.'
                    : 'yt-dlp $version',
                style: version == null
                    ? AppTextStyles.bodyDim
                    : AppTextStyles.metaTiny,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tappable(
          onTap: isUpdating ? null : onUpdate,
          child: Container(
            height: 30,
            width: 78,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.line),
            ),
            child: isUpdating
                ? SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: AppColors.textDim3,
                    ),
                  )
                : Text(
                    'Update',
                    style: AppTextStyles.sans(
                      size: 11.5,
                      weight: FontWeight.w600,
                      color: AppColors.textDim3,
                    ),
                  ),
          ),
        ),
      ],
    ),
  );
}
