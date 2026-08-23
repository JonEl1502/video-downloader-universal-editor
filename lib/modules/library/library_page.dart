import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import '../../app/widgets/empty_state.dart';
import '../../app/widgets/pill_chip.dart';
import '../../data/models/library_item.dart';
import 'library_controller.dart';
import '../../app/widgets/confirm_delete.dart';
import '../../app/widgets/tappable.dart';
import 'widgets/projects_sheet.dart';
import 'widgets/item_sheet.dart';
import 'widgets/library_tile.dart';

/// Library tab — everything saved, two across.
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<LibraryController>();

    return RefreshIndicator(
      onRefresh: c.rescan,
      color: AppColors.accent,
      backgroundColor: AppColors.surface,
      child: Obx(
        () => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('Library', style: AppTextStyles.screenTitle),
                const Spacer(),
                // Work in progress is worth more than the exports it has not
                // become yet, and it needs a door of its own.
                Tappable(
                  onTap: ProjectsSheet.show,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
                    decoration: BoxDecoration(
                      color: AppColors.soft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.movie_filter_outlined,
                          size: 13,
                          color: AppColors.textDim3,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Projects',
                          style: AppTextStyles.sans(
                            size: 11,
                            weight: FontWeight.w600,
                            color: AppColors.textDim3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(c.summary, style: AppTextStyles.meta),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < c.filters.length; i++) ...[
                    if (i > 0) const SizedBox(width: 7),
                    PillChip(
                      label: c.filters[i],
                      selected: c.filter.value == c.filters[i],
                      bordered: false,
                      radius: 999,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      textStyle: AppTextStyles.filterChip,
                      onTap: () => c.setFilter(c.filters[i]),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (c.items.isEmpty)
              EmptyState(
                title: c.isEmpty
                    ? 'Nothing saved yet'
                    : 'No ${c.filter.value.toLowerCase()} here',
                body: c.isEmpty
                    ? 'Downloads land here as real files on this device. '
                          'Pull down to rescan.'
                    : 'Try another filter, or save something new from the '
                          'Get tab.',
                actionLabel: c.isEmpty ? 'Go to Get' : null,
                onAction: c.isEmpty ? c.goToIntake : null,
              )
            else
              GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: c.items.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 224,
                ),
                itemBuilder: (context, i) {
                  final item = c.items[i];
                  return LibraryTile(
                    item: item,
                    meta: c.metaFor(item),
                    durationLabel: c.durationLabelFor(item),
                    onTap: () => c.open(item),
                    onLongPress: () => _openSheet(c, item),
                    onShare: () => c.share(item),
                    onEdit: () => c.open(item),
                    onDelete: () => ConfirmDelete.show(
                      title: item.title,
                      onConfirm: () => c.delete(item),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openSheet(LibraryController c, LibraryItem item) => ItemSheet.show(
    item: item,
    meta: c.metaFor(item),
    onShare: () => c.share(item),
    onSaveToGallery: () => c.saveToGallery(item),
    onDelete: () => c.delete(item),
  );
}
