import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/widgets/poster_image.dart';
import '../../../app/widgets/tappable.dart';
import '../../../core/services/library_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/url_utils.dart';
import '../../../data/models/library_item.dart';

/// The clips this video is made of.
///
/// Gathering material and arranging it are two different jobs. Doing them in
/// one pass means reopening the library for every clip, judging each one out
/// of context, and losing your place on the timeline each time. This is the
/// first job on its own: tick everything the piece might need, in the order
/// you want it laid down, then put it all on the track at once.
///
/// The shortlist is kept, so reopening this shows what you already chose and
/// what has since been used.
class ProjectClipsSheet extends StatelessWidget {
  const ProjectClipsSheet({
    super.key,
    required this.picked,
    required this.usesOf,
    required this.onToggle,
    required this.onAdd,
    required this.onAddTogether,
  });

  /// The shortlist, in the order it was chosen.
  final RxList<LibraryItem> picked;

  /// How many times a file is already on the track.
  final int Function(String path) usesOf;

  final ValueChanged<LibraryItem> onToggle;

  /// Lay them on the track, one after another.
  final VoidCallback onAdd;

  /// Bring them in as layers, all playing over the piece at once.
  final VoidCallback onAddTogether;

  static Future<void> show({
    required RxList<LibraryItem> picked,
    required int Function(String path) usesOf,
    required ValueChanged<LibraryItem> onToggle,
    required VoidCallback onAdd,
    required VoidCallback onAddTogether,
  }) => Get.bottomSheet<void>(
    ProjectClipsSheet(
      picked: picked,
      usesOf: usesOf,
      onToggle: onToggle,
      onAdd: onAdd,
      onAddTogether: onAddTogether,
    ),
    isScrollControlled: true,
    barrierColor: AppColors.sheetScrim,
  );

  @override
  Widget build(BuildContext context) {
    final library = Get.find<LibraryService>();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        14 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Obx(() {
        final items = library.items.toList();
        final chosen = picked.length;

        return Column(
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
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('Project clips', style: AppTextStyles.sheetTitle),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tick what this video is made of, in the order you want '
                    'it laid down.',
                    maxLines: 2,
                    style: AppTextStyles.sans(
                      size: 10.5,
                      height: 1.3,
                      color: AppColors.textGhost,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Nothing saved yet — download something first.',
                  style: AppTextStyles.sans(
                    size: 12.5,
                    color: AppColors.textDim,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) => _Row(
                    item: items[i],
                    // 1-based, because it is shown to a person.
                    order:
                        picked.indexWhere((p) => p.path == items[i].path) + 1,
                    uses: usesOf(items[i].path),
                    onTap: () => onToggle(items[i]),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (chosen == 0)
              const _Disabled()
            else
              // The two things you can mean by "use these clips", said as two
              // buttons rather than left to be discovered. The track is one
              // thing after another, so clips put on it can never play at the
              // same time however they are arranged — that takes layers.
              Row(
                children: [
                  Expanded(
                    child: _Go(
                      icon: Icons.playlist_add,
                      label: 'One after another',
                      onTap: () {
                        Get.back<void>();
                        onAdd();
                      },
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _Go(
                      icon: Icons.layers_outlined,
                      label: 'All at once',
                      primary: true,
                      onTap: () {
                        Get.back<void>();
                        onAddTogether();
                      },
                    ),
                  ),
                ],
              ),
          ],
        );
      }),
    );
  }
}

class _Disabled extends StatelessWidget {
  const _Disabled();

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.textPrimary.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'Tick the clips you want',
      style: AppTextStyles.sans(
        size: 12,
        weight: FontWeight.w700,
        color: AppColors.textGhost,
      ),
    ),
  );
}

class _Go extends StatelessWidget {
  const _Go({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ink = primary ? AppColors.onSelection : AppColors.textDim3;

    return Tappable(
      onTap: onTap,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: primary ? AppColors.selection : AppColors.soft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: primary ? AppColors.selection : AppColors.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: ink),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sans(
                  size: 11,
                  weight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.order,
    required this.uses,
    required this.onTap,
  });

  final LibraryItem item;

  /// Its place in the shortlist, or 0 when it is not on it.
  final int order;

  /// How many times it is already on the track.
  final int uses;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final chosen = order > 0;
    final duration = item.duration;

    return Tappable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: chosen ? AppColors.selectionTint : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: chosen ? AppColors.selection : AppColors.hairline,
          ),
        ),
        child: Row(
          children: [
            PosterImage(
              posterPath: item.posterPath,
              gradient: item.thumb,
              width: 38,
              height: 38,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.sans(
                      size: 11.5,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (item.kind == MediaKind.photo)
                        'Photo'
                      else if (duration != null)
                        Formatters.duration(duration),
                      Formatters.bytes(item.sizeBytes),
                      // What is already in the piece, so a second helping is
                      // a decision rather than an accident.
                      if (uses > 0) 'on the track ×$uses',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.metaTiny,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: chosen ? AppColors.selection : Colors.transparent,
                border: Border.all(
                  color: chosen ? AppColors.selection : AppColors.line,
                ),
              ),
              child: chosen
                  ? Text(
                      '$order',
                      style: AppTextStyles.mono(
                        size: 10,
                        weight: FontWeight.w700,
                        color: AppColors.onSelection,
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
