import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../data/models/library_item.dart';

/// A saved item: its real poster frame, runtime, and where it came from.
class LibraryTile extends StatelessWidget {
  const LibraryTile({
    super.key,
    required this.item,
    required this.meta,
    required this.durationLabel,
    required this.onTap,
    required this.onLongPress,
    required this.onShare,
    required this.onEdit,
    required this.onDelete,
  });

  final LibraryItem item;
  final String meta;
  final String? durationLabel;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    onLongPress: onLongPress,
    behavior: HitTestBehavior.opaque,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PosterImage(
          posterPath: item.posterPath,
          gradient: item.thumb,
          height: 172,
          radius: 14,
          child: Stack(
            children: [
              if (durationLabel != null)
                Positioned(
                  left: 9,
                  bottom: 9,
                  child: MediaChip(
                    label: durationLabel!,
                    style: AppTextStyles.mono(
                      size: 9,
                      weight: FontWeight.w600,
                      color: AppColors.mediaChipText,
                    ),
                  ),
                ),
              Positioned(
                right: 9,
                top: 9,
                child: MediaChip(
                  radius: 5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  label: item.isEdited ? 'EDIT' : item.sourceMono,
                  style: AppTextStyles.mono(
                    size: 8.5,
                    weight: FontWeight.w700,
                    color: AppColors.mediaChipText.withValues(alpha: 0.85),
                  ),
                ),
              ),
              if (item.isPlayable)
                Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.mediaScrim,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 20,
                      color: Color(0xFFF4F3EF),
                    ),
                  ),
                ),
              // The two things you actually do with a saved file, one tap
              // away instead of behind a long-press.
              Positioned(
                right: 8,
                bottom: 8,
                child: Row(
                  children: [
                    _TileAction(icon: Icons.ios_share, onTap: onShare),
                    const SizedBox(width: 6),
                    _TileAction(icon: Icons.tune, onTap: onEdit),
                    const SizedBox(width: 6),
                    _TileAction(icon: Icons.delete_outline, onTap: onDelete),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Text(
          item.title,
          style: AppTextStyles.tileTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(meta, style: AppTextStyles.metaTiny),
      ],
    ),
  );
}

class _TileAction extends StatelessWidget {
  const _TileAction({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    // The tile itself is tappable, so these have to swallow their hits.
    behavior: HitTestBehavior.opaque,
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.mediaScrim,
      ),
      child: Icon(icon, size: 14, color: AppColors.mediaChipText),
    ),
  );
}
