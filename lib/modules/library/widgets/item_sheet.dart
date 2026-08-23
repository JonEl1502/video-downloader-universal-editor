import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../app/widgets/tappable.dart';
import '../../../data/models/library_item.dart';
import '../../../app/widgets/confirm_delete.dart';

/// What you can do with one saved file: send it somewhere, put it in the
/// camera roll, or get rid of it.
class ItemSheet extends StatelessWidget {
  const ItemSheet({
    super.key,
    required this.item,
    required this.meta,
    required this.onShare,
    required this.onSaveToGallery,
    required this.onDelete,
  });

  final LibraryItem item;
  final String meta;
  final Future<void> Function() onShare;
  final Future<void> Function() onSaveToGallery;
  final Future<void> Function() onDelete;

  static Future<void> show({
    required LibraryItem item,
    required String meta,
    required Future<void> Function() onShare,
    required Future<void> Function() onSaveToGallery,
    required Future<void> Function() onDelete,
  }) => Get.bottomSheet<void>(
    ItemSheet(
      item: item,
      meta: meta,
      onShare: onShare,
      onSaveToGallery: onSaveToGallery,
      onDelete: onDelete,
    ),
    isScrollControlled: true,
    barrierColor: AppColors.sheetScrim,
  );

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      20 + MediaQuery.paddingOf(context).bottom,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.textPrimary.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            PosterImage(
              posterPath: item.posterPath,
              gradient: item.thumb,
              width: 46,
              height: 46,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: AppTextStyles.sans(
                      size: 14,
                      weight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(meta, style: AppTextStyles.metaSmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Row(
          icon: Icons.ios_share,
          label: 'Share',
          onTap: () async {
            Get.back<void>();
            await onShare();
          },
        ),
        _Row(
          icon: Icons.photo_library_outlined,
          label: 'Save to camera roll',
          onTap: () async {
            Get.back<void>();
            await onSaveToGallery();
          },
        ),
        _Row(
          icon: Icons.delete_outline,
          label: 'Delete from Siphon',
          onTap: () => _confirmDelete(context),
        ),
      ],
    ),
  );

  void _confirmDelete(BuildContext context) {
    Get.back<void>();
    ConfirmDelete.show(title: item.title, onConfirm: onDelete);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.textDim3),
          const SizedBox(width: 13),
          Text(
            label,
            style: AppTextStyles.sans(size: 13, weight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
