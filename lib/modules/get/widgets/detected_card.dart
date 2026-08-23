import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/pill_chip.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../app/widgets/tappable.dart';
import '../../../data/models/detected_media.dart';
import '../../../data/models/media_rendition.dart';

/// What the resolver found: a preview, the real renditions it offers, and the
/// commitment to start. Its accent-weight border is what marks it as the live
/// result among the quieter cards around it.
class DetectedCard extends StatelessWidget {
  const DetectedCard({
    super.key,
    required this.media,
    required this.selected,
    required this.onSelect,
    required this.downloadCta,
    required this.onDownload,
  });

  final DetectedMedia media;
  final MediaRendition selected;
  final ValueChanged<MediaRendition> onSelect;
  final String downloadCta;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.5)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PosterImage(
          gradient: media.thumb.map((c) => c.toARGB32()).toList(),
          width: 58,
          height: 78,
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            selected.width != null && selected.height != null
                ? '${selected.width}×${selected.height}'
                : selected.kind.name,
            style: AppTextStyles.mono(
              size: 7.5,
              weight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.tint,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      media.source.toUpperCase(),
                      style: AppTextStyles.badge.copyWith(
                        color: AppColors.textDim3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      media.metaFor(selected),
                      style: AppTextStyles.metaTiny,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                media.title,
                style: AppTextStyles.itemTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: media.renditions
                    .map(
                      (r) => PillChip(
                        label: r.label,
                        mono: true,
                        selected: r.label == selected.label,
                        radius: 8,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        onTap: () => onSelect(r),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
              Tappable(
                onTap: onDownload,
                child: Container(
                  width: double.infinity,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    downloadCta,
                    style: AppTextStyles.sans(
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: AppColors.onAccent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
